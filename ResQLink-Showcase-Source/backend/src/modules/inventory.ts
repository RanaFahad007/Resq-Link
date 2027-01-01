import { Router } from "express";
import { z } from "zod";
import { allow, signedIn } from "../auth.js";
import { policy } from "../config.js";
import { badRequest, conflict, forbidden, notFound } from "../errors.js";
import { actorOf, audit } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { distanceKm, type Point } from "../geo.js";
import { emitChanged } from "../realtime.js";
import * as s from "../schemas.js";
import { BLOOD_GROUPS, type Bank, type BloodGroup, type Lot, type User } from "../types.js";
import { newId, now, today } from "../util.js";

/** Units that can still be promised: not expired and not held for another order. */
export const availableUnits = (lot: Lot) => (lot.expiry <= today() ? 0 : Math.max(0, lot.units - lot.held));

/** Earliest expiry first, so older units are used before newer ones. */
export const usableLots = (lots: Lot[]) =>
  lots.filter((l) => availableUnits(l) > 0).sort((a, b) => a.expiry.localeCompare(b.expiry) || a.fee - b.fee);

export const lotsOf = (bankId: string, group?: BloodGroup) => {
  const query = col.lots.where("bankId", "==", bankId);
  return group ? query.where("group", "==", group) : query;
};

export async function ownBank(user: User, mustBeVerified = true) {
  const bank = user.bankId ? await find<Bank>(col.banks.doc(user.bankId)) : null;
  if (!bank) throw forbidden("Complete your blood bank profile first.");
  if (mustBeVerified && bank.status !== "verified") {
    throw forbidden("An administrator must verify your blood bank first.");
  }
  return bank;
}

export type BankResult = {
  bank: Pick<Bank, "id" | "name" | "address" | "city" | "phone" | "lat" | "lng" | "deliveryFee">;
  available: number;
  feePerUnit: number;
  total: number;
  nextExpiry: string;
  distanceKm: number;
  score: number;
  factors: { distance: number; fee: number; stock: number };
};

/** Cost of `units`, taking lots in the order they would be reserved. */
export function priceOf(lots: Lot[], units: number) {
  let left = units;
  let total = 0;
  for (const lot of usableLots(lots)) {
    const take = Math.min(left, availableUnits(lot));
    total += take * lot.fee;
    left -= take;
    if (left === 0) break;
  }
  return left === 0 ? total : null;
}

/** Ranks verified banks by usable stock, distance and fee, and returns the factors used (FR03). */
export async function searchBanks(group: BloodGroup, units: number, from: Point, radiusKm: number): Promise<BankResult[]> {
  const banks = await list<Bank>(col.banks.where("status", "==", "verified"));
  const nearby = banks
    .map((bank) => ({ bank, km: distanceKm(from, bank) }))
    .filter((b) => b.km <= radiusKm);
  const found = (
    await Promise.all(
      nearby.map(async ({ bank, km }) => {
        const lots = usableLots(await list<Lot>(lotsOf(bank.id, group)));
        const total = priceOf(lots, units);
        if (total === null) return null;
        return { bank, km, total, available: lots.reduce((n, l) => n + availableUnits(l), 0), nextExpiry: lots[0]!.expiry };
      }),
    )
  ).filter((r) => r !== null);
  const highestFee = Math.max(...found.map((r) => r.total), 1);
  const mostStock = Math.max(...found.map((r) => r.available), 1);
  const w = policy.bankSearch.weights;
  return found
    .map(({ bank, km, total, available, nextExpiry }) => {
      const factors = { distance: 1 - km / radiusKm, fee: 1 - total / highestFee, stock: available / mostStock };
      const { id, name, address, city, phone, lat, lng, deliveryFee } = bank;
      return {
        bank: { id, name, address, city, phone, lat, lng, deliveryFee },
        available,
        feePerUnit: Math.round(total / units),
        total,
        nextExpiry,
        distanceKm: km,
        score: factors.distance * w.distance + factors.fee * w.fee + factors.stock * w.stock,
        factors,
      };
    })
    .sort((a, b) => b.score - a.score);
}

