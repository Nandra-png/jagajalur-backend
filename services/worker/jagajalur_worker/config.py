"""Configuration for the JagaJalur worker.

Secrets come from the environment only (never from code, never logged).
In fixtures mode no MAGMA credential is required and no network call is made.
"""
from __future__ import annotations

import os
from dataclasses import dataclass


def _int(name: str, default: int) -> int:
    raw = os.environ.get(name, "")
    if not raw.strip():
        return default
    try:
        return int(raw)
    except ValueError as exc:                      # fail loudly, never silently default
        raise SystemExit(f"config: {name} must be an integer, got {raw!r}") from exc


@dataclass(frozen=True)
class Config:
    database_url: str
    mode: str                    # fixtures | live
    demo_mode: bool
    fixtures_dir: str
    magma_base_url: str
    magma_app_id: str
    magma_secret_key: str
    poll_list_sec: int
    poll_var_sec: int
    poll_ven_sec: int
    poll_visual_sec: int
    poll_press_sec: int
    max_per_min: int
    max_per_day: int
    login_min_gap_min: int

    @property
    def is_live(self) -> bool:
        return self.mode == "live"


def load() -> Config:
    database_url = os.environ.get("DATABASE_URL", "").strip()
    if not database_url:
        raise SystemExit("config: DATABASE_URL is required")

    mode = os.environ.get("WORKER_MODE", "fixtures").strip().lower()
    if mode not in ("fixtures", "live"):
        raise SystemExit(f"config: WORKER_MODE must be fixtures or live, got {mode!r}")

    app_id = os.environ.get("MAGMA_APP_ID", "").strip()
    secret = os.environ.get("MAGMA_SECRET_KEY", "").strip()
    if mode == "live" and not (app_id and secret):
        raise SystemExit(
            "config: WORKER_MODE=live requires MAGMA_APP_ID and MAGMA_SECRET_KEY "
            "(put them in .env; never in code)"
        )

    return Config(
        database_url=database_url,
        mode=mode,
        demo_mode=os.environ.get("DEMO_MODE", "0").strip() in ("1", "true", "TRUE"),
        fixtures_dir=os.environ.get("FIXTURES_DIR", "fixtures/magma").strip(),
        magma_base_url=os.environ.get("MAGMA_BASE_URL", "https://vsi.esdm.go.id/data").strip(),
        magma_app_id=app_id,
        magma_secret_key=secret,
        poll_list_sec=_int("WORKER_POLL_LIST_SEC", 120),
        poll_var_sec=_int("WORKER_POLL_VAR_SEC", 600),
        poll_ven_sec=_int("WORKER_POLL_VEN_SEC", 120),
        poll_visual_sec=_int("WORKER_POLL_VISUAL_SEC", 3600),
        poll_press_sec=_int("WORKER_POLL_PRESS_SEC", 3600),
        max_per_min=_int("MAGMA_MAX_PER_MIN", 50),
        max_per_day=_int("MAGMA_MAX_PER_DAY", 4500),
        login_min_gap_min=_int("MAGMA_LOGIN_MIN_GAP_MIN", 61),
    )
