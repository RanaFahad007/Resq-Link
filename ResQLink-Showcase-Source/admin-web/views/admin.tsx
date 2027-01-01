"use client";
import Link from "next/link";
import { useState } from "react";
import { Columns, LineChart } from "@/components/charts";
import type { Section } from "@/components/shell";
import { Facts, Form, Heading, Modal, Panel, Ready, Stat, Status, Table } from "@/components/ui";
import { call } from "@/lib/api";
import { day, daysFrom, group, money, plain, when } from "@/lib/format";
import { useAction, useLive, useSession } from "@/lib/session";
import type { AuditEvent, Bank, DonorRequest, Fix, Forecast, Hospital, Order, Overview, Payment, Report, Trip, User, Vehicle } from "@/lib/types";
import { ForecastView, Range } from "./bank";
import { LiveMap, Profile, Timeline } from "./shared";

type Case = { id: string; kind: string; who: string; detail: string; state: string; createdAt: string };
const toCases = (trips: Trip[], orders: Order[], donors: DonorRequest[]): Case[] => [
  ...trips.map((t) => ({ id: t.id, kind: t.kind === "ambulance" ? "Ambulance" : "Delivery", who: t.patientName, detail: `${t.pickup.address} → ${t.destination.address}`, state: t.state, createdAt: t.createdAt })),
  ...orders.map((o) => ({ id: o.id, kind: "Blood order", who: o.patientName, detail: `${group(o.group)} × ${o.units}, ${o.bankName}`, state: o.state, createdAt: o.createdAt })),
  ...donors.map((d) => ({ id: d.id, kind: "Donor request", who: d.requesterName, detail: `${group(d.group)} × ${d.units}, ${d.place.address}`, state: d.state, createdAt: d.createdAt })),
].sort((a, b) => b.createdAt.localeCompare(a.createdAt));
const DONE = ["completed", "cancelled", "fulfilled", "refunded", "closed_unpaid"];

function useCases() {
  const trips = useLive<Trip[]>("/trips", ["trip"]);
  const orders = useLive<Order[]>("/orders", ["order"]);
  const donors = useLive<DonorRequest[]>("/donor-requests", ["donorRequest"]);
  return { of: [trips, orders, donors], trips: trips.data ?? [], cases: toCases(trips.data ?? [], orders.data ?? [], donors.data ?? []) };
}
function CaseTable({ cases, short }: { cases: Case[]; short?: boolean }) {
  const [open, setOpen] = useState<string | null>(null);
  return <><Table rows={cases} rowKey={(c) => c.id} empty={short ? "No cases are open." : "No cases yet."} search={!short} exportAs={short ? undefined : "cases"} tabs={short ? undefined : [{ name: "Open", test: (c) => !DONE.includes(c.state) }, { name: "Closed", test: (c) => DONE.includes(c.state) }, { name: "All", test: () => true }]} columns={[{ name: "Case", cell: (c) => <b>{c.id}</b>, text: (c) => c.id }, { name: "Type", cell: (c) => c.kind }, { name: "Requested by", cell: (c) => c.who }, { name: "Details", cell: (c) => <span className="clip">{c.detail}</span>, text: (c) => c.detail }, { name: "Created", cell: (c) => when(c.createdAt), text: (c) => c.createdAt }, { name: "Status", cell: (c) => <Status value={c.state} />, text: (c) => plain(c.state) }, { name: "", cell: (c) => <button className="text-action" onClick={() => setOpen(c.id)}>Open</button> }]} />{open && <CaseModal id={open} onClose={() => setOpen(null)} />}</>;
}
type CaseFile = { id: string; record: Partial<Trip & Order & DonorRequest>; payment: Payment | null; fixes: Fix[]; events: AuditEvent[] };
function CaseModal({ id, onClose }: { id: string; onClose(): void }) {
  const view = useLive<CaseFile>(`/admin/cases/${encodeURIComponent(id)}`, ["trip", "order", "donorRequest"]);
  const r = view.data?.record, pay = view.data?.payment;
  return <Modal title={`Case ${id}`} wide onClose={onClose}><Ready of={[view]}>{r && view.data && <>
    <Facts items={[["Status", <Status key="s" value={r.state!} />], ["Person", r.patientName ?? r.requesterName], ["Blood", r.group && `${group(r.group)} × ${r.units} ${r.units === 1 ? "unit" : "units"}`], ["Blood bank", r.bankName], ["Driver", r.driverName], ["Vehicle", r.plate], ["Amount", pay && money(pay.amount)], ["Payment", pay && <Status key="p" value={pay.status} />], ["Transaction", pay?.txnId], ["Receipt", pay?.receiptNo], ["Created", when(r.createdAt)], ["Last change", when(r.updatedAt)]]} />
    {r.pickup && r.destination && <LiveMap route={r.route} trail={view.data.fixes.map((f) => [f.lat, f.lng])} pins={[{ ...r.pickup, label: `Pickup: ${r.pickup.address}`, kind: "start" }, { ...r.destination, label: `Destination: ${r.destination.address}`, kind: "end" }, ...(r.lastFix ? [{ ...r.lastFix, label: `Last location, ${when(r.lastFix.at)}`, kind: "vehicle" as const }] : [])]} />}
    {view.data.fixes.length > 0 && <p className="hint">{view.data.fixes.length} recorded locations, from {when(view.data.fixes[0].at)} to {when(view.data.fixes[view.data.fixes.length - 1].at)}.</p>}
    <h3>Full history</h3><Timeline events={view.data.events} /></>}</Ready></Modal>;
}