export function summarise(lots: Lot[]) {
  return BLOOD_GROUPS.map((group) => {
    const own = lots.filter((l) => l.group === group);
    const usable = usableLots(own);
    const available = usable.reduce((n, l) => n + availableUnits(l), 0);
    return {
      group,
      available,
      held: own.reduce((n, l) => n + l.held, 0),
      expired: own.filter((l) => l.expiry <= today()).reduce((n, l) => n + l.units, 0),
      nextExpiry: usable[0]?.expiry ?? null,
      fee: usable[0]?.fee ?? null,
      status: available === 0 ? "out" : available < policy.lowStockUnits ? "low" : "ok",
    };
  });
}

export const inventory = Router();

inventory.get("/banks/search", signedIn, allow("patient", "hospital"), async (req, res) => {
  const q = z
    .object({
      group: s.bloodGroup,
      units: z.coerce.number().int().min(1).max(policy.order.maxUnits),
      lat: s.lat,
      lng: s.lng,
      wider: z.enum(["true", "false"]).default("false"),
    })
    .parse(req.query);
  const radiusKm = q.wider === "true" ? policy.bankSearch.widerRadiusKm : policy.bankSearch.radiusKm;
  res.json({
    radiusKm,
    canWiden: q.wider !== "true",
    results: await searchBanks(q.group, q.units, { lat: q.lat, lng: q.lng }, radiusKm),
  });
});

inventory.get("/bank/stock", signedIn, allow("bank"), async (req, res) => {
  const bank = await ownBank(req.user, false);
  const lots = await list<Lot>(lotsOf(bank.id));
  res.json({
    bank,
    summary: summarise(lots),
    lots: lots
      .filter((l) => l.units > 0)
      .map((l) => ({ ...l, available: availableUnits(l), expired: l.expiry <= today() }))
      .sort((a, b) => a.expiry.localeCompare(b.expiry)),
  });
});

const lotSchema = z.object({
  group: s.bloodGroup,
  units: z.number().int().min(1).max(999),
  expiry: s.date.refine((d) => d > today(), "Expiry must be a future date."),
  fee: z.number().int().min(0).max(100_000),
});

inventory.post("/bank/lots", signedIn, allow("bank"), async (req, res) => {
  const bank = await ownBank(req.user);
  const input = lotSchema.parse(req.body);
  const lot: Lot = { id: newId("lot"), bankId: bank.id, held: 0, createdAt: now(), ...input };
  const batch = db.batch();
  batch.set(col.lots.doc(lot.id), lot);
  audit(batch, actorOf(req.user), {
    action: "stock.added",
    text: `${bank.name} added ${lot.units} ${lot.group} units expiring ${lot.expiry}`,
    targetId: lot.id,
    bankId: bank.id,
    data: { group: lot.group, change: lot.units, fee: lot.fee },
  });
  await batch.commit();
  emitChanged("stock", bank.id, { bankId: bank.id });
  res.status(201).json(lot);
});

inventory.patch("/bank/lots/:id", signedIn, allow("bank"), async (req, res) => {
  const bank = await ownBank(req.user);
  const input = z
    .object({
      units: z.number().int().min(0).max(999),
      expiry: s.date,
      fee: z.number().int().min(0).max(100_000),
      reason: s.text(200),
    })
    .partial({ units: true, expiry: true, fee: true })
    .parse(req.body);
  const ref = col.lots.doc(String(req.params.id));
  const lot = await db.runTransaction(async (tx) => {
    const current = (await tx.get(ref)).data() as Lot | undefined;
    if (!current || current.bankId !== bank.id) throw notFound("Stock batch");
    const { reason, ...changes } = input;
    if (changes.units !== undefined && changes.units < current.held) {
      throw conflict(`${current.held} units of this batch are held for orders.`);
    }
    if (Object.keys(changes).length === 0) throw badRequest("Nothing to change.");
    const next = { ...current, ...changes };
    tx.set(ref, next);
    audit(tx, actorOf(req.user), {
      action: "stock.revised",
      text: `${bank.name} revised a ${current.group} batch: ${reason}`,
      targetId: current.id,
      bankId: bank.id,
      data: { group: current.group, change: next.units - current.units, before: { units: current.units, expiry: current.expiry, fee: current.fee } },
    });
    return next;
  });
  emitChanged("stock", bank.id, { bankId: bank.id });
  res.json(lot);
});
