"use client";
import Link from "next/link";
import { useState } from "react";
import { Columns, Donut, LineChart } from "@/components/charts";
import type { Section } from "@/components/shell";
import { Facts, Form, Heading, Modal, Panel, Ready, Stat, Status, Steps, Table } from "@/components/ui";
import { call } from "@/lib/api";
import { day, daysFrom, group, isoDay, money, plain, when } from "@/lib/format";
import { useAction, useLive, useSession } from "@/lib/session";
import { type AuditEvent, type Forecast, GROUPS, type Lot, type Order, type Payment, type Stock, type Trip } from "@/lib/types";
import { Document, Profile, Timeline, TripCard, groupOptions } from "./shared";

/** Until an administrator verifies the bank, only the profile is useful. */
function Verified({ children }: { children: React.ReactNode }) {
  const { bank } = useSession();
  if (bank?.status === "verified") return <>{children}</>;
  return <div className="notice"><div><b>{bank ? `Your registration is ${bank.status}.` : "Finish registering your blood bank."}</b><p>{bank ? (bank.status === "pending" ? "You can manage stock and orders as soon as an administrator checks your licence." : bank.statusReason) : "Add your licence number, address and location."}</p></div><Link className="button button-dark" href="/bank/profile">{bank ? "View profile" : "Add details"}</Link></div>;
}

function Dashboard() {
  const stock = useLive<Stock>("/bank/stock", ["stock"]);
  const orders = useLive<Order[]>("/orders", ["order"]);
  const open = orders.data?.filter((o) => o.state === "paid") ?? [];
  const low = stock.data?.summary.filter((s) => s.status !== "ok") ?? [];
  const days = Array.from({ length: 14 }, (_, i) => daysFrom(i - 13));
  return <><Heading title="Dashboard">Stock, orders and deliveries as they stand now.</Heading><Ready of={[stock, orders]}>{stock.data && orders.data && <>
    <div className="stats-grid"><Stat label="Units available" value={stock.data.summary.reduce((n, s) => n + s.available, 0)} note={`${stock.data.summary.reduce((n, s) => n + s.held, 0)} held for orders`} /><Stat label="Waiting for your review" value={open.length} note="Paid orders" /><Stat label="Deliveries in progress" value={orders.data.filter((o) => o.state === "confirmed" && o.method === "delivery").length} /><Stat label="Refunds in progress" value={orders.data.filter((o) => o.state === "refund_pending").length} /></div>
    {low.length > 0 && <div className="notice"><div><b>Low or out of stock: {low.map((s) => `${group(s.group)} (${s.available})`).join(", ")}</b><p>Patients cannot order more than the units shown.</p></div><Link className="button" href="/bank/update">Add stock</Link></div>}
    <div className="two"><Panel title="Units by blood group"><Donut name="Available units by blood group" unit="units" items={stock.data.summary.map((s) => ({ label: group(s.group), value: s.available, note: s.status === "ok" ? undefined : s.status }))} /></Panel>
      <Panel title="Orders per day" note="Last 14 days"><LineChart name="Orders per day" labels={days.map((d) => day(d).slice(0, 6))} series={[{ name: "Orders", color: "#257de0", values: days.map((d) => orders.data!.filter((o) => isoDay(new Date(o.createdAt)) === d).length) }]} /></Panel></div>
    <OrderTable orders={open} empty="No paid orders are waiting." short /></>}</Ready></>;
}