function Dashboard() {
  const overview = useLive<Overview>("/admin/overview", ["trip", "order", "donorRequest", "user", "bank", "stock"]);
  const all = useCases();
  const o = overview.data;
  const active = all.trips.filter((t) => t.lastFix && ["assigned", "at_pickup", "on_the_way"].includes(t.state));
  return <><Heading title="Command center">Everything open across ResQLink right now.</Heading><Ready of={[overview, ...all.of]}>{o && <>
    <div className="stats-grid"><Stat label="Active trips" value={o.activeTrips} /><Stat label="Open blood orders" value={o.openOrders} /><Stat label="Open donor requests" value={o.openDonorRequests} /><Stat label="Members" value={o.members} note={`${o.activeMembers} active, ${o.verifiedBanks} verified blood banks`} /></div>
    {o.pendingBanks > 0 && <div className="notice"><div><b>{o.pendingBanks} blood bank{o.pendingBanks > 1 ? "s are" : " is"} waiting for a licence check.</b><p>Patients cannot see a bank until you verify it.</p></div><Link className="button button-dark" href="/admin/banks">Review</Link></div>}
    <div className="two"><Panel title="Available units by blood group" note="All verified banks"><Columns name="Available units by blood group" labels={o.stock.map((s) => group(s.group))} series={[{ name: "Units", color: "#257de0", values: o.stock.map((s) => s.available) }]} /></Panel>
      <Panel title="Vehicles on a trip" note={active.length ? undefined : "No vehicle is moving."}><LiveMap height={270} pins={active.map((t) => ({ lat: t.lastFix!.lat, lng: t.lastFix!.lng, label: `${t.plate} (${t.id})`, kind: "vehicle" }))} /></Panel></div>
    <CaseTable short cases={all.cases.filter((c) => !DONE.includes(c.state)).slice(0, 8)} /></>}</Ready></>;
}
function Cases() {
  const all = useCases();
  return <><Heading title="Cases">Open any case to rebuild it: people, locations, stock, payment and every change.</Heading><Ready of={all.of}><CaseTable cases={all.cases} /></Ready></>;
}

