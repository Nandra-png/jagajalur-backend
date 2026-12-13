# API contract — JagaJalur backend

Base: `http://127.0.0.1:4000`, every route under `/api`. Errors are
`application/problem+json` (RFC 9457) with `title`, `status`, `detail` — never a stack trace.
`bigint` and `numeric` columns come back as numbers here (converted with `Number()` in the API,
not leaked as strings). Sessions: sealed cookie `jj_session`, HttpOnly, SameSite=Lax, 8 h.

## Endpoints

| Method | Path | Access | Notes |
|---|---|---|---|
| POST | `/api/auth/login` | public | 5 / 15 min per IP; Argon2id; same error for unknown email and wrong password |
| POST | `/api/auth/logout` | session | destroys the session |
| GET | `/api/gates/:id/board` | session, own organisation | everything the Gate Board screen needs in one call |
| POST | `/api/gates/:id/checks` | pengelola, own organisation | the manager's decision; **409** when zone or level changed; **400** when `open_until_poi_id` is not on this gate's trail |
| POST | `/api/gates/:id/trails` | pengelola, own organisation | raw GPX body (`Content-Type: application/gpx+xml`); ≤1 MB (**413** above), 2–5000 points, ≤30 km from the volcano; multipart → **415** |
| POST | `/api/gates/:id/trips` | pengelola, own organisation | group registration; **409** when the board needs checking; invalid phone → **400** |
| POST | `/api/trips/:id/status` | pengelola, own organisation | `naik` / `turun` / `batal` |
| GET | `/api/cards/:code` | public | 30/min per IP; no personal data; `Cache-Control: no-store` |
| GET | `/api/ack/:code` | public | read only — changes nothing (link previews hit it) |
| POST | `/api/ack/:code` | public | 30/min per IP; `sent` → `acked` |
| POST | `/api/alerts/:id/ack` | pengelola | org acknowledgement, one per alert per org (only alerts about a volcano where the org has a gate) |
| POST | `/api/gates/:id/notify-trips` | pengelola, own organisation | queues SMS deliveries for active groups; the alert must be about this gate's volcano; text starts with `SIMULASI:` only for simulated alerts |
| GET | `/api/ops/health` | session | data age per route, worker mode, quota, last consistency result |
| GET | `/api/impact` | public | aggregate counters only (P1) |
| GET | `/healthz` | public | `{"ok":true,"mode":"fixtures"}` — liveness only |

## Real responses (captured from the seeded database on 2026-12-12)

### `GET /api/gates/1/board` (excerpt)

```json
{
  "gate": { "id": 1, "name": "Gerbang uji utara", "volcano_code": "SMR",
            "level": 3, "level_label": "Level III (Siaga)", "is_stale": true,
            "stale_after": "2026-12-10T15:05:03.000Z",
            "data_fetched_at": "2026-12-10T14:59:03.000Z" },
  "rekomendasi": { "text": "Rekomendasi\n1. Tidak melakukan aktivitas apapun di sektor tenggara …",
                   "noticenumber": "202612101200", "tanggal": "2026-12-10",
                   "punya_jarak": true },
  "zona": { "id": 4, "geojson": { "type": "MultiPolygon", "coordinates": [ … ] } },
  "jalur": { "id": 1, "name": "Jalur uji ke puncak", "length_km": 13.01,
             "geojson": { "type": "LineString", "coordinates": [ … ] },
             "poi": [ { "id": 1, "name": "Ranu Kumbolo", "km": 6.59 }, … ] },
  "potongan": [ { "part_id": 4, "kind": "radius", "label": "radius 5 km", "noticenumber": "202612101200",
                  "from_km": 8.03, "to_km": 13.01, "length_km": 4.98,
                  "geojson": { "type": "LineString", … } } ],
  "keputusan": { "id": 1, "decision": "buka_sampai", "zone_id": 4, "level_seen": 3,
                 "open_until_poi_id": 1, "checked_at": "2026-12-12T12:37:44.472Z" },
  "perlu_diperiksa": false,
  "rombongan_aktif": [ { "id": 1, "booking_ref": "UJI-SMOKE-1", "group_size": 4,
                         "status": "terdaftar", "bisa_sms": true } ],
  "alert_belum_konfirmasi": [],
  "data_time": [ { "route": "/api/v2/volcano/list", "last_ok_at": "2026-12-10T14:59:03+00:00" } ],
  "atribusi": "Sumber: MAGMA Indonesia, PVMBG · JagaJalur bukan kanal peringatan resmi PVMBG"
}
```

