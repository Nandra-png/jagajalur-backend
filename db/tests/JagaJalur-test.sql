\set ON_ERROR_STOP on
\pset footer off
\echo '== J1. Data uji gerbang (sintetis, bukan data resmi TNBTS) =='
INSERT INTO org(kind, name) VALUES ('pengelola','UJI Pengelola Gerbang');
INSERT INTO org_user(org_id, email, pw_hash, role) SELECT id, 'uji-gerbang@contoh.test', '$argon2id$UJI', 'pengelola' FROM org WHERE name='UJI Pengelola Gerbang';
INSERT INTO gate(org_id, name, volcano_code, geom)
SELECT id, 'Gerbang uji utara', 'SMR', ST_MakePoint(112.940,-7.995)::geography FROM org WHERE name='UJI Pengelola Gerbang';
-- Garis jalur sintetis: gerbang uji -> Ranu Kumbolo (koordinat Wikipedia 8.050 LS 112.917 BT) -> puncak (koordinat volcano/list)
INSERT INTO trail(gate_id, name, source, geom)
SELECT 1, 'Jalur uji ke puncak', 'sintetis_uji',
  ST_MakeLine(ARRAY[ST_MakePoint(112.940,-7.995), ST_MakePoint(112.917,-8.050), ST_MakePoint(112.920,-8.108)])::geography;
INSERT INTO trail_poi(trail_id, name, geom, km)
SELECT 1, p.name, p.g, round((ST_LineLocatePoint(t.geom::geometry, p.g::geometry) * t.length_m / 1000)::numeric, 2)
FROM trail t, (VALUES ('Ranu Kumbolo', ST_MakePoint(112.917,-8.050)::geography), ('Puncak', ST_MakePoint(112.920,-8.108)::geography)) p(name, g)
WHERE t.id = 1;
SELECT name, round((length_m/1000)::numeric,2) AS panjang_km FROM trail;
SELECT name, km FROM trail_poi ORDER BY km;
SELECT round((ST_Distance(ST_MakePoint(112.917,-8.050)::geography, geom)/1000)::numeric,2) AS ranu_kumbolo_ke_puncak_km FROM volcano WHERE code='SMR';

\echo '== J2. Potongan jalur di dalam zona aktif Semeru (VAR 202612101200) =='
SELECT kind, label, noticenumber, from_km, to_km, length_km FROM jt_trail_check(1);

\echo '== J3. Papan Gerbang sebelum diperiksa =='
SELECT name, level, needs_check FROM v_gate_board;

\echo '== J4. Keputusan pengelola: buka sampai Ranu Kumbolo =='
INSERT INTO gate_check(gate_id, zone_id, level_seen, trail_check, decision, open_until_poi_id, note, checked_by)
SELECT 1, z.id, (SELECT level FROM v_volcano_status WHERE code='SMR'), (SELECT jsonb_agg(to_jsonb(c)) FROM jt_trail_check(1) c), 'buka_sampai',
       (SELECT id FROM trail_poi WHERE name='Ranu Kumbolo'), 'UJI', (SELECT id FROM org_user WHERE email='uji-gerbang@contoh.test')
FROM reco_zone z WHERE z.volcano_code='SMR' AND z.valid_to IS NULL;
SELECT name, decision, needs_check FROM v_gate_board;
DO $$ BEGIN
  INSERT INTO gate_check(gate_id, zone_id, level_seen, trail_check, decision, checked_by)
  SELECT 1, id, 3, '[]', 'buka_sampai', 1 FROM reco_zone WHERE volcano_code='SMR' AND valid_to IS NULL;
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: buka_sampai tanpa titik batas'; END $$;

\echo '== J5. Rombongan dan Kartu Rombongan =='
INSERT INTO trip(gate_id, booking_ref, group_size, leader_phone_enc, leader_phone_hash, consent_at, start_date, end_date)
VALUES (1,'UJI-001',4, decode('00','hex'), repeat('a',64), now(), current_date, current_date+1),
       (1,'UJI-002',6, NULL, NULL, NULL, current_date, current_date+1);
