import { Router } from "express";
import { z } from "zod";
import { allow, signedIn } from "../auth.js";
import { policy } from "../config.js";
import { badRequest, conflict, forbidden } from "../errors.js";
import { type Actor, SYSTEM, actorOf, audit, nextNumber, notify } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { near, type Point } from "../geo.js";
import { emitChanged } from "../realtime.js";
import * as s from "../schemas.js";
import type { BloodGroup, DonorRequest, Hospital, Offer, User } from "../types.js";
import { byNewest, inMinutes, isPast, now, today } from "../util.js";

/** Red-cell compatibility. Clinical staff still confirm every match. */
const DONATES_TO: Record<BloodGroup, BloodGroup[]> = {
  "O-": ["O-", "O+", "A-", "A+", "B-", "B+", "AB-", "AB+"],
  "O+": ["O+", "A+", "B+", "AB+"],
  "A-": ["A-", "A+", "AB-", "AB+"],
  "A+": ["A+", "AB+"],
  "B-": ["B-", "B+", "AB-", "AB+"],
  "B+": ["B+", "AB+"],
  "AB-": ["AB-", "AB+"],
  "AB+": ["AB+"],
};
export const canDonate = (donor: BloodGroup, patient: BloodGroup) => DONATES_TO[donor].includes(patient);

const daysSince = (date: string) => Math.floor((Date.parse(today()) - Date.parse(date)) / 86_400_000);

/** Reasons a donor cannot be asked now, from the details they recorded. Empty means eligible. */
export function eligibilityIssues(user: User): string[] {
  const p = user.profile;
  const rules = policy.donor;
  const issues: string[] = [];
  if (!p.bloodGroup) issues.push("Add your blood group.");
  if (p.lat === undefined) issues.push("Add your location.");
  if (!p.dob) issues.push("Add your date of birth.");
  else {
    const age = daysSince(p.dob) / 365.25;
    if (age < rules.minAge || age >= rules.maxAge + 1) issues.push(`Donors must be ${rules.minAge} to ${rules.maxAge} years old.`);
  }
  if (!p.healthConfirmed) issues.push("Confirm that you are in good health.");
  if (p.lastDonation && daysSince(p.lastDonation) < rules.minDaysBetweenDonations) {
    issues.push(`You can donate again in ${rules.minDaysBetweenDonations - daysSince(p.lastDonation)} days.`);
  }
  return issues;
}

export type DonorCandidate = { donor: User; distanceKm: number; score: number; factors: { distance: number; exactGroup: number } };

/** Filters by compatibility and eligibility, then ranks by distance and exact group (FR04). */
export async function rankDonors(group: BloodGroup, from: Point, radiusKm: number, skip: string[]): Promise<DonorCandidate[]> {
  const found = await near<User>(
    col.users,
    "profile.geohash",
    (u) => (u.profile.lat === undefined || u.profile.lng === undefined ? null : { lat: u.profile.lat, lng: u.profile.lng }),
    from,
    radiusKm,
  );
  const w = policy.donor.weights;
  return found
    .filter(
      ({ record: u }) =>
        u.role === "donor" &&
        u.status === "active" &&
        u.verified &&
        u.profile.available !== false &&
        u.profile.bloodGroup &&
        canDonate(u.profile.bloodGroup, group) &&
        eligibilityIssues(u).length === 0 &&
        !skip.includes(u.id),
    )
    .map(({ record: donor, distanceKm }) => {
      const factors = { distance: 1 - distanceKm / radiusKm, exactGroup: donor.profile.bloodGroup === group ? 1 : 0 };
      return { donor, distanceKm, factors, score: factors.distance * w.distance + factors.exactGroup * w.exactGroup };
    })
    .sort((a, b) => b.score - a.score || a.donor.id.localeCompare(b.donor.id));
}

const audience = (r: DonorRequest, donors: string[] = []) => ({ users: [r.requesterId, ...donors], hospitalId: r.hospitalId });

