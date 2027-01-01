/**
 * Fills the local Firestore emulator with fictional demo data.
 * It deletes what is there, so it refuses to run against a real project.
 */
import { config } from "../src/config.js";
import { col, db } from "../src/firebase.js";
import { sandbox } from "../src/gateway.js";
import { hashOf } from "../src/geo.js";
import { createUser, saveProfile } from "../src/modules/accounts.js";
import { createDonorRequest } from "../src/modules/donors.js";
import { forecastBank } from "../src/modules/forecast.js";
import { applyPayment, placeOrder } from "../src/modules/orders.js";
import { saveUpload } from "../src/modules/uploads.js";
import { SYSTEM } from "../src/events.js";
import { BLOOD_GROUPS, type Bank, type BloodGroup, type Hospital, type Lot, type Order, type Payment, type Role, type Trip, type User, type Vehicle } from "../src/types.js";
import { newId } from "../src/util.js";
import { samplePdf } from "./sample-pdf.js";

if (!config.usingEmulator) {
  console.error("Refusing to run: FIRESTORE_EMULATOR_HOST is not set. Demo data is for the local emulator only.");
  process.exit(1);
}

const PASSWORD = "Demo@1234";
const DAY = 86_400_000;
const daysAgo = (n: number, hour = 10) => new Date(Math.floor(Date.now() / DAY) * DAY - n * DAY + hour * 3_600_000).toISOString();
const dateIn = (n: number) => new Date(Date.now() + n * DAY).toISOString().slice(0, 10);

// A fixed sequence, so every seed gives the same demo.
let state = 20270101;
const random = () => {
  state = (state * 1664525 + 1013904223) % 4294967296;
  return state / 4294967296;
};
const between = (a: number, b: number) => a + Math.floor(random() * (b - a + 1));
const pick = <T>(items: readonly T[]) => items[Math.floor(random() * items.length)]!;

