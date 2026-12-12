import { XMLParser } from "fast-xml-parser";

export interface GpxPoint {
  lat: number;
  lon: number;
}

export interface GpxResult {
  points: GpxPoint[];
  pois: { name: string; lat: number; lon: number }[];
}

const MAX_BYTES = 1024 * 1024;
const MIN_POINTS = 2;
const MAX_POINTS = 5000;
const MAX_KM_FROM_VOLCANO = 30;

/** Reject anything that could turn XML parsing into an XXE / entity attack. */
export function assertSafeXml(raw: string): void {
  if (Buffer.byteLength(raw, "utf8") > MAX_BYTES) {
    throw new Error("file larger than 1 MB");
  }
  if (/<!DOCTYPE/i.test(raw)) throw new Error("DOCTYPE is not allowed in GPX");
  if (/<!ENTITY/i.test(raw)) throw new Error("ENTITY is not allowed in GPX");
  if (!/<gpx[\s>]/i.test(raw)) throw new Error("not a GPX file (no <gpx> root)");
}

function haversineKm(a: GpxPoint, b: GpxPoint): number {
  const R = 6371;
  const dLat = ((b.lat - a.lat) * Math.PI) / 180;
  const dLon = ((b.lon - a.lon) * Math.PI) / 180;
  const la1 = (a.lat * Math.PI) / 180;
  const la2 = (b.lat * Math.PI) / 180;
  const h =
    Math.sin(dLat / 2) ** 2 + Math.cos(la1) * Math.cos(la2) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

export function parseGpx(raw: string, volcano: GpxPoint): GpxResult {
  assertSafeXml(raw);

  const parser = new XMLParser({
    ignoreAttributes: false,
    attributeNamePrefix: "@_",
    processEntities: false,      // no entity expansion
    allowBooleanAttributes: false,
  });
  const doc = parser.parse(raw) as Record<string, unknown>;
  const gpx = doc["gpx"] as Record<string, unknown> | undefined;
  if (!gpx) throw new Error("not a GPX file (no <gpx> root)");

  const collect = (node: unknown, out: GpxPoint[]): void => {
    if (!node) return;
    const arr = Array.isArray(node) ? node : [node];
    for (const item of arr) {
      const rec = item as Record<string, unknown>;
      const lat = Number(rec["@_lat"]);
      const lon = Number(rec["@_lon"]);
      if (Number.isFinite(lat) && Number.isFinite(lon)) out.push({ lat, lon });
    }
  };

  const points: GpxPoint[] = [];
  const trk = gpx["trk"] as Record<string, unknown> | undefined;
  const segs = trk?.["trkseg"] as unknown;
  if (segs) {
    for (const seg of Array.isArray(segs) ? segs : [segs]) {
      collect((seg as Record<string, unknown>)["trkpt"], points);
    }
  }
  if (points.length === 0) collect(gpx["trkpt"], points);   // bare route style

  if (points.length < MIN_POINTS) throw new Error(`need at least ${MIN_POINTS} track points`);
  if (points.length > MAX_POINTS) throw new Error(`too many track points (${points.length} > ${MAX_POINTS})`);

  for (const p of points) {
    if (p.lat < -11 || p.lat > 6 || p.lon < 94 || p.lon > 142) {
      throw new Error(`track point ${p.lat},${p.lon} is outside Indonesia`);
    }
    if (haversineKm(p, volcano) > MAX_KM_FROM_VOLCANO) {
      throw new Error(`track point ${p.lat},${p.lon} is more than ${MAX_KM_FROM_VOLCANO} km from the volcano`);
    }
  }

  const pois: GpxResult["pois"] = [];
  const wpts = gpx["wpt"] as unknown;
  if (wpts) {
    for (const w of Array.isArray(wpts) ? wpts : [wpts]) {
      const rec = w as Record<string, unknown>;
      const lat = Number(rec["@_lat"]);
      const lon = Number(rec["@_lon"]);
      const name = String(rec["name"] ?? "").trim();
      if (name && Number.isFinite(lat) && Number.isFinite(lon)) pois.push({ name, lat, lon });
    }
  }

  return { points, pois };
}
