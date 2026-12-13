-- Uji JagaTitik di atas data arsip asli. Semua data uji buatan bertanda 'sintetis_uji' / label 'UJI'.
\set ON_ERROR_STOP on
\pset footer off

-- ---------- 1. Peta sintetis (bukan data resmi) ----------
INSERT INTO river(name, name_norm, volcano_code, source, geom)
SELECT 'Besuk Kobokan', 'besuk kobokan', 'SMR', 'sintetis_uji',
  ST_Multi(ST_MakeLine(ARRAY(SELECT ST_Project(v.geom, d*1000, radians(150))::geometry FROM generate_series(0,20) d ORDER BY d)))::geography
FROM volcano v WHERE code='SMR';
INSERT INTO river(name, name_norm, volcano_code, source, geom)
SELECT 'Gendol', 'gendol', 'MER', 'sintetis_uji',
  ST_Multi(ST_MakeLine(ARRAY(SELECT ST_Project(v.geom, d*1000, radians(170))::geometry FROM generate_series(0,10) d ORDER BY d)))::geography
FROM volcano v WHERE code='MER';

CREATE TEMP TABLE box(code text, level area_level_t, name text, parent text, w float, s float, e float, n float);
INSERT INTO box VALUES
 ('UJI-K1','kabupaten','Mandailing Natal',NULL, 98.9, 0.1, 99.5, 0.6),
 ('UJI-C1','kecamatan','Batahan','UJI-K1',      99.1, 0.25,99.3, 0.45),
 ('UJI-D1','desa','Batahan III','UJI-C1',       99.15,0.30,99.25,0.40),
 ('UJI-K2','kabupaten','Solok',NULL,            100.4,-1.3,100.9,-0.6),
 ('UJI-C2','kecamatan','Gunung Talang','UJI-K2',100.55,-1.05,100.70,-0.85),
 ('UJI-K3','kabupaten','Flores Timur',NULL,     122.6,-8.7,122.9,-8.4),
 ('UJI-C3','kecamatan','Wulanggitang','UJI-K3', 122.7,-8.65,122.9,-8.45),
 ('UJI-D3','desa','Boru','UJI-C3',              122.80,-8.60,122.85,-8.55);
INSERT INTO admin_area(code, level, name, name_norm, parent_code, geom, source)
SELECT code, level, name, jt_norm(name), parent, ST_Multi(ST_MakeEnvelope(w,s,e,n,4326))::geography, 'sintetis_uji' FROM box ORDER BY level;

\echo '== 2. Bagian zona sungai dari teks rekomendasi (SMR, MER) =='
SELECT z.volcano_code, jt_build_river_parts(z.id) AS bagian_sungai FROM reco_zone z WHERE z.volcano_code IN ('SMR','MER') AND z.valid_to IS NULL;
SELECT z.volcano_code, p.kind, p.label, p.km, p.buffer_m, round((CASE WHEN p.kind='sungai_disebut' THEN ST_Length(p.geom) ELSE ST_Area(p.geom)/1e6 END)::numeric,2) AS ukuran
FROM reco_zone_part p JOIN reco_zone z ON z.id=p.zone_id WHERE z.volcano_code IN ('SMR','MER') ORDER BY 1,2,3;
SELECT volcano_code, unparsed FROM reco_zone WHERE volcano_code='MER';

\echo '== 3. Validasi koordinat gerakan tanah terhadap wilayah bernama =='
SELECT count(*) AS diproses FROM (SELECT jt_match_gm(id) FROM gm_report) x;
SELECT kecamatan, lat, lon, coord_status, kec_code, desa_code FROM gm_report WHERE kec_code IS NOT NULL ORDER BY lat;
SELECT coord_status, count(*) FROM gm_report GROUP BY 1 ORDER BY 1;

\echo '== 4. Titik uji =='
INSERT INTO subscriber(manage_token_hash, consent_at) VALUES (encode(sha256('uji-token'::bytea),'hex'), now());
INSERT INTO org(kind, name, admin_code) VALUES ('desa','UJI Pemdes Batahan III','UJI-D1'), ('bpbd','UJI BPBD Mandailing Natal','UJI-K1');
INSERT INTO org_user(org_id, email, pw_hash, role) VALUES (2,'uji-bpbd@contoh.test','$argon2id$v=19$m=65536,t=3,p=4$UJI$UJI','bpbd');
WITH v AS (SELECT code, geom FROM volcano)
INSERT INTO place(kind, subscriber_id, label, geom)
SELECT 'rumah', 1, lbl, ST_Project(v.geom, km*1000, radians(az)) FROM v JOIN (VALUES
  ('P1 SMR 3 km barat','SMR',3,270),
  ('P2 SMR 10 km tenggara','SMR',10,135),
  ('P4 SMR 10 km barat daya','SMR',10,200),
  ('P8 SMR 40 km utara','SMR',40,0)) t(lbl,c,km,az) ON v.code=t.c;
