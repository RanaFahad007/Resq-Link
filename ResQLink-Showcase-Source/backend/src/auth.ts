import type { NextFunction, Request, Response } from "express";
import { policy } from "./config.js";
import { ApiError, forbidden, unauthorized } from "./errors.js";
import { col, find } from "./firebase.js";
import type { Role, User } from "./types.js";
import { isPast, newToken, now, sha256 } from "./util.js";

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      user: User;
      sessionId: string;
    }
  }
}

type Session = { id: string; userId: string; expiresAt: string; createdAt: string };

/** Only the hash of a token is stored, so a database leak does not expose sessions. */
export async function createSession(userId: string) {
  const token = newToken();
  const id = sha256(token);
  const expiresAt = new Date(Date.now() + policy.session.days * 86_400_000).toISOString();
  await col.sessions.doc(id).set({ id, userId, expiresAt, createdAt: now() });
  return token;
}

export async function sessionUser(token: string) {
  if (!token) return null;
  const session = await find<Session>(col.sessions.doc(sha256(token)));
  if (!session || isPast(session.expiresAt)) return null;
  const user = await find<User>(col.users.doc(session.userId));
  if (!user || user.status === "suspended") return null;
  return { user, sessionId: session.id };
}

export async function revokeSessions(userId: string, exceptId?: string) {
  const snap = await col.sessions.where("userId", "==", userId).get();
  await Promise.all(snap.docs.filter((d) => d.id !== exceptId).map((d) => d.ref.delete()));
}

export async function signedIn(req: Request, _res: Response, next: NextFunction) {
  const token = /^Bearer (.+)$/.exec(req.headers.authorization ?? "")?.[1] ?? "";
  const session = await sessionUser(token);
  if (!session) throw unauthorized();
  req.user = session.user;
  req.sessionId = session.sessionId;
  next();
}

/** Requires a verified account with one of the given roles. */
export const allow =
  (...roles: Role[]) =>
  (req: Request, _res: Response, next: NextFunction) => {
    if (!req.user.verified) {
      throw new ApiError(403, "unverified", "Verify your email address first.");
    }
    if (roles.length && !roles.includes(req.user.role)) {
      throw forbidden("Your role cannot use this feature.");
    }
    next();
  };

/** Small in-memory limiter for sign-in and code checks. One backend process is assumed. */
const attempts = new Map<string, { count: number; until: number }>();
export function limit(key: string, max = 10, minutes = 10) {
  const time = Date.now();
  if (attempts.size > 10_000) for (const [k, e] of attempts) if (e.until < time) attempts.delete(k);
  const entry = attempts.get(key);
  if (!entry || entry.until < time) {
    attempts.set(key, { count: 1, until: time + minutes * 60_000 });
    return;
  }
  entry.count++;
  if (entry.count > max) {
    throw new ApiError(429, "too_many_attempts", "Too many attempts. Wait a few minutes and try again.");
  }
}
export const clearLimit = (key: string) => attempts.delete(key);
