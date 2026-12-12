# MAGMA API usage (what we call, how often, and what it costs)

Source of the facts: the 51-response archive in `fixtures/magma/` (captured 2026-12-10
14:58:57Z–15:00:11Z) and the published documentation.

## Routes, intervals, budget

| Route | Auth | Interval | Calls/day | Stored in |
|---|---|---|---|---|
| `POST /api/login/stakeholder` | app_id + secret_key in query | only when needed, ≤1/hour | 1 (max 24) | `magma_token`, `magma_login` |
| `GET /api/v2/volcano/list` | bearer | 2 min | 720 | `volcano`, `event(volcano_level)` |
| `GET /api/v2/volcano/var` | bearer | 10 min | 144 | `var_report`, `reco_zone`, `reco_zone_part` |
| `GET /api/v2/volcano/ven` | bearer | 2 min | 720 | `ven_event`, `event(ven)` |
| `GET /api/v2/volcano/visual` | bearer | 60 min | 240 (max) | `camera` |
| `GET /api/press-release` | bearer | 60 min | 24 | `source_snapshot` only |
| `GET /api/public/geohazard/my-location` | none | once per gate (P1) | ≈0 | `hazard_lookup` |

Total **1 848 + logins ≈ 1 872/day = 37 %** of the documented 5 000/day quota.
Self-imposed guard: 50/min and 4 500/day (`v_magma_quota`, `MAGMA_MAX_PER_MIN`,
`MAGMA_MAX_PER_DAY`), so the server's 429 is never our stopping mechanism.

Framework limit: **no polling below 3 s** (Peraturan Ketentuan Teknis 3.4). The tightest interval
is 120 s; the Gate Board refreshes at 30 s, which is our own API, not MAGMA.

## Hard rules enforced in code (`jagajalur_worker/magma.py`)

1. Fixed route table `ROUTES`; `get()` refuses any key not in it — there is no code path that
   accepts a free-form URL.
2. Token is stored and reused. Login happens only when there is no valid token **or** the API
   answered 401, and only if the last successful login was ≥ 61 minutes ago (`LoginTooSoon`
   otherwise). The 61 = 60-minute rule + 1-minute safety margin.
3. `httpx`/`httpcore` loggers are raised to WARNING before the first call: the login URL carries
   `app_id` and `secret_key` in its query string and must never reach a log. Login exceptions are
   logged as `login: failed (code)`, never with the URL or the body.
4. `403` → `CredentialDisabled`, the scheduler stops every task (app_id disabled or expired).
5. `429` → sleep `Retry-After` (capped at 300 s), never a tight retry loop.
6. 5xx and network errors → retry 1 s, 4 s, 16 s, then fail loudly.
7. Every call is recorded in `magma_call(route, http_status, called_at)`.
8. `payload_hash` equals the last snapshot → no snapshot, no ingest, no event; `route_check` is
   still updated.

## Real-data quirks we handle (all observed, not assumed)

| Quirk | Observed | Handling |
|---|---|---|
| `volcano/list` is a **bare array** of 69, no envelope | 04_*.json | parse as list |
| `volcano/var` is a bare array of `{gunung_api, laporan_terakhir}` | 08_*.json | one call covers all volcanoes |
| `ven` is paginated, **15 per page**, `meta.last_page` 1 453 | 12_*.json | only page 1 is fetched |
| `visual` paging **starts at 0**, 93 cameras | 20_*.json | `page=0` |
| `press-release` `limit` max **100**, silently capped | 01/02_*.json | never ask for more than 100 |
| `ven|vona/filter` with `end_date` = today → **422** "Date must be before today" | 45/46_*.json | we do not use those routes |
| CAP family → **500** on every route | 41–44_*.json | not used at all |
| `my-location` needs no token; `indga` is an untyped integer | 38_*.json | stored raw, never interpreted |
| Media URLs (`/api/files/…`, `/outpost-hub/…`, `/api/public/data-feed/…`) answer **without** a token | verified 2026-12-10 | we never proxy them; reported privately to the committee |
| Date formats are mixed: ISO-8601 `Z`, `YYYY-MM-DD`, `DD-MM-YYYY`, naive `YYYY-MM-DD HH:MM:SS`; each record carries `Asia/Jakarta|Makassar|Jayapura` | archive | normalised per route in `ingest.py`; the record's own zone is kept |

## Fixtures mode

`WORKER_MODE=fixtures` swaps the client for `FixturesClient`, which returns the archived bytes and
the **original capture time** from `manifest.json`. Consequences, by design:

- `fetched_at` is never `now()`; archived data therefore renders as stale with its real date.
- `jt_mark_level_fresh()` is never called (it would fake freshness).
- No network, no credential required — proven by `tests/test_fixtures_mode.py`.

## Live mode

Implemented and unit-tested against a mocked HTTP layer (`tests/test_magma.py`: 401 triggers
exactly one re-login, a second login inside the window is refused, 403 stops polling, logs never
contain `secret_key`).

Executed once against the real API on 2026-12-12 13:40 UTC: one login, `volcano/list` (HTTP 200,
69 items) and `var` (HTTP 200, 69 reports), 2 of 5 000 daily requests used. The payload was
ingested with its real capture time, so the demo database now holds the 12 Dec reports. That run
exposed and fixed a real defect: the second report for a volcano inserted a new `reco_zone`
before closing the previous one, which the `reco_zone_one_active` index rejects
(`tests/test_ingest_repeat.py`).

Continuous polling is still off: `WORKER_MODE=fixtures` and the credential expires
2026-12-13 00:00 UTC. Live mode is not part of the demo.
