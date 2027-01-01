import { Router } from "express";
import { z } from "zod";
import { allow, signedIn } from "../auth.js";
import { config, policy } from "../config.js";
import { ApiError, badRequest, conflict, forbidden, notFound } from "../errors.js";
import { type Actor, SYSTEM, actorOf, audit, nextNumber, notify } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { gateway, sandbox, sign, validSignature } from "../gateway.js";
import { emitChanged } from "../realtime.js";
import * as s from "../schemas.js";
import type { Bank, Lot, Order, Payment, Place, Reservation, User } from "../types.js";
import { byNewest, inMinutes, isPast, newId, now, today } from "../util.js";
import { availableUnits, lotsOf, ownBank, usableLots } from "./inventory.js";
import { startDelivery } from "./trips.js";

type Tx = FirebaseFirestore.Transaction;
type PlaceOrder = {
  bankId: string;
  group: Lot["group"];
  units: number;
  method: "pickup" | "delivery";
  destination?: Place;
  requisitionId: string;
  payWith: Payment["method"];
};

const audience = (o: Order) => ({ users: [o.patientId], bankId: o.bankId });

function announce(order: Order) {
  emitChanged("order", order.id, audience(order));
  emitChanged("stock", order.bankId, { bankId: order.bankId });
}

async function bankStaff(bankId: string) {
  return (await col.users.where("bankId", "==", bankId).get()).docs.map((d) => d.id);
}

/** Reads the lots behind an order's reservations. All reads must come before writes. */
async function readLots(tx: Tx, reservations: Reservation[]) {
  const lots = new Map<string, Lot>();
  for (const id of new Set(reservations.map((r) => r.lotId))) {
    const lot = (await tx.get(col.lots.doc(id))).data() as Lot | undefined;
    if (lot) lots.set(id, lot);
  }
  return lots;
}

/** Applies one reservation step to its lots and returns the updated reservations. */
function settle(tx: Tx, lots: Map<string, Lot>, reservations: Reservation[], from: Reservation["state"], to: Reservation["state"]) {
  const next = reservations.map((r) => {
    if (r.state !== from) return r;
    const lot = lots.get(r.lotId);
    if (lot) {
      if (from === "held") lot.held -= r.units; // released or committed: no longer on hold
      if (to === "committed") lot.units -= r.units;
      if (to === "returned") lot.units += r.units;
    }
    return { ...r, state: to };
  });
  for (const lot of lots.values()) tx.update(col.lots.doc(lot.id), { units: lot.units, held: lot.held });
  return next;
}

function reserve(lots: Lot[], units: number): Reservation[] | null {
  const expiresAt = inMinutes(policy.order.holdMinutes);
  const reservations: Reservation[] = [];
  let left = units;
  for (const lot of usableLots(lots)) {
    const take = Math.min(left, availableUnits(lot));
    reservations.push({ id: newId("rsv"), lotId: lot.id, units: take, expiresAt, state: "held" });
    left -= take;
    if (left === 0) return reservations;
  }
  return null;
}

