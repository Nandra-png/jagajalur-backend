# Setup & running — JagaJalur backend

From a fresh clone to a running API and worker, on macOS, Linux or Windows.
Written for two readers at once: a person following steps, and an AI agent that
needs to know what is safe to run, what is destructive, and how to check itself.

Everything stays on `127.0.0.1`. Nothing here talks to the internet except the
optional live MAGMA probe.

---

## 0. What this repository is

Two services share one PostgreSQL database:

| Service | Language | Port | Job |
|---|---|---|---|
| `services/api` | Node 24 + Fastify + TypeScript | `127.0.0.1:4000` | HTTP API the frontend calls |
| `services/worker` | Python 3.12 | none | polls MAGMA, parses, writes alerts |
| PostgreSQL 18 + PostGIS 3 | — | `127.0.0.1:5432` | the only state |

The worker is the **only** process that talks to MAGMA. The API only reads the
database. The frontend never calls MAGMA.

---

## 1. Prerequisites

| Tool | Version | Why |
|---|---|---|
| Node.js | 24.x | runs the API (`npx tsx`) |
| Python | 3.12.x | runs the worker |
| PostgreSQL | 18.x | database |
| PostGIS | 3.x | geometry columns and `ST_*` functions |
| gitleaks | any recent | secret scan in `check-all.sh` |
| openssl | any | `gen-env.sh` generates secrets |

### macOS (Homebrew)

```bash
brew install node@24 python@3.12 postgresql@18 postgis gitleaks
brew services start postgresql@18
```

`node@24` and `postgresql@18` are keg-only. The scripts find them automatically;
no `export PATH` needed. If you want them in your shell anyway:

```bash
export PATH="/opt/homebrew/opt/node@24/bin:/opt/homebrew/opt/postgresql@18/bin:$PATH"
```

### Linux (Debian/Ubuntu)

```bash
sudo apt install postgresql-18 postgresql-18-postgis-3
sudo apt install python3.12 python3.12-venv openssl
# Node 24: https://nodejs.org or nvm
sudo systemctl start postgresql
```

PostGIS must match the server major version. `postgresql-18-postgis-3` is the
pair for PostgreSQL 18; a mismatch fails at `CREATE EXTENSION postgis`.

### Windows

Two options, in order of reliability:

1. **WSL2 (recommended).** Install Ubuntu in WSL, then follow the Linux steps.
   The scripts are bash; running them inside WSL is the same as running them on
   Linux. PostgreSQL stays inside WSL and is reachable at `127.0.0.1:5432`.
2. **Git Bash.** Node, Python and PostgreSQL install natively; run the scripts
   from Git Bash. `scripts/_platform.sh` resolves `psql`, `node` and `python3.12`
   from `PATH` when the Homebrew keg is absent, so no path editing is needed.

On Windows the database must be created by the `postgres` superuser. `db-setup.sh`
does that, but the PostGIS extension needs superuser rights — if `CREATE EXTENSION
postgis` fails, run it once by hand as `postgres`.

### Check before moving on

```bash
node -v          # v24.x
python3.12 -V    # Python 3.12.x
psql --version   # 18.x
```

An AI agent should run exactly these three and stop if any is missing, rather
than trying to install system packages on its own.

---

## 2. Install the project dependencies (once per clone)

```bash
python3.12 -m venv .venv
.venv/bin/pip install -r services/worker/requirements-dev.txt   # Windows: .venv/Scripts/pip
(cd services/api && npm ci)
.venv/bin/pre-commit install                                     # gitleaks hook
```

Why each line:

- `.venv` holds psycopg, httpx, pytest. `db-reset.sh` and `dev-backend.sh` refuse
  to run without it.
- `npm ci` installs the API's locked dependencies. Without `node_modules`,
  `npx tsx src/server.ts` fails at once.
- `pre-commit install` wires the gitleaks hook so a credential cannot be
  committed by accident. Skip it only if `gitleaks` is not installed.

