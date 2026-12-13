"""Ingest MAGMA payloads into PostgreSQL/PostGIS.

One function per data type so the scheduler can call it for each new snapshot and
event detection can compare results. Idempotent: re-ingesting the same payload
changes nothing. No network, no credentials.
"""
from __future__ import annotations

import hashlib
import html
import json
import re
from datetime import datetime, timedelta, timezone

from . import gm_parse, reco_parse

PARSER_VERSION = "reco_parse/1"
TZ = {"WIB": 7, "WITA": 8, "WIT": 9}
# minutes = 3 x polling interval
STALE = {"volcano_level": 6, "var": 30, "ven": 6, "gm": 90, "quake": 45, "camera": 180}


# --------------------------------------------------------------------- helpers
def ts(s: str) -> datetime:
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def local(s: str, tz: str) -> datetime:
    return datetime.strptime(s, "%Y-%m-%d %H:%M:%S").replace(
        tzinfo=timezone(timedelta(hours=TZ[tz]))
    )


def strip(h: str | None) -> str:
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", h or ""))).strip()


def norm(s: str | None) -> str:
    return re.sub(r"\s+", " ", (s or "").lower()).strip()


def snapshot(cur, endpoint: str, fetched_at: datetime, http_status: int,
             body: bytes, params: dict | None = None) -> int:
    """Store the raw response with its SHA-256. Returns the snapshot id."""
    payload_hash = hashlib.sha256(body).hexdigest()
    cur.execute(
        """INSERT INTO source_snapshot(endpoint, params, fetched_at, http_status, payload,
                                       payload_hash, retain)
           VALUES (%s, %s, %s, %s, %s, %s, true) RETURNING id""",
        (endpoint, json.dumps(params or {}), fetched_at, int(http_status),
         body.decode("utf-8", "replace"), payload_hash),
    )
    return cur.fetchone()[0]


def touch_route(cur, route: str, status: int, payload_hash: str,
                at: datetime) -> None:
    """route_check is updated on every successful poll, changed payload or not."""
    cur.execute(
        """INSERT INTO route_check(route, last_ok_at, last_status, last_hash, updated_at)
           VALUES (%s, %s, %s, %s, now())
           ON CONFLICT (route) DO UPDATE
             SET last_ok_at = EXCLUDED.last_ok_at, last_status = EXCLUDED.last_status,
                 last_hash = EXCLUDED.last_hash, updated_at = now()""",
        (route, at if 200 <= status < 300 else None, int(status), payload_hash),
    )


