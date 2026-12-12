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
    return httpx.Response(200, json={"token": token, "type": "Bearer",
                                     "days_remaining": 3,
                                     "expired_at": "2026-12-13 00:00:00"})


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


def test_401_triggers_exactly_one_relogin(live_cfg, clean_magma_tables):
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
    resp = client.get("volcano_list")
    assert resp.status_code == 200
    assert calls == {"login": 2, "get": 2}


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
