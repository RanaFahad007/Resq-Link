import { Router } from "express";
import { z } from "zod";
import { allow, revokeSessions, signedIn } from "../auth.js";
import { badRequest, conflict, notFound } from "../errors.js";
import { actorOf, audit, notify } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { hashOf } from "../geo.js";
import { disconnectUser, emitChanged } from "../realtime.js";
import * as s from "../schemas.js";
import type { AuditEvent, Bank, DonorRequest, Hospital, Lot, Order, Payment, Trip, User, Vehicle } from "../types.js";
import { byNewest, newId, now, publicUser, today } from "../util.js";
import { createUser } from "./accounts.js";
import { summarise } from "./inventory.js";

export const admin = Router();
admin.use("/admin", signedIn, allow("admin"));

// ---- People ----

admin.get("/admin/users", async (_req, res) => {
  res.json((await list<User>(col.users)).sort(byNewest).map(publicUser));
});

/** Suspension ends every session at once, and restoring keeps the profile as it was (Figure 2.5a). */
admin.post("/admin/users/:id/status", async (req, res) => {
  const { status, reason } = z.object({ status: z.enum(["active", "suspended"]), reason: s.text(300) }).parse(req.body);
  const id = String(req.params.id);
  if (id === req.user.id) throw badRequest("You cannot suspend your own account.");
  const user = await db.runTransaction(async (tx) => {
    const ref = col.users.doc(id);
    const user = (await tx.get(ref)).data() as User | undefined;
    if (!user) throw notFound("Member");
    const vehicles = await tx.get(col.vehicles.where("driverId", "==", id));
    tx.update(ref, { status });
    if (status === "suspended") {
      for (const doc of vehicles.docs) if (doc.data().status === "available") tx.update(doc.ref, { status: "offline" });
    }
    audit(tx, actorOf(req.user), { action: `member.${status === "active" ? "restored" : "suspended"}`, text: `${user.name} ${status === "active" ? "restored" : "suspended"}: ${reason}`, targetId: id });
    return { ...user, status };
  });
  if (status === "suspended") {
    await revokeSessions(id);
    disconnectUser(id);
  }
  emitChanged("user", id, {});
  res.json(publicUser(user));
});

/** Hospital staff and further administrators are invited here, never self-registered. */
admin.post("/admin/staff", async (req, res) => {
  const input = z
    .object({
      name: s.text(100),
      email: s.email,
      phone: s.phone,
      password: s.password,
      role: z.enum(["hospital", "admin"]),
      hospitalId: s.text(60).optional(),
    })
    .parse(req.body);
  if (input.role === "hospital" && !(input.hospitalId && (await find(col.hospitals.doc(input.hospitalId))))) {
    throw badRequest("Choose the hospital this person works for.");
  }
  res.status(201).json(publicUser(await createUser({ ...input, verified: true })));
});

// ---- Banks, hospitals, vehicles ----

admin.get("/admin/banks", async (_req, res) => {
  const [banks, lots] = await Promise.all([list<Bank>(col.banks), list<Lot>(col.lots)]);
  res.json(banks.sort(byNewest).map((b) => ({ ...b, stock: summarise(lots.filter((l) => l.bankId === b.id)) })));
});

admin.post("/admin/banks/:id/decision", async (req, res) => {
  const { status, reason } = z.object({ status: z.enum(["verified", "rejected", "pending"]), reason: s.text(300) }).parse(req.body);
  const ref = col.banks.doc(String(req.params.id));
  const bank = await db.runTransaction(async (tx) => {
    const bank = (await tx.get(ref)).data() as Bank | undefined;
    if (!bank) throw notFound("Blood bank");
    tx.update(ref, { status, statusReason: reason });
    audit(tx, actorOf(req.user), { action: `bank.${status}`, text: `${bank.name} ${status}: ${reason}`, targetId: bank.id, bankId: bank.id });
    return { ...bank, status, statusReason: reason };
  });
  emitChanged("bank", bank.id, { bankId: bank.id });
  await notify([bank.ownerId], { title: `Blood bank ${status}`, body: reason, entity: "bank", entityId: bank.id });
  res.json(bank);
});

