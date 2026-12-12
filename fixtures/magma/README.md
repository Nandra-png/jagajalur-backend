# MAGMA Open API v2 — raw response archive

Snapshot of every documented PVMBG MAGMA v2 route, captured live from
`https://vsi.esdm.go.id/data` on **2026-12-10** (UTC), with the byte-for-byte
server response stored for each call.

Source documentation: <https://documenter.getpostman.com/view/8106830/2sBY4Mu1rW>

## What is in here

| Path | Content |
|---|---|
| `raw/` | 51 files — one per call: `NN_slug.json` (valid JSON, 50 of them) or `.png` (1 WMS tile). Content is exactly what the server returned. |
| `manifest.json` | Machine-readable index: folder, name, method, route, params, auth mode, HTTP status, content-type, byte size, **sha256**, JSON validity, top-level shape, top-level keys, observed field→type map, doc description, documented params, fetch timestamp, notes. |
| `manifest.csv` | Same rows, flat columns, for spreadsheets / pandas. |
| `responses_bundle.json` | All responses in one file: `"NN folder :: name" → {method, route, params, status, auth, response}`. The binary WMS tile is embedded as `_base64`. |
| `API_REFERENCE.md` | Human-readable reference generated from the **observed** responses — route, status, shape, field/type tables, doc parameters. |
| `crawl.py` | Re-runs the whole capture. `--rebuild` regenerates the four artifacts from `raw/` with no network calls. |
| `verify.py` | Re-validates the archive: file/manifest parity, sha256 match, JSON parse, bundle consistency, credential-leak scan. Exit code 0 = PASS. |

Validation state of this snapshot: `verify.py` → **PASS** (51/51 hashes,
50/50 claimed-JSON files parse, 0 credential hits).

## Result summary

```
HTTP 200 : 45
HTTP 500 :  4   (all four Common Alerting Protocol routes)
HTTP 422 :  2   (end_date = today — validation rule evidence)
auth     : 43 bearer · 7 none · 1 credential pair
bytes    : 677,412
```

Coverage: all 44 requests in the published collection, plus 7 extra calls — a
default-date variant of `press-release`, a wide-date-window variant of each
`filter` endpoint, and two deliberate 422 probes.

## Credentials

Nothing in this archive contains a credential or a bearer token.

- `raw/00_login.json` is the real login response with the `token` field replaced
  by `<REDACTED n chars>`; the route and params for that entry are redacted too.
- Login was **not** re-executed during capture: the API allows 1 successful login
  per `app_id` per hour, and the response was already in hand.
- The scan in `verify.py` greps every file in the tree for the live `app_id`,
  `secret_key`, bearer token, and any JWT-shaped string. Zero hits.

## HTTP status is part of the record

A non-200 is documented, not retried:

- **CAP family (4 routes) → 500** `{"message":"An unexpected error occurred"}`.
  Broken server-side with and without a token; use the JSON VONA/VEN routes
  under `/api/v2` instead.
- **`filter` with `end_date` = today → 422**
  `{"message":"The given data was invalid.","errors":{"end_date":["Date must be before today"]}}`.
  The window must end strictly before the current UTC day.

## Re-running

```bash
export MAGMA_APP_ID=...        # or ~/.config/magma/credentials.json, chmod 600
export MAGMA_SECRET_KEY=...
python3 crawl.py               # ~70 s; 51 requests, 1.2 s apart
python3 verify.py              # must print: status: PASS
python3 crawl.py --rebuild     # rewrite artifacts from raw/, no network
```

`crawl.py` reads the token from `~/.config/magma/token.json` and reuses it;
it only logs in when the cached token is missing or expired.

## Rate limits and etiquette (documented, honoured by crawl.py)

- 60 requests/minute and 5,000 requests/day per `app_id`; reset 00:00 UTC.
- 1 successful login/hour, 10 failed attempts/hour per `app_id`.
- `crawl.py` spaces calls 1.2 s apart and keeps a local counter in
  `~/.config/magma/rate.json` so the server's 429 is never the thing that stops it.
- `GET /api/v2/press-release/:route` increments the report's `hit` counter.
  Do not crawl detail routes for metadata the list already returned.

## Known contract quirks (verified, see `API_REFERENCE.md`)

1. Envelope shape differs per endpoint: bare array, `{success,data}`,
   `{url,latest}`, `{total,offset,limit,data}`, and a raw upstream-client dump
   (`home/esdm` exposes `exception`/`headers`/`original`).
2. `limit` above 100 is capped silently — `per_page` comes back as 100.
3. Date formats are mixed: ISO-8601 `Z`, `YYYY-MM-DD`, `DD-MM-YYYY`, and naive
   `YYYY-MM-DD HH:MM:SS`; each record also carries its own
   `Asia/Jakarta|Makassar|Jayapura` zone.
4. `geohazard-dashboard/statistics` returns three counters (`{"var":8,"ven":10,"vona":8}`),
   not a series; `period` has no visible effect.
5. `map-layer/layers` returns `{"workspaces":[...],"layers":[]}` — the layer list
   is empty; layer names must come from the doc's examples.
6. Media endpoints are unauthenticated: `/api/files/<uuid>`,
   `/outpost-hub/visual-images/...`, `/api/public/data-feed/<id>/image` all
   return images with no token, even though the JSON that links them needs one.