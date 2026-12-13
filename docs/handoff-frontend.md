# Hand-off for the frontend

The API is ready; the screens are yours. This is what you need, and what you must not do.

## 1. Run the backend

```bash
brew services start postgresql@18
python3.12 -m venv .venv && .venv/bin/pip install -r services/worker/requirements-dev.txt
(cd services/api && npm ci)
bash scripts/gen-env.sh            # first time only
bash scripts/db-setup.sh           # first time only: role + database + postgis
bash scripts/db-reset.sh --yes     # schema + fixtures + seed
bash scripts/dev-backend.sh        # worker (fixtures) + api on 127.0.0.1:4000
```

Demo login: `uji-gerbang@contoh.test` — password from `~/jagajalur-private/demo-credentials.txt`
(never commit it; never put it in the frontend). That file exists only on the machine where the
seed was made: ask for the password through a private channel, or generate your own hash with
`node services/api/scripts/hash-password.mjs` and put it in your local database
(`UPDATE org_user SET pw_hash = '…' WHERE email = 'uji-gerbang@contoh.test'`).

Login is limited to 5 **failed** attempts per 15 minutes per client. Behind the Next.js proxy the
API takes the client address from `X-Forwarded-For`; if your proxy does not send it, every user
shares one address for this limit.

## 2. Integrate through a proxy (recommended)

The API listens on `127.0.0.1:4000` and is **not** meant to be called from the browser directly.
Proxy it so the cookie stays first-party:

```ts
// next.config.ts
async rewrites() {
  return [{ source: "/api/:path*", destination: "http://127.0.0.1:4000/api/:path*" }];
}
```

Why: the session cookie is `HttpOnly; SameSite=Lax` and the browser then sees a single origin — no
CORS, no credentials in URLs. CORS stays **off** unless `ALLOWED_ORIGINS` lists explicit origins.

## 3. Session behaviour

- `POST /api/auth/login` sets the sealed cookie; it lasts 8 hours.
- Every protected call returns 401 without it — handle that by sending the user to `/masuk`.
- `POST /api/auth/logout` clears it.
- The cookie is `HttpOnly`: your JavaScript cannot read it, and does not need to.

## 4. The board screen

`GET /api/gates/:id/board` returns everything in one call:

```
gate            id, name, short_name, volcano_code, level, level_label, is_stale,
                data_fetched_at, emergency_contact, gate_point[lon,lat],
                volcano { name, province, regency, elevation_m, point[lon,lat] }
rekomendasi     text (verbatim), noticenumber, tanggal, punya_jarak
zona            GeoJSON MultiPolygon
jalur           GeoJSON LineString + poi[] with km
potongan[]      kind, label, from_km, to_km, length_km, geojson
keputusan       decision, zone_id, checked_at (null if none)
perlu_diperiksa boolean  ← show the "needs check" banner
rombongan_aktif[] booking_ref, group_size, status, bisa_sms
alert_belum_konfirmasi[]  id, severity, created_at, simulated
data_time[]     per route, last_ok_at
atribusi        the exact attribution line
```

`gate.volcano.point` is the summit the zone is measured from; do not infer it from
the trail's last vertex. `gate.emergency_contact` is the manager's own number and
is frozen into the Trip Card at issue time.

Rules for this screen:

1. Show `rekomendasi.text` **verbatim** — never truncate, summarise, or paraphrase.
2. Show `level_label` exactly as sent (four official texts).
3. If `punya_jarak === false`, say plainly that the recommendation carries no distance, so no trail
   cut can be computed. Do not render "0 cuts" as safe.
4. If `is_stale` is true, grey the hazard block and show "data belum diperbarui sejak …".
5. Render `potongan` as the sentence "km 8.03 sampai 13.01 berada di dalam radius 5 km" and draw
   the GeoJSON over the trail.
6. Never add the words **aman**, **diprediksi**, **akan terjadi**, and never suggest a decision.
7. Refresh every 30 s (our API, not MAGMA).

## 5. The decision form → 409 handling

```ts
await fetch(`/api/gates/${gateId}/checks`, {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({ zone_id, level_seen, decision, open_until_poi_id, note }),
});
```

- Send the `zone_id` and `level` you actually rendered.
- `409` → show "Rekomendasi atau status baru saja berubah. Papan dimuat ulang." and reload. Do not
  retry with the same payload; it will 409 again.
- `open_until_poi_id` is required **only** for `buka_sampai` (400 otherwise, and a database CHECK).

## 6. Groups and cards

`POST /api/gates/:id/trips` → `{ trip, card: { code } }`. 409 while the board needs checking.
Phone only with `consent: true`; the API stores it encrypted and never returns it.

QR target: `https://<your-domain>/k/<code>`. `GET /api/cards/:code` is public and `no-store`;
cache the payload in IndexedDB for offline use (the service worker is yours). `newer_available:
true` means the gate decision changed — show a notice, keep the old card until the user reloads.

## 7. Fields that must appear on every hazard screen

- `Sumber: MAGMA Indonesia, PVMBG`
- the real data time (`gate.data_fetched_at` / `data_time[]`)
- `JagaJalur bukan kanal peringatan resmi PVMBG`
- the stale marker when `is_stale`
- `SIMULASI` badge whenever `alert_belum_konfirmasi[].simulated` is true

## 8. CSP image domains

If you display MAGMA imagery directly, allow these in `img-src`:

```
https://magma.vsi.esdm.go.id   https://vsi.esdm.go.id
```

Note: those media endpoints currently answer **without** a token; we do not proxy them, and the
team has reported this privately to the committee. Prefer not embedding them in the MVP.

## 9. What the backend does NOT do yet

1. No continuous live MAGMA polling in the demo: `WORKER_MODE=fixtures`. `db-reset.sh` loads only
   the archive of 10 Dec 2026 (`fixtures/magma`), so after a reset every status is shown as stale
   with that date.
   A one-off live check was done on 12 Dec on one laptop; that snapshot is not in the repository.
   The live path is now exercised for real: `bash scripts/probe-magma.sh` performs one login plus
   volcano/list and volcano/var. It was run on 13 Dec 2026 and returned 69 volcanoes with
   `marked_fresh: 69`. Remember the 61-minute login gap, and that MAGMA may issue tokens with
   `days_remaining: 0`; the client re-checks the stored `expired_at` before reusing a token.
2. No real SMS or push: deliveries are marked `provider_msg_id = 'simulated'` when no gateway is
   configured. The UI should say "terkirim (simulasi)".
3. No `/api/impact` chart beyond raw counters (P1).
4. No file upload other than GPX; no avatars, no attachments.
5. No password reset, no user management screens; two seeded accounts only.
6. Retention/deletion job for phone numbers is planned, not implemented.
