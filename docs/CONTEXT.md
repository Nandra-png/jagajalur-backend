# CONTEXT — JagaJalur backend & data (Phase 0)

Generated: 2026-12-12 · Branch `nimoja` · Scope: role B (worker/data) + role C (backend API).
Every claim below cites a file and section. Claims marked **[verified]** were produced by
running something on this laptop; the rest are **read from docs**.

---

## 0. Fixed decisions (these override every document in `brief/`)

| # | Decision |
|---|---|
| F1 | **No Docker.** docker-compose, container images, `docker-entrypoint-initdb.d`, Caddy, server deployment: not built. |
| F2 | Install method: **Homebrew** (macOS). Everything runs on this laptop; no server, no public domain. |
| F3 | Backend = **Node.js 24 + Fastify + TypeScript** in `services/api`. Data = **Python 3.12 worker** in `services/worker`. **PostgreSQL + PostGIS on localhost**. |
| F4 | Frontend lives elsewhere; if `apps/web` or any frontend folder exists, do not modify it. |
| F5 | Repo exists, collaborators set. Do not re-init git, do not change remote or repo settings. |
| F6 | Branch **`nimoja`** for all work. No other branches except throwaway local test branches deleted immediately. Never commit or push to `main`/`master`. |
| F7 | No feature code until Phase 0, 1, 2 are approved. Ask permission before any `brew install`. |
| F8 | Secrets only in `.env` (git-ignored). Never in code, commits, logs, terminal output, or repo history. |
| F9 | MAGMA live mode **OFF** for polling. Worker runs `WORKER_MODE=fixtures`. Live path verified once on 2026-12-12 (login + `volcano/list` + `var`, 2 of 5 000 daily requests) on one laptop. That snapshot is not in the repository: `db-reset.sh` loads only the 10 Dec archive. |
| F10 | Official data is returned verbatim. No re-interpretation, no forecast, no words *aman / diprediksi / akan terjadi*. Every hazard response carries source, real data time, stale flag. |

Precedence when documents disagree: **FIXED DECISIONS > Peraturan > tech-stack > teknis >
panduan-peran > penjelasan > rencana-build**.

---

## 1. Repo state (Phase 0.1)

Commands run in `/Users/firjaabiyu/kuliah/jagajalur-backend`:

```
git status --short --branch   → ## nimoja...origin/nimoja        (clean, no divergence)
git remote -v                 → origin https://github.com/Nandra-png/jagajalur-backend.git
git branch -a                 → master, * nimoja, remotes/origin/{HEAD->master,master,nimoja}
git log --oneline --all       → afeadc6 initial                    (single commit)
git fetch origin              → no new commits
git ls-files                  → README.md                          (only tracked file)
ls -a                         → .git, README.md                    (no dotfiles)
```

Findings:

- **`nimoja` is identical to `origin/nimoja`** — 0 ahead, 0 behind. No divergence, no merge needed.
- **There is no `main` branch.** Default branch is **`master`**. `nimoja` and `master` point at
  the same commit `afeadc6`, so `git log main..nimoja` fails (no such ref) and
  `git diff --stat master...nimoja` is empty — no existing work can be overwritten.
- Repo content is a 20-byte `README.md` (`# JagaJalur Backend`). No code, no `db/`, no `docs/`.
- **No `.gitignore`, no `.env.example`, no `.pre-commit-config.yaml`** — all three must be
  created (rules: Peraturan Ketentuan Teknis 7.1 requires `.env.example`).
- **No secret in any commit**: the only tracked file is `README.md`; history is one commit
  containing that file. Nothing token-shaped exists.
- GitHub permissions: `push: true`, `admin: false`; branch protection on `master`: **none**
  (`gh api …/branches/master/protection` → 404).
- Note for Phase 7: pull-request target must be **`master`**, not `main` (see Q5).

---

## 2. Brief inventory and read status

`/Users/firjaabiyu/Downloads/brief/` (2.9 MB, 78 files).

