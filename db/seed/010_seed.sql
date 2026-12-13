-- 010_seed.sql: development/demo seed. Not official data; rows are marked UJI.
--
-- Run after the volcano data exists: gate.volcano_code REFERENCES volcano(code) and
-- gate_check.zone_id REFERENCES reco_zone(id).
--
-- Stores Argon2id hashes only. Plaintext passwords stay outside the repository
-- (docs/running-backend.md). Re-runnable: guarded by NOT EXISTS / ON CONFLICT.

BEGIN;

-- ------------------------------------------------------------------ org + users
INSERT INTO org(kind, name)
SELECT 'pengelola', 'UJI Pengelola Gerbang'
WHERE NOT EXISTS (SELECT 1 FROM org WHERE name = 'UJI Pengelola Gerbang');

INSERT INTO org_user(org_id, email, pw_hash, role)
SELECT o.id, 'uji-gerbang@contoh.test',
       '$argon2id$v=19$m=19456,t=2,p=1$f2EmIveDgSA/ceGY+PeFKg$BkxBQblSXyzOZRzIBtek+5M91IG1ZsIf87cbTkKVjGE',
       'pengelola'
FROM org o WHERE o.name = 'UJI Pengelola Gerbang'
  AND NOT EXISTS (SELECT 1 FROM org_user WHERE lower(email) = 'uji-gerbang@contoh.test');

INSERT INTO org_user(org_id, email, pw_hash, role)
SELECT o.id, 'uji-ops@contoh.test',
       '$argon2id$v=19$m=19456,t=2,p=1$/LHTzO31bGgoV0eLabwduw$sPJLan1iDte02BIAbtOzm5YOJFvp0k8qPsPxzSxpOdE',
       'ops'
FROM org o WHERE o.name = 'UJI Pengelola Gerbang'
  AND NOT EXISTS (SELECT 1 FROM org_user WHERE lower(email) = 'uji-ops@contoh.test');

-- ------------------------------------------------------------------ sms contact
-- Placeholder ciphertext: this row exists so the delivery queue can be exercised in
-- the demo. It is NOT decryptable and is clearly test data (label starts with UJI).
INSERT INTO sms_contact(org_id, label, phone_enc, phone_hash, consent_at)
SELECT o.id, 'UJI Kontak Pengelola', decode('00','hex'), repeat('0',64), now()
FROM org o WHERE o.name = 'UJI Pengelola Gerbang'
  AND NOT EXISTS (SELECT 1 FROM sms_contact sc WHERE sc.org_id = o.id AND sc.phone_hash = repeat('0',64));

-- ------------------------------------------------------------------------ gates
-- Semeru: the trail from J1 (gate 112.940,-7.995 -> Ranu Kumbolo -> summit), labelled
-- sintetis_uji. It is a straight test line, not the official TNBTS route.
INSERT INTO gate(org_id, name, volcano_code, geom)
SELECT o.id, 'Gerbang uji utara', 'SMR', ST_MakePoint(112.940, -7.995)::geography
FROM org o WHERE o.name = 'UJI Pengelola Gerbang'
  AND EXISTS (SELECT 1 FROM volcano WHERE code = 'SMR')
  AND NOT EXISTS (SELECT 1 FROM gate WHERE name = 'Gerbang uji utara');

INSERT INTO trail(gate_id, name, source, geom)
SELECT g.id, 'Jalur uji ke puncak', 'sintetis_uji',
       ST_MakeLine(ARRAY[ST_MakePoint(112.940, -7.995),
                         ST_MakePoint(112.917, -8.050),
                         ST_MakePoint(112.920, -8.108)])::geography
FROM gate g WHERE g.name = 'Gerbang uji utara'
  AND NOT EXISTS (SELECT 1 FROM trail WHERE gate_id = g.id);

INSERT INTO trail_poi(trail_id, name, geom, km)
SELECT t.id, p.name, p.g,
       round((ST_LineLocatePoint(t.geom::geometry, p.g::geometry) * t.length_m / 1000)::numeric, 2)
FROM trail t
JOIN gate g ON g.id = t.gate_id AND g.name = 'Gerbang uji utara'
CROSS JOIN (VALUES ('Ranu Kumbolo', ST_MakePoint(112.917, -8.050)::geography),
                   ('Puncak',       ST_MakePoint(112.920, -8.108)::geography)) AS p(name, g)
ON CONFLICT (trail_id, name) DO NOTHING;

-- Agung: recommendation without distance (J9). Trail 5 km straight to the summit.
INSERT INTO gate(org_id, name, volcano_code, geom)
SELECT o.id, 'Gerbang uji Agung', 'AGU', ST_Project(v.geom, 5000, radians(180))::geography
FROM org o, volcano v WHERE o.name = 'UJI Pengelola Gerbang' AND v.code = 'AGU'
  AND NOT EXISTS (SELECT 1 FROM gate WHERE name = 'Gerbang uji Agung');

INSERT INTO trail(gate_id, name, source, geom)
SELECT g.id, 'Jalur uji Agung', 'sintetis_uji',
       ST_MakeLine(g.geom::geometry, v.geom::geometry)::geography
FROM gate g JOIN volcano v ON v.code = g.volcano_code
WHERE g.name = 'Gerbang uji Agung' AND NOT EXISTS (SELECT 1 FROM trail WHERE gate_id = g.id);

-- Marapi: radius 3 km (J10). Trail 6 km straight to the summit.
INSERT INTO gate(org_id, name, volcano_code, geom)
SELECT o.id, 'Gerbang uji Marapi', 'MAR', ST_Project(v.geom, 6000, radians(180))::geography
FROM org o, volcano v WHERE o.name = 'UJI Pengelola Gerbang' AND v.code = 'MAR'
  AND NOT EXISTS (SELECT 1 FROM gate WHERE name = 'Gerbang uji Marapi');

INSERT INTO trail(gate_id, name, source, geom)
SELECT g.id, 'Jalur uji Marapi', 'sintetis_uji',
       ST_MakeLine(g.geom::geometry, v.geom::geometry)::geography
FROM gate g JOIN volcano v ON v.code = g.volcano_code
WHERE g.name = 'Gerbang uji Marapi' AND NOT EXISTS (SELECT 1 FROM trail WHERE gate_id = g.id);

-- --------------------------------------------------- gate contact + short name
-- Numbers are placeholders marked UJI: the real gate contact is the managing
-- organisation's own operational number and must be set per deployment.
UPDATE gate SET
  short_name = 'Ranupani',
  emergency_contact = '0334-000-001 (uji)'
WHERE name = 'Gerbang uji utara' AND (short_name IS NULL OR emergency_contact IS NULL);

UPDATE gate SET
  short_name = 'Agung',
  emergency_contact = '0363-000-003 (uji)'
WHERE name = 'Gerbang uji Agung' AND (short_name IS NULL OR emergency_contact IS NULL);

UPDATE gate SET
  short_name = 'Marapi',
  emergency_contact = '0752-000-002 (uji)'
WHERE name = 'Gerbang uji Marapi' AND (short_name IS NULL OR emergency_contact IS NULL);

COMMIT;
