/**
 * Plays a driver for a demonstration, so a live trip can be shown without moving a phone.
 *
 *   npm run demo:drive                 accepts the next offer and drives it to the end
 *   npm run demo:drive -- --drop       also loses the connection for 20 seconds on the way (N04)
 *   npm run demo:drive -- --as courier@resqlink.test
 *   npm run demo:drive -- --gps        only moves the vehicle; a person taps the buttons in the app
 */
import "dotenv/config";
import { distanceKm, type Point } from "../src/geo.js";
import type { Trip } from "../src/types.js";

const args = process.argv.slice(2);
const value = (name: string) => (args.includes(name) ? args[args.indexOf(name) + 1] : undefined);
const api = process.env.DEMO_API ?? `http://localhost:${process.env.PORT ?? 4000}/api`;
const email = value("--as") ?? "driver@resqlink.test";
const gpsOnly = args.includes("--gps");
const STEPS = 15;
const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));

let token = "";
async function call<T>(method: string, path: string, body?: unknown): Promise<T> {
  const response = await fetch(api + path, {
    method,
    headers: { "Content-Type": "application/json", ...(token && { Authorization: `Bearer ${token}` }) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  const json = text ? JSON.parse(text) : undefined;
  if (!response.ok) throw new Error(json?.error?.message ?? `The server answered ${response.status}.`);
  return json;
}

/** Evenly spaced points along a path, ending exactly at its last point. */
function along(path: Point[], count: number): Point[] {
  const lengths = path.slice(1).map((p, i) => distanceKm(path[i]!, p));
  const total = lengths.reduce((a, b) => a + b, 0);
  return Array.from({ length: count }, (_, i) => {
    let left = (total * (i + 1)) / count;
    for (const [k, length] of lengths.entries()) {
      if (left <= length && length > 0) {
        const t = left / length;
        const a = path[k]!, b = path[k + 1]!;
        return { lat: a.lat + (b.lat - a.lat) * t, lng: a.lng + (b.lng - a.lng) * t };
      }
      left -= length;
    }
    return path.at(-1)!;
  });
}

async function driveTo(id: string, from: Point, to: Point, drop: boolean) {
  const { trip } = await call<{ trip: Trip & { route?: [number, number][] } }>("GET", `/trips/${id}`);
  const road = (trip.route ?? []).map(([lat, lng]) => ({ lat, lng }));
  const queue: (Point & { at: string })[] = [];
  for (const [i, point] of along([from, ...road, to], STEPS).entries()) {
    queue.push({ ...point, at: new Date().toISOString() });
    const offline = drop && i >= 4 && i < 14;
    if (offline) {
      if (i === 4) console.log("  Connection lost. Positions are being kept on the phone.");
    } else {
      if (queue.length > 1) console.log(`  Connection back. Sending ${queue.length} kept positions.`);
      await call("POST", `/trips/${id}/fixes`, { fixes: queue.splice(0) });
    }
    await wait(2000);
  }
}

const signedIn = await call<{ token: string; user: { name: string } }>("POST", "/auth/login", { email, password: value("--password") ?? "Demo@1234" });
token = signedIn.token;
console.log(`${signedIn.user.name} is on duty. Waiting for a request...`);
await call("POST", "/driver/status", { available: true }).catch(() => undefined);

let trip: Trip | undefined;
while (!trip) {
  const all = await call<Trip[]>("GET", "/trips");
  trip = all.find((t) => ["assigned", "at_pickup", "on_the_way"].includes(t.state) || (!gpsOnly && t.state === "offered"));
  if (!trip) await wait(1500);
}
const { id } = trip;
if (trip.state === "offered") {
  await wait(2000);
  await call("POST", `/trips/${id}/accept`);
  trip.state = "assigned";
  console.log(`${id} accepted.`);
}
const { vehicle } = await call<{ vehicle: Point }>("GET", "/driver/vehicle");

/** In --gps mode a person presses the button; otherwise this script does. */
async function reach(state: Trip["state"]) {
  if (!gpsOnly) await call("POST", `/trips/${id}/advance`, { to: state });
  while ((await call<{ trip: Trip }>("GET", `/trips/${id}`)).trip.state !== state) await wait(1000);
}

if (trip.state === "assigned") {
  console.log(`Driving to the pickup: ${trip.pickup.address}`);
  await driveTo(id, vehicle, trip.pickup, false);
  await reach("at_pickup");
  console.log("At the pickup point.");
  trip.state = "at_pickup";
}
if (trip.state === "at_pickup") {
  await wait(3000);
  await reach("on_the_way");
  await wait(1500);
}
console.log(`Driving to the destination: ${trip.destination.address}`);
await driveTo(id, trip.pickup, trip.destination, args.includes("--drop"));
await reach("completed");
console.log(`${id} completed.`);
