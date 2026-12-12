#!/usr/bin/env bash
# login and show response headers (cookie value masked)
set -uo pipefail
cd "$(dirname "$0")/.."
PW=$(awk -F' : ' '/uji-gerbang@contoh.test/{print $2}' "$HOME/jagajalur-private/demo-credentials.txt")
BODY=$(printf '{"email":"uji-gerbang@contoh.test","password":"%s"}' "$PW")
curl -sS -D /tmp/probe.headers -o /tmp/probe.body \
  -H 'content-type: application/json' -d "$BODY" http://127.0.0.1:4000/api/auth/login
echo "== response headers (cookie sealed) =="
sed -E 's/(set-cookie: jj_session=)[^;]+/\1<sealed>/I' /tmp/probe.headers
echo "== body =="
cat /tmp/probe.body
echo
echo "== api log tail =="
tail -c 1200 "$LOG" 2>/dev/null || true
