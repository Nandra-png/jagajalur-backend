#!/usr/bin/env bash
# Run each SQL suite on its own freshly reset database and diff against the
# reference output.
#
#   bash scripts/run-sql-tests.sh
#
# JagaJalur-test.sql sections J6 and J7 are not wrapped in BEGIN/ROLLBACK: they close
# the Semeru zone and leave a radius-8 km test zone behind. JagaTitik-test.sql run on
# that database gives different results, so each suite starts clean.
set -euo pipefail
cd "$(dirname "$0")/.."
PGBIN="${PGBIN:-/opt/homebrew/opt/postgresql@18/bin}"
export PGTZ=UTC          # the reference outputs were captured with a UTC session;
                         # timestamptz renders differently under Asia/Jakarta
# shellcheck disable=SC1091
set -a; . ./.env; set +a

norm() { sed -E 's|^psql:[^:]*:[0-9]+: ||' "$1" | sed -E 's/[[:space:]]+$//'; }

run_suite() {                       # $1 = sql file, $2 = reference file, $3 = label
  echo "== reset for $3 =="
  bash scripts/db-reset.sh --yes --no-seed >/dev/null
  echo "== run $1 =="
  "$PGBIN/psql" "$DATABASE_URL" -f "$1" > "/tmp/$3.out" 2>&1 || true
  local gagal; gagal=$(grep -c GAGAL "/tmp/$3.out" || true)
  norm "/tmp/$3.out" > "/tmp/$3.norm"
  norm "$2" > "/tmp/$3.ref"
  if diff -q "/tmp/$3.ref" "/tmp/$3.norm" >/dev/null; then
    echo "   PASS  $3: output identical to reference ($(wc -l < "/tmp/$3.ref" | tr -d ' ') lines), GAGAL=$gagal"
  else
    echo "   FAIL  $3: differs from reference (GAGAL=$gagal). Diff:"
    diff "/tmp/$3.ref" "/tmp/$3.norm" | head -30
    return 1
  fi
}

run_suite db/tests/JagaTitik-test.sql db/tests/JagaTitik-test-output.txt JagaTitik
run_suite db/tests/JagaJalur-test.sql db/tests/JagaJalur-test-output.txt JagaJalur
echo "== all SQL suites passed =="
echo "NOTE: the last suite leaves its own test rows in the database (J1 inserts a placeholder"
echo "      account). Run 'bash scripts/db-reset.sh --yes' before using the app or smoke.sh."
