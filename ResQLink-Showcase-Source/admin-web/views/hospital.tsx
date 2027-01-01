"use client";
import { useState } from "react";
import type { Section } from "@/components/shell";
import { Facts, Form, Heading, Modal, Panel, Ready, Stat, Status, Table } from "@/components/ui";
import { call } from "@/lib/api";
import { group, plain, when } from "@/lib/format";
import { useAction, useLive } from "@/lib/session";
import { type AuditEvent, type DonorRequest, GROUPS, type Offer, type Receipt, type Trip } from "@/lib/types";
import { Profile, Timeline, TripCard, groupOptions } from "./shared";

const ACTIVE = ["searching", "offered", "assigned", "at_pickup", "on_the_way", "no_vehicle"];

function Incoming() {
  const trips = useLive<Trip[]>("/trips", ["trip"]);
  const [open, setOpen] = useState<Trip | null>(null);
  const { busy, run } = useAction();
  const active = trips.data?.filter((t) => ACTIVE.includes(t.state)) ?? [];
  return <><Heading title="Incoming ambulances">Trips on their way to your hospital.</Heading><Ready of={[trips]}>
    <div className="stats-grid"><Stat label="Coming now" value={active.length} /><Stat label="On the way with a patient" value={active.filter((t) => t.state === "on_the_way").length} /><Stat label="Arrived" value={trips.data?.filter((t) => t.state === "completed").length ?? 0} /></div>
    <Table rows={trips.data ?? []} rowKey={(t) => t.id} empty="No ambulances have been sent here yet." tabs={[{ name: "Active", test: (t) => ACTIVE.includes(t.state) }, { name: "Finished", test: (t) => !ACTIVE.includes(t.state) }]} columns={[{ name: "Case", cell: (t) => <b>{t.id}</b>, text: (t) => t.id }, { name: "Patient", cell: (t) => t.patientName }, { name: "From", cell: (t) => t.pickup.address }, { name: "Vehicle", cell: (t) => t.plate ?? "—" }, { name: "Arrival", cell: (t) => (ACTIVE.includes(t.state) && t.etaMin !== undefined ? `About ${t.etaMin} min` : "—") }, { name: "Status", cell: (t) => <Status value={t.state} />, text: (t) => plain(t.state) }, { name: "", cell: (t) => <button className="text-action" onClick={() => setOpen(t)}>Track</button> }]} /></Ready>
    {open && <Modal title={`Ambulance ${open.id}`} wide onClose={() => setOpen(null)}><TripCard id={open.id} />{open.state === "completed" && <button className="button button-dark" disabled={busy} onClick={() => void run(() => call("/hospital/receipts", { reference: open.id, kind: "patient", receivedBy: "Emergency desk" }), "Arrival recorded.").then(() => setOpen(null))}>Record arrival</button>}</Modal>}</>;
}

function Requests() {
  const requests = useLive<DonorRequest[]>("/donor-requests", ["donorRequest"]);
  const [open, setOpen] = useState<string | null>(null);
  const [making, setMaking] = useState(false);
  const { busy, run } = useAction();
  return <><Heading title="Donor requests" actions={<button className="button button-dark" onClick={() => setMaking(true)}>New request</button>}>Nearby, compatible donors are asked to donate at your hospital.</Heading><Ready of={[requests]}><Table rows={requests.data ?? []} rowKey={(r) => r.id} empty="No donor requests yet." columns={[{ name: "Request", cell: (r) => <b>{r.id}</b>, text: (r) => r.id }, { name: "Blood", cell: (r) => `${group(r.group)} × ${r.units}` }, { name: "Urgent", cell: (r) => (r.urgent ? "Yes" : "No") }, { name: "Your reference", cell: (r) => r.caseRef ?? "—" }, { name: "Donors accepted", cell: (r) => r.accepted, end: true }, { name: "Created", cell: (r) => when(r.createdAt), text: (r) => r.createdAt }, { name: "Status", cell: (r) => <Status value={r.state} />, text: (r) => plain(r.state) }, { name: "", cell: (r) => <button className="text-action" onClick={() => setOpen(r.id)}>Open</button> }]} /></Ready>
    {making && <Modal title="New donor request" onClose={() => setMaking(false)}><Form busy={busy} submit="Ask donors" fields={[{ name: "group", label: "Patient’s blood group", options: groupOptions(GROUPS), half: true }, { name: "units", label: "Units", type: "number", min: 1, max: 10, value: 1, half: true }, { name: "urgent", label: "Urgency", options: [{ value: "yes", label: "Urgent" }, { value: "no", label: "Planned" }], value: "yes", half: true }, { name: "caseRef", label: "Your case reference", required: false, half: true, maxLength: 60 }]} onSubmit={(v) => void run(() => call("/donor-requests", { ...v, urgent: v.urgent === "yes" }), "Donors are being asked.").then((ok) => { if (ok) { setMaking(false); void requests.reload(); } })} /></Modal>}
    {open && <RequestModal id={open} onClose={() => setOpen(null)} />}</>;
}
function RequestModal({ id, onClose }: { id: string; onClose(): void }) {
  const view = useLive<{ request: DonorRequest; offers: Offer[]; events: AuditEvent[] }>(`/donor-requests/${id}`, ["donorRequest", "offer"]);
  const { busy, run } = useAction();
  const [gave, setGave] = useState<string[]>([]);
  const r = view.data?.request, accepted = view.data?.offers.filter((o) => o.state === "accepted") ?? [];
  const act = (path: string, body: object, done: string) => void run(() => call(`/donor-requests/${id}/${path}`, body), done).then(view.reload);
  const open = r && !["fulfilled", "cancelled"].includes(r.state);
  return <Modal title={`Donor request ${id}`} wide onClose={onClose}><Ready of={[view]}>{r && <><Facts items={[["Status", <Status key="s" value={r.state} />], ["Blood", `${group(r.group)} × ${r.units} ${r.units === 1 ? "unit" : "units"}`], ["Search distance", `${r.radiusKm} km`], ["Donors asked", view.data!.offers.length]]} />
    <h3>Donors who accepted</h3>{accepted.length ? <ul className="donors">{accepted.map((o) => <li key={o.id}><label>{open && <input type="checkbox" checked={gave.includes(o.id)} onChange={(e) => setGave(e.target.checked ? [...gave, o.id] : gave.filter((x) => x !== o.id))} />}<span><b>{o.donorName}</b> {o.distanceKm.toFixed(1)} km away</span></label>{o.donorPhone && <a href={`tel:${o.donorPhone}`}>{o.donorPhone}</a>}</li>)}</ul> : <p className="hint">{r.state === "no_match" ? "No donor accepted nearby. Search a wider area or contact a blood bank." : "No donor has accepted yet. Contact details appear here when one does."}</p>}
    {open && accepted.length > 0 && <p className="hint">Tick the donors who gave blood. Their next donation date is set from today.</p>}
    {open && <div className="row">{r.state === "no_match" && <button className="button button-dark" disabled={busy} onClick={() => act("widen", {}, "Searching a wider area.")}>Search wider</button>}<button className="button button-dark" disabled={busy || !gave.length} onClick={() => act("fulfil", { donatedOfferIds: gave }, "Request completed.")}>Donation received</button><button className="button button-outline-red" disabled={busy} onClick={() => act("cancel", {}, "Request cancelled.")}>Cancel request</button></div>}
    <h3>History</h3><Timeline events={view.data!.events} /></>}</Ready></Modal>;
}

