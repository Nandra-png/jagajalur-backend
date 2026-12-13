"""Alert matrix: who gets told, and what gets queued.

impacted = the level rose, or the opened trail segment (up to the decision boundary)
now cuts the new zone. impacted -> darurat: org alert, org SMS contacts, and every
active trip that has a phone. Otherwise -> penting for the manager only.
Messages carry source, data time and the "bukan kanal peringatan resmi" line.
"""
from __future__ import annotations

ATTRIBUTION = "Sumber: MAGMA Indonesia, PVMBG · JagaJalur bukan kanal peringatan resmi PVMBG"


def _impacted(cur, gate_id: int, level_rose: bool) -> bool:
    """True when the level rose, or when the part of the trail that is open under the
    gate's latest decision now lies (partly) inside the active zone.

    buka_penuh -> the whole current trail is open: any cut counts.
    buka_sampai -> only cuts starting at or before the boundary point count.
    tutup / no decision -> nobody is on the trail by this gate's decision.
    """
    if level_rose:
        return True
    cur.execute(
        """SELECT gc.decision, p.km, p.trail_id
             FROM gate_check gc LEFT JOIN trail_poi p ON p.id = gc.open_until_poi_id
            WHERE gc.gate_id = %s ORDER BY gc.checked_at DESC LIMIT 1""",
        (gate_id,),
    )
    row = cur.fetchone()
    if row is None or row[0] == "tutup":
        return False
    decision, boundary_km, boundary_trail = row
    if decision == "buka_sampai":
        cur.execute("SELECT 1 FROM jt_trail_check(%s) c WHERE c.from_km <= %s LIMIT 1",
                    (boundary_trail, boundary_km))
    else:                                               # buka_penuh
        cur.execute(
            """SELECT 1 FROM jt_trail_check(
                   (SELECT id FROM trail WHERE gate_id = %s ORDER BY id DESC LIMIT 1)) LIMIT 1""",
            (gate_id,),
        )
    return cur.fetchone() is not None


def build_alerts(cur, event_id: str, *, level_rose: bool, text: str) -> list[int]:
    """Create alert rows for every gate on the event's volcano. Returns alert ids."""
    cur.execute(
        """SELECT e.volcano_code, e.simulated FROM event e WHERE e.id = %s""", (event_id,)
    )
    ev = cur.fetchone()
    if ev is None:
        return []
    volcano_code, simulated = ev[0], ev[1]

    cur.execute("SELECT id, org_id FROM gate WHERE volcano_code = %s", (volcano_code,))
    gates = cur.fetchall()

    alert_ids: list[int] = []
    for gate_id, org_id in gates:
        impacted = _impacted(cur, int(gate_id), level_rose)
        severity = "darurat" if impacted else "penting"
        body = {
            "teks": text,
            "atribusi": ATTRIBUTION,
            "simulasi": bool(simulated),
            "terdampak": impacted,
        }
        cur.execute(
            """INSERT INTO alert(event_id, rule_id, audience, severity, template_id, body)
               VALUES (%s,%s,'pengelola',%s,%s,%s) RETURNING id""",
            (event_id, "R-JALUR-1" if impacted else "R-INFO-1", severity,
             "jalur_reco_changed" if impacted else "info",
             __import__("json").dumps(body, ensure_ascii=False)),
        )
        alert_id = cur.fetchone()[0]
        alert_ids.append(int(alert_id))

        cur.execute(
            """INSERT INTO delivery(alert_id, sms_contact_id, channel, body_rendered, ack_code)
               SELECT %s, sc.id, 'sms', %s, jt_code(10)
                 FROM sms_contact sc WHERE sc.org_id = %s
               ON CONFLICT DO NOTHING""",
            (alert_id, text + " · " + ATTRIBUTION, org_id),
        )

        if impacted:
            cur.execute(
                """INSERT INTO delivery(alert_id, trip_id, channel, body_rendered, ack_code)
                   SELECT %s, t.id, 'sms', %s, jt_code(10)
                     FROM v_trip_active t
                    WHERE t.gate_id = %s AND t.leader_phone_enc IS NOT NULL
                   ON CONFLICT DO NOTHING""",
                (alert_id, text + " · " + ATTRIBUTION, gate_id),
            )
    return alert_ids
