import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { io } from "socket.io-client";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { config } from "../src/config.js";
import { col } from "../src/firebase.js";
import { coveringPrefixes, distanceKm, hashOf } from "../src/geo.js";
import { answer } from "../src/modules/assistant.js";
import { rankDonors, sweepOffers } from "../src/modules/donors.js";
import { dailySeries } from "../src/modules/forecast.js";
import { sweepTrips } from "../src/modules/trips.js";
import { today } from "../src/util.js";
import { HOME, HOSPITAL, base, clearDatabase, donorAt, driverAt, hospitalStaff, member, startServer } from "./helpers.js";

let server: Server;
beforeAll(async () => {
  server = await startServer();
});
beforeEach(clearDatabase);
afterAll(() => server.close());

const PICKUP = { address: "Model Town", ...HOME };
const ago = (days: number) => new Date(Date.now() - days * 86_400_000).toISOString().slice(0, 10);

describe("geohash search", () => {
  it("never misses a point inside the circle", () => {
    for (let i = 0; i < 2000; i++) {
      const radius = [5, 10, 25][i % 3]!;
      const centre = { lat: 24 + Math.random() * 12, lng: 61 + Math.random() * 16 };
      const angle = Math.random() * 2 * Math.PI;
      const d = Math.random() * radius * 0.999;
      const p = { lat: centre.lat + (d * Math.cos(angle)) / 111.2, lng: centre.lng + (d * Math.sin(angle)) / (111.2 * Math.cos((centre.lat * Math.PI) / 180)) };
      if (distanceKm(centre, p) > radius) continue;
      expect(coveringPrefixes(centre, radius).some((x) => hashOf(p).startsWith(x))).toBe(true);
    }
  });
});

describe("donor matching (FR04-05, UC05-06)", () => {
  it("returns exactly the eligible, compatible donors, nearest first", async () => {
    const near = await donorAt("B+", 31.485, 74.32);
    const further = await donorAt("B+", 31.505, 74.32);
    const universal = await donorAt("O-", 31.485, 74.321, { lastDonation: ago(90) });
    await donorAt("A+", 31.485, 74.32); // incompatible
    await donorAt("B+", 31.485, 74.32, { lastDonation: ago(89) });
    await donorAt("B+", 31.485, 74.32, { available: false });
    await donorAt("B+", 31.485, 74.32, { healthConfirmed: false });
    await donorAt("B+", 31.485, 74.32, { dob: ago(17 * 365) });
    await donorAt("B+", 31.7, 74.32); // outside the radius
    const ranked = await rankDonors("B+", HOME, 5, []);
    expect(ranked.map((r) => r.donor.id)).toEqual([near, universal, further].map((d) => d.user.id));
  });

  it("widens after refusals, hides donor details until acceptance, and matches", async () => {
    const patient = await member("patient");
    const close = await donorAt("B+", 31.485, 74.32);
    const created = (await patient.call("POST", "/donor-requests", { group: "B+", units: 1, place: PICKUP })).body;
    const id = created.request.id;
    expect(created.offers).toHaveLength(1);
    expect(JSON.stringify(created.offers)).not.toContain(close.user.phone);

    const wide = await donorAt("O+", 31.65, 74.32); // about 19 km away
    await close.call("POST", `/donor/offers/${id}_${close.user.id}/respond`, { accept: false });
    const after = (await patient.call("GET", `/donor-requests/${id}`)).body;
    expect(after.request.radiusKm).toBe(25);
    expect(after.offers.map((o: any) => o.state).sort()).toEqual(["declined", "sent"]);

    expect((await close.call("POST", `/donor/offers/${id}_${wide.user.id}/respond`, { accept: true })).status).toBe(403);
    await wide.call("POST", `/donor/offers/${id}_${wide.user.id}/respond`, { accept: true });
    const matched = (await patient.call("GET", `/donor-requests/${id}`)).body;
    expect(matched.request.state).toBe("matched");
    expect(matched.offers.find((o: any) => o.state === "accepted").donorPhone).toBe(wide.user.phone);

    await patient.call("POST", `/donor-requests/${id}/fulfil`, { donatedOfferIds: [`${id}_${wide.user.id}`] });
    expect((await wide.call("GET", "/donor/offers")).body.eligibility).toEqual(["You can donate again in 90 days."]);
  });

  it("expires silent offers and tells the requester when nobody is left", async () => {
    const patient = await member("patient");
    const donor = await donorAt("B+", 31.485, 74.32);
    const { request } = (await patient.call("POST", "/donor-requests", { group: "B+", units: 1, place: PICKUP })).body;
    const offer = `${request.id}_${donor.user.id}`;
    await col.offers.doc(offer).update({ expiresAt: "2020-01-01T00:00:00.000Z" });
    expect((await donor.call("POST", `/donor/offers/${offer}/respond`, { accept: true })).status).toBe(409);
    await sweepOffers();
    expect((await patient.call("GET", `/donor-requests/${request.id}`)).body.request.state).toBe("no_match");
  });
});