| File | Size | Read |
|---|---|---|
| `Peraturan_MAGMA_API_Hack_2026.pdf` | 191,954 B (244 lines text) | **full** |
| `JagaJalur-teknis.html` | 138,148 B → 42,971 chars / 605 lines | **full** |
| `JagaJalur-panduan-peran.html` | 72,941 B → 43,079 chars / 840 lines | **full** |
| `JagaJalur-penjelasan.html` | 68,763 B → 22,775 chars / 386 lines | **full** |
| `JagaJalur-tech-stack.html` | 70,666 B → 15,804 chars / 293 lines | **full** |
| `JagaJalur-dokumen-lengkap.html` | 409,750 B (one `<script>` holding `const DOCS={…}`) | **verified identical, not re-read** — see below |
| `JagaJalur-rencana-build.html` | 38,770 B → 23,657 chars | **full** (via subagent, quotes returned) |
| `sql/JagaTitik-schema.sql` | 36,254 B / 740 lines | **full** (lines 1–45 via index scan; 46–740 read) |
| `sql/JagaJalur-schema-ext.sql` | 7,196 B / ~160 lines | **full** |
| `sql/JagaJalur-test.sql` | 9,692 B / 129 lines | **full** |
| `sql/JagaJalur-test-output.txt` | 122 lines | **full** (tail + GAGAL count) |
| `sql/JagaTitik-test.sql` | 16,653 B | **excerpt only** — not read line by line; its reference output was checked (`GAGAL` count 0) |
| `sql/JagaTitik-test-output.txt` | 292 lines | **excerpt only** — `grep -c GAGAL` = 0 |
| `kode/load_archive.py` | 165 lines | **full** |
| `kode/reco_parse.py` | 106 lines | **full** |
| `kode/gm_parse.py` | 27 lines | **excerpt only** (imported by `load_archive.py`; ground movement out of scope) |
| `magma-api-docs/` (51 raw + manifest + reference) | 51 entries | **full** — this is my own capture from 10 Dec; re-verified below |
| `README.md` (brief folder) | 40 lines | **full** |

`/Users/firjaabiyu/Downloads/prds_jagajalur/` — `prd-backend.md` (7,022 chars),
`prd-data.md` (8,696), `prd-frontend.md` (5,949): **full** (via subagent, quotes returned).

`/Users/firjaabiyu/Downloads/magma-team-skill/` — `SKILL.md` (5,108 chars) + 7 reference files
(2,874–9,112 chars each): **full** (via subagent, quotes returned).

**`dokumen-lengkap` proof [verified]**: the page embeds four documents in
`const DOCS={"penjelasan","teknis","peran","stack"}`. Normalised-text comparison against the
standalone files: similarity **1.0000**, **0 changed lines** for all four. `rencana-build` is
not embedded. Conclusion: the combined document adds nothing; it was covered through its parts.

**Archive re-check [verified]**:

```
strict scan (JWT-shaped, "Bearer <20+>", "app_id=<hex>")  → 0 hits
raw/00_login.json  → token "<REDACTED 287 chars>", days_remaining 3,
                     expired_at "2026-12-13 00:00:00"
manifest: 51 endpoints, 45×200, 2×422, 4×500,
          fetched 2026-12-10T14:58:57Z … 2026-12-10T15:00:11Z
```

**Parser re-derivation [verified]** — `kode/reco_parse.py` over
`magma-api-docs/raw/08_daftar-laporan.json` (69 VAR texts):

```
{'penuh': 39, 'tanpa_jarak': 29, 'sebagian': 1}
SMR → radius 5.0 km, 1 sektor, 1 sungai, 0 unparsed
MAR → radius 3.0 km, 0 sektor, 0 sungai
AGU → tanpa jarak
```

Matches the brief's claim (39 / 1 / 29) exactly.

**Test outputs [verified]**: `grep -c GAGAL JagaJalur-test-output.txt` = **0**,
`JagaTitik-test-output.txt` = **0**.

---

## 3. The idea in ten sentences

1. JagaJalur is a decision-support tool for Indonesian mountain-gate managers, built on the
   PVMBG MAGMA API for the MAGMA API Hackathon 2026.
2. PVMBG writes recommendations as distances from the summit ("radius 5 km"), but gate
   managers open trails per post, and nothing translates one into the other.
