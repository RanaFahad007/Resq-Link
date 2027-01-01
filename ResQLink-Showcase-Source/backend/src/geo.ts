import geohash from "ngeohash";
import { config, policy } from "./config.js";

export type Point = { lat: number; lng: number };

const PRECISION = 9;
export const hashOf = (p: Point) => geohash.encode(p.lat, p.lng, PRECISION);

export function distanceKm(a: Point, b: Point) {
  const rad = (d: number) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.sqrt(h));
}

/** Geohash prefixes whose cells together cover a circle around the point. */
export function coveringPrefixes(center: Point, radiusKm: number) {
  // Narrowest side of a geohash cell, in km, by prefix length.
  const cellKm = [0, 5000, 625, 156, 19.5, 4.9, 0.61];
  let length = 1;
  // At this latitude a cell's width shrinks by cos(lat), so allow for it.
  const shrink = Math.cos((center.lat * Math.PI) / 180);
  while (length < 6 && (cellKm[length + 1] ?? 0) * shrink >= radiusKm) length++;
  const own = geohash.encode(center.lat, center.lng, length);
  return [...new Set([own, ...geohash.neighbors(own)])];
}

/** Finds documents near a point: a geohash range query, then an exact distance check. */
export async function near<T>(
  collection: FirebaseFirestore.CollectionReference,
  hashField: string,
  pointOf: (record: T) => Point | null,
  center: Point,
  radiusKm: number,
): Promise<{ record: T; distanceKm: number }[]> {
  const snaps = await Promise.all(
    coveringPrefixes(center, radiusKm).map((prefix) =>
      collection.where(hashField, ">=", prefix).where(hashField, "<=", `${prefix}~`).get(),
    ),
  );
  const found = new Map<string, { record: T; distanceKm: number }>();
  for (const doc of snaps.flatMap((s) => s.docs)) {
    const record = doc.data() as T;
    const point = pointOf(record);
    if (!point) continue;
    const distance = distanceKm(center, point);
    if (distance <= radiusKm) found.set(doc.id, { record, distanceKm: distance });
  }
  return [...found.values()];
}

export type Route = {
  distanceKm: number;
  etaMin: number;
  path: [number, number][];
  source: "road" | "estimate";
};

/** Straight-line distance with a detour factor, used when no routing service answers. */
export function estimateRoute(from: Point, to: Point): Route {
  const km = distanceKm(from, to) * 1.3;
  return {
    distanceKm: km,
    etaMin: Math.max(1, Math.round((km / policy.averageSpeedKmh) * 60)),
    path: [
      [from.lat, from.lng],
      [to.lat, to.lng],
    ],
    source: "estimate",
  };
}

/** Road route from OSRM. Travel time assumes free-flowing roads: OSRM has no live traffic. */
export async function roadRoute(from: Point, to: Point): Promise<Route> {
  if (config.mapsProvider !== "osrm") return estimateRoute(from, to);
  try {
    const url = `${config.osrmUrl}/route/v1/driving/${from.lng},${from.lat};${to.lng},${to.lat}?overview=simplified&geometries=geojson`;
    const response = await fetch(url, {
      signal: AbortSignal.timeout(4000),
      headers: { "User-Agent": "resqlink-prototype" },
    });
    if (!response.ok) return estimateRoute(from, to);
    const body = (await response.json()) as {
      routes?: { distance: number; duration: number; geometry: { coordinates: [number, number][] } }[];
    };
    const best = body.routes?.[0];
    if (!best) return estimateRoute(from, to);
    return {
      distanceKm: best.distance / 1000,
      etaMin: Math.max(1, Math.round(best.duration / 60)),
      path: best.geometry.coordinates.map(([lng, lat]) => [lat, lng]),
      source: "road",
    };
  } catch {
    return estimateRoute(from, to);
  }
}