-- P3: 15 km di sepanjang sungai sintetis, digeser 300 m tegak lurus
INSERT INTO place(kind, subscriber_id, label, geom)
SELECT 'rumah', 1, 'P3 SMR 15 km tepi Besuk Kobokan (300 m)', ST_Project(ST_Project(geom,15000,radians(150)),300,radians(240)) FROM volcano WHERE code='SMR';
INSERT INTO place(kind, subscriber_id, label, geom)
SELECT 'rumah', 1, 'P5 MER 4 km dekat Gendol (200 m)', ST_Project(ST_Project(geom,4000,radians(170)),200,radians(260)) FROM volcano WHERE code='MER';
INSERT INTO place(kind, org_id, label, geom, desa_code, kec_code)
SELECT 'wilayah_desa', 1, 'P6 wilayah desa Batahan III', geom, 'UJI-D1', 'UJI-C1' FROM admin_area WHERE code='UJI-D1';
INSERT INTO place(kind, subscriber_id, label, geom, desa_code, kec_code)
SELECT 'rumah', 1, 'P7 rumah di desa Boru', ST_MakePoint(122.82,-8.58)::geography, 'UJI-D3', 'UJI-C3';
UPDATE place p SET desa_code = a.code, kec_code = a.parent_code FROM admin_area a
WHERE p.desa_code IS NULL AND a.level='desa' AND ST_Intersects(p.geom, a.geom);
SELECT id, kind, label FROM place ORDER BY id;

\echo '== 5. Keterkaitan titik dengan kejadian =='
SELECT e.id, jt_compute_hits(e.id, '{"river_info_m":1000,"quake_km":50,"gm_near_km":2}') AS n
FROM event e WHERE e.kind='volcano_level' AND e.volcano_code IN ('SMR','MER','LWK')
UNION ALL SELECT e.id, jt_compute_hits(e.id) FROM event e WHERE e.kind='gm_report_new' AND e.gm_report_id='65e862d6-9f63-4bca-9e76-f2088a01c3dc';
SELECT pl.label, h.relation, h.distance_km, zp.label AS bagian_zona, e.subject
FROM place_hit h JOIN place pl ON pl.id=h.place_id JOIN event e ON e.id=h.event_id LEFT JOIN reco_zone_part zp ON zp.id=h.part_id
ORDER BY pl.id, h.relation;
\echo '-- titik tanpa keterkaitan'
SELECT label FROM place WHERE id NOT IN (SELECT place_id FROM place_hit);

\echo '== 6. Kartu Titik (P2) =='
WITH pl AS (SELECT * FROM place WHERE label LIKE 'P2%'),
near AS (
  SELECT s.code, s.name, s.level, s.fetched_at, s.is_stale, round((ST_Distance(pl.geom, s.geom)/1000)::numeric,1) AS jarak_km
  FROM pl, v_volcano_status s WHERE ST_DWithin(pl.geom, s.geom, pl.watch_km*1000)),
z AS (
  SELECT n.code, az.noticenumber, az.tanggal, az.rekomendasi_text, az.confidence,
         (SELECT json_agg(json_build_object('bagian',p.label,'kutipan',p.source_phrase)) FROM reco_zone_part p, pl
           WHERE p.zone_id=az.id AND p.kind IN ('radius','sektor','koridor_sungai') AND ST_Intersects(pl.geom,p.geom)) AS di_dalam
  FROM near n JOIN v_active_zone az ON az.volcano_code=n.code)
SELECT jsonb_pretty(jsonb_build_object(
  'titik', (SELECT label FROM pl),
  'gunung_api_dalam_radius_pantau', (SELECT json_agg(near) FROM near),
  'rekomendasi_resmi', (SELECT json_agg(json_build_object('gunung',code,'laporan',noticenumber,'tanggal',tanggal,'keyakinan_parser',confidence,
       'titik_di_dalam',di_dalam,'teks_asli',left(rekomendasi_text,160)||'...')) FROM z),
  'atribusi', 'Sumber: MAGMA Indonesia, PVMBG. Bukan kanal peringatan resmi.'
)) AS kartu;

