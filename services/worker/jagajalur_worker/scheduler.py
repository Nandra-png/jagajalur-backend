"""Poll scheduler.

One asyncio task per route. Every successful poll updates route_check; ingest runs
only when the payload hash differs from the last snapshot. In live mode volcano/list
also calls jt_mark_level_fresh(6); fixtures mode skips it so archived data keeps its
real age.
"""
from __future__ import annotations

import asyncio
import hashlib
import logging
from datetime import datetime, timezone

import psycopg

from . import alerts, config, consistency, events, ingest
from .magma import CredentialDisabled, FixturesClient, MagmaClient, silence_http_loggers

log = logging.getLogger("jagajalur.scheduler")

def _hash(content: bytes) -> str:
    return hashlib.sha256(content).hexdigest()


class Scheduler:
    def __init__(self, cfg: config.Config):
        self.cfg = cfg
        self.stopping = asyncio.Event()
        silence_http_loggers()
        self.client = (FixturesClient(cfg.fixtures_dir) if not cfg.is_live
                       else MagmaClient(cfg, self._cursor))
        self.intervals = {
            "volcano_list": cfg.poll_list_sec,
            "var": cfg.poll_var_sec,
            "ven": cfg.poll_ven_sec,
            "visual": cfg.poll_visual_sec,
            "press_release": cfg.poll_press_sec,
        }

    def _cursor(self):
        con = psycopg.connect(self.cfg.database_url)
        return _CursorCtx(con)

    # ------------------------------------------------------------------ poll
    def poll_once(self, route_key: str) -> dict:
        resp = self.client.get(route_key)
        route = {
            "volcano_list": "/api/v2/volcano/list",
            "var": "/api/v2/volcano/var",
            "ven": "/api/v2/volcano/ven",
            "visual": "/api/v2/volcano/visual",
            "press_release": "/api/v2/press-release",
            "my_location": "/api/public/geohazard/my-location",
        }[route_key]
        digest = _hash(resp.content)
        fetched = resp.fetched_at
        out: dict = {"route": route, "changed": False}

        with self._cursor() as cur:
            cur.execute("SELECT last_hash FROM route_check WHERE route = %s", (route,))
            row = cur.fetchone()
            unchanged = row is not None and row[0] == digest

            ingest.touch_route(cur, route, resp.status_code, digest, fetched)

            if unchanged:
                out["skipped"] = "identical payload"
            else:
                snap = ingest.snapshot(cur, route, fetched, resp.status_code, resp.content)
                data = resp.json()
                if route_key == "volcano_list":
                    # detect BEFORE ingest: ingest writes the incoming level as the latest
                    # volcano_level event, after which there is nothing left to compare
                    created = events.detect_level_changes(cur, data, fetched, snap)
                    ingest.ingest_volcano_list(cur, data, fetched, snap)
                    mismatch = consistency.check_levels(cur, data, snap)
                    held = {m["volcano"] for m in mismatch}
                    if mismatch:
                        log.warning("consistency mismatch, notifications held: %s", mismatch)
                    for eid in created:
                        cur.execute("SELECT volcano_code, level_from, level_to FROM event WHERE id=%s",
                                    (eid,))
                        code, lv_from, lv_to = cur.fetchone()
                        if code in held:
                            continue
                        rose = lv_from is not None and lv_to is not None and lv_to > lv_from
                        alerts.build_alerts(cur, eid, level_rose=rose,
                                            text=("Status gunung naik." if rose
                                                  else "Status gunung berubah."))
                    out.update(changed=True, events=created, mismatches=len(mismatch))
                elif route_key == "var":
                    pending = events.pending_reco_changes(cur, data)    # before ingest
                    ingest.ingest_var(cur, data, fetched, snap)
                    created = events.record_reco_changes(cur, pending, fetched, snap)
                    held = consistency.held_volcanoes(cur)
                    for eid in created:
                        if eid.split(":")[1] in held:
                            continue
                        alerts.build_alerts(cur, eid, level_rose=False,
                                            text="Rekomendasi PVMBG berubah.")
                    out.update(changed=True, events=created)
                elif route_key == "ven":
                    out.update(changed=True, **ingest.ingest_ven(cur, data, fetched, snap))
                elif route_key == "visual":
                    out.update(changed=True, **ingest.ingest_camera(cur, data, fetched))

            # live only: extend status freshness after a successful volcano/list
            if route_key == "volcano_list" and self.cfg.is_live:
                cur.execute("SELECT jt_mark_level_fresh(6) AS n")
                out["marked_fresh"] = cur.fetchone()[0]
            return out

    # ------------------------------------------------------------------ loop
    async def _run_route(self, route_key: str) -> None:
        interval = self.intervals[route_key]
        while not self.stopping.is_set():
            try:
                result = await asyncio.to_thread(self.poll_once, route_key)
                log.info("poll %s: %s", route_key, result)
            except CredentialDisabled as exc:
                log.error("polling stopped: %s", exc)
                self.stopping.set()
                return
            except Exception as exc:                      # keep the loop alive, log loudly
                log.warning("poll %s failed: %s: %s", route_key, type(exc).__name__, exc)
            try:
                await asyncio.wait_for(self.stopping.wait(), timeout=interval)
            except asyncio.TimeoutError:
                continue

    async def run(self) -> None:
        mode = "LIVE" if self.cfg.is_live else "fixtures"
        log.info("worker started in %s mode", mode)
        if not self.cfg.is_live:
            log.info("fixtures dir: %s", self.cfg.fixtures_dir)
        tasks = [asyncio.create_task(self._run_route(k), name=k) for k in self.intervals]
        await self.stopping.wait()
        for t in tasks:
            t.cancel()
        log.info("worker stopped")


class _CursorCtx:
    """Tiny context manager giving `with scheduler._cursor() as cur:` and committing."""

    def __init__(self, con):
        self.con = con
        self.cur = con.cursor()

    def __enter__(self):
        return self.cur

    def __exit__(self, exc_type, exc, tb):
        if exc_type is None:
            self.con.commit()
        else:
            self.con.rollback()
        self.cur.close()
        self.con.close()
        return False


def main() -> int:
    cfg = config.load()
    import os
    logging.basicConfig(
        level=os.environ.get("LOG_LEVEL", "info").upper(),
        format="%(asctime)s %(levelname)s %(name)s %(message)s",
    )
    sched = Scheduler(cfg)
    try:
        asyncio.run(sched.run())
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
