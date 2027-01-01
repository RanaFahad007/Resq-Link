import type { Server } from "node:http";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { col } from "../src/firebase.js";
import { sandbox, sign } from "../src/gateway.js";
import { sweepOrders } from "../src/modules/orders.js";
import type { Order } from "../src/types.js";
import { HOSPITAL, bankWith, call, clearDatabase, driverAt, lot, member, order, startServer } from "./helpers.js";

let server: Server;
beforeAll(async () => {
  await clearDatabase();
  server = await startServer();
});
afterAll(() => server.close());

const pay = (patient: Awaited<ReturnType<typeof member>>, ref: string, result = "succeeded") =>
  patient.call("POST", `/sandbox/${ref}/authorise`, { result });
const callback = (ref: string, signature = sign(ref)) => call("POST", "/payments/callback", { ref, signature });
const expireHold = async (id: string) => {
  const ref = col.orders.doc(id);
  const data = (await ref.get()).data() as Order;
  await ref.update({ reservations: data.reservations.map((r) => ({ ...r, expiresAt: "2020-01-01T00:00:00.000Z" })) });
};

describe("access (N01)", () => {
  it("denies another person's order without revealing anything about it", async () => {
    const { bank } = await bankWith([{ group: "O+", units: 5 }]);
    const owner = await member("patient");
    const { body } = await order(owner, bank.id, "O+", 1);
    const otherBank = await bankWith([{ group: "O+", units: 5 }]);
    for (const other of [await member("donor"), await member("patient"), otherBank.staff]) {
      const denied = await other.call("GET", `/orders/${body.order.id}`);
      expect(denied.status).toBe(403);
      expect(Object.keys(denied.body)).toEqual(["error"]);
      expect(JSON.stringify(denied.body)).not.toMatch(new RegExp(`${body.order.requisitionId}|${owner.user.name}|lat`));
      expect((await other.call("GET", `/uploads/${body.order.requisitionId}`)).status).toBe(404);
    }
    expect((await owner.call("GET", `/uploads/${body.order.requisitionId}`)).status).toBe(200);
  });
});

describe("stock holds (N02)", () => {
  it("lets only one of many simultaneous buyers hold the last unit", async () => {
    const { bank, lots } = await bankWith([{ group: "AB-", units: 1 }]);
    const buyers = await Promise.all(Array.from({ length: 5 }, () => member("patient")));
    const replies = await Promise.all(buyers.map((b) => order(b, bank.id, "AB-", 1)));
    expect(replies.map((r) => r.status).sort()).toEqual([201, 409, 409, 409, 409]);
    expect(replies.find((r) => r.status === 409)!.body.error.details.available).toBe(0);
    expect(await lot(lots[0]!.id)).toMatchObject({ units: 1, held: 1 });
  });

  it("uses the earliest expiry first and can span batches", async () => {
    const { bank, lots } = await bankWith([
      { group: "B-", units: 3, expiry: "2099-06-01", fee: 2000 },
      { group: "B-", units: 2, expiry: "2099-01-01", fee: 1000 },
    ]);
    const { body } = await order(await member("patient"), bank.id, "B-", 3);
    expect(body.order.reservations.map((r: any) => [r.lotId, r.units])).toEqual([[lots[1]!.id, 2], [lots[0]!.id, 1]]);
    expect(body.order.amount).toBe(4000);
  });
});

describe("payments (N03)", () => {
  it("keeps one receipt and commits stock once when the notice repeats", async () => {
    const { bank, lots } = await bankWith([{ group: "A+", units: 5 }]);
    const { body } = await order(await member("patient"), bank.id, "A+", 2);
    await sandbox.authorise(body.payment.ref, "succeeded");
    const replies = await Promise.all([1, 2, 3].map(() => callback(body.payment.ref)));
    expect(replies.every((r) => r.body.status === "paid")).toBe(true);
    expect(await lot(lots[0]!.id)).toMatchObject({ units: 3, held: 0 });
    const events = await col.events.where("caseId", "==", body.order.id).get();
    expect(events.docs.filter((d) => d.data().action === "payment.verified")).toHaveLength(1);
  });

  it("rejects forged notices, and never trusts a notice without verifying it", async () => {
    const { bank, lots } = await bankWith([{ group: "A+", units: 5 }]);
    const { body } = await order(await member("patient"), bank.id, "A+", 1);
    expect((await callback(body.payment.ref, "0".repeat(64))).status).toBe(403);
    expect((await callback(body.payment.ref)).body.status).toBe("pending"); // gateway says not paid
    expect(await lot(lots[0]!.id)).toMatchObject({ units: 5, held: 1 });
  });

  it("releases the hold when payment fails or time runs out", async () => {
    const { bank, lots } = await bankWith([{ group: "A+", units: 5 }]);
    const patient = await member("patient");
    const failed = (await order(patient, bank.id, "A+", 2)).body;
    expect((await pay(patient, failed.payment.ref, "failed")).body.order.state).toBe("closed_unpaid");
    const expired = (await order(patient, bank.id, "A+", 2)).body;
    await expireHold(expired.order.id);
    await sweepOrders();
    expect((await patient.call("GET", `/orders/${expired.order.id}`)).body.order.state).toBe("closed_unpaid");
    expect(await lot(lots[0]!.id)).toMatchObject({ units: 5, held: 0 });
  });

  it("keeps an uncertain payment's hold until staff reconcile it", async () => {
    const { bank, staff, lots } = await bankWith([{ group: "A+", units: 5 }]);
    const patient = await member("patient");
    const { body } = await order(patient, bank.id, "A+", 1);
    await pay(patient, body.payment.ref, "uncertain");
    await expireHold(body.order.id);
    await sweepOrders();
    expect(await lot(lots[0]!.id)).toMatchObject({ held: 1 });
    await sandbox.authorise(body.payment.ref, "succeeded");
    expect((await staff.call("POST", `/payments/${body.payment.ref}/reconcile`, { action: "recheck" })).body.status).toBe("paid");
  });

  it("sends a late payment to reconciliation, where it can be fulfilled or refunded", async () => {
    const { bank, staff, lots } = await bankWith([{ group: "A+", units: 3 }]);
    const patient = await member("patient");
    const late = async () => {
      const { body } = await order(patient, bank.id, "A+", 1);
      await patient.call("POST", `/orders/${body.order.id}/cancel`);
      await sandbox.authorise(body.payment.ref, "succeeded");
      expect((await callback(body.payment.ref)).body.status).toBe("reconciliation");
      return body;
    };
    const first = await late();
    expect((await staff.call("POST", `/payments/${first.payment.ref}/reconcile`, { action: "fulfil" })).body.status).toBe("paid");
    expect(await lot(lots[0]!.id)).toMatchObject({ units: 2, held: 0 });
    const second = await late();
    await staff.call("POST", `/payments/${second.payment.ref}/reconcile`, { action: "refund" });
    await sweepOrders();
    expect((await patient.call("GET", `/orders/${second.order.id}`)).body.payment.status).toBe("refunded");
    expect(await lot(lots[0]!.id)).toMatchObject({ units: 2, held: 0 });
  });
});