/** Holds stock and opens a payment. Two buyers of the last unit cannot both succeed (N02). */
export async function placeOrder(patient: User, input: PlaceOrder) {
  if (gateway.isTest && !config.testPayments) {
    throw new ApiError(503, "payments_off", "Online payment is not available yet. Please phone the blood bank to order.");
  }
  const file = await find<{ ownerId: string }>(col.uploads.doc(input.requisitionId));
  if (!file || file.ownerId !== patient.id) throw badRequest("Upload the hospital requisition first.");
  if (input.method === "delivery" && !input.destination) throw badRequest("Choose where the blood should be delivered.");

  // Opening the payment first means the saved order always has a reference.
  // An unused reference costs nothing if the hold fails.
  const quoteLots = await list<Lot>(lotsOf(input.bankId, input.group));
  const bank = await find<Bank>(col.banks.doc(input.bankId));
  if (!bank || bank.status !== "verified") throw notFound("Blood bank");

  const draft = reserve(quoteLots, input.units);
  const amountFor = (reservations: Reservation[], lots: Lot[]) =>
    reservations.reduce((sum, r) => sum + r.units * (lots.find((l) => l.id === r.lotId)?.fee ?? 0), 0) +
    (input.method === "delivery" ? bank.deliveryFee : 0);
  const shortage = (lots: Lot[]) =>
    conflict("This bank no longer has enough units.", { available: lots.reduce((n, l) => n + availableUnits(l), 0) });
  if (!draft) throw shortage(quoteLots);
  const amount = amountFor(draft, quoteLots);
  const { ref } = await gateway.start(amount);

  const result = await db.runTransaction(async (tx) => {
    const lots = (await tx.get(lotsOf(input.bankId, input.group))).docs.map((d) => d.data() as Lot);
    const reservations = reserve(lots, input.units);
    if (!reservations) throw shortage(lots);
    if (amountFor(reservations, lots) !== amount) {
      throw conflict("The price changed while you were ordering. Check the new total and try again.");
    }
    const demandRef = col.demand.doc(`${input.bankId}_${today()}`);
    const demand = (await tx.get(demandRef)).data();
    const number = await nextNumber(tx, "orders");
    const txn = await nextNumber(tx, "payments", 100);
    number.save();
    txn.save();

    const time = now();
    const order: Order = {
      id: `OR-${number.value}`,
      patientId: patient.id,
      patientName: patient.name,
      bankId: bank.id,
      bankName: bank.name,
      group: input.group,
      units: input.units,
      method: input.method,
      destination: input.destination,
      requisitionId: input.requisitionId,
      amount,
      state: "awaiting_payment",
      reservations,
      paymentRef: ref,
      createdAt: time,
      updatedAt: time,
    };
    const payment: Payment = {
      ref,
      txnId: `TX-${txn.value}`,
      orderId: order.id,
      bankId: bank.id,
      patientId: patient.id,
      patientName: patient.name,
      amount,
      method: input.payWith,
      status: "pending",
      createdAt: time,
      updatedAt: time,
    };
    for (const r of reservations) {
      const lot = lots.find((l) => l.id === r.lotId)!;
      tx.update(col.lots.doc(lot.id), { held: lot.held + r.units });
    }
    tx.set(col.orders.doc(order.id), order);
    tx.set(col.payments.doc(ref), payment);
    tx.set(demandRef, {
      bankId: bank.id,
      date: today(),
      groups: { ...(demand?.groups ?? {}), [input.group]: (demand?.groups?.[input.group] ?? 0) + input.units },
    });
    audit(tx, actorOf(patient), {
      action: "order.stock_held",
      text: `${input.units} ${input.group} held at ${bank.name} for ${order.id}`,
      caseId: order.id,
      bankId: bank.id,
      data: { group: input.group, units: input.units, amount },
    });
    return { order, payment };
  });
  announce(result.order);
  return result;
}

/**
 * Applies the gateway's verified result. Safe to call any number of times for
 * one reference: only the first success creates a receipt and uses stock (N03).
 */
