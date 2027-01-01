import { getMessaging } from "firebase-admin/messaging";
import { config } from "./config.js";
import { col, find } from "./firebase.js";
import { emitNotification } from "./realtime.js";
import type { AuditEvent, Role, User } from "./types.js";
import { newId, now } from "./util.js";

export type Actor = { id: string; name: string; role: Role | "system" };
export const SYSTEM: Actor = { id: "system", name: "ResQLink", role: "system" };
export const actorOf = (user: User): Actor => ({ id: user.id, name: user.name, role: user.role });

type Entry = Omit<AuditEvent, "id" | "at" | "actorId" | "actorName" | "actorRole">;

/**
 * Writes an audit event. Pass the transaction that makes the change, so the
 * record and its history are saved together or not at all.
 */
export function audit(
  writer: { set(ref: FirebaseFirestore.DocumentReference, data: object): unknown },
  actor: Actor,
  entry: Entry,
) {
  const id = newId("ev");
  writer.set(col.events.doc(id), {
    id,
    at: now(),
    actorId: actor.id,
    actorName: actor.name,
    actorRole: actor.role,
    ...entry,
  });
}

export async function auditNow(actor: Actor, entry: Entry) {
  const batch = col.events.firestore.batch();
  audit(batch, actor, entry);
  await batch.commit();
}

/** Saves an alert, sends it to open apps and, when enabled, as a push message. */
export async function notify(
  userIds: (string | undefined)[],
  message: { title: string; body: string; entity?: string; entityId?: string },
) {
  const targets = [...new Set(userIds.filter((id): id is string => Boolean(id)))];
  await Promise.all(
    targets.map(async (userId) => {
      const record = { id: newId("nt"), userId, read: false, createdAt: now(), ...message };
      await col.notifications.doc(record.id).set(record);
      emitNotification(userId, record);
      if (config.pushProvider === "fcm") await push(userId, message);
    }),
  );
}

async function push(userId: string, message: { title: string; body: string; entity?: string; entityId?: string }) {
  const user = await find<User>(col.users.doc(userId));
  if (!user?.pushTokens?.length) return;
  try {
    await getMessaging().sendEachForMulticast({
      tokens: user.pushTokens,
      notification: { title: message.title, body: message.body },
      data: { entity: message.entity ?? "", entityId: message.entityId ?? "" },
    });
  } catch (error) {
    // The alert is already saved and shown in the app, so a push failure is not fatal.
    console.error("Push message failed:", error);
  }
}

export async function notifyRole(role: Role, message: Parameters<typeof notify>[1]) {
  const snap = await col.users.where("role", "==", role).get();
  await notify(snap.docs.map((d) => d.id), message);
}

/** Next human-readable number, such as OR-1043. Call before any writes in the transaction. */
export async function nextNumber(tx: FirebaseFirestore.Transaction, name: string, start = 1000) {
  const ref = col.counters.doc(name);
  const value = (((await tx.get(ref)).data()?.value as number | undefined) ?? start) + 1;
  return { value, save: () => tx.set(ref, { value }) };
}