---

## 3. Secrets

```bash
bash scripts/gen-env.sh
```

Creates `.env` (mode 600) from `.env.example` with **random** values for
`DB_PASSWORD`, `SESSION_SECRET`, `PHONE_ENC_KEY`, `PHONE_HMAC_KEY`. It refuses to
overwrite an existing `.env`; delete it yourself if you want new secrets.

| Variable | Needed | Meaning |
|---|---|---|
| `DATABASE_URL` | always | `postgresql://jagajalur:<pw>@127.0.0.1:5432/jagajalur` |
| `DB_PASSWORD` | always | the password inside `DATABASE_URL` |
| `SESSION_SECRET` | always | signs the session cookie (≥ 32 chars) |
| `PHONE_ENC_KEY` | always | AES-256-GCM for leader phone numbers (32 bytes base64) |
| `PHONE_HMAC_KEY` | always | HMAC fingerprint for the same numbers (32 bytes base64) |
| `WORKER_MODE` | optional | `fixtures` (default) or `live` |
| `MAGMA_APP_ID`, `MAGMA_SECRET_KEY` | live only | contest credentials |
| `DEMO_MODE` | optional | `1` enables the simulation CLI |
| `APP_TIMEZONE` | optional | database day boundary, default `Asia/Jakarta` |

**Fixtures mode reads no MAGMA credential.** Never put a real credential in code,
a commit, a log or a chat.

---

## 4. Database

```bash
bash scripts/db-setup.sh       # ONCE per machine: role + database + PostGIS
bash scripts/db-reset.sh --yes # schema + fixtures + seed
```

`db-setup.sh` creates the `jagajalur` role and database and installs PostGIS as a
superuser. `db-reset.sh --yes` **drops the database** — it needs the explicit flag
and refuses to run before the role exists.

`db-reset.sh` applies, in this order:

```
drop + create
  → postgis
  → db/001_jagatitik.sql     core schema (32 tables)
  → db/002_jagajalur.sql     gate, trail, trip, trip_card, v_gate_board, jt_trail_check
  → db/003_worker.sql        magma_token, magma_login, magma_call, route_check
  → db/004_gate_contact.sql  gate.emergency_contact, gate.short_name
  → fixtures ingest          volcano data (needed before the seed: foreign keys)
  → db/seed/010_seed.sql     test org, 3 gates, 3 trails, 2 accounts
```

Expected output:

```
69 volcanoes, 48 zone parts, 114 events
3 gates, 3 trails
```

---

## 5. Run

```bash
bash scripts/dev-backend.sh
```

Starts the worker (fixtures) and the API together, prefixes each log line with
`[worker]` or `[api   ]`, and stops both on Ctrl+C. The API answers on
`http://127.0.0.1:4000`; `curl http://127.0.0.1:4000/healthz` returns
`{"ok":true,"mode":"fixtures"}`.

To run them separately:

```bash
# API only
cd services/api && npx tsx src/server.ts

# worker only
cd services/worker && PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.scheduler
```

---

## 6. Prove it works

```bash
bash scripts/smoke.sh      # HTTP walk-through, PASS/FAIL, non-zero on failure
bash scripts/check-all.sh  # SQL suites, pytest, typecheck, gitleaks, audits
bash scripts/status.sh     # one-screen state: DB, API, worker, data, quota
```

`check-all.sh` resets the database in step 1b, so any data you added by hand is
gone afterwards. Re-run `db-reset.sh --yes` if you need the demo rows back.

`smoke.sh` needs the API running. Its login limiter is 5 failed attempts per 15
minutes **in-process**, so a second run within 15 minutes needs an API restart.

---

## 7. File-by-file map

### Root

| Path | What it is |
|---|---|
| `README.md` | project overview, quick start, compliance notes |
| `.env.example` | every variable name with an empty value; committed |
| `.env` | your real secrets; mode 600; never committed |
| `.pre-commit-config.yaml` | gitleaks hook definition |
| `fixtures/magma/` | 51 archived MAGMA responses (2026-12-10) + `manifest.json`; no credentials |

