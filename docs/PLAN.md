# PLAN — Phase 2 (layout, order, contract)

No feature code in this file. It is the plan that Phase 3 (data/worker) and Phase 4 (API) execute.
Fixed decisions F1–F10 and `docs/CONTEXT.md` override anything written here.

## 1. Repository layout (target)

```
jagajalur-backend/
├─ .gitignore                    ✔ written
├─ .env.example                  ✔ written (names only)
├─ .pre-commit-config.yaml       read-only hooks: gitleaks + basic hygiene
├─ README.md                     (existing) → expanded in Phase 5
├─ db/
│  ├─ 001_jagatitik.sql          ✔ core schema, copied byte-identical from brief
│  ├─ 002_jagajalur.sql          ✔ gate extension, copied byte-identical
│  ├─ 003_worker.sql             NEW: magma_token, magma_login, magma_call, route_check,
│  │                                  jt_mark_level_fresh(int), magma_quota view
│  ├─ 004_roles.sql              OPTIONAL: web_app role without access to magma_* tables
│  ├─ seed/010_seed.sql          NEW: org "UJI", gates SMR/MAR/AGU, trails, POIs, 2 users
│  └─ tests/                     ✔ JagaJalur-test.sql, JagaTitik-test.sql + reference outputs
├─ fixtures/magma/               ✔ 51 responses + manifest + NOTICE.md (no credentials)
├─ services/
│  ├─ worker/                    Python 3.12
│  │  ├─ pyproject.toml          httpx, psycopg[binary], pytest, respx, pip-audit
│  │  ├─ jagajalur_worker/
│  │  │  ├─ config.py            env only; fixtures|live; refuses live without credentials
│  │  │  ├─ magma.py             token store/reuse, 61-min login gate, quota guard,
│  │  │  │                       403 → stop, 429 → Retry-After, fixed route table
│  │  │  ├─ reco_parse.py        copied verbatim (39/1/29 proven)
│  │  │  ├─ ingest.py            load_archive.py split per data type, returns changed rows
│  │  │  ├─ scheduler.py         asyncio loop, 2/10/2/60/60 min, route_check always updated
│  │  │  ├─ events.py            volcano_level / volcano_reco_changed / ven, stable ids
│  │  │  ├─ consistency.py       shown vs source level → consistency_check
│  │  │  ├─ alerts.py            matrix: impacted → darurat + deliveries; else penting
│  │  │  ├─ notify.py            ntfy / SMS gateway (P1), queue via delivery FOR UPDATE SKIP LOCKED
│  │  │  └─ cli.py               sim reco | sim level | sim reset (DEMO_MODE=1 only)
│  │  └─ tests/                  parser, magma (respx), events, sim, fixtures staleness
│  └─ api/                       Node 24 + Fastify + TypeScript
│     ├─ package.json            fastify, zod, pg, @node-rs/argon2, iron-session,
│     │                          fast-xml-parser, pino
│     ├─ tsconfig.json
│     └─ src/
│        ├─ server.ts            listens 127.0.0.1:4000, /api prefix, own security headers
│        ├─ db.ts                pool + withTx()
│        ├─ problem.ts           RFC 9457 problem+json, no stack traces
│        ├─ session.ts           encrypted HttpOnly cookie (SameSite=Lax)
│        ├─ phone.ts             AES-256-GCM + HMAC-SHA-256, +62 normalisation
│        ├─ rateLimit.ts         in-memory per IP (single instance)
│        └─ routes/              auth, board, checks, trails(gpx), trips, status,
│                                cards, ack, alerts, notify-trips, ops-health, impact
├─ scripts/
│  ├─ db-reset.sh                drop/create (needs --yes), extension, 001→002→003,
│  │                             fixtures ingest, 010_seed, optional tests
│  ├─ dev-backend.sh             worker(fixtures) + api, prefixed logs, clean SIGINT
│  ├─ smoke.sh                   whole demo over HTTP with cookie jar, PASS/FAIL per step
│  └─ check-all.sh               db tests + worker pytest + api tests + gitleaks + audits
└─ docs/
   ├─ CONTEXT.md                 ✔ Phase 0
   ├─ PLAN.md                    ✔ this file
   ├─ api-contract.md            every endpoint: method, path, access, body, real JSON, errors
   ├─ api-magma.md               routes used, intervals, quota maths, real-data quirks
   ├─ security.md                secrets, session, phone encryption, limits, 409 rule
   ├─ components.md              name, version, source, licence, where used
   ├─ running-backend.md         fresh clone → running backend on macOS/Homebrew
   ├─ handoff-frontend.md        proxy, cookie, 409 handling, mandatory fields, CSP img-src
   └─ ai.md                      AI assistance record (required by Ketentuan Teknis 9)
```

## 2. Start order (and why)

1. `brew services start postgresql@16` → listening on **127.0.0.1 only**.
2. role `jagajalur` + database `jagajalur`; `CREATE EXTENSION postgis`; record
   `postgis_full_version()`.
3. `psql -v ON_ERROR_STOP=1 -f db/001_jagatitik.sql` then `002_jagajalur.sql`.
4. **Fixtures ingest** (worker `ingest.py`, or `kode/load_archive.py` until ingest exists) —
   this populates `volcano`, `var_report`, `reco_zone`, `reco_zone_part`, `ven_event`, `camera`.
5. `db/seed/010_seed.sql` **after** step 4: `gate.volcano_code REFERENCES volcano(code)`, and
   `gate_check.zone_id REFERENCES reco_zone(id)`.