const site = z.object({ name: s.text(120), city: s.text(80), address: s.text(300), phone: s.phone, lat: s.lat, lng: s.lng });

admin.post("/admin/hospitals", async (req, res) => {
  const hospital: Hospital = { id: newId("hosp"), ...site.parse(req.body) };
  const batch = db.batch();
  batch.set(col.hospitals.doc(hospital.id), hospital);
  audit(batch, actorOf(req.user), { action: "hospital.added", text: `${hospital.name} added`, targetId: hospital.id });
  await batch.commit();
  res.status(201).json(hospital);
});

admin.get("/admin/vehicles", async (_req, res) => {
  const [vehicles, drivers] = await Promise.all([list<Vehicle>(col.vehicles), list<User>(col.users.where("role", "==", "driver"))]);
  res.json(vehicles.map((v) => ({ ...v, driverName: drivers.find((d) => d.id === v.driverId)?.name ?? null })));
});

admin.post("/admin/vehicles", async (req, res) => {
  const input = z.object({ plate: z.string().trim().toUpperCase().min(2).max(20), kind: z.enum(["ambulance", "courier"]), lat: s.lat, lng: s.lng }).parse(req.body);
  const vehicle: Vehicle = { id: newId("veh"), ...input, geohash: hashOf(input), status: "offline", driverId: null };
  await db.runTransaction(async (tx) => {
    if (!(await tx.get(col.vehicles.where("plate", "==", input.plate))).empty) throw conflict("A vehicle with this plate already exists.");
    tx.set(col.vehicles.doc(vehicle.id), vehicle);
    audit(tx, actorOf(req.user), { action: "vehicle.added", text: `${vehicle.plate} added`, targetId: vehicle.id });
  });
  res.status(201).json(vehicle);
});

admin.post("/admin/vehicles/:id/driver", async (req, res) => {
  const { driverId } = z.object({ driverId: s.text(60).nullable() }).parse(req.body);
  const ref = col.vehicles.doc(String(req.params.id));
  const vehicle = await db.runTransaction(async (tx) => {
    const vehicle = (await tx.get(ref)).data() as Vehicle | undefined;
    if (!vehicle) throw notFound("Vehicle");
    if (vehicle.status === "busy") throw conflict("This vehicle is on a trip.");
    const driver = driverId ? ((await tx.get(col.users.doc(driverId))).data() as User | undefined) : null;
    if (driverId && driver?.role !== "driver") throw badRequest("Choose a driver account.");
    const others = driverId ? await tx.get(col.vehicles.where("driverId", "==", driverId)) : null;
    if (others?.docs.some((d) => d.data().status === "busy")) throw conflict("This driver is on a trip.");
    for (const doc of others?.docs ?? []) if (doc.id !== vehicle.id) tx.update(doc.ref, { driverId: null, status: "offline" });
    tx.update(ref, { driverId, status: "offline" });
    audit(tx, actorOf(req.user), { action: "vehicle.assigned", text: driver ? `${vehicle.plate} assigned to ${driver.name}` : `${vehicle.plate} has no driver`, targetId: vehicle.id });
    return { ...vehicle, driverId, status: "offline" as const };
  });
  emitChanged("vehicle", vehicle.id, { users: [driverId ?? undefined] });
  res.json(vehicle);
});

// ---- Oversight ----

admin.get("/admin/events", async (req, res) => {
  const { limit } = z.object({ limit: z.coerce.number().int().min(1).max(1000).default(300) }).parse(req.query);
  res.json(await list<AuditEvent>(col.events.orderBy("at", "desc").limit(limit)));
});

