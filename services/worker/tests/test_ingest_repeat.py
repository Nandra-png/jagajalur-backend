"""A second activity report for the same volcano must replace the open zone.

Regression: the ingestors used to insert the new reco_zone before closing the old
one, which the partial unique index reco_zone_one_active rejects. Fixtures never hit
it because the archive loads once into an empty database; the daily report does.

Everything runs inside one transaction that is rolled back, so the demo data is
untouched.
"""
from __future__ import annotations

import hashlib
import json
from datetime import datetime, timezone

import psycopg

from jagajalur_worker import ingest

AT = datetime(2026, 12, 12, 13, 40, 23, tzinfo=timezone.utc)
NEW_REPORT = "999999991200"


def _payload(cur, code: str) -> list[dict]:
    cur.execute(
        """SELECT r.tanggal, r.rekomendasi_text, r.visual_text, r.klimatologi_text,
                  r.gempa_lines, v.name, v.regency, v.province
             FROM reco_zone z
             JOIN var_report r ON r.id = z.var_report_id
             JOIN volcano v ON v.code = z.volcano_code
            WHERE z.volcano_code = %s AND z.valid_to IS NULL
            ORDER BY z.id DESC LIMIT 1""",
        (code,),
    )
    tanggal, reco, visual, klim, gempa, name, regency, province = cur.fetchone()
    tanggal = tanggal.isoformat() if hasattr(tanggal, "isoformat") else str(tanggal)
    cur.execute("SELECT level FROM v_volcano_status WHERE code = %s", (code,))
    row = cur.fetchone()
    assert row is not None
    status = row[0]
    return [{
        "gunung_api": {"code": code, "name": name, "status": status,
                       "regency": regency, "province": province},
        "laporan_terakhir": {
            "noticenumber": NEW_REPORT, "tanggal": tanggal,
            # changed text: a new zone is expected (same text keeps the zone, see
            # test_reco_change.py)
            "rekomendasi": reco + "\n9. Kalimat uji regresi.",
            "visual": {"deskripsi": visual},
            "klimatologi": {"deskripsi": klim},
            "gempa": {"deskripsi": gempa},
        },
        "share": {"url": None},
    }]


def test_second_report_closes_previous_zone(dsn):
    body = b"[]"
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("""SELECT volcano_code FROM reco_zone
                        WHERE valid_to IS NULL ORDER BY id LIMIT 1""")
        code = cur.fetchone()[0]
        cur.execute("""SELECT id FROM reco_zone
                        WHERE volcano_code = %s AND valid_to IS NULL""", (code,))
        old_id = cur.fetchone()[0]

        items = _payload(cur, code)
        body = json.dumps(items).encode()
        snap = ingest.snapshot(cur, "/api/v2/volcano/var", AT, 200, body)
        stats = ingest.ingest_var(cur, items, AT, snap)

        assert stats["laporan"] == 1, stats
        assert stats["zona"] == 1, stats

        cur.execute("SELECT valid_to FROM reco_zone WHERE id = %s", (old_id,))
        assert cur.fetchone()[0] == AT

        cur.execute("""SELECT count(*) FROM reco_zone
                        WHERE volcano_code = %s AND valid_to IS NULL""", (code,))
        assert cur.fetchone()[0] == 1

        cur.execute("""SELECT count(*) FROM var_report
                        WHERE volcano_code = %s AND noticenumber = %s""", (code, NEW_REPORT))
        assert cur.fetchone()[0] == 1

        cur.execute("""SELECT payload_hash FROM source_snapshot WHERE id = %s""", (snap,))
        assert cur.fetchone()[0] == hashlib.sha256(body).hexdigest()

        con.rollback()