export async function applyPayment(ref: string) {
  const verified = await gateway.verify(ref);
  const outcome = await db.runTransaction(async (tx) => {
    const payment = (await tx.get(col.payments.doc(ref))).data() as Payment | undefined;
    if (!payment) throw notFound("Payment");
    const order = (await tx.get(col.orders.doc(payment.orderId))).data() as Order;
    const settled = ["paid", "reconciliation", "refund_pending", "refunded"].includes(payment.status);
    if (settled || verified.result === "pending") return { order, payment, changed: false };
    const lots = await readLots(tx, order.reservations);
    const time = now();
    const entry = { caseId: order.id, bankId: order.bankId, data: { txnId: payment.txnId, amount: payment.amount } };

    if (verified.result === "succeeded" && verified.amount !== payment.amount) {
      verified.result = "uncertain"; // never release blood against the wrong amount
    }
    if (verified.result === "succeeded" && order.state === "awaiting_payment") {
      const receiptNo = `RCPT-${payment.txnId.slice(3)}`;
      order.reservations = settle(tx, lots, order.reservations, "held", "committed");
      Object.assign(order, { state: "paid", receiptNo, updatedAt: time });
      Object.assign(payment, { status: "paid", receiptNo, updatedAt: time });
      audit(tx, SYSTEM, { action: "payment.verified", text: `Payment ${payment.txnId} verified for ${order.id}`, ...entry });
    } else if (verified.result === "succeeded") {
      // The hold already ended. The money is real, so staff must fulfil or refund it.
      Object.assign(payment, { status: "reconciliation", reason: "Paid after the stock hold ended", updatedAt: time });
      audit(tx, SYSTEM, { action: "payment.late", text: `Late payment ${payment.txnId} for ${order.id} needs review`, ...entry });
    } else if (verified.result === "uncertain") {
      if (payment.status === "uncertain") return { order, payment, changed: false };
      Object.assign(payment, { status: "uncertain", reason: "The gateway has not confirmed the result", updatedAt: time });
      audit(tx, SYSTEM, { action: "payment.uncertain", text: `Payment ${payment.txnId} is unconfirmed`, ...entry });
    } else {
      if (payment.status === "failed") return { order, payment, changed: false };
      order.reservations = settle(tx, lots, order.reservations, "held", "released");
      if (order.state === "awaiting_payment") Object.assign(order, { state: "closed_unpaid", updatedAt: time });
      Object.assign(payment, { status: "failed", reason: "Declined by the gateway", updatedAt: time });
      audit(tx, SYSTEM, { action: "payment.failed", text: `Payment ${payment.txnId} failed and the hold was released`, ...entry });
    }
    tx.set(col.orders.doc(order.id), order);
    tx.set(col.payments.doc(ref), payment);
    return { order, payment, changed: true };
  });

  if (outcome.changed) {
    const { order, payment } = outcome;
    announce(order);
    emitChanged("payment", ref, audience(order));
    if (payment.status === "paid") {
      await notify(await bankStaff(order.bankId), { title: "New paid order", body: `${order.id}: ${order.units} ${order.group} for ${order.patientName}`, entity: "order", entityId: order.id });
      await notify([order.patientId], { title: "Payment received", body: `${order.bankName} is reviewing ${order.id}.`, entity: "order", entityId: order.id });
    } else if (payment.status === "reconciliation") {
      await notify(await bankStaff(order.bankId), { title: "Late payment to review", body: `${payment.txnId} arrived after the hold on ${order.id} ended.`, entity: "order", entityId: order.id });
    } else if (payment.status === "failed") {
      await notify([order.patientId], { title: "Payment failed", body: `The units held for ${order.id} were released.`, entity: "order", entityId: order.id });
    }
  }
  return outcome;
}

/** Changes an order inside a transaction, with the lots its reservations use. */
async function changeOrder(
  id: string,
  change: (ctx: { tx: Tx; order: Order; payment: Payment; lots: Map<string, Lot> }) => void,
) {
  const order = await db.runTransaction(async (tx) => {
    const order = (await tx.get(col.orders.doc(id))).data() as Order | undefined;
    if (!order) throw notFound("Order");
    const payment = (await tx.get(col.payments.doc(order.paymentRef))).data() as Payment;
    const lots = await readLots(tx, order.reservations);
    change({ tx, order, payment, lots });
    order.updatedAt = now();
    tx.set(col.orders.doc(id), order);
    tx.set(col.payments.doc(payment.ref), payment);
    return order;
  });
  announce(order);
  emitChanged("payment", order.paymentRef, audience(order));
  return order;
}

/** Ends an unpaid hold. Uncertain payments keep theirs until someone reconciles them. */
export async function closeUnpaid(id: string, actor: Actor, reason: string) {
  return changeOrder(id, ({ tx, order, payment, lots }) => {
    if (order.state !== "awaiting_payment") throw conflict("This order can no longer be cancelled here.");
    if (payment.status === "uncertain") throw conflict("The payment result is unconfirmed. Wait for it to be reconciled.");
    order.reservations = settle(tx, lots, order.reservations, "held", "released");
    order.state = "closed_unpaid";
    order.remarks = reason;
    audit(tx, actor, { action: "order.closed_unpaid", text: `${order.id} closed: ${reason}`, caseId: order.id, bankId: order.bankId });
  });
}

/** Sends a paid order to refund and records what happened to its units. */
export async function refundOrder(id: string, actor: Actor, reason: string, disposition: "returned" | "discarded") {
  const order = await changeOrder(id, ({ tx, order, payment, lots }) => {
    if (order.state !== "paid" && order.state !== "confirmed") throw conflict("Only a paid order can be refunded.");
    order.reservations = settle(tx, lots, order.reservations, "committed", disposition);
    order.state = "refund_pending";
    order.remarks = reason;
    Object.assign(payment, { status: "refund_pending", reason, updatedAt: now() });
    audit(tx, actor, { action: "order.refund_requested", text: `${order.id} refund requested: ${reason}`, caseId: order.id, bankId: order.bankId, data: { units: disposition } });
  });
  await gateway.requestRefund(order.paymentRef);
  await notify([order.patientId], { title: "Refund started", body: `${order.id}: ${reason}`, entity: "order", entityId: id });
  return order;
}