# ------------------------------------------------------------------- ingestors
def ingest_volcano_list(cur, items: list, fetched_at: datetime, snap_id: int) -> dict:
    """69 volcanoes + one volcano_level baseline event each. First load = baseline only."""
    n = 0
    for v in items:
        cur.execute(
            """INSERT INTO volcano(code, smithsonian_id, name, geom, elevation_m,
                                   regency, province, has_vona)
               VALUES (%s,%s,%s,ST_MakePoint(%s,%s)::geography,%s,%s,%s,%s)
               ON CONFLICT (code) DO UPDATE
                 SET name = EXCLUDED.name, geom = EXCLUDED.geom,
                     elevation_m = EXCLUDED.elevation_m, regency = EXCLUDED.regency,
                     province = EXCLUDED.province, has_vona = EXCLUDED.has_vona,
                     updated_at = now()""",
            (v["ga_code"], v.get("smithsonian_id"), v["ga_nama_gapi"],
             v["ga_lon_gapi"], v["ga_lat_gapi"], round(v["ga_elev_gapi"] or 0),
             v.get("ga_kab_gapi"), v.get("ga_prov_gapi"), bool(v.get("has_vona"))),
        )
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, level_to, fetched_at,
                                 stale_after, raw_snapshot_id)
               VALUES (%s,'volcano_level',%s,%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO NOTHING""",
            (f"volcano_level:{v['ga_code']}:{v['ga_status']}:{v['since']['date']}",
             v["ga_code"], v["ga_code"], v["ga_status"], fetched_at,
             fetched_at + timedelta(minutes=STALE["volcano_level"]), snap_id),
        )
        n += 1
    return {"volcanoes": n}


def ingest_var(cur, items: list, fetched_at: datetime, snap_id: int) -> dict:
    """Latest activity report per volcano -> var_report + reco_zone + parts."""
    stats = {"laporan": 0, "zona": 0, "bagian": 0, "tanpa_jarak": 0}
    for x in items:
        g, r = x["gunung_api"], x["laporan_terakhir"]
        reco = r.get("rekomendasi") or ""
        klim = strip((r.get("klimatologi") or {}).get("deskripsi"))
        rain = bool(re.search(r"\bhujan\b", klim, re.I))
        cur.execute(
            """INSERT INTO var_report(volcano_code, noticenumber, tanggal, status,
                                      visual_text, klimatologi_text, gempa_lines,
                                      rekomendasi_text, reco_hash, rain_mentioned,
                                      share_url, snapshot_id)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
               ON CONFLICT (volcano_code, noticenumber) DO NOTHING
               RETURNING id""",
            (g["code"], r["noticenumber"], r["tanggal"], g["status"],
             strip((r.get("visual") or {}).get("deskripsi")), klim,
             [strip(s) for s in ((r.get("gempa") or {}).get("deskripsi") or [])],
             reco, hashlib.sha256(reco.encode()).hexdigest(), rain,
             (x.get("share") or {}).get("url"), snap_id),
        )
        row = cur.fetchone()
        if row is None:                       # same report already ingested
            continue
        vid = row[0]
        stats["laporan"] += 1

        # A new report whose recommendation text is identical to the active zone's
        # keeps that zone (same zone_id), so the manager's decision stays valid. Only the
        # quoted report number moves forward. PVMBG publishes a report every few hours;
        # without this, every report would invalidate every decision on that volcano.
        reco_hash = hashlib.sha256(reco.encode()).hexdigest()
        cur.execute(
            """SELECT z.id, r.reco_hash FROM reco_zone z JOIN var_report r ON r.id = z.var_report_id
                WHERE z.volcano_code = %s AND z.valid_to IS NULL""",
            (g["code"],),
        )
        active = cur.fetchone()
        if active is not None and active[1] == reco_hash:
            cur.execute("UPDATE reco_zone SET var_report_id = %s WHERE id = %s", (vid, active[0]))
            stats["teks_sama"] = stats.get("teks_sama", 0) + 1
            continue

        parsed = reco_parse.parse(reco)
        # Close the zone this report supersedes before opening the new one: the
        # reco_zone_one_active index allows a single open zone per volcano.
        cur.execute(
            "UPDATE reco_zone SET valid_to = %s WHERE volcano_code=%s AND valid_to IS NULL",
            (fetched_at, g["code"]),
        )
        cur.execute(
            """INSERT INTO reco_zone(volcano_code, var_report_id, parser_version,
                                     confidence, parsed, unparsed, lahar_rain_condition,
                                     valid_from)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s) RETURNING id""",
            (g["code"], vid, PARSER_VERSION, parsed["confidence"],
             json.dumps(parsed, ensure_ascii=False), parsed["unparsed"],
             parsed["lahar"]["rain_condition"], fetched_at),
        )
        zid = cur.fetchone()[0]
        stats["zona"] += 1

        geom_expr = "(SELECT geom FROM volcano WHERE code=%s)"
        if parsed["radius_km"]:
            cur.execute(
                f"""INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, geom)
                    VALUES (%s,'radius',%s,%s,%s, ST_Buffer({geom_expr}, %s*1000))""",
                (zid, f"radius {parsed['radius_km']:g} km",
                 f"radius {parsed['radius_km']:g} km", parsed["radius_km"],
                 g["code"], parsed["radius_km"]),
            )
            stats["bagian"] += 1
        for sec in parsed["sectors"]:
            for a0, a1 in sec["arcs"]:
                cur.execute(
                    f"""INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, geom)
                        VALUES (%s,'sektor',%s,%s,%s, jt_sector({geom_expr}, %s, %s, %s))""",
                    (zid, f"sektor {' - '.join(sec['dirs'])} {sec['km']:g} km",
                     sec["src"], sec["km"], g["code"], sec["km"], a0, a1),
                )
                stats["bagian"] += 1

        cur.execute(
            """UPDATE reco_zone z
                  SET geom = (SELECT ST_Multi(ST_Union(geom::geometry))::geography
                              FROM reco_zone_part WHERE zone_id = z.id
                                AND kind IN ('radius','sektor'))
                WHERE id = %s""", (zid,))
        if parsed["radius_km"] is None and not parsed["sectors"]:
            cur.execute("UPDATE reco_zone SET geom = NULL WHERE id=%s", (zid,))
            stats["tanpa_jarak"] += 1
    return stats


def ingest_ven(cur, payload: dict, fetched_at: datetime, snap_id: int) -> dict:
    n = 0
    for e in payload.get("data", []):
        cur.execute(
            """INSERT INTO ven_event(id, volcano_code, occurred_at, local_datetime,
                                     time_zone, tingkat_aktivitas, visual_text,
                                     instrumental_text, rekomendasi_text, foto_url,
                                     snapshot_id)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO NOTHING""",
            (e["id"], e["code_ga"], ts(e["iso_datetime"]), e["local_datetime"],
             e["time_zone"], e.get("tingkat_aktivitas"),
             (e.get("deskripsi") or {}).get("visual"),
             (e.get("deskripsi") or {}).get("instrumental"),
             e.get("rekomendasi"), e.get("foto"), snap_id),
        )
        if cur.rowcount:
            cur.execute(
                """INSERT INTO event(id, kind, subject, volcano_code, ven_id, fetched_at,
                                     stale_after, raw_snapshot_id)
                   VALUES (%s,'ven',%s,%s,%s,%s,%s,%s) ON CONFLICT (id) DO NOTHING""",
                (f"ven:{e['code_ga']}:{e['id']}", e["code_ga"], e["code_ga"], e["id"],
                 fetched_at, fetched_at + timedelta(minutes=STALE["ven"]), snap_id),
            )
            n += 1
    return {"ven": n}


def ingest_ground_movement(cur, payload: dict, fetched_at: datetime,
                           snap_id: int) -> dict:
    n = 0
    for g in payload.get("data", []):
        lat, lon = g.get("latitude"), g.get("longitude")
        cs = ("kosong" if lat is None or lon is None
              else ("ok" if gm_parse.coord_ok(lat, lon) else "di_luar_indonesia"))
        cur.execute(
            """INSERT INTO gm_report(id, kind, judul, pelapor, occurred_at, time_zone,
                                     provinsi, kabupaten_kota, kecamatan, kelurahan,
                                     lat, lon, geom, coord_status, deskripsi_excerpt,
                                     kerentanan_excerpt, rekomendasi_excerpt, share_url,
                                     snapshot_id)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,
                       CASE WHEN %s='ok' THEN ST_MakePoint(%s,%s)::geography END,%s,%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO NOTHING""",
            (g["id"], gm_parse.classify(g["judul"]), re.sub(r"\s+", " ", g["judul"]).strip(),
             g.get("pelapor"), ts(g["iso_datetime"]), g["time_zone"], g.get("provinsi"),
             g.get("kabupaten_kota"), g.get("kecamatan"), g.get("kelurahan"),
             lat, lon, cs, lon, lat, cs, g.get("deskripsi"), g.get("kerentanan"),
             g.get("rekomendasi"), (g.get("share") or {}).get("url"), snap_id),
        )
        if cur.rowcount:
            cur.execute(
                """INSERT INTO event(id, kind, subject, gm_report_id, fetched_at,
                                     stale_after, raw_snapshot_id)
                   VALUES (%s,'gm_report_new',%s,%s,%s,%s,%s) ON CONFLICT (id) DO NOTHING""",
                (f"gm_report_new:{g['id']}:1", g["id"], g["id"], fetched_at,
                 fetched_at + timedelta(minutes=STALE["gm"]), snap_id),
            )
            n += 1
    return {"ground_movement": n}


def ingest_ground_detail(cur, payload: dict, fetched_at: datetime) -> dict:
    d = payload["data"]
    rid = d["laporan"]["id"]
    n = 0
    for it in gm_parse.items(d["rekomendasi"]):
        cur.execute(
            """INSERT INTO gm_reco_item(report_id, seq, section, kind, text)
               VALUES (%s,%s,%s,%s,%s) ON CONFLICT (report_id, seq) DO NOTHING""",
            (rid, it["seq"], it["section"], it["kind"], it["text"]),
        )
        n += cur.rowcount
    cur.execute("UPDATE gm_report SET detail_fetched_at=%s WHERE id=%s", (fetched_at, rid))
    return {"gm_reco_items": n}


def ingest_quake(cur, payload: dict, fetched_at: datetime, snap_id: int) -> dict:
    n = 0
    for q in payload.get("data", []):
        cur.execute(
            """INSERT INTO quake_report(id, judul, occurred_at, time_zone, magnitude,
                                        kedalaman_km, geom, lokasi, kota_terdekat,
                                        intensitas, berpotensi_tsunami, rekomendasi_text,
                                        share_url, snapshot_id)
               VALUES (%s,%s,%s,%s,%s,%s,ST_MakePoint(%s,%s)::geography,%s,%s,%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO NOTHING""",
            (q["id"], q["judul"], local(q["local_datetime"], q["time_zone"]),
             q["time_zone"], q.get("magnitude"), q.get("kedalaman"),
             q.get("longitude"), q.get("latitude"), q.get("lokasi"),
             q.get("kota_terdekat"), q.get("intensitas"), bool(q.get("berpotensi_tsunami")),
             strip(q.get("rekomendasi")), (q.get("share") or {}).get("url"), snap_id),
        )
        if cur.rowcount:
            cur.execute(
                """INSERT INTO event(id, kind, subject, quake_id, fetched_at, stale_after,
                                     raw_snapshot_id)
                   VALUES (%s,'quake_report_new',%s,%s,%s,%s,%s) ON CONFLICT (id) DO NOTHING""",
                (f"quake_report_new:{q['id']}:1", q["id"], q["id"], fetched_at,
                 fetched_at + timedelta(minutes=STALE["quake"]), snap_id),
            )
            n += 1
    return {"earthquakes": n}


def ingest_camera(cur, payload: dict, fetched_at: datetime) -> dict:
    n = 0
    for c in payload.get("data", {}).get("data", []):
        parts = c["id"].split(":")
        sta, sen = (parts[1], parts[2]) if len(parts) > 2 else ("", "")
        cur.execute(
            """INSERT INTO camera(id, volcano_code, station, sensor, captured_at,
                                  image_url, seen_at)
               VALUES (%s,%s,%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO UPDATE
                 SET captured_at = EXCLUDED.captured_at,
                     image_url = EXCLUDED.image_url, seen_at = EXCLUDED.seen_at""",
            (c["id"], c.get("volcano_code"), sta, sen,
             ts(c["captured_at"]) if c.get("captured_at") else None,
             (c.get("urls") or [None])[0], fetched_at),
        )
        n += 1
    return {"cameras": n}


def ingest_areas(cur, payload: dict, level: str, parent: str | None) -> dict:
    n = 0
    for a in payload.get("data", []):
        cur.execute(
            """INSERT INTO magma_area(id, level, name, name_norm, parent_id)
               VALUES (%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name,
                                              name_norm = EXCLUDED.name_norm""",
            (a["id"], level, a["name"], norm(a["name"]), parent),
        )
        n += 1
    return {"areas": n}


def ingest_my_location(cur, payload: dict, lat: float, lng: float,
                       fetched_at: datetime) -> dict:
    d = payload["data"]
    v = d.get("volcano") or {}
    gm = d.get("ground_movement") or {}
    eq = d.get("earthquake") or {}
    cur.execute(
        """INSERT INTO hazard_lookup(cell_key, geom, provinsi, kab_kota, volcano_namobj,
                                     volcano_remark, volcano_indga, gm_unsur, gm_keterangan,
                                     eq_kelas, eq_keterangan, tsunami, volcano_advisory,
                                     raw, fetched_at)
           VALUES (%s, ST_MakePoint(%s,%s)::geography, %s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
           ON CONFLICT (cell_key) DO UPDATE
             SET raw = EXCLUDED.raw, fetched_at = EXCLUDED.fetched_at""",
        (f"{round(lat, 3)}:{round(lng, 3)}", lng, lat, d.get("provinsi"),
         d.get("kab_kota"), v.get("namobj"), v.get("remark"), v.get("indga"),
         gm.get("unsur"), gm.get("keterangan"), eq.get("kelas"), eq.get("namobj"),
         json.dumps(d.get("tsunami")), json.dumps(d.get("volcano_advisory")),
         json.dumps(d, ensure_ascii=False), fetched_at),
    )
    return {"hazard_lookup": 1}


def ingest_press_release(cur, payload: dict, fetched_at: datetime) -> dict:
    """press-release has no table of its own: the API reads the latest snapshot."""
    return {"press_release_items": len(payload.get("data", []))}
