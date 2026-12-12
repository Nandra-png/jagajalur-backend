"""Event detection: volcano_level, volcano_reco_changed, ven.

Event ids are stable (`type:gunung:kunci`) so a re-poll can never duplicate one.
The first poll after start is a baseline: it never creates an event.
"""
from __future__ import annotations

import hashlib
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


def pending_reco_changes(cur, items: list) -> list[tuple[str, str]]:
    """Call BEFORE ingest_var. Returns (volcano_code, noticenumber) for every new report
    whose recommendation text differs from the active zone. After ingest the new report
    is already the active zone, so the comparison can only be made beforehand."""
    pending: list[tuple[str, str]] = []
    for x in items:
        g, r = x["gunung_api"], x["laporan_terakhir"]
        cur.execute(
            """SELECT r.reco_hash
                 FROM reco_zone z JOIN var_report r ON r.id = z.var_report_id
                WHERE z.volcano_code = %s AND z.valid_to IS NULL""",
            (g["code"],),
        )
        row = cur.fetchone()
        if row is None:
            continue                       # baseline: no zone yet, nothing to compare
        cur.execute(
            "SELECT 1 FROM var_report WHERE volcano_code=%s AND noticenumber=%s",
            (g["code"], r["noticenumber"]),
        )
        if cur.fetchone():
            continue                       # this report was ingested earlier
        incoming = hashlib.sha256((r.get("rekomendasi") or "").encode()).hexdigest()
        if incoming != row[0]:
            pending.append((g["code"], r["noticenumber"]))
    return pending


def record_reco_changes(cur, pending: list[tuple[str, str]], fetched_at: datetime,
                        snap_id: int) -> list[str]:
    """Call AFTER ingest_var with the result of pending_reco_changes()."""
    created: list[str] = []
    for code, nn in pending:
        eid = f"volcano_reco_changed:{code}:{nn}"
        cur.execute(
            """INSERT INTO event(id, kind, subject, volcano_code, var_report_id,
                                 fetched_at, stale_after, raw_snapshot_id)
               SELECT %s,'volcano_reco_changed',%s,%s,vr.id,%s,%s,%s
                 FROM var_report vr WHERE vr.volcano_code=%s AND vr.noticenumber=%s
               ON CONFLICT (id) DO NOTHING""",
            (eid, code, code, fetched_at,
             fetched_at + timedelta(minutes=STALE["var"]), snap_id, code, nn),
        )
        if cur.rowcount:
            created.append(eid)
    return created


def detect_reco_changes(cur, items: list, fetched_at: datetime, snap_id: int) -> list[str]:
    """Compatibility wrapper. Correct only when called before ingest_var; the scheduler
    uses pending_reco_changes() + record_reco_changes() around the ingest."""
    return record_reco_changes(cur, pending_reco_changes(cur, items), fetched_at, snap_id)
