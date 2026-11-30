#!/bin/bash
# Make a patched rpi5-uefi work tree from the pristine host copy (damian5466/rpi5-uefi 21c5034,
# edk2-platforms 313a891) and apply: 0001 CM5 v6 (SDIO2 / D0 sd2 fsel / AON5-6 antenna) + 0002 RP1 DPI GOP.
# Usage: apply_patches.sh [pristine_src] [workdir]   (runs on the host Mac; git only on the host)
set -e
SRC=${1:-$HOME/pi5win_work/uefi_src/rpi5-uefi}
DST=${2:-$HOME/pi5win_work/dpi/rpi5-uefi}
HERE=$(cd "$(dirname "$0")" && pwd)
[ -e "$DST" ] && { echo "$DST exists; remove it first"; exit 1; }
cp -a "$SRC" "$DST"
rm -rf "$DST/Build"
cd "$DST/edk2-platforms"
git apply --whitespace=nowarn "$HERE/patches/0001-cm5-v6-sdio2-d0-antenna.patch"
git apply --whitespace=nowarn "$HERE/patches/0002-rp1-dpi-gop.patch"
git status --short
