#!/usr/bin/env bash
# Dependency check and install for JagaJalur.
#
# Sourced by bootstrap.sh, never executed on its own. It prints one line per
# dependency, installs what is missing where the platform allows it, then says
# whether the setup can continue.
#
# The caller provides ok(), info(), warn() and die().
#
# JJ_NO_INSTALL=1 reports what is missing without running any installer. Useful on
# a machine where you would rather install by hand, and for testing this file.

# Package identifiers per platform. One place to change them.
JJ_WINGET_GIT="Git.Git"
JJ_WINGET_NODE="OpenJS.NodeJS.LTS"
JJ_WINGET_PYTHON="Python.Python.3.12"
JJ_WINGET_PG="PostgreSQL.PostgreSQL.18"

# --- helpers -----------------------------------------------------------------
jj_ver() { printf '%s' "$1"; }

# Print one dependency line: name, status, detail.
jj_dep() {
  local name=$1 status=$2 detail=$3
  printf '      %-10s %-14s %s\n' "$name" "$status" "$detail"
}

jj_add_windows_paths() {
  local dir
  for dir in \
    /c/Program\ Files/nodejs \
    /c/Program\ Files/Git/bin \
    /c/Program\ Files/Git/cmd \
    /c/Program\ Files/PostgreSQL/*/bin \
    "/c/Program Files/PostgreSQL"/*/bin \
    /c/Python312 \
    /c/Python312/Scripts
  do
    [ -d "$dir" ] && case ":$PATH:" in *":$dir:"*) ;; *) PATH="$PATH:$dir" ;; esac
  done
  # Per-user Python installs (the default for python.org).
  for dir in "$HOME"/AppData/Local/Programs/Python/Python31*/ "$HOME"/AppData/Local/Programs/Python/Python31*/Scripts; do
    [ -d "$dir" ] && case ":$PATH:" in *":${dir%/}:"*) ;; *) PATH="$PATH:${dir%/}" ;; esac
  done
  export PATH
}

# --- installers --------------------------------------------------------------
# Returns 0 when an install was attempted, 1 when this platform has no automatic
# path for the package (the caller then prints manual instructions).
jj_install() {
  local what=$1
  if [ "${JJ_NO_INSTALL:-0}" = "1" ]; then
    return 2
  fi

  if jj_is_windows && command -v winget >/dev/null 2>&1; then
    local id=""
    case "$what" in
      git) id=$JJ_WINGET_GIT ;;
      node) id=$JJ_WINGET_NODE ;;
      python) id=$JJ_WINGET_PYTHON ;;
      postgresql) id=$JJ_WINGET_PG ;;
      *) return 1 ;;
    esac
    printf '                 memasang %s lewat winget...\n' "$id"
    # --silent so the demo laptop is not asked to click through an installer.
    winget install --id "$id" -e --silent \
      --accept-source-agreements --accept-package-agreements >/dev/null 2>&1
    jj_add_windows_paths
    return 0
  fi

  if command -v brew >/dev/null 2>&1; then
    local pkg=""
    case "$what" in
      git) pkg=git ;;
      node) pkg=node@24 ;;
      python) pkg=python@3.12 ;;
      postgresql) pkg=postgresql@18 ;;
      gitleaks) pkg=gitleaks ;;
      *) return 1 ;;
    esac
    printf '                 memasang %s lewat brew...\n' "$pkg"
    brew install "$pkg" >/dev/null 2>&1
    return 0
  fi

  if command -v apt-get >/dev/null 2>&1; then
    local pkgs=""
    case "$what" in
      git) pkgs=git ;;
      python) pkgs="python3.12 python3.12-venv" ;;
      postgresql) pkgs="postgresql-18 postgresql-18-postgis-3" ;;
      *) return 1 ;;
    esac
    printf '                 memasang %s lewat apt...\n' "$pkgs"
    # -n first so an unattended run fails fast instead of hanging on a password.
    if sudo -n true 2>/dev/null; then
      # shellcheck disable=SC2086
      sudo -n apt-get install -y $pkgs >/dev/null 2>&1
    else
      printf '                 butuh sudo; mungkin diminta kata sandi\n'
      # shellcheck disable=SC2086
      sudo apt-get install -y $pkgs >/dev/null 2>&1
    fi
    return 0
  fi

  return 1
}