/** Sends a round of offers, widening the radius until enough donors are found or the limit is reached. */
export async function offerRound(requestId: string) {
  const ref = col.donorRequests.doc(requestId);
  const request = await find<DonorRequest>(ref);
  if (!request || request.state !== "open") return request;
  const earlier = await list<Offer>(col.offers.where("requestId", "==", requestId));
  if (earlier.some((o) => o.state === "sent")) return request;
  const asked = earlier.map((o) => o.donorId);

  let radiusKm = request.radiusKm;
  let candidates: DonorCandidate[] = [];
  for (const radius of policy.donor.radiiKm.filter((r) => r >= request.radiusKm)) {
    radiusKm = radius;
    candidates = await rankDonors(request.group, request.place, radius, asked);
    if (candidates.length >= policy.donor.enoughCandidates) break;
  }
  const chosen = candidates.slice(0, policy.donor.maxOffersPerRound);
  const updated = await db.runTransaction(async (tx) => {
    const fresh = (await tx.get(ref)).data() as DonorRequest;
    if (fresh.state !== "open") return fresh;
    Object.assign(fresh, { radiusKm, updatedAt: now(), state: chosen.length ? "open" : "no_match" });
    tx.set(ref, fresh);
    for (const { donor, distanceKm, score, factors } of chosen) {
      const offer: Offer = {
        // One offer per donor and request, even if two rounds start together.
        id: `${requestId}_${donor.id}`,
        requestId,
        donorId: donor.id,
        donorName: donor.name,
        state: "sent",
        distanceKm,
        score,
        factors,
        group: fresh.group,
        place: fresh.place,
        urgent: fresh.urgent,
        expiresAt: inMinutes(policy.donor.offerMinutes),
        createdAt: now(),
      };
      tx.set(col.offers.doc(offer.id), offer);
    }
    audit(tx, SYSTEM, {
      action: chosen.length ? "donor.offers_sent" : "donor.no_match",
      text: chosen.length ? `${chosen.length} donors asked within ${radiusKm} km for ${requestId}` : `No more eligible donors within ${radiusKm} km for ${requestId}`,
      caseId: requestId,
      data: { donorIds: chosen.map((c) => c.donor.id), radiusKm },
    });
    return fresh;
  });
  const donorIds = chosen.map((c) => c.donor.id);
  emitChanged("donorRequest", requestId, audience(updated, donorIds));
  if (updated.state === "open") {
    await notify(donorIds, { title: `${updated.urgent ? "Urgent: " : ""}${updated.group} blood needed`, body: `Near ${updated.place.address}`, entity: "offer", entityId: requestId });
  } else if (updated.state === "no_match") {
    await notify([updated.requesterId], { title: "No donors found yet", body: `No eligible donor within ${radiusKm} km for ${requestId}. Try a blood bank.`, entity: "donorRequest", entityId: requestId });
  }
  return updated;
}

export async function respond(donor: User, offerId: string, accept: boolean) {
  const result = await db.runTransaction(async (tx) => {
    const ref = col.offers.doc(offerId);
    const offer = (await tx.get(ref)).data() as Offer | undefined;
    if (!offer || offer.donorId !== donor.id) throw forbidden();
    const requestRef = col.donorRequests.doc(offer.requestId);
    const request = (await tx.get(requestRef)).data() as DonorRequest;
    if (offer.state !== "sent" || isPast(offer.expiresAt) || request.state !== "open") {
      throw conflict("This offer has ended.", { requestState: request.state });
    }
    Object.assign(offer, { state: accept ? "accepted" : "declined", respondedAt: now() });
    tx.set(ref, offer);
    if (accept) {
      request.accepted += 1;
      if (request.accepted >= request.units) request.state = "matched";
      request.updatedAt = now();
      tx.set(requestRef, request);
    }
    audit(tx, actorOf(donor), { action: `donor.${offer.state}`, text: `${donor.name} ${offer.state} ${request.id}`, caseId: request.id, targetId: donor.id });
    return { offer, request };
  });
  const { offer, request } = result;
  emitChanged("donorRequest", request.id, audience(request, [donor.id]));
  if (accept) {
    await notify([request.requesterId], { title: "A donor accepted", body: `${donor.name} can donate for ${request.id}.`, entity: "donorRequest", entityId: request.id });
    if (request.state === "matched") await expireOffers(request.id);
  } else {
    await offerRound(request.id);
  }
  return offer;
}

