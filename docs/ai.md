# AI use in this project

Ketentuan Teknis 9 requires listing the AI assistants used during development.

| Assistant | Scope of use |
|---|---|
| Hermes Agent (agentic coding assistant) | Reading the brief bundle and drafting `docs/CONTEXT.md`; porting `load_archive.py` into `services/worker/jagajalur_worker/ingest.py`; drafting the Fastify routes and helpers; drafting `db/003_worker.sql`; the shell scripts; the worker tests; documentation. |

## What was checked

- Numbers quoted from the briefs were re-derived: the parser returns 39 full, 1 partial and 29
  recommendations without distance on the 69 archived texts; both SQL suites produce output
  identical to the reference files.
- Every change is verified by `scripts/run-sql-tests.sh`, `scripts/smoke.sh` and
  `scripts/check-all.sh`. Their output is kept in `docs/`.
- No credential was shared with the assistant. Secrets stay in `.env` (git-ignored); demo
  passwords stay outside the repository.

## Parts the team must be able to explain

1. `v_gate_board.needs_check` and its four conditions.
2. The 409 rule on the decision endpoint and the client behaviour it requires.
3. How a recommendation sentence becomes `reco_zone_part` (radius, 45 degree sector, river
   corridor), and why a recommendation without distance yields a zone with no parts.
4. Why `jt_mark_level_fresh()` is not called in fixtures mode.
5. The phone pipeline (normalise, AES-256-GCM, HMAC) and the CHECK that forbids a phone without
   consent.
6. Why the worker and not the API talks to MAGMA, and the 61-minute login gate.
7. The 1 872 calls/day budget and how the quota guard is computed.

## Not covered

- Live MAGMA mode ran once on 12 Dec 2026 (login, `volcano/list`, `var`); continuous polling was
  not exercised. The second-report path failed on that run and is now covered by
  `tests/test_ingest_repeat.py`.
- The GPX parser was tested with synthetic files, not a real route from a park authority.
- Frontend code is outside this repository.