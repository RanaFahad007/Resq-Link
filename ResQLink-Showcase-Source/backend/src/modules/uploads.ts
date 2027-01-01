import { Router } from "express";
import multer from "multer";
import { allow, signedIn } from "../auth.js";
import { policy } from "../config.js";
import { badRequest, notFound } from "../errors.js";
import { col, db, find, list } from "../firebase.js";
import type { Order, User } from "../types.js";
import { newId, now } from "../util.js";

/** A database record holds at most 1 MB, so a file is stored in parts. */
const PART = 900_000;
type Upload = { id: string; ownerId: string; mime: string; createdAt: string };

/** Trusts the file's own first bytes, not the name or type the client sent. */
function detectType(bytes: Buffer) {
  if (bytes.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return "image/jpeg";
  if (bytes.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return "image/png";
  if (bytes.subarray(0, 5).toString("latin1") === "%PDF-") return "application/pdf";
  return null;
}

export async function saveUpload(ownerId: string, bytes: Buffer) {
  const mime = detectType(bytes);
  if (!mime) throw badRequest("Upload the requisition as a JPG, PNG or PDF file.");
  const id = newId("file");
  const record: Upload = { id, ownerId, mime, createdAt: now() };
  const batch = db.batch();
  batch.set(col.uploads.doc(id), record);
  for (let i = 0; i * PART < bytes.length; i++) {
    batch.set(col.uploads.doc(id).collection("parts").doc(String(i).padStart(3, "0")), { data: bytes.subarray(i * PART, (i + 1) * PART) });
  }
  await batch.commit();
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
  const parts = await col.uploads.doc(upload.id).collection("parts").get(); // in name order
  res.send(Buffer.concat(parts.docs.map((d) => d.data().data as Buffer)));
});
