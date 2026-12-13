# MAGMA fixtures — provenance and handling

**Captured:** 2026-12-10, 14:58:57Z – 15:00:11Z, by team JagaJalur, against
`https://vsi.esdm.go.id/data` using the team's own credential.

**Content:** 51 responses for 50 documented routes plus the login response; `manifest.json`
records status, byte size, SHA-256, content-type, request params and fetch time for each.
`API_REFERENCE.md` is generated from these responses; `README.md` is the original archive note.

**Credential check:** the login response is redacted (`"token": "<REDACTED 287 chars>"`), the
login route string in `manifest.json` is redacted too. A strict scan for JWT-shaped strings,
`Bearer <token>`, and `app_id=<uuid>` over this folder returns zero hits.

**Deliberately not included:** `crawl.py` and `verify.py` from the original archive folder. They
call the live API and are reference-only. They stay outside the repository so no future run can
hit MAGMA by accident. The archive `README.md` still names them; that warning now applies to a
folder outside this repo.

**Rules that apply to this folder**

1. Never add a credential, token, `.env`, or live capture here. `WORKER_MODE=fixtures` must work
   with no network and no credential (Peraturan Ketentuan Teknis 2.5–2.6, 3.4).
2. In fixtures mode the worker uses the manifest's original `fetched_at_utc`, never `now()`, so
   archived data renders as stale with its real date (Ketentuan Teknis 8.4).
3. `jt_mark_level_fresh()` must not run in fixtures mode — otherwise old data would be stamped
   fresh.
4. `00_login.json` is not an input for any ingest path; it exists only to document the login
   response shape.