### `db/`

| File | Contents |
|---|---|
| `001_jagatitik.sql` | core schema, 32 tables, byte-identical to the tested source |
| `002_jagajalur.sql` | gate extension: `gate`, `trail`, `trail_poi`, `gate_check`, `trip`, `trip_card`, views `v_gate_board`/`v_active_zone`/`v_trip_active`, function `jt_trail_check` |
| `003_worker.sql` | worker-only tables: `magma_token`, `magma_login`, `magma_call`, `route_check`, `jt_mark_level_fresh()` |
| `004_gate_contact.sql` | adds `gate.emergency_contact` and `gate.short_name` |
| `seed/010_seed.sql` | demo org `UJI`, 3 gates (Semeru/Agung/Marapi), 3 trails, 2 accounts with Argon2id hashes |
| `tests/JagaJalur-test.sql` | J1–J10 assertions with reference output |
| `tests/JagaTitik-test.sql` | core-schema suite with reference output |

### `services/api/`

| File | Responsibility |
|---|---|
| `src/server.ts` | Fastify bootstrap: content-type parsers, security headers, optional CORS, graceful shutdown |
| `src/routes.ts` | all endpoints; auth helpers `currentUser`/`currentManager`, `assertOwnGate` for tenant scoping |
| `src/db.ts` | connection pool, `withTx()`, `num()` for bigint/numeric |
| `src/env.ts` | reads and validates environment; fails loudly on a missing secret |
| `src/session.ts` | sealed cookie (`iron-session`), 8 h TTL |
| `src/phone.ts` | normalise Indonesian numbers, AES-256-GCM encrypt, HMAC fingerprint |
| `src/gpx.ts` | GPX parse with DOCTYPE rejection and point/distance limits |
| `src/problem.ts` | RFC 9457 problem+json, no stack traces or SQL |
| `src/rateLimit.ts` | in-memory sliding window; `LIMITS` table |
| `scripts/hash-password.mjs` | generates an Argon2id hash for `db/seed/010_seed.sql` |

### `services/worker/`

| File | Responsibility |
|---|---|
| `jagajalur_worker/config.py` | reads env; `WORKER_MODE=live` requires credentials |
| `jagajalur_worker/magma.py` | MAGMA client: login gate (61 min), quota guard, 401/403/429 handling, token reuse with expiry check |
| `jagajalur_worker/scheduler.py` | polls each route on its interval; skips identical payloads by hash |
| `jagajalur_worker/ingest.py` | writes each route into the schema, normalising mixed date formats |
| `jagajalur_worker/reco_parse.py` | turns recommendation text into radius/sector/river rules |
| `jagajalur_worker/events.py` | detects level and recommendation changes, creates events |
| `jagajalur_worker/alerts.py` | builds alert rows and delivery targets |
| `jagajalur_worker/notify.py` | drains the delivery queue (marks `simulated` without a gateway) |
| `jagajalur_worker/consistency.py` | compares shown level against source level |
| `jagajalur_worker/cli.py` | `sim reco|level|reset`, needs `DEMO_MODE=1` |
| `ingest_fixtures.py` | loads `fixtures/magma` without network |
| `probe_magma.py` | one-shot live probe: login + `volcano/list` + `volcano/var` |

### `scripts/`

