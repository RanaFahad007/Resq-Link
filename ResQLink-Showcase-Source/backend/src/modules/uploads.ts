import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";
import { Router } from "express";
import multer from "multer";
import { allow, signedIn } from "../auth.js";
import { policy } from "../config.js";
import { badRequest, notFound } from "../errors.js";
import { col, find, list } from "../firebase.js";
import type { Order, User } from "../types.js";
import { newId, now } from "../util.js";

const FOLDER = path.resolve("uploads");
type Upload = { id: string; ownerId: string; file: string; mime: string; createdAt: string };

/** Trusts the file's own first bytes, not the name or type the client sent. */
function detectType(bytes: Buffer) {
  if (bytes.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return { ext: "jpg", mime: "image/jpeg" };
  if (bytes.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) {
    return { ext: "png", mime: "image/png" };
  }
  if (bytes.subarray(0, 5).toString("latin1") === "%PDF-") return { ext: "pdf", mime: "application/pdf" };
  return null;
}

export async function saveUpload(ownerId: string, bytes: Buffer) {
  const type = detectType(bytes);
  if (!type) throw badRequest("Upload the requisition as a JPG, PNG or PDF file.");
  const id = newId("file");
  const record: Upload = { id, ownerId, file: `${id}.${type.ext}`, mime: type.mime, createdAt: now() };
  await mkdir(FOLDER, { recursive: true });
  await writeFile(path.join(FOLDER, record.file), bytes);
  await col.uploads.doc(id).set(record);
  return record;
}

async function mayRead(user: User, upload: Upload) {
  if (upload.ownerId === user.id || user.role === "admin") return true;
  if (user.role !== "bank" || !user.bankId) return false;
  const orders = await list<Order>(col.orders.where("requisitionId", "==", upload.id));
  return orders.some((o) => o.bankId === user.bankId);
}

const receive = multer({ storage: multer.memoryStorage(), limits: { fileSize: policy.upload.maxBytes, files: 1 } });

export const uploads = Router();

uploads.post("/uploads", signedIn, allow("patient"), receive.single("file"), async (req, res) => {
  if (!req.file) throw badRequest("Choose a file to upload.");
  const record = await saveUpload(req.user.id, req.file.buffer);
  res.status(201).json({ id: record.id, mime: record.mime });
});

uploads.get("/uploads/:id", signedIn, allow(), async (req, res) => {
  const upload = await find<Upload>(col.uploads.doc(String(req.params.id)));
  // The same answer for "missing" and "not yours", so file IDs cannot be probed.
  if (!upload || !(await mayRead(req.user, upload))) throw notFound("File");
  res.type(upload.mime).set("X-Content-Type-Options", "nosniff").set("Cache-Control", "private, no-store");
  res.sendFile(path.join(FOLDER, upload.file));
});