\echo '== 7. Pengingat lahar bersyarat (hujan pada VAR + lahar pada rekomendasi) =='
SELECT volcano_code, noticenumber, lahar_rain_condition, left(klimatologi_text,70) AS klimatologi FROM v_var_rain_candidate ORDER BY 1;

\echo '== 8. Status gunung: kejadian simulasi tidak boleh mengubah tampilan =='
INSERT INTO event(id, kind, subject, volcano_code, level_to, fetched_at, stale_after, raw_snapshot_id, simulated)
SELECT 'volcano_level:AGU:4:SIMULASI', 'volcano_level', 'AGU', 'AGU', 4, now(), now()+interval '6 min', 1, true;
SELECT code, level FROM v_volcano_status WHERE code='AGU';
SELECT jt_compute_hits('volcano_level:AGU:4:SIMULASI') AS hit_simulasi;

\echo '== 9. Uji konsistensi status tampilan vs payload sumber =='
INSERT INTO consistency_check(volcano_code, shown_level, source_level, snapshot_id, ok)
SELECT s.code, s.level, (j->>'ga_status')::int, ss.id, s.level = (j->>'ga_status')::int
FROM v_volcano_status s
JOIN LATERAL (SELECT id, payload FROM source_snapshot WHERE endpoint='/api/v2/volcano/list' ORDER BY fetched_at DESC LIMIT 1) ss ON true
JOIN LATERAL jsonb_array_elements(ss.payload) j ON j->>'ga_code' = s.code;
SELECT ok, count(*) FROM consistency_check GROUP BY ok;

\echo '== 10. Pelacak rekomendasi (butir laporan Batahan, oleh BPBD uji) =='
INSERT INTO reco_followup(item_id, org_id, status, updated_by)
SELECT i.id, 2, 'belum', 1 FROM gm_reco_item i WHERE i.section='rekomendasi' AND i.kind='butir';
UPDATE reco_followup SET status='sedang', note='Koordinasi dengan Disperkimtan', updated_at=now() WHERE id=1;
UPDATE reco_followup SET status='selesai', note='Saluran drainase dibuat', updated_at=now() WHERE id=1;
SELECT status, count(*) FROM reco_followup GROUP BY 1 ORDER BY 1;
SELECT followup_id, status_from, status_to, note FROM reco_followup_log WHERE followup_id=1 ORDER BY id;
\echo '-- tidak_bisa tanpa alasan harus ditolak'
DO $$ BEGIN
  UPDATE reco_followup SET status='tidak_bisa', note=NULL WHERE id=2;
  RAISE EXCEPTION 'GAGAL: constraint tidak berjalan';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: %', SQLERRM; END $$;

\echo '== 11. Lapor Tanda =='
INSERT INTO sign_report(subscriber_id, kind, description, geom, desa_code, kec_code, assigned_org_id)
SELECT 1, 'retakan', 'Retakan di lereng belakang rumah, makin lebar sejak kemarin (UJI)', ST_MakePoint(99.2,0.35)::geography,
       a.code, a.parent_code, (SELECT id FROM org WHERE admin_code=a.code)
FROM admin_area a WHERE a.level='desa' AND ST_Intersects(a.geom, ST_MakePoint(99.2,0.35)::geography);
SELECT public_id IS NOT NULL AS ada_public_id, kind, status, desa_code, assigned_org_id FROM sign_report;
DO $$ BEGIN
  UPDATE sign_report SET status='ditinjau', assigned_org_id=NULL;
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: status ditinjau tanpa penanggung jawab'; END $$;

\echo '== 12. Batasan pengiriman =='
INSERT INTO alert(event_id, rule_id, audience, severity, template_id, body)
SELECT id, 'R-GA-NAIK', 'warga', 'darurat', 'T-GA-1', '{}' FROM event WHERE kind='volcano_level' AND volcano_code='SMR';
DO $$ BEGIN
  INSERT INTO delivery(alert_id, channel, body_rendered) VALUES (1,'sms','x');
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: pengiriman tanpa tujuan'; END $$;
DO $$ BEGIN
  INSERT INTO sms_contact(org_id,label,phone_enc,phone_hash,consent_at) VALUES (1,'Kades',decode('00','hex'),repeat('b',64),now());
  INSERT INTO delivery(alert_id, sms_contact_id, channel, body_rendered, status, acked_at) VALUES (1,1,'sms','x','acked',now());
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: acked tanpa sent_at'; END $$;

