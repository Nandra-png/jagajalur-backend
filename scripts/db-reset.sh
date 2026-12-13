#!/usr/bin/env bash
# Reset the dev database from scratch, without Docker.
#
#   bash scripts/db-reset.sh --yes [--no-seed] [--seed-only]
#
# Order matters and is enforced here:
#   1. drop + recreate database          (needs --yes; destructive)
#   2. postgis extension                 (as superuser: the app role cannot)
#   3. db/001_jagatitik.sql              core schema
#   4. db/002_jagajalur.sql              gate extension
#   5. db/003_worker.sql                 worker tables + jt_mark_level_fresh
#   5b. db/004_gate_contact.sql          gate emergency contact + short name
#   6. fixtures ingest                   volcano data must exist before the seed
#   7. db/seed/010_seed.sql              gate.volcano_code REFERENCES volcano(code)
#
# The seed runs last: gate.volcano_code is a foreign key to volcano(code) and
# gate_check.zone_id references reco_zone(id).
set -euo pipefail
cd "$(dirname "$0")/.."

. "$(dirname "$0")/_platform.sh"
FIXTURES="${FIXTURES_DIR:-fixtures/magma}"
DO_SEED=1
[ "${1:-}" = "--yes" ] || { echo "refusing to drop the database without --yes"; exit 2; }
for a in "$@"; do [ "$a" = "--no-seed" ] && DO_SEED=0; done

[ -f .env ] || { echo ".env missing: run: bash scripts/gen-env.sh"; exit 1; }
# shellcheck disable=SC1091
set -a; . ./.env; set +a
: "${DATABASE_URL:?.env has no DATABASE_URL}"

PY="./.venv/bin/python"
[ -x "$PY" ] || { echo "venv missing: create it: $PYTHON_BIN -m venv .venv && .venv/bin/pip install -r services/worker/requirements-dev.txt"; exit 1; }

if ! "$PGBIN/psql" -q -d postgres -tAc "SELECT 1 FROM pg_roles WHERE rolname='jagajalur'" | grep -q 1; then
  echo "role jagajalur does not exist yet: run 'bash scripts/db-setup.sh' once first"; exit 1
fi

echo "== 1. drop + recreate =="
"$PGBIN/dropdb" --force --if-exists jagajalur
"$PGBIN/createdb" -O jagajalur jagajalur
# One day boundary for every session (API, worker, psql). current_date decides which
# groups are active today and when a decision expires; without this the API (UTC) and
# the worker (server zone) disagreed between 00:00 and 07:00 WIB.
APP_TZ="${APP_TIMEZONE:-Asia/Jakarta}"
"$PGBIN/psql" -q -d postgres -v ON_ERROR_STOP=1 -c "ALTER DATABASE jagajalur SET timezone TO '$APP_TZ';"

echo "== 2. postgis extension =="
"$PGBIN/psql" -q -d jagajalur -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS postgis;"
"$PGBIN/psql" -d jagajalur -tAc "SELECT split_part(postgis_full_version(), ' ', 1) || ' on PG ' || current_setting('server_version');"

echo "== 3-5. schema =="
for f in db/001_jagatitik.sql db/002_jagajalur.sql db/003_worker.sql db/004_gate_contact.sql; do
  "$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -f "$f"
  echo "   applied $f"
done

echo "== 6. fixtures ingest (WORKER_MODE=fixtures, no network) =="
"$PY" -I services/worker/ingest_fixtures.py "$FIXTURES" "$DATABASE_URL"

if [ "$DO_SEED" = "1" ] && [ -f db/seed/010_seed.sql ]; then
  echo "== 7. seed =="
  "$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -f db/seed/010_seed.sql
  "$PGBIN/psql" "$DATABASE_URL" -tAc "SELECT count(*) || ' gates, ' || (SELECT count(*) FROM trail) || ' trails' FROM gate"
fi

echo "== done =="
"$PGBIN/psql" "$DATABASE_URL" -tAc \
  "SELECT (SELECT count(*) FROM volcano) || ' volcanoes, ' || (SELECT count(*) FROM reco_zone_part) || ' zone parts, ' || (SELECT count(*) FROM event) || ' events'"
