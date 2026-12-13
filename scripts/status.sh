#!/usr/bin/env bash
# One-screen status: database, API, worker, data, quota, git.
#
#   bash scripts/status.sh
set -uo pipefail

cd "$(dirname "$0")/.."
. "$(dirname "$0")/_platform.sh"
export PATH="$NODE_BIN:$PATH"
[ -f .env ] && { set -a; . ./.env; set +a; }
API_PORT=${API_PORT:-4000}

ok()   { printf '  \033[32m%-9s\033[0m %s\n' "$1" "$2"; }
down() { printf '  \033[31m%-9s\033[0m %s\n' "$1" "$2"; }

echo "== PostgreSQL"
if pg_isready -h 127.0.0.1 -p 5432 -q; then
  ok UP "127.0.0.1:5432 ($(psql "$DATABASE_URL" -Atc 'select version()' | cut -d, -f1))"
else
  down DOWN "not listening. start: brew services start postgresql@18"
fi
brew services list 2>/dev/null | awk '/postgresql/ {printf "  %-9s %s %s\n", $2, $1, $3}'

echo "== API"
PID=$(lsof -nP -iTCP:"$API_PORT" -sTCP:LISTEN -t 2>/dev/null | head -1)
if [ -n "$PID" ]; then
  UPT=$(ps -o etime= -p "$PID" 2>/dev/null | tr -d ' ')
  ok UP "pid $PID on 127.0.0.1:$API_PORT, uptime ${UPT:-?}"
  printf '  %-9s %s\n' "healthz" "$(curl -s -m 3 "127.0.0.1:$API_PORT/healthz" || echo 'no answer')"
else
  down DOWN "port $API_PORT free. start: bash scripts/dev-backend.sh"
fi

echo "== worker"
if pgrep -f "jagajalur_worker.scheduler|jagajalur_worker.cli" >/dev/null; then
  ok UP "$(pgrep -f 'jagajalur_worker' | wc -l | tr -d ' ') process(es)"
else
  down OFF "no scheduler process (fixtures are loaded by db-reset.sh; the CLI runs on demand)"
fi

echo "== data"
psql "$DATABASE_URL" -P pager=off -c "
select (select count(*) from volcano)        as volcanoes,
       (select count(*) from var_report)     as reports,
       (select count(*) from reco_zone where valid_to is null) as open_zones,
       (select count(*) from trail)          as trails,
       (select count(*) from trip)           as trips,
       (select count(*) from alert)          as alerts,
       (select count(*) from delivery)       as deliveries;"
psql "$DATABASE_URL" -P pager=off -c "
select g.id as gate, g.name, v.code as volcano, v.level,
       (now() - v.fetched_at)::interval(0) as data_age, v.is_stale
  from gate g join v_volcano_status v on v.code = g.volcano_code order by g.id;"
psql "$DATABASE_URL" -P pager=off -c "
select volcano_code, noticenumber, tanggal from var_report
 where volcano_code='SMR' order by id desc limit 1;"
psql "$DATABASE_URL" -P pager=off -c "select * from v_magma_quota;"

echo "== git"
printf '  %-9s %s\n' "branch" "$(git rev-parse --abbrev-ref HEAD) @ $(git log --oneline -1)"
printf '  %-9s %s\n' "ahead" "$(git status -sb | head -1)"
