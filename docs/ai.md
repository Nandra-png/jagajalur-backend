# AI assistance record

Required by Ketentuan Teknis 9: every AI assistant used, and what it was used for. The team owns
the code and must be able to explain every part of it.

## What was used

| Assistant | Used for | Where the result landed |
|---|---|---|
| Hermes Agent (agentic coding assistant, Claude-based model) | reading the brief bundle in full and building `docs/CONTEXT.md`; porting `load_archive.py` into `services/worker/jagajalur_worker/ingest.py`; writing the Fastify API skeleton (routes, zod schemas, session, phone crypto, GPX guard); writing the SQL worker tables (`db/003_worker.sql`); the scripts in `scripts/`; the tests in `services/worker/tests/`; this documentation | the files in this repository |

## How it was used

- Every claim in `docs/CONTEXT.md` cites a brief file and section; numbers asserted by the briefs
  were re-derived by running the shipped parser (39 full / 1 partial / 29 without distance) and the
  shipped SQL suites (outputs identical to the reference files).
- Nothing was accepted on the assistant's word: `scripts/run-sql-tests.sh`, `scripts/smoke.sh` and
  `scripts/check-all.sh` are the proof, and their output is quoted in the docs.
- Secrets never entered the assistant's context: credentials live in `.env` (git-ignored) and the
  demo passwords in a file outside the repository. The assistant was instructed to refuse secrets
  in chat and did so.

## What the team must be able to explain

1. `v_gate_board.needs_check` — the four conditions in the view expression.
2. Why the decision endpoint answers 409 and what the client must do.
3. How a recommendation sentence becomes `reco_zone_part` (radius / 45° sector / river corridor),
   and why a recommendation without distance is stored as a zone **without** parts.
4. Why `jt_mark_level_fresh()` is never called in fixtures mode.
5. The phone pipeline: normalise → AES-256-GCM → HMAC, and the CHECK that forbids a phone without
   consent.
6. Why the worker and not the API talks to MAGMA, and the 61-minute login gate.
7. The 1 872 calls/day budget and how the quota guard is computed.

## Limits of the AI-generated parts

- Live MAGMA mode was never executed (credential expires 2026-12-13, quota shared); it is covered
  by mocked tests only.
- The GPX parser was tested with synthetic files, not with a real TNBTS route.
- Frontend code was not written by the assistant (out of scope for role B/C).
