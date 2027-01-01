import { Router } from "express";
import { z } from "zod";
import { allow, signedIn } from "../auth.js";
import { badRequest, conflict, forbidden } from "../errors.js";
import { actorOf, audit } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { emitChanged } from "../realtime.js";
import * as s from "../schemas.js";
import type { DonorRequest, Hospital, Order, Trip, User } from "../types.js";
import { byNewest, newId, now } from "../util.js";

export type HospitalReceipt = {
  id: string;
  hospitalId: string;
  hospitalName: string;
  reference: string;
  kind: "patient" | "blood";
  receivedBy: string;
  note?: string;
  state: "matched" | "unreconciled";
  createdAt: string;
};

async function ownHospital(user: User) {
  const hospital = user.hospitalId ? await find<Hospital>(col.hospitals.doc(user.hospitalId)) : null;
  if (!hospital) throw forbidden("Your account is not linked to a hospital.");
  return hospital;
}

/** Does this reference belong to a case coming to this hospital? */
async function matches(reference: string, hospital: Hospital) {
  const near = (p?: { lat: number; lng: number }) =>
    Boolean(p && Math.abs(p.lat - hospital.lat) < 0.005 && Math.abs(p.lng - hospital.lng) < 0.005);
  if (reference.startsWith("RQ-")) {
    const trip = await find<Trip>(col.trips.doc(reference));
    return Boolean(trip && (trip.hospitalId === hospital.id || near(trip.destination)));
  }
  if (reference.startsWith("OR-")) {
    const order = await find<Order>(col.orders.doc(reference));
    return Boolean(order && near(order.destination));
  }
  if (reference.startsWith("DR-")) {
    const request = await find<DonorRequest>(col.donorRequests.doc(reference));
    return Boolean(request && (request.hospitalId === hospital.id || near(request.place)));
  }
  return false;
}

export const hospital = Router();

hospital.get("/hospitals", signedIn, allow(), async (_req, res) => {
  res.json((await list<Hospital>(col.hospitals)).sort((a, b) => a.name.localeCompare(b.name)));
});

hospital.get("/hospital/receipts", signedIn, allow("hospital"), async (req, res) => {
  const own = await ownHospital(req.user);
  res.json((await list<HospitalReceipt>(col.receipts.where("hospitalId", "==", own.id))).sort(byNewest));
});

/** UC14: records arrival of a patient or blood. Unknown references stay open to reconcile. */
hospital.post("/hospital/receipts", signedIn, allow("hospital"), async (req, res) => {
  const own = await ownHospital(req.user);
  const input = z
    .object({
      reference: z.string().trim().toUpperCase().min(1).max(40),
      kind: z.enum(["patient", "blood"]),
      receivedBy: s.text(120),
      note: z.string().trim().max(500).optional(),
    })
    .parse(req.body);
  const matched = await matches(input.reference, own);
  const receipt: HospitalReceipt = {
    id: newId("hr"),
    hospitalId: own.id,
    hospitalName: own.name,
    state: matched ? "matched" : "unreconciled",
    createdAt: now(),
    ...input,
  };
  const batch = db.batch();
  batch.set(col.receipts.doc(receipt.id), receipt);
  audit(batch, actorOf(req.user), {
    action: matched ? "hospital.received" : "hospital.unreconciled",
    text: `${own.name} recorded ${input.kind === "blood" ? "blood" : "a patient"} for ${input.reference}${matched ? "" : " (reference not matched)"}`,
    caseId: matched ? input.reference : undefined,
    targetId: receipt.id,
  });
  await batch.commit();
  emitChanged("receipt", receipt.id, { hospitalId: own.id });
  res.status(201).json(receipt);
});

hospital.post("/hospital/receipts/:id/reconcile", signedIn, allow("hospital"), async (req, res) => {
  const own = await ownHospital(req.user);
  const reference = z.object({ reference: z.string().trim().toUpperCase().min(1).max(40) }).parse(req.body).reference;
  const receipt = await find<HospitalReceipt>(col.receipts.doc(String(req.params.id)));
  if (!receipt || receipt.hospitalId !== own.id) throw forbidden();
  if (receipt.state === "matched") throw conflict("This receipt is already matched.");
  if (!(await matches(reference, own))) throw badRequest("That reference does not belong to a case at this hospital.");
  const batch = db.batch();
  batch.update(col.receipts.doc(receipt.id), { reference, state: "matched" });
  audit(batch, actorOf(req.user), { action: "hospital.reconciled", text: `${own.name} matched a receipt to ${reference}`, caseId: reference, targetId: receipt.id });
  await batch.commit();
  res.json({ ...receipt, reference, state: "matched" });
});
