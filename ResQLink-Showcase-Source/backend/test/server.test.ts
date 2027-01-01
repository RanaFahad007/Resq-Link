import type { Server } from "node:http";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { config, liveProblems } from "../src/config.js";
import { col } from "../src/firebase.js";
import { base, bankWith, clearDatabase, member, startServer } from "./helpers.js";

let server: Server;
let portal: Server;
const visitors: unknown[] = [];
beforeAll(async () => {
  portal = createServer((req, res) => {
    visitors.push(req.headers["x-forwarded-for"]);
    res.writeHead(req.url === "/gone" ? 404 : 200, { "content-type": "text/html" }).end(`page ${req.url}`);
  });
  await new Promise<void>((r) => portal.listen(0, "127.0.0.1", r));
  config.portalUrl = `http://127.0.0.1:${(portal.address() as AddressInfo).port}`;
  server = await startServer();
  await clearDatabase();
});
afterAll(() => {
  server.close();
  portal.close();
});

describe("one address for pages and API", () => {
  it("serves portal pages, keeps API answers as JSON and refuses to be framed", async () => {
    const page = await fetch(`${base}/login?next=1`);
    expect([page.status, await page.text()]).toEqual([200, "page /login?next=1"]);
    expect(page.headers.get("x-frame-options")).toBe("DENY");
    expect((await fetch(`${base}/gone`)).status).toBe(404);
    const missing = await fetch(`${base}/api/nothing`);
    expect([missing.status, (await missing.json()).error.code]).toEqual([404, "not_found"]);
  });

  it("does not believe a visitor who claims another address", async () => {
    visitors.length = 0;
    await fetch(`${base}/login`, { headers: { "x-forwarded-for": "8.8.8.8" } });
    expect(String(visitors[0])).toContain("127.0.0.1");
    expect(String(visitors[0])).not.toContain("8.8.8.8");
  });
});

describe("files", () => {
  it("returns a file larger than one database record exactly as it was sent", async () => {
    const patient = await member("patient");
    const bytes = Buffer.alloc(2_500_000, "ResQLink ");
    bytes.write("%PDF-1.4");
    const form = new FormData();
    form.append("file", new Blob([bytes], { type: "application/pdf" }), "scan.pdf");
    const { body } = await patient.call("POST", "/uploads", form);
    expect((await col.uploads.doc(body.id).collection("parts").get()).size).toBe(3);
    const response = await fetch(`${base}/api/uploads/${body.id}`, { headers: { Authorization: `Bearer ${patient.token}` } });
    expect(response.headers.get("content-type")).toBe("application/pdf");
    expect(Buffer.from(await response.arrayBuffer()).equals(bytes)).toBe(true);
  });
});

describe("real users", () => {
  const ready = { usingEmulator: false, callbackSecret: "x".repeat(32), smtpUrl: "smtps://mail", mailFrom: "ResQLink <help@example.com>" };
  it("will not start on the real database with unsafe settings", () => {
    expect(liveProblems(ready)).toEqual([]);
    expect(liveProblems({ ...ready, callbackSecret: "change-me" })).toHaveLength(1);
    expect(liveProblems({ ...ready, smtpUrl: "" })).toHaveLength(1);
    expect(liveProblems({ ...ready, usingEmulator: true, smtpUrl: "" })).toEqual([]);
  });

  it("never gives out blood for test money", async () => {
    const { bank } = await bankWith([{ group: "O+", units: 5 }]);
    const patient = await member("patient");
    config.testPayments = false;
    try {
      const reply = await patient.call("POST", "/orders", { bankId: bank.id, group: "O+", units: 1, method: "pickup", requisitionId: "any", payWith: "card" });
      expect([reply.status, reply.body.error.code]).toEqual([503, "payments_off"]);
    } finally {
      config.testPayments = true;
    }
  });
});