6. `db/tests/*.sql` → compare with the reference outputs (`GAGAL` count must be 0, numbers
   identical).
7. Worker `pytest` (fixtures mode, mocks; no network).
8. API build + tests against the same database.
9. `scripts/smoke.sh`.

## 3. Environment variables

Exactly the set in `.env.example`. No secret has a default; `config.py` and `src/config.ts`
must fail loudly when a required secret is missing in `live` mode, and must not require MAGMA
credentials in `fixtures` mode.

## 4. API contract (127.0.0.1:4000, prefix `/api`)

| Method | Path | Access | Rules |
|---|---|---|---|
| POST | `/api/auth/login` | public | 5/15 min/IP; Argon2id; identical error for unknown email and wrong password |
| POST | `/api/auth/logout` | pengelola | destroy session |
| GET | `/api/gates/:id/board` | pengelola | board + verbatim recommendation + GeoJSON + trail check + `punya_jarak` + needs_check + active trips + unacked alerts + data time + stale |
| POST | `/api/gates/:id/checks` | pengelola | body `zone_id, level_seen, decision, open_until_poi_id?, note?`; **409** if zone/level changed; recompute `jt_trail_check` into `gate_check.trail_check`; audit_log |
| POST | `/api/gates/:id/trails` | pengelola | GPX ≤1 MB, extension `.gpx`, no DOCTYPE/ENTITY, 2–5 000 points, inside lat −11…6 / lng 94…142, all points ≤30 km from the volcano; file not stored |
| POST | `/api/gates/:id/trips` | pengelola | **409** if board needs_check; group 1–50; phone only with consent, +62, AES-GCM+HMAC; card frozen with SHA-256 |
| POST | `/api/trips/:id/status` | pengelola | `naik` sets checked_in_at, `turun` sets checked_out_at, `batal` |
| GET | `/api/cards/:code` | public | 30/min/IP; code `^[0-9A-Za-z]{10}$`; no PII; `Cache-Control: no-store`; `newer_available` |
| GET | `/api/ack/:code` | public | read only, changes nothing |
| POST | `/api/ack/:code` | public | rate limited; delivery → acked + acked_at |
| POST | `/api/alerts/:id/ack` | pengelola | org_ack (one per alert+org) + delivery acked |
| POST | `/api/gates/:id/notify-trips` | pengelola | create deliveries for active trips that have a phone |
| GET | `/api/ops/health` | pengelola | per-route data age from route_check, worker mode, today's quota, last consistency result |
| GET | `/api/impact` | public | P1 aggregates only, no personal data |

Every endpoint: zod validation → session/role → single transaction → audit_log on writes →
problem+json on error. `bigint` from pg is a **string**: compare with `Number()`.
Level labels come from the four official texts, never re-worded.
Recommendation without distance → `reko.punya_jarak = false`.
Board additionally returns GeoJSON for the trail segments inside the zone (`ST_AsGeoJSON`),
because `jt_trail_check` returns km only (tech-stack D §3 notes this gap).

CORS: **off** unless `ALLOWED_ORIGINS` is set to an explicit list. Frontend integration is a
proxy (`/api/*` → `http://127.0.0.1:4000/api/*`) so the cookie stays first-party.

## 5. Worker behaviour that the tests will pin

1. Token: stored in `magma_token`; reuse until 401; login only if last success ≥61 min.
2. Logging: `httpx`/`httpcore` at WARNING before first call; login exceptions logged as
   "login: failed (code)", never with URL.
3. 403 → stop polling (raise `CredentialDisabled`); 429 → sleep `Retry-After`; 5xx/network →
   retry 1s, 4s, 16s.
4. Quota guard: refuse the call when the last 60 s ≥ 50 or today ≥ 4 500.
5. Fixed route table; no function that accepts a free URL.
6. Snapshot: identical SHA-256 → no snapshot, no ingest, no event; `route_check` still updated;
   `jt_mark_level_fresh(6)` after `volcano/list` — **live only**.
7. Fixtures: `fetched_at` = manifest `fetched_at_utc`; no `jt_mark_level_fresh`; data renders
   stale with its real date.
8. Events: ids `volcano_level:{code}:{status}:{since.date}`, `volcano_reco_changed:{code}:{noticenumber}`,
   `ven:{code}:{uuid}`; first poll after start = baseline only.
9. Consistency: write `consistency_check` after each `volcano/list`; mismatch → hold alerts for
   that volcano.
10. Simulation: `sim reco|level|reset`, `DEMO_MODE=1`, terminal only, everything marked
    `simulated`; `sim reset` leaves no trace.

## 6. Security checklist that CI/`check-all.sh` enforces

- `gitleaks detect --source . --log-opts="--all"` → 0 findings.
- `npm audit --audit-level=high` (api) and `pip-audit` (worker) → clean or explained.
- `.env` untracked; `git ls-files | grep -c '\.env$'` = 0.
- Grep the tree for `secret_key`, `app_id=`, `Bearer ` + long tokens → nothing secret.
- `lsof -iTCP -sTCP:LISTEN` → only `127.0.0.1` for 5432 and 4000.
- No simulation route in `services/api`.
- `.env.example` present; `.gitignore` covers `.env*`.

## 7. Open items carried from CONTEXT.md

- Q5 answered implicitly: PR target will be **`master`**.
- Q6: `docs/CONTEXT.md` stays uncommitted until you confirm the commit.
- The disclosure draft is outside the repo (`~/jagajalur-private/VULN-REPORT-2026-12-12.md`).
- PostGIS major-version risk (brew 3.7.0 vs tested 3.4.2) → J1–J10 decide.
