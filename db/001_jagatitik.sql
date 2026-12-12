-- JagaTitik: skema PostgreSQL 16 + PostGIS 3
-- Semua waktu timestamptz (disimpan UTC). Semua geometri geography SRID 4326.

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Kode acak base62 untuk tautan pendek (byte >= 248 dibuang agar tidak bias modulo).
CREATE FUNCTION jt_code(n integer) RETURNS text LANGUAGE plpgsql VOLATILE AS $$
DECLARE b bytea; out text := ''; i integer; v integer;
  alpha constant text := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
BEGIN
  WHILE length(out) < n LOOP
    b := gen_random_bytes(n * 2);
    FOR i IN 0 .. length(b) - 1 LOOP
      v := get_byte(b, i);
      IF v < 248 AND length(out) < n THEN out := out || substr(alpha, 1 + v % 62, 1); END IF;
    END LOOP;
  END LOOP;
  RETURN out;
END $$;

-- ============ Tipe domain ============
CREATE TYPE area_level_t      AS ENUM ('provinsi','kabupaten','kecamatan','desa');
CREATE TYPE gm_kind_t         AS ENUM ('pemeriksaan_relokasi','tanggap_darurat','tanggapan_kejadian','lainnya');
CREATE TYPE coord_status_t    AS ENUM ('ok','di_luar_indonesia','di_luar_wilayah','kosong');
CREATE TYPE reco_section_t    AS ENUM ('pengantar','kesimpulan','rekomendasi','penutup');
CREATE TYPE reco_item_kind_t  AS ENUM ('butir','pengantar_butir','penafian');
CREATE TYPE zone_part_kind_t  AS ENUM ('radius','sektor','koridor_sungai','sungai_disebut');
CREATE TYPE event_kind_t      AS ENUM ('volcano_level','volcano_reco_changed','ven','var_rain','gm_report_new','quake_report_new');
CREATE TYPE place_kind_t      AS ENUM ('rumah','wilayah_desa','lokasi_kelola');
CREATE TYPE managed_type_t    AS ENUM ('jalur_pendakian','tambang','wisata','sekolah','lainnya');
CREATE TYPE hit_relation_t    AS ENUM ('dalam_zona','koridor_sungai','dekat_sungai_disebut','wilayah_disebut','radius_pantau','wilayah_kejadian','dekat_kejadian');
CREATE TYPE severity_t        AS ENUM ('darurat','penting','info');
CREATE TYPE audience_t        AS ENUM ('warga','desa','bpbd','pemda','pengelola');
CREATE TYPE channel_t         AS ENUM ('ntfy','webpush','sms','email');
CREATE TYPE delivery_status_t AS ENUM ('queued','sending','sent','acked','escalated','failed');
CREATE TYPE org_kind_t        AS ENUM ('desa','bpbd','pemda_dinas','pengelola','ops');
CREATE TYPE user_role_t       AS ENUM ('desa','bpbd','pemda','pengelola','ops');
CREATE TYPE followup_status_t AS ENUM ('belum','sedang','selesai','tidak_bisa');
CREATE TYPE sign_kind_t       AS ENUM ('retakan','rembesan','amblesan','gemuruh','longsor_kecil','air_sungai_keruh','lainnya');
CREATE TYPE sign_status_t     AS ENUM ('baru','ditinjau','diteruskan','ditutup');


-- ============ Fungsi geometri ============
-- Busur sektor dari pusat c, jari-jari km, azimut a0 searah jarum jam ke a1 (derajat, 0 = utara).
CREATE FUNCTION jt_sector(c geography, km double precision, a0 double precision, a1 double precision, step double precision DEFAULT 2)
RETURNS geography LANGUAGE sql IMMUTABLE STRICT AS $$
  WITH span AS (SELECT a0 AS s, CASE WHEN a1 <= a0 THEN a1 + 360 ELSE a1 END AS e),
  pts AS (
    SELECT ST_Project(c, km*1000, radians(mod(a::numeric,360)::double precision))::geometry AS p, a
    FROM span, LATERAL (SELECT generate_series(s::numeric, e::numeric, step::numeric)::double precision AS a
                        UNION SELECT e) g
  )
  SELECT ST_MakePolygon(ST_MakeLine(ARRAY[c::geometry] || ARRAY(SELECT p FROM pts ORDER BY a) || ARRAY[c::geometry]))::geography
$$;

-- ============ Lapisan mentah ============
CREATE TABLE source_snapshot (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  endpoint      text        NOT NULL,
  params        jsonb       NOT NULL DEFAULT '{}'::jsonb,
  fetched_at    timestamptz NOT NULL DEFAULT now(),
  http_status   smallint    NOT NULL CHECK (http_status BETWEEN 100 AND 599),
  payload       jsonb,
  payload_hash  char(64)    NOT NULL,
  retain        boolean     NOT NULL DEFAULT false
);

-- ============ Referensi wilayah dan peta ============
CREATE TABLE admin_area (
  code         text PRIMARY KEY,
  level        area_level_t NOT NULL,
  name         text NOT NULL,
  name_norm    text NOT NULL,
  parent_code  text REFERENCES admin_area(code) ON DELETE SET NULL,
  geom         geography(MultiPolygon,4326) NOT NULL,
  source       text NOT NULL DEFAULT 'osm',
  osm_id       bigint
);