function Members() {
  const { user } = useSession();
  const users = useLive<User[]>("/admin/users", ["user"]);
  const hospitals = useLive<Hospital[]>("/hospitals");
  const { busy, run } = useAction();
  const [change, setChange] = useState<User | null>(null);
  const [adding, setAdding] = useState(false);
  const suspend = change?.status === "active";
  return <><Heading title="Members" actions={<button className="button button-dark" onClick={() => setAdding(true)}>Add staff</button>}>Suspending a member signs them out everywhere at once.</Heading><Ready of={[users]}><Table rows={users.data ?? []} rowKey={(u) => u.id} empty="No members." exportAs="members" tabs={[{ name: "All", test: () => true }, ...["patient", "donor", "driver", "bank", "hospital", "admin"].map((r) => ({ name: plain(r), test: (u: User) => u.role === r })), { name: "Suspended", test: (u) => u.status === "suspended" }]} columns={[{ name: "Name", cell: (u) => <><b>{u.name}</b><small>{u.email}</small></>, text: (u) => `${u.name} <${u.email}>` }, { name: "Role", cell: (u) => plain(u.role) }, { name: "Phone", cell: (u) => u.phone || "—" }, { name: "City", cell: (u) => u.profile.city ?? "—" }, { name: "Email verified", cell: (u) => (u.verified ? "Yes" : "No") }, { name: "Joined", cell: (u) => day(u.createdAt), text: (u) => u.createdAt }, { name: "Status", cell: (u) => <Status value={u.status} />, text: (u) => u.status }, { name: "", cell: (u) => u.id !== user!.id && <button className="text-action" onClick={() => setChange(u)}>{u.status === "active" ? "Suspend" : "Restore"}</button> }]} /></Ready>
    {change && <Modal title={`${suspend ? "Suspend" : "Restore"} ${change.name}?`} onClose={() => setChange(null)}><p>{suspend ? "They will be signed out now and cannot sign in again until you restore them. Their records are kept." : "They will be able to sign in again with the same profile."}</p><Form danger={suspend} busy={busy} submit={suspend ? "Suspend member" : "Restore member"} fields={[{ name: "reason", label: "Reason", hint: "Kept in the audit history" }]} onSubmit={(v) => void run(() => call(`/admin/users/${change.id}/status`, { status: suspend ? "suspended" : "active", ...v }), suspend ? "Member suspended." : "Member restored.").then((ok) => { if (ok) { setChange(null); void users.reload(); } })} /></Modal>}
    {adding && <Modal title="Add staff" onClose={() => setAdding(false)}><p>Patients, donors, drivers and blood banks register themselves.</p><Form busy={busy} submit="Create account" fields={[{ name: "role", label: "Role", options: [{ value: "hospital", label: "Hospital staff" }, { value: "admin", label: "Administrator" }], half: true }, { name: "hospitalId", label: "Hospital", required: false, options: (hospitals.data ?? []).map((h) => ({ value: h.id, label: h.name })), half: true }, { name: "name", label: "Name", half: true }, { name: "phone", label: "Phone", hint: "For example +923001234567", half: true }, { name: "email", label: "Email", type: "email", half: true }, { name: "password", label: "First password", type: "password", hint: "At least 8 characters", autoComplete: "new-password", half: true }]} onSubmit={(v) => void run(() => call("/admin/staff", v), "Account created.").then((ok) => { if (ok) { setAdding(false); void users.reload(); } })} /></Modal>}</>;
}

