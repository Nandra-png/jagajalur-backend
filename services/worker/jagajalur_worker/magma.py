"""MAGMA API client.

Only this module may call MAGMA. Fixed route table, reused token, one login per
hour, Retry-After on 429, polling stops on 403, local quota check before each call.
Synchronous because the scheduler already calls it from a worker thread. In
fixtures mode no HTTP client is constructed.
"""
from __future__ import annotations

import hashlib
import json
import logging
import threading
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx

from .config import Config

log = logging.getLogger("jagajalur.magma")

# One lock per process. The scheduler polls five routes from worker threads; without
# this lock, five threads that find no token at start-up would all log in at once
# (five logins in a second, against the rule of one login per hour).
_LOGIN_LOCK = threading.Lock()

ROUTES = {
    "volcano_list": "/api/v2/volcano/list",
    "var": "/api/v2/volcano/var",
    "ven": "/api/v2/volcano/ven",
    "visual": "/api/v2/volcano/visual",
    "press_release": "/api/v2/press-release",
    "my_location": "/api/public/geohazard/my-location",
}

FIXTURE_FILES = {
    "volcano_list": "04_daftar-gunung-api-aktif.json",
    "var": "08_daftar-laporan.json",
    "ven": "12_daftar-kejadian-letusan.json",
    "visual": "20_visual-monitoring.json",
    "press_release": "01_daftar-laporan-khusus.json",
    "my_location": "38_geohazard-location-awareness.json",
}


class CredentialDisabled(RuntimeError):
    """403 from MAGMA: the app_id is disabled or past expired_at. Stop polling."""


class LoginTooSoon(RuntimeError):
    """A login was attempted less than 61 minutes after the last successful one."""


class QuotaExceeded(RuntimeError):
    """Local guard: the self-imposed 50/min or 4 500/day limit is reached."""


class Response:
    __slots__ = ("route", "status_code", "content", "fetched_at")

    def __init__(self, route: str, status_code: int, content: bytes, fetched_at: datetime):
        self.route = route
        self.status_code = status_code
        self.content = content
        self.fetched_at = fetched_at

    def json(self):
        return json.loads(self.content)

    @property
    def sha256(self) -> str:
        return hashlib.sha256(self.content).hexdigest()


def silence_http_loggers() -> None:
    """Must run before the first request: httpx logs full URLs at INFO."""
    logging.getLogger("httpx").setLevel(logging.WARNING)
    logging.getLogger("httpcore").setLevel(logging.WARNING)


class FixturesClient:
    """Reads archived responses. Original capture time from the manifest, never now()."""

    def __init__(self, fixtures_dir: str | Path):
        root = Path(fixtures_dir)
        if not root.exists():
            raise SystemExit(f"fixtures: {root} does not exist")
        self.root = root
        self.manifest = {
            Path(e["file"]).name: e
            for e in json.loads((root / "manifest.json").read_text())["endpoints"]
        }

    def get(self, route_key: str) -> Response:
        name = FIXTURE_FILES.get(route_key)
        if name is None:
            raise KeyError(f"fixtures: route {route_key} has no archived response")
        entry = self.manifest[name]
        fetched = datetime.strptime(entry["fetched_at_utc"], "%Y-%m-%dT%H:%M:%SZ") \
            .replace(tzinfo=timezone.utc)
        body = (self.root / "raw" / name).read_bytes()
        return Response(route_key, int(entry["status"]), body, fetched)