CREATE TABLE magma_area (
  id          text PRIMARY KEY,
  level       area_level_t NOT NULL CHECK (level IN ('provinsi','kabupaten','kecamatan')),
  name        text NOT NULL,
  name_norm   text NOT NULL,
  parent_id   text REFERENCES magma_area(id) ON DELETE CASCADE,
  admin_code  text REFERENCES admin_area(code) ON DELETE SET NULL,
  fetched_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE volcano (
  code            text PRIMARY KEY,
  smithsonian_id  integer,
  name            text NOT NULL,
  geom            geography(Point,4326) NOT NULL,
  elevation_m     integer,
  regency         text,
  province        text,
  has_vona        boolean NOT NULL DEFAULT false,
  updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE river (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  osm_id        bigint,
  name          text NOT NULL,
  name_norm     text NOT NULL,
  volcano_code  text REFERENCES volcano(code) ON DELETE SET NULL,
  geom          geography(MultiLineString,4326) NOT NULL,
  source        text NOT NULL DEFAULT 'osm',
  UNIQUE (osm_id)
);

CREATE TABLE hazard_lookup (
  id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  cell_key         text NOT NULL UNIQUE,
  geom             geography(Point,4326) NOT NULL,
  provinsi         text,
  kab_kota         text,
  volcano_namobj   text,
  volcano_remark   text,
  volcano_indga    smallint,
  gm_unsur         text,
  gm_keterangan    text,
  eq_kelas         text,
  eq_keterangan    text,
  tsunami          jsonb,
  volcano_advisory jsonb,
  raw              jsonb NOT NULL,
  fetched_at       timestamptz NOT NULL DEFAULT now()
);

-- ============ Produk resmi yang dinormalkan ============
CREATE TABLE var_report (
  id                bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  volcano_code      text NOT NULL REFERENCES volcano(code),
  noticenumber      text NOT NULL,
  tanggal           date NOT NULL,
  status            smallint NOT NULL CHECK (status BETWEEN 1 AND 4),
  visual_text       text,
  klimatologi_text  text,
  gempa_lines       text[] NOT NULL DEFAULT '{}',
  rekomendasi_text  text NOT NULL,
  reco_hash         char(64) NOT NULL,
  rain_mentioned    boolean NOT NULL DEFAULT false,
  share_url         text,
  snapshot_id       bigint NOT NULL REFERENCES source_snapshot(id) ON DELETE RESTRICT,
  created_at        timestamptz NOT NULL DEFAULT now(),
  UNIQUE (volcano_code, noticenumber)
);

CREATE TABLE reco_zone (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  volcano_code    text NOT NULL REFERENCES volcano(code),
  var_report_id   bigint NOT NULL REFERENCES var_report(id) ON DELETE CASCADE,
  parser_version  text NOT NULL,
  confidence      real NOT NULL CHECK (confidence BETWEEN 0 AND 1),
  parsed          jsonb NOT NULL,
  unparsed        text[] NOT NULL DEFAULT '{}',
  lahar_rain_condition text,
  geom            geography(MultiPolygon,4326),
  valid_from      timestamptz NOT NULL,
  valid_to        timestamptz,
  reviewed_by     bigint,
  reviewed_at     timestamptz,
  CHECK (valid_to IS NULL OR valid_to > valid_from)
);

CREATE TABLE reco_zone_part (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  zone_id    bigint NOT NULL REFERENCES reco_zone(id) ON DELETE CASCADE,
  kind       zone_part_kind_t NOT NULL,
  label      text NOT NULL,
  source_phrase text NOT NULL,
  km         numeric(6,2) CHECK (km > 0),
  buffer_m   integer CHECK (buffer_m > 0),
  river_id   bigint REFERENCES river(id) ON DELETE SET NULL,
  geom       geography(Geometry,4326) NOT NULL,
  CHECK (kind NOT IN ('koridor_sungai','sungai_disebut') OR river_id IS NOT NULL),
  CHECK (kind <> 'koridor_sungai' OR buffer_m IS NOT NULL),
  CHECK ((kind = 'sungai_disebut') = (GeometryType(geom::geometry) IN ('LINESTRING','MULTILINESTRING')))
);

CREATE TABLE ven_event (
  id                 uuid PRIMARY KEY,
  volcano_code       text NOT NULL REFERENCES volcano(code),
  occurred_at        timestamptz NOT NULL,
  local_datetime     text NOT NULL,
  time_zone          text NOT NULL,
  tingkat_aktivitas  text,
  visual_text        text,
  instrumental_text  text,
  rekomendasi_text   text,
  foto_url           text,
  snapshot_id        bigint NOT NULL REFERENCES source_snapshot(id) ON DELETE RESTRICT
);

CREATE TABLE gm_report (
  id                  uuid PRIMARY KEY,
  kind                gm_kind_t NOT NULL,
  judul               text NOT NULL,
  pelapor             text,
  occurred_at         timestamptz NOT NULL,
  time_zone           text NOT NULL,
  provinsi            text,
  kabupaten_kota      text,
  kecamatan           text,
  kelurahan           text,
  lat                 double precision,
  lon                 double precision,
  geom                geography(Point,4326),
  coord_status        coord_status_t NOT NULL,
  kec_code            text REFERENCES admin_area(code) ON DELETE SET NULL,
  desa_code           text REFERENCES admin_area(code) ON DELETE SET NULL,
  deskripsi_excerpt   text,
  kerentanan_excerpt  text,
  rekomendasi_excerpt text,
  share_url           text,
  detail_fetched_at   timestamptz,
  reviewed_by         bigint,
  reviewed_at         timestamptz,
  snapshot_id         bigint NOT NULL REFERENCES source_snapshot(id) ON DELETE RESTRICT,
  CHECK (coord_status <> 'ok' OR geom IS NOT NULL),
  CHECK (coord_status = 'ok' OR geom IS NULL)
);

CREATE TABLE gm_reco_item (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  report_id  uuid NOT NULL REFERENCES gm_report(id) ON DELETE CASCADE,
  seq        smallint NOT NULL CHECK (seq > 0),
  section    reco_section_t NOT NULL,
  kind       reco_item_kind_t NOT NULL,
  text       text NOT NULL,
  UNIQUE (report_id, seq)
);

CREATE TABLE quake_report (
  id                  uuid PRIMARY KEY,
  judul               text NOT NULL,
  occurred_at         timestamptz NOT NULL,
  time_zone           text NOT NULL,
  magnitude           numeric(3,1),
  kedalaman_km        numeric(6,1),
  geom                geography(Point,4326),
  lokasi              text,
  kota_terdekat       text,
  intensitas          text,
  berpotensi_tsunami  boolean NOT NULL DEFAULT false,
  rekomendasi_text    text,
  share_url           text,
  snapshot_id         bigint NOT NULL REFERENCES source_snapshot(id) ON DELETE RESTRICT
);

CREATE TABLE camera (
  id            text PRIMARY KEY,
  volcano_code  text REFERENCES volcano(code) ON DELETE SET NULL,
  station       text NOT NULL,
  sensor        text NOT NULL,
  captured_at   timestamptz,
  image_url     text,
  seen_at       timestamptz NOT NULL DEFAULT now()
);

-- ============ Kejadian kanonik ============
CREATE TABLE event (
  id              text PRIMARY KEY,
  kind            event_kind_t NOT NULL,
  subject         text NOT NULL,
  volcano_code    text REFERENCES volcano(code),
  level_from      smallint CHECK (level_from BETWEEN 1 AND 4),
  level_to        smallint CHECK (level_to BETWEEN 1 AND 4),
  var_report_id   bigint REFERENCES var_report(id) ON DELETE RESTRICT,
  ven_id          uuid REFERENCES ven_event(id) ON DELETE RESTRICT,
  gm_report_id    uuid REFERENCES gm_report(id) ON DELETE RESTRICT,
  quake_id        uuid REFERENCES quake_report(id) ON DELETE RESTRICT,
  fetched_at      timestamptz NOT NULL,
  stale_after     timestamptz NOT NULL,
  raw_snapshot_id bigint NOT NULL REFERENCES source_snapshot(id) ON DELETE RESTRICT,
  simulated       boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  CHECK (stale_after > fetched_at),
  CHECK (kind <> 'volcano_level' OR (volcano_code IS NOT NULL AND level_to IS NOT NULL)),
  CHECK (kind NOT IN ('volcano_reco_changed','var_rain') OR var_report_id IS NOT NULL),
  CHECK (kind <> 'ven' OR ven_id IS NOT NULL),
  CHECK (kind <> 'gm_report_new' OR gm_report_id IS NOT NULL),
  CHECK (kind <> 'quake_report_new' OR quake_id IS NOT NULL)
);

-- ============ Organisasi dan akun ============
CREATE TABLE org (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind        org_kind_t NOT NULL,
  name        text NOT NULL,
  admin_code  text REFERENCES admin_area(code) ON DELETE SET NULL,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE org_user (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  org_id         bigint NOT NULL REFERENCES org(id) ON DELETE CASCADE,
  email          text NOT NULL,
  pw_hash        text NOT NULL,
  role           user_role_t NOT NULL,
  last_login_at  timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX org_user_email_uq ON org_user (lower(email));

CREATE TABLE sms_contact (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  org_id      bigint NOT NULL REFERENCES org(id) ON DELETE CASCADE,
  label       text   NOT NULL,
  phone_enc   bytea  NOT NULL,
  phone_hash  char(64) NOT NULL,
  consent_at  timestamptz NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (org_id, phone_hash)
);

ALTER TABLE reco_zone ADD CONSTRAINT reco_zone_reviewed_by_fk FOREIGN KEY (reviewed_by) REFERENCES org_user(id) ON DELETE SET NULL;
ALTER TABLE gm_report ADD CONSTRAINT gm_report_reviewed_by_fk FOREIGN KEY (reviewed_by) REFERENCES org_user(id) ON DELETE SET NULL;

-- ============ Pelanggan dan titik ============
CREATE TABLE subscriber (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  manage_token_hash char(64) NOT NULL UNIQUE,
  lang          text NOT NULL DEFAULT 'id',
  consent_at    timestamptz NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE subscriber_channel (
  id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  subscriber_id      bigint NOT NULL REFERENCES subscriber(id) ON DELETE CASCADE,
  channel            channel_t NOT NULL,
  address_enc        bytea NOT NULL,
  address_hash       char(64) NOT NULL,
  priority           smallint NOT NULL DEFAULT 1 CHECK (priority BETWEEN 1 AND 9),
  verify_code_hash   text,
  verify_expires_at  timestamptz,
  verify_tries       smallint NOT NULL DEFAULT 0 CHECK (verify_tries BETWEEN 0 AND 10),
  verified_at        timestamptz,
  created_at         timestamptz NOT NULL DEFAULT now(),
  UNIQUE (channel, address_hash),
  UNIQUE (subscriber_id, priority)
);

CREATE TABLE place (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind           place_kind_t NOT NULL,
  subscriber_id  bigint REFERENCES subscriber(id) ON DELETE CASCADE,
  org_id         bigint REFERENCES org(id) ON DELETE CASCADE,
  managed_type   managed_type_t,
  label          text CHECK (char_length(label) <= 60),
  card_code      char(10) NOT NULL UNIQUE DEFAULT jt_code(10) CHECK (card_code ~ '^[0-9A-Za-z]{10}$'),
  geom           geography(Geometry,4326) NOT NULL,
  desa_code      text REFERENCES admin_area(code) ON DELETE SET NULL,
  kec_code       text REFERENCES admin_area(code) ON DELETE SET NULL,
  lookup_id      bigint REFERENCES hazard_lookup(id) ON DELETE SET NULL,
  watch_km       real NOT NULL DEFAULT 30 CHECK (watch_km BETWEEN 1 AND 100),
  wants          event_kind_t[] NOT NULL DEFAULT ARRAY['volcano_level','volcano_reco_changed','ven','var_rain','gm_report_new','quake_report_new']::event_kind_t[],
  created_at     timestamptz NOT NULL DEFAULT now(),
  CHECK (num_nonnulls(subscriber_id, org_id) = 1),
  CHECK (kind <> 'rumah' OR (subscriber_id IS NOT NULL AND GeometryType(geom::geometry) = 'POINT')),
  CHECK (kind <> 'wilayah_desa' OR org_id IS NOT NULL),
  CHECK (kind <> 'lokasi_kelola' OR (org_id IS NOT NULL AND managed_type IS NOT NULL))
);

CREATE TABLE place_card (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  place_id      bigint NOT NULL REFERENCES place(id) ON DELETE CASCADE,
  built_at      timestamptz NOT NULL DEFAULT now(),
  content       jsonb NOT NULL,
  content_hash  char(64) NOT NULL,
  UNIQUE (place_id, content_hash)
);

CREATE TABLE place_hit (
  event_id     text NOT NULL REFERENCES event(id) ON DELETE CASCADE,
  place_id     bigint NOT NULL REFERENCES place(id) ON DELETE CASCADE,
  relation     hit_relation_t NOT NULL,
  distance_km  numeric(7,2) CHECK (distance_km >= 0),
  part_id      bigint REFERENCES reco_zone_part(id) ON DELETE SET NULL,
  computed_at  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (event_id, place_id, relation)
);

-- ============ Pengiriman dan konfirmasi ============
CREATE TABLE alert (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  public_id    uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  short_code   char(6) NOT NULL UNIQUE DEFAULT jt_code(6) CHECK (short_code ~ '^[0-9A-Za-z]{6}$'),
  event_id     text NOT NULL REFERENCES event(id),
  rule_id      text NOT NULL,
  audience     audience_t NOT NULL,
  severity     severity_t NOT NULL,
  template_id  text NOT NULL,
  body         jsonb NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE delivery (
  id                     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  alert_id               bigint NOT NULL REFERENCES alert(id) ON DELETE CASCADE,
  subscriber_channel_id  bigint REFERENCES subscriber_channel(id) ON DELETE CASCADE,
  sms_contact_id         bigint REFERENCES sms_contact(id) ON DELETE CASCADE,
  place_id               bigint REFERENCES place(id) ON DELETE SET NULL,
  channel                channel_t NOT NULL,
  round_no               smallint NOT NULL DEFAULT 1 CHECK (round_no BETWEEN 1 AND 3),
  status                 delivery_status_t NOT NULL DEFAULT 'queued',
  body_rendered          text NOT NULL,
  distance_km            numeric(7,2) CHECK (distance_km >= 0),
  send_tries             smallint NOT NULL DEFAULT 0 CHECK (send_tries BETWEEN 0 AND 10),
  next_try_at            timestamptz,
  ack_code               char(10) UNIQUE CHECK (ack_code ~ '^[0-9A-Za-z]{10}$'),
  provider_msg_id        text,
  error                  text,
  created_at             timestamptz NOT NULL DEFAULT now(),
  sent_at                timestamptz,
  acked_at               timestamptz,
  CHECK (num_nonnulls(subscriber_channel_id, sms_contact_id) = 1),
  CHECK (acked_at IS NULL OR sent_at IS NOT NULL),
  CHECK (status NOT IN ('sent','acked','escalated') OR sent_at IS NOT NULL),
  CHECK (status <> 'acked' OR acked_at IS NOT NULL)
);
CREATE UNIQUE INDEX delivery_uq_channel ON delivery (alert_id, subscriber_channel_id, round_no)
  WHERE subscriber_channel_id IS NOT NULL;
CREATE UNIQUE INDEX delivery_uq_contact ON delivery (alert_id, sms_contact_id, round_no)
  WHERE sms_contact_id IS NOT NULL;

CREATE TABLE org_ack (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  alert_id    bigint NOT NULL REFERENCES alert(id) ON DELETE CASCADE,
  org_id      bigint NOT NULL REFERENCES org(id) ON DELETE CASCADE,
  place_id    bigint REFERENCES place(id) ON DELETE CASCADE,
  acked_by    bigint REFERENCES org_user(id) ON DELETE SET NULL,
  acked_at    timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX org_ack_uq ON org_ack (alert_id, org_id, coalesce(place_id, 0));

-- ============ Tindak lanjut rekomendasi ============
CREATE TABLE reco_followup (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  item_id     bigint NOT NULL REFERENCES gm_reco_item(id) ON DELETE CASCADE,
  org_id      bigint NOT NULL REFERENCES org(id) ON DELETE CASCADE,
  status      followup_status_t NOT NULL DEFAULT 'belum',
  note        text CHECK (char_length(note) <= 1000),
  updated_by  bigint REFERENCES org_user(id) ON DELETE SET NULL,
  updated_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (item_id, org_id),
  CHECK (status <> 'tidak_bisa' OR char_length(coalesce(note,'')) >= 10)
);

CREATE TABLE reco_followup_log (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  followup_id  bigint NOT NULL REFERENCES reco_followup(id) ON DELETE CASCADE,
  status_from  followup_status_t,
  status_to    followup_status_t NOT NULL,
  note         text,
  actor_id     bigint REFERENCES org_user(id) ON DELETE SET NULL,
  at           timestamptz NOT NULL DEFAULT now()
);

-- ============ Lapor Tanda ============
CREATE TABLE sign_report (
  id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  public_id        uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  subscriber_id    bigint REFERENCES subscriber(id) ON DELETE SET NULL,
  kind             sign_kind_t NOT NULL,
  description      text CHECK (char_length(description) <= 500),
  geom             geography(Point,4326) NOT NULL,
  desa_code        text REFERENCES admin_area(code) ON DELETE SET NULL,
  kec_code         text REFERENCES admin_area(code) ON DELETE SET NULL,
  lookup_id        bigint REFERENCES hazard_lookup(id) ON DELETE SET NULL,
  status           sign_status_t NOT NULL DEFAULT 'baru',
  assigned_org_id  bigint REFERENCES org(id) ON DELETE SET NULL,
  handled_by       bigint REFERENCES org_user(id) ON DELETE SET NULL,
  handler_note     text CHECK (char_length(handler_note) <= 1000),
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  CHECK (status = 'baru' OR handled_by IS NOT NULL OR assigned_org_id IS NOT NULL)
);

CREATE TABLE sign_photo (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  report_id      bigint NOT NULL REFERENCES sign_report(id) ON DELETE CASCADE,
  storage_key    text NOT NULL UNIQUE,
  sha256         char(64) NOT NULL,
  bytes          integer NOT NULL CHECK (bytes BETWEEN 1 AND 5242880),
  mime           text NOT NULL CHECK (mime IN ('image/jpeg','image/png','image/webp')),
  width          integer CHECK (width > 0),
  height         integer CHECK (height > 0),
  exif_stripped  boolean NOT NULL DEFAULT false,
  created_at     timestamptz NOT NULL DEFAULT now()
);

-- ============ Kepatuhan dan audit ============
CREATE TABLE consistency_check (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  checked_at    timestamptz NOT NULL DEFAULT now(),
  volcano_code  text NOT NULL REFERENCES volcano(code),
  shown_level   smallint CHECK (shown_level BETWEEN 1 AND 4),
  source_level  smallint CHECK (source_level BETWEEN 1 AND 4),
  snapshot_id   bigint REFERENCES source_snapshot(id) ON DELETE SET NULL,
  ok            boolean NOT NULL
);

CREATE TABLE audit_log (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at         timestamptz NOT NULL DEFAULT now(),
  actor_id   bigint REFERENCES org_user(id) ON DELETE SET NULL,
  action     text NOT NULL,
  target     text,
  ip_hash    char(64),
  detail     jsonb NOT NULL DEFAULT '{}'::jsonb
);

-- ============ Indeks ============
CREATE INDEX source_snapshot_endpoint_time ON source_snapshot (endpoint, fetched_at DESC);
CREATE INDEX source_snapshot_purge ON source_snapshot (fetched_at) WHERE retain = false;
CREATE INDEX admin_area_geom_gix ON admin_area USING gist (geom);
CREATE INDEX admin_area_level_name ON admin_area (level, name_norm);
CREATE INDEX magma_area_name ON magma_area (level, name_norm);
CREATE INDEX volcano_geom_gix ON volcano USING gist (geom);
CREATE INDEX river_geom_gix ON river USING gist (geom);
CREATE INDEX river_volcano_name ON river (volcano_code, name_norm);
CREATE INDEX hazard_lookup_geom_gix ON hazard_lookup USING gist (geom);
CREATE INDEX var_report_volcano_time ON var_report (volcano_code, tanggal DESC, noticenumber DESC);
CREATE INDEX reco_zone_geom_gix ON reco_zone USING gist (geom);
CREATE UNIQUE INDEX reco_zone_one_active ON reco_zone (volcano_code) WHERE valid_to IS NULL;
CREATE INDEX reco_zone_part_zone ON reco_zone_part (zone_id);
CREATE INDEX reco_zone_part_geom_gix ON reco_zone_part USING gist (geom);
CREATE INDEX ven_event_volcano_time ON ven_event (volcano_code, occurred_at DESC);
CREATE INDEX gm_report_time ON gm_report (occurred_at DESC);
CREATE INDEX gm_report_geom_gix ON gm_report USING gist (geom);
CREATE INDEX gm_report_kec ON gm_report (kec_code);
CREATE INDEX gm_reco_item_report ON gm_reco_item (report_id, seq);
CREATE INDEX quake_report_time ON quake_report (occurred_at DESC);
CREATE INDEX quake_report_geom_gix ON quake_report USING gist (geom);
CREATE INDEX camera_volcano ON camera (volcano_code, captured_at DESC);
CREATE INDEX event_kind_time ON event (kind, fetched_at DESC);
CREATE INDEX event_volcano_time ON event (volcano_code, fetched_at DESC);
CREATE INDEX place_geom_gix ON place USING gist (geom);
CREATE INDEX place_subscriber ON place (subscriber_id);
CREATE INDEX place_org ON place (org_id);
CREATE INDEX place_kec ON place (kec_code);
CREATE INDEX place_desa ON place (desa_code);
CREATE INDEX place_card_latest ON place_card (place_id, built_at DESC);
CREATE INDEX place_hit_place ON place_hit (place_id);
CREATE INDEX subscriber_channel_subscriber ON subscriber_channel (subscriber_id);
CREATE INDEX alert_event ON alert (event_id);
CREATE INDEX delivery_queue ON delivery (channel, next_try_at NULLS FIRST, created_at) WHERE status = 'queued';
CREATE INDEX delivery_unacked ON delivery (sent_at) WHERE status = 'sent' AND acked_at IS NULL;
CREATE INDEX delivery_alert ON delivery (alert_id);
CREATE INDEX org_ack_org ON org_ack (org_id, acked_at DESC);
CREATE INDEX reco_followup_org_status ON reco_followup (org_id, status);
CREATE INDEX reco_followup_log_followup ON reco_followup_log (followup_id, at);
CREATE INDEX sign_report_queue ON sign_report (assigned_org_id, status, created_at);
CREATE INDEX sign_report_geom_gix ON sign_report USING gist (geom);
CREATE INDEX sign_report_desa ON sign_report (desa_code, created_at DESC);
CREATE INDEX consistency_check_time ON consistency_check (checked_at DESC);
CREATE INDEX audit_log_time ON audit_log (at DESC);

-- ============ View status terkini ============
CREATE VIEW v_volcano_status AS
SELECT DISTINCT ON (v.code)
  v.code, v.name, v.geom, e.level_to AS level, e.fetched_at, e.stale_after,
  (now() > e.stale_after) AS is_stale, e.raw_snapshot_id
FROM volcano v
JOIN event e ON e.volcano_code = v.code AND e.kind = 'volcano_level' AND NOT e.simulated
ORDER BY v.code, e.fetched_at DESC;

CREATE VIEW v_active_zone AS
SELECT z.*, r.noticenumber, r.tanggal, r.rekomendasi_text
FROM reco_zone z JOIN var_report r ON r.id = z.var_report_id
WHERE z.valid_to IS NULL;

-- ============ Fungsi pengolahan ============
CREATE FUNCTION jt_norm(t text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT btrim(regexp_replace(lower(coalesce(t,'')), '\s+', ' ', 'g'))
$$;

-- Bagian sungai dari teks rekomendasi: butuh tabel river terisi (OSM). Sungai tak ditemukan dicatat di reco_zone.unparsed.
CREATE FUNCTION jt_build_river_parts(p_zone bigint) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE z record; rv jsonb; r record; n integer := 0; c geography; lim double precision;
BEGIN
  SELECT rz.*, v.geom AS vgeom INTO z FROM reco_zone rz JOIN volcano v ON v.code = rz.volcano_code WHERE rz.id = p_zone;
  c := z.vgeom;
  FOR rv IN SELECT * FROM jsonb_array_elements(z.parsed->'rivers') LOOP
    SELECT * INTO r FROM river WHERE name_norm = jt_norm(rv->>'name') AND volcano_code = z.volcano_code LIMIT 1;
    IF NOT FOUND THEN
      UPDATE reco_zone SET unparsed = unparsed || ('sungai tidak ditemukan di peta: ' || (rv->>'name')) WHERE id = p_zone;
      CONTINUE;
    END IF;
    IF rv->>'buffer_m' IS NOT NULL THEN
      lim := coalesce((rv->>'corridor_to_km')::double precision, (rv->>'max_km')::double precision);
      INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, buffer_m, river_id, geom)
      VALUES (p_zone, 'koridor_sungai', format('%s m dari tepi %s hingga %s km', (rv->>'buffer_m')::numeric::int, r.name, lim),
              rv->>'src', lim, (rv->>'buffer_m')::numeric::int, r.id,
              ST_Multi(ST_Buffer(ST_Intersection(r.geom::geometry, ST_Buffer(c, lim*1000)::geometry)::geography,
                                 (rv->>'buffer_m')::double precision)::geometry)::geography);
    ELSE
      lim := (rv->>'max_km')::double precision;
      INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, river_id, geom)
      VALUES (p_zone, 'sungai_disebut', format('%s sejauh %s km (lebar tidak ditetapkan)', r.name, lim), rv->>'src', lim, r.id,
              ST_Multi(ST_Intersection(r.geom::geometry, ST_Buffer(c, lim*1000)::geometry))::geography);
    END IF;
    n := n + 1;
  END LOOP;
  RETURN n;
END $$;

-- Cocokkan laporan gerakan tanah ke wilayah (nama dulu, lalu uji koordinat terhadap poligon kecamatan).
CREATE FUNCTION jt_match_gm(p_id uuid) RETURNS coord_status_t LANGUAGE plpgsql AS $$
DECLARE g record; k record;
BEGIN
  SELECT * INTO g FROM gm_report WHERE id = p_id;
  SELECT a.* INTO k FROM admin_area a JOIN admin_area kab ON kab.code = a.parent_code
   WHERE a.level = 'kecamatan' AND a.name_norm = jt_norm(g.kecamatan)
     AND jt_norm(g.kabupaten_kota) IN (kab.name_norm, 'kabupaten ' || kab.name_norm) LIMIT 1;
  IF FOUND THEN
    UPDATE gm_report SET kec_code = k.code,
      desa_code = (SELECT d.code FROM admin_area d WHERE d.level='desa' AND d.parent_code = k.code AND d.name_norm = jt_norm(g.kelurahan) LIMIT 1)
    WHERE id = p_id;
    IF g.coord_status = 'ok' AND NOT ST_DWithin(g.geom, k.geom, 0) THEN
      UPDATE gm_report SET coord_status = 'di_luar_wilayah', geom = NULL WHERE id = p_id;
      RETURN 'di_luar_wilayah';
    END IF;
  END IF;
  RETURN (SELECT coord_status FROM gm_report WHERE id = p_id);
END $$;

-- Hitung titik yang terkait satu kejadian. p: river_info_m, quake_km, gm_near_km (parameter aplikasi).
CREATE FUNCTION jt_compute_hits(p_event text, p jsonb DEFAULT '{}') RETURNS integer LANGUAGE plpgsql AS $$
DECLARE e record; z record; n integer;
  v_river_m double precision := coalesce((p->>'river_info_m')::double precision, 1000);
  v_quake_km double precision := coalesce((p->>'quake_km')::double precision, 50);
  v_gm_km double precision := coalesce((p->>'gm_near_km')::double precision, 2);
BEGIN
  SELECT * INTO e FROM event WHERE id = p_event;
  IF e.simulated THEN RETURN 0; END IF;
  IF e.volcano_code IS NOT NULL THEN
    SELECT * INTO z FROM reco_zone WHERE volcano_code = e.volcano_code AND valid_to IS NULL;
    INSERT INTO place_hit(event_id, place_id, relation, distance_km, part_id)
    SELECT DISTINCT ON (pl.id, rel) e.id, pl.id, rel, round((ST_Distance(pl.geom, v.geom)/1000)::numeric, 2), zp.id
    FROM place pl JOIN volcano v ON v.code = e.volcano_code
    JOIN reco_zone_part zp ON zp.zone_id = z.id
    CROSS JOIN LATERAL (SELECT CASE
         WHEN zp.kind IN ('radius','sektor') AND ST_Intersects(pl.geom, zp.geom) THEN 'dalam_zona'::hit_relation_t
         WHEN zp.kind = 'koridor_sungai' AND ST_Intersects(pl.geom, zp.geom) THEN 'koridor_sungai'::hit_relation_t
         WHEN zp.kind = 'sungai_disebut' AND ST_DWithin(pl.geom, zp.geom, v_river_m) THEN 'dekat_sungai_disebut'::hit_relation_t
       END AS rel) x
    WHERE x.rel IS NOT NULL AND e.kind = ANY(pl.wants)
    ORDER BY pl.id, rel, zp.km NULLS LAST
    ON CONFLICT DO NOTHING;
    INSERT INTO place_hit(event_id, place_id, relation, distance_km)
    SELECT e.id, pl.id, 'wilayah_disebut', round((ST_Distance(pl.geom, v.geom)/1000)::numeric, 2)
    FROM place pl JOIN volcano v ON v.code = e.volcano_code JOIN admin_area d ON d.code = pl.desa_code
    WHERE e.kind = ANY(pl.wants) AND z.parsed->'lahar'->'places' ? d.name_norm
    ON CONFLICT DO NOTHING;
    INSERT INTO place_hit(event_id, place_id, relation, distance_km)
    SELECT e.id, pl.id, 'radius_pantau', round((ST_Distance(pl.geom, v.geom)/1000)::numeric, 2)
    FROM place pl JOIN volcano v ON v.code = e.volcano_code
    WHERE e.kind = ANY(pl.wants) AND ST_DWithin(pl.geom, v.geom, pl.watch_km*1000)
    ON CONFLICT DO NOTHING;
  ELSIF e.kind = 'gm_report_new' THEN
    INSERT INTO place_hit(event_id, place_id, relation, distance_km)
    SELECT e.id, pl.id, 'wilayah_kejadian', CASE WHEN g.geom IS NOT NULL THEN round((ST_Distance(pl.geom, g.geom)/1000)::numeric,2) END
    FROM place pl JOIN gm_report g ON g.id = e.gm_report_id
    WHERE e.kind = ANY(pl.wants) AND g.kec_code IS NOT NULL AND (pl.kec_code = g.kec_code OR (g.desa_code IS NOT NULL AND pl.desa_code = g.desa_code))
    ON CONFLICT DO NOTHING;
    INSERT INTO place_hit(event_id, place_id, relation, distance_km)
    SELECT e.id, pl.id, 'dekat_kejadian', round((ST_Distance(pl.geom, g.geom)/1000)::numeric,2)
    FROM place pl JOIN gm_report g ON g.id = e.gm_report_id
    WHERE e.kind = ANY(pl.wants) AND g.coord_status = 'ok' AND g.kec_code IS NOT NULL AND ST_DWithin(pl.geom, g.geom, v_gm_km*1000)
    ON CONFLICT DO NOTHING;
  ELSIF e.kind = 'quake_report_new' THEN
    INSERT INTO place_hit(event_id, place_id, relation, distance_km)
    SELECT e.id, pl.id, 'dekat_kejadian', round((ST_Distance(pl.geom, q.geom)/1000)::numeric,2)
    FROM place pl JOIN quake_report q ON q.id = e.quake_id
    WHERE e.kind = ANY(pl.wants) AND ST_DWithin(pl.geom, q.geom, v_quake_km*1000)
    ON CONFLICT DO NOTHING;
  END IF;
  SELECT count(*) INTO n FROM place_hit WHERE event_id = e.id;
  RETURN n;
END $$;

-- Jejak perubahan status tindak lanjut.
CREATE FUNCTION jt_followup_log() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' OR NEW.status IS DISTINCT FROM OLD.status OR NEW.note IS DISTINCT FROM OLD.note THEN
    INSERT INTO reco_followup_log(followup_id, status_from, status_to, note, actor_id)
    VALUES (NEW.id, CASE WHEN TG_OP = 'UPDATE' THEN OLD.status END, NEW.status, NEW.note, NEW.updated_by);
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER reco_followup_log_trg AFTER INSERT OR UPDATE ON reco_followup
  FOR EACH ROW EXECUTE FUNCTION jt_followup_log();

-- Kejadian kanonik: pengingat lahar bersyarat (hanya bila VAR menyebut hujan DAN rekomendasi resmi menyebut lahar).
CREATE VIEW v_var_rain_candidate AS
SELECT r.id AS var_report_id, r.volcano_code, r.noticenumber, r.klimatologi_text, z.lahar_rain_condition,
       z.parsed->'lahar' AS lahar
FROM var_report r JOIN reco_zone z ON z.var_report_id = r.id AND z.valid_to IS NULL
WHERE r.rain_mentioned AND (z.parsed->'lahar'->>'mention')::boolean;

-- Antrean tinjau ops: zona sebagian terbaca dan laporan gerakan tanah yang wilayahnya tidak cocok.
CREATE VIEW v_review_queue AS
SELECT 'zona'::text AS jenis, z.id::text AS ref, z.volcano_code AS subjek, z.valid_from AS sejak,
       array_to_string(z.unparsed, ' | ') AS alasan
FROM reco_zone z WHERE z.valid_to IS NULL AND z.confidence > 0 AND z.confidence < 1 AND z.reviewed_at IS NULL
UNION ALL
SELECT 'gerakan_tanah', g.id::text, g.kecamatan || ', ' || g.kabupaten_kota, g.occurred_at,
       CASE WHEN g.kec_code IS NULL THEN 'nama wilayah tidak cocok' ELSE 'koordinat ' || g.coord_status END
FROM gm_report g WHERE g.reviewed_at IS NULL AND (g.kec_code IS NULL OR g.coord_status <> 'ok');

-- Transisi status yang sah (ditolak di tingkat basis data, bukan hanya aplikasi).
CREATE FUNCTION jt_check_transition() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE ok boolean;
BEGIN
  IF NEW.status = OLD.status THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME = 'delivery' THEN
    ok := (OLD.status::text, NEW.status::text) IN (
      ('queued','sending'), ('queued','failed'), ('sending','sent'), ('sending','queued'), ('sending','failed'),
      ('sent','acked'), ('sent','escalated'), ('escalated','acked'));
  ELSIF TG_TABLE_NAME = 'sign_report' THEN
    ok := (OLD.status::text, NEW.status::text) IN (
      ('baru','ditinjau'), ('baru','ditutup'), ('ditinjau','diteruskan'), ('ditinjau','ditutup'), ('diteruskan','ditutup'));
  ELSE
    ok := true;
  END IF;
  IF NOT ok THEN
    RAISE EXCEPTION 'transisi % -> % tidak sah pada %', OLD.status, NEW.status, TG_TABLE_NAME USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER delivery_transition_trg BEFORE UPDATE OF status ON delivery
  FOR EACH ROW EXECUTE FUNCTION jt_check_transition();
CREATE TRIGGER sign_report_transition_trg BEFORE UPDATE OF status ON sign_report
  FOR EACH ROW EXECUTE FUNCTION jt_check_transition();
