"""Simulation CLI. Requires DEMO_MODE=1 and runs from the terminal.

  python -m jagajalur_worker.cli sim reco SMR --radius-km 8
  python -m jagajalur_worker.cli sim level SMR 4
  python -m jagajalur_worker.cli sim reset

Rows created here are marked simulated = true or use the 2099 noticenumber prefix.
sim reset removes them and restores the official zone. Not exposed over HTTP.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from datetime import datetime, timedelta, timezone

import psycopg

from . import alerts, config, events, ingest

SIM_PREFIX = "2099"


def _guard() -> config.Config:
    cfg = config.load()
    if not cfg.demo_mode:
        raise SystemExit("sim: DEMO_MODE=1 is required for simulation commands")
    return cfg


def _open(cfg: config.Config):
    return psycopg.connect(cfg.database_url)


def _level(cur, code: str) -> int:
    cur.execute("SELECT level FROM v_volcano_status WHERE code = %s", (code,))
    row = cur.fetchone()
    if row is None:
        raise SystemExit(f"sim: unknown volcano code {code!r}")
    return int(row[0])


def _fake_noticenumber() -> str:
    now = datetime.now(timezone.utc)
    return f"{SIM_PREFIX}{now:%m%d%H%M}"


def sim_reco(code: str, radius_km: float) -> int:
    cfg = _guard()
    nn = _fake_noticenumber()
    text = f"SIMULASI (data uji, bukan teks PVMBG): tidak beraktivitas dalam radius {radius_km:g} km dari puncak."
    with _open(cfg) as con, con.cursor() as cur:
        level = _level(cur, code)
        body = json.dumps({"simulated": True, "code": code, "radius_km": radius_km}).encode()
        snap = ingest.snapshot(cur, "/api/v2/volcano/var (SIMULASI)", datetime.now(timezone.utc),
                               200, body)
        cur.execute(
            """INSERT INTO var_report(volcano_code, noticenumber, tanggal, status,
                                      rekomendasi_text, reco_hash, snapshot_id)
               VALUES (%s,%s,current_date,%s,%s,%s,%s) RETURNING id""",
            (code, nn, level, text, hashlib.sha256(text.encode()).hexdigest(), snap),
        )
        vid = cur.fetchone()[0]
        parsed = reco_parse_stub(radius_km, text)
        cur.execute("UPDATE reco_zone SET valid_to = now() WHERE volcano_code=%s AND valid_to IS NULL", (code,))
        cur.execute(
            """INSERT INTO reco_zone(volcano_code, var_report_id, parser_version, confidence,
                                     parsed, unparsed, valid_from)
               VALUES (%s,%s,'sim',1,%s,'{}',now()) RETURNING id""",
            (code, vid, json.dumps(parsed)),
        )
        zid = cur.fetchone()[0]
        cur.execute(
            """INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, geom)
               SELECT %s,'radius',%s,%s,%s, ST_Buffer(v.geom, %s*1000)
                 FROM volcano v WHERE v.code=%s""",
            (zid, f"radius {radius_km:g} km", f"radius {radius_km:g} km", radius_km, radius_km, code),
        )
        cur.execute(
            """UPDATE reco_zone z SET geom = (SELECT ST_Multi(ST_Union(geom::geometry))::geography
                                             FROM reco_zone_part WHERE zone_id = z.id) WHERE id=%s""",
            (zid,),
        )
        eid = f"volcano_reco_changed:{code}:{nn}"
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, var_report_id, fetched_at,
                                 stale_after, raw_snapshot_id, simulated)
               VALUES (%s,'volcano_reco_changed',%s,%s,%s,now(),now()+interval '30 minutes',%s,true)
               ON CONFLICT (id) DO NOTHING""",
            (eid, code, code, vid, snap),
        )
        ids = alerts.build_alerts(cur, eid, level_rose=False, text=text)
        con.commit()
    print(f"sim reco {code} radius {radius_km:g} km -> var_report {vid}, event {eid}, alerts {len(ids)}")
    return 0


def reco_parse_stub(radius_km: float, text: str) -> dict:
    return {"radius_km": radius_km, "sectors": [], "rivers": [],
            "lahar": {"mention": False, "rain_condition": None, "rivers": [],
                      "places": [], "generic_upstream": False},
            "unparsed": [], "confidence": 1.0, "text": text}


