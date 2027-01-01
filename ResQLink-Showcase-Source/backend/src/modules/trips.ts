import { Router } from "express";
import { z } from "zod";
import { allow, signedIn } from "../auth.js";
import { policy } from "../config.js";
import { badRequest, conflict, forbidden } from "../errors.js";
import { type Actor, SYSTEM, actorOf, audit, nextNumber, notify } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { type Point, distanceKm, estimateRoute, hashOf, near, roadRoute } from "../geo.js";
import { emitChanged, emitFix } from "../realtime.js";
import * as s from "../schemas.js";
import type { Bank, Fix, Order, Place, Trip, TripState, User, Vehicle } from "../types.js";
import { byNewest, inSeconds, isPast, now } from "../util.js";
import { deliveryMoved } from "./orders.js";

const ACTIVE: TripState[] = ["assigned", "at_pickup", "on_the_way"];
const CLOSED: TripState[] = ["completed", "cancelled"];

const audience = (t: Trip) => ({
  users: [t.requesterId, t.patientId, t.driverId, t.offer?.driverId],
  bankId: t.bankId,
  hospitalId: t.hospitalId,
});
const announce = (t: Trip, alsoDriver?: string) =>
  emitChanged("trip", t.id, { ...audience(t), users: [...audience(t).users, alsoDriver] });

export type Candidate = {
  vehicle: Vehicle;
  distanceKm: number;
  etaMin: number;
  score: number;
  factors: { eta: number; distance: number };
};

/** Ranks free vehicles by travel time and distance, widening the search when none are near (FR06). */
export async function rankVehicles(kind: Vehicle["kind"], from: Point, tried: string[]): Promise<Candidate[]> {
  for (const radius of policy.ambulance.radiiKm) {
    const found = (await near<Vehicle>(col.vehicles, "geohash", (v) => v, from, radius)).filter(
      ({ record: v }) => v.kind === kind && v.status === "available" && v.driverId && !tried.includes(v.id),
    );
    if (found.length === 0) continue;
    // Road times for the closest few; the rest cannot win on distance alone.
    const closest = found.sort((a, b) => a.distanceKm - b.distanceKm).slice(0, 5);
    const timed = await Promise.all(
      closest.map(async ({ record, distanceKm: km }) => {
        const route = await roadRoute(record, from);
        return { vehicle: record, distanceKm: route.source === "road" ? route.distanceKm : km, etaMin: route.etaMin };
      }),
    );
    const slowest = Math.max(...timed.map((t) => t.etaMin), 1);
    const furthest = Math.max(...timed.map((t) => t.distanceKm), 0.1);
    const w = policy.ambulance.weights;
    return timed
      .map((t) => {
        const factors = { eta: 1 - t.etaMin / slowest, distance: 1 - t.distanceKm / furthest };
        return { ...t, factors, score: factors.eta * w.eta + factors.distance * w.distance };
      })
      .sort((a, b) => b.score - a.score);
  }
  return [];
}

/** Offers a waiting trip to the best vehicle that has not been asked yet. */
export async function offerNext(tripId: string) {
  const current = await find<Trip>(col.trips.doc(tripId));
  if (!current || current.state !== "searching") return current;
  const kind = current.kind === "delivery" ? "courier" : "ambulance";
  const [best] = await rankVehicles(kind, current.pickup, current.triedVehicleIds);

  const trip = await db.runTransaction(async (tx) => {
    const fresh = (await tx.get(col.trips.doc(tripId))).data() as Trip;
    if (fresh.state !== "searching") return fresh;
    if (!best) {
      fresh.state = "no_vehicle";
      audit(tx, SYSTEM, { action: "trip.no_vehicle", text: `No free vehicle found for ${tripId}`, caseId: tripId, bankId: fresh.bankId });
    } else {
      fresh.state = "offered";
      fresh.triedVehicleIds = [...fresh.triedVehicleIds, best.vehicle.id];
      fresh.offer = {
        driverId: best.vehicle.driverId!,
        vehicleId: best.vehicle.id,
        expiresAt: inSeconds(policy.ambulance.offerSeconds),
        etaMin: best.etaMin,
        distanceKm: best.distanceKm,
        score: best.score,
      };
      audit(tx, SYSTEM, {
        action: "trip.offered",
        text: `${tripId} offered to ${best.vehicle.plate}`,
        caseId: tripId,
        targetId: best.vehicle.id,
        bankId: fresh.bankId,
        data: { etaMin: best.etaMin, distanceKm: best.distanceKm, score: best.score, ...best.factors },
      });
    }
    fresh.updatedAt = now();
    tx.set(col.trips.doc(tripId), fresh);
    return fresh;
  });
  announce(trip);
  if (trip.state === "offered" && trip.offer) {
    await notify([trip.offer.driverId], { title: "New trip offer", body: `${trip.pickup.address} to ${trip.destination.address}`, entity: "trip", entityId: trip.id });
  } else if (trip.state === "no_vehicle") {
    await notify([trip.requesterId], { title: "No vehicle available", body: `No free vehicle was found for ${trip.id}. Call 1122 in an emergency.`, entity: "trip", entityId: trip.id });
  }
  return trip;
}

