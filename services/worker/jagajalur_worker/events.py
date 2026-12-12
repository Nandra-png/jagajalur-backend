"""Event detection: volcano_level, volcano_reco_changed, ven.

Event ids are stable (`type:gunung:kunci`) so a re-poll can never duplicate one.
The first poll after start is a baseline: it never creates an event.
"""
from __future__ import annotations

from datetime import datetime, timedelta

from .ingest import STALE


def detect_level_changes(cur, items: list, fetched_at: datetime, snap_id: int) -> list[str]:
    """Compare each ga_status with the level currently shown; emit one event per change."""
    created: list[str] = []
    for v in items:
        cur.execute(
            "SELECT level FROM v_volcano_status WHERE code = %s", (v["ga_code"],)
        )
        row = cur.fetchone()
        if row is None:
            continue                       # no baseline yet: nothing to compare
        current = int(row[0])
        incoming = int(v["ga_status"])
        if current == incoming:
            continue
        eid = f"volcano_level:{v['ga_code']}:{incoming}:{v['since']['date']}"
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, level_from, level_to,
                                 fetched_at, stale_after, raw_snapshot_id)
               VALUES (%s,'volcano_level',%s,%s,%s,%s,%s,%s,%s)
               ON CONFLICT (id) DO NOTHING""",
            (eid, v["ga_code"], v["ga_code"], current, incoming, fetched_at,
             fetched_at + timedelta(minutes=STALE["volcano_level"]), snap_id),
        )
        if cur.rowcount:
            created.append(eid)
    return created


def detect_reco_changes(cur, items: list, fetched_at: datetime, snap_id: int) -> list[str]:
    """A changed recommendation hash closes the old zone and opens a new one."""
    created: list[str] = []
    for x in items:
        g, r = x["gunung_api"], x["laporan_terakhir"]
        cur.execute(
            """SELECT z.id, r.reco_hash
                 FROM reco_zone z JOIN var_report r ON r.id = z.var_report_id
                WHERE z.volcano_code = %s AND z.valid_to IS NULL""",
            (g["code"],),
        )
        row = cur.fetchone()
        if row is None:
            continue                       # baseline poll: no zone yet
        cur.execute(
            "SELECT reco_hash FROM var_report WHERE volcano_code=%s AND noticenumber=%s",
            (g["code"], r["noticenumber"]),
        )
        known = cur.fetchone()
        if known and known[0] == row[1]:
            continue
        eid = f"volcano_reco_changed:{g['code']}:{r['noticenumber']}"
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, var_report_id,
                                 fetched_at, stale_after, raw_snapshot_id)
               SELECT %s,'volcano_reco_changed',%s,%s,vr.id,%s,%s,%s
                 FROM var_report vr WHERE vr.volcano_code=%s AND vr.noticenumber=%s
               ON CONFLICT (id) DO NOTHING""",
            (eid, g["code"], g["code"], fetched_at,
             fetched_at + timedelta(minutes=STALE["var"]), snap_id,
             g["code"], r["noticenumber"]),
        )
        if cur.rowcount:
            created.append(eid)
    return created