`is_stale: true` is correct in fixtures mode: the archived status is from 2026-12-10 and nothing
extends `stale_after` (see `docs/security.md`).

`punya_jarak: false` (Agung) means the recommendation carries no distance, so there is **no**
trail cut — the board must say that explicitly instead of showing "0 cuts" as safe.

### `POST /api/gates/1/checks`

```json
// request
{ "zone_id": 4, "level_seen": 3, "decision": "buka_sampai",
  "open_until_poi_id": 1, "note": "UJI smoke" }

// 200
{ "check": { "id": 1, "checked_at": "2026-12-12T12:37:44.472Z", "decision": "buka_sampai",
             "trail_check": [ { "kind": "radius", "label": "radius 5 km",
                                "from_km": 8.03, "to_km": 13.01, "length_km": 4.98,
                                "noticenumber": "202612101200" } ] } }

// 409 (zone no longer active, or level_seen is no longer the current level)
{ "type": "about:blank", "title": "Conflict", "status": 409,
  "detail": "the recommendation or status has changed; reload the board",
  "active_zone_id": 4, "level": 3, "level_label": "Level III (Siaga)" }
```

`open_until_poi_id` is required **exactly** when `decision` is `buka_sampai` (also enforced by a
database CHECK). `buka_sampai` without a POI is a 400, never a silently accepted decision.

### `POST /api/gates/1/trips`

```json
{ "booking_ref": "UJI-SMOKE-1", "group_size": 4,
  "start_date": "2026-12-12", "end_date": "2026-12-13",
  "leader_phone": "081234567890", "consent": true }

// 200
{ "trip": { "id": 1, "status": "terdaftar" },
  "card": { "code": "pe4CS3zBxH", "issued_at": "2026-12-12T12:37:44.652Z" } }
```

`leader_phone` without `consent: true` → 400. The phone is normalised to `+62`, encrypted with
AES-256-GCM and hashed with HMAC-SHA-256; the card never contains it.

### `GET /api/cards/:code`

```json
{ "card": { "gerbang": "Gerbang uji utara", "gunung": "SMR",
            "status_label": "Level III (Siaga)",
            "rekomendasi": { "text": "…", "noticenumber": "202612101200", "tanggal": "2026-12-10" },
            "keputusan": "buka_sampai", "buka_sampai": "Ranu Kumbolo",
            "diputuskan_pada": "2026-12-12T12:37:44.472Z",
            "rombongan": { "booking_ref": "UJI-SMOKE-1", "jumlah": 4,
                           "mulai": "2026-12-12", "selesai": "2026-12-13" },
            "atribusi": "…", "sumber": "MAGMA Indonesia, PVMBG" },
  "content_hash": "…64 hex…",
  "issued_at": "2026-12-12T12:37:44.652Z",
  "newer_available": false }
```

`newer_available` becomes true as soon as a newer `gate_check` exists for that gate.

### `GET /api/ops/health` (excerpt)

```json
{ "worker_mode": "fixtures",
  "routes": [ { "route": "/api/v2/volcano/list", "last_ok_at": "2026-12-10T14:59:03+00:00",
                "last_status": 200, "age_min": 3525.5 } ],
  "quota": { "last_minute": 0, "today_utc": 0 },
  "consistency": [ { "volcano_code": "SMR", "shown_level": 3, "source_level": 3, "ok": true } ],
  "volcanoes": { "stale": 69, "total": 69 } }
```

## Rules that hold for every endpoint

1. zod validation before anything else; bad input → 400 with `issues`.
2. Session + role check; missing session → 401, wrong role → 403, a gate (or trip, alert) of
   another organisation → 404.
3. One transaction per mutation; `audit_log` row for every action that changes data.
4. No personal data ever leaves the server: the board exposes `bisa_sms`, never the number.
5. No endpoint in this API triggers simulation — `sim` lives in the worker CLI, terminal only.
6. CORS is off unless `ALLOWED_ORIGINS` lists explicit origins (never `*`).