function Inventory() {
  const stock = useLive<Stock>("/bank/stock", ["stock"]);
  const { busy, run } = useAction();
  const [edit, setEdit] = useState<Lot | null>(null);
  const left = (l: Lot) => Math.round((Date.parse(l.expiry) - Date.parse(isoDay(new Date()))) / 86_400_000);
  const state = (l: Lot) => (l.expired ? "expired" : left(l) <= 7 ? "expires soon" : "usable");
  return <><Heading title="Inventory" actions={<Link className="button button-dark" href="/bank/update">Add stock</Link>}>Every batch, earliest expiry first. Expired units are never sold.</Heading><Ready of={[stock]}>{stock.data && <>
    <div className="group-grid">{stock.data.summary.map((s) => <div key={s.group} className="group-card"><div><b>{group(s.group)}</b><Status value={s.status} /></div><strong>{s.available}</strong><span>{s.held ? `${s.held} held · ` : ""}{s.nextExpiry ? `next expiry ${day(s.nextExpiry)}` : "no usable units"}</span></div>)}</div>
    <Table rows={stock.data.lots} rowKey={(l) => l.id} empty="No stock yet. Add your first batch." exportAs="inventory" tabs={[{ name: "All", test: () => true }, { name: "Usable", test: (l) => !l.expired }, { name: "Expires within 7 days", test: (l) => !l.expired && left(l) <= 7 }, { name: "Expired", test: (l) => l.expired }]} columns={[
      { name: "Blood group", cell: (l) => <b>{group(l.group)}</b>, text: (l) => group(l.group) }, { name: "Units", cell: (l) => l.units, end: true }, { name: "Held", cell: (l) => l.held, end: true }, { name: "Available", cell: (l) => l.available, end: true },
      { name: "Expiry", cell: (l) => day(l.expiry), text: (l) => l.expiry }, { name: "Fee per unit", cell: (l) => money(l.fee), text: (l) => l.fee, end: true }, { name: "Status", cell: (l) => <Status value={state(l)} />, text: state },
      { name: "", cell: (l) => <button className="text-action" onClick={() => setEdit(l)} aria-label={`Edit ${group(l.group)} batch expiring ${day(l.expiry)}`}>Edit</button> }]} /></>}</Ready>
    {edit && <Modal title={`Edit ${group(edit.group)} batch`} onClose={() => setEdit(null)}><Form busy={busy} submit="Save changes" fields={[{ name: "units", label: "Units", type: "number", value: edit.units, min: edit.held, max: 999, half: true, hint: edit.held ? `${edit.held} are held for orders` : undefined }, { name: "fee", label: "Fee per unit (Rs)", type: "number", value: edit.fee, min: 0, max: 100000, half: true }, { name: "expiry", label: "Expiry date", type: "date", value: edit.expiry }, { name: "reason", label: "Reason for the change", hint: "Kept in the audit history" }]}
      onSubmit={(v) => void run(() => call(`/bank/lots/${edit.id}`, v, "PATCH"), "Batch updated.").then((ok) => { if (ok) { setEdit(null); void stock.reload(); } })} /></Modal>}</>;
}

function Update() {
  const stock = useLive<Stock>("/bank/stock", ["stock"]);
  const { busy, run } = useAction();
  const [draft, setDraft] = useState({ group: "", units: 0 });
  const [round, setRound] = useState(0);
  const now = stock.data?.summary.find((s) => s.group === draft.group);
  return <><Heading title="Update stock">Add a batch of screened units. To correct an existing batch, edit it in Inventory.</Heading><Ready of={[stock]}><div className="two wide-left">
    <Panel title="New batch"><div onChange={(e) => { const t = e.target as unknown as HTMLInputElement; if (t.name === "group") setDraft((d) => ({ ...d, group: t.value })); if (t.name === "units") setDraft((d) => ({ ...d, units: Number(t.value) || 0 })); }}>
      <Form key={round} busy={busy} submit="Add to stock" fields={[{ name: "group", label: "Blood group", options: groupOptions(GROUPS), half: true }, { name: "units", label: "Units", type: "number", min: 1, max: 999, half: true }, { name: "expiry", label: "Expiry date", type: "date", min: daysFrom(1), half: true }, { name: "fee", label: "Fee per unit (Rs)", type: "number", min: 0, max: 100000, half: true }]}
        onSubmit={(v) => void run(() => call("/bank/lots", v), `${v.units} ${group(String(v.group))} units added.`).then((ok) => { if (ok) { setRound(round + 1); setDraft({ group: "", units: 0 }); void stock.reload(); } })} /></div></Panel>
    <Panel title="Summary">{now ? <Facts items={[["Blood group", group(now.group)], ["Available now", `${now.available} units`], ["After this batch", `${now.available + draft.units} units`], ["Earliest expiry", day(now.nextExpiry)]]} /> : <p className="hint">Choose a blood group to see how this batch changes your stock.</p>}</Panel></div></Ready></>;
}