type NewTrip = Pick<Trip, "kind" | "patientId" | "patientName" | "pickup" | "destination"> &
  Partial<Pick<Trip, "hospitalId" | "orderId" | "bankId">>;

async function createTrip(requester: User, input: NewTrip) {
  const route = await roadRoute(input.pickup, input.destination);
  const trip = await db.runTransaction(async (tx) => {
    const orderRef = input.orderId ? col.orders.doc(input.orderId) : null;
    const order = orderRef ? ((await tx.get(orderRef)).data() as Order) : null;
    if (order?.tripId) {
      const earlier = (await tx.get(col.trips.doc(order.tripId))).data() as Trip | undefined;
      if (earlier && !["cancelled", "no_vehicle"].includes(earlier.state)) throw conflict("A courier is already arranged for this order.");
    }
    const number = await nextNumber(tx, "trips");
    number.save();
    const trip: Trip = {
      id: `RQ-${number.value}`,
      requesterId: requester.id,
      state: "searching",
      triedVehicleIds: [],
      assignments: [],
      distanceKm: route.distanceKm,
      createdAt: now(),
      updatedAt: now(),
      ...input,
    };
    tx.set(col.trips.doc(trip.id), trip);
    if (orderRef) tx.update(orderRef, { tripId: trip.id });
    audit(tx, actorOf(requester), { action: "trip.requested", text: `${trip.id} requested by ${requester.name}`, caseId: trip.id, bankId: trip.bankId, targetId: input.orderId });
    return trip;
  });
  announce(trip);
  return (await offerNext(trip.id)) ?? trip;
}

export const startDelivery = (staff: User, order: Order, bank: Bank) =>
  createTrip(staff, {
    kind: "delivery",
    patientId: order.patientId,
    patientName: order.patientName,
    orderId: order.id,
    bankId: bank.id,
    pickup: { address: `${bank.name}, ${bank.address}`, lat: bank.lat, lng: bank.lng },
    destination: order.destination!,
  });

/** One driver wins. A second acceptance sees the saved assignment and is refused. */
export async function acceptTrip(driver: User, tripId: string) {
  const trip = await db.runTransaction(async (tx) => {
    const ref = col.trips.doc(tripId);
    const trip = (await tx.get(ref)).data() as Trip | undefined;
    if (!trip || trip.offer?.driverId !== driver.id) throw conflict("This trip is no longer offered to you.");
    if (trip.state !== "offered" || isPast(trip.offer.expiresAt)) throw conflict("This offer has expired.");
    const vehicleRef = col.vehicles.doc(trip.offer.vehicleId);
    const vehicle = (await tx.get(vehicleRef)).data() as Vehicle;
    if (vehicle.status !== "available" || vehicle.driverId !== driver.id) throw conflict("Your vehicle is not available.");
    const time = now();
    Object.assign(trip, {
      state: "assigned",
      driverId: driver.id,
      driverName: driver.name,
      driverPhone: driver.phone,
      plate: vehicle.plate,
      etaMin: trip.offer.etaMin,
      etaAt: time,
      lastFix: { lat: vehicle.lat, lng: vehicle.lng, at: vehicle.lastFixAt ?? time },
      assignments: [
        ...trip.assignments.map((a) => ({ ...a, current: false })),
        { driverId: driver.id, driverName: driver.name, vehicleId: vehicle.id, plate: vehicle.plate, at: time, current: true },
      ],
      updatedAt: time,
    });
    tx.set(ref, trip);
    tx.update(vehicleRef, { status: "busy" });
    audit(tx, actorOf(driver), { action: "trip.accepted", text: `${driver.name} accepted ${tripId}`, caseId: tripId, bankId: trip.bankId, targetId: vehicle.id });
    return trip;
  });
  announce(trip);
  await refreshRoute(trip);
  await notify([trip.patientId, trip.requesterId], { title: "Driver assigned", body: `${driver.name} (${trip.plate}) is about ${trip.etaMin} min away.`, entity: "trip", entityId: trip.id });
  return trip;
}

