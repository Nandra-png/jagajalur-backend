#!/usr/bin/env bash
# Shared platform resolution for the shell scripts in this directory.
#
# Sourced, never executed. Every script that needs psql, node or a portable date
# imports this so the same file works on macOS (Homebrew), Linux (distro packages)
# and Windows (WSL or Git Bash).
#
# Precedence for every tool: explicit env var, then the Homebrew keg (macOS), then
# whatever is on PATH. That keeps the existing macOS workflow byte-identical while
# letting Linux and WSL work without editing scripts.
#
# shellcheck shell=bash

# --- psql / pg tools ---------------------------------------------------------
# PGBIN must contain psql, dropdb and createdb.
if [ -z "${PGBIN:-}" ]; then
  if [ -x /opt/homebrew/opt/postgresql@18/bin/psql ]; then
    PGBIN=/opt/homebrew/opt/postgresql@18/bin
  elif command -v psql >/dev/null 2>&1; then
    PGBIN=$(dirname "$(command -v psql)")
  else
    echo "setup: psql not found. Install PostgreSQL 18 + PostGIS, or set PGBIN." >&2
    echo "       macOS: brew install postgresql@18 postgis" >&2
    echo "       Debian/Ubuntu: sudo apt install postgresql-18-postgis-3" >&2
    exit 1
  fi
fi
export PGBIN

# --- node --------------------------------------------------------------------
# NODE_BIN must contain node and npx.
if [ -z "${NODE_BIN:-}" ]; then
  if [ -x /opt/homebrew/opt/node@24/bin/node ]; then
    NODE_BIN=/opt/homebrew/opt/node@24/bin
  elif command -v node >/dev/null 2>&1; then
    NODE_BIN=$(dirname "$(command -v node)")
  else
    echo "setup: node not found. Install Node 24, or set NODE_BIN." >&2
    exit 1
  fi
fi
export NODE_BIN

# --- python ------------------------------------------------------------------
# PYTHON_BIN is the interpreter used to create the venv (3.12).
if [ -z "${PYTHON_BIN:-}" ]; then
  for candidate in /opt/homebrew/opt/python@3.12/bin/python3.12 python3.12 python3; do
    if command -v "$candidate" >/dev/null 2>&1; then
      PYTHON_BIN=$(command -v "$candidate")
      break
    fi
  done
fi
if [ -z "${PYTHON_BIN:-}" ]; then
  echo "setup: python3.12 not found. Install Python 3.12, or set PYTHON_BIN." >&2
  exit 1
fi
export PYTHON_BIN

# --- portable date -----------------------------------------------------------
# `date -v+1d` is BSD (macOS); `date -d` is GNU (Linux). Both are probed once.
#   date_shift_days 1 +%F   -> tomorrow as YYYY-MM-DD
date_shift_days() {
  local days=$1 fmt=$2
  local bare=${fmt#+}
  # BSD date wants -v+1d / -v-1d, so the sign is carried by the operator, not the
  # number. GNU date takes "+1 day" / "-1 day".
  local op=+ sign=+
  case "$days" in -*) op=- sign=- ;; esac
  local abs=${days#-}
  if date -v"${op}${abs}"d +"$bare" >/dev/null 2>&1; then
    date -v"${op}${abs}"d +"$bare"          # BSD (macOS)
  else
    date -d "${sign}${abs} day" +"$bare"    # GNU (Linux)
  fi
}

# --- portable sed unbuffered ------------------------------------------------
# `sed -u` is GNU; BSD sed has no -u. GNU sed is preferred when present, otherwise
# plain sed is used and the log prefix may lag by one line.
if sed --version >/dev/null 2>&1; then
  SED_UNBUFFERED="sed -u"
else
  SED_UNBUFFERED="sed"
fi
export SED_UNBUFFERED

# --- how to start PostgreSQL -------------------------------------------------
# Printed by the scripts when the server is down. Differs per platform.
postgres_start_hint() {
  if command -v brew >/dev/null 2>&1; then
    echo "brew services start postgresql@18"
  elif command -v systemctl >/dev/null 2>&1; then
    echo "sudo systemctl start postgresql"
  elif command -v pg_ctl >/dev/null 2>&1; then
    echo "pg_ctl -D \"\$PGDATA\" start"
  else
    echo "start your PostgreSQL service"
  fi
}