const nextStep = (o: Order) => (o.state === "paid" ? "Review" : o.state === "confirmed" ? (o.method === "pickup" ? "Hand over" : "Delivery") : "View");
function OrderTable({ orders, empty, short }: { orders: Order[]; empty: string; short?: boolean }) {
  const [open, setOpen] = useState<string | null>(null);
  return <><Table rows={orders} rowKey={(o) => o.id} empty={empty} search={!short} exportAs={short ? undefined : "orders"} tabs={short ? undefined : [
    { name: "All", test: () => true }, { name: "To review", test: (o) => o.state === "paid" }, { name: "Approved", test: (o) => ["confirmed", "fulfilled"].includes(o.state) }, { name: "Refunded", test: (o) => ["refund_pending", "refunded"].includes(o.state) }, { name: "Unpaid", test: (o) => ["awaiting_payment", "closed_unpaid"].includes(o.state) }]}
    columns={[{ name: "Order", cell: (o) => <b>{o.id}</b>, text: (o) => o.id }, { name: "Patient", cell: (o) => o.patientName }, { name: "Blood", cell: (o) => `${group(o.group)} × ${o.units}` }, { name: "Method", cell: (o) => plain(o.method) }, { name: "Amount", cell: (o) => money(o.amount), text: (o) => o.amount, end: true }, { name: "Placed", cell: (o) => when(o.createdAt), text: (o) => o.createdAt }, { name: "Status", cell: (o) => <Status value={o.state} />, text: (o) => plain(o.state) }, { name: "", cell: (o) => <button className="text-action" aria-label={`${nextStep(o)} ${o.id}`} onClick={() => setOpen(o.id)}>{nextStep(o)}</button> }]} />
    {open && <OrderModal id={open} onClose={() => setOpen(null)} />}</>;
}
function OrderModal({ id, onClose }: { id: string; onClose(): void }) {
  const view = useLive<{ order: Order; payment: Payment; events: AuditEvent[] }>(`/orders/${id}`, ["order"]);
  const { busy, run } = useAction();
  const [step, setStep] = useState<"" | "reject" | "handover" | "map">("");
  const act = (path: string, body: object, done: string) => void run(() => call(`/orders/${id}/${path}`, body), done).then(() => { setStep(""); void view.reload(); });
  const o = view.data?.order;
  const stage = o ? { awaiting_payment: 0, paid: 1, confirmed: o.deliveryStage === "out_for_delivery" ? 3 : 2, fulfilled: 5 }[o.state] ?? 0 : 0;
  const closed = o && ["refund_pending", "refunded", "closed_unpaid"].includes(o.state);
  return <Modal title={`Order ${id}`} onClose={onClose} wide><Ready of={[view]}>{o && view.data && <>
    {closed ? <p><Status value={o.state} /> {o.remarks}</p> : <Steps at={stage} steps={o.method === "delivery" ? ["Ordered", "Paid", "Preparing", "Out for delivery", "Delivered"] : ["Ordered", "Paid", "Ready to collect", "Collected"]} />}
    <div className="two"><div><h3>Prescription</h3><Document id={o.requisitionId} /></div><div><h3>Details</h3>
      <Facts items={[["Patient", o.patientName], ["Blood", `${group(o.group)} × ${o.units} ${o.units === 1 ? "unit" : "units"}`], ["Amount", money(o.amount)], ["Payment", <Status key="p" value={view.data.payment.status} />], ["Receipt", o.receiptNo], ["Method", plain(o.method)], ["Deliver to", o.destination?.address], ["Remarks", o.remarks], ["Received by", o.receivedBy]]} />
      {o.state === "paid" && step === "" && <Form busy={busy} submit="Approve order" fields={[{ name: "remarks", label: "Remarks", type: "textarea", required: false }]} onSubmit={(v) => act("approve", v, "Order approved.")}><button type="button" className="button button-outline-red" onClick={() => setStep("reject")}>Reject…</button></Form>}
      {step === "reject" && <Form danger busy={busy} submit="Reject and refund" fields={[{ name: "reason", label: "Reason the patient will see", type: "textarea" }, { name: "units", label: "What happens to the units?", options: [{ value: "returned", label: "Return to stock" }, { value: "discarded", label: "Discard, not usable" }], value: "returned" }]} onSubmit={(v) => act("refund", v, "Refund started.")}><button type="button" className="button" onClick={() => setStep("")}>Back</button></Form>}
      {o.state === "confirmed" && o.method === "pickup" && step === "" && <Form busy={busy} submit="Confirm collection" fields={[{ name: "receivedBy", label: "Collected by", hint: "Check their identity card and the receipt number." }]} onSubmit={(v) => act("handover", v, "Collection recorded.")}><button type="button" className="button button-outline-red" onClick={() => setStep("reject")}>Cannot hand over…</button></Form>}
      {o.state === "confirmed" && o.method === "delivery" && step === "" && <div className="row">{!o.tripId && <button className="button button-dark" disabled={busy} onClick={() => act("dispatch", {}, "Finding a courier.")}>Find a courier</button>}{o.deliveryStage !== "out_for_delivery" && <button className="button button-outline-red" onClick={() => setStep("reject")}>Cannot deliver…</button>}</div>}
    </div></div>
    {o.tripId && <><h3>Courier</h3><TripCard id={o.tripId} /></>}
    <h3>History</h3><Timeline events={view.data.events} /></>}</Ready></Modal>;
}
function Orders() {
  const orders = useLive<Order[]>("/orders", ["order"]);
  return <><Heading title="Online orders">Check the prescription, then approve or refund each paid order.</Heading><Ready of={[orders]}><OrderTable orders={orders.data ?? []} empty="No orders yet." /></Ready></>;
}
function Deliveries() {
  const trips = useLive<Trip[]>("/trips", ["trip"]);
  const [open, setOpen] = useState<string | null>(null);
  const { busy, run } = useAction();
  return <><Heading title="Deliveries">Couriers carrying your orders.</Heading><Ready of={[trips]}><Table rows={trips.data ?? []} rowKey={(t) => t.id} empty="No deliveries yet. Approve a delivery order, then choose Find a courier." columns={[{ name: "Trip", cell: (t) => <b>{t.id}</b>, text: (t) => t.id }, { name: "Order", cell: (t) => t.orderId }, { name: "Courier", cell: (t) => t.driverName ?? "—" }, { name: "Going to", cell: (t) => t.destination.address }, { name: "Status", cell: (t) => <Status value={t.state} />, text: (t) => plain(t.state) }, { name: "", cell: (t) => <>{t.state === "no_vehicle" && <button className="text-action" disabled={busy} onClick={() => void run(() => call(`/trips/${t.id}/retry`), "Searching again.").then(trips.reload)}>Try again</button>} <button className="text-action" onClick={() => setOpen(t.id)}>Track on map</button></> }]} /></Ready>
    {open && <Modal title={`Delivery ${open}`} wide onClose={() => setOpen(null)}><TripCard id={open} /></Modal>}</>;
}