/** Ends the current offer and asks the next candidate. */
export async function releaseOffer(tripId: string, actor: Actor, reason: "declined" | "expired", driverId?: string) {
  const released = await db.runTransaction(async (tx) => {
    const ref = col.trips.doc(tripId);
    const trip = (await tx.get(ref)).data() as Trip | undefined;
    if (!trip || trip.state !== "offered" || !trip.offer) return null;
    if (driverId && trip.offer.driverId !== driverId) return null;
    const asked = trip.offer.driverId;
    tx.update(ref, { state: "searching", offer: null, updatedAt: now() });
    audit(tx, actor, { action: `trip.offer_${reason}`, text: `Offer for ${tripId} ${reason}`, caseId: tripId, bankId: trip.bankId, targetId: asked });
    return asked;
  });
  if (!released) return find<Trip>(col.trips.doc(tripId));
  const trip = await offerNext(tripId);
  if (trip) announce(trip, released);
  return trip;
}

const target = (trip: Trip): Point => (trip.state === "on_the_way" ? trip.destination : trip.pickup);

async function refreshRoute(trip: Trip) {
  if (!trip.lastFix || !ACTIVE.includes(trip.state)) return;
  const route = await roadRoute(trip.lastFix, target(trip));
  const update = {
    route: JSON.stringify(route.path), // Firestore cannot store arrays inside arrays
    distanceKm: route.distanceKm,
    etaMin: route.etaMin,
    etaSource: route.source,
    etaAt: now(),
  };
  await col.trips.doc(trip.id).update(update);
  emitChanged("trip", trip.id, audience(trip));
}

/** The stored route is text; every reader goes through here. */
const view = (trip: Trip): Trip => ({
  ...trip,
  route: typeof trip.route === "string" ? (JSON.parse(trip.route) as Trip["route"]) : trip.route,
});

/**
 * Stores GPS fixes, including any queued while the driver was offline.
 * Only a fix newer than the last one moves the map (N04).
 */
export async function recordFixes(driver: User, tripId: string, fixes: Fix[]) {
  const ref = col.trips.doc(tripId);
  const latestAllowed = new Date(Date.now() + 60_000).toISOString();
  const sorted = fixes.filter((f) => f.at <= latestAllowed).sort((a, b) => a.at.localeCompare(b.at));
  const newest = sorted.at(-1);
  if (!newest) throw badRequest("No valid positions were sent.");
  const trip = await db.runTransaction(async (tx) => {
    const trip = (await tx.get(ref)).data() as Trip | undefined;
    if (!trip || trip.driverId !== driver.id) throw forbidden();
    if (!ACTIVE.includes(trip.state)) throw conflict("This trip is not active.");
    const vehicleId = trip.assignments.find((a) => a.current)!.vehicleId;
    for (const fix of sorted) tx.set(ref.collection("fixes").doc(fix.at.replace(/[:.]/g, "-")), fix);
    if (!trip.lastFix || newest.at > trip.lastFix.at) {
      trip.lastFix = newest;
      tx.update(ref, { lastFix: newest });
      tx.update(col.vehicles.doc(vehicleId), { lat: newest.lat, lng: newest.lng, geohash: hashOf(newest), lastFixAt: newest.at });
    }
    return trip;
  });
  // A quick estimate goes out with every fix; the road route is refreshed less often.
  const quick = estimateRoute(trip.lastFix!, target(trip));
  emitFix(tripId, { fix: trip.lastFix, etaMin: quick.etaMin }, audience(trip));
  if (!trip.etaAt || Date.now() - Date.parse(trip.etaAt) > 20_000) {
    void refreshRoute(trip).catch((e) => console.error("Route refresh:", e.message));
  }
  return { lastFix: trip.lastFix };
}

const NEXT: Partial<Record<TripState, TripState>> = {
  assigned: "at_pickup",
  at_pickup: "on_the_way",
  on_the_way: "completed",
};
const LABEL: Partial<Record<TripState, string>> = {
  at_pickup: "arrived at the pickup point",
  on_the_way: "is on the way to the destination",
  completed: "arrived at the destination",
};