# --- the check ---------------------------------------------------------------
jj_check_dependencies() {
  local missing=""

  printf '\n  CEK DEPENDENCY PROJECT\n\n'

  # git
  if command -v git >/dev/null 2>&1; then
    jj_dep git "OK" "$(git --version | sed 's/git version //')"
  else
    jj_dep git "TIDAK ADA" "mencoba memasang"
    jj_install git
    if command -v git >/dev/null 2>&1; then
      jj_dep git "TERPASANG" "$(git --version | sed 's/git version //')"
    else
      missing="$missing git"
    fi
  fi

  # node 20+. The Homebrew keg wins over PATH: a broken node there must not shadow a
  # working one, and "node -v" failing has to read as broken, not as old.
  local nodecmd=""
  if [ -x /opt/homebrew/opt/node@24/bin/node ]; then
    nodecmd=/opt/homebrew/opt/node@24/bin/node
  elif [ -n "${NODE_BIN:-}" ] && [ -x "$NODE_BIN/node" ]; then
    nodecmd="$NODE_BIN/node"
  elif command -v node >/dev/null 2>&1; then
    nodecmd=$(command -v node)
  fi
  if [ -n "$nodecmd" ] && "$nodecmd" -v >/dev/null 2>&1; then
    local major
    major=$("$nodecmd" -v | sed 's/^v//' | cut -d. -f1)
    if [ "${major:-0}" -ge 20 ]; then
      jj_dep node "OK" "$("$nodecmd" -v)"
    else
      jj_dep node "TERLALU TUA" "$("$nodecmd" -v), butuh 20+"
      missing="$missing node>=20"
    fi
  elif [ -n "$nodecmd" ]; then
    jj_dep node "RUSAK" "$nodecmd tidak bisa dijalankan"
    missing="$missing node(rusak)"
  else
    jj_dep node "TIDAK ADA" "mencoba memasang"
    jj_install node
    if command -v node >/dev/null 2>&1; then
      jj_dep node "TERPASANG" "$(node -v)"
    else
      missing="$missing node"
    fi
  fi

  # python 3.12+
  local py=""
  if command -v python3.12 >/dev/null 2>&1; then py=$(command -v python3.12)
  elif command -v python3 >/dev/null 2>&1; then py=$(command -v python3)
  elif command -v python >/dev/null 2>&1; then py=$(command -v python)
  elif command -v py >/dev/null 2>&1; then py=$(py -3.12 -c 'import sys;print(sys.executable)' 2>/dev/null)
  fi
  if [ -n "$py" ]; then
    local pyv
    pyv=$("$py" -c 'import sys;print("%d.%d"%sys.version_info[:2])' 2>/dev/null)
    case "$pyv" in
      3.1[2-9]|3.[2-9][0-9]) jj_dep python "OK" "python $pyv" ;;
      *) jj_dep python "TERLALU TUA" "python ${pyv:-?}, butuh 3.12+"
         missing="$missing python>=3.12" ;;
    esac
  else
    jj_dep python "TIDAK ADA" "mencoba memasang"
    jj_install python
    if command -v python3.12 >/dev/null 2>&1; then py=$(command -v python3.12)
    elif command -v python3 >/dev/null 2>&1; then py=$(command -v python3)
    elif command -v python >/dev/null 2>&1; then py=$(command -v python)
    fi
    if [ -n "$py" ]; then
      jj_dep python "TERPASANG" "python $("$py" -c 'import sys;print("%d.%d"%sys.version_info[:2])' 2>/dev/null)"
    else
      missing="$missing python>=3.12"
    fi
  fi

  # postgresql client
  local pgdir=""
  pgdir=$(jj_find_pg_dir 2>/dev/null)
  if [ -z "$pgdir" ] && command -v psql >/dev/null 2>&1; then
    pgdir=$(dirname "$(command -v psql)")
  fi
  if [ -n "$pgdir" ]; then
    local pgver
    if [ -x "$pgdir/psql" ]; then pgver=$("$pgdir/psql" --version | sed 's/psql (PostgreSQL) //')
    else pgver=$("$pgdir/psql.exe" --version 2>/dev/null | sed 's/psql (PostgreSQL) //')
    fi
    jj_dep postgresql "OK" "$pgver"
  else
    jj_dep postgresql "TIDAK ADA" "mencoba memasang"
    jj_install postgresql
    pgdir=$(jj_find_pg_dir 2>/dev/null)
    if [ -n "$pgdir" ]; then
      jj_dep postgresql "TERPASANG" "$pgdir"
    else
      missing="$missing postgresql"
    fi
  fi

  # openssl: only needed to generate secrets, and there is a fallback.
  if command -v openssl >/dev/null 2>&1; then
    jj_dep openssl "OK" "$(openssl version | cut -d' ' -f1-2)"
  else
    jj_dep openssl "TIDAK ADA" "kunci dibuat tanpa openssl"
  fi

  # gitleaks: the secret scan in check-all.sh, not needed to run the app.
  if command -v gitleaks >/dev/null 2>&1; then
    jj_dep gitleaks "OK" "$(gitleaks version 2>/dev/null | head -1)"
  else
    jj_dep gitleaks "TIDAK ADA" "opsional, hanya untuk pemeriksaan keamanan"
  fi

  if [ -n "$missing" ]; then
    printf '\n  Masih kurang:%s\n\n' "$missing"
    if jj_is_windows; then
      printf '  Pasang manual di PowerShell (Administrator):\n'
      printf '    winget install %s\n' "$JJ_WINGET_GIT" "$JJ_WINGET_NODE" "$JJ_WINGET_PYTHON" "$JJ_WINGET_PG"
      printf '\n  PostGIS tidak termasuk paket PostgreSQL. Buka "Application Stack\n'
      printf '  Builder" dari Start Menu, pilih PostgreSQL 18, centang PostGIS 3.x.\n'
    else
      printf '  macOS:  brew install node@24 python@3.12 postgresql@18 postgis\n'
      printf '  Linux:  sudo apt install postgresql-18 postgresql-18-postgis-3 python3.12 python3.12-venv\n'
    fi
    printf '\n  Setelah terpasang, tutup lalu buka lagi terminal ini, dan jalankan ulang.\n'
    return 1
  fi

  printf '\n  Semua dependency siap.\n'
  return 0
}