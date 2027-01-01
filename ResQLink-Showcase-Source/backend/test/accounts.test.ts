import type { Server } from "node:http";
import { io } from "socket.io-client";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { sentInTests } from "../src/mail.js";
import { base, bankWith, call, clearDatabase, member, startServer } from "./helpers.js";

let server: Server;
beforeAll(async () => {
  await clearDatabase();
  server = await startServer();
});
afterAll(() => server.close());

const person = { name: "Areeba Khan", email: "areeba@example.com", phone: "+923001234567", password: "Password1", role: "patient" };
const codeFor = (email: string) => sentInTests.filter((m) => m.to === email).at(-1)!.code;
const wrong = (code: string) => (code === "000000" ? "111111" : "000000");

describe("accounts (FR01, UC01)", () => {
  it("registers, needs the emailed code, then opens the workspace", async () => {
    const created = await call("POST", "/auth/register", person);
    expect(created.status).toBe(201);
    expect(JSON.stringify(created.body)).not.toContain("passwordHash");
    const { token } = created.body;

    expect((await call("GET", "/orders", undefined, token)).body.error.code).toBe("unverified");
    const code = codeFor(person.email);
    expect((await call("POST", "/auth/verify", { code: wrong(code) }, token)).status).toBe(400);
    expect((await call("POST", "/auth/verify", { code }, token)).body.user.verified).toBe(true);
    expect((await call("GET", "/orders", undefined, token)).status).toBe(200);
  });

  it("refuses a second account on the same email, and self-registered admins", async () => {
    expect((await call("POST", "/auth/register", { ...person, email: "AREEBA@example.com" })).status).toBe(409);
    expect((await call("POST", "/auth/register", { ...person, email: "x@example.com", role: "admin" })).status).toBe(400);
  });

  it("stops accepting a code after five wrong tries", async () => {
    const { body } = await call("POST", "/auth/register", { ...person, email: "tries@example.com" });
    const code = codeFor("tries@example.com");
    for (let i = 0; i < 5; i++) await call("POST", "/auth/verify", { code: wrong(code) }, body.token);
    expect((await call("POST", "/auth/verify", { code }, body.token)).status).toBe(400);
  });

  it("leaves the user signed out on wrong credentials", async () => {
    const reply = await call("POST", "/auth/login", { email: person.email, password: "nope" });
    expect(reply.status).toBe(401);
    expect(reply.body.token).toBeUndefined();
  });

  it("resets the password by code and ends old sessions", async () => {
    const before = (await call("POST", "/auth/login", person)).body.token;
    await call("POST", "/auth/forgot", { email: person.email });
    const reset = await call("POST", "/auth/reset", { email: person.email, code: codeFor(person.email), password: "NewPassword2" });
    expect(reset.status).toBe(200);
    expect((await call("GET", "/me", undefined, before)).status).toBe(401);
    expect((await call("POST", "/auth/login", person)).status).toBe(401);
    expect((await call("POST", "/auth/login", { ...person, password: "NewPassword2" })).status).toBe(200);
  });

  it("does not let members change their own role or status", async () => {
    const patient = await member("patient");
    expect((await patient.call("PATCH", "/me", { role: "admin" })).status).toBe(400);
    expect((await patient.call("GET", "/admin/users")).status).toBe(403);
  });
});