/** Withdraws unanswered offers, for example when enough donors have accepted. */
async function expireOffers(requestId: string, onlyOverdue = false) {
  const open = (await list<Offer>(col.offers.where("requestId", "==", requestId))).filter(
    (o) => o.state === "sent" && (!onlyOverdue || isPast(o.expiresAt)),
  );
  for (const offer of open) {
    await db.runTransaction(async (tx) => {
      const ref = col.offers.doc(offer.id);
      if (((await tx.get(ref)).data() as Offer).state !== "sent") return;
      tx.update(ref, { state: "expired" });
      audit(tx, SYSTEM, { action: "donor.offer_expired", text: `Offer to ${offer.donorName} ended`, caseId: requestId, targetId: offer.donorId });
    });
    emitChanged("donorRequest", requestId, { users: [offer.donorId] });
  }
  return open.length;
}

async function readable(user: User, id: string) {
  const request = await find<DonorRequest>(col.donorRequests.doc(id));
  const allowed =
    request &&
    (user.role === "admin" || request.requesterId === user.id || (user.role === "hospital" && user.hospitalId && user.hospitalId === request.hospitalId));
  if (!allowed) throw forbidden();
  return request;
}

/** The requester sees a donor's phone number only after that donor accepts. */
async function withOffers(request: DonorRequest) {
  const offers = (await list<Offer>(col.offers.where("requestId", "==", request.id))).sort((a, b) => b.score - a.score);
  return {
    request,
    offers: await Promise.all(
      offers.map(async (o) => ({
        id: o.id,
        state: o.state,
        distanceKm: o.distanceKm,
        score: o.score,
        factors: o.factors,
        expiresAt: o.expiresAt,
        respondedAt: o.respondedAt,
        donorName: o.state === "accepted" ? o.donorName : "Donor",
        donorPhone: o.state === "accepted" ? (await find<User>(col.users.doc(o.donorId)))?.phone : undefined,
      })),
    ),
  };
}

export async function createDonorRequest(
  requester: User,
  input: { group: BloodGroup; units: number; place: DonorRequest["place"]; urgent: boolean; caseRef?: string },
) {
  const request = await db.runTransaction(async (tx) => {
    const number = await nextNumber(tx, "donorRequests");
    number.save();
    const record: DonorRequest = {
      id: `DR-${number.value}`,
      requesterId: requester.id,
      requesterName: requester.name,
      hospitalId: requester.hospitalId,
      ...input,
      state: "open",
      radiusKm: policy.donor.radiiKm[0]!,
      accepted: 0,
      createdAt: now(),
      updatedAt: now(),
    };
    tx.set(col.donorRequests.doc(record.id), record);
    audit(tx, actorOf(requester), { action: "donor.requested", text: `${record.units} ${record.group} requested from donors`, caseId: record.id, data: { group: record.group, units: record.units } });
    return record;
  });
  return (await offerRound(request.id)) ?? request;
}

/** Closes a request once blood has been received, and starts the donors' waiting period. */
export async function fulfilRequest(id: string, actor: Actor, donated: string[]) {
  const offers = await list<Offer>(col.offers.where("requestId", "==", id));
  const accepted = offers.filter((o) => o.state === "accepted");
  const unknown = donated.filter((d) => !accepted.some((o) => o.id === d));
  if (unknown.length) throw badRequest("Choose only donors who accepted this request.");
  const request = await db.runTransaction(async (tx) => {
    const ref = col.donorRequests.doc(id);
    const request = (await tx.get(ref)).data() as DonorRequest;
    if (["fulfilled", "cancelled"].includes(request.state)) throw conflict("This request is already closed.");
    request.state = "fulfilled";
    request.updatedAt = now();
    tx.set(ref, request);
    for (const offer of accepted.filter((o) => donated.includes(o.id))) {
      tx.update(col.users.doc(offer.donorId), { "profile.lastDonation": today() });
    }
    audit(tx, actor, { action: "donor.fulfilled", text: `${id} closed with ${donated.length} donation${donated.length === 1 ? "" : "s"}`, caseId: id, data: { offers: donated } });
    return request;
  });
  await expireOffers(id);
  emitChanged("donorRequest", id, audience(request, accepted.map((o) => o.donorId)));
  return request;
}

export const donors = Router();

donors.post("/donor-requests", signedIn, allow("patient", "hospital"), async (req, res) => {
  const input = z
    .object({
      group: s.bloodGroup,
      units: z.number().int().min(1).max(policy.order.maxUnits),
      place: s.place.optional(),
      urgent: z.boolean().default(false),
      caseRef: s.text(60).optional(),
    })
    .parse(req.body);
  const hospital = req.user.hospitalId ? await find<Hospital>(col.hospitals.doc(req.user.hospitalId)) : null;
  const place = input.place ?? (hospital ? { address: hospital.name, lat: hospital.lat, lng: hospital.lng } : null);
  if (!place) throw badRequest("Choose the hospital where the donation is needed.");
  res.status(201).json(await withOffers(await createDonorRequest(req.user, { ...input, place })));
});

