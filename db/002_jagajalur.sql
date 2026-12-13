-- JagaJalur: perluasan skema JagaTitik untuk gerbang pendakian.
-- Dijalankan setelah JagaTitik-schema.sql.

CREATE TYPE gate_decision_t AS ENUM ('buka_penuh','buka_sampai','tutup');
CREATE TYPE trip_status_t   AS ENUM ('terdaftar','naik','turun','batal');
CREATE TYPE trail_source_t  AS ENUM ('osm','gpx_pengelola','sintetis_uji');

-- Pintu masuk pendakian yang dikelola satu lembaga (org kind 'pengelola').
CREATE TABLE gate (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  org_id        bigint NOT NULL REFERENCES org(id) ON DELETE CASCADE,
  name          text NOT NULL,
  volcano_code  text NOT NULL REFERENCES volcano(code),
  geom          geography(Point,4326) NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Garis jalur dari pintu masuk.
CREATE TABLE trail (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  gate_id    bigint NOT NULL REFERENCES gate(id) ON DELETE CASCADE,
  name       text NOT NULL,
  source     trail_source_t NOT NULL,
  geom       geography(LineString,4326) NOT NULL,
  length_m   double precision GENERATED ALWAYS AS (ST_Length(geom)) STORED,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Titik penting di jalur (pos, danau, kemah) untuk keputusan "buka sampai".
CREATE TABLE trail_poi (
  id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  trail_id  bigint NOT NULL REFERENCES trail(id) ON DELETE CASCADE,
  name      text NOT NULL,
  geom      geography(Point,4326) NOT NULL,
  km        numeric(6,2) NOT NULL CHECK (km >= 0),
  UNIQUE (trail_id, name)
);

-- Keputusan gerbang yang diperiksa terhadap zona rekomendasi tertentu.
CREATE TABLE gate_check (
  id                bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  gate_id           bigint NOT NULL REFERENCES gate(id) ON DELETE CASCADE,
  zone_id           bigint NOT NULL REFERENCES reco_zone(id),
  event_id          text REFERENCES event(id),
  trail_check       jsonb NOT NULL,
  level_seen        smallint NOT NULL CHECK (level_seen BETWEEN 1 AND 4),
  decision          gate_decision_t NOT NULL,
  open_until_poi_id bigint REFERENCES trail_poi(id),
  note              text CHECK (char_length(note) <= 1000),
  checked_by        bigint NOT NULL REFERENCES org_user(id),
  checked_at        timestamptz NOT NULL DEFAULT now(),
  CHECK ((decision = 'buka_sampai') = (open_until_poi_id IS NOT NULL))
);

-- Rombongan yang lapor di gerbang. Tanpa nama dan NIK; nomor ketua opsional dengan persetujuan.
CREATE TABLE trip (
  id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  gate_id            bigint NOT NULL REFERENCES gate(id) ON DELETE CASCADE,
  booking_ref        text,
  group_size         smallint NOT NULL CHECK (group_size BETWEEN 1 AND 50),
  leader_phone_enc   bytea,
  leader_phone_hash  char(64),
  consent_at         timestamptz,
  status             trip_status_t NOT NULL DEFAULT 'terdaftar',
  start_date         date NOT NULL,
  end_date           date NOT NULL,
  checked_in_at      timestamptz,
  checked_out_at     timestamptz,
  created_at         timestamptz NOT NULL DEFAULT now(),
  CHECK (end_date >= start_date),
  CHECK ((leader_phone_enc IS NULL) = (consent_at IS NULL)),
  CHECK (status <> 'naik' OR checked_in_at IS NOT NULL),
  CHECK (status <> 'turun' OR checked_out_at IS NOT NULL)
);

-- Kartu Rombongan: salinan beku yang dibawa offline, terikat ke satu keputusan gerbang.
CREATE TABLE trip_card (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  trip_id        bigint NOT NULL REFERENCES trip(id) ON DELETE CASCADE,
  gate_check_id  bigint NOT NULL REFERENCES gate_check(id),
  card_code      char(10) NOT NULL UNIQUE DEFAULT jt_code(10),
  content        jsonb NOT NULL,
  content_hash   char(64) NOT NULL,
  issued_at      timestamptz NOT NULL DEFAULT now(),
  saved_at       timestamptz
);

-- Pengiriman ke ketua rombongan memakai tabel delivery yang sama.
ALTER TABLE delivery ADD COLUMN trip_id bigint REFERENCES trip(id) ON DELETE CASCADE;
ALTER TABLE delivery DROP CONSTRAINT delivery_check;
ALTER TABLE delivery ADD CONSTRAINT delivery_one_target CHECK (num_nonnulls(subscriber_channel_id, sms_contact_id, trip_id) = 1);
CREATE UNIQUE INDEX delivery_uq_trip ON delivery (alert_id, trip_id, round_no) WHERE trip_id IS NOT NULL;

CREATE INDEX gate_volcano ON gate (volcano_code);
CREATE INDEX trail_geom_gix ON trail USING gist (geom);
CREATE INDEX gate_check_latest ON gate_check (gate_id, checked_at DESC);
CREATE INDEX trip_active ON trip (gate_id, status) WHERE status IN ('terdaftar','naik');
CREATE INDEX trip_card_trip ON trip_card (trip_id, issued_at DESC);

-- Potongan jalur yang berada di dalam bagian zona aktif (radius, sektor, koridor), dalam km dari awal jalur.
CREATE FUNCTION jt_trail_check(p_trail bigint)
RETURNS TABLE (part_id bigint, kind zone_part_kind_t, label text, source_phrase text,
               noticenumber text, from_km numeric, to_km numeric, length_km numeric)
LANGUAGE sql STABLE AS $$
  WITH t AS (SELECT tr.id, tr.geom, tr.length_m, g.volcano_code FROM trail tr JOIN gate g ON g.id = tr.gate_id WHERE tr.id = p_trail),
  parts AS (
    SELECT zp.*, z.var_report_id FROM t
    JOIN reco_zone z ON z.volcano_code = t.volcano_code AND z.valid_to IS NULL
    JOIN reco_zone_part zp ON zp.zone_id = z.id AND zp.kind IN ('radius','sektor','koridor_sungai')
  ),
  pieces AS (
    SELECT p.id AS part_id, p.kind, p.label, p.source_phrase, p.var_report_id,
           (ST_Dump(ST_Intersection(t.geom::geometry, p.geom::geometry))).geom AS g, t.geom AS tg, t.length_m
    FROM t JOIN parts p ON ST_Intersects(t.geom, p.geom)
  )
  SELECT pc.part_id, pc.kind, pc.label, pc.source_phrase, r.noticenumber,
         round((LEAST(ST_LineLocatePoint(pc.tg::geometry, ST_StartPoint(pc.g)), ST_LineLocatePoint(pc.tg::geometry, ST_EndPoint(pc.g))) * pc.length_m / 1000)::numeric, 2),
         round((GREATEST(ST_LineLocatePoint(pc.tg::geometry, ST_StartPoint(pc.g)), ST_LineLocatePoint(pc.tg::geometry, ST_EndPoint(pc.g))) * pc.length_m / 1000)::numeric, 2),
         round((ST_Length(pc.g::geography) / 1000)::numeric, 2)
  FROM pieces pc JOIN var_report r ON r.id = pc.var_report_id
  WHERE GeometryType(pc.g) = 'LINESTRING'
  ORDER BY 6;
$$;

-- Rombongan yang sedang atau akan berada di jalur sebuah gerbang pada tanggal tertentu.
CREATE VIEW v_trip_active AS
SELECT t.*, g.volcano_code
FROM trip t JOIN gate g ON g.id = t.gate_id
WHERE t.status = 'naik' OR (t.status = 'terdaftar' AND current_date BETWEEN t.start_date AND t.end_date);

-- Keputusan gerbang terakhir dan apakah masih berlaku terhadap zona aktif dan status saat ini.
CREATE VIEW v_gate_board AS
SELECT DISTINCT ON (g.id)
  g.id AS gate_id, g.name, g.volcano_code, s.level, s.is_stale,
  z.id AS active_zone_id, gc.id AS last_check_id, gc.zone_id AS checked_zone_id, gc.decision, gc.checked_at,
  (gc.id IS NULL OR gc.zone_id <> z.id OR gc.level_seen <> s.level OR gc.checked_at::date < current_date) AS needs_check
FROM gate g
JOIN v_volcano_status s ON s.code = g.volcano_code
LEFT JOIN reco_zone z ON z.volcano_code = g.volcano_code AND z.valid_to IS NULL
LEFT JOIN gate_check gc ON gc.gate_id = g.id
ORDER BY g.id, gc.checked_at DESC NULLS LAST;
