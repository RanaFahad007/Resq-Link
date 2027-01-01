"use client";
import dynamic from "next/dynamic";
import { useEffect, useState } from "react";
import { Facts, Form, Heading, Panel, Ready, Status, Steps } from "@/components/ui";
import { call, file } from "@/lib/api";
import { group, when } from "@/lib/format";
import { useAction, useLive, useSession } from "@/lib/session";
import type { AuditEvent, Bank, Fix, Trip, User } from "@/lib/types";

export const LiveMap = dynamic(() => import("@/components/map"), { ssr: false, loading: () => <div className="map empty">Loading map…</div> });

export function Timeline({ events }: { events: AuditEvent[] }) {
  return <ol className="timeline">{events.map((e) => <li key={e.id}><div><b>{e.text}</b><span>{e.actorName} · {e.actorRole}</span></div><time>{when(e.at)}</time></li>)}</ol>;
}

const MILESTONES = ["Requested", "Driver assigned", "At pickup", "On the way", "Arrived"];
const STAGE: Record<string, number> = { searching: 0, offered: 0, no_vehicle: 0, cancelled: 0, assigned: 1, at_pickup: 2, on_the_way: 3, completed: 4 };

/** One trip with its live position. */
export function TripCard({ id }: { id: string }) {
  const { listen } = useSession();
  const { data, error, reload } = useLive<{ trip: Trip; events: AuditEvent[] }>(`/trips/${id}`, ["trip"]);
  const [moved, setMoved] = useState<{ fix: Fix; etaMin?: number } | null>(null);
  const [, tick] = useState(0);
  useEffect(() => listen((event, p) => { if (event === "trip:fix" && p.tripId === id) setMoved(p as unknown as { fix: Fix; etaMin?: number }); }), [listen, id]);
  useEffect(() => { const t = setInterval(() => tick((n) => n + 1), 15_000); return () => clearInterval(t); }, []);
  const trip = data?.trip;
  const fix = moved && (!trip?.lastFix || moved.fix.at > trip.lastFix.at) ? moved.fix : trip?.lastFix;
  const age = fix ? Math.max(0, Math.round((Date.now() - Date.parse(fix.at)) / 60_000)) : null;
  const moving = trip && ["assigned", "at_pickup", "on_the_way"].includes(trip.state);
  return <Ready of={[{ data, error, reload }]}>{trip && <>
    <Steps steps={trip.kind === "delivery" ? ["Requested", "Courier assigned", "At blood bank", "On the way", "Delivered"] : MILESTONES} at={trip.state === "completed" ? 5 : STAGE[trip.state] ?? 0} />
    <LiveMap route={trip.route} pins={[{ ...trip.pickup, label: `Pickup: ${trip.pickup.address}`, kind: "start" }, { ...trip.destination, label: `Destination: ${trip.destination.address}`, kind: "end" }, ...(fix && moving ? [{ lat: fix.lat, lng: fix.lng, label: `${trip.plate ?? "Vehicle"}, ${when(fix.at)}`, kind: "vehicle" as const }] : [])]} />
    {moving && age !== null && age >= 2 && <p className="hint">Last location is {age} minutes old. The driver’s phone may be offline.</p>}
    <Facts items={[["Status", <Status key="s" value={trip.state} />], ["Patient", trip.patientName], ["Driver", trip.driverName], ["Driver phone", trip.driverPhone && <a key="p" href={`tel:${trip.driverPhone}`}>{trip.driverPhone}</a>], ["Vehicle", trip.plate], ["Last location", fix && when(fix.at)], ["Arrival", moving && (moved?.etaMin ?? trip.etaMin) !== undefined ? `About ${moved?.etaMin ?? trip.etaMin} min (${trip.etaSource === "road" ? "road route, no live traffic" : "straight-line estimate"})` : undefined], ["Pickup", trip.pickup.address], ["Destination", trip.destination.address]]} />
  </>}</Ready>;
}

/** The uploaded requisition, for the patient's own bank only. */
export function Document({ id }: { id: string }) {
  const [state, setState] = useState<{ url: string; type: string } | string | null>(null);
  useEffect(() => {
    let url = "", live = true;
    file(id).then((f) => { url = f.url; if (live) setState(f); else URL.revokeObjectURL(url); }, (e: Error) => live && setState(e.message));
    return () => { live = false; if (url) URL.revokeObjectURL(url); };
  }, [id]);
  if (state === null) return <div className="document empty"><span className="spinner" /> Loading document…</div>;
  if (typeof state === "string") return <div className="document empty" role="alert">{state}</div>;
  return <div className="document">{state.type === "application/pdf" ? <iframe src={state.url} title="Uploaded prescription" /> : <img src={state.url} alt="Uploaded prescription" />}<a href={state.url} target="_blank" rel="noreferrer">Open full size</a></div>;
}

export function Profile() {
  const { user, bank, refresh } = useSession();
  const { busy, run } = useAction();
  const isNewBank = user!.role === "bank" && !bank;
  const [spot, setSpot] = useState<{ lat: number; lng: number } | null>(null);
  return <><Heading title={isNewBank ? "Blood bank details" : "Profile"}>{isNewBank ? "An administrator checks these before your stock is shown to patients." : user!.email}</Heading>
    {bank && <Panel title={bank.name} note={`Licence ${bank.licenceNo}`} action={<Status value={bank.status} />}><p className="hint">{bank.status === "pending" ? "Waiting for an administrator to check the licence." : bank.statusReason}</p></Panel>}
    <Panel title="Contact details"><Form key={`${user!.id}${spot?.lat}`} busy={busy} submit="Save" fields={[
      { name: "name", label: "Your name", value: user!.name, half: true }, { name: "phone", label: "Phone", value: user!.phone, half: true },
      ...(isNewBank ? [{ name: "bankName", label: "Blood bank name", half: true }, { name: "bankLicence", label: "Licence number", half: true }] : []),
      { name: "city", label: "City", value: user!.profile.city, half: true }, { name: "address", label: "Address", value: user!.profile.address, half: true },
      ...(user!.role === "bank" ? [{ name: "lat", label: "Latitude", type: "number", step: "any", value: spot?.lat ?? user!.profile.lat, min: -90, max: 90, half: true }, { name: "lng", label: "Longitude", type: "number", step: "any", value: spot?.lng ?? user!.profile.lng, min: -180, max: 180, half: true, hint: "Patients see your distance from this point." }] : []),
    ]} onSubmit={(v) => void run(async () => { await call<{ user: User; bank: Bank | null }>("/me", v, "PATCH"); await refresh(); }, "Saved.")}>
      {user!.role === "bank" && <button type="button" className="button" onClick={() => void run(() => new Promise<void>((ok, no) => navigator.geolocation.getCurrentPosition((p) => { setSpot({ lat: +p.coords.latitude.toFixed(6), lng: +p.coords.longitude.toFixed(6) }); ok(); }, () => no(new Error("Location is not available. Type the coordinates instead.")))))}>Use this computer’s location</button>}
    </Form></Panel></>;
}
export const groupOptions = (groups: readonly string[]) => groups.map((g) => ({ value: g, label: group(g) }));
