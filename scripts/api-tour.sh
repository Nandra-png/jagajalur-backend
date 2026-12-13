#!/usr/bin/env bash
# Walk every HTTP route once and keep the full response bodies.
#
#   bash scripts/api-tour.sh            # needs the API running (127.0.0.1:4000)
#
# Bodies land in /tmp/jagajalur-tour/*.json. The script logs in once, so the login
# limiter (5 per 15 minutes) is not a concern unless it is run repeatedly.
set -uo pipefail

cd "$(dirname "$0")/.."
BASE=${BASE:-http://127.0.0.1:4000}
. "$(dirname "$0")/_platform.sh"
OUT=${OUT:-/tmp/jagajalur-tour}
CRED=${CRED:-$HOME/jagajalur-private/demo-credentials.txt}
JAR=$(mktemp -t jagajalur-tour)
mkdir -p "$OUT"

set -a; . ./.env; set +a

note() { printf '\n\033[1m%s\033[0m\n' "$*"; }
psqlq() { psql "$DATABASE_URL" -Atc "$1"; }

# hit <name> <METHOD> <path> [body] [content-type]
hit() {
  local name=$1 method=$2 path=$3 body=${4-} ctype=${5:-application/json} code
  local args=(-sS -o "$OUT/$name.json" -D "$OUT/$name.headers" -w '%{http_code}'
              -b "$JAR" -c "$JAR" -X "$method" "$BASE$path")
  [ -n "$body" ] && args+=(-H "content-type: $ctype" --data-binary "$body")
  code=$(curl "${args[@]}")
  printf '%-5s %-32s -> %s  %s\n' "$method" "$path" "$code" \
    "$(jq -c 'if type == "object" then (keys | join(",")) else type end' "$OUT/$name.json" 2>/dev/null | cut -c1-96)"
}

note "0. healthz (public, no session)"
hit healthz GET /healthz

note "1. auth"
read -r EMAIL PW <<<"$(awk '/@contoh.test/ && /gerbang/ {gsub(/[[:space:]]+/," "); print $1, $3}' "$CRED")"
if [ -z "${EMAIL:-}" ]; then echo "no demo credentials in $CRED"; exit 1; fi
hit login POST /api/auth/login "$(jq -nc --arg e "$EMAIL" --arg p "$PW" '{email:$e,password:$p}')"

note "2. board (gate 1 = Semeru)"
hit board GET /api/gates/1/board
ZONE=$(jq -r '.zona.id // empty' "$OUT/board.json")
LEVEL=$(jq -r '.gate.level // empty' "$OUT/board.json")
POI=$(psqlq "SELECT id FROM trail_poi WHERE trail_id=(SELECT max(id) FROM trail WHERE gate_id=1) ORDER BY km DESC LIMIT 1")
echo "   zone_id=$ZONE level=$LEVEL poi=$POI"
jq -c '{gate: .gate.level, stale: .gate.is_stale, perlu_diperiksa, potongan: .potongan[0]}' "$OUT/board.json"

note "3. trails (gate 3 = Marapi, body is raw GPX)"
GPX='<?xml version="1.0"?><gpx version="1.1" creator="tour" xmlns="http://www.topografix.com/GPX/1/1">
<trk><name>tour</name><trkseg>
<trkpt lat="-0.3810" lon="100.4740"><ele>1300</ele></trkpt>
<trkpt lat="-0.3700" lon="100.4500"><ele>1900</ele></trkpt>
<trkpt lat="-0.3600" lon="100.4400"><ele>2500</ele></trkpt>
</trkseg></trk>
<wpt lat="-0.3750" lon="100.4600"><name>Pos 1</name></wpt>
<wpt lat="-0.3650" lon="100.4450"><name>Pos 2</name></wpt>
</gpx>'
hit trails POST /api/gates/3/trails "$GPX" application/gpx+xml

note "4. checks (decision: buka_sampai km of the highest POI)"
hit checks POST /api/gates/1/checks \
  "$(jq -nc --argjson z "${ZONE:-0}" --argjson l "${LEVEL:-1}" --argjson p "${POI:-0}" \
     '{zone_id:$z, level_seen:$l, decision:"buka_sampai", open_until_poi_id:$p, note:"tour"}')"

note "5. trips + card"
TODAY=$(date +%F); TOM=$(date_shift_days 1 +%F)
hit trips POST /api/gates/1/trips \
  "$(jq -nc --arg ref "TOUR-$(date +%s)" --arg a "$TODAY" --arg b "$TOM" \
     '{booking_ref:$ref, group_size:4, start_date:$a, end_date:$b, leader_phone:"+6281234567890", consent:true}')"
TRIP=$(jq -r '.trip.id // .trip_id // empty' "$OUT/trips.json")
CARD=$(jq -r '.card.code // empty' "$OUT/trips.json")
echo "   trip=$TRIP card=$CARD"

note "6. trip status"
[ -n "$TRIP" ] && hit trip-status POST "/api/trips/$TRIP/status" '{"status":"naik"}'

note "7. card (public)"
[ -n "$CARD" ] && hit card GET "/api/cards/$CARD"

note "8. ops + impact"
hit ops GET /api/ops/health
hit impact GET /api/impact

note "9. alert -> deliveries -> ack"
if [ "$(psqlq "SELECT count(*) FROM alert")" = "0" ]; then
  echo "   no alert yet, creating one with the worker simulation"
  (cd services/worker && DEMO_MODE=1 ../../.venv/bin/python -m jagajalur_worker.cli sim reco SMR --radius-km 8 >/dev/null 2>&1) \
    || echo "   sim failed (DEMO_MODE?)"
fi
ALERT=$(psqlq "SELECT id FROM alert ORDER BY id DESC LIMIT 1")
hit notify POST /api/gates/1/notify-trips "$(jq -nc --argjson a "${ALERT:-0}" '{alert_id:$a}')"
(cd services/worker && ../../.venv/bin/python -m jagajalur_worker.notify >/dev/null 2>&1) || true
CODE=$(psqlq "SELECT ack_code FROM delivery WHERE status='sent' ORDER BY id DESC LIMIT 1")
echo "   alert=$ALERT ack_code=$CODE"
[ -n "$CODE" ] && hit ack-get GET "/api/ack/$CODE"
[ -n "$CODE" ] && hit ack-post POST "/api/ack/$CODE"
[ -n "$ALERT" ] && hit alert-ack POST "/api/alerts/$ALERT/ack"

note "10. logout"
hit logout POST /api/auth/logout

if [ "$(psqlq "SELECT count(*) FROM var_report WHERE noticenumber LIKE '2099%'")" != "0" ]; then
  echo "   restoring the official recommendation"
  (cd services/worker && DEMO_MODE=1 ../../.venv/bin/python -m jagajalur_worker.cli sim reset >/dev/null 2>&1) || true
fi

rm -f "$JAR"
printf '\nfull bodies: %s\n' "$OUT"
