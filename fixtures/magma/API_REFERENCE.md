# MAGMA Open API v2 — reference built from observed responses

Generated: 2026-12-10T15:03:23Z  
Base URL: `https://vsi.esdm.go.id/data`  
Source doc: https://documenter.getpostman.com/view/8106830/2sBY4Mu1rW  

Every response below was captured live from the server. Provenance for each
route (status, size, sha256, file) is in `manifest.json`.


## Authentication

### POST /api/login/stakeholder?app_id=<REDACTED>&secret_key=<REDACTED>

status `200` · `application/json` · 119 B · auth: credential pair · shape: `object[4]` · file: `raw/00_login.json`

query: `app_id=<REDACTED>`, `secret_key=<REDACTED>`

documented params: `app_id`, `secret_key`

> real response, token redacted; not re-called because only 1 successful login/hour is allowed

| field | type |
|---|---|
| `token` | str |
| `type` | str |
| `days_remaining` | int |
| `expired_at` | str |

<p>This endpoint is used to get an access token (Bearer) before calling any /api/v2/** endpoint. Authenticates with an app_id and secret_key issued by PVMBG, not a username/password.</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>app_id</td> <td>Application ID (UUID) issued by PVMBG</td> <td><code>string(uuid)</code>, query param</td> </tr> <tr> <td>secret_key</td> <td>Secret key paired with that app_id</td> <td><code>string</code>, query param</td> </tr> </tbody> </table> </div><p>The token is valid for the app_id's subscription period (see <code>days_remaining</code>), not a fixed interval. A disabled or expired app_id is rejected (403). It expires at the end of the <code>expired_at</code> day: 00:00 UTC (07:00 WIB) the next day. Revoking or disabling the app_id ends it at once (401).</p> <p><strong>Log in once, store the token and reuse it on every request until it expires.</strong> Don't log in before each call: logins are limited per app_id (see Limits below).</p> <h4 id="response">Response</h4> <div class="click-to-expand-wrapper is


## Geohazard API / Status dan Informasi

### GET /api/v2/press-release

status `200` · `application/json` · 10533 B · auth: bearer · shape: `object[3]` · file: `raw/01_daftar-laporan-khusus.json`

documented params: `page`, `limit`, `volcode`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.title` | str |
| `data.route` | str |
| `data.letter_number` | str |
| `data.date` | str |
| `data.author` | str |
| `data.volcano` | object |
| `data.thumbnail` | str |
| `data.detail_url` | str |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to get the list of PVMBG press releases (Laporan Khusus). Response contains metadata only (no HTML content) — use Detail Laporan Khusus for the full content.</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>search</td> <td>Free-text search on report title</td> <td><code>string</code>, optional</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> <tr> <td>limit</td> <td>Items per page. Default 15, max 100 (larger values return 100)</td> <td><code>int</code>, optional</td> </tr> <tr> <td>volcode</td> <td>Filter by volcano code</td> <td><code>string</code>, optional</td> </tr> <tr> <td>start_date</td> <td>Start of publication date range (inclusive)</td> <td><code>date:YYYY-MM-DD</code>, optional</td> </tr> <tr> <td>end_date</td> <td>End of publication date range (inclusive)</td> <td><code>date:YYYY-MM-DD</code>, optional</td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>Response has 3 main keys: <code>data</code> (the rep

### GET /api/v2/press-release

status `200` · `application/json` · 2589 B · auth: bearer · shape: `object[3]` · file: `raw/02_daftar-laporan-khusus-contoh-doc.json`

query: `page=1`, `limit=10`, `volcode=KRA`, `end_date=2026-07-25`

documented params: `page`, `limit`, `volcode`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.title` | str |
| `data.route` | str |
| `data.letter_number` | str |
| `data.date` | str |
| `data.author` | str |
| `data.volcano` | object |
| `data.thumbnail` | str |
| `data.detail_url` | str |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | null |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to get the list of PVMBG press releases (Laporan Khusus). Response contains metadata only (no HTML content) — use Detail Laporan Khusus for the full content.</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>search</td> <td>Free-text search on report title</td> <td><code>string</code>, optional</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> <tr> <td>limit</td> <td>Items per page. Default 15, max 100 (larger values return 100)</td> <td><code>int</code>, optional</td> </tr> <tr> <td>volcode</td> <td>Filter by volcano code</td> <td><code>string</code>, optional</td> </tr> <tr> <td>start_date</td> <td>Start of publication date range (inclusive)</td> <td><code>date:YYYY-MM-DD</code>, optional</td> </tr> <tr> <td>end_date</td> <td>End of publication date range (inclusive)</td> <td><code>date:YYYY-MM-DD</code>, optional</td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>Response has 3 main keys: <code>data</code> (the rep

### GET /api/v2/press-release/peningkatan-tingkat-aktivitas-gunungapi-awu-sulawesi-utara-tanggal-06-desember-2026

status `200` · `application/json` · 10989 B · auth: bearer · shape: `object[2]` · file: `raw/03_detail-laporan-khusus.json`

documented params: `:route`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | str |
| `data.title` | str |
| `data.route` | str |
| `data.letter_number` | str |
| `data.content` | str |
| `data.date` | str |
| `data.author` | str |
| `data.status` | int |
| `data.hit` | int |
| `data.volcano` | object |
| `data.volcano.code` | str |
| `data.volcano.name` | str |
| `data.categories` | array |
| `data.tags` | array |
| `data.documents` | array |
| `data.maps` | array |
| `data.images` | array |
| `data.thumbnail` | str |
| `data.detail_url` | str |

<p>This endpoint is used to get the detail of a single press release, including full content. <code>route</code> comes from the <code>route</code> field on Daftar Laporan Khusus. Every call to this endpoint increments the report's view count (hit).</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>route</td> <td>Report slug (<code>route</code> field from Daftar Laporan Khusus)</td> <td><code>string</code></td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>Fields inside <code>data</code>:</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Report ID</td> <td><code>string(uuid)</code></td> </tr> <tr> <td>title</td> <td>Report title</td> <td><code>string</code></td> </tr> <tr> <td>route</td> <td>Report slug</td> <td><code>string</code></td> </tr> <tr> <td>letter_number</td> <td>Official letter number</td> <td><code>string</code></td> </tr> <tr> <td>content</td> <td>Full report content (HTML)</td> <td><code>

### GET /api/v2/volcano/list

status `200` · `application/json` · 26770 B · auth: bearer · shape: `array[69]` · file: `raw/04_daftar-gunung-api-aktif.json`

| field | type |
|---|---|
| `ga_code` | str |
| `smithsonian_id` | int |
| `ga_nama_gapi` | str |
| `ga_kab_gapi` | str |
| `ga_prov_gapi` | str |
| `ga_koter_gapi` | str |
| `ga_elev_gapi` | float |
| `ga_lon_gapi` | float |
| `ga_lat_gapi` | float |
| `ga_status` | int |
| `has_vona` | bool |
| `url` | str |
| `since` | object |
| `since.date` | str |
| `since.timezone_type` | int |
| `since.timezone` | str |

<p>Use this endpoint to get basic volcano data such as volcano <code>code</code>, <code>name</code>, and location coordinates.</p> <p>The response is a plain JSON <strong>array</strong> (no <code>data</code> wrapper, no pagination), one item per volcano.</p> <hr /> <h4 id="responses">Responses</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>ga_code</td> <td>Volcano code</td> <td><code>string</code></td> </tr> <tr> <td>ga_nama_gapi</td> <td>Volcano name</td> <td><code>string</code></td> </tr> <tr> <td>ga_kab_gapi</td> <td>Volcano's regency</td> <td><code>string</code></td> </tr> <tr> <td>ga_prov_gapi</td> <td>Volcano's province</td> <td><code>string</code></td> </tr> <tr> <td>ga_koter_gapi</td> <td>Nearest city/regency to the volcano</td> <td><code>string</code></td> </tr> <tr> <td>ga_elev_gapi</td> <td>Volcano elevation, meters above sea level</td> <td><code>float</code></td> </tr> <tr> <td>ga_lat_gapi</td> <td>Volcano latitude</td> <td><code>float</code></td> </tr> <tr> <td>ga_lon_gapi</td> <td>Volcano longitude</td> <td><code>float</code></td> </tr> <tr> <td>ga_status</td

### GET /api/v2/volcano/list/status

status `200` · `application/json` · 1080 B · auth: bearer · shape: `object[2]` · file: `raw/05_tingkat-aktivitas-gunung-api.json`

| field | type |
|---|---|
| `url` | str |
| `latest` | array |
| `latest.level` | int |
| `latest.status` | str |
| `latest.jumlah` | int |
| `latest.daftar_gunungapi` | array |

<p>Shows a summary of the number of volcanoes per current activity level — same data as Tingkat Aktivitas Gunung Api in the Gunung Api folder, re-served for dashboard use.</p> <h4 id="response">Response</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>url</td> <td>Not used by this endpoint, always an empty string</td> <td><code>string</code></td> </tr> <tr> <td>latest</td> <td>Summary per activity level. Always 4 entries, one per level (a level with no volcano has <code>jumlah</code> <code>0</code> and an empty list)</td> <td><code>array</code></td> </tr> <tr> <td>latest[].level</td> <td>Volcano activity level, <code>1</code> (lowest) to <code>4</code> (highest)</td> <td><code>int</code></td> </tr> <tr> <td>latest[].status</td> <td>Activity level label, e.g. <code>Level I (Normal)</code>, <code>Level II (Waspada)</code>, <code>Level III (Siaga)</code>, <code>Level IV (Awas)</code></td> <td><code>string</code></td> </tr> <tr> <td>latest[].jumlah</td> <td>Number of volcanoes at this activity level</td> <td><code>int</code></td> </tr> <tr> <td>latest[].daftar_gunungapi</td> <td

### GET /api/v2/volcano/list/status-date

status `200` · `application/json` · 3081 B · auth: bearer · shape: `object[2]` · file: `raw/06_tingkat-aktivitas-gunung-api-dan-tanggal-berlaku.json`

| field | type |
|---|---|
| `url` | str |
| `latest` | array |
| `latest.level` | int |
| `latest.status` | str |
| `latest.jumlah` | int |
| `latest.daftar_gunungapi` | array |

<p>Shows current volcano activity level information, with the date each volcano's level took effect. Also viewable at <a href="https://magma.esdm.go.id/v1/gunung-api/tingkat-aktivitas">MAGMA Indonesia - Tingkat Aktivitas</a>.</p> <p>Legacy path : /api/v1/home/gunung-api/status-date</p> <hr /> <h4 id="response">Response</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>url</td> <td>URL to the MAGMA Indonesia page for current volcano activity levels</td> <td><code>string</code></td> </tr> <tr> <td>latest</td> <td>Current volcano activity levels. Always 4 entries, one per level (a level with no volcano has <code>jumlah</code> <code>0</code> and an empty list)</td> <td><code>array</code></td> </tr> <tr> <td>latest[].level</td> <td>Volcano activity level, <code>1</code> (lowest) to <code>4</code> (highest)</td> <td><code>int</code></td> </tr> <tr> <td>latest[].status</td> <td>Activity level label, e.g. <code>Level I (Normal)</code>, <code>Level II (Waspada)</code>, <code>Level III (Siaga)</code>, <code>Level IV (Awas)</code></td> <td><code>string</code></td> </tr> <tr> <td>latest[

### GET /api/v2/home/esdm

status `200` · `application/json` · 3608 B · auth: bearer · shape: `object[3]` · file: `raw/07_highlights.json`

| field | type |
|---|---|
| `gunung_api` | object |
| `gunung_api.exception` | null |
| `gunung_api.headers` | object |
| `gunung_api.original` | array |
| `gerakan_tanah` | object |
| `gerakan_tanah.lokasi` | str |
| `gerakan_tanah.date` | str |
| `gerakan_tanah.url` | str |
| `gerakan_tanah.zone` | str |
| `gempa_bumi` | object |
| `gempa_bumi.lokasi` | str |
| `gempa_bumi.date` | str |
| `gempa_bumi.url` | str |
| `gempa_bumi.zone` | str |

<p>Shows the latest geological hazard information: volcano activity levels, the latest ground-movement response and the latest earthquake.</p> <p><code>gunung_api</code> keeps a legacy wrapper (<code>headers</code>, <code>original</code>, <code>exception</code>) for compatibility with existing ESDM clients; the level list itself is in <code>gunung_api.original</code>.</p> <hr /> <h4 id="response">Response</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>gunung_api</td> <td>Volcano activity levels, legacy wrapper</td> <td><code>object</code></td> </tr> <tr> <td>gunung_api.headers</td> <td>Legacy field, always an empty object <code>{}</code></td> <td><code>object</code></td> </tr> <tr> <td>gunung_api.exception</td> <td>Legacy field, always <code>null</code></td> <td><code>null</code></td> </tr> <tr> <td>gunung_api.original</td> <td>One entry per activity level</td> <td><code>array</code></td> </tr> <tr> <td>gunung_api.original[].level</td> <td>Volcano activity level, <code>1</code> (lowest) to <code>4</code> (highest)</td> <td><code>int</code></td> </tr> <tr> <td>gunung_api.or


## Geohazard API / Gunung Api / VAR

### GET /api/v2/volcano/var

status `200` · `application/json` · 140940 B · auth: bearer · shape: `array[69]` · file: `raw/08_daftar-laporan.json`

| field | type |
|---|---|
| `gunung_api` | object |
| `gunung_api.code` | str |
| `gunung_api.nama` | str |
| `gunung_api.deskripsi` | str |
| `gunung_api.status` | int |
| `gunung_api.koordinat` | object |
| `gunung_api.elevation` | float |
| `laporan_terakhir` | object |
| `laporan_terakhir.noticenumber` | str |
| `laporan_terakhir.tanggal` | str |
| `laporan_terakhir.dibuat_oleh` | str |
| `laporan_terakhir.visual` | object |
| `laporan_terakhir.klimatologi` | object |
| `laporan_terakhir.gempa` | object |
| `laporan_terakhir.rekomendasi` | str |
| `url` | str |
| `share` | object |
| `share.url` | str |
| `share.description` | str |
| `share.photo` | str |

<p>Gets the latest activity report (Volcano Activity Report) for every volcano in Indonesia — one latest report per volcano.</p> <p>Legacy path : /api/v1/magma-var</p> <h4 id="response">Response</h4> <p>The response is a plain JSON <strong>array</strong> (no <code>data</code> wrapper, no pagination), one item per volcano.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>gunung_api.code</td> <td>Volcano code</td> <td><code>string</code></td> </tr> <tr> <td>gunung_api.nama</td> <td>Volcano name</td> <td><code>string</code></td> </tr> <tr> <td>gunung_api.deskripsi</td> <td>Volcano description</td> <td><code>string</code></td> </tr> <tr> <td>gunung_api.status</td> <td>Volcano activity level, <code>1</code> (Normal) to <code>4</code> (Awas)</td> <td><code>int</code></td> </tr> <tr> <td>gunung_api.koordinat.latitude / .longitude</td> <td>Volcano coordinates</td> <td><code>float</code></td> </tr> <tr> <td>gunung_api.elevation</td> <td>Volcano elevation (masl)</td> <td><code>float</code></td> </tr> <tr> <td>laporan_terakhir.noticenumber</td> <td>Report notice number; use it with <str

### GET /api/v2/volcano/var/KRA

status `200` · `application/json` · 42690 B · auth: bearer · shape: `object[3]` · file: `raw/09_laporan-aktivitas-per-gunung-api.json`

documented params: `:code`

| field | type |
|---|---|
| `data` | array |
| `data.gunung_api` | object |
| `data.laporan_terakhir` | object |
| `data.url` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to view a volcano's activity reports (VAR) by volcano code, newest first.</p> <p>Legacy path : /api/v1/magma-var/{code}</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code, e.g. <code>KRA</code></td> <td><code>string</code></td> </tr> </tbody> </table> </div><h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as one item in <strong>Daftar Laporan</strong>, wrapped in pagination (<code>data</code>, <code>links</code>, <code>meta</code>).</p>

### GET /api/v2/volcano/var/KRA/202612092400

status `200` · `application/json` · 2903 B · auth: bearer · shape: `object[4]` · file: `raw/10_laporan-aktivitas-by-code-dan-noticenumber.json`

documented params: `:code`, `:noticenumber`

| field | type |
|---|---|
| `gunung_api` | object |
| `gunung_api.code` | str |
| `gunung_api.nama` | str |
| `gunung_api.deskripsi` | str |
| `gunung_api.status` | int |
| `gunung_api.koordinat` | object |
| `gunung_api.koordinat.latitude` | float |
| `gunung_api.koordinat.longitude` | float |
| `gunung_api.elevation` | float |
| `laporan_terakhir` | object |
| `laporan_terakhir.noticenumber` | str |
| `laporan_terakhir.tanggal` | str |
| `laporan_terakhir.dibuat_oleh` | str |
| `laporan_terakhir.visual` | object |
| `laporan_terakhir.visual.deskripsi` | str |
| `laporan_terakhir.visual.lainnya` | str |
| `laporan_terakhir.visual.foto` | str |
| `laporan_terakhir.klimatologi` | object |
| `laporan_terakhir.klimatologi.deskripsi` | str |
| `laporan_terakhir.gempa` | object |
| `laporan_terakhir.gempa.deskripsi` | array |
| `laporan_terakhir.gempa.grafik` | str |
| `laporan_terakhir.rekomendasi` | str |
| `url` | str |
| `share` | object |
| `share.url` | str |
| `share.description` | str |
| `share.photo` | str |

<p>This endpoint is used to view a single activity report (VAR) by volcano code and that report's notice number.</p> <p>Legacy path : /api/v1/magma-var/{code}/{noticenumber}</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code></td> </tr> <tr> <td>noticenumber</td> <td>Report notice number (field <code>laporan_terakhir.noticenumber</code>)</td> <td><code>string</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as one item in <strong>Daftar Laporan</strong>.</p> <h4 id="errors">Errors</h4> <p>404 if the code + noticenumber combination is not found.</p>

### GET /api/v2/volcano/var/filter

status `200` · `application/json` · 43296 B · auth: bearer · shape: `object[12]` · file: `raw/11_cari-laporan.json`

query: `code=KRA`, `start_date=2026-11-01`, `end_date=2026-12-09`

documented params: `code`, `start_date`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `data.gunung_api` | object |
| `data.laporan_terakhir` | object |
| `data.url` | str |
| `data.share` | object |
| `current_page` | int |
| `from` | int |
| `last_page` | int |
| `path` | str |
| `per_page` | int |
| `to` | int |
| `total` | int |
| `first_page_url` | str |
| `last_page_url` | str |
| `next_page_url` | str |
| `prev_page_url` | null |

<p>This endpoint is used to search a volcano's activity reports (VAR) within a date range.</p> <p>Legacy path : /api/v1/magma-var/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>Each item in <code>data</code> has the same shape as one item in <strong>Daftar Laporan</strong>.</p> <p><strong>Note:</strong> this endpoint keeps the legacy <em>flat</em> pagination format — the page info sits at the top level next to <code>data</code>, not insi


## Geohazard API / Gunung Api / VEN

### GET /api/v2/volcano/ven

status `200` · `application/json` · 34929 B · auth: bearer · shape: `object[3]` · file: `raw/12_daftar-kejadian-letusan.json`

query: `page=1`

documented params: `page`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.code_ga` | str |
| `data.nama_gunung_api` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.elevation` | float |
| `data.local_date` | str |
| `data.local_time` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.foto` | str |
| `data.tingkat_aktivitas` | str |
| `data.rekomendasi` | str |
| `data.deskripsi` | object |
| `data.pelapor` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to get the list of eruption events (VEN — Volcano Eruption Notice) reported by volcano observation posts across Indonesia, newest first.</p> <p>Legacy path : /api/v1/home/gunung-api/informasi-letusan?page=1</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 events.</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>Response has 3 main keys: <code>data</code> (the events, fields below), <code>links</code> and <code>meta</code>.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>links</td> <td>4 keys: <ol><li><code>first</code> — first page of data.</li><li><code>last</code> — last page of data.</li><li><code>prev</code> — previous page (<code>null</code> on the first page).</li><li><code>next</code> — next page (<code>null</code> on the last page).</li></ol></td> <td><

### GET /api/v2/volcano/ven/15bb41f0-a32e-4b0b-b246-3b611fcea446

status `200` · `application/json` · 2694 B · auth: bearer · shape: `object[2]` · file: `raw/13_data-per-kejadian-letusan.json`

documented params: `:id`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | str |
| `data.code_ga` | str |
| `data.nama_gunung_api` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.elevation` | float |
| `data.local_date` | str |
| `data.local_time` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.foto` | str |
| `data.tingkat_aktivitas` | str |
| `data.rekomendasi` | str |
| `data.deskripsi` | object |
| `data.deskripsi.visual` | str |
| `data.deskripsi.instrumental` | str |
| `data.pelapor` | str |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |
| `data.share.photo` | str |

<p>This endpoint is used to get the detail of a single eruption event (VEN) by ID.</p> <p>Legacy path : /api/v1/home/gunung-api/informasi-letusan/{id}</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Eruption event ID (UUID, field <code>id</code> on Daftar Kejadian Letusan)</td> <td><code>string(uuid)</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as one item in <strong>Daftar Kejadian Letusan</strong>.</p> <h4 id="errors">Errors</h4> <p>404 if id is not found.</p>

### GET /api/v2/volcano/ven/latest

status `200` · `application/json` · 2694 B · auth: bearer · shape: `object[2]` · file: `raw/14_kejadian-letusan-terkini.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | str |
| `data.code_ga` | str |
| `data.nama_gunung_api` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.elevation` | float |
| `data.local_date` | str |
| `data.local_time` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.foto` | str |
| `data.tingkat_aktivitas` | str |
| `data.rekomendasi` | str |
| `data.deskripsi` | object |
| `data.deskripsi.visual` | str |
| `data.deskripsi.instrumental` | str |
| `data.pelapor` | str |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |
| `data.share.photo` | str |

<p>This endpoint gives the latest reported eruption event (VEN), across all volcanoes in Indonesia.</p> <p>Legacy path : /api/v1/home/gunung-api/informasi-letusan/latest</p> <p>Response has the same shape as one item in <strong>Daftar Kejadian Letusan</strong>.</p>

### GET /api/v2/volcano/ven/filter

status `200` · `application/json` · 335 B · auth: bearer · shape: `object[3]` · file: `raw/15_cari-kejadian-letusan.json`

query: `code=KRA`, `start_date=2026-11-01`, `end_date=2026-12-09`

documented params: `code`, `start_date`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | null |
| `meta` | object |
| `meta.from` | null |
| `meta.path` | str |
| `meta.to` | null |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to search a volcano's eruption events (VEN) within a date range.</p> <p>Legacy path : /api/v1/home/gunung-api/informasi-letusan/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as <strong>Daftar Kejadian Letusan</strong>, wrapped in pagination.</p>


## Geohazard API / Gunung Api / VONA

### GET /api/v2/volcano/vona

status `200` · `application/json` · 16276 B · auth: bearer · shape: `object[3]` · file: `raw/16_daftar-vona.json`

| field | type |
|---|---|
| `data` | array |
| `data.uuid` | str |
| `data.noticenumber` | str |
| `data.issued` | str |
| `data.issued_utc` | str |
| `data.code_id` | str |
| `data.smithsonian_id` | int |
| `data.volcano` | str |
| `data.cu_code` | str |
| `data.prev_code` | str |
| `data.location` | str |
| `data.vas` | str |
| `data.vch_summit` | float |
| `data.vch_asl` | int |
| `data.vch_other` | str |
| `data.remarks` | null |
| `data.type` | str |
| `data.sent` | bool |
| `data.volcano_information` | object |
| `data.description` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to get the list of VONAs (Volcano Observatory Notice for Aviation) issued by volcano observation posts across Indonesia, newest first.</p> <p>Legacy path : /api/v1/vona</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 VONAs.</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>Response has 3 main keys: <code>data</code> (the VONAs, fields below), <code>links</code> and <code>meta</code>.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>links</td> <td>4 keys: <ol><li><code>first</code> — first page of data.</li><li><code>last</code> — last page of data.</li><li><code>prev</code> — previous page (<code>null</code> on the first page).</li><li><code>next</code> — next page (<code>null</code> on the last page).</li></ol></td> <td><code>object</code></td> </tr> <tr> <td>m

### GET /api/v2/volcano/vona/eaac5716-33a5-42a9-9ee6-183f855635b7

status `200` · `application/json` · 828 B · auth: bearer · shape: `object[2]` · file: `raw/17_vona-by-id.json`

documented params: `:uuid`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.uuid` | str |
| `data.noticenumber` | str |
| `data.issued` | str |
| `data.issued_utc` | str |
| `data.code_id` | str |
| `data.smithsonian_id` | int |
| `data.volcano` | str |
| `data.cu_code` | str |
| `data.prev_code` | str |
| `data.location` | str |
| `data.vas` | str |
| `data.vch_summit` | float |
| `data.vch_asl` | int |
| `data.vch_other` | str |
| `data.remarks` | null |
| `data.type` | str |
| `data.sent` | bool |
| `data.volcano_information` | object |
| `data.volcano_information.code` | str |
| `data.volcano_information.name` | str |
| `data.volcano_information.latitude` | float |
| `data.volcano_information.longitude` | float |
| `data.volcano_information.elevation` | float |
| `data.description` | str |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |

<p>This endpoint is used to get the detail of a single VONA by ID.</p> <p>Legacy path : /api/v1/vona/{uuid}</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>VONA ID (UUID, field <code>uuid</code> on Daftar VONA)</td> <td><code>string(uuid)</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as one item in <strong>Daftar VONA</strong>.</p> <h4 id="errors">Errors</h4> <p>404 if id is not found.</p>

### GET /api/v2/volcano/vona/latest

status `200` · `application/json` · 828 B · auth: bearer · shape: `object[2]` · file: `raw/18_vona-terkini.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.uuid` | str |
| `data.noticenumber` | str |
| `data.issued` | str |
| `data.issued_utc` | str |
| `data.code_id` | str |
| `data.smithsonian_id` | int |
| `data.volcano` | str |
| `data.cu_code` | str |
| `data.prev_code` | str |
| `data.location` | str |
| `data.vas` | str |
| `data.vch_summit` | float |
| `data.vch_asl` | int |
| `data.vch_other` | str |
| `data.remarks` | null |
| `data.type` | str |
| `data.sent` | bool |
| `data.volcano_information` | object |
| `data.volcano_information.code` | str |
| `data.volcano_information.name` | str |
| `data.volcano_information.latitude` | float |
| `data.volcano_information.longitude` | float |
| `data.volcano_information.elevation` | float |
| `data.description` | str |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |

<p>Shows the latest VONA across all volcanoes in Indonesia.</p> <p>Legacy path : /api/v1/vona/latest</p> <p>Response has the same shape as one item in <strong>Daftar VONA</strong>.</p>

### GET /api/v2/volcano/vona/filter

status `200` · `application/json` · 2116 B · auth: bearer · shape: `object[3]` · file: `raw/19_cari-vona.json`

query: `code=KRA`, `start_date=2026-11-01`, `end_date=2026-12-09`

documented params: `code`, `start_date`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `data.uuid` | str |
| `data.noticenumber` | str |
| `data.issued` | str |
| `data.issued_utc` | str |
| `data.code_id` | str |
| `data.smithsonian_id` | int |
| `data.volcano` | str |
| `data.cu_code` | str |
| `data.prev_code` | str |
| `data.location` | str |
| `data.vas` | str |
| `data.vch_summit` | float |
| `data.vch_asl` | int |
| `data.vch_other` | str |
| `data.remarks` | str |
| `data.type` | str |
| `data.sent` | bool |
| `data.volcano_information` | object |
| `data.description` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | null |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to search a volcano's VONAs within a date range.</p> <p>Legacy path : /api/v1/vona/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as <strong>Daftar VONA</strong>, wrapped in pagination.</p>


## Geohazard API / Gunung Api / Visual

### GET /api/v2/volcano/visual

status `200` · `application/json` · 2557 B · auth: bearer · shape: `object[2]` · file: `raw/20_visual-monitoring.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.total` | int |
| `data.offset` | int |
| `data.limit` | int |
| `data.data` | array |

<p>This endpoint is used to get the list of active, published CCTV/IRCAM/Thermal cameras, grouped by volcano. Images come straight from outpost-hub live stream; each request returns whatever frame is latest at that moment.</p> <p>Legacy path : /api/v1/home/gunung-api/cctv</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>volcano_code</td> <td>Filter by volcano code</td> <td><code>string</code>, optional</td> </tr> <tr> <td>page</td> <td>Page number, <strong>starting at 0</strong> (not 1)</td> <td><code>int</code>, optional, default <code>0</code></td> </tr> <tr> <td>size</td> <td>Items per page</td> <td><code>int</code>, optional, default <code>10</code></td> </tr> <tr> <td>search</td> <td>Case-insensitive partial match on volcano name or station</td> <td><code>string</code>, optional</td> </tr> </tbody> </table> </div><p>Example: <code>{{url}}/api/v2/volcano/visual?volcano_code=KRA&amp;page=0&amp;size=20</code></p> <h4 id="response">Response</h4> <p>Inside <code>data</code>:</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> 

### GET /api/v2/volcano/visual/AMB:PAMB:CCTV:0/detail

status `200` · `application/json` · 268 B · auth: bearer · shape: `object[2]` · file: `raw/21_visual-by-id.json`

documented params: `:id`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | str |
| `data.volcano_code` | str |
| `data.volcano_name` | str |
| `data.station` | str |
| `data.sensor` | str |
| `data.hit` | int |
| `data.captured_at` | str |
| `data.urls` | array |

<p>This endpoint is used to get the detail of a single CCTV/IRCAM/Thermal camera by id (natural key), taken from the <code>id</code> field on Visual Monitoring.</p> <p>id can be gathered from /api/v2/volcano/visual response</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Camera natural key, format <code>{volcano_code}:{station}:{sensor}:{index}</code>, e.g. <code>KRA:LV93:CCTV:0</code> (<code>index</code> = camera number at that station, from 0). Any other shape returns 404</td> <td><code>string</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as one item in <strong>Visual Monitoring</strong>.</p> <h4 id="errors">Errors</h4> <p>404 if id is not found / camera is not published.</p>


## Geohazard API / Gunung Api / Seismik

### GET /api/v2/volcano/helicorder

status `200` · `application/json` · 3265 B · auth: bearer · shape: `object[2]` · file: `raw/22_helicorder.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.total` | int |
| `data.offset` | int |
| `data.limit` | int |
| `data.data` | array |

<p>This endpoint is used to get the list of active, published seismometers, with a preview of their helicorder recording.</p> <p>Legacy path : /api/winston/helicorder</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>volcano_code</td> <td>Filter by volcano code</td> <td><code>string</code>, optional</td> </tr> <tr> <td>page</td> <td>Page number, <strong>starting at 0</strong> (not 1)</td> <td><code>int</code>, optional, default <code>0</code></td> </tr> <tr> <td>size</td> <td>Items per page</td> <td><code>int</code>, optional, default <code>10</code></td> </tr> <tr> <td>search</td> <td>Case-insensitive partial match on volcano name</td> <td><code>string</code>, optional</td> </tr> </tbody> </table> </div><p>Example: <code>{{url}}/api/v2/volcano/helicorder?volcano_code=SMR&amp;page=0&amp;size=20</code></p> <h4 id="response">Response</h4> <p>Inside <code>data</code>:</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>total</td> <td>Total n

### GET /api/v2/volcano/helicorder/GTOH_EHZ_VG_00/detail

status `200` · `application/json` · 337 B · auth: bearer · shape: `object[2]` · file: `raw/23_render.json`

documented params: `:scnl`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | int |
| `data.volcano_code` | str |
| `data.volcano_name` | str |
| `data.scnl` | str |
| `data.station` | str |
| `data.channel` | str |
| `data.network` | str |
| `data.location` | str |
| `data.hit` | int |
| `data.preview` | object |
| `data.preview.token` | null |
| `data.preview.original_file_name` | str |
| `data.preview.url` | str |
| `data.preview.caption` | null |

<p>This endpoint is used to get the detail of a single seismometer, including the full-size helicorder image, by SCNL code.</p> <p>Legacy path : /api/winston/helicorder/{scnl}</p> <h4 id="url-variable">URL variable</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>scnl</td> <td>Seismometer SCNL code (<code>scnl</code> field on Helicorder), e.g. <code>PSAG_EHZ_VG_00</code></td> <td><code>string</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as one item in <strong>Helicorder</strong>; <code>preview.url</code> on this endpoint points to the full-size helicorder image (not the thumbnail).</p> <p>The helicorder image is rendered on-demand (not a static file) and refreshes every few minutes — don't cache this URL client-side for longer than a few minutes.</p> <h4 id="errors">Errors</h4> <p>404 if scnl is not found / seismometer is not published.</p>


## Geohazard API / Gerakan Tanah

### GET /api/v2/ground-movement

status `200` · `application/json` · 29380 B · auth: bearer · shape: `object[3]` · file: `raw/24_daftar-tanggapan-gerakan-tanah.json`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.judul` | str |
| `data.pelapor` | str |
| `data.local_datetime` | str |
| `data.updated_at` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.provinsi` | str |
| `data.kabupaten_kota` | str |
| `data.kecamatan` | str |
| `data.kelurahan` | str |
| `data.deskripsi` | str |
| `data.kerentanan` | str |
| `data.rekomendasi` | str |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>Gives the list of ground-movement events and the responses made for them. Sorted by most recent report.</p> <hr /> <h4 id="request-parameters">Request Parameters</h4> <p>Example: <code>https://vsi.esdm.go.id/data/api/v2/ground-movement?page=10</code></p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><hr /> <h4 id="responses">Responses</h4> <p>Notes on the response:</p> <ol> <li>Response has 3 main keys: <code>data</code>, <code>links</code>, and <code>meta</code>.</li> <li>Each main key has its own subkeys.</li> <li><code>deskripsi</code>, <code>kerentanan</code> and <code>rekomendasi</code> are <strong>plain-text excerpts</strong>: HTML removed, cut at 300 characters with <code>…</code> appended when longer. The full text is on <strong>Gerakan Tanah by ID</strong> (use <code>id</code>).</li> </ol> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> 

### GET /api/v2/ground-movement/65e862d6-9f63-4bca-9e76-f2088a01c3dc

status `200` · `application/json` · 37424 B · auth: bearer · shape: `object[2]` · file: `raw/25_gerakan-tanah-by-id.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.laporan` | object |
| `data.laporan.id` | str |
| `data.laporan.peta` | null |
| `data.laporan.pelapor` | str |
| `data.laporan.judul` | str |
| `data.laporan.local_date` | str |
| `data.laporan.local_time` | str |
| `data.laporan.local_datetime` | str |
| `data.laporan.time_zone` | str |
| `data.laporan.iso_datetime` | str |
| `data.laporan.updated_at` | str |
| `data.laporan.tingkat_kerentanan` | array |
| `data.laporan.deskripsi` | str |
| `data.laporan.foto_sosialisasi` | str |
| `data.laporan.foto_kejadian` | array |
| `data.rekomendasi` | array |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |

<p>This endpoint is used to view a ground-movement event report's detail by report ID.</p> <hr /> <h4 id="url-variable">URL variable</h4> <p>Example: <code>https://vsi.esdm.go.id/data/api/v2/ground-movement/{id}</code></p> <p><code>id</code> is the report ID (field <code>id</code> on <strong>Daftar Tanggapan Gerakan Tanah</strong>), so the URL becomes: <code>https://vsi.esdm.go.id/data/api/v2/ground-movement/65e862d6-9f63-4bca-9e76-f2088a01c3dc</code></p> <p>Replace the ID at the end of this request's URL to look up another report. Every call increments the report's view count.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Ground-movement report ID</td> <td><code>string(uuid)</code></td> </tr> </tbody> </table> </div><p>Errors: <code>404</code> if <code>id</code> is not found or not published.</p> <hr /> <h3 id="responses">Responses</h3> <p>Fields inside <code>data</code>:</p> <ol> <li><code>laporan</code> — general information about the ground-movement report.</li> <li><code>rekomendasi</code> — given once a study and analysis of the event has been completed.<

### GET /api/v2/ground-movement/latest

status `200` · `application/json` · 37424 B · auth: bearer · shape: `object[2]` · file: `raw/26_tanggapan-kejadian-terkini.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.laporan` | object |
| `data.laporan.id` | str |
| `data.laporan.peta` | null |
| `data.laporan.pelapor` | str |
| `data.laporan.judul` | str |
| `data.laporan.local_date` | str |
| `data.laporan.local_time` | str |
| `data.laporan.local_datetime` | str |
| `data.laporan.time_zone` | str |
| `data.laporan.iso_datetime` | str |
| `data.laporan.updated_at` | str |
| `data.laporan.tingkat_kerentanan` | array |
| `data.laporan.deskripsi` | str |
| `data.laporan.foto_sosialisasi` | str |
| `data.laporan.foto_kejadian` | array |
| `data.rekomendasi` | array |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |

<p>This endpoint is used to give the detail of the latest ground-movement event report. Same response shape as <strong>Gerakan Tanah by ID</strong>. Every call increments that report's view count.</p> <hr /> <h4 id="responses">Responses</h4> <p>Fields inside <code>data</code>:</p> <ol> <li><code>laporan</code> — general information about the ground-movement report.</li> <li><code>rekomendasi</code> — given once a study and analysis of the event has been completed.</li> <li><code>share</code> — for social media sharing.</li> </ol> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>laporan.id</td> <td>Ground-movement report ID</td> <td><code>string(uuid)</code></td> </tr> <tr> <td>laporan.peta</td> <td>URL to the Landslide Vulnerability Zone (ZKGT) map — <strong>not yet implemented, currently always <code>null</code></strong></td> <td><code>string|null</code></td> </tr> <tr> <td>laporan.pelapor</td> <td>Name of the person who filed the response</td> <td><code>string</code></td> </tr> <tr> <td>laporan.judul</td> <td>Ground-movement response title</td> <td><code>string</code></td> </tr

### GET /api/v2/ground-movement/filter

status `200` · `application/json` · 4245 B · auth: bearer · shape: `object[3]` · file: `raw/27_cari-tanggapan-kejadian.json`

query: `start_date=2026-11-01`, `end_date=2026-12-09`, `search=`, `province_id=`, `city_id=`, `page=1`

documented params: `start_date`, `end_date`, `page`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.judul` | str |
| `data.pelapor` | str |
| `data.local_datetime` | str |
| `data.updated_at` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.provinsi` | str |
| `data.kabupaten_kota` | str |
| `data.kecamatan` | str |
| `data.kelurahan` | str |
| `data.deskripsi` | str |
| `data.kerentanan` | str |
| `data.rekomendasi` | str |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | null |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>Returns published event responses and investigation reports. Send a bearer JWT. All query parameters are optional and combine with AND.</p> <h4 id="query-parameters">Query parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Meaning</th> </tr> </thead> <tbody> <tr> <td>start_date</td> <td>First event date, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>end_date</td> <td>Last event date, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>search</td> <td>Case-insensitive partial match on title, author, source, location names and report text, including migrated reports. Also searches event type, impact and cause on event responses, and hamlet, findings and report output on investigations.</td> </tr> <tr> <td>province_id</td> <td>Exact province ID from <strong>Daftar Provinsi</strong>.</td> </tr> <tr> <td>city_id</td> <td>Exact city or regency ID from the selected province's <strong>Daftar Kabupaten dan Kota</strong>.</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> </tr> </tbody> </table> </div><p>Example request</p> <p><code>GET {{url}}/api/v2/ground-movement/filter?start_date=2026-


## Geohazard API / Gempa Bumi

### GET /api/v2/earthquake-tsunami

status `200` · `application/json` · 44655 B · auth: bearer · shape: `object[3]` · file: `raw/28_daftar-kajian-gempa-bumi.json`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.judul` | str |
| `data.deskripsi` | str |
| `data.rekomendasi` | str |
| `data.date` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.magnitude` | float |
| `data.kedalaman` | float |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.lokasi` | str |
| `data.kota_terdekat` | str |
| `data.zone` | str |
| `data.intensitas` | null |
| `data.berpotensi_tsunami` | bool |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>Gives the list of felt-earthquake and &gt;5.0-magnitude earthquake studies. Sorted by most recent report.</p> <hr /> <h4 id="request-parameters">Request Parameters</h4> <p>Example: <code>https://vsi.esdm.go.id/data/api/v2/earthquake-tsunami?page=10</code></p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><hr /> <h4 id="responses">Responses</h4> <p>Notes on the response:</p> <ol> <li>Response has 3 main keys: <code>data</code>, <code>links</code>, and <code>meta</code>.</li> <li>Each main key has its own subkeys.</li> </ol> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>data</td> <td>All data related to the earthquake/tsunami studies</td> <td><code>array</code></td> </tr> <tr> <td>links</td> <td>4 keys: <ol><li><code>first</code> — first page of data.</li><li><code>last</code> — last page of data.</l

### GET /api/v2/earthquake-tsunami/499c72d6-27f3-4c2c-82f7-5ecbde2f2644

status `200` · `application/json` · 3149 B · auth: bearer · shape: `object[2]` · file: `raw/29_gempa-by-id.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | str |
| `data.judul` | str |
| `data.deskripsi` | str |
| `data.rekomendasi` | str |
| `data.date` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.magnitude` | float |
| `data.kedalaman` | float |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.lokasi` | str |
| `data.kota_terdekat` | str |
| `data.zone` | str |
| `data.intensitas` | null |
| `data.berpotensi_tsunami` | bool |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |

<p>This endpoint is used to view an earthquake/tsunami study report's detail by report ID.</p> <hr /> <h4 id="url-variable">URL variable</h4> <p>Example: <code>https://vsi.esdm.go.id/data/api/v2/earthquake-tsunami/{id}</code></p> <p><code>id</code> is the report ID (field <code>id</code> on <strong>Daftar Kajian Gempa Bumi</strong>), so the URL becomes: <code>https://vsi.esdm.go.id/data/api/v2/earthquake-tsunami/425e2970-1de8-4678-aeaa-f272f1b3d69d</code></p> <p>Replace the ID at the end of this request's URL to look up another report.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Earthquake study ID</td> <td><code>string(uuid)</code></td> </tr> </tbody> </table> </div><p>Errors: <code>404</code> if <code>id</code> is not found.</p> <hr /> <h3 id="responses">Responses</h3> <p>Fields inside <code>data</code> (same shape as one item in <strong>Daftar Kajian Gempa Bumi</strong>):</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Report ID (UUID)</

### GET /api/v2/earthquake-tsunami/latest

status `200` · `application/json` · 3149 B · auth: bearer · shape: `object[2]` · file: `raw/30_kejadian-gempa-bumi-terkini.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.id` | str |
| `data.judul` | str |
| `data.deskripsi` | str |
| `data.rekomendasi` | str |
| `data.date` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.magnitude` | float |
| `data.kedalaman` | float |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.lokasi` | str |
| `data.kota_terdekat` | str |
| `data.zone` | str |
| `data.intensitas` | null |
| `data.berpotensi_tsunami` | bool |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `data.share.url` | str |
| `data.share.description` | str |

<p>Shows the latest earthquake study. Response is stored in <code>data</code> (same shape as one item in <strong>Daftar Kajian Gempa Bumi</strong>), covering:</p> <hr /> <h4 id="responses">Responses</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>id</td> <td>Report ID (UUID)</td> <td><code>string(uuid)</code></td> </tr> <tr> <td>judul</td> <td>Earthquake/tsunami study title</td> <td><code>string</code></td> </tr> <tr> <td>deskripsi</td> <td>Earthquake/tsunami study description (HTML)</td> <td><code>string</code></td> </tr> <tr> <td>rekomendasi</td> <td>Recommendation based on the study (HTML)</td> <td><code>string</code></td> </tr> <tr> <td>date</td> <td>Event time in WIB; same value as <code>local_datetime</code>, kept for legacy clients</td> <td><code>datetime:Y-m-d H:i:s</code></td> </tr> <tr> <td>local_datetime</td> <td>Event time in WIB</td> <td><code>datetime:Y-m-d H:i:s</code></td> </tr> <tr> <td>time_zone</td> <td>Time zone of <code>local_datetime</code>; always <code>WIB</code></td> <td><code>string</code></td> </tr> <tr> <td>magnitude</td> <td>Earthquake magnitude

### GET /api/v2/earthquake-tsunami/filter

status `200` · `application/json` · 26274 B · auth: bearer · shape: `object[3]` · file: `raw/31_cari-kejadian-gempa-bumi.json`

query: `start_date=2026-11-01`, `end_date=2026-12-09`, `search=`, `page=1`

documented params: `start_date`, `end_date`, `page`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.judul` | str |
| `data.deskripsi` | str |
| `data.rekomendasi` | str |
| `data.date` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.magnitude` | float |
| `data.kedalaman` | float |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.lokasi` | str |
| `data.kota_terdekat` | str |
| `data.zone` | str |
| `data.intensitas` | null |
| `data.berpotensi_tsunami` | bool |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | null |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>Returns earthquakes with a published analysis. Send a bearer JWT. All query parameters are optional and combine with AND.</p> <h4 id="query-parameters">Query parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Meaning</th> </tr> </thead> <tbody> <tr> <td>start_date</td> <td>First earthquake date in WIB, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>end_date</td> <td>Last earthquake date in WIB, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>search</td> <td>Case-insensitive partial match on the affected area or region.</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> </tr> </tbody> </table> </div><p>Example request</p> <p><code>GET {{url}}/api/v2/earthquake-tsunami/filter?search=Bandung&amp;start_date=2024-12-19&amp;end_date=2025-01-06</code></p> <hr /> <h4 id="responses">Responses</h4> <p>Same shape as <strong>Daftar Kajian Gempa Bumi</strong>:</p> <ol> <li>Response has 3 main keys: <code>data</code>, <code>links</code>, and <code>meta</code>.</li> <li>Each main key has its own subkeys.</li> </ol> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th


## Geohazard API / Geohazard Dashboard

### GET /api/v2/geohazard-dashboard/gunung-api

status `200` · `application/json` · 1058 B · auth: bearer · shape: `object[2]` · file: `raw/32_tingkat-aktivitas-gunung-api.json`

| field | type |
|---|---|
| `url` | str |
| `latest` | array |
| `latest.level` | int |
| `latest.status` | str |
| `latest.jumlah` | int |
| `latest.daftar_gunungapi` | array |

<p>Shows a summary of the number of volcanoes per current activity level — same data as Tingkat Aktivitas Gunung Api in the Gunung Api folder, re-served for dashboard use.</p> <h4 id="response">Response</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>url</td> <td>Not used by this endpoint, always an empty string</td> <td><code>string</code></td> </tr> <tr> <td>latest</td> <td>Summary per activity level. Always 4 entries, one per level (a level with no volcano has <code>jumlah</code> <code>0</code> and an empty list)</td> <td><code>array</code></td> </tr> <tr> <td>latest[].level</td> <td>Volcano activity level, <code>1</code> (lowest) to <code>4</code> (highest)</td> <td><code>int</code></td> </tr> <tr> <td>latest[].status</td> <td>Activity level label, e.g. <code>Level I (Normal)</code>, <code>Level II (Waspada)</code>, <code>Level III (Siaga)</code>, <code>Level IV (Awas)</code></td> <td><code>string</code></td> </tr> <tr> <td>latest[].jumlah</td> <td>Number of volcanoes at this activity level</td> <td><code>int</code></td> </tr> <tr> <td>latest[].daftar_gunungapi</td> <td

### GET /api/v2/geohazard-dashboard/rektek

status `200` · `application/json` · 919 B · auth: bearer · shape: `object[3]` · file: `raw/33_rekomendasi-teknis.json`

| field | type |
|---|---|
| `lapsus` | object |
| `lapsus.date` | str |
| `lapsus.context` | str |
| `lapsus.url` | str |
| `gerakan-tanah` | object |
| `gerakan-tanah.date` | str |
| `gerakan-tanah.context` | str |
| `gerakan-tanah.url` | str |
| `analisis-geologi` | object |
| `analisis-geologi.date` | str |
| `analisis-geologi.context` | str |
| `analisis-geologi.url` | str |

<p>This endpoint is used to get a summary of the latest technical recommendations across 3 domains: latest press release, latest ground-movement response, and latest earthquake geological analysis. Any of these keys can be <code>null</code> if that domain has never had published data.</p> <h4 id="response">Response</h4> <p>The response is a plain JSON object with <code>lapsus</code>, <code>gerakan-tanah</code> and <code>analisis-geologi</code> at the top level — <strong>no</strong> <code>success</code>/<code>data</code> wrapper. Note the keys use hyphens, not underscores.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>lapsus.date</td> <td>Publication date of the latest press release, <code>Y-m-d H:i:s</code></td> <td><code>string|null</code></td> </tr> <tr> <td>lapsus.context</td> <td>Title of the latest press release</td> <td><code>string|null</code></td> </tr> <tr> <td>lapsus.url</td> <td>URL to the latest press release on MAGMA Indonesia</td> <td><code>string|null</code></td> </tr> <tr> <td>gerakan-tanah.date</td> <td>Date of the latest ground-movement event (response or

### GET /api/v2/geohazard-dashboard/statistics

status `200` · `application/json` · 27 B · auth: bearer · shape: `object[3]` · file: `raw/34_statistics.json`

query: `period=1`

documented params: `period`

| field | type |
|---|---|
| `var` | int |
| `ven` | int |
| `vona` | int |

<p>This endpoint is used to get the number of reports (VAR, VEN, VONA) published in the last N days.</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>period</td> <td>Number of days to look back (today counts as day 1)</td> <td><code>int</code>, optional, default <code>1</code>, minimum <code>1</code></td> </tr> </tbody> </table> </div><h4 id="response">Response</h4> <p>The response is a plain JSON object with the three counts at the top level — <strong>no</strong> <code>success</code>/<code>data</code> wrapper.</p> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>var</td> <td>Number of Volcano Activity Reports (VAR) published in the period</td> <td><code>int</code></td> </tr> <tr> <td>ven</td> <td>Number of Volcano Eruption Notices (VEN) published in the period</td> <td><code>int</code></td> </tr> <tr> <td>vona</td> <td>Number of VONAs published in the period</td> <td><code>int</code></td> </tr> </tbody> </table> </div>


## Geohazard API / Wilayah Administratif

### GET /api/v2/area/provinces

status `200` · `application/json` · 1334 B · auth: bearer · shape: `object[2]` · file: `raw/35_daftar-provinsi.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | array |
| `data.id` | str |
| `data.name` | str |

<p>Lists provinces alphabetically. Use the selected province ID in the city and regency request. Send a bearer JWT. The response contains success and a data array of {id, name} objects. Both fields are strings.</p>

### GET /api/v2/area/provinces/11/cities

status `200` · `application/json` · 1012 B · auth: bearer · shape: `object[2]` · file: `raw/36_daftar-kabupaten-dan-kota.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | array |
| `data.id` | str |
| `data.name` | str |

<p>Path: <code>/api/v2/area/provinces/{province_id}/cities</code>. <code>province_id</code> is a string ID from Daftar Provinsi; this request uses <code>11</code> (Aceh) — replace it in the URL, e.g. <code>32</code> for Jawa Barat. Lists only cities and regencies of that province, sorted by name. An unknown province returns an empty list. Send a bearer JWT. The response contains success and a data array of {id, name} objects. Both fields are strings.</p>

### GET /api/v2/area/cities/1107/districts

status `200` · `application/json` · 471 B · auth: bearer · shape: `object[2]` · file: `raw/37_daftar-kecamatan.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | array |
| `data.id` | str |
| `data.name` | str |

<p>Path: <code>/api/v2/area/cities/{city_id}/districts</code>. <code>city_id</code> is a string ID from Daftar Kabupaten dan Kota; this request uses <code>1107</code> (Kabupaten Aceh Barat) — replace it in the URL, e.g. <code>3273</code> for Kota Bandung. Lists only districts of that city or regency, sorted by name. An unknown city returns an empty list. Send a bearer JWT. The response contains success and a data array of {id, name} objects. Both fields are strings.</p>


## Geospatial API

### GET /api/public/geohazard/my-location

status `200` · `application/json` · 980 B · auth: none · shape: `object[2]` · file: `raw/38_geohazard-location-awareness.json`

query: `lat=-7.542`, `lng=110.446`

documented params: `lat`, `lng`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.provinsi` | str |
| `data.kab_kota` | str |
| `data.volcano` | object |
| `data.volcano.id` | int |
| `data.volcano.object_id1` | int |
| `data.volcano.namobj` | str |
| `data.volcano.fcode` | str |
| `data.volcano.lcode` | str |
| `data.volcano.remark` | str |
| `data.volcano.indga` | int |
| `data.volcano_advisory` | null |
| `data.ground_movement` | object |
| `data.ground_movement.id` | int |
| `data.ground_movement.objectid` | int |
| `data.ground_movement.unsur` | str |
| `data.ground_movement.keterangan` | str |
| `data.ground_movement.wilayah` | str |
| `data.ground_movement.zona` | str |
| `data.ground_movement.lcode` | str |
| `data.earthquake` | object |
| `data.earthquake.objectid` | int |
| `data.earthquake.krbid` | str |
| `data.earthquake.kelas` | str |
| `data.earthquake.namobj` | str |
| `data.earthquake.lcode` | str |
| `data.earthquake.fcode` | str |
| `data.tsunami` | null |

<p>No auth required. Point-in-polygon hazard lookup — given a coordinate, returns the administrative area (province/regency) and any hazard zones (volcano, ground movement, earthquake, tsunami) it falls inside.</p> <h3 id="params">Params</h3> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Param</th> <th>Required</th> <th>Range</th> </tr> </thead> <tbody> <tr> <td><code>lat</code></td> <td>yes</td> <td>-11.5 to 6.5</td> </tr> <tr> <td><code>lng</code></td> <td>yes</td> <td>94.5 to 141.5</td> </tr> </tbody> </table> </div><p>Range covers Indonesia. Out-of-range or missing values return <code>400</code>.</p> <h3 id="response">Response</h3> <pre class="click-to-expand-wrapper is-snippet-wrapper"><code class="language-json">{   "success": true,   "data": {     "provinsi": "JAWA TENGAH",     "kab_kota": "MAGELANG",     "volcano": { "id": 254, "namobj": "MERAPI", "...": "..." },     "volcano_advisory": null,     "ground_movement": { "unsur": "Tinggi", "...": "..." },     "earthquake": { "kelas": "Kawasan Rawan Bencana Gempabumi Rendah", "...": "..." },     "tsunami": null   } } </code></pre> <p>Each hazard field (<code>volcano</code>, <code>volcano_advisory

### GET /api/public/geohazard/map-layer/layers

status `200` · `application/json` · 80 B · auth: none · shape: `object[2]` · file: `raw/39_workspaces-layers.json`

| field | type |
|---|---|
| `success` | bool |
| `data` | object |
| `data.workspaces` | array |
| `data.layers` | array |

<p>No auth. Lists the GeoServer workspaces this deployment allows, so a client does not have to hardcode them.</p> <p>GetCapabilities is disabled on the WMS Layer by default. Full layer names are provided directly to the requesting institution through a separate official channel upon request.</p> <h4 id="response">Response</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>data.workspaces</td> <td>Allowed GeoServer workspaces, the part before <code>:</code> in a WMS <code>layers</code> value</td> <td><code>array</code> of <code>string</code></td> </tr> <tr> <td>data.layers</td> <td>Always an empty list on this public endpoint — layer names come through the official channel above</td> <td><code>array</code></td> </tr> </tbody> </table> </div>

### GET /api/public/geohazard/map-layer/wms

status `200` · `image/png` · 2991 B · auth: none · shape: `non-JSON` · file: `raw/40_wms-layer.png`

query: `service=WMS`, `request=GetMap`, `layers=stakeholder_pvmbg:Jabar_Zonasi`, `styles=`, `format=image/png`, `transparent=true`, `version=1.1.1`, `tiled=true`, `width=256`, `height=256`, `srs=EPSG:3857`, `bbox=11892990.104947144,-724011.5319171896,11893601.601173425,-723400.0356909074`

documented params: `service`, `request`, `layers`, `format`, `transparent`, `version`, `tiled`, `width`, `height`, `srs`, `bbox`

<p>GeoServer WMS proxy via GeoWebCache — no auth. Single URL for GetMap, GetFeatureInfo and GetLegendGraphic; whatever your map client appends is forwarded as-is.</p> <p>This endpoint requires:</p> <ul> <li><p><code>version=1.1.1</code></p> </li> <li><p><code>srs</code></p> </li> <li><p><code>tiled=true</code></p> </li> <li><p>a bbox aligned to the tile grid for that srs/zoom level</p> </li> </ul> <h3 id="operations">Operations</h3> <ul> <li><p><strong>GetMap</strong> (shown in this example): <code>layers</code>, <code>bbox</code>, <code>width</code>, <code>height</code>, <code>format</code>, <code>srs</code>, <code>version</code>, <code>tiled</code></p> </li> <li><p><strong>GetFeatureInfo</strong>: same as GetMap plus <code>query_layers</code>, <code>info_format</code>, and click point <code>i</code>/<code>j</code></p> </li> <li><p><strong>GetLegendGraphic</strong>: <code>layer</code> and <code>format</code> only</p> </li> </ul> <p><code>layers</code> must be <code>workspace:layer_name</code> — see the sibling <strong>Workspaces &amp; Layers</strong> request for allowed values.</p> <h3 id="integration">Integration</h3> <p>Don't hand-build <code>bbox</code>/<code>width</code>/<code


## Common Alerting Protocol (CAP)

### GET /api/public/cap/feed

status `500` · `application/json` · 42 B · auth: none · shape: `object[1]` · file: `raw/41_feed.json`

| field | type |
|---|---|
| `message` | str |

<p>Shows the curated Atom feed of the latest VONAs and VENs, in CAP v1.2 format — the entry point for finding the Notice Number (VONA) and UUID (VEN) used by the other CAP endpoints.</p> <p>Response: Atom XML (<code>application/atom+xml</code>). Content changes as new notices are published, publicly cached for 30 seconds.</p>

### GET /api/public/cap/vona/2026SMR2320

status `500` · `application/json` · 42 B · auth: none · shape: `object[1]` · file: `raw/42_vona-by-notice-number.json`

documented params: `:noticeNumber`

| field | type |
|---|---|
| `message` | str |

<p>Shows VONA information by Notice Number, in Common Alerting Protocol (CAP) v1.2 XML format. Notice Number can be obtained from Feed.</p> <p>Response: XML (<code>application/xml</code>), not JSON — suited to standard CAP consumer systems (e.g. aviation warning systems). Immutable per notice, publicly cached for 6 hours.</p>

### GET /api/public/cap/vona/latest/263300

status `500` · `application/json` · 42 B · auth: none · shape: `object[1]` · file: `raw/43_vona-by-volcano.json`

documented params: `:smithsonianId`

| field | type |
|---|---|
| `message` | str |

<p>Shows the latest VONA for a single volcano, in CAP v1.2 XML format. The path parameter is the Smithsonian ID (not the PVMBG volcano code) — available from <a href="https://volcano.si.edu/">https://volcano.si.edu/</a> or from the <code>smithsonian_id</code> field on Daftar VONA / Daftar Gunung Api Aktif.</p> <p>Response: XML. Since "latest" changes over time, publicly cached for only 30 seconds.</p>

### GET /api/public/cap/ven/15bb41f0-a32e-4b0b-b246-3b611fcea446

status `500` · `application/json` · 42 B · auth: none · shape: `object[1]` · file: `raw/44_ven-by-uuid.json`

documented params: `:uuid`

| field | type |
|---|---|
| `message` | str |

<p>Shows a single eruption event (VEN), in CAP v1.2 XML format. UUID can be obtained from Feed or from the <code>id</code> field on Daftar Kejadian Letusan.</p> <p>Response: XML. Immutable per notice, publicly cached for 6 hours.</p>


## Geohazard API / Gunung Api / VEN

### GET /api/v2/volcano/ven/filter

status `422` · `application/json` · 93 B · auth: bearer · shape: `object[2]` · file: `raw/45_cari-kejadian-letusan-end-date-hari-ini.json`

query: `code=KRA`, `start_date=2026-12-01`, `end_date=2026-12-10`

documented params: `code`, `start_date`, `end_date`

> 422: server rejects end_date >= today

| field | type |
|---|---|
| `message` | str |
| `errors` | object |
| `errors.end_date` | array |

<p>This endpoint is used to search a volcano's eruption events (VEN) within a date range.</p> <p>Legacy path : /api/v1/home/gunung-api/informasi-letusan/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as <strong>Daftar Kejadian Letusan</strong>, wrapped in pagination.</p>


## Geohazard API / Gunung Api / VONA

### GET /api/v2/volcano/vona/filter

status `422` · `application/json` · 93 B · auth: bearer · shape: `object[2]` · file: `raw/46_cari-vona-end-date-hari-ini.json`

query: `code=KRA`, `start_date=2026-12-01`, `end_date=2026-12-10`

documented params: `code`, `start_date`, `end_date`

> 422: server rejects end_date >= today

| field | type |
|---|---|
| `message` | str |
| `errors` | object |
| `errors.end_date` | array |

<p>This endpoint is used to search a volcano's VONAs within a date range.</p> <p>Legacy path : /api/v1/vona/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as <strong>Daftar VONA</strong>, wrapped in pagination.</p>


## Geohazard API / Gerakan Tanah

### GET /api/v2/ground-movement/filter

status `200` · `application/json` · 29621 B · auth: bearer · shape: `object[3]` · file: `raw/47_cari-tanggapan-kejadian-window-lebar.json`

query: `start_date=2026-01-01`, `end_date=2026-12-09`, `search=`, `province_id=`, `city_id=`, `page=1`

documented params: `start_date`, `end_date`, `page`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.judul` | str |
| `data.pelapor` | str |
| `data.local_datetime` | str |
| `data.updated_at` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.provinsi` | str |
| `data.kabupaten_kota` | str |
| `data.kecamatan` | str |
| `data.kelurahan` | str |
| `data.deskripsi` | str |
| `data.kerentanan` | str |
| `data.rekomendasi` | str |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>Returns published event responses and investigation reports. Send a bearer JWT. All query parameters are optional and combine with AND.</p> <h4 id="query-parameters">Query parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Meaning</th> </tr> </thead> <tbody> <tr> <td>start_date</td> <td>First event date, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>end_date</td> <td>Last event date, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>search</td> <td>Case-insensitive partial match on title, author, source, location names and report text, including migrated reports. Also searches event type, impact and cause on event responses, and hamlet, findings and report output on investigations.</td> </tr> <tr> <td>province_id</td> <td>Exact province ID from <strong>Daftar Provinsi</strong>.</td> </tr> <tr> <td>city_id</td> <td>Exact city or regency ID from the selected province's <strong>Daftar Kabupaten dan Kota</strong>.</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> </tr> </tbody> </table> </div><p>Example request</p> <p><code>GET {{url}}/api/v2/ground-movement/filter?start_date=2026-


## Geohazard API / Gempa Bumi

### GET /api/v2/earthquake-tsunami/filter

status `200` · `application/json` · 44830 B · auth: bearer · shape: `object[3]` · file: `raw/48_cari-kejadian-gempa-bumi-window-lebar.json`

query: `start_date=2026-01-01`, `end_date=2026-12-09`, `search=`, `page=1`

documented params: `start_date`, `end_date`, `page`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.judul` | str |
| `data.deskripsi` | str |
| `data.rekomendasi` | str |
| `data.date` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.magnitude` | float |
| `data.kedalaman` | float |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.lokasi` | str |
| `data.kota_terdekat` | str |
| `data.zone` | str |
| `data.intensitas` | null |
| `data.berpotensi_tsunami` | bool |
| `data.url` | str |
| `data.thumbnail` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>Returns earthquakes with a published analysis. Send a bearer JWT. All query parameters are optional and combine with AND.</p> <h4 id="query-parameters">Query parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Meaning</th> </tr> </thead> <tbody> <tr> <td>start_date</td> <td>First earthquake date in WIB, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>end_date</td> <td>Last earthquake date in WIB, inclusive (YYYY-MM-DD).</td> </tr> <tr> <td>search</td> <td>Case-insensitive partial match on the affected area or region.</td> </tr> <tr> <td>page</td> <td>Page number, starting at 1. Each page contains up to 15 reports.</td> </tr> </tbody> </table> </div><p>Example request</p> <p><code>GET {{url}}/api/v2/earthquake-tsunami/filter?search=Bandung&amp;start_date=2024-12-19&amp;end_date=2025-01-06</code></p> <hr /> <h4 id="responses">Responses</h4> <p>Same shape as <strong>Daftar Kajian Gempa Bumi</strong>:</p> <ol> <li>Response has 3 main keys: <code>data</code>, <code>links</code>, and <code>meta</code>.</li> <li>Each main key has its own subkeys.</li> </ol> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th


## Geohazard API / Gunung Api / VEN

### GET /api/v2/volcano/ven/filter

status `200` · `application/json` · 38014 B · auth: bearer · shape: `object[3]` · file: `raw/49_cari-kejadian-letusan-window-lebar.json`

query: `code=KRA`, `start_date=2026-01-01`, `end_date=2026-12-09`

documented params: `code`, `start_date`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `data.id` | str |
| `data.code_ga` | str |
| `data.nama_gunung_api` | str |
| `data.latitude` | float |
| `data.longitude` | float |
| `data.elevation` | float |
| `data.local_date` | str |
| `data.local_time` | str |
| `data.local_datetime` | str |
| `data.time_zone` | str |
| `data.iso_datetime` | str |
| `data.foto` | str |
| `data.tingkat_aktivitas` | str |
| `data.rekomendasi` | str |
| `data.deskripsi` | object |
| `data.pelapor` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to search a volcano's eruption events (VEN) within a date range.</p> <p>Legacy path : /api/v1/home/gunung-api/informasi-letusan/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as <strong>Daftar Kejadian Letusan</strong>, wrapped in pagination.</p>


## Geohazard API / Gunung Api / VONA

### GET /api/v2/volcano/vona/filter

status `200` · `application/json` · 14296 B · auth: bearer · shape: `object[3]` · file: `raw/50_cari-vona-window-lebar.json`

query: `code=KRA`, `start_date=2026-01-01`, `end_date=2026-12-09`

documented params: `code`, `start_date`, `end_date`

| field | type |
|---|---|
| `data` | array |
| `data.uuid` | str |
| `data.noticenumber` | str |
| `data.issued` | str |
| `data.issued_utc` | str |
| `data.code_id` | str |
| `data.smithsonian_id` | int |
| `data.volcano` | str |
| `data.cu_code` | str |
| `data.prev_code` | str |
| `data.location` | str |
| `data.vas` | str |
| `data.vch_summit` | float |
| `data.vch_asl` | int |
| `data.vch_other` | str |
| `data.remarks` | str |
| `data.type` | str |
| `data.sent` | bool |
| `data.volcano_information` | object |
| `data.description` | str |
| `data.share` | object |
| `links` | object |
| `links.first` | str |
| `links.last` | str |
| `links.prev` | null |
| `links.next` | str |
| `meta` | object |
| `meta.from` | int |
| `meta.path` | str |
| `meta.to` | int |
| `meta.total` | int |
| `meta.current_page` | int |
| `meta.last_page` | int |
| `meta.per_page` | int |

<p>This endpoint is used to search a volcano's VONAs within a date range.</p> <p>Legacy path : /api/v1/vona/filter</p> <h4 id="parameters">Parameters</h4> <div class="click-to-expand-wrapper is-table-wrapper"><table> <thead> <tr> <th>Key</th> <th>Overview</th> <th>Value</th> </tr> </thead> <tbody> <tr> <td>code</td> <td>Volcano code</td> <td><code>string</code>, required</td> </tr> <tr> <td>start_date</td> <td>Search start date</td> <td><code>date:YYYY-MM-DD</code>, optional — minimum <code>2015-05-01</code>, cannot be after today</td> </tr> <tr> <td>end_date</td> <td>Search end date</td> <td><code>date:YYYY-MM-DD</code>, optional — must be ≥ start_date, cannot be after today</td> </tr> <tr> <td>page</td> <td>Page number</td> <td><code>int</code>, optional, default <code>1</code></td> </tr> </tbody> </table> </div><p>Response has the same shape as <strong>Daftar VONA</strong>, wrapped in pagination.</p>