UPDATE trip SET status='naik', checked_in_at=now() WHERE booking_ref='UJI-001';
INSERT INTO trip_card(trip_id, gate_check_id, content, content_hash)
SELECT t.id, gc.id, jsonb_build_object('keputusan', gc.decision, 'batas', 'Ranu Kumbolo'), repeat('f',64)
FROM trip t, gate_check gc WHERE t.booking_ref='UJI-001';
SELECT booking_ref, status, group_size, leader_phone_enc IS NOT NULL AS ada_kontak FROM v_trip_active ORDER BY 1;
DO $$ BEGIN
  INSERT INTO trip(gate_id, group_size, leader_phone_enc, start_date, end_date) VALUES (1, 3, decode('00','hex'), current_date, current_date);
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: nomor ketua tanpa persetujuan'; END $$;

\echo '== J6. Rekomendasi berubah: keputusan lama tidak berlaku lagi =='
INSERT INTO source_snapshot(endpoint, http_status, payload, payload_hash) VALUES ('/api/v2/volcano/var (SIMULASI UJI)', 200, '{}', repeat('d',64));
INSERT INTO var_report(volcano_code, noticenumber, tanggal, status, rekomendasi_text, reco_hash, snapshot_id)
SELECT 'SMR','209912312400','2099-12-31',3,'UJI: tidak beraktivitas dalam radius 8 km dari puncak.', repeat('e',64), max(id) FROM source_snapshot;
UPDATE reco_zone SET valid_to = now() WHERE volcano_code='SMR' AND valid_to IS NULL;
INSERT INTO reco_zone(volcano_code, var_report_id, parser_version, confidence, parsed, valid_from)
SELECT 'SMR', id, 'uji', 1, '{"radius_km":8}', now() + interval '1 second' FROM var_report WHERE noticenumber='209912312400';
INSERT INTO reco_zone_part(zone_id, kind, label, source_phrase, km, geom)
SELECT z.id,'radius','radius 8 km','radius 8 km',8, ST_Buffer(v.geom, 8000) FROM reco_zone z JOIN volcano v ON v.code=z.volcano_code WHERE z.parser_version='uji';
SELECT name, needs_check FROM v_gate_board;
SELECT kind, label, from_km, to_km FROM jt_trail_check(1);
SELECT p.name AS titik_batas_keputusan_lama, ST_Intersects(p.geom, zp.geom) AS kini_di_dalam_zona
FROM gate_check gc JOIN trail_poi p ON p.id=gc.open_until_poi_id
JOIN reco_zone z ON z.volcano_code='SMR' AND z.valid_to IS NULL JOIN reco_zone_part zp ON zp.zone_id=z.id;
\echo '-- rombongan yang harus dikabari'
SELECT booking_ref, status, leader_phone_enc IS NOT NULL AS bisa_sms FROM v_trip_active ORDER BY 1;

\echo '== J7. Kabar ke ketua rombongan memakai tabel delivery yang sama =='
INSERT INTO event(id, kind, subject, volcano_code, var_report_id, fetched_at, stale_after, raw_snapshot_id, simulated)
SELECT 'volcano_reco_changed:SMR:209912312400', 'volcano_reco_changed', 'SMR', 'SMR', r.id, now(), now() + interval '30 minutes', r.snapshot_id, true
FROM var_report r WHERE r.noticenumber='209912312400';
INSERT INTO alert(event_id, rule_id, audience, severity, template_id, body)
VALUES ('volcano_reco_changed:SMR:209912312400','R-JALUR-1','pengelola','darurat','jalur_reco_changed','{"simulasi":true}');
INSERT INTO delivery(alert_id, trip_id, channel, body_rendered)
SELECT a.id, t.id, 'sms', 'SIMULASI: rekomendasi berubah' FROM alert a, trip t
WHERE a.rule_id='R-JALUR-1' AND t.booking_ref='UJI-001';
SELECT t.booking_ref, d.channel, d.round_no, d.status FROM delivery d JOIN trip t ON t.id=d.trip_id;
DO $$ BEGIN
  INSERT INTO delivery(alert_id, trip_id, channel, body_rendered)
  SELECT a.id, t.id, 'sms', 'ganda' FROM alert a, trip t WHERE a.rule_id='R-JALUR-1' AND t.booking_ref='UJI-001';
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK ditolak: kiriman ganda ke rombongan yang sama pada putaran yang sama'; END $$;
DO $$ BEGIN
  INSERT INTO delivery(alert_id, trip_id, sms_contact_id, channel, body_rendered)
  SELECT a.id, t.id, 1, 'sms', 'dua tujuan' FROM alert a, trip t WHERE a.rule_id='R-JALUR-1' AND t.booking_ref='UJI-001';
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK ditolak: satu kiriman dengan dua tujuan'; END $$;
DO $$ BEGIN
  UPDATE delivery SET status='acked' WHERE trip_id IS NOT NULL;
  RAISE EXCEPTION 'GAGAL';
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'OK ditolak: konfirmasi tanpa kirim (%)', SQLSTATE; END $$;

