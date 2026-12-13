#!/usr/bin/env bash
# End-to-end demo over HTTP, no frontend. Every step prints PASS/FAIL and the
# script exits non-zero on the first failure.
#
#   bash scripts/smoke.sh
#
# Requires: API on 127.0.0.1:4000, database seeded, demo passwords in
# ~/jagajalur-private/demo-credentials.txt (never in the repo).
# Re-runnable: booking references carry a timestamp, so a second run does not collide.
# Not a database reset: counts accumulate (assertions use >= where expected).
# The login limiter is 5 attempts / 15 min per IP and lives in the API process, so a
# third run inside 15 minutes needs an API restart.
set -uo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] && { set -a; . ./.env; set +a; }       # DATABASE_URL for the psql checks
: "${DATABASE_URL:?DATABASE_URL missing: create .env (bash scripts/gen-env.sh)}"
API="${API:-http://127.0.0.1:4000}"
. "$(dirname "$0")/_platform.sh"
JAR="$(mktemp)"; trap 'rm -f "$JAR"' EXIT
CRED="$HOME/jagajalur-private/demo-credentials.txt"
PY="$(command -v python3)"
FAILS=0
RESET=0
for a in "$@"; do [ "$a" = "--reset" ] && RESET=1; done

pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s: %s\n' "$1" "$2"; FAILS=$((FAILS+1)); }
dig()  { "$PY" -c "import json,sys;d=json.load(sys.stdin);print($1)" 2>/dev/null; }

[ -f "$CRED" ] || { echo "missing $CRED (demo passwords)"; exit 2; }
PW=$(awk -F' : ' '/uji-gerbang@contoh.test/{print $2}' "$CRED")
[ -n "$PW" ] || { echo "no password for uji-gerbang@contoh.test in $CRED"; exit 2; }

if [ "$RESET" = "1" ]; then
  echo "== --reset: rebuilding the database first =="
  bash scripts/db-reset.sh --yes >/dev/null || { echo "db-reset failed"; exit 2; }
fi

# --- 1. health + login ------------------------------------------------------
code=$(curl -sS -o /dev/null -w '%{http_code}' "$API/healthz")
[ "$code" = "200" ] && pass "healthz 200" || fail "healthz" "got $code"

login_body=$("$PY" -c "import json,sys;print(json.dumps({'email':'uji-gerbang@contoh.test','password':sys.argv[1]}))" "$PW")
code=$(curl -sS -c "$JAR" -o /tmp/smoke_login.json -w '%{http_code}' \
  -H 'content-type: application/json' -d "$login_body" "$API/api/auth/login")
[ "$code" = "200" ] && pass "login 200" || fail "login" "got $code $(cat /tmp/smoke_login.json)"

code=$(curl -sS -o /dev/null -w '%{http_code}' -H 'content-type: application/json' \
  -d '{"email":"uji-gerbang@contoh.test","password":"definitely-wrong"}' "$API/api/auth/login")
[ "$code" = "401" ] && pass "wrong password 401" || fail "wrong password" "got $code"

code=$(curl -sS -o /dev/null -w '%{http_code}' "$API/api/gates/1/board")
[ "$code" = "401" ] && pass "board without session 401" || fail "board without session" "got $code"

# body handling: no body must not be a 500, malformed JSON must be a 400
code=$(curl -sS -X POST -o /dev/null -w '%{http_code}' -H 'content-type: application/json' \
  --data-binary '' "$API/api/auth/logout")
[ "$code" = "200" ] && pass "empty JSON body accepted (logout 200)" || fail "empty JSON body" "got $code"

code=$(curl -sS -X POST -o /dev/null -w '%{http_code}' -H 'content-type: application/json' \
  --data-binary '{not json' "$API/api/auth/login")
[ "$code" = "400" ] && pass "malformed JSON body 400" || fail "malformed JSON body" "got $code"

