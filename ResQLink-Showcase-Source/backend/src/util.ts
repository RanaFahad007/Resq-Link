import { createHash, randomBytes, randomInt, scrypt, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";
import type { User } from "./types.js";

const scryptAsync = promisify(scrypt) as (p: string, s: Buffer, n: number) => Promise<Buffer>;

export const now = () => new Date().toISOString();
export const inMinutes = (m: number) => new Date(Date.now() + m * 60_000).toISOString();
export const inSeconds = (s: number) => new Date(Date.now() + s * 1000).toISOString();
export const today = () => now().slice(0, 10);
export const isPast = (iso: string) => iso <= now();

export const newId = (prefix: string) => `${prefix}_${randomBytes(9).toString("base64url")}`;
export const newToken = () => randomBytes(32).toString("base64url");
export const sixDigits = () => String(randomInt(0, 1_000_000)).padStart(6, "0");
export const sha256 = (value: string) => createHash("sha256").update(value).digest("hex");

export async function hashPassword(password: string) {
  const salt = randomBytes(16);
  const key = await scryptAsync(password, salt, 64);
  return `${salt.toString("hex")}:${key.toString("hex")}`;
}

export async function checkPassword(password: string, stored: string) {
  const [salt, key] = stored.split(":");
  if (!salt || !key) return false;
  const actual = await scryptAsync(password, Buffer.from(salt, "hex"), 64);
  const expected = Buffer.from(key, "hex");
  return actual.length === expected.length && timingSafeEqual(actual, expected);
}

/** The only shape in which an account leaves the API. */
export function publicUser(user: User) {
  const { passwordHash: _password, pushTokens: _tokens, ...rest } = user;
  return rest;
}

export const byNewest = <T extends { createdAt: string }>(a: T, b: T) =>
  b.createdAt.localeCompare(a.createdAt);