\echo '== 13. Antrean tinjau ops =='
SELECT jenis, subjek, alasan FROM v_review_queue ORDER BY jenis, subjek;

\echo '== 14. Transisi status pengiriman dan Lapor Tanda =='
INSERT INTO subscriber_channel(subscriber_id, channel, address_enc, address_hash, verified_at)
VALUES (1, 'ntfy', decode('00','hex'), repeat('c',64), now());
INSERT INTO delivery(alert_id, subscriber_channel_id, place_id, channel, body_rendered, ack_code)
VALUES (1, 1, 3, 'ntfy', 'UJI', jt_code(10));
UPDATE delivery SET status='sending' WHERE body_rendered='UJI';
UPDATE delivery SET status='sent', sent_at=now() WHERE body_rendered='UJI';
UPDATE delivery SET status='escalated' WHERE body_rendered='UJI';
UPDATE delivery SET status='acked', acked_at=now() WHERE body_rendered='UJI';
SELECT status, sent_at IS NOT NULL AS terkirim, acked_at IS NOT NULL AS dikonfirmasi FROM delivery;
DO $$ BEGIN
  UPDATE delivery SET status='queued' WHERE body_rendered='UJI';
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: %', SQLERRM; END $$;
UPDATE sign_report SET status='ditinjau', handled_by=1;
UPDATE sign_report SET status='diteruskan', assigned_org_id=2;
DO $$ BEGIN
  UPDATE sign_report SET status='baru';
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: %', SQLERRM; END $$;
SELECT status, assigned_org_id FROM sign_report;

\echo '== 15. VAR baru dengan rekomendasi berbeda: zona berganti versi, titik yang baru masuk zona terdeteksi =='
INSERT INTO source_snapshot(endpoint, http_status, payload, payload_hash) VALUES ('/api/v2/volcano/var (SIMULASI UJI)', 200, '{}', repeat('d',64));
INSERT INTO var_report(volcano_code, noticenumber, tanggal, status, rekomendasi_text, reco_hash, snapshot_id)
SELECT 'SMR', '209912312400', '2099-12-31', 3, 'UJI: tidak beraktivitas dalam radius 12 km dari puncak.', repeat('e',64), max(id)
FROM source_snapshot;
UPDATE reco_zone SET valid_to = now() WHERE volcano_code='SMR' AND valid_to IS NULL;
INSERT INTO reco_zone(volcano_code, var_report_id, parser_version, confidence, parsed, valid_from)
SELECT 'SMR', id, 'uji', 1, '{"radius_km":12,"sectors":[],"rivers":[],"lahar":{"places":[]}}', now() + interval '1 second' FROM var_report WHERE noticenumber='209912312400';
INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, geom)
SELECT z.id, 'radius', 'radius 12 km', 'radius 12 km', 12, ST_Buffer(v.geom, 12000)
FROM reco_zone z JOIN volcano v ON v.code=z.volcano_code WHERE z.parser_version='uji';
SELECT count(*) AS zona_aktif_smr FROM reco_zone WHERE volcano_code='SMR' AND valid_to IS NULL;
INSERT INTO event(id, kind, subject, volcano_code, var_report_id, fetched_at, stale_after, raw_snapshot_id)
SELECT 'volcano_reco_changed:SMR:209912312400', 'volcano_reco_changed', 'SMR', 'SMR', id, now(), now()+interval '30 min', snapshot_id
FROM var_report WHERE noticenumber='209912312400';
SELECT jt_compute_hits('volcano_reco_changed:SMR:209912312400') AS n;
-- titik baru masuk zona = dalam_zona pada kejadian ini, tetapi tidak dalam_zona/koridor pada kejadian SMR sebelumnya
SELECT pl.label, 'baru masuk zona' AS hasil
FROM place_hit h JOIN place pl ON pl.id=h.place_id
WHERE h.event_id='volcano_reco_changed:SMR:209912312400' AND h.relation IN ('dalam_zona','koridor_sungai')
  AND NOT EXISTS (SELECT 1 FROM place_hit p2 JOIN event e2 ON e2.id=p2.event_id
                  WHERE p2.place_id=h.place_id AND e2.volcano_code='SMR' AND e2.id<>h.event_id
                    AND p2.relation IN ('dalam_zona','koridor_sungai'))