await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${config.projectId}/databases/(default)/documents`, { method: "DELETE" });

async function person(name: string, email: string, role: Role, phone: string, profile: Parameters<typeof saveProfile>[1], hospitalId?: string) {
  const user = await createUser({ name, email, role, phone, password: PASSWORD, verified: true, hospitalId });
  return saveProfile(user, { city: "Lahore", gender: "Prefer not to say", ...profile });
}

// ---- Places (approximate Lahore locations, fictional organisations) ----
const hospitals: Hospital[] = [
  { id: "hosp_city", name: "City General Hospital", city: "Lahore", address: "Jail Road, Lahore", phone: "+924200000001", lat: 31.5394, lng: 74.3331 },
  { id: "hosp_central", name: "Central Medical Centre", city: "Lahore", address: "Gulberg III, Lahore", phone: "+924200000002", lat: 31.5102, lng: 74.3441 },
  { id: "hosp_model", name: "Model Town Clinic", city: "Lahore", address: "Block C, Model Town, Lahore", phone: "+924200000003", lat: 31.4835, lng: 74.3266 },
];
for (const h of hospitals) await col.hospitals.doc(h.id).set(h);

await person("Fahad Ahmed", "admin@resqlink.test", "admin", "+923000000001", { address: "ResQLink office" });
const patient = await person("Areeba Khan", "patient@resqlink.test", "patient", "+923000000002", { address: "Block C, Model Town", dob: "2000-03-12", lat: 31.4805, lng: 74.3239 });
const patient2 = await person("Ali Raza", "patient2@resqlink.test", "patient", "+923000000003", { address: "Johar Town", dob: "1991-07-04", lat: 31.4697, lng: 74.2728 });
await person("Dr Hina Akram", "hospital@resqlink.test", "hospital", "+923000000004", { address: "Jail Road" }, "hosp_city");

const donorList: [string, BloodGroup, number, number, string | undefined][] = [
  ["Sana Malik", "B+", 31.5118, 74.3305, undefined],
  ["Bilal Ahmed", "O-", 31.5012, 74.3366, dateIn(-140)],
  ["Hamza Tariq", "B-", 31.5204, 74.3587, dateIn(-200)],
  ["Mariam Shah", "O+", 31.5321, 74.3189, undefined],
  ["Omar Farooq", "A+", 31.4689, 74.2801, dateIn(-30)], // too recent, so never offered
  ["Zoya Nadeem", "AB-", 31.5497, 74.3436, undefined],
];
for (const [i, [name, bloodGroup, lat, lng, lastDonation]] of donorList.entries()) {
  await person(name, i === 0 ? "donor@resqlink.test" : `donor${i + 1}@resqlink.test`, "donor", `+92300000001${i}`, {
    address: "Lahore", dob: `199${i}-05-20`, lat, lng, bloodGroup, lastDonation, healthConfirmed: true, available: true,
  });
}

const driverList: [string, string, Vehicle["kind"], number, number][] = [
  ["Usman Ali", "LEA-1122", "ambulance", 31.4921, 74.3212],
  ["Kamran Yousaf", "LEB-2040", "ambulance", 31.5187, 74.3498],
  ["Imran Sadiq", "LEC-3307", "courier", 31.5099, 74.3402],
];
for (const [i, [name, plate, kind, lat, lng]] of driverList.entries()) {
  const driver = await person(name, i === 0 ? "driver@resqlink.test" : i === 1 ? "driver2@resqlink.test" : "courier@resqlink.test", "driver", `+92300000002${i}`, { address: "Lahore", licence: `DEMO-${275 + i}` });
  const vehicle: Vehicle = { id: `veh_${i + 1}`, plate, kind, driverId: driver.id, status: "available", lat, lng, geohash: hashOf({ lat, lng }), lastFixAt: new Date().toISOString() };
  await col.vehicles.doc(vehicle.id).set(vehicle);
  await col.users.doc(driver.id).update({ vehicleId: vehicle.id });
}

// ---- Blood banks: two verified, one waiting for an administrator ----
const bankList: [string, string, string, number, number, boolean, number][] = [
  ["Hasan Raza", "bank@resqlink.test", "City Blood Bank", 31.5312, 74.3289, true, 1500],
  ["Nadia Iqbal", "bank2@resqlink.test", "Lahore Blood Centre", 31.5054, 74.3219, true, 1800],
  ["Tariq Mehmood", "bank3@resqlink.test", "Ravi Blood Services", 31.5831, 74.3209, false, 1400],
];
const banks: Bank[] = [];
for (const [i, [name, email, bankName, lat, lng, verified, fee]] of bankList.entries()) {
  const owner = await person(name, email, "bank", `+92300000003${i}`, { address: `${bankName}, Lahore`, lat, lng, bankName, bankLicence: `BTA-${1200 + i}` });
  const ref = col.banks.doc(owner.bankId!);
  if (verified) await ref.update({ status: "verified", statusReason: "Demo licence checked" });
  const bank = (await ref.get()).data() as Bank;
  banks.push(bank);
  if (!verified) continue;
  const amounts: Record<BloodGroup, number> = { "A+": 57, "A-": 21, "B+": 64, "B-": 24, "AB+": 18, "AB-": 4, "O+": 97, "O-": 14 };
  for (const [g, group] of BLOOD_GROUPS.entries()) {
    const units = Math.max(2, Math.round(amounts[group] / (i + 1)));
    const older = Math.ceil(units / 3);
    for (const [part, expiry] of [[older, 5 + g], [units - older, 24 + g]] as const) {
      if (part <= 0) continue;
      const lot: Lot = { id: newId("lot"), bankId: bank.id, group, units: part, held: 0, expiry: dateIn(expiry), fee: group.startsWith("AB") ? fee + 500 : fee, createdAt: daysAgo(3) };
      await col.lots.doc(lot.id).set(lot);
    }
  }

  // ---- 150 days of generated demand, marked as sample history ----
  const rate: Record<BloodGroup, number> = { "A+": 2.6, "A-": 0.7, "B+": 3.1, "B-": 0.8, "AB+": 0.9, "AB-": 0.5, "O+": 3.8, "O-": 1.0 };
  let batch = db.batch();
  for (let d = 150; d >= 1; d--) {
    const date = dateIn(-d);
    const weekend = [0, 6].includes(new Date(date).getUTCDay()) ? 1.35 : 0.9;
    const groups = Object.fromEntries(
      BLOOD_GROUPS.map((g) => {
        const mean = (rate[g] * weekend * (1 + (150 - d) / 900)) / (i + 1);
        let n = 0;
        for (let t = random(); t > Math.exp(-mean); t *= random()) n++; // Poisson
        return [g, n];
      }),
    );
    batch.set(col.demand.doc(`${bank.id}_${date}`), { bankId: bank.id, date, groups, synthetic: true });
    if (d % 100 === 0) { await batch.commit(); batch = db.batch(); }
  }
  await batch.commit();
}

// ---- Closed orders and trips from the last 30 days, for reports ----
const requisition = await saveUpload(patient.id, samplePdf(["SAMPLE REQUISITION - DEMO DATA", "City General Hospital", "Patient: Areeba Khan", "Group: O+    Units: 2", "Reference: RX-DEMO"]));
const requisition2 = await saveUpload(patient2.id, samplePdf(["SAMPLE REQUISITION - DEMO DATA", "City General Hospital", "Patient: Ali Raza", "Group: O+    Units: 2", "Reference: RX-1042"]));
let orderNo = 1000;
let txnNo = 100;
let tripNo = 1000;
const people: [User, string][] = [[patient, requisition.id], [patient2, requisition2.id]];
for (let d = 30; d >= 1; d--) {
  for (let n = between(0, 2); n > 0; n--) {
    const [who, file] = pick(people);
    const bank = pick(banks.slice(0, 2));
    const group = pick(BLOOD_GROUPS);
    const units = between(1, 3);
    const fee = bank === banks[0] ? 1500 : 1800;
    const at = daysAgo(d, between(4, 15));
    const roll = random();
    const end: Order["state"] = roll < 0.82 ? "fulfilled" : roll < 0.92 ? "refunded" : "closed_unpaid";
    const id = `OR-${++orderNo}`;
    const ref = newId("sbx");
    const txnId = `TX-${++txnNo}`;
    const receiptNo = end === "closed_unpaid" ? undefined : `RCPT-${txnNo}`;
    const order: Order = { id, patientId: who.id, patientName: who.name, bankId: bank.id, bankName: bank.name, group, units, method: "pickup", requisitionId: file, amount: units * fee, state: end, reservations: [], paymentRef: ref, receiptNo, createdAt: at, updatedAt: at };
    const payment: Payment = { ref, txnId, orderId: id, bankId: bank.id, patientId: who.id, patientName: who.name, amount: order.amount, method: pick(["jazzcash", "easypaisa", "card"] as const), status: end === "fulfilled" ? "paid" : end === "refunded" ? "refunded" : "failed", receiptNo, createdAt: at, updatedAt: at };
    await col.orders.doc(id).set(order);
    await col.payments.doc(ref).set(payment);
    await col.events.doc(newId("ev")).set({ id: newId("ev"), at, action: `order.${end}`, text: `${id} ${end.replace("_", " ")} (sample history)`, actorId: "system", actorName: "ResQLink", actorRole: "system", caseId: id, bankId: bank.id });
  }
  for (let n = between(0, 2); n > 0; n--) {
    const hospital = pick(hospitals);
    const at = daysAgo(d, between(1, 20));
    const id = `RQ-${++tripNo}`;
    const accepted = new Date(Date.parse(at) + between(15, 110) * 1000).toISOString();
    const trip: Trip = { id, kind: "ambulance", requesterId: patient2.id, patientId: patient2.id, patientName: patient2.name, hospitalId: hospital.id, pickup: { address: "Johar Town", lat: 31.4697, lng: 74.2728 }, destination: { address: hospital.name, lat: hospital.lat, lng: hospital.lng }, state: random() < 0.9 ? "completed" : "cancelled", triedVehicleIds: [], assignments: [{ driverId: "sample", driverName: "Usman Ali", vehicleId: "veh_1", plate: "LEA-1122", at: accepted, current: true }], createdAt: at, updatedAt: at };
    await col.trips.doc(id).set(trip);
  }
}
await col.counters.doc("orders").set({ value: orderNo });
await col.counters.doc("payments").set({ value: txnNo });
await col.counters.doc("trips").set({ value: tripNo });

// ---- Live cases, made through the same code the app uses ----
const { payment } = await placeOrder(patient2, {
  bankId: banks[0]!.id, group: "O+", units: 2, method: "delivery", requisitionId: requisition2.id, payWith: "jazzcash",
  destination: { address: hospitals[0]!.name, lat: hospitals[0]!.lat, lng: hospitals[0]!.lng },
});
await sandbox.authorise(payment.ref, "succeeded");
await applyPayment(payment.ref);
await createDonorRequest(patient2, { group: "B+", units: 1, place: { address: hospitals[2]!.name, lat: hospitals[2]!.lat, lng: hospitals[2]!.lng }, urgent: true });
for (const bank of banks.slice(0, 2)) {
  await forecastBank(bank, SYSTEM).catch((e: Error) => console.warn(`Forecast skipped: ${e.message}`));
}

console.log(`
Demo data is ready. Password for every account: ${PASSWORD}
  Admin            admin@resqlink.test
  Patient          patient@resqlink.test, patient2@resqlink.test
  Donor            donor@resqlink.test
  Driver           driver@resqlink.test, driver2@resqlink.test
  Blood courier    courier@resqlink.test
  Blood bank       bank@resqlink.test (bank3@resqlink.test is waiting for verification)
  Hospital staff   hospital@resqlink.test
`);
process.exit(0);