3. Three gaps drive the design: **C1 shape** (recommendation geometry vs trail posts),
   **C2 direction** (change notices must come to the party, not be fetched), **C3 feedback**
   (no record of who checked and who was told).
4. Step 1: the worker polls MAGMA, archives every response with SHA-256, and parses the VAR
   recommendation text into zones (radius circle, 45° sector, river corridor).
5. Step 2: PostGIS intersects the zone with the gate's trail and returns the affected
   kilometres (Semeru: km 8.03–13.01 inside the 5 km radius).
6. Step 3: the manager decides *open fully / open until POI / close* on the Gate Board; the
   decision is bound to the zone id and level seen at that moment.
7. Step 4: parties register at the gate and receive a frozen, offline-capable Trip Card via QR;
   only the leader's phone is stored, encrypted, and only with consent — no name, NIK, address.
8. Step 5: when the zone, the level, or the date changes, the decision lapses automatically,
   the board shows "needs check", and alerts go out (manager via ntfy, leader via SMS).
9. Step 6: every decision, delivery and acknowledgement is logged with time and source, and
   rolled into impact counters with no personal data.
10. It works for all 69 volcanoes in the API from day one; a gate and a trail line are the only
    per-volcano inputs, and the system never decides, never forecasts, never says "safe".

---

## 4. Answers to the ten questions

### Q1 — MAGMA routes, intervals, daily call budget

| Route | Auth | Interval | Calls/day | Stored in |
|---|---|---|---|---|
| `POST /api/login/stakeholder` | app_id + secret_key | only when needed, max 1/hour | ideally 1, max 24 | `magma_token`, `magma_login` |
| `GET /api/v2/volcano/list` | bearer | 2 min | 720 | `volcano`, `event` (`volcano_level`) |
| `GET /api/v2/volcano/var` | bearer | 10 min | 144 | `var_report`, `reco_zone`, `reco_zone_part`, `event` |
| `GET /api/v2/volcano/ven` | bearer | 2 min | 720 | `ven_event`, `event` (`ven`) |
| `GET /api/v2/volcano/visual` | bearer | 60 min | max 240 | `camera` |
| `GET /api/v2/press-release` | bearer | 60 min | 24 | `source_snapshot` only |
| `GET /api/public/geohazard/my-location` | none | once per gate created (P1) | ≈0 | `hazard_lookup` |

Total **1,848 + ≤24 logins = 1,872/day ≈ 37 %** of the 5,000/day quota; per-minute ceiling 60,
worker self-limits to 50/min and 4,500/day.
Source: teknis §"Route API MAGMA yang dipakai" (table) and §"Anggaran permintaan API";
penjelasan §"Data dari API MAGMA dipakai untuk apa"; panduan-peran B5 step 1; Peraturan
Ketentuan Teknis 3.1–3.4 (60/min, 5,000/day, login 1/hour, polling floor 3 s).

### Q2 — Response envelope per route, and field → table mapping

| Route | Envelope | Items |
|---|---|---|
| `volcano/list` | **bare JSON array** | 69 volcanoes |
| `volcano/var` | **bare JSON array** of `{gunung_api, laporan_terakhir}` | 69 (latest per volcano) |
| `volcano/ven` | `{data, links, meta}` | 15/page, `meta.total` 21,781, `last_page` 1,453 |
| `volcano/visual` | `{success, data:{total, offset, limit, data[]}}` | 93 cameras, `page` starts at **0** |
| `press-release` | `{data, links, meta}` | `limit` default 15, **max 100** |
| `public/geohazard/my-location` | `{success, data{provinsi, kab_kota, volcano, ground_movement, earthquake, tsunami}}` | 1 point |

Field mapping (teknis, per-route "Field → tabel" tables):

- `volcano/list`: `ga_code→volcano.code`, `ga_nama_gapi→volcano.name`,
  `ga_lon_gapi/ga_lat_gapi→volcano.geom`, `ga_status→event.level_to`,
  `since.date→part of event.id`, `ga_elev_gapi/ga_kab_gapi/ga_prov_gapi/has_vona→volcano.*`.