# --- 2. Semeru board --------------------------------------------------------
curl -sS -b "$JAR" -o /tmp/smoke_board.json -w '' "$API/api/gates/1/board"
GATE_NAME=$(dig "d['gate']['name']" < /tmp/smoke_board.json)
LEVEL=$(dig "d['gate']['level']" < /tmp/smoke_board.json)
ZONE=$(dig "d['zona']['id']" < /tmp/smoke_board.json)
RANGE=$(dig "','.join(f\"{float(p['from_km']):.2f}-{float(p['to_km']):.2f}\" for p in d['potongan'])" < /tmp/smoke_board.json)
PUNYA=$(dig "str(d['rekomendasi']['punya_jarak'])" < /tmp/smoke_board.json)
NEEDS=$(dig "str(d['perlu_diperiksa'])" < /tmp/smoke_board.json)
[ "$RANGE" = "8.03-13.01" ] && pass "Semeru cut is km 8.03–13.01" || fail "Semeru cut" "got '$RANGE'"
[ "$PUNYA" = "True" ] && pass "recommendation has distance" || fail "punya_jarak" "got $PUNYA"
if [ "$NEEDS" = "True" ]; then
  pass "board needs check before a decision"
elif [ "$RESET" = "0" ] && [ "$NEEDS" = "False" ]; then
  pass "board already decided today (re-run on the same database; use --reset for a strict run)"
else
  fail "needs_check" "got $NEEDS"
fi

code=$(curl -sS -o /dev/null -w '%{http_code}' -b "$JAR" "$API/api/gates/2/board")
agung=$("$PY" -c "import json;d=json.load(open('/tmp/smoke_board.json'));print('ok')")
curl -sS -b "$JAR" -o /tmp/smoke_agung.json "$API/api/gates/2/board"
AGUNG_PUNYA=$(dig "str(d['rekomendasi']['punya_jarak'])" < /tmp/smoke_agung.json)
AGUNG_CUTS=$(dig "len(d['potongan'])" < /tmp/smoke_agung.json)
[ "$AGUNG_PUNYA" = "False" ] && pass "Agung: punya_jarak false" || fail "Agung punya_jarak" "got $AGUNG_PUNYA"
[ "$AGUNG_CUTS" = "0" ] && pass "Agung: no trail cut" || fail "Agung cuts" "got $AGUNG_CUTS"

# --- 3. decision ------------------------------------------------------------
POI=$(dig "[p['id'] for p in d['jalur']['poi'] if p['name']=='Ranu Kumbolo'][0]" < /tmp/smoke_board.json)
dec=$("$PY" -c "import json,sys;print(json.dumps({'zone_id':int(sys.argv[1]),'level_seen':int(sys.argv[2]),'decision':'buka_sampai','open_until_poi_id':int(sys.argv[3]),'note':'UJI smoke'}))" "$ZONE" "$LEVEL" "$POI")
code=$(curl -sS -b "$JAR" -o /tmp/smoke_dec.json -w '%{http_code}' \
  -H 'content-type: application/json' -d "$dec" "$API/api/gates/1/checks")
[ "$code" = "200" ] && pass "decision buka_sampai saved" || fail "decision" "got $code $(cat /tmp/smoke_dec.json)"

code=$(curl -sS -b "$JAR" -o /tmp/smoke_409.json -w '%{http_code}' \
  -H 'content-type: application/json' \
  -d "$("$PY" -c "import json,sys;d=json.loads(sys.argv[1]);d['zone_id']=int(d['zone_id'])+500;print(json.dumps(d))" "$dec")" \
  "$API/api/gates/1/checks")
[ "$code" = "409" ] && pass "decision against a non-active zone 409" || fail "409 on stale zone" "got $code $(cat /tmp/smoke_409.json)"

curl -sS -b "$JAR" -o /tmp/smoke_board2.json "$API/api/gates/1/board"
NEEDS2=$(dig "str(d['perlu_diperiksa'])" < /tmp/smoke_board2.json)
[ "$NEEDS2" = "False" ] && pass "board no longer needs check after decision" || fail "needs_check after decision" "got $NEEDS2"

# --- 4. trip with consent ---------------------------------------------------
# "today" as the database sees it (APP_TIMEZONE), so the group is active right away
START=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT current_date" | tr -d ' ')
END=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT current_date + 1" | tr -d ' ')
STAMP=$(date +%H%M%S)
trip=$("$PY" -c "import json,sys;print(json.dumps({'booking_ref':sys.argv[3],'group_size':4,'start_date':sys.argv[1],'end_date':sys.argv[2],'leader_phone':'081234567890','consent':True}))" "$START" "$END" "UJI-SMOKE-$STAMP")
code=$(curl -sS -b "$JAR" -o /tmp/smoke_trip.json -w '%{http_code}' \
  -H 'content-type: application/json' -d "$trip" "$API/api/gates/1/trips")
[ "$code" = "200" ] && pass "trip registered with consent" || fail "trip" "got $code $(cat /tmp/smoke_trip.json)"