export async function advanceTrip(driver: User, tripId: string, to: TripState) {
  const trip = await db.runTransaction(async (tx) => {
    const ref = col.trips.doc(tripId);
    const trip = (await tx.get(ref)).data() as Trip | undefined;
    if (!trip || trip.driverId !== driver.id) throw forbidden();
    if (trip.state === to) return trip; // a repeated tap changes nothing
    if (NEXT[trip.state] !== to) throw conflict("That step is not available now.");
    trip.state = to;
    trip.updatedAt = now();
    tx.update(ref, { state: to, updatedAt: trip.updatedAt });
    if (to === "completed") {
      tx.update(col.vehicles.doc(trip.assignments.find((a) => a.current)!.vehicleId), { status: "available" });
    }
    audit(tx, actorOf(driver), { action: `trip.${to}`, text: `${trip.plate} ${LABEL[to]}`, caseId: tripId, bankId: trip.bankId, data: trip.lastFix ? { fix: trip.lastFix } : undefined });
    return trip;
  });
  announce(trip);
  if (to === "on_the_way") await refreshRoute(trip);
  if (trip.orderId && to === "on_the_way") await deliveryMoved(trip.orderId, "out_for_delivery", actorOf(driver));
  else if (trip.orderId && to === "completed") await deliveryMoved(trip.orderId, "delivered", actorOf(driver));
  else await notify([trip.patientId, trip.requesterId], { title: "Trip update", body: `${trip.plate} ${LABEL[to]}.`, entity: "trip", entityId: tripId });
  return trip;
}

async function readable(user: User, id: string) {
  const trip = await find<Trip>(col.trips.doc(id));
  const allowed =
    trip &&
    (user.role === "admin" ||
      [trip.requesterId, trip.patientId, trip.driverId].includes(user.id) ||
      (trip.state === "offered" && trip.offer?.driverId === user.id) ||
      (user.role === "bank" && user.bankId && user.bankId === trip.bankId) ||
      (user.role === "hospital" && user.hospitalId && user.hospitalId === trip.hospitalId));
  if (!allowed) throw forbidden();
  return view(trip);
}

export const trips = Router();

trips.post("/trips", signedIn, allow("patient", "hospital"), async (req, res) => {
  const input = z
    .object({ pickup: s.place, destination: s.place, hospitalId: s.text(60).optional(), patientName: s.text(100).optional() })
    .parse(req.body);
  const mine = await list<Trip>(col.trips.where("requesterId", "==", req.user.id));
  if (req.user.role === "patient" && mine.some((t) => t.kind === "ambulance" && ![...CLOSED, "no_vehicle"].includes(t.state))) {
    throw conflict("You already have an active ambulance request.");
  }
  if (distanceKm(input.pickup, input.destination) < 0.05) throw badRequest("Pickup and destination are the same place.");
  const trip = await createTrip(req.user, {
    kind: "ambulance",
    patientId: req.user.id,
    patientName: input.patientName ?? req.user.name,
    pickup: input.pickup,
    destination: input.destination,
    hospitalId: req.user.hospitalId ?? input.hospitalId,
  });
  res.status(201).json(view(trip));
});

trips.get("/trips", signedIn, allow(), async (req, res) => {
  const { user } = req;
  const queries: FirebaseFirestore.Query[] =
    user.role === "admin"
      ? [col.trips]
      : user.role === "driver"
        ? [col.trips.where("driverId", "==", user.id), col.trips.where("offer.driverId", "==", user.id)]
        : user.role === "bank"
          ? [col.trips.where("bankId", "==", user.bankId ?? "-")]
          : user.role === "hospital"
            ? [col.trips.where("hospitalId", "==", user.hospitalId ?? "-")]
            : [col.trips.where("patientId", "==", user.id)];
  const found = new Map<string, Trip>();
  for (const trip of (await Promise.all(queries.map((q) => list<Trip>(q)))).flat()) {
    const offeredToMe = trip.state === "offered" && trip.offer?.driverId === user.id;
    if (user.role !== "driver" || trip.driverId === user.id || offeredToMe) found.set(trip.id, view(trip));
  }
  res.json([...found.values()].sort(byNewest));
});

trips.get("/trips/:id", signedIn, allow(), async (req, res) => {
  const trip = await readable(req.user, String(req.params.id));
  const events = await list<{ at: string }>(col.events.where("caseId", "==", trip.id));
  res.json({ trip, events: events.sort((a, b) => a.at.localeCompare(b.at)), serverTime: now() });
});

trips.get("/trips/:id/fixes", signedIn, allow("admin"), async (req, res) => {
  res.json(await list<Fix>(col.trips.doc(String(req.params.id)).collection("fixes").orderBy("at")));
});

trips.post("/trips/:id/accept", signedIn, allow("driver"), async (req, res) => {
  res.json(view(await acceptTrip(req.user, String(req.params.id))));
});

