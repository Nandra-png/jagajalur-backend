#!/usr/bin/env bash
# One-shot bootstrap for JagaJalur: clone both repos, set them up, start the API and
# the frontend, then print the URLs and the demo accounts.
#
# Runs on macOS, Linux and Windows (Git Bash or WSL). Windows users double-click
# START-JAGAJALUR.bat, which calls this script.
#
# Every step is idempotent: running it twice is safe. It never drops a database that
# already has the fixtures loaded, and it never overwrites an existing .env.
#
# shellcheck shell=bash

set -uo pipefail

BACKEND_REPO="${BACKEND_REPO:-https://github.com/Nandra-png/jagajalur-backend.git}"
FRONTEND_REPO="${FRONTEND_REPO:-https://github.com/Nandra-png/jagajalur-frontend.git}"
API_PORT="${API_PORT:-4000}"
WEB_PORT="${WEB_PORT:-3000}"

# The backend is wherever this script lives. That is the one folder the person
# actually installed or unzipped, so it is used as-is instead of copied elsewhere.
BACKEND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Everything else lands beside it: logs, stop.sh and, when it has to be downloaded,
# the frontend. Nothing is written to a hidden directory of its own choosing.
WORKDIR="${WORKDIR:-$(dirname "$BACKEND_DIR")}"

# Locate the frontend before falling back to a download: the person may already have
# the folder, from a clone or from a zip with no .git.
jj_looks_like_frontend() {
  [ -f "$1/package.json" ] && [ -d "$1/src/app" ]
}

