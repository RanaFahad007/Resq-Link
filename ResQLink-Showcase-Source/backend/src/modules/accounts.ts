import { Router } from "express";
import { getAuth } from "firebase-admin/auth";
import { z } from "zod";
import { allow, clearLimit, createSession, limit, revokeSessions, signedIn } from "../auth.js";
import { config, policy } from "../config.js";
import { ApiError, badRequest, conflict, unauthorized } from "../errors.js";
import { actorOf, audit, auditNow } from "../events.js";
import { col, db, find, list } from "../firebase.js";
import { hashOf } from "../geo.js";
import { sendCode } from "../mail.js";
import * as s from "../schemas.js";
import type { Bank, Role, User } from "../types.js";
import { checkPassword, hashPassword, inMinutes, isPast, newId, now, publicUser, sha256, sixDigits, today } from "../util.js";

type Purpose = "verify" | "reset";
type Challenge = { userId: string; purpose: Purpose; codeHash: string; expiresAt: string; attempts: number };
const challengeRef = (userId: string, purpose: Purpose) => col.challenges.doc(`${userId}_${purpose}`);

async function startChallenge(user: User, purpose: Purpose) {
  const code = sixDigits();
  const challenge: Challenge = {
    userId: user.id,
    purpose,
    codeHash: sha256(`${user.id}:${code}`),
    expiresAt: inMinutes(policy.challenge.minutes),
    attempts: 0,
  };
  await challengeRef(user.id, purpose).set(challenge);
  await sendCode(user.email, purpose, code);
}

/** Checks a code and applies `change` in the same transaction that deletes the challenge. */
async function completeChallenge(
  user: User,
  purpose: Purpose,
  code: string,
  change: (tx: FirebaseFirestore.Transaction) => void,
) {
  const ok = await db.runTransaction(async (tx) => {
    const ref = challengeRef(user.id, purpose);
    const challenge = (await tx.get(ref)).data() as Challenge | undefined;
    if (!challenge || isPast(challenge.expiresAt) || challenge.attempts >= policy.challenge.maxAttempts) {
      return false;
    }
    if (challenge.codeHash !== sha256(`${user.id}:${code}`)) {
      tx.update(ref, { attempts: challenge.attempts + 1 });
      return false;
    }
    tx.delete(ref);
    change(tx);
    return true;
  });
  if (!ok) throw badRequest("That code is wrong or has expired. Request a new one.");
}

export async function findByEmail(address: string) {
  const entry = await find<{ userId: string }>(col.emails.doc(sha256(address)));
  return entry ? find<User>(col.users.doc(entry.userId)) : null;
}

type NewUser = {
  name: string;
  email: string;
  phone: string;
  role: Role;
  password?: string;
  verified?: boolean;
  hospitalId?: string;
};

/** Creates the account and claims its email address together, so an address is used once. */
export async function createUser(input: NewUser) {
  const user: User = {
    id: newId("u"),
    name: input.name,
    email: input.email,
    phone: input.phone,
    passwordHash: input.password ? await hashPassword(input.password) : "",
    role: input.role,
    verified: input.verified ?? false,
    status: "active",
    profileComplete: false,
    profile: {},
    hospitalId: input.hospitalId,
    createdAt: now(),
  };
  const emailRef = col.emails.doc(sha256(input.email));
  await db.runTransaction(async (tx) => {
    if ((await tx.get(emailRef)).exists) throw conflict("An account already exists for this email.");
    tx.set(emailRef, { userId: user.id });
    tx.set(col.users.doc(user.id), user);
    audit(tx, actorOf(user), { action: "account.created", text: `${user.name} registered as ${user.role}`, targetId: user.id });
  });
  return user;
}

export const profileSchema = z
  .object({
    name: s.text(100),
    phone: s.phone,
    dob: s.date.refine((d) => d < today(), "Date of birth must be in the past."),
    gender: z.enum(["Female", "Male", "Prefer not to say"]),
    cnic: z.string().trim().regex(/^(\d{5}-?\d{7}-?\d)?$/, "Use the format 12345-1234567-1."),
    city: s.text(80),
    address: s.text(300),
    lat: s.lat,
    lng: s.lng,
    bloodGroup: s.bloodGroup,
    lastDonation: s.date.refine((d) => d <= today(), "This date is in the future.").nullable(),
    healthConfirmed: z.boolean(),
    available: z.boolean(),
    licence: s.text(60),
    bankName: s.text(120),
    bankLicence: s.text(60),
  })
  .partial()
  .strict();

