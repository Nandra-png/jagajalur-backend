#!/usr/bin/env bash
# One-shot live check against the real MAGMA API.
#
#   bash scripts/probe-magma.sh            # volcano/list + var
#   bash scripts/probe-magma.sh ven        # one route only
#
# Uses the credentials already in .env. Makes one login (the 61-minute gate is
# respected, so a second run within the hour is refused by design) and two data
# calls, well inside the 4.500/day quota.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] || { echo ".env missing: run: bash scripts/gen-env.sh"; exit 1; }
# shellcheck disable=SC1091
set -a; . ./.env; set +a

PY="./.venv/bin/python"
[ -x "$PY" ] || { echo "venv missing: create it first (see docs/running-backend.md)"; exit 1; }

export WORKER_MODE=live
echo "== live poll: ${*:-volcano_list var} =="
# Run from the worker directory so `import jagajalur_worker` resolves; no -I, because
# isolated mode drops the script directory from sys.path.
cd services/worker
exec "../../.venv/bin/python" probe_magma.py "$@"
