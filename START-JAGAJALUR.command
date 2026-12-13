#!/usr/bin/env bash
# JagaJalur one-click setup for macOS. Double-click in Finder.
#
# Finder runs a .command file in Terminal. This wrapper only exists so the file can
# be double-clicked; the real work is scripts/bootstrap.sh.

cd "$(dirname "$0")" || exit 1
bash scripts/bootstrap.sh

STATUS=$?
if [ $STATUS -ne 0 ]; then
  printf '\n  Setup gagal. Baca pesan di atas, lalu jalankan lagi.\n'
fi

# Keep the window open so the summary stays readable.
printf '\n  Tekan Enter untuk menutup jendela ini.\n'
read -r _
exit $STATUS
