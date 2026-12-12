# JagaJalur — backend and data

Decision support for mountain-gate managers, built on the **MAGMA API** (PVMBG) for MAGMA API
Hackathon 2026. The system turns an official recommendation sentence ("radius 5 km from the
summit") into the part of *your* trail that falls inside it ("km 8.03–13.01 of your trail is inside
the 5 km radius"), records the manager's decision, freezes it into an offline Trip Card, and pushes
a notification when the recommendation or the volcano level changes while a group is on the trail.

JagaJalur does not decide, does not forecast, and is **not** an official PVMBG warning channel.

## What is in this repository

| Path | Content |
|---|---|
| `db/001_jagatitik.sql` | core schema (32 tables), copied byte-identical from the tested source |
| `db/002_jagajalur.sql` | gate extension: `gate`, `trail`, `trail_poi`, `gate_check`, `trip`, `trip_card`, `v_gate_board`, `jt_trail_check` |
| `db/003_worker.sql` | worker tables: `magma_token`, `magma_login`, `magma_call`, `route_check`, `jt_mark_level_fresh()` |
| `db/seed/010_seed.sql` | test org "UJI", gates for Semeru / Marapi / Agung, trails, POIs, two accounts |
| `db/tests/` | J1–J10 and the JagaTitik suite, with their reference outputs |
| `fixtures/magma/` | 51 real MAGMA responses (2026-12-10) + manifest + reference; no credentials |
| `services/worker/` | Python 3.12 worker: MAGMA client, scheduler, ingest, parser, events, alerts, sender, simulation CLI |
| `services/api/` | Node 24 + Fastify + TypeScript API (14 endpoints) |
| `scripts/` | `gen-env`, `db-setup`, `db-reset`, `run-sql-tests`, `dev-backend`, `smoke`, `check-all`, `proof-gitleaks` |
| `docs/` | `CONTEXT.md` (brief intake), `PLAN.md`, `api-contract.md`, `api-magma.md`, `security.md`, `components.md`, `running-backend.md`, `handoff-frontend.md`, `ai.md` |

## Quick start (macOS, Homebrew, no Docker)

```bash
brew install node@24 python@3.12 postgresql@18 postgis gitleaks
brew services start postgresql@18
export PATH="/opt/homebrew/opt/node@24/bin:/opt/homebrew/opt/postgresql@18/bin:$PATH"

bash scripts/gen-env.sh          # creates .env with random secrets (never overwrites)
bash scripts/db-reset.sh --yes   # schema + fixtures ingest + seed
bash scripts/dev-backend.sh      # worker (fixtures) + API on http://127.0.0.1:4000
```

Prove it works:

```bash
bash scripts/smoke.sh            # 29 checks over HTTP, PASS/FAIL
bash scripts/check-all.sh        # SQL suites, pytest, typecheck, gitleaks, audits
```

Full detail: `docs/running-backend.md`. Frontend integration: `docs/handoff-frontend.md`.

## MAGMA API usage

Six routes, 1 872 requests/day (37 % of the 5 000/day quota), token stored and reused, login at most
once per hour, no polling below 3 s. The worker is the only process that talks to MAGMA; the API
only reads PostgreSQL. Details and every real-data quirk we handle: `docs/api-magma.md`.

## Compliance

- Attribution on every hazard-bearing response: "Sumber: MAGMA Indonesia, PVMBG · JagaJalur bukan
  kanal peringatan resmi PVMBG", plus the real data time and a stale flag.
- No re-interpretation: status labels and recommendation text are returned verbatim; the API
  rejects the words *aman*, *diprediksi*, *akan terjadi*.
- No credential in code, commits, logs or history; `.env.example` documents the variable names.
  `gitleaks` runs on every commit and over the full history.
- No PVMBG/ESDM logo.
- Component list with versions and licences: `docs/components.md`. AI use: `docs/ai.md`.

## Repository

https://github.com/Nandra-png/jagajalur-backend — work happens on branch `nimoja`.

## Licence and third-party components

Application code in this repository: team-owned, submitted to PVMBG per Peraturan §9. Third-party
components keep their own licences (see `docs/components.md`); `fixtures/magma/` contains data
published by PVMBG through the MAGMA API and is used here for testing only.