/** A refund stays pending until the provider confirms it. */
export async function checkRefund(ref: string) {
  const payment = await find<Payment>(col.payments.doc(ref));
  if (!payment) throw notFound("Payment");
  if (payment.status !== "refund_pending" || !(await gateway.refundConfirmed(ref))) return payment;
  let refunded = false;
  await changeOrder(payment.orderId, ({ tx, order, payment: p }) => {
    refunded = p.status === "refund_pending";
    if (!refunded) return;
    Object.assign(p, { status: "refunded", updatedAt: now() });
    if (order.state === "refund_pending") order.state = "refunded";
    audit(tx, SYSTEM, { action: "payment.refunded", text: `Refund of ${p.txnId} confirmed`, caseId: order.id, bankId: order.bankId, data: { amount: p.amount } });
  });
  if (refunded) {
    await notify([payment.patientId], { title: "Refund confirmed", body: `PKR ${payment.amount} for ${payment.orderId}.`, entity: "order", entityId: payment.orderId });
  }
  return (await find<Payment>(col.payments.doc(ref)))!;
}

/** Called when a blood delivery trip moves, so the order follows it. */
export async function deliveryMoved(orderId: string, stage: "out_for_delivery" | "delivered", actor: Actor) {
  const order = await changeOrder(orderId, ({ tx, order }) => {
    if (order.state !== "confirmed") return;
    order.deliveryStage = stage;
    if (stage === "delivered") {
      order.state = "fulfilled";
      order.receivedBy = order.destination?.address;
    }
    audit(tx, actor, {
      action: stage === "delivered" ? "order.fulfilled" : "order.out_for_delivery",
      text: stage === "delivered" ? `${order.id} delivered` : `${order.id} is out for delivery`,
      caseId: order.id,
      bankId: order.bankId,
    });
  });
  await notify([order.patientId], {
    title: stage === "delivered" ? "Blood delivered" : "Blood is on the way",
    body: `${order.id}: ${order.units} ${order.group}`,
    entity: "order",
    entityId: orderId,
  });
}

async function readable(user: User, id: string) {
  const order = await find<Order>(col.orders.doc(id));
  const allowed =
    order &&
    (user.role === "admin" || order.patientId === user.id || (user.role === "bank" && user.bankId === order.bankId));
  // N01: the denial carries no requisition, location or hint that the order exists.
  if (!allowed) throw forbidden();
  return order;
}

async function ownOrder(user: User, id: string) {
  const bank = await ownBank(user);
  const order = await readable(user, id);
  if (order.bankId !== bank.id) throw forbidden();
  return order;
}

export const orders = Router();

orders.post("/orders", signedIn, allow("patient"), async (req, res) => {
  const input = z
    .object({
      bankId: s.text(60),
      group: s.bloodGroup,
      units: z.number().int().min(1).max(policy.order.maxUnits),
      method: z.enum(["pickup", "delivery"]),
      destination: s.place.optional(),
      requisitionId: s.text(60),
      payWith: z.enum(["jazzcash", "easypaisa", "card"]),
    })
    .parse(req.body);
  const { order, payment } = await placeOrder(req.user, input);
  res.status(201).json({ order, payment, gateway: { name: gateway.name, isTest: gateway.isTest } });
});

orders.get("/orders", signedIn, allow("patient", "bank", "admin"), async (req, res) => {
  const { user } = req;
  const query =
    user.role === "admin"
      ? col.orders
      : user.role === "bank"
        ? col.orders.where("bankId", "==", (await ownBank(user)).id)
        : col.orders.where("patientId", "==", user.id);
  res.json((await list<Order>(query)).sort(byNewest));
});

orders.get("/orders/:id", signedIn, allow(), async (req, res) => {
  const order = await readable(req.user, String(req.params.id));
  const [payment, events] = await Promise.all([
    find<Payment>(col.payments.doc(order.paymentRef)),
    list<{ at: string }>(col.events.where("caseId", "==", order.id)),
  ]);
  res.json({ order, payment, events: events.sort((a, b) => a.at.localeCompare(b.at)) });
});