describe("ambulance dispatch (FR06, UC07)", () => {
  const request = (p: Awaited<ReturnType<typeof member>>) => p.call("POST", "/trips", { pickup: PICKUP, destination: HOSPITAL });

  it("offers the nearest vehicle, then the next one after a refusal", async () => {
    const patient = await member("patient");
    const far = await driverAt(31.51, 74.32);
    const near = await driverAt(31.485, 74.32);
    await driverAt(31.481, 74.32, "courier"); // never used for patients
    const { body: trip } = await request(patient);
    expect(trip.offer.driverId).toBe(near.user.id);
    expect((await far.call("POST", `/trips/${trip.id}/accept`)).status).toBe(409);
    await near.call("POST", `/trips/${trip.id}/decline`);
    expect((await near.call("GET", "/trips")).body).toHaveLength(0);
    expect((await far.call("POST", `/trips/${trip.id}/accept`)).body.state).toBe("assigned");
    expect((await request(patient)).status).toBe(409); // one active request at a time
  });

  it("records one assignment however often acceptance is sent", async () => {
    const patient = await member("patient");
    const driver = await driverAt(31.485, 74.32);
    const { body: trip } = await request(patient);
    const replies = await Promise.all([1, 2, 3, 4].map(() => driver.call("POST", `/trips/${trip.id}/accept`)));
    expect(replies.filter((r) => r.status === 200)).toHaveLength(1);
    expect((await patient.call("GET", `/trips/${trip.id}`)).body.trip.assignments).toHaveLength(1);
  });

  it("gives one driver's vehicle to one of two patients", async () => {
    const driver = await driverAt(31.485, 74.32);
    const [a, b] = await Promise.all([await member("patient"), await member("patient")].map(request));
    const accepted = await Promise.all([a!, b!].map((t) => driver.call("POST", `/trips/${t.body.id}/accept`)));
    expect(accepted.filter((r) => r.status === 200)).toHaveLength(1);
  });

  it("says so when no vehicle is free, and recovers on retry", async () => {
    const patient = await member("patient");
    const { body: trip } = await request(patient);
    expect(trip.state).toBe("no_vehicle");
    await driverAt(31.485, 74.32);
    expect((await patient.call("POST", `/trips/${trip.id}/retry`)).body.state).toBe("offered");
    await col.trips.doc(trip.id).update({ "offer.expiresAt": "2020-01-01T00:00:00.000Z" });
    await sweepTrips();
    expect((await patient.call("GET", `/trips/${trip.id}`)).body.trip.state).toBe("no_vehicle");
  });
});

