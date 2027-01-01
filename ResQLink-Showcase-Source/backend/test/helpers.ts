import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { samplePdf } from "../scripts/sample-pdf.js";
import { createApp } from "../src/app.js";
import { config } from "../src/config.js";
import { col } from "../src/firebase.js";
import { hashOf } from "../src/geo.js";
import { createUser } from "../src/modules/accounts.js";
import { startRealtime } from "../src/realtime.js";
import type { Bank, BloodGroup, Hospital, Lot, Profile, Role, User, Vehicle } from "../src/types.js";
import { newId, now } from "../src/util.js";
import { createSession } from "../src/auth.js";

export const HOME = { lat: 31.48, lng: 74.32 };
export const HOSPITAL = { address: "City General Hospital", lat: 31.5394, lng: 74.3331 };

export async function clearDatabase() {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) throw new Error("Tests need the Firestore emulator. Run: npm run test:emulators");
  await fetch(`http://${host}/emulator/v1/projects/${config.projectId}/databases/(default)/documents`, { method: "DELETE" });
}

export let base = "";
export async function startServer(): Promise<Server> {
  config.callbackSecret = "test-secret";
  config.mapsProvider = "none"; // no network in tests
  const server = createServer(createApp());
  startRealtime(server);
  await new Promise<void>((r) => server.listen(0, "127.0.0.1", r));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  return server;
}

export type Client = { user: User; token: string; call: typeof call };
type Reply = { status: number; body: any };

export async function call(method: string, path: string, body?: unknown, token?: string): Promise<Reply> {
  const response = await fetch(`${base}/api${path}`, {
    method,
    headers: { ...(body instanceof FormData ? {} : { "Content-Type": "application/json" }), ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : body instanceof FormData ? body : JSON.stringify(body),
  });
  const text = await response.text();
  return { status: response.status, body: text && response.headers.get("content-type")?.includes("json") ? JSON.parse(text) : text };
}

let n = 0;
export async function member(role: Role, profile: Profile = {}, extra: Partial<User> = {}) {
  n++;
  const user = await createUser({ name: `${role} ${n}`, email: `${role}${n}@example.com`, phone: `+9230000${String(n).padStart(5, "0")}`, role, password: "Password1", verified: true });
  const full = { ...user, ...extra, profileComplete: true, profile: { ...profile, ...(profile.lat !== undefined ? { geohash: hashOf({ lat: profile.lat, lng: profile.lng! }) } : {}) } };
  await col.users.doc(user.id).set(full);
  const token = await createSession(user.id);
  return { user: full as User, token, call: (method: string, path: string, body?: unknown) => call(method, path, body, token) };
}

export async function bankWith(stock: { group: BloodGroup; units: number; expiry?: string; fee?: number }[], options: Partial<Bank> = {}) {
  const id = newId("bank");
  const staff = await member("bank", {}, { bankId: id });
  const bank: Bank = { id, name: `Bank ${n}`, city: "Lahore", address: "Lahore", phone: "+924200000000", licenceNo: "T-1", lat: 31.5, lng: 74.33, status: "verified", ownerId: staff.user.id, deliveryFee: 300, createdAt: now(), ...options };
  await col.banks.doc(id).set(bank);
  const lots: Lot[] = stock.map((s) => ({ id: newId("lot"), bankId: id, held: 0, expiry: "2099-01-01", fee: 1500, createdAt: now(), ...s }));
  for (const lot of lots) await col.lots.doc(lot.id).set(lot);
  return { bank, staff, lots };
}

export const lot = async (id: string) => (await col.lots.doc(id).get()).data() as Lot;

export async function donorAt(bloodGroup: BloodGroup, lat: number, lng: number, extra: Profile = {}) {
  return member("donor", { bloodGroup, lat, lng, dob: "1995-01-01", healthConfirmed: true, available: true, ...extra });
}

export async function driverAt(lat: number, lng: number, kind: Vehicle["kind"] = "ambulance") {
  const driver = await member("driver", { licence: "L-1" });
  const vehicle: Vehicle = { id: newId("veh"), plate: `T-${n}`, kind, driverId: driver.user.id, status: "available", lat, lng, geohash: hashOf({ lat, lng }), lastFixAt: now() };
  await col.vehicles.doc(vehicle.id).set(vehicle);
  return { ...driver, vehicle };
}

export async function hospitalStaff() {
  const hospital: Hospital = { id: newId("hosp"), name: HOSPITAL.address, city: "Lahore", phone: "+924200000000", ...HOSPITAL };
  await col.hospitals.doc(hospital.id).set(hospital);
  return { hospital, ...(await member("hospital", {}, { hospitalId: hospital.id })) };
}

export async function requisition(patient: Client | Awaited<ReturnType<typeof member>>) {
  const form = new FormData();
  form.set("file", new Blob([new Uint8Array(samplePdf(["SAMPLE"]))], { type: "application/pdf" }), "requisition.pdf");
  return (await patient.call("POST", "/uploads", form)).body.id as string;
}

export async function order(patient: Awaited<ReturnType<typeof member>>, bankId: string, group: BloodGroup, units: number, extra: object = {}) {
  return patient.call("POST", "/orders", { bankId, group, units, method: "pickup", requisitionId: await requisition(patient), payWith: "card", ...extra });
}
