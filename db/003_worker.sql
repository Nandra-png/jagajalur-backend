-- 003_worker.sql — tables owned by the Python worker (B3).
-- Applied after 002_jagajalur.sql. Only the worker reads/writes these tables;
-- the API must never read magma_token (see docs/security.md, 004_roles.sql).
-- Replaces Valkey: token, quota and per-route freshness live in PostgreSQL.

-- ---------------------------------------------------------------------------
-- Single-row token store. `id` is pinned to true so a second row is impossible.
-- expired_at is stored exactly as the API returned it (text, no zone) — the worker
-- never computes expiry from it; it re-logs in only when the API answers 401.
-- ---------------------------------------------------------------------------
CREATE TABLE magma_token (
  id          boolean     PRIMARY KEY DEFAULT true CHECK (id),
  token       text        NOT NULL,
  expired_at  text        NOT NULL,
  days_remaining integer,
  obtained_at timestamptz NOT NULL DEFAULT now(),
  valid       boolean     NOT NULL DEFAULT true
);

-- ---------------------------------------------------------------------------
-- Every login attempt, successful or not. Used to enforce the 1-login-per-hour
-- rule (61-minute gate) and to prove in tests that only one login happened.
-- ---------------------------------------------------------------------------
CREATE TABLE magma_login (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  attempted_at timestamptz NOT NULL DEFAULT now(),
  success     boolean     NOT NULL,
  http_status smallint,
  note        text
);
CREATE INDEX magma_login_time ON magma_login (attempted_at DESC);
CREATE INDEX magma_login_success_time ON magma_login (attempted_at DESC) WHERE success;

-- ---------------------------------------------------------------------------
-- One row per MAGMA request, for the quota guard (self-limit 50/min, 4500/day).
-- ---------------------------------------------------------------------------
CREATE TABLE magma_call (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  route       text        NOT NULL,
  http_status smallint,
  called_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX magma_call_time ON magma_call (called_at DESC);
CREATE INDEX magma_call_route_time ON magma_call (route, called_at DESC);

-- ---------------------------------------------------------------------------
-- Last successful poll per route. Updated on EVERY successful poll, including
-- polls whose payload hash did not change — otherwise unchanged data would be
-- rendered stale (teknis, volcano/list "Diolah").
-- ---------------------------------------------------------------------------
CREATE TABLE route_check (
  route       text        PRIMARY KEY,
  last_ok_at  timestamptz,
  last_status smallint,
  last_hash   char(64),
  updated_at  timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- Quota view. Day boundary is 00:00 UTC (07:00 WIB), as documented by the API.
-- ---------------------------------------------------------------------------
CREATE VIEW v_magma_quota AS
SELECT
  count(*) FILTER (WHERE called_at >  now() - interval '1 minute') AS last_minute,
  count(*) FILTER (WHERE called_at >= date_trunc('day', timezone('UTC', now())) AT TIME ZONE 'UTC')
                                                                    AS today_utc
FROM magma_call;

-- ---------------------------------------------------------------------------
-- Extend staleness of the latest volcano_level event per volcano.
-- Called ONLY in live mode after a successful volcano/list poll; must never run
-- in fixtures mode (archived data would be stamped fresh).
-- ---------------------------------------------------------------------------
CREATE FUNCTION jt_mark_level_fresh(p_minutes integer DEFAULT 6)
RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  IF p_minutes IS NULL OR p_minutes <= 0 THEN
    RAISE EXCEPTION 'jt_mark_level_fresh: p_minutes must be > 0 (got %)', p_minutes
      USING ERRCODE = 'check_violation';
  END IF;

  WITH latest AS (
    SELECT DISTINCT ON (volcano_code) id
    FROM event
    WHERE kind = 'volcano_level' AND NOT simulated AND volcano_code IS NOT NULL
    ORDER BY volcano_code, fetched_at DESC
  )
  UPDATE event e
     SET stale_after = now() + make_interval(mins => p_minutes)
    FROM latest l
   WHERE e.id = l.id;

  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

COMMENT ON FUNCTION jt_mark_level_fresh(integer) IS
  'Live mode only: extends stale_after of the latest volcano_level event per volcano. Never call in fixtures mode.';