const ASK: Record<string, [string, string][]> = {
  uncertain: [["recheck", "Check again"], ["mark_failed", "Mark as failed"]],
  reconciliation: [["fulfil", "Fulfil from stock"], ["refund", "Refund"]],
  refund_pending: [["recheck", "Check refund"]],
};
function Payments() {
  const payments = useLive<Payment[]>("/payments", ["order", "payment"]);
  const { busy, run } = useAction();
  const sum = (s: string[]) => (payments.data ?? []).filter((p) => s.includes(p.status)).reduce((n, p) => n + p.amount, 0);
  return <><Heading title="Payments and refunds">Amounts are test payments until a real provider is connected.</Heading><Ready of={[payments]}><div className="stats-grid"><Stat label="Paid" value={money(sum(["paid"]))} /><Stat label="Refunded" value={money(sum(["refunded"]))} /><Stat label="Refunds in progress" value={money(sum(["refund_pending"]))} /><Stat label="Needs your decision" value={(payments.data ?? []).filter((p) => ["uncertain", "reconciliation"].includes(p.status)).length} /></div>
    <Table rows={payments.data ?? []} rowKey={(p) => p.ref} empty="No payments yet." exportAs="payments" tabs={[{ name: "All", test: () => true }, { name: "Needs decision", test: (p) => ["uncertain", "reconciliation"].includes(p.status) }, { name: "Refunds", test: (p) => p.status.startsWith("refund") }]} columns={[{ name: "Transaction", cell: (p) => <b>{p.txnId}</b>, text: (p) => p.txnId }, { name: "Order", cell: (p) => p.orderId }, { name: "Patient", cell: (p) => p.patientName }, { name: "Method", cell: (p) => plain(p.method) }, { name: "Amount", cell: (p) => money(p.amount), text: (p) => p.amount, end: true }, { name: "Receipt", cell: (p) => p.receiptNo ?? "—" }, { name: "Date", cell: (p) => when(p.createdAt), text: (p) => p.createdAt }, { name: "Status", cell: (p) => <span title={p.reason}><Status value={p.status} /></span>, text: (p) => plain(p.status) },
      { name: "", cell: (p) => (ASK[p.status] ?? []).map(([action, label]) => <button key={action} className="text-action" disabled={busy} onClick={() => void run(() => call(`/payments/${encodeURIComponent(p.ref)}/reconcile`, { action }), "Done.").then(payments.reload)}>{label}</button>) }]} /></Ready></>;
}

