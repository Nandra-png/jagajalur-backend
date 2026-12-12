"""sim reco -> decision + group during the simulation -> sim reset leaves no trace."""
from __future__ import annotations

import psycopg

from jagajalur_worker import cli


def _official_zone(cur) -> int:
    cur.execute("SELECT id FROM reco_zone WHERE volcano_code='SMR' AND valid_to IS NULL")
    return cur.fetchone()[0]


def test_reset_after_a_decision_on_the_simulated_zone(dsn, monkeypatch):
    monkeypatch.setenv("DEMO_MODE", "1")
    monkeypatch.setenv("DATABASE_URL", dsn)
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        official = _official_zone(cur)

    cli.sim_reco("SMR", 8)

    with psycopg.connect(dsn) as con, con.cursor() as cur:
        sim_zone = _official_zone(cur)
        assert sim_zone != official
        cur.execute("SELECT id FROM gate WHERE name='Gerbang uji utara'")
        gate_id = cur.fetchone()[0]
        cur.execute("SELECT level FROM v_volcano_status WHERE code='SMR'")
        level = cur.fetchone()[0]
        cur.execute("SELECT id FROM org_user ORDER BY id LIMIT 1")
        uid = cur.fetchone()[0]
        cur.execute("""INSERT INTO gate_check(gate_id, zone_id, trail_check, level_seen, decision, checked_by)
                       VALUES (%s,%s,'[]',%s,'tutup',%s) RETURNING id""", (gate_id, sim_zone, level, uid))
        check_id = cur.fetchone()[0]
        cur.execute("""INSERT INTO trip(gate_id, booking_ref, group_size, start_date, end_date)
                       VALUES (%s,'UJI-SIM-TEST',2,current_date,current_date) RETURNING id""", (gate_id,))
        trip_id = cur.fetchone()[0]
        cur.execute("""INSERT INTO trip_card(trip_id, gate_check_id, content, content_hash)
                       VALUES (%s,%s,'{}',repeat('0',64))""", (trip_id, check_id))
        con.commit()

    assert cli.sim_reset() == 0

    with psycopg.connect(dsn) as con, con.cursor() as cur:
        assert _official_zone(cur) == official
        cur.execute("SELECT count(*) FROM event WHERE simulated")
        assert cur.fetchone()[0] == 0
        cur.execute("SELECT count(*) FROM gate_check WHERE id=%s", (check_id,))
        assert cur.fetchone()[0] == 0
        cur.execute("SELECT count(*) FROM trip WHERE id=%s", (trip_id,))
        assert cur.fetchone()[0] == 0
        cur.execute("SELECT count(*) FROM var_report WHERE noticenumber LIKE '2099%'")
        assert cur.fetchone()[0] == 0