function Banks() {
  const banks = useLive<Bank[]>("/admin/banks", ["bank", "stock"]);
  const { busy, run } = useAction();
  const [open, setOpen] = useState<Bank | null>(null);
  return <><Heading title="Blood banks">Check each licence before its stock is shown to patients.</Heading><Ready of={[banks]}><Table rows={banks.data ?? []} rowKey={(b) => b.id} empty="No blood banks have registered." exportAs="blood-banks" tabs={[{ name: "All", test: () => true }, { name: "Pending", test: (b) => b.status === "pending" }, { name: "Verified", test: (b) => b.status === "verified" }, { name: "Rejected", test: (b) => b.status === "rejected" }]} columns={[{ name: "Blood bank", cell: (b) => <><b>{b.name}</b><small>{b.address}</small></>, text: (b) => b.name }, { name: "Licence", cell: (b) => b.licenceNo }, { name: "City", cell: (b) => b.city }, { name: "Phone", cell: (b) => b.phone }, { name: "Units", cell: (b) => b.stock?.reduce((n, s) => n + s.available, 0) ?? 0, end: true }, { name: "Status", cell: (b) => <Status value={b.status} />, text: (b) => b.status }, { name: "", cell: (b) => <button className="text-action" onClick={() => setOpen(b)}>{b.status === "pending" ? "Review" : "Open"}</button> }]} /></Ready>
    {open && <Modal title={open.name} wide onClose={() => setOpen(null)}><Facts items={[["Status", <Status key="s" value={open.status} />], ["Licence number", open.licenceNo], ["Address", `${open.address}, ${open.city}`], ["Phone", open.phone], ["Registered", day(open.createdAt)], ["Last decision", open.statusReason]]} /><LiveMap height={220} pins={[{ ...open, label: open.name, kind: "place" }]} /><Form busy={busy} submit="Save decision" fields={[{ name: "status", label: "Decision", options: [{ value: "verified", label: "Verify: show to patients" }, { value: "rejected", label: "Reject: keep hidden" }, { value: "pending", label: "Return to pending" }], half: true }, { name: "reason", label: "Reason", hint: "The blood bank will see this", half: true }]} onSubmit={(v) => void run(() => call(`/admin/banks/${open.id}/decision`, v), "Decision saved.").then((ok) => { if (ok) { setOpen(null); void banks.reload(); } })} /></Modal>}</>;
}

const SPOT = (at?: { lat: number; lng: number }) => [{ name: "lat", label: "Latitude", type: "number", step: "any", min: -90, max: 90, value: at?.lat, half: true }, { name: "lng", label: "Longitude", type: "number", step: "any", min: -180, max: 180, value: at?.lng, half: true }];
function Fleet() {
  const vehicles = useLive<Vehicle[]>("/admin/vehicles", ["vehicle", "trip"]);
  const users = useLive<User[]>("/admin/users", ["user"]);
  const { busy, run } = useAction();
  const [adding, setAdding] = useState(false);
  const [assign, setAssign] = useState<Vehicle | null>(null);
  const drivers = users.data?.filter((u) => u.role === "driver" && u.status === "active") ?? [];
  const finish = (ok: boolean) => { if (ok) { setAdding(false); setAssign(null); void vehicles.reload(); } };
  return <><Heading title="Vehicles" actions={<button className="button button-dark" onClick={() => setAdding(true)}>Add vehicle</button>}>A driver needs an assigned vehicle before they can go on duty.</Heading><Ready of={[vehicles, users]}><Panel><LiveMap pins={(vehicles.data ?? []).map((v) => ({ lat: v.lat, lng: v.lng, label: `${v.plate}, ${v.status}`, kind: "vehicle" }))} /></Panel>
    <Table rows={vehicles.data ?? []} rowKey={(v) => v.id} empty="No vehicles yet." columns={[{ name: "Plate", cell: (v) => <b>{v.plate}</b>, text: (v) => v.plate }, { name: "Used for", cell: (v) => (v.kind === "ambulance" ? "Patients" : "Blood delivery") }, { name: "Driver", cell: (v) => v.driverName ?? "No driver" }, { name: "Last location", cell: (v) => when(v.lastFixAt) }, { name: "Status", cell: (v) => <Status value={v.status} />, text: (v) => v.status }, { name: "", cell: (v) => v.status !== "busy" && <button className="text-action" onClick={() => setAssign(v)}>Change driver</button> }]} /></Ready>
    {adding && <Modal title="Add vehicle" onClose={() => setAdding(false)}><Form busy={busy} submit="Add vehicle" fields={[{ name: "plate", label: "Number plate", half: true, maxLength: 20 }, { name: "kind", label: "Used for", options: [{ value: "ambulance", label: "Ambulance, patients" }, { value: "courier", label: "Courier, blood delivery" }], half: true }, ...SPOT({ lat: 31.5204, lng: 74.3587 })]} onSubmit={(v) => void run(() => call("/admin/vehicles", v), "Vehicle added.").then(finish)} /></Modal>}
    {assign && <Modal title={`Driver for ${assign.plate}`} onClose={() => setAssign(null)}><Form busy={busy} submit="Save" fields={[{ name: "driverId", label: "Driver", required: false, value: assign.driverId ?? "", options: drivers.map((d) => ({ value: d.id, label: d.name })), hint: "Leave as “Choose…” to remove the driver." }]} onSubmit={(v) => void run(() => call(`/admin/vehicles/${assign.id}/driver`, { driverId: v.driverId ?? null }), "Driver updated.").then(finish)} /></Modal>}</>;
}
function Hospitals() {
  const hospitals = useLive<Hospital[]>("/hospitals");
  const { busy, run } = useAction();
  const [adding, setAdding] = useState(false);
  return <><Heading title="Hospitals" actions={<button className="button button-dark" onClick={() => setAdding(true)}>Add hospital</button>}>Destinations people can choose for an ambulance or a donation.</Heading><Ready of={[hospitals]}><Panel><LiveMap pins={(hospitals.data ?? []).map((h) => ({ ...h, label: h.name, kind: "place" }))} /></Panel><Table rows={hospitals.data ?? []} rowKey={(h) => h.id} empty="No hospitals yet." columns={[{ name: "Hospital", cell: (h) => <b>{h.name}</b>, text: (h) => h.name }, { name: "City", cell: (h) => h.city }, { name: "Address", cell: (h) => h.address }, { name: "Phone", cell: (h) => h.phone }]} /></Ready>
    {adding && <Modal title="Add hospital" onClose={() => setAdding(false)}><Form busy={busy} submit="Add hospital" fields={[{ name: "name", label: "Name", half: true }, { name: "phone", label: "Phone", hint: "For example +924235901000", half: true }, { name: "city", label: "City", half: true }, { name: "address", label: "Address", half: true }, ...SPOT()]} onSubmit={(v) => void run(() => call("/admin/hospitals", v), "Hospital added.").then((ok) => { if (ok) { setAdding(false); void hospitals.reload(); } })} /></Modal>}</>;
}