export function ForecastView({ data }: { data: Forecast }) {
  const ready = data.groups.filter((g) => g.forecast !== undefined);
  const risk = data.groups.filter((g) => g.risk === "high");
  return <>{data.usesSampleHistory && <p className="hint">Based on generated sample history, not real demand.</p>}
    {risk.length > 0 && <div className="notice notice-bad"><div><b>Shortage expected: {risk.map((g) => group(g.group)).join(", ")}</b><p>Expected demand is higher than usable stock in the next {data.horizonDays} days.</p></div></div>}
    {ready.length > 0 && <Panel title="Stock and expected demand" note={`Units, next ${data.horizonDays} days`}><Columns name="Stock and expected demand by blood group" labels={ready.map((g) => group(g.group))} series={[{ name: "Stock now", color: "#257de0", values: ready.map((g) => g.stock) }, { name: "Expected demand", color: "#f47230", values: ready.map((g) => Math.round(g.forecast!)) }]} /></Panel>}
    <Table rows={data.groups} rowKey={(g) => g.group} search={false} exportAs="forecast" empty="" columns={[{ name: "Blood group", cell: (g) => <b>{group(g.group)}</b>, text: (g) => group(g.group) }, { name: "Stock now", cell: (g) => g.stock, end: true }, { name: "Expected demand", cell: (g) => (g.forecast === undefined ? `Not enough history (${g.days} days)` : Math.round(g.forecast)), end: true }, { name: "Short by", cell: (g) => (g.gap === null ? "—" : Math.ceil(g.gap)), end: true }, { name: "Average error", cell: (g) => g.mae?.toFixed(1) ?? "—", end: true }, { name: "Error repeating last period", cell: (g) => g.baselineMae?.toFixed(1) ?? "—", end: true }, { name: "Risk", cell: (g) => <Status value={`${g.risk} risk`} />, text: (g) => g.risk }]} />
    <p className="hint">The two error columns are in units over {data.horizonDays} days, measured on past periods the forecast had not seen. Lower is better. This supports planning and does not replace your own judgement.</p></>;
}
function ForecastPage() {
  const view = useLive<Forecast | null>("/bank/forecast", ["forecast"]);
  const { busy, run } = useAction();
  const go = <button className="button button-dark" disabled={busy} onClick={() => void run(() => call("/bank/forecast"), "Forecast updated.").then(view.reload)}>{busy ? "Working…" : "Run forecast"}</button>;
  return <><Heading title="Forecast and alerts" actions={go}>{view.data ? `Updated ${when(view.data.at)}` : "Expected demand for the next 14 days."}</Heading>{view.error ? <Ready of={[view]}>{null}</Ready> : view.data ? <ForecastView data={view.data} /> : <div className="empty">No forecast yet. Run one to compare stock with expected demand.</div>}</>;
}