| Script | Safe to run? | What it does |
|---|---|---|
| `_platform.sh` | sourced | resolves `psql`, `node`, `python3.12`, portable date/sed |
| `gen-env.sh` | yes | creates `.env` with random secrets, never overwrites |
| `db-setup.sh` | yes, once | creates role + database + PostGIS |
| **`db-reset.sh --yes`** | **DESTRUCTIVE** | drops and rebuilds the database |
| `dev-backend.sh` | yes | runs worker + API together |
| `smoke.sh` | yes | 42 HTTP checks; needs the API up |
| `check-all.sh` | yes (resets DB) | full gate: SQL, pytest, tsc, gitleaks, audits |
| `status.sh` | yes | one-screen state |
| `run-sql-tests.sh` | yes (resets DB) | SQL suites against a fresh database |
| `api-tour.sh` | yes | walks every endpoint, saves bodies to `/tmp/jagajalur-tour` |
| `probe-login.sh` | yes | logs in once, prints headers with the cookie masked |
| `probe-cookie.sh` | yes | verifies the sealed cookie round trip |
| `probe-magma.sh` | **network** | one real MAGMA login + 2 calls; respects the 61-minute gate |
| `proof-gitleaks.sh` | yes | proves the secret scan works |

---

## 8. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup: psql not found` | PostgreSQL missing or not on PATH | install it, or `PGBIN=/path/to/bin bash scripts/...` |
| `setup: node not found` | Node missing | install Node 24, or `NODE_BIN=/path/to/bin` |
| `venv missing` | step 2 skipped | `python3.12 -m venv .venv` then pip install |
| `extension "postgis" is not available` | wrong PG major, or created by the app role | `bash scripts/db-setup.sh`; PostGIS must match the server major |
| `permission denied to create extension` | needs superuser | run `db-setup.sh`, or create it as `postgres` once |
| Board shows `is_stale: true` | fixtures mode, archived data | expected; see section 9 |
| `409 the recommendation or status has changed` | decision posted against a lapsed zone | reload the board, decide again |
| `409 decide on the board first` | registering a group while the board needs checking | decide first |
| `LoginTooSoon` | a second MAGMA login inside 61 minutes | reuse the stored token; do not force logins |
| `sim: DEMO_MODE=1 is required` | simulation without the flag | `DEMO_MODE=1` in `.env` or on the command |
| `ConnectError` on the live probe | DNS cannot resolve `vsi.esdm.go.id` | `MAGMA_DNS_FALLBACK=1.1.1.1 bash scripts/probe-magma.sh` |

---

## 9. What "stale" means in fixtures mode

The archive was captured on **2026-12-10**. In fixtures mode the worker reports
those original times and deliberately does not extend `stale_after`, so every
volcano shows `is_stale: true`. That is the honest state of archived data, not a
bug: the board must grey the hazard block and print "data belum diperbarui sejak …".

Live mode extends `stale_after` on each successful poll.

---

## 10. Live MAGMA (optional)

```bash
bash scripts/probe-magma.sh                                   # login + list + var
MAGMA_DNS_FALLBACK=1.1.1.1 bash scripts/probe-magma.sh        # if DNS fails
```

Requires `MAGMA_APP_ID` and `MAGMA_SECRET_KEY` in `.env`. It makes one login and
two calls, well inside the 4 500/day quota. A second run inside 61 minutes is
refused by design.

MAGMA may issue a token with `days_remaining: 0`; the client checks the stored
`expired_at` before reusing a token, so an expired token is replaced instead of
burning a 401 and then waiting out the 61-minute gate.

---

## 11. Notes for an AI agent

Read this before acting:

- **Safe, read-only:** `status.sh`, `smoke.sh`, `check-all.sh` (it resets the DB),
  `probe-login.sh`, `probe-cookie.sh`, reading any file.
- **Destructive:** `db-reset.sh` without `--yes` refuses; with `--yes` it drops the
  database. `check-all.sh` calls it internally in step 1b.
- **Network, rate-limited:** `probe-magma.sh` — at most once per 61 minutes.
- **Never:** edit `.env`, print any secret, commit anything under `fixtures/`, or
  run `db-reset.sh --yes` on a database whose data you did not create.
- Order that always works: `gen-env.sh` → `db-setup.sh` → `db-reset.sh --yes` →
  `dev-backend.sh`, then `smoke.sh` in a second shell.
- If `smoke.sh` returns `429`, the login limiter tripped; restart the API and run
  it once, not twice in a row.