function Payments() {
  const payments = useLive<Payment[]>("/payments", ["order", "payment"]);
  return <><Heading title="Payments">Every transaction. Blood banks decide refunds and uncertain payments themselves.</Heading><Ready of={[payments]}><Table rows={payments.data ?? []} rowKey={(p) => p.ref} empty="No payments yet." exportAs="payments" tabs={[{ name: "All", test: () => true }, { name: "Needs attention", test: (p) => ["uncertain", "reconciliation", "refund_pending"].includes(p.status) }, { name: "Refunded", test: (p) => p.status === "refunded" }]} columns={[{ name: "Transaction", cell: (p) => <b>{p.txnId}</b>, text: (p) => p.txnId }, { name: "Order", cell: (p) => p.orderId }, { name: "Patient", cell: (p) => p.patientName }, { name: "Method", cell: (p) => plain(p.method) }, { name: "Amount", cell: (p) => money(p.amount), text: (p) => p.amount, end: true }, { name: "Receipt", cell: (p) => p.receiptNo ?? "—" }, { name: "Date", cell: (p) => when(p.createdAt), text: (p) => p.createdAt }, { name: "Status", cell: (p) => <Status value={p.status} />, text: (p) => plain(p.status) }]} /></Ready></>;
}
function Forecasts() {
  const all = useLive<Forecast[]>("/admin/forecasts", ["forecast"]);
  const [id, setId] = useState("");
  const shown = all.data?.find((f) => f.bankId === id) ?? all.data?.[0];
  return <><Heading title="Demand forecast">{shown ? `${shown.bankName}, updated ${when(shown.at)}` : "Each bank’s latest forecast."}</Heading><Ready of={[all]}>{shown ? <><div className="range"><label>Blood bank <select value={shown.bankId} onChange={(e) => setId(e.target.value)}>{all.data!.map((f) => <option key={f.bankId} value={f.bankId}>{f.bankName}</option>)}</select></label></div><ForecastView data={shown} /></> : <div className="empty">No forecasts yet. They run once a day, or when a bank asks.</div>}</Ready></>;
}
function Reports() {
  const [range, setRange] = useState({ from: daysFrom(-29), to: daysFrom(0) });
  const report = useLive<Report>(`/admin/reports?from=${range.from}&to=${range.to}`, ["trip", "order", "donorRequest"]);
  const r = report.data;
  const wait = r?.medianSecondsToDriver;
  const states = r ? [["Ambulance and delivery trips", r.trips], ["Blood orders", r.orders], ["Donor requests", r.donorRequests]].flatMap(([kind, counts]) => Object.entries(counts as Record<string, number>).map(([state, n]) => ({ kind: kind as string, state, n }))) : [];
  return <><Heading title="Reports">Activity in the chosen period.</Heading><Range value={range} onChange={setRange} /><Ready of={[report]}>{r && <>
    <div className="stats-grid"><Stat label="Requests" value={r.days.reduce((n, d) => n + d.ambulance + d.blood + d.donor, 0)} /><Stat label="Typical time to get a driver" value={wait == null ? "—" : wait < 90 ? `${wait} s` : `${Math.round(wait / 60)} min`} note="Median" /><Stat label="Paid" value={money(r.paid)} note={`${money(r.refunded)} refunded`} /><Stat label="New members" value={r.newMembers} /></div>
    <Panel title="Requests per day"><LineChart name="Requests per day" labels={r.days.map((d) => day(d.date).slice(0, 6))} series={[{ name: "Ambulance", color: "#257de0", values: r.days.map((d) => d.ambulance) }, { name: "Blood orders", color: "#f47230", values: r.days.map((d) => d.blood) }, { name: "Donor requests", color: "#00b894", values: r.days.map((d) => d.donor) }]} /></Panel>
    <Table rows={states} rowKey={(s) => s.kind + s.state} search={false} exportAs={`report-${r.from}-to-${r.to}`} empty="No activity in this period." columns={[{ name: "Type", cell: (s) => s.kind }, { name: "Status", cell: (s) => <Status value={s.state} />, text: (s) => plain(s.state) }, { name: "Count", cell: (s) => s.n, end: true }]} /></>}</Ready></>;
}
function Audit() {
  const events = useLive<AuditEvent[]>("/admin/events?limit=500", ["trip", "order", "donorRequest", "user", "bank", "stock", "receipt", "vehicle"]);
  return <><Heading title="Audit history">The latest 500 changes. Records cannot be edited.</Heading><Ready of={[events]}><Table rows={events.data ?? []} rowKey={(e) => e.id} size={25} empty="Nothing recorded yet." exportAs="audit" columns={[{ name: "Time", cell: (e) => when(e.at), text: (e) => e.at }, { name: "What happened", cell: (e) => <span className="clip wide">{e.text}</span>, text: (e) => e.text }, { name: "By", cell: (e) => e.actorName }, { name: "Role", cell: (e) => plain(e.actorRole) }, { name: "Case", cell: (e) => e.caseId ?? "—" }]} /></Ready></>;
}

export const sections: Section[] = [
  { slug: "", name: "Dashboard", icon: "▦", view: Dashboard }, { slug: "cases", name: "Cases", icon: "✚", view: Cases }, { slug: "members", name: "Members", icon: "●", view: Members }, { slug: "banks", name: "Blood banks", icon: "♥", view: Banks }, { slug: "vehicles", name: "Vehicles", icon: "➤", view: Fleet }, { slug: "hospitals", name: "Hospitals", icon: "▣", view: Hospitals },
  { slug: "payments", name: "Payments", icon: "₨", view: Payments }, { slug: "forecast", name: "Demand forecast", icon: "↗", view: Forecasts }, { slug: "reports", name: "Reports", icon: "▥", view: Reports }, { slug: "audit", name: "Audit history", icon: "≡", view: Audit }, { slug: "profile", name: "Profile", icon: "○", view: Profile },
];
