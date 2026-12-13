#!/usr/bin/env bash
# Create the dev role + database and apply the schema, without Docker.
# Usage: bash scripts/db-setup.sh [--roles]
# Requires: postgresql@16 running via brew services; .env present (scripts/gen-env.sh).
set -euo pipefail
cd "$(dirname "$0")/.."

PGBIN="${PGBIN:-/opt/homebrew/opt/postgresql@18/bin}"
[ -x "$PGBIN/psql" ] || { echo "psql not found at $PGBIN"; exit 1; }
[ -f .env ] || { echo ".env missing: run: bash scripts/gen-env.sh"; exit 1; }

# shellcheck disable=SC1091
set -a; . ./.env; set +a
: "${DB_PASSWORD:?.env has no DB_PASSWORD}"

# --- role + database (password never echoed) ---
tmp=$(mktemp)
chmod 600 "$tmp"
{
  echo "DO \$\$ BEGIN"
  echo "  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='jagajalur') THEN"
  echo "    CREATE ROLE jagajalur LOGIN;"
  echo "  END IF;"
  echo "END \$\$;"
  echo "ALTER ROLE jagajalur WITH PASSWORD '$DB_PASSWORD';"
} > "$tmp"
"$PGBIN/psql" -q -d postgres -v ON_ERROR_STOP=1 -f "$tmp"
rm -f "$tmp"

if ! "$PGBIN/psql" -q -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='jagajalur'" | grep -q 1; then
  "$PGBIN/createdb" -O jagajalur jagajalur
  echo "database jagajalur created"
else
  echo "database jagajalur already exists"
fi

APP_TZ="${APP_TIMEZONE:-Asia/Jakarta}"
"$PGBIN/psql" -q -d postgres -v ON_ERROR_STOP=1 -c "ALTER DATABASE jagajalur SET timezone TO '$APP_TZ';"

echo "== postgis extension (as superuser; the app role cannot create extensions) =="
"$PGBIN/psql" -d jagajalur -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS postgis;"
"$PGBIN/psql" -d jagajalur -tAc "SELECT postgis_full_version();"

echo "== schema =="
"$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -f db/001_jagatitik.sql
echo "001_jagatitik applied"
"$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -f db/002_jagajalur.sql
echo "002_jagajalur applied"
"$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -f db/003_worker.sql
echo "003_worker applied"
"$PGBIN/psql" "$DATABASE_URL" -q -v ON_ERROR_STOP=1 -f db/004_gate_contact.sql
echo "004_gate_contact applied"

"$PGBIN/psql" "$DATABASE_URL" -tAc \
  "SELECT (SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE') AS tables,
          (SELECT count(*) FROM information_schema.views WHERE table_schema='public') AS views,
          (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public') AS functions"
