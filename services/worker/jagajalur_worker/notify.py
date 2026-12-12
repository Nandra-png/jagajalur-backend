"""Delivery sender (P1). Real gateways are optional; without them the send is
marked as simulated so the state machine stays honest and ack still works.

  python -m jagajalur_worker.notify            # drain the queue once

The transition queued -> sending -> sent is enforced by the database trigger
`delivery_transition_trg`, so this module cannot invent a status.
"""
from __future__ import annotations

import os
import sys
import urllib.request

import psycopg

from . import config


def drain(cfg: config.Config, limit: int = 50) -> dict:
    ntfy_url = os.environ.get("NTFY_URL", "").strip()
    ntfy_topic = os.environ.get("NTFY_TOPIC", "").strip()
    sent = simulated = failed = 0

    with psycopg.connect(cfg.database_url) as con, con.cursor() as cur:
        cur.execute(
            """SELECT id, body_rendered FROM delivery
                WHERE status = 'queued'
                ORDER BY created_at
                FOR UPDATE SKIP LOCKED LIMIT %s""",
            (limit,),
        )
        rows = cur.fetchall()
        for delivery_id, body in rows:
            cur.execute("UPDATE delivery SET status='sending' WHERE id=%s", (delivery_id,))

            if ntfy_url and ntfy_topic:
                try:
                    req = urllib.request.Request(
                        f"{ntfy_url.rstrip('/')}/{ntfy_topic}",
                        data=body.encode("utf-8"),
                        headers={"Title": "JagaJalur", "Priority": "high"},
                        method="POST",
                    )
                    with urllib.request.urlopen(req, timeout=10) as resp:
                        ok = 200 <= resp.status < 300
                    if ok:
                        cur.execute(
                            """UPDATE delivery SET status='sent', sent_at=now(),
                                       provider_msg_id='ntfy' WHERE id=%s""",
                            (delivery_id,),
                        )
                        sent += 1
                    else:
                        raise RuntimeError(f"ntfy answered {resp.status}")
                except Exception as exc:                 # network failure: back to queue
                    cur.execute(
                        """UPDATE delivery SET status='queued', error=%s,
                                   next_try_at = now() + interval '1 minute' WHERE id=%s""",
                        (str(exc)[:300], delivery_id),
                    )
                    failed += 1
            else:
                # no gateway configured: record a simulated send, clearly labelled
                cur.execute(
                    """UPDATE delivery SET status='sent', sent_at=now(),
                               provider_msg_id='simulated' WHERE id=%s""",
                    (delivery_id,),
                )
                simulated += 1
        con.commit()

    return {"queued_seen": len(rows), "sent": sent, "simulated": simulated, "failed": failed}


def main() -> int:
    cfg = config.load()
    if cfg.is_live:
        print("notify: refusing to run with WORKER_MODE=live without a reviewed gateway "
              "(see docs/security.md); run in fixtures/demo mode", file=sys.stderr)
        return 2
    print("notify:", drain(cfg))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
