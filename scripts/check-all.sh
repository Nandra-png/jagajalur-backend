#!/usr/bin/env bash
# The whole gate: SQL suites, worker pytest, API typecheck+tests, secret scan,
# dependency audit, listener check. Every step prints PASS/FAIL; exit != 0 on any FAIL.
#
#   bash scripts/check-all.sh            (expects a fresh DB: scripts/db-reset.sh --yes)
set -uo pipefail
cd "$(dirname "$0")/.."

PGBIN="${PGBIN:-/opt/homebrew/opt/postgresql@18/bin}"
NODE_BIN="${NODE_BIN:-/opt/homebrew/opt/node@24/bin}"
export PATH="$NODE_BIN:$PATH"
# shellcheck disable=SC1091
set -a; . ./.env; set +a

PY="./.venv/bin/python"
FAILS=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s — %s\n' "$1" "$2"; FAILS=$((FAILS+1)); }
step() { printf '\n== %s\n' "$1"; }

step "1. SQL test suites (each on a freshly reset database)"
if bash scripts/run-sql-tests.sh > /tmp/check_sql.log 2>&1; then
  pass "SQL suites identical to reference"
else
  fail "SQL suites" "$(tail -5 /tmp/check_sql.log)"
fi
# The suites deliberately run on a clean database and leave their own test rows behind
# (JagaJalur-test.sql J1 inserts a placeholder account with the hash "$argon2id$UJI").
# Restore the development/demo state so the checkout is usable right after a check run.
step "1b. restore dev database (schema + fixtures + seed)"
if bash scripts/db-reset.sh --yes > /tmp/check_reset.log 2>&1; then
  pass "dev database restored: $(tail -1 /tmp/check_reset.log)"
else
  fail "db reset" "$(tail -5 /tmp/check_reset.log)"
fi

step "2. worker pytest (no network)"
if ( cd services/worker && "../../$PY" -m pytest -q > /tmp/check_pytest.log 2>&1 ); then
  pass "pytest $(grep -cE 'passed' /tmp/check_pytest.log) line(s): $(tail -1 /tmp/check_pytest.log)"
else
  fail "pytest" "$(tail -5 /tmp/check_pytest.log)"
fi

step "3. API typecheck"
if ( cd services/api && npx tsc -p tsconfig.json --noEmit > /tmp/check_tsc.log 2>&1 ); then
  pass "tsc --noEmit clean"
else
  fail "tsc" "$(tail -5 /tmp/check_tsc.log)"
fi

step "4. secret scan (working tree + full history)"
if command -v gitleaks >/dev/null; then
  if gitleaks detect --source . --no-banner --redact > /tmp/check_gitleaks.log 2>&1; then
    pass "gitleaks working tree: 0 findings"
  else
    fail "gitleaks tree" "$(tail -5 /tmp/check_gitleaks.log)"
  fi
  if gitleaks detect --source . --log-opts=--all --no-banner --redact > /tmp/check_gitleaks_hist.log 2>&1; then
    pass "gitleaks history: 0 findings"
  else
    fail "gitleaks history" "$(tail -5 /tmp/check_gitleaks_hist.log)"
  fi
else
  fail "gitleaks" "not installed"
fi

step "5. .env never tracked"
if git ls-files --error-unmatch .env >/dev/null 2>&1; then
  fail ".env tracked" "remove it from git"
else
  pass ".env is untracked and ignored"
fi

step "6. dependency audit"
if ( cd services/api && npm audit --audit-level=high > /tmp/check_npm.log 2>&1 ); then
  pass "npm audit (high) clean"
else
  fail "npm audit" "$(tail -5 /tmp/check_npm.log)"
fi
if "$PY" -m pip_audit -q > /tmp/check_pip.log 2>&1 || "$PY" -m pip_audit > /tmp/check_pip.log 2>&1; then
  pass "pip-audit clean"
else
  fail "pip-audit" "$(tail -5 /tmp/check_pip.log)"
fi

step "7. listeners bound to localhost only"
if lsof -nP -iTCP:5432 -sTCP:LISTEN 2>/dev/null | grep -E 'TCP' | grep -Evq '127\.0\.0\.1|\[::1\]|\[::ffff:127'; then
  fail "postgres listener" "$(lsof -nP -iTCP:5432 -sTCP:LISTEN | grep -E 'TCP' | tail -2)"
else
  pass "postgres listens on loopback only"
fi
if lsof -nP -iTCP:4000 -sTCP:LISTEN 2>/dev/null | grep -E 'TCP' | grep -Evq '127\.0\.0\.1|\[::1\]'; then
  fail "api listener" "API is bound to a non-loopback address"
else
  pass "api listens on loopback only (or is not running)"
fi

echo
if [ "$FAILS" -eq 0 ]; then
  echo "check-all: every step passed"
  exit 0
fi
echo "check-all: $FAILS step(s) failed"
exit 1
