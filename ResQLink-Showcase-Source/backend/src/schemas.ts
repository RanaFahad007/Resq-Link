import { z } from "zod";
import { BLOOD_GROUPS } from "./types.js";

export const text = (max = 200) => z.string().trim().min(1).max(max);
export const email = z.string().trim().toLowerCase().email().max(200);
export const password = z.string().min(8, "Use at least 8 characters.").max(128);
export const phone = z
  .string()
  .trim()
  .regex(/^\+[1-9]\d{7,14}$/, "Use international format, for example +923001234567.");
export const code = z.string().trim().regex(/^\d{6}$/, "Enter the 6-digit code.");
export const date = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, "Use the format YYYY-MM-DD.")
  .refine((v) => {
    const d = new Date(`${v}T00:00:00Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().startsWith(v);
  }, "That date does not exist.");
/** Accepts the typographic minus the app displays, and stores a plain hyphen. */
export const bloodGroup = z
  .string()
  .transform((v) => v.trim().toUpperCase().replace(/[−–]/g, "-"))
  .pipe(z.enum(BLOOD_GROUPS));
export const lat = z.coerce.number().min(-90).max(90);
export const lng = z.coerce.number().min(-180).max(180);
export const place = z.object({ address: text(300), lat, lng });
