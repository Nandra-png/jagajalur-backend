"""Shared pytest fixtures. No network: MAGMA is faked with httpx.MockTransport."""
from __future__ import annotations

import os
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[3]          # repo root
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from jagajalur_worker.config import Config          # noqa: E402


@pytest.fixture(scope="session")
def repo_root() -> Path:
    return ROOT


@pytest.fixture(scope="session")
def fixtures_dir(repo_root: Path) -> Path:
    return repo_root / "fixtures" / "magma"


@pytest.fixture(scope="session")
def dsn() -> str:
    url = os.environ.get("DATABASE_URL", "").strip()
    if not url:
        pytest.skip("DATABASE_URL not set; DB-backed tests skipped")
    return url


@pytest.fixture()
def cfg(dsn: str, fixtures_dir: Path) -> Config:
    return Config(
        database_url=dsn,
        mode="fixtures",
        demo_mode=True,
        fixtures_dir=str(fixtures_dir),
        magma_base_url="https://magma.test/data",
        magma_app_id="test-app-id",
        magma_secret_key="test-secret-key",
        poll_list_sec=120,
        poll_var_sec=600,
        poll_ven_sec=120,
        poll_visual_sec=3600,
        poll_press_sec=3600,
        max_per_min=50,
        max_per_day=4500,
        login_min_gap_min=61,
    )


@pytest.fixture()
def live_cfg(cfg: Config) -> Config:
    return Config(**{**cfg.__dict__, "mode": "live"})
