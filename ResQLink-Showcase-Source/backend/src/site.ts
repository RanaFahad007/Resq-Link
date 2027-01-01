import { existsSync } from "node:fs";
import { request as httpRequest } from "node:http";
import path from "node:path";
import express, { type NextFunction, type Request, type Response, Router } from "express";
import { config } from "./config.js";

const FOLDER = path.resolve("public");

/** Passes a page request to the Next.js portals, which only listen on this computer. */
function portals(req: Request, res: Response, next: NextFunction) {
  if (req.method !== "GET" && req.method !== "HEAD") return next();
  const target = new URL(config.portalUrl);
  const upstream = httpRequest(
    { hostname: target.hostname, port: target.port, method: req.method, path: req.originalUrl, headers: { ...req.headers, "x-forwarded-for": req.ip ?? "" } },
    (answer) => {
      res.writeHead(answer.statusCode ?? 502, answer.headers);
      answer.pipe(res);
    },
  );
  upstream.on("error", () => {
    if (res.headersSent) res.destroy();
    else res.status(502).type("text").send("The ResQLink pages are starting. Try again in a moment.");
  });
  res.on("close", () => upstream.destroy());
  upstream.end();
}

/**
 * Everything except the API, on the same address: the browser version of the
 * app at /app/, the Android app at /resqlink.apk, and the portals.
 */
export const site = Router();
site.get("/downloads.json", (_req, res) => {
  res.json({ app: existsSync(path.join(FOLDER, "app", "index.html")), android: existsSync(path.join(FOLDER, "resqlink.apk")) });
});
site.use(express.static(FOLDER));
if (config.portalUrl) site.use(portals);