ORDER BY 1;

\echo '== 16. Luas sektor geodesik dibanding rumus lingkaran (km2) =='
SELECT round((ST_Area(jt_sector(ST_MakePoint(110.446,-7.542)::geography,2,292.5,22.5))/1e6)::numeric,3) AS s90_2km, round((pi()*4*90/360)::numeric,3) AS rumus,
       round((ST_Area(jt_sector(ST_MakePoint(110.446,-7.542)::geography,13,112.5,157.5))/1e6)::numeric,2) AS s45_13km, round((pi()*169*45/360)::numeric,2) AS rumus2,
       round((ST_Area(jt_sector(ST_MakePoint(110.446,-7.542)::geography,2,0,360))/1e6)::numeric,3) AS s360_2km, round((pi()*4)::numeric,3) AS rumus3;

\echo '== 17. Kueri aplikasi: Kartu Titik (titik P2) dan pencari eskalasi =='
PREPARE kartu(bigint) AS
WITH pl AS (SELECT * FROM place WHERE id = $1),
near AS (
  SELECT s.code, s.name, s.level, s.fetched_at, s.is_stale,
         round((ST_Distance(pl.geom, s.geom)/1000)::numeric,1) AS jarak_km
  FROM pl, v_volcano_status s WHERE ST_DWithin(pl.geom, s.geom, pl.watch_km*1000))
SELECT n.code, n.level, n.jarak_km, az.noticenumber, az.confidence,
  (SELECT json_agg(json_build_object('bagian', p.label, 'kutipan', p.source_phrase))
     FROM reco_zone_part p, pl
    WHERE p.zone_id = az.id AND p.kind IN ('radius','sektor','koridor_sungai')
      AND ST_Intersects(pl.geom, p.geom)) AS titik_di_dalam
FROM near n LEFT JOIN v_active_zone az ON az.volcano_code = n.code
ORDER BY n.level DESC, n.jarak_km;
SELECT id AS p2 FROM place WHERE label LIKE 'P2%' \gset
EXECUTE kartu(:p2);
UPDATE delivery SET sent_at = now() - interval '20 minutes' WHERE body_rendered='UJI';
BEGIN;
INSERT INTO delivery(alert_id, subscriber_channel_id, channel, round_no, body_rendered, status, sent_at, ack_code)
VALUES (1, 1, 'ntfy', 2, 'UJI2', 'queued', NULL, jt_code(10));
UPDATE delivery SET status='sending' WHERE body_rendered='UJI2';
UPDATE delivery SET status='sent', sent_at = now() - interval '20 minutes' WHERE body_rendered='UJI2';
SELECT d.body_rendered, d.round_no
FROM delivery d JOIN alert a ON a.id = d.alert_id
WHERE d.status = 'sent' AND d.acked_at IS NULL AND a.severity = 'darurat'
  AND d.sent_at < now() - make_interval(mins => 15)
  AND d.round_no < 3
FOR UPDATE OF d SKIP LOCKED;
ROLLBACK;

\echo '== 18. Warga menghapus data: data milik warga terhapus berantai, laporan tanda tetap tanpa identitas =='
SELECT (SELECT count(*) FROM place WHERE subscriber_id=1) AS titik_warga, (SELECT count(*) FROM subscriber_channel) AS kanal,
       (SELECT count(*) FROM delivery WHERE subscriber_channel_id IS NOT NULL) AS kiriman_warga,
       (SELECT count(*) FROM place_hit h JOIN place p ON p.id=h.place_id WHERE p.subscriber_id=1) AS relasi_warga;
DELETE FROM subscriber WHERE id=1;
SELECT (SELECT count(*) FROM place WHERE subscriber_id IS NOT NULL) AS titik_warga, (SELECT count(*) FROM subscriber_channel) AS kanal,
       (SELECT count(*) FROM delivery WHERE subscriber_channel_id IS NOT NULL) AS kiriman_warga,
       (SELECT count(*) FROM place WHERE org_id IS NOT NULL) AS titik_lembaga_tetap,
       (SELECT count(*) FROM sign_report WHERE subscriber_id IS NULL) AS laporan_tanpa_identitas;