nobody=$("$PY" -c "import json,sys;print(json.dumps({'booking_ref':sys.argv[3],'group_size':2,'start_date':sys.argv[1],'end_date':sys.argv[2],'leader_phone':'081234567891','consent':False}))" "$START" "$END" "UJI-NOCONSENT-$STAMP")
code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' -d "$nobody" "$API/api/gates/1/trips")
[ "$code" = "400" ] && pass "phone without consent 400" || fail "phone without consent" "got $code"

# --- 4b. GPX upload ---------------------------------------------------------
cat > /tmp/smoke_route.gpx <<'GPX'
<?xml version="1.0"?><gpx version="1.1" creator="smoke" xmlns="http://www.topografix.com/GPX/1/1">
<trk><name>smoke</name><trkseg>
<trkpt lat="-0.3810" lon="100.4740"><ele>1300</ele></trkpt>
<trkpt lat="-0.3700" lon="100.4500"><ele>1900</ele></trkpt>
<trkpt lat="-0.3600" lon="100.4400"><ele>2500</ele></trkpt>
</trkseg></trk>
<wpt lat="-0.3750" lon="100.4600"><name>Pos 1</name></wpt>
</gpx>
GPX
code=$(curl -sS -b "$JAR" -o /tmp/smoke_trail.json -w '%{http_code}' \
  -H 'content-type: application/gpx+xml' --data-binary @/tmp/smoke_route.gpx "$API/api/gates/3/trails")
TPOIS=$(dig "int(d['trail']['pois'])" < /tmp/smoke_trail.json 2>/dev/null)
[ "$code" = "200" ] && [ "${TPOIS:-0}" -ge 1 ] && pass "GPX uploaded: trail stored with $TPOIS POI" \
  || fail "trails" "http $code pois ${TPOIS:-?} $(cat /tmp/smoke_trail.json)"

# --- 4c. input and access rules (each must be a clean 4xx, never a 500) ----
bad_phone=$("$PY" -c "import json,sys;print(json.dumps({'booking_ref':'UJI-BADPHONE','group_size':2,'start_date':sys.argv[1],'end_date':sys.argv[1],'leader_phone':'12345','consent':True}))" "$START")
code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' -d "$bad_phone" "$API/api/gates/1/trips")
[ "$code" = "400" ] && pass "invalid phone number 400" || fail "invalid phone" "got $code"

head -c 1100000 /dev/zero | tr '\0' 'a' > /tmp/smoke_big.gpx
code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/gpx+xml' \
  --data-binary @/tmp/smoke_big.gpx "$API/api/gates/1/trails")
[ "$code" = "413" ] && pass "GPX over 1 MB 413" || fail "GPX over 1 MB" "got $code"

code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -F 'file=@/tmp/smoke_route.gpx' "$API/api/gates/1/trails")
[ "$code" = "415" ] && pass "multipart upload 415 (send the raw GPX body)" || fail "multipart upload" "got $code"

curl -sS -b "$JAR" -o /tmp/smoke_marapi.json "$API/api/gates/3/board"
MZ=$(dig "d['zona']['id']" < /tmp/smoke_marapi.json); ML=$(dig "d['gate']['level']" < /tmp/smoke_marapi.json)
code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' \
  -d "{\"zone_id\":$MZ,\"level_seen\":$ML,\"decision\":\"buka_sampai\",\"open_until_poi_id\":$POI}" "$API/api/gates/3/checks")
[ "$code" = "400" ] && pass "boundary point from another gate's trail 400" || fail "foreign POI" "got $code"