describe("suspension (Figure 2.5a)", () => {
  it("ends sessions and live connections at once, and restoring keeps the profile", async () => {
    const admin = await member("admin");
    const donor = await member("donor", { city: "Lahore" });
    const socket = io(base, { auth: { token: donor.token }, reconnection: false });
    await new Promise<void>((r) => socket.on("connect", () => r()));
    const dropped = new Promise<void>((r) => socket.on("disconnect", () => r()));

    const path = `/admin/users/${donor.user.id}/status`;
    expect((await admin.call("POST", path, { status: "suspended", reason: "Test" })).status).toBe(200);
    await dropped;
    expect((await donor.call("GET", "/me")).status).toBe(401);
    const login = { email: donor.user.email, password: "Password1" };
    expect((await call("POST", "/auth/login", login)).body.error.code).toBe("suspended");

    await admin.call("POST", path, { status: "active", reason: "Cleared" });
    const back = await call("POST", "/auth/login", login);
    expect(back.status).toBe(200);
    expect(back.body.user.profile.city).toBe("Lahore");
  });

  it("refuses live connections without a session", async () => {
    const socket = io(base, { auth: { token: "nonsense" }, reconnection: false });
    const error = await new Promise<Error>((r) => socket.on("connect_error", r));
    expect(error.message).toBe("unauthorized");
  });
});

describe("bank verification (FR02, UC02)", () => {
  it("keeps a new bank pending and hidden until an administrator verifies it", async () => {
    const admin = await member("admin");
    const patient = await member("patient");
    const registered = await call("POST", "/auth/register", { ...person, email: "newbank@example.com", role: "bank" });
    const { token } = registered.body;
    await call("POST", "/auth/verify", { code: codeFor("newbank@example.com") }, token);
    const saved = await call("PATCH", "/me", { city: "Lahore", address: "Mall Road", lat: 31.5, lng: 74.33, bankName: "New Bank", bankLicence: "L-9" }, token);
    expect(saved.body.bank.status).toBe("pending");
    const batch = { group: "AB-", units: 5, expiry: "2099-01-01", fee: 1000 };
    expect((await call("POST", "/bank/lots", batch, token)).status).toBe(403);

    await admin.call("POST", `/admin/banks/${saved.body.bank.id}/decision`, { status: "verified", reason: "Licence checked" });
    expect((await call("POST", "/bank/lots", batch, token)).status).toBe(201);
    const found = await patient.call("GET", "/banks/search?group=AB-&units=1&lat=31.5&lng=74.33");
    expect(found.body.results[0].bank.name).toBe("New Bank");
    // Withdrawing verification hides the stock again.
    await admin.call("POST", `/admin/banks/${saved.body.bank.id}/decision`, { status: "rejected", reason: "Expired licence" });
    expect((await patient.call("GET", "/banks/search?group=AB-&units=1&lat=31.5&lng=74.33")).body.results).toHaveLength(0);
  });
});

describe("stock and search (FR03, UC03-04)", () => {
  it("excludes expired and held units, and rejects bad batches", async () => {
    const patient = await member("patient");
    const { staff } = await bankWith([
      { group: "A-", units: 9, expiry: "2020-01-01" },
      { group: "A-", units: 2 },
    ]);
    const search = (units: number) => patient.call("GET", `/banks/search?group=A-&units=${units}&lat=31.5&lng=74.33`);
    expect((await search(2)).body.results[0].available).toBe(2);
    expect((await search(3)).body.results).toHaveLength(0);
    for (const bad of [{ units: -1 }, { expiry: "2020-01-01" }, { expiry: "2099-02-31" }]) {
      expect((await staff.call("POST", "/bank/lots", { group: "A-", units: 1, expiry: "2099-01-01", fee: 1, ...bad })).status).toBe(400);
    }
  });

  it("ranks by distance, fee and stock and explains the score", async () => {
    const patient = await member("patient");
    const near = await bankWith([{ group: "O-", units: 5, fee: 1500 }], { lat: 31.5, lng: 74.33 });
    const far = await bankWith([{ group: "O-", units: 5, fee: 1500 }], { lat: 31.65, lng: 74.33 });
    const { results } = (await patient.call("GET", "/banks/search?group=O-&units=1&lat=31.5&lng=74.33")).body;
    expect(results.map((r: any) => r.bank.id)).toEqual([near.bank.id, far.bank.id]);
    expect(Object.keys(results[0].factors)).toEqual(["distance", "fee", "stock"]);
  });
});