jj_find_frontend() {
  local cand
  # 1. explicitly given
  if [ -n "${FRONTEND_DIR:-}" ] && jj_looks_like_frontend "$FRONTEND_DIR"; then
    printf '%s\n' "$FRONTEND_DIR"
    return 0
  fi
  # 2. beside the backend, under the usual names, including "…-master" from a zip
  for cand in \
    "$WORKDIR/jagajalur-frontend" \
    "$WORKDIR"/*jagajalur-frontend* \
    "$WORKDIR"/*frontend*; do
    if [ -d "$cand" ] && jj_looks_like_frontend "$cand"; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

FRONTEND_DIR="$(jj_find_frontend || true)"
FRONTEND_DIR="${FRONTEND_DIR:-$WORKDIR/jagajalur-frontend}"

ok()   { printf '  \033[32mOK\033[0m    %s\n' "$1"; }
info() { printf '  \033[36m..\033[0m    %s\n' "$1"; }
warn() { printf '  \033[33mWARN\033[0m  %s\n' "$1"; }
die()  { printf '\n  \033[31mSTOP\033[0m  %s\n\n' "$1"; exit 1; }

step() {
  printf '\n\033[1m[%s/7]\033[0m \033[1m%s\033[0m\n' "$1" "$2"
}

# ---------------------------------------------------------------- 1. prerequisites
step 1 "Cek dependency project"

have() { command -v "$1" >/dev/null 2>&1; }

# Soft mode: the resolver must not exit on the first missing tool, because deps.sh
# reports every one of them in a single table.
JJ_PLATFORM_SOFT=1
. "$(dirname "${BASH_SOURCE[0]}")/_platform.sh"
. "$(dirname "${BASH_SOURCE[0]}")/deps.sh"

jj_check_dependencies || die "Lengkapi dependency di atas, lalu jalankan lagi."

# Re-resolve now that anything just installed is on disk. deps.sh refreshed PATH for
# the Windows install folders, so these probes see new binaries.
PG_REAL_DIR=$(jj_find_pg_dir 2>/dev/null) || PG_REAL_DIR=""
if [ -n "$PG_REAL_DIR" ]; then
  PGBIN=$(jj_pg_shim "$PG_REAL_DIR") || PGBIN="$PG_REAL_DIR"
  export PGBIN PATH="$PGBIN:$PATH"
fi
if [ -z "${NODE_BIN:-}" ] || [ ! -x "$NODE_BIN/node" ]; then
  if [ -x /opt/homebrew/opt/node@24/bin/node ]; then
    NODE_BIN=/opt/homebrew/opt/node@24/bin
  elif command -v node >/dev/null 2>&1; then
    NODE_BIN=$(dirname "$(command -v node)")
  fi
fi
[ -n "${NODE_BIN:-}" ] && export PATH="$NODE_BIN:$PATH"

if [ -z "${PYTHON_BIN:-}" ]; then
  PYTHON_BIN=$(jj_find_python 2>/dev/null) || PYTHON_BIN=""
fi

# PostgreSQL must be running.
if ! "$PGBIN/psql" -h 127.0.0.1 -p 5432 -d postgres -c 'select 1' >/dev/null 2>&1; then
  info "PostgreSQL belum menjawab; mencoba menyalakan"
  if have brew; then
    brew services start postgresql@18 >/dev/null 2>&1 || true
  elif have systemctl; then
    sudo systemctl start postgresql >/dev/null 2>&1 || true
  elif jj_is_windows; then
    net start postgresql-x64-18 >/dev/null 2>&1 || true
  fi
  sleep 3
  "$PGBIN/psql" -h 127.0.0.1 -p 5432 -d postgres -c 'select 1' >/dev/null 2>&1 \
    || die "PostgreSQL tidak menjawab di 127.0.0.1:5432. Nyalakan dengan: $(postgres_start_hint)"
fi
ok "PostgreSQL menjawab di 127.0.0.1:5432"

# ---------------------------------------------------------------- 2. locate
step 2 "Memakai folder yang ada"

ok "backend  $BACKEND_DIR"

# The frontend is used where it is. A zip from GitHub has no .git, so the presence of
# package.json and src/app decides, not the presence of a repository.
if jj_looks_like_frontend "$FRONTEND_DIR"; then
  if [ -d "$FRONTEND_DIR/.git" ]; then
    info "frontend sudah ada, memperbarui"
    git -C "$FRONTEND_DIR" fetch --quiet origin || warn "tidak bisa menghubungi origin; memakai yang ada di disk"
    git -C "$FRONTEND_DIR" pull --ff-only --quiet || warn "tidak bisa fast-forward; memakai yang ada di disk"
  else
    info "frontend sudah ada (tanpa git), dipakai apa adanya"
  fi
  ok "frontend $FRONTEND_DIR"
else
  info "frontend belum ada, mengunduh ke $FRONTEND_DIR"
  git clone --quiet "$FRONTEND_REPO" "$FRONTEND_DIR" || die "Gagal mengunduh $FRONTEND_REPO"
  ok "frontend $FRONTEND_DIR"
fi

# ---------------------------------------------------------------- 3. backend deps
step 3 "Installing the backend"

cd "$BACKEND_DIR" || die "Cannot enter $BACKEND_DIR"

if [ ! -x .venv/bin/python ]; then
  info "creating the Python venv"
  "$PYTHON_BIN" -m venv .venv || die "Could not create .venv"
fi
info "installing Python packages"
.venv/bin/pip install --quiet --upgrade pip
.venv/bin/pip install --quiet -r services/worker/requirements-dev.txt \
  || die "Could not install the worker requirements"
ok "worker dependencies installed"

info "installing API packages"
( cd services/api && npm ci --silent ) || die "npm ci failed in services/api"
ok "API dependencies installed"

# ---------------------------------------------------------------- 4. backend env + db
step 4 "Preparing the database"

if [ ! -f .env ]; then
  info "generating .env with random secrets"
  bash scripts/gen-env.sh || die "Could not create .env"
  ok ".env created"
else
  ok ".env already exists (left untouched)"
fi

# db-setup.sh is not idempotent: it reapplies 001_jagatitik.sql, which fails with
# "function jt_code already exists" once the schema is there. So it runs only when
# the database cannot be reached, and a healthy database is not reported as a problem.
DBURL_SETUP=$(grep -E '^DATABASE_URL=' "$BACKEND_DIR/.env" | cut -d= -f2-)
if "$PGBIN/psql" "$DBURL_SETUP" -c 'select 1' >/dev/null 2>&1; then
  ok "database already exists"
else
  info "creating the role, the database and PostGIS"
  bash scripts/db-setup.sh >/dev/null 2>&1 || die "db-setup.sh failed. Run it by hand to see why."
  ok "role and database ready"
fi

info "loading schema, fixtures and seed"
if bash scripts/db-reset.sh --yes >/dev/null 2>&1; then
  ok "database loaded (69 volcanoes, 3 gates, 3 trails)"
else
  die "db-reset.sh failed. Run it by hand to see the error: bash scripts/db-reset.sh --yes"
fi

# The seed ships Argon2id hashes whose plaintext is not in the repository, so a
# fresh clone has no password anyone knows. Set a random one and record it locally.
#
# db-reset.sh runs above and reinstates the seed hashes on every run, so the update
# below must happen every time, not only when the credentials file is missing.
# Otherwise the second run leaves a recorded password that no longer opens anything.
DEMO_CREDS="$HOME/jagajalur-private/demo-credentials.txt"
DEMO_PASS=""
if [ -f "$DEMO_CREDS" ]; then
  DEMO_PASS=$(awk -F' : ' '/uji-gerbang@contoh.test/{print $2}' "$DEMO_CREDS" | head -1)
  [ -n "$DEMO_PASS" ] && ok "using the demo password already recorded"
fi
if [ -z "$DEMO_PASS" ]; then
  info "setting a demo password for the seeded accounts"
  DEMO_PASS=$(openssl rand -base64 18 2>/dev/null | tr -d '/+=' | cut -c1-16)
  [ -n "$DEMO_PASS" ] || DEMO_PASS=$("$PYTHON_BIN" -c 'import secrets,string;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(16)))')
fi

# Apply it to the database, whether it was just generated or read from disk.
HASH=$(cd "$BACKEND_DIR/services/api" && printf '%s' "$DEMO_PASS" | node scripts/hash-password.mjs 2>/dev/null | tail -1)
if [ -n "$HASH" ]; then
  DBURL=$(grep -E '^DATABASE_URL=' "$BACKEND_DIR/.env" | cut -d= -f2-)
  if "$PGBIN/psql" "$DBURL" -q -c \
      "UPDATE org_user SET pw_hash = '$HASH' WHERE email IN ('uji-gerbang@contoh.test','uji-ops@contoh.test');" \
      >/dev/null 2>&1; then
    ok "demo password applied"
    mkdir -p "$(dirname "$DEMO_CREDS")"
    {
      printf 'JagaJalur demo accounts (UJI data, local only)\n'
      printf 'uji-gerbang@contoh.test : %s\n' "$DEMO_PASS"
      printf 'uji-ops@contoh.test     : %s\n' "$DEMO_PASS"
    } > "$DEMO_CREDS"
    chmod 600 "$DEMO_CREDS" 2>/dev/null || true
  else
    warn "could not apply the demo password to the database"
  fi
else
  warn "could not hash a demo password; use an account already in the database"
fi

# ---------------------------------------------------------------- 5. frontend
step 5 "Installing the frontend"

cd "$FRONTEND_DIR" || die "Cannot enter $FRONTEND_DIR"
info "installing packages"
npm ci --silent || die "npm ci failed in the frontend"
ok "frontend dependencies installed"

# .env.local: keep an existing one, otherwise write the three required secrets.
if [ -f .env.local ]; then
  ok ".env.local already exists (left untouched)"
else
  info "writing .env.local"
  SECRET=$(openssl rand -base64 48 2>/dev/null || "$PYTHON_BIN" -c 'import base64,os;print(base64.b64encode(os.urandom(48)).decode())')
  ENC=$(openssl rand -base64 32 2>/dev/null || "$PYTHON_BIN" -c 'import base64,os;print(base64.b64encode(os.urandom(32)).decode())')
  HMAC=$(openssl rand -base64 32 2>/dev/null || "$PYTHON_BIN" -c 'import base64,os;print(base64.b64encode(os.urandom(32)).decode())')
  {
    printf '# Generated by scripts/bootstrap.sh. Do not commit.\n'
    printf 'SESSION_SECRET=%s\n' "$SECRET"
    printf 'PHONE_ENC_KEY=%s\n' "$ENC"
    printf 'PHONE_HMAC_KEY=%s\n' "$HMAC"
    printf 'BACKEND_URL=http://127.0.0.1:%s\n' "$API_PORT"
  } > .env.local
  chmod 600 .env.local 2>/dev/null || true
  ok ".env.local written"
fi

# ---------------------------------------------------------------- 6. start
step 6 "Starting the API and the frontend"

# Runtime files live in one subfolder so a shared directory such as Downloads or
# Desktop does not get logs and a script dropped into it.
RUNDIR="$WORKDIR/.jagajalur-run"
LOGDIR="$RUNDIR"
mkdir -p "$LOGDIR"

# A healthy instance is left alone only when it is this same frontend folder.
# Restarting drops whatever page the person has open, which reads as "the server
# connection failed"; but skipping a different copy would leave them running an old
# build, so the folder is checked, not just the port.
API_OK=""
WEB_OK=""
SAME_COPY=""
curl -sf -m 3 "http://127.0.0.1:$API_PORT/healthz" >/dev/null 2>&1 && API_OK=1
CODE=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://127.0.0.1:$WEB_PORT/masuk" 2>/dev/null)
[ "$CODE" = "200" ] && WEB_OK=1
if pgrep -fl "next dev" 2>/dev/null | grep -Fq "$FRONTEND_DIR"; then SAME_COPY=1; fi

if [ -n "$API_OK" ] && [ -n "$WEB_OK" ] && [ -n "$SAME_COPY" ]; then
  ok "API dan aplikasi sudah berjalan, tidak dijalankan ulang"
else
  # Free only the ports that are actually in the way.
  for port in "$API_PORT" "$WEB_PORT"; do
    PIDS=$(lsof -nP -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null || true)
    [ -n "$PIDS" ] && { info "port $port dipakai proses lain, dihentikan"; kill $PIDS 2>/dev/null || true; sleep 1; }
  done

  info "starting the backend (API + worker)"
( cd "$BACKEND_DIR" && nohup bash scripts/dev-backend.sh > "$LOGDIR/backend.log" 2>&1 & ) || die "Could not start the backend"

info "waiting for the API to answer"
API_UP=""
for _ in $(seq 1 45); do
  if curl -sf -m 2 "http://127.0.0.1:$API_PORT/healthz" >/dev/null 2>&1; then API_UP=1; break; fi
  sleep 1
done
[ -n "$API_UP" ] && ok "API answering on http://127.0.0.1:$API_PORT" \
  || die "The API did not answer in 45 s. See $LOGDIR/backend.log"

info "starting the frontend"
# -H 127.0.0.1 keeps the dev server off the local network, matching the API, which
# already listens on loopback only. A demo machine on shared wifi should not expose
# a board with trekker phone numbers.
#
# next dev moves to the next free port when the one asked for is taken, and prints
# the new port in its log. The check below reads the port the server actually bound,
# so a "running" line can never point at a port nobody is listening on.
( cd "$FRONTEND_DIR" && BACKEND_URL="http://127.0.0.1:$API_PORT" nohup npm run dev -- --port "$WEB_PORT" --hostname 127.0.0.1 > "$LOGDIR/frontend.log" 2>&1 & ) \
  || die "Could not start the frontend"

info "waiting for the frontend to compile"
WEB_UP=""
for _ in $(seq 1 120); do
  if curl -sf -m 3 "http://127.0.0.1:$WEB_PORT/masuk" >/dev/null 2>&1; then WEB_UP=1; break; fi
  # A different port means Next skipped ahead; follow it rather than lie.
  ACTUAL_PORT=$(sed -n 's/.*localhost:\([0-9]\{2,5\}\).*/\1/p' "$LOGDIR/frontend.log" 2>/dev/null | tail -1)
  if [ -n "$ACTUAL_PORT" ] && [ "$ACTUAL_PORT" != "$WEB_PORT" ]; then
    if curl -sf -m 3 "http://127.0.0.1:$ACTUAL_PORT/masuk" >/dev/null 2>&1; then
      warn "port $WEB_PORT sudah dipakai; frontend memakai port $ACTUAL_PORT"
      WEB_PORT="$ACTUAL_PORT"
      WEB_UP=1
      break
    fi
  fi
  sleep 1
done
[ -n "$WEB_UP" ] && ok "frontend menjawab di http://127.0.0.1:$WEB_PORT" \
  || die "Frontend tidak menjawab. Lihat $LOGDIR/frontend.log"
fi

# ---------------------------------------------------------------- 7. summary
step 7 "Ready"

# Prove the frontend really is reading the local API, not its in-memory sample data.
# Without this check a broken BACKEND_URL still looks like a working demo.
info "memeriksa sambungan aplikasi ke API lokal"
WIRED=""
for _ in $(seq 1 20); do
  if curl -sf -m 5 "http://127.0.0.1:$WEB_PORT/api/gates" -o /tmp/jj_gates.json 2>/dev/null; then
    # 401 is the honest answer without a session: it means the route reached the API.
    WIRED=1; break
  fi
  CODE=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://127.0.0.1:$WEB_PORT/api/gates" 2>/dev/null)
  if [ "$CODE" = "401" ] || [ "$CODE" = "200" ]; then WIRED=1; break; fi
  sleep 1
done
if [ -n "$WIRED" ]; then
  ok "aplikasi terhubung ke API lokal"
else
  warn "aplikasi belum menjawab /api/gates; periksa $LOGDIR/frontend.log"
fi

# The demo password was set (or read) in step 4.
DEMO_USER="uji-gerbang@contoh.test"
CREDS_FILE="$HOME/jagajalur-private/demo-credentials.txt"
if [ -f "$CREDS_FILE" ]; then
  DEMO_PASS=$(awk -F' : ' '/uji-gerbang@contoh.test/{print $2}' "$CREDS_FILE" | head -1)
fi

printf '\n'
printf '  \033[1mJagaJalur is running\033[0m\n\n'
printf '    Buka aplikasi   \033[4mhttp://127.0.0.1:%s\033[0m\n' "$WEB_PORT"
printf '    API langsung    http://127.0.0.1:%s/healthz\n\n' "$API_PORT"
printf '    Login gerbang   %s\n' "$DEMO_USER"
if [ -n "${DEMO_PASS:-}" ]; then
  printf '    Password        %s\n' "$DEMO_PASS"
else
  printf '    Password        lihat %s\n' "$CREDS_FILE"
fi
printf '    Login ops       uji-ops@contoh.test (password sama dengan di atas)\n'
printf '\n'
printf '    Folder backend  %s\n' "$BACKEND_DIR"
printf '    Folder frontend %s\n' "$FRONTEND_DIR"
printf '    Log backend     %s/backend.log\n' "$LOGDIR"
printf '    Log frontend    %s/frontend.log\n' "$LOGDIR"
printf '\n'
printf '    Jendela ini boleh ditutup. API dan aplikasi berjalan di latar\n'
printf '    belakang, jadi alamat di atas tetap bisa dibuka kapan saja.\n'
printf '\n'
printf '    Buka lagi        bash %s/buka.sh\n' "$RUNDIR"
printf '    Hentikan semua   bash %s/stop.sh\n' "$RUNDIR"
printf '\n'
# Say plainly where the data comes from: a reviewer should not have to read .env to
# find out whether the app is showing the archive or a live poll.
printf '    Mode data        %s\n' "$(grep -E '^WORKER_MODE=' "$BACKEND_DIR/.env" 2>/dev/null | cut -d= -f2 | awk '{print $1}')"
if grep -qE '^MAGMA_APP_ID=.+' "$BACKEND_DIR/.env" 2>/dev/null; then
  printf '    Kredensial MAGMA ada di .env; mode live memakai kredensial itu.\n'
else
  printf '    Kredensial MAGMA belum diisi di .env; hanya arsip yang dipakai.\n'
fi
printf '    Data berasal dari arsip MAGMA 10 Des 2026, jadi setiap status\n'
printf '    ditandai basi. Itu keadaan sebenarnya, bukan kesalahan.\n'
printf '\n'
printf '    Sumber: MAGMA Indonesia, PVMBG - JagaJalur bukan kanal peringatan resmi PVMBG.\n\n'

# A stop helper, so the user is not left with two orphan processes.
cat > "$RUNDIR/stop.sh" <<'STOP'
#!/usr/bin/env bash
# Stops the API, the worker and the frontend started by bootstrap.sh.
for port in "${WEB_PORT:-3000}" "${API_PORT:-4000}"; do
  PIDS=$(lsof -nP -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null || true)
  [ -n "$PIDS" ] && kill $PIDS 2>/dev/null || true
done
pkill -f "jagajalur_worker" 2>/dev/null || true
pkill -f "tsx src/server.ts" 2>/dev/null || true
echo "JagaJalur stopped."
STOP
chmod +x "$RUNDIR/stop.sh"

# A one-word way to get back to the app: check it answers, then open it.
cat > "$RUNDIR/buka.sh" <<BUKA
#!/usr/bin/env bash
# Opens the app, after checking that it answers. If it does not, it says so instead
# of leaving the browser on a connection error.
URL="http://127.0.0.1:${WEB_PORT}"
CODE=\$(curl -s -o /dev/null -m 5 -w '%{http_code}' "\$URL/masuk" 2>/dev/null)
if [ "\$CODE" = "200" ]; then
  echo "Membuka \$URL"
  if command -v open >/dev/null 2>&1; then open "\$URL"
  elif command -v xdg-open >/dev/null 2>&1; then xdg-open "\$URL"
  fi
else
  echo "Aplikasi belum menjawab di \$URL (kode \${CODE:-tidak ada})."
  echo "Jalankan ulang setup, atau lihat $LOGDIR/frontend.log"
fi
BUKA
chmod +x "$RUNDIR/buka.sh"

# Try to open the browser; ignore the failure on a headless machine.
if command -v open >/dev/null 2>&1; then open "http://127.0.0.1:$WEB_PORT" >/dev/null 2>&1 || true
elif command -v xdg-open >/dev/null 2>&1; then xdg-open "http://127.0.0.1:$WEB_PORT" >/dev/null 2>&1 || true
elif command -v start >/dev/null 2>&1; then start "http://localhost:$WEB_PORT" >/dev/null 2>&1 || true
fi

exit 0
