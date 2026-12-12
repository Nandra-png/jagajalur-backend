#!/usr/bin/env bash
# Generate .env from .env.example with real random secrets. Refuses to overwrite.
# Usage: bash scripts/gen-env.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -f .env ]; then
  echo ".env already exists — refusing to overwrite. Delete it yourself if you really want a new one."
  exit 1
fi

rand() { openssl rand -base64 32 | tr -d '\n'; }
# 24 chars, safe for a URL: no / + = characters
dbpw=$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | cut -c1-24)

cp .env.example .env
python3 - "$dbpw" "$(rand)" "$(rand)" "$(rand)" <<'PY'
import sys, pathlib, re
dbpw, sess, penc, phmac = sys.argv[1:5]
p = pathlib.Path('.env'); s = p.read_text()

def setv(s, key, val):
    return re.sub(rf'(?m)^{key}=.*$', f'{key}={val}', s)

s = setv(s, 'DB_PASSWORD', dbpw)
s = setv(s, 'DATABASE_URL', f'postgresql://jagajalur:{dbpw}@127.0.0.1:5432/jagajalur')
s = setv(s, 'SESSION_SECRET', sess)
s = setv(s, 'PHONE_ENC_KEY', penc)
s = setv(s, 'PHONE_HMAC_KEY', phmac)
p.write_text(s)
PY
chmod 600 .env
echo ".env written (mode 600). Secrets are random and were never printed."
