"""Client rules, tested with a mocked HTTP layer and the real database."""
from __future__ import annotations

import logging

import httpx
import psycopg
import pytest

from jagajalur_worker import magma


def cursor_factory(dsn):
    def factory():
        con = psycopg.connect(dsn)
        return _Ctx(con)
    return factory


class _Ctx:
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


@pytest.fixture()
def clean_magma_tables(dsn):
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("DELETE FROM magma_login")
        cur.execute("DELETE FROM magma_token")
        cur.execute("DELETE FROM magma_call")
        con.commit()
    yield
    with psycopg.connect(dsn) as con, con.cursor() as cur:
        cur.execute("DELETE FROM magma_login")
        cur.execute("DELETE FROM magma_token")
        cur.execute("DELETE FROM magma_call")
        con.commit()


def login_response(token="tok-1"):
    # A real MAGMA token lives about a day, so the fixture must not look expired:
    # an already-past expired_at now triggers a pre-emptive re-login by design.
    return httpx.Response(200, json={"token": token, "type": "Bearer",
                                     "days_remaining": 3,
                                     "expired_at": "2099-12-31T23:59:59Z"})


def test_login_stores_token_and_second_login_is_refused(live_cfg, clean_magma_tables):
    calls = {"login": 0}

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.url.path.endswith("/api/login/stakeholder")
        calls["login"] += 1
        return login_response()

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    token = client.login()
    assert token == "tok-1"
    assert calls["login"] == 1

    with psycopg.connect(live_cfg.database_url) as con, con.cursor() as cur:
        cur.execute("SELECT token, valid FROM magma_token")
        assert cur.fetchone() == ("tok-1", True)
        cur.execute("SELECT count(*), bool_and(success) FROM magma_login")
        assert cur.fetchone() == (1, True)

    with pytest.raises(magma.LoginTooSoon):
        client.login()                      # inside the 61-minute window
    assert calls["login"] == 1              # and it did not even hit the network


def test_401_inside_the_hour_does_not_log_in_again(live_cfg, clean_magma_tables):
    """A 401 shortly after a login must not cause a second login (1 login per hour)."""
    calls = {"login": 0, "get": 0}

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/api/login/stakeholder"):
            calls["login"] += 1
            return login_response(f"tok-{calls['login']}")
        calls["get"] += 1
        return httpx.Response(401, json={"message": "Unauthorized"})

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    with pytest.raises(magma.LoginTooSoon):
        client.get("volcano_list", backoff=(0, 0, 0))
    assert calls["login"] == 1


def test_401_after_the_hour_triggers_exactly_one_relogin(live_cfg, clean_magma_tables):
    calls = {"login": 0, "get": 0}

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/api/login/stakeholder"):
            calls["login"] += 1
            return login_response(f"tok-{calls['login']}")
        calls["get"] += 1
        if calls["get"] == 1:
            return httpx.Response(401, json={"message": "Unauthorized"})
        return httpx.Response(200, json=[])

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    client.login()
    with psycopg.connect(live_cfg.database_url) as con, con.cursor() as cur:   # pretend 62 min passed
        cur.execute("UPDATE magma_login SET attempted_at = now() - interval '62 minutes'")
        con.commit()
    resp = client.get("volcano_list", backoff=(0, 0, 0))
    assert resp.status_code == 200
    assert calls == {"login": 2, "get": 2}


def test_concurrent_start_logs_in_once(live_cfg, clean_magma_tables):
    """Five routes starting together with no token: exactly one login."""
    import threading
    import time
    calls = {"login": 0}
    lock = threading.Lock()

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/api/login/stakeholder"):
            with lock:
                calls["login"] += 1
            time.sleep(0.2)
            return login_response()
        return httpx.Response(200, json=[])

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    errors: list[str] = []

    def run(key: str) -> None:
        try:
            client.get(key, backoff=(0, 0, 0))
        except Exception as exc:                # noqa: BLE001
            errors.append(type(exc).__name__)

    threads = [threading.Thread(target=run, args=(k,))
               for k in ("volcano_list", "var", "ven", "visual", "press_release")]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert errors == []
    assert calls["login"] == 1


def test_failed_logins_are_capped(live_cfg, clean_magma_tables):
    calls = {"login": 0}

    def handler(request: httpx.Request) -> httpx.Response:
        calls["login"] += 1
        return httpx.Response(500, json={})

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    for _ in range(5):
        with pytest.raises(RuntimeError):
            client.login()
    with pytest.raises(magma.LoginTooSoon):
        client.login()
    assert calls["login"] == 5


def test_403_stops_polling(live_cfg, clean_magma_tables):
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/api/login/stakeholder"):
            return login_response()
        return httpx.Response(403, json={"message": "Forbidden"})

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    with pytest.raises(magma.CredentialDisabled):
        client.get("volcano_list")


def test_logs_never_contain_the_secret_key(live_cfg, clean_magma_tables, caplog):
    caplog.set_level(logging.DEBUG)

    def handler(request: httpx.Request) -> httpx.Response:
        return login_response()

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    client.login()

    text = "\n".join(r.getMessage() for r in caplog.records)
    assert "secret_key" not in text
    assert live_cfg.magma_secret_key not in text
    assert live_cfg.magma_app_id not in text


def test_route_table_is_fixed(live_cfg, clean_magma_tables):
    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(
                                   lambda r: login_response())))
    with pytest.raises(KeyError):
        client.get("volcano/var")           # free-form paths are refused


def test_expired_token_is_replaced_without_burning_a_401(live_cfg, clean_magma_tables):
    """MAGMA issues tokens with days_remaining 0, so expired_at is checked directly.

    Without this, the first call after expiry spends a 401 and then has to wait out
    the 61-minute gate before it may log in, leaving every route stale for an hour.
    """
    calls = {"login": 0, "get": 0}

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/api/login/stakeholder"):
            calls["login"] += 1
            return httpx.Response(200, json={
                "token": f"tok-{calls['login']}", "type": "Bearer",
                "days_remaining": 0,
                "expired_at": "2020-01-01T00:00:00Z",     # already past
            })
        calls["get"] += 1
        return httpx.Response(200, json=[])

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    client.login()                                   # stores an already-expired token
    assert calls["login"] == 1

    # Pretend an hour passed, so the gate allows a login again.
    with psycopg.connect(live_cfg.database_url) as con, con.cursor() as cur:
        cur.execute("UPDATE magma_login SET attempted_at = now() - interval '62 minutes'")
        con.commit()

    resp = client.get("volcano_list", backoff=(0, 0, 0))
    assert resp.status_code == 200
    # It re-logged in before calling, instead of sending the dead token and eating a 401.
    assert calls["login"] == 2
    assert calls["get"] == 1


def test_expired_token_still_respects_the_hourly_gate(live_cfg, clean_magma_tables):
    """The expiry check must not become a way to log in more than once an hour."""
    calls = {"login": 0}

    def handler(request: httpx.Request) -> httpx.Response:
        calls["login"] += 1
        return httpx.Response(200, json={
            "token": f"tok-{calls['login']}", "type": "Bearer",
            "days_remaining": 0, "expired_at": "2020-01-01T00:00:00Z",
        })

    client = magma.MagmaClient(live_cfg, cursor_factory(live_cfg.database_url),
                               http=httpx.Client(transport=httpx.MockTransport(handler)))
    client.login()
    with pytest.raises(magma.LoginTooSoon):
        client.get("volcano_list", backoff=(0, 0, 0))
    assert calls["login"] == 1