- `volcano/var`: `gunung_api.code + noticenumber→var_report (UNIQUE pair)`,
  `tanggal→var_report.tanggal`, `rekomendasi→var_report.rekomendasi_text + reco_hash`,
  `visual/klimatologi/gempa.deskripsi→visual_text/klimatologi_text/gempa_lines[]`,
  `share.url→var_report.share_url`; parsed output → `reco_zone.parsed` +
  `reco_zone_part(kind,label,source_phrase,km,buffer_m,river_id,geom)`.
- `volcano/ven`: `id→ven_event.id (uuid)`, `code_ga→volcano_code`,
  `iso_datetime→occurred_at`, `local_datetime`/`time_zone` kept for display,
  `tingkat_aktivitas, deskripsi.visual, deskripsi.instrumental, rekomendasi, foto→` columns.
- `volcano/visual`: `id→camera.id`, `volcano_code/station/sensor`,
  `captured_at→camera.captured_at`, `urls[0]→camera.image_url`, poll time → `seen_at`.
- `press-release`: **no table** — web reads the latest `source_snapshot` for this route.
- `my-location`: → `hazard_lookup` (cell_key = rounded lat:lng, `raw` jsonb).

### Q3 — Token rules

- **Log in only** when there is no token, or the API answered **401**, *and* the last successful
  login was ≥ **61 minutes** ago (1 login/hour rule + 1-minute safety margin).
  Source: panduan-peran B4 "Login"; Peraturan Ketentuan Teknis 3.2.
- Token + raw `expired_at` stored in `magma_token` (single row); web must never read it.
- **`expired_at` semantics**: the token dies at 00:00 UTC (07:00 WIB) of the day *after*
  `expired_at`. The worker does **not** compute expiry from the date — it re-logs in only on a
  401. Source: teknis §"POST /api/login/stakeholder", point "Diolah".
- **401** = invalid/revoked token → mark invalid, log in again if the 61-minute gate allows.
  **403** = `app_id` disabled or past `expired_at` → **stop all polling**, notify the DevOps lead.
  Source: teknis same section; panduan-peran B4 "Galat".
- Archive value [verified]: `days_remaining: 3`, `expired_at: 2026-12-13 00:00:00` — this
  credential expires **tomorrow**; fixtures mode is mandatory.
- Secrets in query string are the API's design → the login URL must never reach a log, and the
  `httpx`/`httpcore` loggers must be raised to WARNING before the first call (tech-stack B3
  "Jebakan"; panduan-peran B4 "Kerahasiaan").

### Q4 — Recommendation text → `reco_zone` / `reco_zone_part`

1. `reco_parse.parse(text)` extracts `radius_km`, `sectors[{dirs,arcs,km}]`, `rivers[{name,max_km,buffer_m}]`,
   `lahar{...}`, `unparsed[]`, `confidence` (kode/reco_parse.py).
2. `load_archive.py` (kode, lines 61–82) inserts one `reco_zone` per VAR (`parser_version`,
   `confidence`, `parsed`, `unparsed`, `lahar_rain_condition`, `valid_from`) then parts:
   - radius → `ST_Buffer(volcano.geom, km*1000)`;
   - sector → `jt_sector(volcano.geom, km, a0, a1)` — arc built from the compass word, **±22.5°
     per 8-point direction** (i.e. 45° wide per named direction; parser `arc()`), which the docs
     call an assumption, not a PVMBG figure;
   - river corridor → `jt_build_river_parts(zone)` needs the `river` table (OSM), else recorded
     in `unparsed`.
3. Zone geometry = `ST_Multi(ST_Union(parts radius+sektor))`; if there is no radius and no
   sector, `reco_zone.geom = NULL` and the zone exists **without parts** (that is how
   "recommendation without distance" is represented, not as "safe").
4. Old zone closed by setting `valid_to`; `UNIQUE INDEX reco_zone_one_active` guarantees one
   active zone per volcano.
5. Parser results on the 69 archived texts: **39 full, 1 partial, 29 without distance**
   **[verified by running]**; load result on the archive is `{'zona': 69, 'bagian': 48}`
   (brief README §"Verified before packaging").
