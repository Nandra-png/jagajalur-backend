#!/usr/bin/env bash
# Prove the secret scanner actually blocks a commit. Runs on a throwaway branch and
# deletes everything afterwards. The fake token is generated at runtime so this file
# never contains a string that gitleaks would flag.
#
#   bash scripts/proof-gitleaks.sh
set -uo pipefail
cd "$(dirname "$0")/.."

BRANCH="tmp-gitleaks-proof-$$"
FILE="tmp_secret_proof_$$.txt"
START=$(git rev-parse --abbrev-ref HEAD)

cleanup() {
  git checkout -- . 2>/dev/null || true
  git reset -q HEAD "$FILE" 2>/dev/null || true
  rm -f "$FILE"
  git checkout -q "$START" 2>/dev/null || true
  git branch -D "$BRANCH" >/dev/null 2>&1 || true
}
trap cleanup EXIT

git checkout -q -b "$BRANCH" || { echo "FAIL could not create the test branch"; exit 1; }

# looks like a GitHub personal access token, generated fresh
printf 'token = ghp_%s\n' "$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 36)" > "$FILE"
git add "$FILE"

if git commit -q -m "chore: proof that gitleaks blocks a secret" >/tmp/gitleaks_proof.log 2>&1; then
  echo "FAIL gitleaks did NOT block the commit — the hook is not working"
  exit 1
fi

if grep -qi "gitleaks" /tmp/gitleaks_proof.log; then
  echo "PASS gitleaks refused the commit (hook fired)"
  echo "     $(grep -m1 -i 'leaks\|detect' /tmp/gitleaks_proof.log | cut -c1-100)"
  exit 0
fi

echo "FAIL the commit was blocked, but not by gitleaks:"
tail -5 /tmp/gitleaks_proof.log
exit 1
