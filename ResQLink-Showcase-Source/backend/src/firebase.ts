import { applicationDefault, getApps, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { config } from "./config.js";

const app =
  getApps()[0] ??
  initializeApp(
    config.usingEmulator
      ? { projectId: config.projectId }
      : { projectId: config.projectId, credential: applicationDefault() },
  );

export const db = getFirestore(app);
db.settings({ ignoreUndefinedProperties: true });

export const col = {
  users: db.collection("users"),
  emails: db.collection("emails"),
  sessions: db.collection("sessions"),
  challenges: db.collection("challenges"),
  banks: db.collection("banks"),
  hospitals: db.collection("hospitals"),
  vehicles: db.collection("vehicles"),
  lots: db.collection("lots"),
  orders: db.collection("orders"),
  payments: db.collection("payments"),
  gateway: db.collection("sandboxGateway"),
  donorRequests: db.collection("donorRequests"),
  offers: db.collection("offers"),
  trips: db.collection("trips"),
  events: db.collection("events"),
  notifications: db.collection("notifications"),
  uploads: db.collection("uploads"),
  receipts: db.collection("hospitalReceipts"),
  demand: db.collection("demandDaily"),
  forecasts: db.collection("forecasts"),
  counters: db.collection("counters"),
};

/** Runs a list query and returns plain typed records. */
export async function list<T>(query: FirebaseFirestore.Query): Promise<T[]> {
  return (await query.get()).docs.map((d) => d.data() as T);
}

export async function find<T>(ref: FirebaseFirestore.DocumentReference): Promise<T | null> {
  const snap = await ref.get();
  return snap.exists ? (snap.data() as T) : null;
}