describe("fulfilment and refunds (FR08-09, N05)", () => {
  it("records every step of a collected order with time, order and actor", async () => {
    const { bank, staff } = await bankWith([{ group: "O+", units: 5 }]);
    const patient = await member("patient");
    const { body } = await order(patient, bank.id, "O+", 1);
    const id = body.order.id;
    expect((await staff.call("POST", `/orders/${id}/approve`, {})).status).toBe(409); // not paid yet
    await pay(patient, body.payment.ref);
    expect((await patient.call("POST", `/orders/${id}/approve`, {})).status).toBe(403);
    await staff.call("POST", `/orders/${id}/approve`, {});
    expect((await staff.call("POST", `/orders/${id}/handover`, { receivedBy: "Areeba" })).body.state).toBe("fulfilled");

    const admin = await member("admin");
    const trail = (await admin.call("GET", `/admin/cases/${id}`)).body.events;
    expect(trail.map((e: any) => e.action)).toEqual(["order.stock_held", "payment.verified", "order.confirmed", "order.fulfilled"]);
    expect(trail.every((e: any) => e.at && e.caseId === id && e.actorId)).toBe(true);
  });

  it("refunds a rejected order and returns or discards its units", async () => {
    const { bank, staff, lots } = await bankWith([{ group: "O+", units: 5 }]);
    const patient = await member("patient");
    for (const [units, left] of [["returned", 5], ["discarded", 4]] as const) {
      const { body } = await order(patient, bank.id, "O+", 1);
      await pay(patient, body.payment.ref);
      const refund = { reason: "Requisition unreadable", units };
      expect((await staff.call("POST", `/orders/${body.order.id}/refund`, refund)).body.state).toBe("refund_pending");
      expect((await staff.call("POST", `/orders/${body.order.id}/refund`, refund)).status).toBe(409);
      await sweepOrders();
      await sweepOrders();
      expect((await patient.call("GET", `/orders/${body.order.id}`)).body.order.state).toBe("refunded");
      expect(await lot(lots[0]!.id)).toMatchObject({ units: left, held: 0 });
    }
  });

  it("delivers by courier and closes the order on arrival", async () => {
    const { bank, staff } = await bankWith([{ group: "O+", units: 5 }]);
    const patient = await member("patient");
    const courier = await driverAt(31.5, 74.33, "courier");
    const { body } = await order(patient, bank.id, "O+", 1, { method: "delivery", destination: HOSPITAL });
    expect(body.order.amount).toBe(1800);
    await pay(patient, body.payment.ref);
    await staff.call("POST", `/orders/${body.order.id}/approve`, {});
    const trip = (await staff.call("POST", `/orders/${body.order.id}/dispatch`)).body;
    expect((await staff.call("POST", `/orders/${body.order.id}/dispatch`)).status).toBe(409);
    await courier.call("POST", `/trips/${trip.id}/accept`);
    for (const to of ["at_pickup", "on_the_way"]) await courier.call("POST", `/trips/${trip.id}/advance`, { to });
    expect((await patient.call("GET", `/orders/${body.order.id}`)).body.order.deliveryStage).toBe("out_for_delivery");
    expect((await staff.call("POST", `/orders/${body.order.id}/refund`, { reason: "x" })).status).toBe(409);
    await courier.call("POST", `/trips/${trip.id}/advance`, { to: "completed" });
    expect((await patient.call("GET", `/orders/${body.order.id}`)).body.order.state).toBe("fulfilled");
  });

  it("needs a real requisition file that belongs to the patient", async () => {
    const { bank } = await bankWith([{ group: "O+", units: 5 }]);
    const [a, b] = [await member("patient"), await member("patient")];
    const mine = (await order(a, bank.id, "O+", 1)).body.order.requisitionId;
    expect((await order(b, bank.id, "O+", 1, { requisitionId: mine })).status).toBe(400);
    const form = new FormData();
    form.set("file", new Blob(["<script>alert(1)</script>"], { type: "image/png" }), "x.png");
    expect((await a.call("POST", "/uploads", form)).status).toBe(400);
  });
});