export async function saveProfile(user: User, input: z.infer<typeof profileSchema>) {
  const { name, phone, bankName, bankLicence, lastDonation, ...fields } = input;
  const profile = { ...user.profile, ...fields };
  if (lastDonation === null) delete profile.lastDonation;
  else if (lastDonation) profile.lastDonation = lastDonation;
  if (profile.lat !== undefined && profile.lng !== undefined) {
    profile.geohash = hashOf({ lat: profile.lat, lng: profile.lng });
  }
  const complete = Boolean(
    profile.city &&
      profile.address &&
      (user.role !== "donor" || (profile.bloodGroup && profile.dob && profile.lat !== undefined)) &&
      (user.role !== "driver" || profile.licence) &&
      (user.role !== "bank" || user.bankId || (bankName && bankLicence && profile.lat !== undefined)),
  );
  const next: User = {
    ...user,
    name: name ?? user.name,
    phone: phone ?? user.phone,
    profile,
    profileComplete: complete,
  };

  await db.runTransaction(async (tx) => {
    const fresh = (await tx.get(col.users.doc(user.id))).data() as User;
    // A bank account registers its bank once; an administrator then verifies it (UC02).
    if (user.role === "bank" && !fresh.bankId && complete && bankName && bankLicence) {
      const bank: Bank = {
        id: newId("bank"),
        name: bankName,
        licenceNo: bankLicence,
        city: profile.city!,
        address: profile.address!,
        phone: next.phone,
        lat: profile.lat!,
        lng: profile.lng!,
        status: "pending",
        ownerId: user.id,
        deliveryFee: 300,
        createdAt: now(),
      };
      tx.set(col.banks.doc(bank.id), bank);
      next.bankId = bank.id;
      audit(tx, actorOf(user), { action: "bank.registered", text: `${bank.name} submitted for verification`, targetId: bank.id, bankId: bank.id });
    }
    tx.update(col.users.doc(user.id), {
      name: next.name,
      phone: next.phone,
      profile: next.profile,
      profileComplete: next.profileComplete,
      ...(next.bankId ? { bankId: next.bankId } : {}),
    });
    audit(tx, actorOf(next), { action: "account.profile", text: `${next.name} updated their profile`, targetId: user.id });
  });
  return next;
}

export const accounts = Router();

accounts.post("/auth/register", async (req, res) => {
  const input = z
    .object({
      name: s.text(100),
      email: s.email,
      phone: s.phone,
      password: s.password,
      // Hospital staff and administrators are created by an administrator.
      role: z.enum(["patient", "donor", "driver", "bank"]),
    })
    .parse(req.body);
  limit(`register:${req.ip}`, 100, 60); // a whole campus can share one address
  const user = await createUser(input);
  await startChallenge(user, "verify");
  res.status(201).json({ token: await createSession(user.id), user: publicUser(user) });
});

accounts.post("/auth/login", async (req, res) => {
  const input = z.object({ email: s.email, password: z.string().min(1).max(128) }).parse(req.body);
  const key = `login:${input.email}`;
  limit(key);
  limit(`login:${req.ip}`, 300);
  const user = await findByEmail(input.email);
  if (!user || !user.passwordHash || !(await checkPassword(input.password, user.passwordHash))) {
    throw unauthorized("Those sign-in details do not match an account.");
  }
  if (user.status === "suspended") {
    throw new ApiError(403, "suspended", "This account is suspended. Contact ResQLink support.");
  }
  clearLimit(key);
  await auditNow(actorOf(user), { action: "account.signed_in", text: `${user.name} signed in`, targetId: user.id });
  res.json({ token: await createSession(user.id), user: publicUser(user) });
});