\echo '== J8. Status berubah tanpa rekomendasi baru: keputusan juga gugur =='
BEGIN;
INSERT INTO gate_check(gate_id, zone_id, level_seen, trail_check, decision, checked_by)
SELECT 1, z.id, (SELECT level FROM v_volcano_status WHERE code='SMR'), COALESCE((SELECT jsonb_agg(to_jsonb(c)) FROM jt_trail_check(1) c),'[]'), 'tutup',
       (SELECT id FROM org_user WHERE email='uji-gerbang@contoh.test')
FROM reco_zone z WHERE z.volcano_code='SMR' AND z.valid_to IS NULL;
SELECT name, level, decision, needs_check AS sebelum_status_berubah FROM v_gate_board;
INSERT INTO event(id, kind, subject, volcano_code, level_from, level_to, fetched_at, stale_after, raw_snapshot_id)
SELECT 'volcano_level:SMR:4:UJI', 'volcano_level', 'SMR', 'SMR', 3, 4, now() + interval '1 minute', now() + interval '30 minutes', max(id) FROM source_snapshot;
SELECT name, level, decision, needs_check AS sesudah_status_berubah FROM v_gate_board;
ROLLBACK;

\echo '== J9. Gunung lain dengan rekomendasi tanpa jarak (Agung, arsip asli) =='
BEGIN;
INSERT INTO gate(org_id, name, volcano_code, geom)
SELECT o.id, 'Gerbang uji Agung', 'AGU', ST_Project(v.geom, 5000, radians(180))::geography FROM org o, volcano v WHERE o.name='UJI Pengelola Gerbang' AND v.code='AGU';
INSERT INTO trail(gate_id, name, source, geom)
SELECT g.id, 'Jalur uji Agung', 'sintetis_uji', ST_MakeLine(g.geom::geometry, v.geom::geometry)::geography
FROM gate g JOIN volcano v ON v.code=g.volcano_code WHERE g.name='Gerbang uji Agung';
SELECT g.name, round((t.length_m/1000)::numeric,2) AS panjang_km,
       (SELECT count(*) FROM reco_zone z JOIN reco_zone_part p ON p.zone_id=z.id WHERE z.volcano_code='AGU' AND z.valid_to IS NULL) AS bagian_zona_tergambar,
       (SELECT count(*) FROM jt_trail_check(t.id)) AS potongan_jalur
FROM gate g JOIN trail t ON t.gate_id=g.id WHERE g.name='Gerbang uji Agung';
SELECT name, level, needs_check FROM v_gate_board WHERE name='Gerbang uji Agung';
ROLLBACK;

\echo '== J10. Gunung lain dengan rekomendasi berjarak (Marapi, arsip asli) =='
BEGIN;
INSERT INTO gate(org_id, name, volcano_code, geom)
SELECT o.id, 'Gerbang uji Marapi', 'MAR', ST_Project(v.geom, 6000, radians(180))::geography FROM org o, volcano v WHERE o.name='UJI Pengelola Gerbang' AND v.code='MAR';
INSERT INTO trail(gate_id, name, source, geom)
SELECT g.id, 'Jalur uji Marapi', 'sintetis_uji', ST_MakeLine(g.geom::geometry, v.geom::geometry)::geography
FROM gate g JOIN volcano v ON v.code=g.volcano_code WHERE g.name='Gerbang uji Marapi';
SELECT c.kind, c.label, c.noticenumber, c.from_km, c.to_km
FROM trail t JOIN gate g ON g.id=t.gate_id, jt_trail_check(t.id) c WHERE g.name='Gerbang uji Marapi';
ROLLBACK;
