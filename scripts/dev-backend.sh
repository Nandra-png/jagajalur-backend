#!/usr/bin/env bash
# Run the worker (fixtures mode) and the API together with prefixed logs.
#
#   bash scripts/dev-backend.sh
#
# Ctrl+C stops both.
set -uo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] || { echo ".env missing: run: bash scripts/gen-env.sh"; exit 1; }
# shellcheck disable=SC1091
set -a; . ./.env; set +a

NODE_BIN="${NODE_BIN:-/opt/homebrew/opt/node@24/bin}"
export PATH="$NODE_BIN:$PATH"
PY="./.venv/bin/python"
[ -x "$PY" ] || { echo "venv missing: .venv"; exit 1; }

WORKER_MODE="${WORKER_MODE:-fixtures}"
export WORKER_MODE
# The worker runs from services/worker, so a relative FIXTURES_DIR from .env
# (fixtures/magma) would point to services/worker/fixtures/magma, which does not exist,
# and the scheduler would exit at once. Resolve it against the repo root.
FIXTURES_DIR="${FIXTURES_DIR:-fixtures/magma}"
case "$FIXTURES_DIR" in /*) ;; *) FIXTURES_DIR="$PWD/$FIXTURES_DIR" ;; esac
export FIXTURES_DIR

pids=()
cleanup() {
  echo
  echo "[dev] stopping…"
  for pid in "${pids[@]:-}"; do
    [ -n "${pid:-}" ] && kill "$pid" 2>/dev/null || true
  done
  wait 2>/dev/null || true
  echo "[dev] stopped"
}
trap cleanup INT TERM EXIT

( cd services/worker && PYTHONPATH=. "../../$PY" -m jagajalur_worker.scheduler 2>&1 | sed -u 's/^/[worker] /' ) &
pids+=($!)

( cd services/api && npx tsx src/server.ts 2>&1 | sed -u 's/^/[api   ] /' ) &
pids+=($!)

echo "[dev] worker mode: $WORKER_MODE · api on http://${API_HOST:-127.0.0.1}:${API_PORT:-4000}"
echo "[dev] press Ctrl+C to stop both"
wait
