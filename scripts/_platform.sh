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

# Windows ships psql.exe, createdb.exe and dropdb.exe, while every script calls
# "$PGBIN/psql". Rather than edit dozens of call sites, a directory of thin shell
# wrappers is built and PGBIN points at it.

# --- platform ----------------------------------------------------------------
jj_is_windows() {
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

# --- psql / pg tools ---------------------------------------------------------
# Echoes a directory containing psql (and createdb/dropdb). Non-zero when absent.
jj_find_pg_dir() {
  local cand
  if [ -x /opt/homebrew/opt/postgresql@18/bin/psql ]; then
    printf '%s\n' /opt/homebrew/opt/postgresql@18/bin
    return 0
  fi
  if command -v psql >/dev/null 2>&1; then
    dirname "$(command -v psql)"
    return 0
  fi
  if command -v psql.exe >/dev/null 2>&1; then
    dirname "$(command -v psql.exe)"
    return 0
  fi
  # Usual Windows install folders, newest major first.
  for cand in \
    /c/PostgreSQL/*/bin \
    "/c/Program Files/PostgreSQL"/*/bin \
    "/c/Program Files (x86)/PostgreSQL"/*/bin
  do
    if [ -x "$cand/psql.exe" ]; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

# TURN a Windows bin directory into one the scripts can use as PGBIN.
jj_pg_shim() {
  local real=$1 shim bin
  if [ -x "$real/psql" ]; then
    printf '%s\n' "$real"
    return 0
  fi
  if [ ! -x "$real/psql.exe" ]; then
    return 1
  fi
  shim="${TMPDIR:-/tmp}/jagajalur-pgshim"
  mkdir -p "$shim" 2>/dev/null || return 1
  for bin in psql createdb dropdb; do
    if [ -x "$real/$bin.exe" ]; then
      {
        printf '#!/bin/sh\n'
        printf 'exec "%s/%s.exe" "$@"\n' "$real" "$bin"
      } > "$shim/$bin"
      chmod +x "$shim/$bin" 2>/dev/null
    fi
  done
  printf '%s\n' "$shim"
}

if [ -z "${PGBIN:-}" ]; then
  if PG_REAL_DIR=$(jj_find_pg_dir); then
    PGBIN=$(jj_pg_shim "$PG_REAL_DIR") || PGBIN="$PG_REAL_DIR"
  else
    echo "setup: psql not found." >&2
    echo "       macOS:   brew install postgresql@18 postgis" >&2
    echo "       Linux:   sudo apt install postgresql-18 postgresql-18-postgis-3" >&2
    echo "       Windows: winget install PostgreSQL.PostgreSQL.18 then add PostGIS" >&2
    echo "                with Stack Builder, or set PGBIN to the PostgreSQL bin folder" >&2
    [ "${JJ_PLATFORM_SOFT:-0}" = "1" ] || exit 1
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
    [ "${JJ_PLATFORM_SOFT:-0}" = "1" ] || exit 1
  fi
fi
export NODE_BIN

# --- python ------------------------------------------------------------------
# PYTHON_BIN is the interpreter used to create the venv. 3.12 or newer.
jj_find_python() {
  local cand
  for cand in /opt/homebrew/opt/python@3.12/bin/python3.12 python3.12 python3 python; do
    if command -v "$cand" >/dev/null 2>&1; then
      command -v "$cand"
      return 0
    fi
  done
  # The Windows launcher knows where its versions live.
  if command -v py >/dev/null 2>&1; then
    py -3.12 -c 'import sys;print(sys.executable)' 2>/dev/null && return 0
  fi
  return 1
}

if [ -z "${PYTHON_BIN:-}" ]; then
  if ! PYTHON_BIN=$(jj_find_python); then
    echo "setup: python 3.12+ not found." >&2
    echo "       macOS:   brew install python@3.12" >&2
    echo "       Linux:   sudo apt install python3.12 python3.12-venv" >&2
    echo "       Windows: winget install Python.Python.3.12" >&2
    [ "${JJ_PLATFORM_SOFT:-0}" = "1" ] || exit 1
  fi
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
