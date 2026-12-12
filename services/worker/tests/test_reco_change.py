"""Scheduler wiring for VAR and volcano/list changes, on the real fixtures database.

Everything runs on one connection that is rolled back at the end, so the dev database
is left exactly as it was.
"""
from __future__ import annotations

import copy
import json
from datetime import datetime, timedelta, timezone
from pathlib import Path

import psycopg
import pytest

from jagajalur_worker import scheduler
from jagajalur_worker.magma import Response


class _SharedCtx:
    """Hands out the same cursor and never commits (the test rolls back)."""

    def __init__(self, cur):
        self.cur = cur

    def __enter__(self):
        return self.cur

    def __exit__(self, exc_type, exc, tb):
        return False


class _FakeClient:
    def __init__(self, payloads: dict):
        self.payloads = payloads
        self.t = datetime.now(timezone.utc)

    def get(self, key: str) -> Response:
        self.t += timedelta(minutes=10)
        body = json.dumps(self.payloads[key]).encode()
        return Response(key, 200, body, self.t)


@pytest.fixture()
def wired(cfg, fixtures_dir: Path):
    con = psycopg.connect(cfg.database_url)
    cur = con.cursor()
    sched = scheduler.Scheduler(cfg)
    sched._cursor = lambda: _SharedCtx(cur)          # type: ignore[method-assign]
    var = json.loads((fixtures_dir / "raw" / "08_daftar-laporan.json").read_text())
    vlist = json.loads((fixtures_dir / "raw" / "04_daftar-gunung-api-aktif.json").read_text())
    try:
        yield sched, cur, var, vlist
    finally:
        con.rollback()
        con.close()


def _smr(var: list) -> dict:
    return copy.deepcopy(next(v for v in var if v["gunung_api"]["code"] == "SMR"))


def _decide(cur, gate_name: str) -> None:
    cur.execute("""SELECT g.id, b.active_zone_id, b.level FROM gate g
                     JOIN v_gate_board b ON b.gate_id = g.id WHERE g.name = %s""", (gate_name,))
    gid, zid, lvl = cur.fetchone()
    cur.execute("SELECT id FROM org_user ORDER BY id LIMIT 1")
    uid = cur.fetchone()[0]
    cur.execute("""INSERT INTO gate_check(gate_id, zone_id, trail_check, level_seen, decision, checked_by)
                   VALUES (%s,%s,'[]',%s,'tutup',%s)""", (gid, zid, lvl, uid))


def _needs_check(cur, gate_name: str) -> bool:
    cur.execute("""SELECT b.needs_check FROM v_gate_board b JOIN gate g ON g.id = b.gate_id
                    WHERE g.name = %s""", (gate_name,))
    return bool(cur.fetchone()[0])


def test_changed_recommendation_creates_event_and_alert(wired):
    sched, cur, var, _ = wired
    smr = _smr(var)
    smr["laporan_terakhir"]["noticenumber"] = "202612131200"
    smr["laporan_terakhir"]["rekomendasi"] = smr["laporan_terakhir"]["rekomendasi"].replace(
        "radius 5 Km", "radius 7 Km")
    sched.client = _FakeClient({"var": [smr]})
    out = sched.poll_once("var")
    assert out["events"] == ["volcano_reco_changed:SMR:202612131200"]
    cur.execute("SELECT count(*) FROM alert WHERE event_id = %s", (out["events"][0],))
    assert cur.fetchone()[0] >= 1                 # every gate on Semeru gets an alert


def test_new_report_with_same_text_keeps_the_decision(wired):
    sched, cur, var, _ = wired
    _decide(cur, "Gerbang uji utara")
    assert _needs_check(cur, "Gerbang uji utara") is False
    smr = _smr(var)
    smr["laporan_terakhir"]["noticenumber"] = "202612131800"   # same text, newer report
    sched.client = _FakeClient({"var": [smr]})
    out = sched.poll_once("var")
    assert out["events"] == []
    assert _needs_check(cur, "Gerbang uji utara") is False
    cur.execute("""SELECT r.noticenumber FROM v_active_zone z JOIN var_report r ON r.id = z.var_report_id
                    WHERE z.volcano_code = 'SMR'""")
    assert cur.fetchone()[0] == "202612131800"     # the quoted report number moved forward


