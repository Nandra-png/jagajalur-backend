# Components, versions, licences

Every runtime component is open source with an identifiable licence (Peraturan Ketentuan Teknis
10.1). Development-only tools are marked as such.

| Component | Version (installed here) | Source | Licence | Used in |
|---|---|---|---|---|
| Node.js | 24.24.0 (`brew node@24`) | nodejs.org | MIT | API runtime |
| Python | 3.12.16 (`brew python@3.12`) | python.org | PSF-2.0 | worker runtime |
| PostgreSQL | 18.7 (`brew postgresql@18`) | postgresql.org | PostgreSQL License | database |
| PostGIS | 3.7.0 (`brew postgis`) | postgis.net | GPL-2.0-or-later | spatial functions |
| Fastify | 5.12.9 | github.com/fastify/fastify | MIT | HTTP server |
| zod | 4.6.7 | github.com/colinhacks/zod | MIT | validation |
| pg (node-postgres) | 8.23.1 | github.com/brianc/node-postgres | MIT | PostgreSQL driver |
| @node-rs/argon2 | 2.2.2 | github.com/napi-rs/node-rs | MIT | Argon2id password hashing |
| iron-session | 8.0.4 | github.com/vvo/iron-session | MIT | sealed session cookie |
| fast-xml-parser | 5.12.1 | github.com/NaturalIntelligence/fast-xml-parser | MIT | GPX parsing |
| TypeScript | 5.9.3 | github.com/microsoft/TypeScript | Apache-2.0 | dev (build/typecheck) |
| tsx | 4.23.15 | github.com/privatenumber/tsx | MIT | dev (TS runner) |
| httpx | 0.29.0 | github.com/encode/httpx | BSD-3-Clause | MAGMA client |
| psycopg | 3.3.10 | github.com/psycopg/psycopg | LGPL-3.0 | PostgreSQL driver (worker) |
| pytest | 9.2.0 | github.com/pytest-dev/pytest | MIT | dev (tests) |
| respx | 0.23.1 | github.com/lundberg/respx | BSD-3-Clause | dev (HTTP mocking) |
| pip-audit | latest | github.com/pypa/pip-audit | Apache-2.0 | dev (dependency audit) |
| pre-commit | 4.7.0 | github.com/pre-commit/pre-commit | MIT | dev (hook runner) |
| gitleaks | 8.30.1 (`brew gitleaks`) | github.com/gitleaks/gitleaks | MIT | dev (secret scan) |
| Homebrew | 7.0.8 | brew.sh | BSD-2-Clause | dev (package manager) |

## Not included, and why

| Component | Status |
|---|---|
| Docker / Compose / Caddy | not used — the brief supersedes the container plan (fixed decision F1) |
| Redis / Valkey | not used — token, quota and queue live in PostgreSQL |
| Next.js | not used on the backend — the API is Fastify (F3). The frontend is a separate repo |
| ntfy | optional P1 sender, not installed (open source: Apache-2.0/GPL-2.0) |
| SMS Gateway for Android | optional P1 sender, not installed (Apache-2.0) |
| MapLibre / base map tiles | frontend concern; no tile provider is bundled here |

## Audit results (attached per Ketentuan Teknis 7.2)

```
npm audit --audit-level=high   → found 0 vulnerabilities      (2026-12-12)
pip-audit                      → No known vulnerabilities found (2026-12-12)
gitleaks detect (tree + --all) → no leaks found
```

During development `npm audit` reported one **high** finding (zod < 4.6.6,
GHSA-mrhx-c7xc-m3w5, memory exhaustion while validating oversized constrained collections). It
was fixed at the source by upgrading to zod 4.6.7, not suppressed; the API typechecked and the
29-step smoke run passed afterwards.

## Version deviation, recorded

The brief's reference environment was PostgreSQL 16.16 + PostGIS 3.4.2. This laptop runs
**PostgreSQL 18.7 + PostGIS 3.7.0**, because Homebrew's `postgis` formula ships extension files
for PostgreSQL 18 and 19 only — there is no PG16 build of it. The arbiter was the test suite:
both `JagaTitik-test.sql` (291 lines) and `JagaJalur-test.sql` (121 lines) produce output
**identical to the reference files** on this pair, so the deviation does not change behaviour.
