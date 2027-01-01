"use client";
import "leaflet/dist/leaflet.css";
import { useEffect, useRef } from "react";
import type { LayerGroup, Map as LeafletMap } from "leaflet";

export type Pin = { lat: number; lng: number; label: string; kind: "start" | "end" | "vehicle" | "place" };
const SYMBOL = { start: "A", end: "B", vehicle: "▲", place: "●" };

/** OpenStreetMap with markers and a route. Labels are set as text, never as HTML. */
export default function LiveMap({ pins, route, trail, height = 320 }: { pins: Pin[]; route?: [number, number][]; trail?: [number, number][]; height?: number }) {
  const box = useRef<HTMLDivElement>(null);
  const map = useRef<{ map: LeafletMap; layer: LayerGroup; framed: string } | null>(null);
  const key = JSON.stringify([pins, route, trail]);
  useEffect(() => {
    let live = true;
    void import("leaflet").then(({ default: L }) => {
      if (!live || !box.current) return;
      if (!map.current) {
        const m = L.map(box.current, { scrollWheelZoom: false }).setView([31.5204, 74.3587], 12);
        L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 19, attribution: "© OpenStreetMap contributors" }).addTo(m);
        map.current = { map: m, layer: L.layerGroup().addTo(m), framed: "" };
      }
      const { map: m, layer } = map.current;
      layer.clearLayers();
      if (route?.length) L.polyline(route, { color: "#257de0", weight: 5, opacity: 0.75 }).addTo(layer);
      if (trail?.length) L.polyline(trail, { color: "#10233f", weight: 3, dashArray: "6 6" }).addTo(layer);
      for (const p of pins) {
        const mark = document.createElement("span");
        mark.textContent = SYMBOL[p.kind];
        const text = document.createElement("span");
        text.textContent = p.label;
        L.marker([p.lat, p.lng], { title: p.label, alt: p.label, icon: L.divIcon({ className: `pin pin-${p.kind}`, html: mark, iconSize: [28, 28] }) }).bindTooltip(text).addTo(layer);
      }
      // Re-frame when the fixed points change or something leaves the view, so normal movement does not jerk the map.
      const fixed = JSON.stringify(pins.filter((p) => p.kind !== "vehicle"));
      const points = [...pins.map((p) => [p.lat, p.lng] as [number, number]), ...(route ?? []), ...(trail ?? [])];
      if (points.length && (map.current.framed !== fixed || !m.getBounds().contains(points))) { m.fitBounds(points, { padding: [35, 35], maxZoom: 15 }); map.current.framed = fixed; }
    });
    return () => { live = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key]);
  useEffect(() => () => { map.current?.map.remove(); map.current = null; }, []);
  return <div ref={box} className="map" style={{ height }} role="region" aria-label={`Map: ${pins.map((p) => p.label).join(", ")}`} />;
}
