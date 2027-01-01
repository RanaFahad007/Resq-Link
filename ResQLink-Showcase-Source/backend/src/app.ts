import compression from "compression";
import cors from "cors";
import express, { type NextFunction, type Request, type Response } from "express";
import multer from "multer";
import { ZodError } from "zod";
import { config } from "./config.js";
import { ApiError } from "./errors.js";
import { accounts } from "./modules/accounts.js";
import { admin } from "./modules/admin.js";
import { assistant } from "./modules/assistant.js";
import { donors } from "./modules/donors.js";
import { forecast } from "./modules/forecast.js";
import { hospital } from "./modules/hospital.js";
import { inventory } from "./modules/inventory.js";
import { orders } from "./modules/orders.js";
import { trips } from "./modules/trips.js";
import { uploads } from "./modules/uploads.js";
import { site } from "./site.js";

export function createApp() {
  const app = express();
  app.disable("x-powered-by");
  app.set("trust proxy", config.trustProxy);
  app.use((_req, res, next) => {
    res.set({ "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY", "Referrer-Policy": "strict-origin-when-cross-origin" });
    if (!config.usingEmulator) res.set("Strict-Transport-Security", "max-age=15552000");
    next();
  });
  app.use(compression());
  app.use(cors({ origin: config.webOrigins }));
  app.use(express.json({ limit: "200kb" }));
  app.get("/api/health", (_req, res) => {
    res.json({ ok: true, database: config.usingEmulator ? "emulator" : "cloud", payments: config.paymentProvider });
  });
  app.use("/api", accounts, uploads, inventory, orders, trips, donors, hospital, assistant, forecast, admin);
  app.use("/api", (_req, res) => {
    res.status(404).json({ error: { code: "not_found", message: "This address does not exist." } });
  });
  app.use(site);
  app.use((error: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (error instanceof ApiError) {
      res.status(error.status).json({ error: { code: error.code, message: error.message, details: error.details } });
    } else if (error instanceof ZodError) {
      const first = error.issues[0];
      const field = first?.path.join(".");
      res.status(400).json({
        error: {
          code: "invalid_input",
          message: first ? `${field ? `${field}: ` : ""}${first.message}` : "Check the details and try again.",
          details: { fields: error.issues.map((i) => ({ field: i.path.join("."), message: i.message })) },
        },
      });
    } else if (error instanceof multer.MulterError) {
      res.status(400).json({ error: { code: "upload", message: error.code === "LIMIT_FILE_SIZE" ? "The file is larger than 5 MB." : "The upload failed." } });
    } else if (typeof (error as { status?: unknown })?.status === "number" && (error as { status: number }).status < 500) {
      res.status((error as { status: number }).status).json({ error: { code: "bad_request", message: "The request could not be read." } });
    } else {
      console.error(error);
      res.status(500).json({ error: { code: "server_error", message: "Something went wrong. Try again." } });
    }
  });
  return app;
}