trips.post("/trips/:id/decline", signedIn, allow("driver"), async (req, res) => {
  await releaseOffer(String(req.params.id), actorOf(req.user), "declined", req.user.id);
  res.status(204).end();
});

trips.post("/trips/:id/advance", signedIn, allow("driver"), async (req, res) => {
  const { to } = z.object({ to: z.enum(["at_pickup", "on_the_way", "completed"]) }).parse(req.body);
  res.json(view(await advanceTrip(req.user, String(req.params.id), to)));
});

const fix = z.object({ lat: s.lat, lng: s.lng, at: z.string().datetime() });

trips.post("/trips/:id/fixes", signedIn, allow("driver"), async (req, res) => {
  const { fixes } = z.object({ fixes: z.array(fix).min(1).max(200) }).parse(req.body);
  res.json(await recordFixes(req.user, String(req.params.id), fixes));
});

trips.post("/trips/:id/retry", signedIn, allow("patient", "hospital", "bank"), async (req, res) => {
  const trip = await readable(req.user, String(req.params.id));
  if (trip.state !== "no_vehicle") throw conflict("This trip is still being handled.");
  await col.trips.doc(trip.id).update({ state: "searching", triedVehicleIds: [], updatedAt: now() });
  res.json(view((await offerNext(trip.id))!));
});

trips.post("/trips/:id/cancel", signedIn, allow("patient", "hospital", "bank"), async (req, res) => {
  const { id } = await readable(req.user, String(req.params.id));
  const trip = await db.runTransaction(async (tx) => {
    const ref = col.trips.doc(id);
    const trip = (await tx.get(ref)).data() as Trip;
    if (trip.kind === "delivery" && req.user.role !== "bank") throw forbidden("Only the blood bank can cancel this delivery.");
    if ([...CLOSED, "on_the_way"].includes(trip.state)) throw conflict("This trip can no longer be cancelled.");
    tx.update(ref, { state: "cancelled", offer: null, updatedAt: now() });
    const current = trip.assignments.find((a) => a.current);
    if (current) tx.update(col.vehicles.doc(current.vehicleId), { status: "available" });
    audit(tx, actorOf(req.user), { action: "trip.cancelled", text: `${id} cancelled by ${req.user.name}`, caseId: id, bankId: trip.bankId });
    return { ...trip, state: "cancelled" as const };
  });
  announce(trip);
  await notify([trip.driverId ?? trip.offer?.driverId], { title: "Trip cancelled", body: `${id} was cancelled.`, entity: "trip", entityId: id });
  res.json(view(trip));
});

// ---- Driver availability ----

trips.get("/driver/vehicle", signedIn, allow("driver"), async (req, res) => {
  const [vehicle] = await list<Vehicle>(col.vehicles.where("driverId", "==", req.user.id));
  res.json({ vehicle: vehicle ?? null });
});

trips.post("/driver/status", signedIn, allow("driver"), async (req, res) => {
  const input = z.object({ available: z.boolean(), lat: s.lat.optional(), lng: s.lng.optional() }).parse(req.body);
  const [mine] = await list<Vehicle>(col.vehicles.where("driverId", "==", req.user.id));
  if (!mine) throw conflict("An administrator must assign a vehicle to you first.");
  const vehicle = await db.runTransaction(async (tx) => {
    const ref = col.vehicles.doc(mine.id);
    const fresh = (await tx.get(ref)).data() as Vehicle;
    if (fresh.status === "busy") throw conflict("Finish your current trip first.");
    fresh.status = input.available ? "available" : "offline";
    if (input.lat !== undefined && input.lng !== undefined) {
      Object.assign(fresh, { lat: input.lat, lng: input.lng, geohash: hashOf({ lat: input.lat, lng: input.lng }), lastFixAt: now() });
    }
    tx.set(ref, fresh);
    audit(tx, actorOf(req.user), { action: "vehicle.status", text: `${fresh.plate} is ${fresh.status}`, targetId: fresh.id });
    return fresh;
  });
  emitChanged("vehicle", vehicle.id, { users: [req.user.id] });
  res.json({ vehicle });
});

export async function sweepTrips() {
  for (const trip of await list<Trip>(col.trips.where("state", "==", "offered"))) {
    if (trip.offer && isPast(trip.offer.expiresAt)) await releaseOffer(trip.id, SYSTEM, "expired");
  }
  // Picks up trips left mid-search if the server stopped at the wrong moment.
  for (const trip of await list<Trip>(col.trips.where("state", "==", "searching"))) await offerNext(trip.id);
}

export type { Place };