function Reports() {
  const orders = useLive<Order[]>("/orders", ["order"]);
  const [range, setRange] = useState({ from: daysFrom(-29), to: daysFrom(0) });
  const rows = (orders.data ?? []).filter((o) => { const d = isoDay(new Date(o.createdAt)); return d >= range.from && d <= range.to; });
  const sold = rows.filter((o) => ["paid", "confirmed", "fulfilled"].includes(o.state));
  return <><Heading title="Reports">Orders placed in the chosen period.</Heading><Range value={range} onChange={setRange} /><Ready of={[orders]}>
    <div className="stats-grid"><Stat label="Orders" value={rows.length} /><Stat label="Units sold" value={sold.reduce((n, o) => n + o.units, 0)} /><Stat label="Income" value={money(sold.reduce((n, o) => n + o.amount, 0))} /><Stat label="Refunded orders" value={rows.filter((o) => o.state.startsWith("refund")).length} /></div>
    <Panel title="Units sold by blood group"><Columns name="Units sold by blood group" labels={GROUPS.map(group)} series={[{ name: "Units sold", color: "#257de0", values: GROUPS.map((g) => sold.filter((o) => o.group === g).reduce((n, o) => n + o.units, 0)) }]} /></Panel><OrderTable orders={rows} empty="No orders in this period." /></Ready></>;
}
export function Range({ value, onChange }: { value: { from: string; to: string }; onChange(v: { from: string; to: string }): void }) {
  return <div className="range" role="group" aria-label="Period">{[7, 30, 90].map((n) => { const from = daysFrom(1 - n), to = daysFrom(0); return <button key={n} className="button" aria-pressed={value.from === from && value.to === to} onClick={() => onChange({ from, to })}>Last {n} days</button>; })}<label>From <input type="date" value={value.from} max={value.to} onChange={(e) => e.target.value && onChange({ ...value, from: e.target.value })} /></label><label>To <input type="date" value={value.to} min={value.from} onChange={(e) => e.target.value && onChange({ ...value, to: e.target.value })} /></label></div>;
}

const gate = (View: React.ComponentType) => function Gated() { return <Verified><View /></Verified>; };
export const sections: Section[] = [
  { slug: "", name: "Dashboard", icon: "▦", view: gate(Dashboard) }, { slug: "inventory", name: "Inventory", icon: "▤", view: gate(Inventory) }, { slug: "update", name: "Update stock", icon: "＋", view: gate(Update) },
  { slug: "orders", name: "Online orders", icon: "☰", view: gate(Orders) }, { slug: "deliveries", name: "Deliveries", icon: "➤", view: gate(Deliveries) }, { slug: "payments", name: "Payments", icon: "₨", view: gate(Payments) },
  { slug: "forecast", name: "Forecast and alerts", icon: "↗", view: gate(ForecastPage) }, { slug: "reports", name: "Reports", icon: "▥", view: gate(Reports) }, { slug: "profile", name: "Profile", icon: "●", view: Profile },
];
