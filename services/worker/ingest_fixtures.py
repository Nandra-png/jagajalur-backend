#!/usr/bin/env python3
"""Load the archived MAGMA responses (fixtures) into PostgreSQL.

Usage: python -I ingest_fixtures.py <fixtures_dir> <dsn>

`fixtures_dir` is the archive folder: `raw/`, `manifest.json`, `manifest.csv`.
Every snapshot keeps its ORIGINAL capture time from the manifest — never `now()` —
so archived data renders as stale with its real date (Ketentuan Teknis 8.4).
`jt_mark_level_fresh()` is deliberately NOT called here: this is fixtures mode.
"""
from __future__ import annotations

import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import psycopg  # noqa: E402

from jagajalur_worker import ingest  # noqa: E402


def main(argv: list[str]) -> int:
    if len(argv) < 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    fixtures = Path(argv[1]).resolve()
    dsn = argv[2]

    manifest = json.loads((fixtures / "manifest.json").read_text())
    by_file = {Path(e["file"]).name: e for e in manifest["endpoints"]}

    def payload(name: str) -> tuple[dict | list, datetime, int, bytes]:
        entry = by_file[name]
        body = (fixtures / "raw" / name).read_bytes()
        fetched = datetime.strptime(entry["fetched_at_utc"], "%Y-%m-%dT%H:%M:%SZ") \
            .replace(tzinfo=timezone.utc)
        return json.loads(body), fetched, int(entry["status"]), body

    stats: dict[str, int] = {}
    used: dict[str, bytes] = {}

    with psycopg.connect(dsn) as con:
        with con.cursor() as cur:
            def run(name: str, route: str, fn) -> None:
                data, fetched, status, body = payload(name)
                snap = ingest.snapshot(cur, route, fetched, status, body)
                out = fn(data, fetched, snap)
                for k, v in out.items():
                    stats[k] = stats.get(k, 0) + v
                used[name] = body
                print(f"  {name:48} {status} {len(body):>7}B  {out}", flush=True)

            # order matters: volcano rows before anything that references them
            run("04_daftar-gunung-api-aktif.json", "/api/v2/volcano/list",
                lambda d, f, s: ingest.ingest_volcano_list(cur, d, f, s))
            run("08_daftar-laporan.json", "/api/v2/volcano/var",
                lambda d, f, s: ingest.ingest_var(cur, d, f, s))
            run("12_daftar-kejadian-letusan.json", "/api/v2/volcano/ven",
                lambda d, f, s: ingest.ingest_ven(cur, d, f, s))
            run("24_daftar-tanggapan-gerakan-tanah.json", "/api/v2/ground-movement",
                lambda d, f, s: ingest.ingest_ground_movement(cur, d, f, s))
            run("25_gerakan-tanah-by-id.json", "/api/v2/ground-movement/:id",
                lambda d, f, s: ingest.ingest_ground_detail(cur, d, f))
            run("28_daftar-kajian-gempa-bumi.json", "/api/v2/earthquake-tsunami",
                lambda d, f, s: ingest.ingest_quake(cur, d, f, s))
            run("20_visual-monitoring.json", "/api/v2/volcano/visual",
                lambda d, f, s: ingest.ingest_camera(cur, d, f))
            run("35_daftar-provinsi.json", "/api/v2/area/provinces",
                lambda d, f, s: ingest.ingest_areas(cur, d, "provinsi", None))
            run("36_daftar-kabupaten-dan-kota.json", "/api/v2/area/provinces/11/cities",
                lambda d, f, s: ingest.ingest_areas(cur, d, "kabupaten", "11"))
            run("37_daftar-kecamatan.json", "/api/v2/area/cities/1107/districts",
                lambda d, f, s: ingest.ingest_areas(cur, d, "kecamatan", "1107"))

            # public my-location: capture coordinates come from the manifest
            entry = by_file["38_geohazard-location-awareness.json"]
            lat = float(entry["params"]["lat"])
            lng = float(entry["params"]["lng"])
            run("38_geohazard-location-awareness.json",
                "/api/public/geohazard/my-location",
                lambda d, f, s: ingest.ingest_my_location(cur, d, lat, lng, f))

            # press-release: snapshot only, no table of its own
            run("01_daftar-laporan-khusus.json", "/api/v2/press-release",
                lambda d, f, s: ingest.ingest_press_release(cur, d, f))

            # route_check for every route touched, using the original capture time
            for name, body in used.items():
                e = by_file[name]
                ingest.touch_route(cur, e["route"], int(e["status"]),
                                   __import__("hashlib").sha256(body).hexdigest(),
                                   datetime.strptime(e["fetched_at_utc"], "%Y-%m-%dT%H:%M:%SZ")
                                   .replace(tzinfo=timezone.utc))

            con.commit()

    print("fixtures ingest:", stats)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
