"""Fixtures mode must look exactly like the archive: original times, no freshness stamping."""
from __future__ import annotations

import json

import psycopg

from jagajalur_worker import magma
from jagajalur_worker.scheduler import Scheduler


def test_fixture_time_is_the_capture_time(fixtures_dir):
    client = magma.FixturesClient(fixtures_dir)
    resp = client.get("volcano_list")
    manifest = json.loads((fixtures_dir / "manifest.json").read_text())
    entry = next(e for e in manifest["endpoints"]
                 if e["file"].endswith("04_daftar-gunung-api-aktif.json"))
    assert resp.fetched_at.strftime("%Y-%m-%dT%H:%M:%SZ") == entry["fetched_at_utc"]
    assert resp.status_code == 200
    assert len(resp.json()) == 69


def test_scheduler_in_fixtures_mode_never_marks_level_fresh(cfg, dsn):
    """stale_after must not move, and an identical payload must not be re-ingested."""
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("""SELECT stale_after FROM event
                        WHERE kind='volcano_level' AND volcano_code='SMR'
                        ORDER BY fetched_at DESC LIMIT 1""")
        before = cur.fetchone()
        cur.execute("SELECT count(*) FROM source_snapshot")
        snapshots_before = cur.fetchone()[0]
    assert before is not None

    sched = Scheduler(cfg)
    result = sched.poll_once("volcano_list")
    assert result.get("skipped") == "identical payload"      # archive is already ingested
    assert "marked_fresh" not in result                      # fixtures mode never calls it

    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("""SELECT stale_after FROM event
                        WHERE kind='volcano_level' AND volcano_code='SMR'
                        ORDER BY fetched_at DESC LIMIT 1""")
        assert cur.fetchone()[0] == before[0]
        cur.execute("SELECT count(*) FROM source_snapshot")
        assert cur.fetchone()[0] == snapshots_before


def test_fixtures_mode_requires_no_credentials(cfg, fixtures_dir):
    """A fixtures config with empty credentials must still work end to end."""
    from dataclasses import replace
    cfg2 = replace(cfg, magma_app_id="", magma_secret_key="")
    client = magma.FixturesClient(cfg2.fixtures_dir)
    assert client.get("var").status_code == 200
