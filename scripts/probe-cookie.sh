#!/usr/bin/env bash
# Two-request cookie test: login with -c, then board with -b.
set -uo pipefail
cd "$(dirname "$0")/.."
JAR=$(mktemp)
PW=$(awk -F' : ' '/uji-gerbang@contoh.test/{print $2}' "$HOME/jagajalur-private/demo-credentials.txt")
BODY=$(printf '{"email":"uji-gerbang@contoh.test","password":"%s"}' "$PW")
echo "== login =="
curl -sS -c "$JAR" -o /dev/null -w 'status=%{http_code}\n' -H 'content-type: application/json' -d "$BODY" \
  http://127.0.0.1:4000/api/auth/login
echo "== cookie jar (names only) =="
awk 'BEGIN{FS="\t"} /^#/ {next} NF>0 {print $6, "len=" length($7)}' "$JAR"
echo "== board with jar =="
curl -sS -b "$JAR" -o /tmp/two.board -w 'status=%{http_code}\n' http://127.0.0.1:4000/api/gates/1/board
head -c 300 /tmp/two.board; echo
rm -f "$JAR"
