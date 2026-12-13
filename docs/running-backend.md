# Running the backend on macOS (no Docker)

From a fresh clone to a running backend. Everything stays on `127.0.0.1`.

## 0. Prerequisites (Homebrew)

```bash
brew install node@24 python@3.12 postgresql@18 postgis gitleaks
brew services start postgresql@18          # listens on 127.0.0.1:5432 only
```

`node@24` and `postgresql@18` are keg-only; add them to PATH for the session:

```bash
export PATH="/opt/homebrew/opt/node@24/bin:/opt/homebrew/opt/postgresql@18/bin:$PATH"
```

Check: `node -v` (24.x), `python3.12 -V` (3.12.x), `psql --version` (18.x),
`psql -d postgres -tAc "SELECT postgis_full_version()"` after step 2.

## 0b. Project packages (once per clone)

```bash
python3.12 -m venv .venv
.venv/bin/pip install -r services/worker/requirements-dev.txt
(cd services/api && npm ci)
.venv/bin/pre-commit install          # gitleaks hook before the first commit
```

Without these, `db-reset.sh` stops at "venv missing" or fails to import psycopg, and the API
cannot start (`npx tsx` needs `node_modules`).

## 1. Secrets

```bash
bash scripts/gen-env.sh        # creates .env (mode 600) with random secrets; never overwrites
```

`.env` holds `DATABASE_URL`, `DB_PASSWORD`, `SESSION_SECRET`, `PHONE_ENC_KEY`, `PHONE_HMAC_KEY`
and the MAGMA credential slots. **In fixtures mode no MAGMA credential is needed and none is
read.** If you have a real `app_id`/`secret_key`, put them in `.env` only — never in code, never
in a commit.

## 2. Database

```bash
bash scripts/db-setup.sh       # ONCE per machine: role jagajalur + database + postgis
```

then, every time you want a clean database (drops and recreates, needs the explicit flag;
it refuses to run if `db-setup.sh` has not created the role yet):

```bash
bash scripts/db-reset.sh --yes
```

`db-reset.sh` order is deliberate: drop/create → postgis → `001_jagatitik.sql` →
`002_jagajalur.sql` → `003_worker.sql` → **fixtures ingest** → `db/seed/010_seed.sql`.
The seed runs last because `gate.volcano_code` is a foreign key to `volcano(code)` and
`gate_check.zone_id` references `reco_zone(id)`.

Expected output of the ingest:

```
69 volcanoes, 48 zone parts, 114 events
3 gates, 3 trails
```

## 3. Demo accounts

The seed stores only Argon2id hashes. The plaintext passwords are **not** in the repository;
they were generated once and live outside it (`~/jagajalur-private/demo-credentials.txt`).
Accounts:

```
uji-gerbang@contoh.test   role pengelola
uji-ops@contoh.test       role ops
```

If you lose them, regenerate: put a new hash in `db/seed/010_seed.sql` with
`node services/api/scripts/hash-password.mjs` (it prompts; the password never reaches argv or
shell history), then re-run `db-reset.sh`.

## 4. Run

```bash
bash scripts/dev-backend.sh
```

Starts the worker (`WORKER_MODE=fixtures`) and the API together, prefixes every line with
`[worker]` / `[api   ]`, and stops both on Ctrl+C. The API listens on `http://127.0.0.1:4000`.

## 5. Prove it

```bash
bash scripts/smoke.sh          # 42 steps, PASS/FAIL, exits non-zero on any failure
bash scripts/check-all.sh      # SQL suites + pytest + typecheck + secret scan + audits
```

`smoke.sh` walks the whole demo: login, Semeru board (km 8.03–13.01), decision, group with
consent, card, `sim reco SMR --radius-km 8` (cut moves to 4.91–13.01), alert + delivery,
acknowledgement (GET changes nothing, POST records), `sim reset` back to the official zone.

## 5b. "Today" and the time zone

`db-reset.sh` sets the database time zone to `APP_TIMEZONE` (default `Asia/Jakarta`). Every
session (API, worker, psql) then agrees on `current_date`, which decides which groups are active
today and when a decision expires at the turn of the day. Gates in WITA or WIT still use this
one boundary; per-gate time zones are not implemented. The SQL test suites force `PGTZ=UTC`
because their reference outputs were captured that way.

## 6. What "stale" means in fixtures mode

The archive was captured on **2026-12-10**. In fixtures mode the worker reports those original
times and deliberately does **not** call `jt_mark_level_fresh()`. So:

- every volcano shows `is_stale: true` with `stale_after` ≈ capture time + 6 minutes;
- that is the honest state of archived data, not a bug;
- the Gate Board must grey the data out and say "data belum diperbarui sejak …".

Live mode (not used for the demo) would extend `stale_after` on every successful poll.

## 7. Useful commands

```bash
# worker, fixtures, one poll per route in a loop
cd services/worker && PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.scheduler

# drain the delivery queue (marks 'simulated' when no gateway is configured)
cd services/worker && PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.notify

# simulation (DEMO_MODE=1 required, terminal only)
cd services/worker && DEMO_MODE=1 PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.cli sim reco SMR --radius-km 8
cd services/worker && DEMO_MODE=1 PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.cli sim level SMR 4
cd services/worker && DEMO_MODE=1 PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.cli sim reset

# SQL suites the way the reference outputs were produced (fresh DB per suite)
bash scripts/run-sql-tests.sh

# worker unit tests (no network)
cd services/worker && ../../.venv/bin/python -m pytest -q
```

## 8. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `extension "postgis" is not available` | created as the app role, or wrong PG major | run `scripts/db-setup.sh` (it creates the extension as superuser); Homebrew postgis supports PG 18/19 only |
| `permission denied to create extension` | extension must be created by a superuser | handled by `db-setup.sh` |
| Board shows `is_stale: true` | fixtures mode, archived data | expected — see step 6 |
| `409 the recommendation or status has changed` | a decision was posted against a lapsed zone | reload the board and decide again |
| `409 decide on the board first` | registering a group while the board needs checking | decide first |
| `LoginTooSoon` in worker logs | live mode tried a second login inside 61 min | reuse the stored token; do not force logins |
| `sim: DEMO_MODE=1 is required` | simulation attempted without the flag | `DEMO_MODE=1` in `.env` or the command |