/** Exchanges a Google or phone sign-in made in the app for a ResQLink session. */
accounts.post("/auth/firebase", async (req, res) => {
  if (config.usingEmulator) {
    throw new ApiError(503, "not_configured", "Google and phone sign-in need the real Firebase project. Use email and password.");
  }
  const input = z
    .object({ idToken: z.string().min(1), role: z.enum(["patient", "donor", "driver", "bank"]) })
    .parse(req.body);
  const claims = await getAuth()
    .verifyIdToken(input.idToken, true)
    .catch(() => {
      throw unauthorized("That sign-in could not be verified. Try again.");
    });
  if (claims.email && !claims.email_verified) throw unauthorized("Verify this email address with its provider first.");
  const address = claims.email?.toLowerCase() ?? `${claims.uid}@phone.resqlink.local`;
  let user = await findByEmail(address);
  user ??= await createUser({
    name: claims.name ?? "ResQLink member",
    email: address,
    phone: claims.phone_number ?? "",
    role: input.role,
    verified: true,
  });
  if (user.status === "suspended") {
    throw new ApiError(403, "suspended", "This account is suspended. Contact ResQLink support.");
  }
  if (!user.verified) {
    // The address was registered here but never proven. Its password may belong to
    // someone else, so drop it now that the real owner has signed in.
    await revokeSessions(user.id);
    await col.users.doc(user.id).update({ verified: true, passwordHash: "" });
    user = { ...user, verified: true, passwordHash: "" };
  }
  res.json({ token: await createSession(user.id), user: publicUser(user) });
});

accounts.post("/auth/forgot", async (req, res) => {
  const input = z.object({ email: s.email }).parse(req.body);
  limit(`forgot:${input.email}`, 5, 30);
  const user = await findByEmail(input.email);
  if (user && user.status === "active") await startChallenge(user, "reset");
  // The same answer either way, so this cannot be used to discover accounts.
  res.json({ message: "If an account uses that email, a 6-digit code has been sent." });
});

accounts.post("/auth/reset", async (req, res) => {
  const input = z.object({ email: s.email, code: s.code, password: s.password }).parse(req.body);
  limit(`reset:${input.email}`, 10, 30);
  const user = await findByEmail(input.email);
  if (!user) throw badRequest("That code is wrong or has expired. Request a new one.");
  const passwordHash = await hashPassword(input.password);
  await completeChallenge(user, "reset", input.code, (tx) => {
    tx.update(col.users.doc(user.id), { passwordHash, verified: true });
    audit(tx, actorOf(user), { action: "account.password_reset", text: `${user.name} reset their password`, targetId: user.id });
  });
  await revokeSessions(user.id);
  res.json({ message: "Password changed. Sign in with your new password." });
});

accounts.post("/auth/verify", signedIn, async (req, res) => {
  const input = z.object({ code: s.code }).parse(req.body);
  if (!req.user.verified) {
    await completeChallenge(req.user, "verify", input.code, (tx) => {
      tx.update(col.users.doc(req.user.id), { verified: true });
      audit(tx, actorOf(req.user), { action: "account.verified", text: `${req.user.name} verified their email`, targetId: req.user.id });
    });
  }
  res.json({ user: publicUser({ ...req.user, verified: true }) });
});

accounts.post("/auth/resend", signedIn, async (req, res) => {
  limit(`resend:${req.user.id}`, 5, 30);
  if (!req.user.verified) await startChallenge(req.user, "verify");
  res.json({ message: "A new code has been sent." });
});

accounts.post("/auth/logout", signedIn, async (req, res) => {
  await col.sessions.doc(req.sessionId).delete();
  res.status(204).end();
});

accounts.get("/me", signedIn, async (req, res) => {
  const bank = req.user.bankId ? await find<Bank>(col.banks.doc(req.user.bankId)) : null;
  res.json({ user: publicUser(req.user), bank });
});

accounts.patch("/me", signedIn, allow(), async (req, res) => {
  const user = await saveProfile(req.user, profileSchema.parse(req.body));
  const bank = user.bankId ? await find<Bank>(col.banks.doc(user.bankId)) : null;
  res.json({ user: publicUser(user), bank });
});

accounts.post("/me/push-token", signedIn, async (req, res) => {
  const { token } = z.object({ token: s.text(4096) }).parse(req.body);
  const tokens = [token, ...(req.user.pushTokens ?? []).filter((t) => t !== token)].slice(0, 5);
  await col.users.doc(req.user.id).update({ pushTokens: tokens });
  res.status(204).end();
});

accounts.get("/notifications", signedIn, async (req, res) => {
  const items = await list<{ createdAt: string }>(col.notifications.where("userId", "==", req.user.id));
  res.json(items.sort((a, b) => b.createdAt.localeCompare(a.createdAt)).slice(0, 50));
});

accounts.post("/notifications/read", signedIn, async (req, res) => {
  const snap = await col.notifications.where("userId", "==", req.user.id).where("read", "==", false).get();
  await Promise.all(snap.docs.map((d) => d.ref.update({ read: true })));
  res.status(204).end();
});