Sources: teknis §VAR "Diolah"; kode/reco_parse.py; kode/load_archive.py; JagaTitik-schema.sql
`jt_sector` (line 46), `reco_zone_part` CHECKs (169–182), `jt_build_river_parts` (584).

### Q5 — When `v_gate_board.needs_check` becomes true

```sql
(gc.id IS NULL OR gc.zone_id <> z.id OR gc.level_seen <> s.level
 OR gc.checked_at::date < current_date) AS needs_check
```

Four triggers, no application code: (a) never checked; (b) the zone the manager saw is no longer
the active zone; (c) the level seen differs from the current level; (d) the last check was
before today. Source: JagaJalur-schema-ext.sql, `CREATE VIEW v_gate_board`; teknis §"Aturan
'perlu diperiksa'". Verified by J3/J4/J6/J8 (JagaJalur-test.sql + reference output).

### Q6 — Identical response vs last snapshot, and why fixtures must differ

Live path: if `payload_hash` equals the last snapshot for that route → **no new snapshot, no
ingest, no event**. What *still* happens on every successful poll: `route_check` is updated, and
after `volcano/list`, `jt_mark_level_fresh(6)` extends `stale_after` for all volcanoes to
now+6 min. Without those two, unchanged data would wrongly render as stale after 6 minutes.
Sources: teknis §"Route API MAGMA…" preamble + §volcano/list "Diolah"; panduan-peran B5 step 3;
tech-stack B3 (function `jt_mark_level_fresh(menit)`).

