import { spawn } from "node:child_process";
import path from "node:path";
import { Router } from "express";
import { allow, signedIn } from "../auth.js";
import { config, policy } from "../config.js";
import { ApiError } from "../errors.js";
import { type Actor, SYSTEM, actorOf, auditNow, notify, notifyRole } from "../events.js";
import { col, find, list } from "../firebase.js";
import { emitChanged } from "../realtime.js";
import { BLOOD_GROUPS, type Bank, type BloodGroup, type Lot, type User } from "../types.js";
import { now } from "../util.js";
import { eligibilityIssues } from "./donors.js";
import { lotsOf, ownBank, summarise } from "./inventory.js";

type GroupResult = {
  status: "ok" | "insufficient_history";
  days: number;
  forecast?: number;
  mae?: number;
  baselineMae?: number;
  halfLifeDays?: number;
  evaluatedPeriods?: number;
};
type Demand = { bankId: string; date: string; groups: Partial<Record<BloodGroup, number>>; synthetic?: boolean };

export type Forecast = {
  bankId: string;
  at: string;
  horizonDays: number;
  usesSampleHistory: boolean;
  groups: (GroupResult & { group: BloodGroup; stock: number; gap: number | null; risk: "high" | "medium" | "low" | "unknown" })[];
};

export function runPython(input: object): Promise<{ groups: Record<string, GroupResult> }> {
  return new Promise((resolve, reject) => {
    const unavailable = (detail: string) => {
      console.error("Forecast job:", detail);
      reject(new ApiError(503, "forecast_unavailable", "The forecast job could not run. Check the PYTHON setting."));
    };
    const child = spawn(config.python, [path.resolve("forecast/forecast.py")], { timeout: 30_000 });
    let out = "";
    let err = "";
    child.stdout.on("data", (d) => (out += d));
    child.stderr.on("data", (d) => (err += d));
    child.stdin.on("error", () => {}); // reported by "error" or "close" below
    child.on("error", (e) => unavailable(e.message));
    child.on("close", (code) => {
      if (code !== 0) return unavailable(err || `exit code ${code}`);
      try {
        resolve(JSON.parse(out));
      } catch {
        unavailable("unreadable output");
      }
    });
    child.stdin.end(JSON.stringify(input));
  });
}

/** One value per calendar day up to yesterday. Days without requests count as zero. */
export function dailySeries(rows: Demand[]): Record<BloodGroup, number[]> {
  const byDate = new Map(rows.map((r) => [r.date, r.groups]));
  const first = rows.map((r) => r.date).sort()[0];
  const series = Object.fromEntries(BLOOD_GROUPS.map((g) => [g, [] as number[]])) as Record<BloodGroup, number[]>;
  if (!first) return series;
  const yesterday = Date.parse(now().slice(0, 10)) - 86_400_000;
  for (let d = Date.parse(first); d <= yesterday; d += 86_400_000) {
    const groups = byDate.get(new Date(d).toISOString().slice(0, 10));
    for (const g of BLOOD_GROUPS) series[g].push(groups?.[g] ?? 0);
  }
  return series;
}

export async function forecastBank(bank: Bank, actor: Actor) {
  const [rows, lots] = await Promise.all([
    list<Demand>(col.demand.where("bankId", "==", bank.id)),
    list<Lot>(lotsOf(bank.id)),
  ]);
  const { groups } = await runPython({
    horizon: policy.forecast.horizonDays,
    minHistory: policy.forecast.minHistoryDays,
    series: dailySeries(rows),
  });
  const stock = new Map(summarise(lots).map((s) => [s.group, s.available]));
  const forecast: Forecast = {
    bankId: bank.id,
    at: now(),
    horizonDays: policy.forecast.horizonDays,
    usesSampleHistory: rows.some((r) => r.synthetic),
    groups: BLOOD_GROUPS.map((group) => {
      const result = groups[group]!;
      const available = stock.get(group) ?? 0;
      const need = result.forecast;
      return {
        group,
        ...result,
        stock: available,
        gap: need === undefined ? null : Math.max(0, need - available),
        risk: need === undefined ? "unknown" : available < need ? "high" : available < need * 1.25 ? "medium" : "low",
      };
    }),
  };
  await col.forecasts.doc(bank.id).set(forecast);
  const short = forecast.groups.filter((g) => g.risk === "high");
  await auditNow(actor, {
    action: "forecast.run",
    text: `Forecast for ${bank.name}: ${short.length ? `shortage risk in ${short.map((g) => g.group).join(", ")}` : "no shortage expected"}`,
    targetId: bank.id,
    bankId: bank.id,
  });
  if (short.length) await alertShortage(bank, short.map((g) => g.group));
  emitChanged("forecast", bank.id, { bankId: bank.id });
  return forecast;
}

/** Tells bank staff, administrators and eligible donors of the same group. */
async function alertShortage(bank: Bank, groups: BloodGroup[]) {
  const message = {
    title: "Blood shortage expected",
    body: `${bank.name} may run short of ${groups.join(", ")} in the next ${policy.forecast.horizonDays} days.`,
    entity: "forecast",
    entityId: bank.id,
  };
  await notify([bank.ownerId], message);
  await notifyRole("admin", message);
  const donors = (await list<User>(col.users.where("role", "==", "donor"))).filter(
    (u) =>
      u.status === "active" &&
      u.verified &&
      u.profile.available !== false &&
      u.profile.bloodGroup &&
      groups.includes(u.profile.bloodGroup) &&
      u.profile.city?.toLowerCase() === bank.city.toLowerCase() &&
      eligibilityIssues(u).length === 0,
  );
  await notify(donors.map((d) => d.id), { ...message, body: `${bank.name} expects to need your blood group soon. Consider donating.` });
}

export const forecast = Router();

forecast.get("/bank/forecast", signedIn, allow("bank"), async (req, res) => {
  const bank = await ownBank(req.user);
  res.json(await find<Forecast>(col.forecasts.doc(bank.id)));
});

forecast.post("/bank/forecast", signedIn, allow("bank"), async (req, res) => {
  res.json(await forecastBank(await ownBank(req.user), actorOf(req.user)));
});

forecast.get("/admin/forecasts", signedIn, allow("admin"), async (_req, res) => {
  const [items, banks] = await Promise.all([list<Forecast>(col.forecasts), list<Bank>(col.banks)]);
  res.json(items.map((f) => ({ ...f, bankName: banks.find((b) => b.id === f.bankId)?.name ?? f.bankId })));
});

/** Scheduled once a day by the server (UC13). */
export async function forecastAll() {
  for (const bank of await list<Bank>(col.banks.where("status", "==", "verified"))) {
    await forecastBank(bank, SYSTEM).catch((e) => console.error("Forecast:", bank.name, e.message));
  }
}