donors.get("/donor-requests", signedIn, allow("patient", "hospital", "admin"), async (req, res) => {
  const { user } = req;
  const query =
    user.role === "admin"
      ? col.donorRequests
      : user.role === "hospital"
        ? col.donorRequests.where("hospitalId", "==", user.hospitalId ?? "-")
        : col.donorRequests.where("requesterId", "==", user.id);
  res.json((await list<DonorRequest>(query)).sort(byNewest));
});

donors.get("/donor-requests/:id", signedIn, allow("patient", "hospital", "admin"), async (req, res) => {
  const request = await readable(req.user, String(req.params.id));
  const events = await list<{ at: string }>(col.events.where("caseId", "==", request.id));
  res.json({ ...(await withOffers(request)), events: events.sort((a, b) => a.at.localeCompare(b.at)) });
});

donors.post("/donor-requests/:id/widen", signedIn, allow("patient", "hospital"), async (req, res) => {
  const request = await readable(req.user, String(req.params.id));
  if (request.state !== "no_match") throw conflict("Donors are still being asked.");
  await col.donorRequests.doc(request.id).update({ state: "open", radiusKm: policy.donor.radiiKm.at(-1), updatedAt: now() });
  res.json(await withOffers((await offerRound(request.id))!));
});

donors.post("/donor-requests/:id/fulfil", signedIn, allow("patient", "hospital"), async (req, res) => {
  const { donatedOfferIds } = z.object({ donatedOfferIds: z.array(s.text(120)).max(20).default([]) }).parse(req.body ?? {});
  const { id } = await readable(req.user, String(req.params.id));
  res.json(await fulfilRequest(id, actorOf(req.user), donatedOfferIds));
});

donors.post("/donor-requests/:id/cancel", signedIn, allow("patient", "hospital"), async (req, res) => {
  const { id } = await readable(req.user, String(req.params.id));
  const request = await db.runTransaction(async (tx) => {
    const ref = col.donorRequests.doc(id);
    const request = (await tx.get(ref)).data() as DonorRequest;
    if (["fulfilled", "cancelled"].includes(request.state)) throw conflict("This request is already closed.");
    Object.assign(request, { state: "cancelled", updatedAt: now() });
    tx.set(ref, request);
    audit(tx, actorOf(req.user), { action: "donor.cancelled", text: `${id} cancelled`, caseId: id });
    return request;
  });
  await expireOffers(id);
  const accepted = (await list<Offer>(col.offers.where("requestId", "==", id))).filter((o) => o.state === "accepted");
  await notify(accepted.map((o) => o.donorId), { title: "Request cancelled", body: `${id} no longer needs a donation.`, entity: "offer", entityId: id });
  emitChanged("donorRequest", id, audience(request));
  res.json(request);
});

// ---- Donor side ----

donors.get("/donor/offers", signedIn, allow("donor"), async (req, res) => {
  const offers = (await list<Offer>(col.offers.where("donorId", "==", req.user.id))).sort(byNewest);
  res.json({
    eligibility: eligibilityIssues(req.user),
    offers: await Promise.all(
      offers.slice(0, 50).map(async (o) => {
        const request = await find<DonorRequest>(col.donorRequests.doc(o.requestId));
        const contact = o.state === "accepted" && request ? await find<User>(col.users.doc(request.requesterId)) : null;
        return { ...o, requestState: request?.state, requesterName: contact?.name, requesterPhone: contact?.phone };
      }),
    ),
  });
});

donors.post("/donor/offers/:id/respond", signedIn, allow("donor"), async (req, res) => {
  const { accept } = z.object({ accept: z.boolean() }).parse(req.body);
  res.json(await respond(req.user, String(req.params.id), accept));
});

export async function sweepOffers() {
  const sent = await list<Offer>(col.offers.where("state", "==", "sent"));
  for (const requestId of new Set(sent.filter((o) => isPast(o.expiresAt)).map((o) => o.requestId))) {
    await expireOffers(requestId, true);
    await offerRound(requestId);
  }
}
