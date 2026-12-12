"""Event detection: stable ids, no duplicates, first poll is only a baseline."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone

import psycopg

from jagajalur_worker import events, ingest

CODE = "TST"          # synthetic volcano, removed afterwards


def _setup(dsn):
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("DELETE FROM volcano WHERE code=%s", (CODE,))
        cur.execute(
            """INSERT INTO volcano(code, name, geom) VALUES (%s,'Uji Deteksi',ST_MakePoint(110,-7)::geography)""",
            (CODE,),
        )
        cur.execute("SELECT id FROM source_snapshot LIMIT 1")
        snap = cur.fetchone()
        if snap is None:
            cur.execute(
                """INSERT INTO source_snapshot(endpoint, http_status, payload, payload_hash)
                   VALUES ('/test',200,'{}',repeat('a',64)) RETURNING id"""
            )
            snap = cur.fetchone()
        fetched = datetime.now(timezone.utc) - timedelta(hours=1)
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, level_to, fetched_at,
                                 stale_after, raw_snapshot_id)
               VALUES ('volcano_level:TST:1:2026-12-01','volcano_level','TST','TST',1,%s,%s,%s)""",
            (fetched, fetched + timedelta(minutes=6), snap[0]),
        )
        con.commit()
        return snap[0]


def _teardown(dsn):
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("DELETE FROM event WHERE volcano_code=%s", (CODE,))
        cur.execute("DELETE FROM volcano WHERE code=%s", (CODE,))
        con.commit()


def _payload(level: int):
    return [{
        "ga_code": CODE, "ga_nama_gapi": "Uji Deteksi", "ga_status": level,
        "since": {"date": "2026-12-12"},
    }]


def test_first_poll_is_baseline_then_one_event(dsn):
    snap = _setup(dsn)
    now = datetime.now(timezone.utc)
    try:
        with psycopg.connect(dsn) as con, con.cursor() as cur:
            # same level as baseline: nothing to report
            assert events.detect_level_changes(cur, _payload(1), now, snap) == []
            # level rises: exactly one event, with a stable id
            created = events.detect_level_changes(cur, _payload(3), now, snap)
            assert created == [f"volcano_level:{CODE}:3:2026-12-12"]
            # re-polling the same payload creates nothing
            assert events.detect_level_changes(cur, _payload(3), now, snap) == []
            # the level_to is stored
            cur.execute("SELECT level_from, level_to FROM event WHERE id=%s", (created[0],))
            assert cur.fetchone() == (1, 3)
            con.commit()
    finally:
        _teardown(dsn)


def test_identical_recommendation_makes_no_event(dsn):
    """Same reco_hash as the active zone -> no volcano_reco_changed event."""
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("""SELECT r.noticenumber, r.rekomendasi_text, r.status
                         FROM v_active_zone z JOIN var_report r ON r.id = z.var_report_id
                        WHERE z.volcano_code='SMR'""")
        nn, text, status = cur.fetchone()
        cur.execute("SELECT id FROM source_snapshot LIMIT 1")
        snap = cur.fetchone()[0]
        payload = [{
            "gunung_api": {"code": "SMR", "status": status},
            "laporan_terakhir": {"noticenumber": nn, "rekomendasi": text},
        }]
        cur.execute("SELECT count(*) FROM event WHERE kind='volcano_reco_changed'")
        before_n = cur.fetchone()[0]

        created = events.detect_reco_changes(cur, payload, datetime.now(timezone.utc), snap)
        assert created == []
        cur.execute("SELECT count(*) FROM event WHERE kind='volcano_reco_changed'")
        assert cur.fetchone()[0] == before_n
        con.commit()