orders.post("/orders/:id/cancel", signedIn, allow("patient"), async (req, res) => {
  const order = await readable(req.user, String(req.params.id));
  res.json(await closeUnpaid(order.id, actorOf(req.user), "Cancelled by the patient"));
});

orders.post("/orders/:id/approve", signedIn, allow("bank"), async (req, res) => {
  const { remarks } = z.object({ remarks: z.string().trim().max(300).optional() }).parse(req.body ?? {});
  const { id } = await ownOrder(req.user, String(req.params.id));
  const order = await changeOrder(id, ({ tx, order }) => {
    if (order.state !== "paid") throw conflict("Only a paid order can be approved.");
    order.state = "confirmed";
    if (remarks) order.remarks = remarks;
    if (order.method === "delivery") order.deliveryStage = "preparing";
    audit(tx, actorOf(req.user), { action: "order.confirmed", text: `${order.bankName} approved ${order.id}`, caseId: order.id, bankId: order.bankId });
  });
  await notify([order.patientId], {
    title: "Order approved",
    body: order.method === "delivery" ? `${order.id} is being prepared for delivery.` : `Collect ${order.id} from ${order.bankName}.`,
    entity: "order",
    entityId: id,
  });
  res.json(order);
});

const refundSchema = z.object({ reason: s.text(300), units: z.enum(["returned", "discarded"]).default("returned") });

/** Used both to reject a paid order and to record a failed handover. */
orders.post("/orders/:id/refund", signedIn, allow("bank"), async (req, res) => {
  const { reason, units } = refundSchema.parse(req.body);
  const order = await ownOrder(req.user, String(req.params.id));
  if (order.deliveryStage === "out_for_delivery") throw conflict("This order is with the courier. Wait for the delivery to finish.");
  res.json(await refundOrder(order.id, actorOf(req.user), reason, units));
});

orders.post("/orders/:id/handover", signedIn, allow("bank"), async (req, res) => {
  const { receivedBy } = z.object({ receivedBy: s.text(120) }).parse(req.body);
  const { id } = await ownOrder(req.user, String(req.params.id));
  const order = await changeOrder(id, ({ tx, order }) => {
    if (order.state !== "confirmed" || order.method !== "pickup") throw conflict("This order is not ready for collection.");
    order.state = "fulfilled";
    order.receivedBy = receivedBy;
    audit(tx, actorOf(req.user), { action: "order.fulfilled", text: `${order.id} collected by ${receivedBy}`, caseId: id, bankId: order.bankId });
  });
  await notify([order.patientId], { title: "Order collected", body: `${id} was handed to ${receivedBy}.`, entity: "order", entityId: id });
  res.json(order);
});

orders.post("/orders/:id/dispatch", signedIn, allow("bank"), async (req, res) => {
  const order = await ownOrder(req.user, String(req.params.id));
  const bank = await ownBank(req.user);
  if (order.state !== "confirmed" || order.method !== "delivery" || !order.destination) {
    throw conflict("This order is not ready for delivery.");
  }
  const trip = await startDelivery(req.user, order, bank);
  res.status(201).json(trip);
});

// ---- Payments ----

/** Gateway callback. The signature proves the sender; the result is then verified with the gateway. */
orders.post("/payments/callback", async (req, res) => {
  const { ref, signature } = z.object({ ref: s.text(100), signature: s.text(200) }).parse(req.body);
  if (!validSignature(ref, signature)) throw forbidden("Invalid signature.");
  const { payment } = await applyPayment(ref);
  res.json({ status: payment.status });
});

/** The test gateway's approval step, standing in for the provider's own checkout page. */
orders.post("/sandbox/:ref/authorise", signedIn, allow("patient"), async (req, res) => {
  const ref = String(req.params.ref);
  const { result } = z.object({ result: z.enum(["succeeded", "failed", "uncertain"]) }).parse(req.body);
  const payment = await find<Payment>(col.payments.doc(ref));
  if (!payment || payment.patientId !== req.user.id) throw forbidden();
  if (payment.status !== "pending") throw conflict("This payment has already been processed.");
  await sandbox.authorise(ref, result);
  if (!validSignature(ref, sign(ref))) throw badRequest("CALLBACK_SECRET is not set on the server.");
  const applied = await applyPayment(ref);
  res.json({ order: applied.order, payment: applied.payment });
});