**Fixtures mode must NOT do either.** In fixtures, `fetched_at` and every returned data time are
the **original capture time from the archive manifest** (2026-12-10T14:58:57Z…15:00:11Z), and
`jt_mark_level_fresh` must not run — otherwise archived data would be stamped fresh and the
stale flag would lie, violating Peraturan Ketentuan Teknis 8.4 ("data cache wajib disertai waktu
pembaruan dan dilarang ditampilkan sebagai data terkini apabila telah kedaluwarsa").
Source: brief Phase 3 instruction; panduan-peran B11; penjelasan §"Yang tidak dilakukan".

### Q7 — Why the gate seed must run after volcano data

`gate.volcano_code text NOT NULL REFERENCES volcano(code)` (JagaJalur-schema-ext.sql, `CREATE
TABLE gate`). The seed inserts gates for SMR/MAR/AGU, so `volcano` must already be populated.
Also `gate.org_id → org(id)` and `gate_check.zone_id → reco_zone(id)`, `checked_by →
org_user(id)`. Source: panduan-peran A3 "Langkah" 5 and "Seed dijalankan manual … karena
gate.volcano_code merujuk ke tabel volcano". In the Docker world the same ordering problem was
why the seed could not live in `db/` (superseded, but the ordering constraint survives in
`scripts/db-reset.sh`: schema → fixtures ingest → seed).

### Q8 — When the decision endpoint answers 409

`POST /api/gates/{id}/checks` body: `zone_id, level_seen, decision ∈ {buka_penuh, buka_sampai,
tutup}, open_until_poi_id (required iff buka_sampai), note ≤1000`. Inside one transaction: if
`zone_id` is not the active zone **or** `level_seen` is not the current level → **409** with the
latest zone and level. Additionally `POST /api/gates/{id}/trips` returns **409** when the board
still `needs_check` ("decide on the board first"), so no card can freeze a lapsed decision.
Implementation notes from tech-stack C4: pg returns bigint as **string**, so compare with
`Number()`; the board view uses `DISTINCT ON`, so no row lock is taken.
Sources: panduan-peran C4 and C7; tech-stack C4; teknis §"API JagaJalur".

### Q9 — Personal data and phone protection

- Stored: gate, trail, trip (`booking_ref`, `group_size` 1–50, `start_date`, `end_date`,
  `leader_phone_enc bytea`, `leader_phone_hash char(64)`, `consent_at`, `status`,
  `checked_in_at`, `checked_out_at`). **No name, no NIK, no address columns** anywhere in `trip`.
- Phone: normalised to +62, encrypted **AES-256-GCM** with `PHONE_ENC_KEY`, random IV stored with
  the ciphertext; **HMAC-SHA-256** with `PHONE_HMAC_KEY` for equality without decryption.
- `CHECK ((leader_phone_enc IS NULL) = (consent_at IS NULL))` — a phone cannot exist without
  consent, enforced by the database. Same shape for `sms_contact (phone_enc, phone_hash,
  consent_at)`.
- The board never returns the number; it only exposes "can SMS: yes/no"; the Trip Card contains
  no personal data; `GET /api/cards/{kode}` is public, `no-store`, rate-limited 30/min/IP.
- Retention (delete after the party descends + review window) is **planned, not implemented** —
  teknis §"Keamanan dan privasi" row "Retensi".
Sources: JagaJalur-schema-ext.sql `CREATE TABLE trip`; JagaTitik-schema.sql `sms_contact`;
panduan-peran C6; teknis §"Keamanan dan privasi".

### Q10 — Reference values and which tests produce them

| Value | Test | Source of value |
|---|---|---|
| trail length **13.01 km**, Ranu Kumbolo at **km 6.59**, summit at 13.01, Ranu→summit 6.42 km | **J1** | JagaJalur-test.sql §J1 (synthetic straight trail 112.940/-7.995 → 112.917/-8.050 → 112.920/-8.108) |
| **km 8.03–13.01** (4.98 km) inside the 5 km radius, sector does not cut | **J2** | §J2 `SELECT … FROM jt_trail_check(1)` with VAR `202612101200` |
| Marapi **km 3.00–6.00** from a 3 km radius (VAR `202612092400`) | **J10** | §J10 |
| Agung: 5.00 km trail, **0 zone parts, 0 cuts**, board still needs check | **J9** | §J9 (recommendation without distance) |
| Board needs check → after decision no longer; `buka_sampai` without POI rejected | J3, J4 | §J3, §J4 |
| Zone change (test radius 8 km) → needs check, cuts become **km 4.91–13.01** | J6 | §J6 |
| Delivery rules: duplicate round, two targets, ack without send all rejected | J7 | §J7 |
| Status change to level 4 invalidates the decision | J8 | §J8 |
| Parser 39 / 1 / 29 | pytest (to be written) | **[verified]** my run, see §2 |

Reference outputs: `sql/JagaJalur-test-output.txt`, `sql/JagaTitik-test-output.txt`
(both 0 × "GAGAL" **[verified]**). Environment where they were produced: PostgreSQL 16.16 +
PostGIS 3.4.2 (brief README §"Verified before packaging").

---

## 5. Conflicts between documents, and the decision applied

| # | Conflict | Documents saying it | Decision applied |
|---|---|---|---|
| K1 | **API framework**: Next.js Route Handlers in `apps/web/app/api/` vs Fastify | rencana-build §Arsitektur/§Struktur repositori; prd-backend §3/§6; prd-frontend §2/§12; SKILL.md role table; role-c H1/C1; role-d Stack D; shared-context §"Keputusan teknis yang sudah final"; tech-stack tab C; panduan-peran C1; teknis §"Arsitektur container" | **F3 wins**: Fastify in `services/api`. Next.js material is used only for the *rules* (validation, 409, GPX, phone crypto), never for the framework. |
| K2 | **Docker/Compose mandatory** (4 containers, `postgis/postgis:16-3.5`, `docker compose up`, `down -v`, `--profile prod`, Dockerfiles) | rencana-build; prd-backend; prd-data §3/§18; SKILL.md; role-a A2/A5; role-b B1; role-c C1; shared-context §Arsitektur/§Gates | **F1 wins**: no Docker. Equivalent achieved with `brew services postgresql`, `scripts/db-reset.sh`, local processes. |
| K3 | **Repo layout** `apps/web` + `services/worker` vs `services/api` + `services/worker` | rencana-build §Struktur repositori; role-a A1; role-c C1 | **F3 wins**: `services/api`, `services/worker`, `db/`, `fixtures/`, `scripts/`, `docs/`. |
| K4 | **PostGIS version**: image 16-3.5 / tested 16.16+3.4.2 vs Homebrew `postgis 3.7.0` | tech-stack §Ringkasan (16-3.5); brief README (16.16 + 3.4.2); `brew info postgis` **[verified]** 3.7.0 | **Open** — see Q4. Tests J1–J10 are the arbiter; if output differs, adjust, do not weaken tests. |
| K5 | **Branch strategy**: `feat/…` + PR + squash-merge into `main` | rencana-build §Alur Git; panduan-peran §Aturan main; tech-stack §"how to contribute"; ABOUT.md skeleton | **F6 wins**: single branch `nimoja`; PR target is `master` (no `main` exists). |
| K6 | **Env vars**: `DB_PASSWORD` vs `DATABASE_URL`; `WORKER_MODE` missing from rencana-build | prd-backend §3; prd-data; role-a A5; panduan-peran B1 | Canonical set: `MAGMA_BASE_URL, MAGMA_APP_ID, MAGMA_SECRET_KEY, DATABASE_URL, WORKER_MODE, DEMO_MODE, PHONE_ENC_KEY, PHONE_HMAC_KEY, SESSION_SECRET, NTFY_URL, SMS_GATEWAY_URL` (+ `PORT`, `ALLOWED_ORIGINS`). |
| K7 | **Endpoint count**: "15 endpoint" vs 14 listed paths | rencana-build §Kontrak antartim; prd-backend | Count from the implementation when written; contract doc is the source of truth, not the count. |
| K8 | **Session**: `iron-session` vs plain HttpOnly cookie | prd-backend/role-c vs rencana-build | Use `iron-session`-style encrypted cookie (F3 stack), documented in `docs/security.md`. |
| K9 | **`jt_mark_level_fresh(6)` call vs `(menit)` signature** | teknis/panduan-peran B5 vs role-b B3 | Function takes minutes; call with `6`. |
| K10 | **Worker tables**: "4 tables + 1 function" vs 7 tables listed | role-b B3 vs prd-data §15 | 4 worker-owned tables (`magma_token, magma_login, magma_call, route_check`) + 1 function; the other 3 (`source_snapshot, event, consistency_check`) already exist in the core schema. |
| K11 | **`C1` means two things**: gap C1 (shape) and task C1 (Next.js skeleton) | penjelasan vs panduan-peran/tech-stack | Always qualify: "gap C1" vs "task C1". |
| K12 | **Superseded schedule**: G0 defined as `docker compose up` | rencana-build §Jadwal; shared-context §Gates; panduan-peran §Alur tim | Gates are advisory here; the phase plan in the brief governs. |

Also noted (no action): the whole `rencana-build` document is the **oldest** and is superseded
wherever it conflicts (Valkey, Serwist, API inside Next.js, Docker — brief README confirms).

---

## 6. Environment facts already observed (no install performed)

| Tool | Check | Found | Required |
|---|---|---|---|
| Homebrew | `brew --version` | **7.0.8** | any |
| git | `git --version` | **2.50.1 (Apple Git-155)** | any |
| Node.js | `node --version` | **v26.5.0** | 24 LTS (F3) → see Q2 |
| npm | `npm --version` | **11.17.0** | bundled |
| Python | `python3 --version` | **3.13.15** | 3.12 (F3) → see Q3 |
| psql | `command -v psql` | **missing** | PostgreSQL 16+ |
| pre-commit | `command -v` | **missing** | required (rules) |
| gitleaks | `command -v` | **missing** | required (rules) |
| openssl | present | version string not captured (`openssl --version` fails on LibreSSL) | any |
| postgis (formula) | `brew info postgis` | **3.7.0, not installed**, GPL-2.0-or-later | see Q4 |

---

## 7. Compliance items that affect the build (from Peraturan)

1. **Deadline**: development 10–13 Dec 2026, submission **before 14 Dec 2026**; today is 12 Dec
   (~1 day left). Finalists contacted 14 Dec (§5).
2. **Credentials**: server-side only, never in source/repo **history**, `.env.example` required
   (§2.5–2.6, §7.1). One credential pair per team; sharing is a violation (§4.4).
3. **Rate discipline**: 60/min, 5,000/day, login ≤1/hour, **no polling faster than 3 s**
   (§3.1–3.4). Board refresh is 30 s; worker intervals are ≥2 min — compliant.
4. **No security testing of MAGMA**: no scanning, fuzzing, brute force, no endpoints outside the
   official documentation (§5.1–5.4). This constrains how the API may be exercised.
5. **Accuracy & attribution**: every hazard display carries "MAGMA Indonesia, PVMBG", the real
   data time, and "not an official warning channel"; no agency logos; no re-interpretation
   (§8.1–8.6).
6. **Dependency security scan** must be attached to the documentation (`npm audit`, `pip-audit`)
   (§7.2); **open-source components only**, with name/version/source/licence (§10).
7. **AI use must be documented** (`docs/ai.md`) (§9).
8. **Vulnerability disclosure**: a security weakness found by accident must be reported privately
   to the committee within **24 hours** (§6.1). → see Q7 below.

---

## 8. Open questions for you (blocking Phase 1/2)

**Q1 — `brief/` in the repo or git-ignored?**
The folder is 2.9 MB (HTML + PDF + 51 fixtures + SQL). The rules require the repo to contain the
code and documentation but say nothing about the briefs. Options: (a) commit only
`fixtures/magma/` + `sql/` and git-ignore the rest; (b) commit everything under `docs/brief/`;
(c) keep `brief/` outside the repo entirely (current state).

**Q2 — Node version.** Installed is **v26.5.0**; F3 says **24**. Node 26 is also LTS and
tech-stack §"Keputusan stack" allows it "bila seluruh tim sepakat". Choose: (a) `brew install
node@24` and use it (needs your permission); (b) keep 26 and record the deviation.

**Q3 — Python version.** Installed is **3.13.15**; F3 says **3.12**. Choose: (a) `brew install
python@3.12` and build the venv on it; (b) use 3.13 and record the deviation.

**Q4 — PostgreSQL/PostGIS.** `brew info postgis` shows **3.7.0** (not installed) and does not
depend on `postgresql@16` directly; the schema was validated on **16.16 + 3.4.2**. Choose:
(a) install `postgresql@16` + `postgis` and re-run J1–J10, accepting whatever version Homebrew
pairs it with; (b) pin a different PostgreSQL major that Homebrew still supports. I will show
the exact formulae and their dependency tree before installing anything.

**Q5 — PR target.** There is no `main` branch; the default is `master`. Confirm the final PR goes
`nimoja → master` (F6 forbids pushing to it directly, which is consistent with a PR).

**Q6 — Commit `docs/CONTEXT.md` now?** It is written and untracked. Committing needs your go-ahead
per the rules ("never push without my go-ahead" / small commits). Push will happen only in Phase 7.

**Q7 — Security disclosure (needs a decision today).** Two observations from the 10 Dec capture
session, before the rules were read in full:
(a) media endpoints (`/api/files/<uuid>`, `/outpost-hub/visual-images/…`,
`/api/public/data-feed/<id>/image`) return images **without** a token;
(b) `WMS GetCapabilities` was answered by the ESDM web firewall with an HTML "Request Rejected"
page — I also sent **one** login with an all-zero `app_id` to confirm the 401 shape, and one
`GetCapabilities` call that is not in the published route list.
Peraturan §6.1 asks for a private report within 24 h and §5.1 forbids touching endpoints outside
the documentation. Do you want me to draft that disclosure (and, if so, to whom — the committee
channel you have), and do you want the two non-documented calls mentioned in it?

**Q8 — `fixtures/magma/` in git?** 51 responses, 732 KB, verified free of credentials and tokens
(§2). Committing them is what makes fixtures mode reproducible for your teammate. Confirm yes/no.

**Q9 — Scope confirmation.** Phase 3/4 mean building, in `services/worker` and `services/api`,
the full set: MAGMA client with mock tests, scheduler, snapshots, ingest, parser wiring, event
detection, consistency checks, alert matrix, simulation CLI, plus the 14 API endpoints with
sessions, GPX upload, phone encryption, rate limits, audit log, and `docs/api-contract.md`.
That is a large build for the remaining time. Do you want the full scope, or a P0 subset first
(board + decision + trips + card + fixtures ingest) with the rest as follow-up?

---

*End of Phase 0. Waiting for approval and answers to Q1–Q9 before any code or install.*
