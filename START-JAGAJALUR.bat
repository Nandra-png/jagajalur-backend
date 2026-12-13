@echo off
REM JagaJalur one-click setup for Windows.
REM
REM Double-click this file. It finds a bash (Git Bash or WSL), runs the bootstrap
REM script from the backend repository, and leaves two servers running:
REM   - the API on http://127.0.0.1:4000
REM   - the app on http://localhost:3000
REM
REM Everything is installed under %USERPROFILE%\jagajalur. Running it twice is safe.

setlocal enabledelayedexpansion
title JagaJalur - setup dan jalankan

echo.
echo   ============================================
echo    JagaJalur - setup otomatis
echo   ============================================
echo.

set "WORKDIR=%USERPROFILE%\jagajalur"
set "BACKEND_DIR=%WORKDIR%\jagajalur-backend"
set "BACKEND_REPO=https://github.com/Nandra-png/jagajalur-backend.git"
REM The setup script lives on this branch, not on the repository default.
set "BACKEND_BRANCH=nimoja"

REM ---------------------------------------------------------------- find bash
set "BASH="

if exist "%ProgramFiles%\Git\bin\bash.exe" set "BASH=%ProgramFiles%\Git\bin\bash.exe"
if not defined BASH if exist "%ProgramFiles(x86)%\Git\bin\bash.exe" set "BASH=%ProgramFiles(x86)%\Git\bin\bash.exe"
if not defined BASH if exist "%LOCALAPPDATA%\Programs\Git\bin\bash.exe" set "BASH=%LOCALAPPDATA%\Programs\Git\bin\bash.exe"

REM WSL as the fallback. It needs a POSIX path, so the drive is mapped below.
set "USE_WSL="
if not defined BASH (
  where wsl.exe >nul 2>&1
  if not errorlevel 1 (
    set "USE_WSL=1"
    set "BASH=wsl.exe"
  )
)

if not defined BASH (
  echo   Git Bash tidak ditemukan.
  echo.
  echo   Pasang salah satu dulu:
  echo     1. Git for Windows  https://git-scm.com/download/win   ^(paling mudah^)
  echo     2. WSL 2            wsl --install
  echo.
  echo   Setelah terpasang, klik dua kali file ini lagi.
  echo.
  pause
  exit /b 1
)

REM ---------------------------------------------------------------- prepare dir
if not exist "%WORKDIR%" mkdir "%WORKDIR%"

if not exist "%BACKEND_DIR%\.git" (
  echo   Mengambil repository backend...
  git clone --branch "%BACKEND_BRANCH%" "%BACKEND_REPO%" "%BACKEND_DIR%"
  if errorlevel 1 (
    echo.
    echo   Gagal clone. Periksa koneksi internet dan pastikan git terpasang.
    echo.
    pause
    exit /b 1
  )
) else (
  echo   Repository backend sudah ada, memperbarui...
  git -C "%BACKEND_DIR%" checkout "%BACKEND_BRANCH%" 2>nul
  git -C "%BACKEND_DIR%" pull --ff-only
)

REM Git Bash and WSL both want forward slashes.
set "BACKEND_POSIX=%BACKEND_DIR:\=/%"

REM ---------------------------------------------------------------- run bootstrap
echo.
echo   Menjalankan setup. Proses ini mengunduh dependency dan mengisi database,
echo   jadi bisa makan beberapa menit pada percobaan pertama.
echo.

if defined USE_WSL (
  REM Translate C:/Users/x/jagajalur to /mnt/c/Users/x/jagajalur for WSL.
  set "WSLPATH="
  for /f "usebackq delims=" %%p in (`wsl.exe wslpath -a "%BACKEND_POSIX%"`) do set "WSLPATH=%%p"
  wsl.exe bash -lc "cd '!WSLPATH!' && bash scripts/bootstrap.sh"
) else (
  "%BASH%" --login -c "cd '%BACKEND_POSIX%' && bash scripts/bootstrap.sh"
)

if errorlevel 1 (
  echo.
  echo   Setup berhenti dengan kesalahan. Baca pesan di atas.
  echo   Log lengkap ada di %WORKDIR%\logs
  echo.
  pause
  exit /b 1
)

echo.
echo   Selesai. Browser akan terbuka sendiri.
echo   Kalau tidak, buka manual: http://localhost:3000
echo.
echo   Jendela ini boleh ditutup. Server tetap jalan di latar belakang.
echo   Untuk mematikan semuanya, jalankan: bash %WORKDIR%\stop.sh
echo.
pause
endlocal