orders.get("/payments", signedIn, allow("bank", "admin"), async (req, res) => {
  const query =
    req.user.role === "admin" ? col.payments : col.payments.where("bankId", "==", (await ownBank(req.user)).id);
  res.json((await list<Payment>(query)).sort(byNewest));
});

/** Staff resolve uncertain and late payments here (UC09 and Figure 2.3). */
orders.post("/payments/:ref/reconcile", signedIn, allow("bank"), async (req, res) => {
  const ref = String(req.params.ref);
  const { action } = z.object({ action: z.enum(["recheck", "mark_failed", "refund", "fulfil"]) }).parse(req.body);
  const bank = await ownBank(req.user);
  const payment = await find<Payment>(col.payments.doc(ref));
  if (!payment || payment.bankId !== bank.id) throw forbidden();
  const actor = actorOf(req.user);

  if (action === "recheck") {
    if (payment.status === "refund_pending") await checkRefund(ref);
    else await applyPayment(ref);
  } else if (action === "mark_failed") {
    if (payment.status !== "uncertain") throw conflict("This payment is not waiting for confirmation.");
    if (gateway.isTest) await sandbox.authorise(ref, "failed");
    await applyPayment(ref);
  } else {
    if (payment.status !== "reconciliation") throw conflict("This payment does not need reconciliation.");
    if (action === "refund") {
      await changeOrder(payment.orderId, ({ tx, order, payment: p }) => {
        if (p.status !== "reconciliation") throw conflict("This payment was already handled.");
        order.state = "refund_pending";
        Object.assign(p, { status: "refund_pending", updatedAt: now() });
        audit(tx, actor, { action: "order.refund_requested", text: `Late payment ${p.txnId} is being refunded`, caseId: order.id, bankId: bank.id });
      });
      await gateway.requestRefund(ref);
    } else {
      await fulfilLate(payment, actor);
    }
  }
  res.json(await find<Payment>(col.payments.doc(ref)));
});

/** Takes fresh stock for an order whose payment arrived after its hold ended. */
async function fulfilLate(payment: Payment, actor: Actor) {
  const order = await db.runTransaction(async (tx) => {
    const order = (await tx.get(col.orders.doc(payment.orderId))).data() as Order;
    const current = (await tx.get(col.payments.doc(payment.ref))).data() as Payment;
    if (current.status !== "reconciliation") throw conflict("This payment was already handled.");
    const lots = (await tx.get(lotsOf(order.bankId, order.group))).docs.map((d) => d.data() as Lot);
    const fresh = reserve(lots, order.units);
    if (!fresh) throw conflict("There are no longer enough units. Refund this payment instead.");
    for (const r of fresh) {
      const lot = lots.find((l) => l.id === r.lotId)!;
      tx.update(col.lots.doc(lot.id), { units: lot.units - r.units });
    }
    const receiptNo = `RCPT-${current.txnId.slice(3)}`;
    order.reservations = [...order.reservations, ...fresh.map((r) => ({ ...r, state: "committed" as const }))];
    Object.assign(order, { state: "paid", receiptNo, updatedAt: now() });
    Object.assign(current, { status: "paid", receiptNo, updatedAt: now() });
    tx.set(col.orders.doc(order.id), order);
    tx.set(col.payments.doc(current.ref), current);
    audit(tx, actor, { action: "payment.reconciled", text: `Late payment ${current.txnId} matched to ${order.id}`, caseId: order.id, bankId: order.bankId });
    return order;
  });
  announce(order);
}

/** Runs on a timer: ends expired holds and follows up refunds. */
export async function sweepOrders() {
  const waiting = await list<Order>(col.orders.where("state", "==", "awaiting_payment"));
  for (const order of waiting) {
    if (!order.reservations.every((r) => isPast(r.expiresAt))) continue;
    const payment = await find<Payment>(col.payments.doc(order.paymentRef));
    if (payment?.status === "uncertain") continue;
    await closeUnpaid(order.id, SYSTEM, "Payment time expired").catch((e) => console.error("Hold sweep:", order.id, e.message));
  }
  for (const payment of await list<Payment>(col.payments.where("status", "==", "refund_pending"))) {
    await checkRefund(payment.ref).catch((e) => console.error("Refund sweep:", payment.ref, e.message));
  }
}