def test_level_drop_is_not_an_emergency(wired):
    sched, cur, _, vlist = wired
    items = copy.deepcopy(vlist)
    smr = next(v for v in items if v["ga_code"] == "SMR")
    assert smr["ga_status"] == 3
    smr["ga_status"] = 2
    smr["since"]["date"] = "2026-12-13"
    sched.client = _FakeClient({"volcano_list": items})
    out = sched.poll_once("volcano_list")
    assert out["events"] == ["volcano_level:SMR:2:2026-12-13"]
    cur.execute("SELECT severity FROM alert WHERE event_id = %s", (out["events"][0],))
    assert {r[0] for r in cur.fetchall()} == {"penting"}


def test_level_rise_is_an_emergency(wired):
    sched, cur, _, vlist = wired
    items = copy.deepcopy(vlist)
    smr = next(v for v in items if v["ga_code"] == "SMR")
    smr["ga_status"] = 4
    smr["since"]["date"] = "2026-12-13"
    sched.client = _FakeClient({"volcano_list": items})
    out = sched.poll_once("volcano_list")
    cur.execute("SELECT severity FROM alert WHERE event_id = %s", (out["events"][0],))
    assert {r[0] for r in cur.fetchall()} == {"darurat"}


def _decide_with(cur, gate_name: str, decision: str, poi_name: str | None = None) -> None:
    cur.execute("""SELECT g.id, b.active_zone_id, b.level FROM gate g
                     JOIN v_gate_board b ON b.gate_id = g.id WHERE g.name = %s""", (gate_name,))
    gid, zid, lvl = cur.fetchone()
    poi = None
    if poi_name:
        cur.execute("""SELECT p.id FROM trail_poi p JOIN trail t ON t.id = p.trail_id
                        WHERE t.gate_id = %s AND p.name = %s""", (gid, poi_name))
        poi = cur.fetchone()[0]
    cur.execute("SELECT id FROM org_user ORDER BY id LIMIT 1")
    uid = cur.fetchone()[0]
    cur.execute("""INSERT INTO gate_check(gate_id, zone_id, trail_check, level_seen, decision,
                                          open_until_poi_id, checked_by)
                   VALUES (%s,%s,'[]',%s,%s,%s,%s)""", (gid, zid, lvl, decision, poi, uid))


def _radius(var: list, km: int, nn: str) -> dict:
    smr = _smr(var)
    smr["laporan_terakhir"]["noticenumber"] = nn
    smr["laporan_terakhir"]["rekomendasi"] = smr["laporan_terakhir"]["rekomendasi"].replace(
        "radius 5 Km", f"radius {km} Km")
    return smr


def test_fully_open_trail_cut_by_new_zone_is_an_emergency(wired):
    """buka_penuh: the whole trail is open, so a new cut anywhere is darurat."""
    sched, cur, var, _ = wired
    _decide_with(cur, "Gerbang uji utara", "buka_penuh")
    sched.client = _FakeClient({"var": [_radius(var, 7, "202612131300")]})
    out = sched.poll_once("var")
    cur.execute("SELECT severity FROM alert WHERE event_id = %s", (out["events"][0],))
    assert {r[0] for r in cur.fetchall()} == {"darurat"}


def test_open_until_point_outside_new_zone_is_not_an_emergency(wired):
    """buka_sampai Ranu Kumbolo (km 6.59); a 6 km radius starts after it: penting."""
    sched, cur, var, _ = wired
    _decide_with(cur, "Gerbang uji utara", "buka_sampai", "Ranu Kumbolo")
    sched.client = _FakeClient({"var": [_radius(var, 6, "202612131400")]})
    out = sched.poll_once("var")
    cur.execute("SELECT severity FROM alert WHERE event_id = %s", (out["events"][0],))
    assert {r[0] for r in cur.fetchall()} == {"penting"}


def test_closed_gate_is_not_an_emergency(wired):
    sched, cur, var, _ = wired
    _decide_with(cur, "Gerbang uji utara", "tutup")
    sched.client = _FakeClient({"var": [_radius(var, 9, "202612131500")]})
    out = sched.poll_once("var")
    cur.execute("SELECT severity FROM alert WHERE event_id = %s", (out["events"][0],))
    assert {r[0] for r in cur.fetchall()} == {"penting"}