describe("trip tracking (FR07, N04)", () => {
  it("keeps the last fix time while offline and jumps to the newest on reconnection", async () => {
    const patient = await member("patient");
    const driver = await driverAt(31.485, 74.32);
    const { body: trip } = await patient.call("POST", "/trips", { pickup: PICKUP, destination: HOSPITAL });
    await driver.call("POST", `/trips/${trip.id}/accept`);
    const at = (s: number) => new Date(Date.now() - s * 1000).toISOString();
    const send = (...fixes: object[]) => driver.call("POST", `/trips/${trip.id}/fixes`, { fixes });
    const last = async () => (await patient.call("GET", `/trips/${trip.id}`)).body.trip.lastFix;
    await col.trips.doc(trip.id).update({ "lastFix.at": at(100) });

    const first = { lat: 31.486, lng: 74.32, at: at(60) };
    await send(first);
    expect(await last()).toEqual(first);

    const socket = io(base, { auth: { token: patient.token } });
    await new Promise<void>((r) => socket.on("connect", () => r()));
    const live = new Promise<any>((r) => socket.on("trip:fix", r));
    // Queued fixes arrive together and out of order.
    const newest = { lat: 31.492, lng: 74.32, at: at(5) };
    await send(newest, { lat: 31.488, lng: 74.32, at: at(40) });
    expect((await live).fix).toEqual(newest);
    await send({ lat: 31.487, lng: 74.32, at: at(50) }); // late and old: stored, but the map stays
    expect(await last()).toEqual(newest);
    const admin = await member("admin");
    expect((await admin.call("GET", `/trips/${trip.id}/fixes`)).body).toHaveLength(4);
    socket.close();

    const stranger = await member("patient");
    expect((await stranger.call("GET", `/trips/${trip.id}`)).status).toBe(403);
    expect((await (await driverAt(31.5, 74.3)).call("POST", `/trips/${trip.id}/fixes`, { fixes: [newest] })).status).toBe(403);
  });

  it("tells everyone the same arrival time, taken from the road service", async () => {
    const patient = await member("patient");
    const driver = await driverAt(31.485, 74.32);
    const { body: trip } = await patient.call("POST", "/trips", { pickup: PICKUP, destination: HOSPITAL });
    const roads = createServer((_, res) =>
      res.setHeader("content-type", "application/json").end(
        JSON.stringify({ routes: [{ distance: 9000, duration: 23 * 60, geometry: { coordinates: [[74.32, 31.485], [74.33, 31.5]] } }] }),
      ),
    );
    await new Promise<void>((r) => roads.listen(0, "127.0.0.1", r));
    const before = { mapsProvider: config.mapsProvider, osrmUrl: config.osrmUrl };
    Object.assign(config, { mapsProvider: "osrm", osrmUrl: `http://127.0.0.1:${(roads.address() as AddressInfo).port}` });
    try {
      await driver.call("POST", `/trips/${trip.id}/accept`);
      const stored = (await patient.call("GET", `/trips/${trip.id}`)).body.trip;
      expect(stored).toMatchObject({ etaMin: 23, etaSource: "road" });
      const alerts = JSON.stringify((await patient.call("GET", "/notifications")).body);
      expect(alerts).toContain("is about 23 min away");
    } finally {
      Object.assign(config, before);
      roads.close();
    }
  });

  it("moves only forward, by the assigned driver, and frees the vehicle at the end", async () => {
    const patient = await member("patient");
    const driver = await driverAt(31.485, 74.32);
    const { body: trip } = await patient.call("POST", "/trips", { pickup: PICKUP, destination: HOSPITAL });
    await driver.call("POST", `/trips/${trip.id}/accept`);
    const advance = (to: string) => driver.call("POST", `/trips/${trip.id}/advance`, { to });
    expect((await advance("completed")).status).toBe(409);
    expect((await patient.call("POST", `/trips/${trip.id}/advance`, { to: "at_pickup" })).status).toBe(403);
    for (const to of ["at_pickup", "on_the_way"]) expect((await advance(to)).status).toBe(200);
    expect((await patient.call("POST", `/trips/${trip.id}/cancel`)).status).toBe(409);
    await advance("completed");
    expect((await driver.call("GET", "/driver/vehicle")).body.vehicle.status).toBe("available");
  });
});

describe("hospital receipt (UC14)", () => {
  it("matches a known case and leaves an unknown one open until reconciled", async () => {
    const staff = await hospitalStaff();
    const request = (await staff.call("POST", "/donor-requests", { group: "O+", units: 1, caseRef: "WARD-7" })).body.request;
    const record = (reference: string) => staff.call("POST", "/hospital/receipts", { reference, kind: "blood", receivedBy: "Nurse Sara" });
    expect((await record(request.id)).body.state).toBe("matched");
    const unknown = (await record("OR-9999")).body;
    expect(unknown.state).toBe("unreconciled");
    const fix = (reference: string) => staff.call("POST", `/hospital/receipts/${unknown.id}/reconcile`, { reference });
    expect((await fix("OR-8888")).status).toBe(400);
    expect((await fix(request.id)).body.state).toBe("matched");
  });
});

describe("assistant (FR11, UC12)", () => {
  it("routes questions, flags urgent wording and offers choices when unsure", () => {
    expect(answer("I need B+ blood", "patient").actions[0]!.screen).toBe("blood");
    const urgent = answer("My father collapsed and is not breathing", "patient");
    expect(urgent).toMatchObject({ urgent: true });
    expect(urgent.reply).toContain("1122");
    expect(urgent.actions[0]!.screen).toBe("ambulance");
    expect(answer("there was an accident", "patient").actions[0]!.screen).toBe("ambulance");
    expect(answer("asdf qwer", "patient").choices.length).toBeGreaterThan(0);
    expect(answer("call an ambulance", "donor").actions).toEqual([]); // only screens this role has
    expect(answer("can I donate again?", "donor").intent).toBe("eligibility");
  });
});

describe("forecast input (FR12)", () => {
  it("fills quiet days with zero and leaves out today", () => {
    const series = dailySeries([
      { bankId: "b", date: ago(3), groups: { "O+": 2 } },
      { bankId: "b", date: ago(1), groups: { "O+": 1 } },
      { bankId: "b", date: today(), groups: { "O+": 9 } },
    ]);
    expect(series["O+"]).toEqual([2, 0, 1]);
  });
});
