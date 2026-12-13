"""Compare the level in v_volcano_status with the level in the payload.

Mismatches are written to consistency_check and reported by ops/health; callers use
them to hold notifications for that volcano.
"""
from __future__ import annotations


def check_levels(cur, items: list, snapshot_id: int) -> list[dict]:
    mismatches: list[dict] = []
    for v in items:
        code = v["ga_code"]
        source = int(v["ga_status"])
        cur.execute("SELECT level FROM v_volcano_status WHERE code = %s", (code,))
        row = cur.fetchone()
        shown = int(row[0]) if row else None
        ok = shown == source
        cur.execute(
            """INSERT INTO consistency_check(volcano_code, shown_level, source_level, snapshot_id, ok)
               VALUES (%s,%s,%s,%s,%s)""",
            (code, shown, source, snapshot_id, ok),
        )
        if not ok:
            mismatches.append({"volcano": code, "shown": shown, "source": source})
    return mismatches


def held_volcanoes(cur) -> set[str]:
    """Volcanoes whose latest consistency check failed: their notifications are held."""
    cur.execute(
        """SELECT volcano_code FROM (
             SELECT DISTINCT ON (volcano_code) volcano_code, ok
               FROM consistency_check ORDER BY volcano_code, checked_at DESC, id DESC) x
            WHERE NOT ok"""
    )
    return {r[0] for r in cur.fetchall()}