class MagmaClient:
    """Live client. Constructed only when WORKER_MODE=live."""

    def __init__(self, cfg: Config, cur_factory, http: httpx.Client | None = None):
        self.cfg = cfg
        self._cur = cur_factory
        self.http = http or httpx.Client(timeout=15.0)
        silence_http_loggers()

    # ---------------------------------------------------------------- internals
    def _quota(self, cur) -> tuple[int, int]:
        cur.execute("SELECT last_minute, today_utc FROM v_magma_quota")
        row = cur.fetchone()
        return (int(row[0]), int(row[1])) if row else (0, 0)

    def _last_login(self, cur) -> datetime | None:
        cur.execute(
            "SELECT attempted_at FROM magma_login WHERE success ORDER BY attempted_at DESC LIMIT 1"
        )
        row = cur.fetchone()
        return row[0] if row else None

    # ------------------------------------------------------------------- token
    def login(self, now: datetime | None = None, force: bool = False) -> str:
        """Log in once. `force` is for tests only: production code never bypasses the
        61-minute gate, including after a 401."""
        now = now or datetime.now(timezone.utc)
        with self._cur() as cur:
            if not force:
                # failed attempts also count (the archive README allows at most 10 failed
                # logins per hour); stop well before that
                cur.execute("""SELECT count(*) FROM magma_login
                                WHERE NOT success AND attempted_at > now() - interval '60 minutes'""")
                failed = int(cur.fetchone()[0])
                if failed >= 5:
                    raise LoginTooSoon(f"{failed} failed login attempts in the last hour")
                last = self._last_login(cur)
                if last is not None:
                    gap = now - last
                    if gap < timedelta(minutes=self.cfg.login_min_gap_min):
                        raise LoginTooSoon(
                            f"last successful login {gap.total_seconds() / 60:.0f} min ago "
                            f"(minimum {self.cfg.login_min_gap_min})"
                        )

            params = {"app_id": self.cfg.magma_app_id, "secret_key": self.cfg.magma_secret_key}
            try:
                resp = self.http.post(
                    f"{self.cfg.magma_base_url}/api/login/stakeholder", params=params
                )
            except Exception as exc:      # never log the exception text: it may hold the URL
                with self._cur() as cur2:
                    cur2.execute(
                        "INSERT INTO magma_login(success, http_status, note) VALUES (false,%s,%s)",
                        (None, f"network: {type(exc).__name__}"),
                    )
                log.warning("login: failed (network %s)", type(exc).__name__)
                raise

            ok = resp.status_code == 200
            with self._cur() as cur3:
                cur3.execute(
                    "INSERT INTO magma_login(success, http_status, note) VALUES (%s,%s,%s)",
                    (ok, resp.status_code, "ok" if ok else "rejected"),
                )
            if ok:
                data = resp.json()
                with self._cur() as cur4:
                    cur4.execute(
                        """INSERT INTO magma_token(id, token, expired_at, days_remaining,
                                                   obtained_at, valid)
                           VALUES (true,%s,%s,%s,now(),true)
                           ON CONFLICT (id) DO UPDATE
                             SET token=EXCLUDED.token, expired_at=EXCLUDED.expired_at,
                                 days_remaining=EXCLUDED.days_remaining,
                                 obtained_at=now(), valid=true""",
                        (data["token"], data["expired_at"], data.get("days_remaining")),
                    )
                log.info("login: ok")
                return data["token"]
            if resp.status_code == 403:
                log.warning("login: failed (403, credential disabled or expired)")
                raise CredentialDisabled("app_id disabled or expired")
            log.warning("login: failed (%s)", resp.status_code)
            raise RuntimeError(f"login rejected with HTTP {resp.status_code}")

    def _stored_token(self) -> str | None:
        with self._cur() as cur:
            cur.execute("SELECT token FROM magma_token WHERE id AND valid")
            row = cur.fetchone()
        return row[0] if row else None

    def _token(self) -> str:
        tok = self._stored_token()
        if tok and not self._token_expired(tok):
            return tok
        with _LOGIN_LOCK:                       # only one thread may log in
            tok = self._stored_token()           # another thread may have just done it
            if tok and not self._token_expired(tok):
                return tok
            return self.login()

    def _token_expired(self, tok: str) -> bool:
        """True when the stored token's own expired_at has passed.

        MAGMA issues short-lived tokens (days_remaining can be 0), so a token that
        was fine an hour ago can be dead now. Treating expired_at as advisory means
        the first call after midnight burns a 401 and then waits out the 61-minute
        gate before it can log in again. Checking the stored expiry turns that into
        an immediate, allowed login.
        """
        with self._cur() as cur:
            cur.execute("SELECT expired_at FROM magma_token WHERE id AND token = %s", (tok,))
            row = cur.fetchone()
        if not row or not row[0]:
            return False
        try:
            expiry = datetime.fromisoformat(str(row[0]).replace("Z", "+00:00"))
        except ValueError:
            return False                        # unparsable: let the API decide
        if expiry.tzinfo is None:
            expiry = expiry.replace(tzinfo=timezone.utc)
        return expiry <= datetime.now(timezone.utc)

    # -------------------------------------------------------------------- call
    def get(self, route_key: str, backoff: tuple[int, ...] = (1, 4, 16)) -> Response:
        if route_key not in ROUTES:
            raise KeyError(f"route {route_key!r} is not in the fixed table")
        path = ROUTES[route_key]

        for attempt in range(len(backoff) + 1):
            token = self._token()
            with self._cur() as cur:
                per_min, per_day = self._quota(cur)
                if per_min >= self.cfg.max_per_min or per_day >= self.cfg.max_per_day:
                    raise QuotaExceeded(f"quota guard: {per_min}/min, {per_day}/day")

            try:
                resp = self.http.get(
                    f"{self.cfg.magma_base_url}{path}",
                    headers={"Authorization": f"Bearer {token}",
                             "User-Agent": "jagajalur-worker/0.1"},
                )
            except Exception as exc:
                with self._cur() as cur:
                    cur.execute("INSERT INTO magma_call(route, http_status) VALUES (%s,%s)",
                                (path, None))
                if attempt >= len(backoff):
                    log.warning("call %s: network error %s", path, type(exc).__name__)
                    raise
                time.sleep(backoff[attempt])
                continue

            with self._cur() as cur:
                cur.execute("INSERT INTO magma_call(route, http_status) VALUES (%s,%s)",
                            (path, resp.status_code))

            if resp.status_code == 401:
                # 401 is the only signal to re-login, but the one-login-per-hour rule
                # still applies: inside 61 minutes this raises LoginTooSoon and the
                # route waits for its next turn instead of logging in again.
                with self._cur() as cur:
                    cur.execute("UPDATE magma_token SET valid = false WHERE id AND token = %s",
                                (token,))
                continue
            if resp.status_code == 403:
                raise CredentialDisabled(f"403 on {path}: stop polling")
            if resp.status_code == 429:
                try:
                    wait = int(resp.headers.get("retry-after", "60"))
                except ValueError:                  # HTTP-date form or garbage
                    wait = 60
                log.warning("call %s: 429, sleeping %ss", path, wait)
                time.sleep(min(wait, 300))
                continue
            if resp.status_code >= 500 and attempt < len(backoff):
                time.sleep(backoff[attempt])
                continue
            if resp.status_code != 200:
                raise RuntimeError(f"{path} answered HTTP {resp.status_code}")

            return Response(route_key, resp.status_code, resp.content,
                            datetime.now(timezone.utc))

        raise RuntimeError(f"{path}: retries exhausted")