def sim_level(code: str, level: int) -> int:
    cfg = _guard()
    if level not in (1, 2, 3, 4):
        raise SystemExit("sim level: level must be 1..4")
    with _open(cfg) as con, con.cursor() as cur:
        current = _level(cur, code)
        body = json.dumps({"simulated": True, "code": code, "level": level}).encode()
        snap = ingest.snapshot(cur, "/api/v2/volcano/list (SIMULASI)", datetime.now(timezone.utc),
                               200, body)
        eid = f"volcano_level:{code}:{level}:UJI"
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, level_from, level_to,
                                 fetched_at, stale_after, raw_snapshot_id, simulated)
               VALUES (%s,'volcano_level',%s,%s,%s,%s,now(),now()+interval '6 minutes',%s,true)
               ON CONFLICT (id) DO NOTHING""",
            (eid, code, code, current, level, snap),
        )
        text = (f"SIMULASI: status {code} naik ke Level {level} (data uji, bukan status resmi PVMBG).")
        ids = alerts.build_alerts(cur, eid, level_rose=level > current, text=text)
        con.commit()
    print(f"sim level {code} {current}->{level} -> event {eid}, alerts {len(ids)}")
    return 0


def sim_reset() -> int:
    cfg = _guard()
    with _open(cfg) as con, con.cursor() as cur:
        cur.execute("SELECT id, volcano_code FROM event WHERE simulated")
        sim_events = cur.fetchall()
        codes = {r[1] for r in sim_events if r[1]}

        cur.execute(
            """DELETE FROM org_ack WHERE alert_id IN
                 (SELECT id FROM alert WHERE event_id IN (SELECT id FROM event WHERE simulated))"""
        )
        cur.execute(
            """DELETE FROM delivery WHERE alert_id IN
                 (SELECT id FROM alert WHERE event_id IN (SELECT id FROM event WHERE simulated))"""
        )
        cur.execute(
            """DELETE FROM alert WHERE event_id IN (SELECT id FROM event WHERE simulated)"""
        )
        cur.execute("DELETE FROM event WHERE simulated")

        # Decisions taken against a simulated zone (and the groups registered under
        # them, with their cards and deliveries) are demo data too. They reference the
        # simulated zone, so they must go before it; otherwise the reset fails with a
        # foreign-key error right after the most natural demo step ("keputusan baru").
        sim_zones = """SELECT id FROM reco_zone WHERE parser_version = 'sim'
                          OR var_report_id IN (SELECT id FROM var_report WHERE noticenumber LIKE '2099%')"""
        cur.execute(
            f"""DELETE FROM trip WHERE id IN (
                  SELECT tc.trip_id FROM trip_card tc JOIN gate_check gc ON gc.id = tc.gate_check_id
                   WHERE gc.zone_id IN ({sim_zones}))"""
        )
        trips_removed = cur.rowcount
        cur.execute(f"DELETE FROM gate_check WHERE zone_id IN ({sim_zones})")
        checks_removed = cur.rowcount
        cur.execute(f"DELETE FROM reco_zone WHERE id IN ({sim_zones})")
        cur.execute("DELETE FROM var_report WHERE noticenumber LIKE '2099%'")
        cur.execute(
            """DELETE FROM source_snapshot WHERE endpoint LIKE '%(SIMULASI)%'"""
        )

        # restore the official active zone for every volcano we touched
        for code in sorted(codes):
            cur.execute(
                """UPDATE reco_zone SET valid_to = NULL
                    WHERE id = (SELECT z.id FROM reco_zone z
                                  JOIN var_report r ON r.id = z.var_report_id
                                 WHERE z.volcano_code = %s AND r.noticenumber NOT LIKE '2099%%'
                                 ORDER BY r.tanggal DESC, r.noticenumber DESC LIMIT 1)""",
                (code,),
            )
        con.commit()
    print(f"sim reset: removed {len(sim_events)} simulated event(s) for {len(codes)} volcano(es), "
          f"{checks_removed} decision(s) and {trips_removed} group(s) made during the simulation")
    return 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(prog="jagajalur_worker.cli")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sim = sub.add_parser("sim", help="simulation commands (DEMO_MODE=1)")
    simsub = sim.add_subparsers(dest="simcmd", required=True)
    p_reco = simsub.add_parser("reco")
    p_reco.add_argument("code")
    p_reco.add_argument("--radius-km", type=float, required=True)
    p_level = simsub.add_parser("level")
    p_level.add_argument("code")
    p_level.add_argument("level", type=int)
    simsub.add_parser("reset")

    args = ap.parse_args(argv)
    if args.cmd == "sim":
        if args.simcmd == "reco":
            return sim_reco(args.code.upper(), args.radius_km)
        if args.simcmd == "level":
            return sim_level(args.code.upper(), args.level)
        if args.simcmd == "reset":
            return sim_reset()
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