function Receipts() {
  const receipts = useLive<Receipt[]>("/hospital/receipts", ["receipt"]);
  const { busy, run } = useAction();
  const [fix, setFix] = useState<Receipt | null>(null);
  const [round, setRound] = useState(0);
  return <><Heading title="Record arrival">Confirm that a patient or blood reached you.</Heading><Panel title="New record"><Form key={round} busy={busy} submit="Record arrival" fields={[{ name: "reference", label: "Case number", hint: "Ambulance RQ-…, blood order OR-… or donor request DR-…", half: true, maxLength: 40 }, { name: "kind", label: "What arrived?", options: [{ value: "patient", label: "Patient" }, { value: "blood", label: "Blood" }], half: true }, { name: "receivedBy", label: "Received by", half: true }, { name: "note", label: "Note", required: false, half: true }]}
    onSubmit={(v) => void run(async () => { const r = await call<Receipt>("/hospital/receipts", v); if (r.state === "unreconciled") throw new Error(`Saved, but ${r.reference} does not match a case here. Correct it below.`); }, "Arrival recorded.").then(() => { setRound(round + 1); void receipts.reload(); })} /></Panel>
    <Ready of={[receipts]}><Table rows={receipts.data ?? []} rowKey={(r) => r.id} empty="Nothing recorded yet." exportAs="arrivals" columns={[{ name: "Case", cell: (r) => <b>{r.reference}</b>, text: (r) => r.reference }, { name: "Arrived", cell: (r) => plain(r.kind) }, { name: "Received by", cell: (r) => r.receivedBy }, { name: "Note", cell: (r) => r.note ?? "—" }, { name: "Time", cell: (r) => when(r.createdAt), text: (r) => r.createdAt }, { name: "Status", cell: (r) => <Status value={r.state} label={r.state === "matched" ? "Matched" : "Needs a case number"} />, text: (r) => r.state }, { name: "", cell: (r) => r.state === "unreconciled" && <button className="text-action" onClick={() => setFix(r)}>Correct</button> }]} /></Ready>
    {fix && <Modal title="Match this record to a case" onClose={() => setFix(null)}><p>Recorded as “{fix.reference}”.</p><Form busy={busy} submit="Match" fields={[{ name: "reference", label: "Correct case number", maxLength: 40 }]} onSubmit={(v) => void run(() => call(`/hospital/receipts/${fix.id}/reconcile`, v), "Record matched.").then((ok) => { if (ok) { setFix(null); void receipts.reload(); } })} /></Modal>}</>;
}

export const sections: Section[] = [
  { slug: "", name: "Incoming ambulances", icon: "➤", view: Incoming }, { slug: "donors", name: "Donor requests", icon: "♥", view: Requests }, { slug: "arrivals", name: "Record arrival", icon: "✓", view: Receipts }, { slug: "profile", name: "Profile", icon: "●", view: Profile },
];