OPS_PW=$(awk -F' : ' '/uji-ops@contoh.test/{print $2}' "$CRED")
if [ -n "$OPS_PW" ]; then
  OJAR="$(mktemp)"
  ops_body=$("$PY" -c "import json,sys;print(json.dumps({'email':'uji-ops@contoh.test','password':sys.argv[1]}))" "$OPS_PW")
  curl -sS -c "$OJAR" -o /dev/null -H 'content-type: application/json' \
    -d "$ops_body" "$API/api/auth/login"
  code=$(curl -sS -b "$OJAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' -d "$dec" "$API/api/gates/1/checks")
  [ "$code" = "403" ] && pass "ops role cannot decide (403)" || fail "ops decision" "got $code"
  rm -f "$OJAR"
fi

# another organisation must not see or change this gate
"$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -c "
  INSERT INTO org(kind, name) SELECT 'pengelola', 'UJI Lembaga Lain (smoke)'
   WHERE NOT EXISTS (SELECT 1 FROM org WHERE name = 'UJI Lembaga Lain (smoke)');
  INSERT INTO org_user(org_id, email, pw_hash, role)
  SELECT o.id, 'uji-lain@contoh.test', (SELECT pw_hash FROM org_user WHERE email = 'uji-gerbang@contoh.test'), 'pengelola'
    FROM org o WHERE o.name = 'UJI Lembaga Lain (smoke)'
     AND NOT EXISTS (SELECT 1 FROM org_user WHERE email = 'uji-lain@contoh.test');" >/dev/null
XJAR="$(mktemp)"
lain_body=$("$PY" -c "import json,sys;print(json.dumps({'email':'uji-lain@contoh.test','password':sys.argv[1]}))" "$PW")
curl -sS -c "$XJAR" -o /dev/null -H 'content-type: application/json' \
  -d "$lain_body" "$API/api/auth/login"
code=$(curl -sS -b "$XJAR" -o /dev/null -w '%{http_code}' "$API/api/gates/1/board")
[ "$code" = "404" ] && pass "other organisation cannot read this gate (404)" || fail "cross-org board" "got $code"
code=$(curl -sS -b "$XJAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' -d "$dec" "$API/api/gates/1/checks")
[ "$code" = "404" ] && pass "other organisation cannot decide for this gate (404)" || fail "cross-org decision" "got $code"
rm -f "$XJAR"

# --- 5. card ---------------------------------------------------------------
CODE=$(dig "d['card']['code']" < /tmp/smoke_trip.json)
curl -sS -o /tmp/smoke_card.json -D /tmp/smoke_card.hdr "$API/api/cards/$CODE"
has_phone=$(grep -c '81234567890' /tmp/smoke_card.json || true)
[ "$has_phone" = "0" ] && pass "card has no personal data" || fail "card PII" "phone number found"
nostore=$(grep -ci 'cache-control: no-store' /tmp/smoke_card.hdr || true)
[ "$nostore" -ge 1 ] && pass "card is no-store" || fail "card cache-control" "no-store missing"
NC=$(dig "str(d['newer_available'])" < /tmp/smoke_card.json)
[ "$NC" = "False" ] && pass "card not stale yet" || fail "card newer_available" "got $NC"

# --- 6. simulation: recommendation changes while a group is on the trail ----
export DEMO_MODE=1
WK=services/worker
"$PY" -m jagajalur_worker.cli sim reco SMR --radius-km 8 >/tmp/smoke_sim.log 2>&1 \
  || { ( cd "$WK" && PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.cli sim reco SMR --radius-km 8 >/tmp/smoke_sim.log 2>&1 ); }
grep -q "sim reco SMR" /tmp/smoke_sim.log && pass "sim reco SMR --radius-km 8" || fail "sim reco" "$(tail -2 /tmp/smoke_sim.log)"

curl -sS -b "$JAR" -o /tmp/smoke_board3.json "$API/api/gates/1/board"
NEEDS3=$(dig "str(d['perlu_diperiksa'])" < /tmp/smoke_board3.json)
RANGE3=$(dig "','.join(f\"{float(p['from_km']):.2f}-{float(p['to_km']):.2f}\" for p in d['potongan'])" < /tmp/smoke_board3.json)
[ "$NEEDS3" = "True" ] && pass "board needs check again after the change" || fail "needs_check after change" "got $NEEDS3"
[ "$RANGE3" = "4.91-13.01" ] && pass "cut moved to km 4.91–13.01 with the 8 km zone" || fail "cut after change" "got '$RANGE3'"

# a decision and a group registered DURING the simulation must not block sim reset
SZ=$(dig "d['zona']['id']" < /tmp/smoke_board3.json)
code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' \
  -d "{\"zone_id\":$SZ,\"level_seen\":$LEVEL,\"decision\":\"tutup\",\"note\":\"UJI keputusan saat simulasi\"}" "$API/api/gates/1/checks")
[ "$code" = "200" ] && pass "new decision (tutup) against the simulated zone" || fail "decision during simulation" "got $code"
simtrip=$("$PY" -c "import json,sys;print(json.dumps({'booking_ref':'UJI-SIM-'+sys.argv[2],'group_size':2,'start_date':sys.argv[1],'end_date':sys.argv[1]}))" "$START" "$STAMP")
code=$(curl -sS -b "$JAR" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' -d "$simtrip" "$API/api/gates/1/trips")
[ "$code" = "200" ] && pass "group registered during the simulation" || fail "group during simulation" "got $code"

# --- 7. alert + delivery to the group --------------------------------------
( cd "$WK" && PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.notify >/tmp/smoke_notify.log 2>&1 )
grep -q "simulated" /tmp/smoke_notify.log && pass "delivery queue drained (simulated send)" || fail "notify" "$(tail -2 /tmp/smoke_notify.log)"

trip_deliveries=$("$PGBIN/psql" "$DATABASE_URL" -tAc \
  "SELECT count(*) FROM delivery WHERE trip_id IS NOT NULL AND status='sent'" | tr -d ' ')
[ "${trip_deliveries:-0}" -ge 1 ] && pass "group delivery queued and sent ($trip_deliveries)" || fail "group delivery" "got $trip_deliveries"

sim_alerts=$("$PGBIN/psql" "$DATABASE_URL" -tAc \
  "SELECT count(*) FROM alert a JOIN event e ON e.id=a.event_id WHERE e.simulated" | tr -d ' ')
[ "${sim_alerts:-0}" -ge 1 ] && pass "alert rows exist for the simulated change" || fail "alerts" "got $sim_alerts"

ALERT_ID=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT id FROM alert ORDER BY id DESC LIMIT 1" | tr -d ' ')
for n in 1 2; do
  eval "NC$n=$(curl -sS -b "$JAR" -o /tmp/smoke_notify_$n.json -w '%{http_code}' \
    -H 'content-type: application/json' -d "{\"alert_id\":$ALERT_ID}" "$API/api/gates/1/notify-trips")"
done
[ "$NC1" = "200" ] && [ "$NC2" = "200" ] && pass "notify-trips twice: both accepted (rounds), no conflict" \
  || fail "notify rounds" "http $NC1/$NC2 $(cat /tmp/smoke_notify_2.json)"

# --- 8. acknowledgment: GET must not change anything, POST records it ------
ACKCODE=$("$PGBIN/psql" "$DATABASE_URL" -tAc \
  "SELECT ack_code FROM delivery WHERE trip_id IS NOT NULL AND status='sent' LIMIT 1" | tr -d ' ')
before=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT status FROM delivery WHERE ack_code='$ACKCODE'" | tr -d ' ')
curl -sS -o /dev/null "$API/api/ack/$ACKCODE"
after=$(curl -sS -o /dev/null -w '%{http_code}' "$API/api/ack/$ACKCODE")
mid=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT status FROM delivery WHERE ack_code='$ACKCODE'" | tr -d ' ')
[ "$before" = "$mid" ] && pass "GET /ack/{code} changed nothing" || fail "GET ack side effect" "$before -> $mid"
[ "$after" = "200" ] && pass "GET /ack/{code} 200" || fail "GET ack" "got $after"

code=$(curl -sS -X POST -o /tmp/smoke_ack.json -w '%{http_code}' "$API/api/ack/$ACKCODE")
acked=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT status FROM delivery WHERE ack_code='$ACKCODE'" | tr -d ' ')
[ "$code" = "200" ] && [ "$acked" = "acked" ] && pass "POST /ack recorded the confirmation" \
  || fail "POST ack" "http $code, status $acked"

# --- 9. reset returns to the official zone ---------------------------------
( cd "$WK" && PYTHONPATH=. ../../.venv/bin/python -m jagajalur_worker.cli sim reset >/tmp/smoke_reset.log 2>&1 )
grep -q "sim reset" /tmp/smoke_reset.log && pass "sim reset ran" || fail "sim reset" "$(tail -2 /tmp/smoke_reset.log)"
left=$("$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT count(*) FROM event WHERE simulated" | tr -d ' ')
[ "${left:-1}" = "0" ] && pass "no simulated event left behind" || fail "sim reset leftovers" "got $left"
curl -sS -b "$JAR" -o /tmp/smoke_board4.json "$API/api/gates/1/board"
OFFICIAL=$(dig "d['rekomendasi']['noticenumber']" < /tmp/smoke_board4.json)
[ "$OFFICIAL" != "209912121200" ] && [ -n "$OFFICIAL" ] && pass "official recommendation restored ($OFFICIAL)" \
  || fail "official zone restored" "got '$OFFICIAL'"
echo
if [ "$FAILS" -eq 0 ]; then
  echo "smoke.sh: all steps passed"
  exit 0
fi
echo "smoke.sh: $FAILS step(s) failed"
exit 1