/** Rebuilds one case from its number: events, GPS history, stock and payment (UC11, N05). */
admin.get("/admin/cases/:id", async (req, res) => {
  const id = String(req.params.id).toUpperCase();
  const source = id.startsWith("OR-") ? col.orders : id.startsWith("RQ-") ? col.trips : id.startsWith("DR-") ? col.donorRequests : null;
  const record = source ? await find<Record<string, unknown>>(source.doc(id)) : null;
  if (!record) throw notFound("Case");
  const related = [id, record.tripId, record.orderId].filter((v): v is string => typeof v === "string");
  const [events, payment, fixes] = await Promise.all([
    list<AuditEvent>(col.events.where("caseId", "in", related)),
    record.paymentRef ? find<Payment>(col.payments.doc(String(record.paymentRef))) : null,
    id.startsWith("RQ-") ? list(col.trips.doc(id).collection("fixes").orderBy("at")) : [],
  ]);
  res.json({ id, record, payment, fixes, events: events.sort((a, b) => a.at.localeCompare(b.at)) });
});

admin.get("/admin/reports", async (req, res) => {
  const q = z.object({ from: s.date, to: s.date }).parse(req.query);
  if (q.from > q.to) throw badRequest("The start date is after the end date.");
  const end = `${q.to}T23:59:59.999Z`;
  const within = <T>(c: FirebaseFirestore.CollectionReference) =>
    list<T>(c.where("createdAt", ">=", q.from).where("createdAt", "<=", end));
  const [orders, payments, trips, requests, users] = await Promise.all([
    within<Order>(col.orders),
    within<Payment>(col.payments),
    within<Trip>(col.trips),
    within<DonorRequest>(col.donorRequests),
    within<User>(col.users),
  ]);
  const count = <T extends { state: string }>(items: T[]) =>
    items.reduce<Record<string, number>>((acc, i) => ({ ...acc, [i.state]: (acc[i.state] ?? 0) + 1 }), {});
  const days: { date: string; ambulance: number; blood: number; donor: number }[] = [];
  for (let d = Date.parse(q.from); d <= Date.parse(q.to) && days.length < 366; d += 86_400_000) {
    const date = new Date(d).toISOString().slice(0, 10);
    const on = (items: { createdAt: string }[]) => items.filter((i) => i.createdAt.startsWith(date)).length;
    days.push({ date, ambulance: on(trips.filter((t) => t.kind === "ambulance")), blood: on(orders), donor: on(requests) });
  }
  const waits = trips
    .filter((t) => t.assignments[0])
    .map((t) => (Date.parse(t.assignments[0]!.at) - Date.parse(t.createdAt)) / 1000)
    .sort((a, b) => a - b);
  res.json({
    ...q,
    days,
    orders: count(orders),
    trips: count(trips),
    donorRequests: count(requests),
    newMembers: users.length,
    paid: payments.filter((p) => p.status === "paid").reduce((n, p) => n + p.amount, 0),
    refunded: payments.filter((p) => p.status === "refunded").reduce((n, p) => n + p.amount, 0),
    medianSecondsToDriver: waits.length ? Math.round(waits[Math.floor(waits.length / 2)]!) : null,
  });
});

admin.get("/admin/overview", async (_req, res) => {
  const [users, banks, lots, orders, trips, requests] = await Promise.all([
    list<User>(col.users),
    list<Bank>(col.banks),
    list<Lot>(col.lots),
    list<Order>(col.orders.where("state", "in", ["awaiting_payment", "paid", "confirmed", "refund_pending"])),
    list<Trip>(col.trips.where("state", "in", ["searching", "offered", "assigned", "at_pickup", "on_the_way", "no_vehicle"])),
    list<DonorRequest>(col.donorRequests.where("state", "in", ["open", "matched", "no_match"])),
  ]);
  const verified = new Set(banks.filter((b) => b.status === "verified").map((b) => b.id));
  res.json({
    date: today(),
    at: now(),
    members: users.length,
    activeMembers: users.filter((u) => u.status === "active").length,
    pendingBanks: banks.filter((b) => b.status === "pending").length,
    verifiedBanks: verified.size,
    openOrders: orders.length,
    activeTrips: trips.length,
    openDonorRequests: requests.length,
    stock: summarise(lots.filter((l) => verified.has(l.bankId))),
  });
});
