#!/bin/bash
# Bisect set for the usb1/usb2arm black-screen regression (2026-12-01). Runs on the host Mac.
# Each variant = fresh copy of the pristine rpi5-uefi tree + a patch list, built with build_host.sh
# (Auto mode 1, BL 100), then the board's NV region (c693e2f0) is transplanted into a *_nv.fd copy.
#   null   : 0001+0002 only, rebuilt today      -> should equal c9fd2d32 except timestamps/version string
#   inert  : 0001+0002+0004+0005+0006(TEST)     -> all USB code linked in, never executed
# usage: build_bisect.sh [variant ...]   (default: null inert)
# bash 3.2 compatible.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)            # .../scripts/cm5_windows/dpi
P=$HERE/patches
PRISTINE=$HOME/pi5win_work/uefi_src/rpi5-uefi
WORK=$HOME/pi5win_work/dpi/bisect
OUT=$HOME/pi5win_work/cm5/bisect_20261201
BOARD=$HOME/pi5win_work/cm5/nvexp/board_current.fd       # c693e2f0 = c9fd2d32 + board NVRAM
REF=$HOME/pi5win_work/cm5/RPI_EFI_dpi_auto.fd             # c9fd2d32
mkdir -p "$WORK" "$OUT"
[ $# -gt 0 ] || set -- null inert
for V in "$@"; do
  case $V in
    null)  LIST="0001-cm5-wifi-base-v5 0002-rp1-dpi-gop"; USBHCD=0; TAG=null ;;
    inert) LIST="0001-cm5-wifi-base-v5 0002-rp1-dpi-gop 0004-bcm2712-usb-hcd-power 0005-usb-hcd-power-armed-logged bisect/0006-TEST-usb-hcd-inert"; USBHCD=1; TAG=usbinert ;;
    *) echo "unknown variant $V"; exit 1 ;;
  esac
  T=$WORK/$V
  rm -rf "$T"; cp -a "$PRISTINE" "$T"; rm -rf "$T/Build"
  for x in $LIST; do (cd "$T/edk2-platforms" && git apply --whitespace=nowarn "$P/$x.patch"); done
  (cd "$T/edk2-platforms" && git status --short) > "$OUT/RPI_EFI_bisect_$V.tree.txt"
  USB_HCD=$USBHCD USB_TAG=$TAG BL_PERCENT=100 bash "$HERE/build_host.sh" "$T" 1 "$OUT/RPI_EFI_bisect_$V.fd"
  python3 "$HERE/nvram_transplant.py" "$OUT/RPI_EFI_bisect_$V.fd" "$BOARD" "$OUT/RPI_EFI_bisect_${V}_nv.fd" --reference "$REF"
done
cd "$OUT" && shasum -a 256 *.fd > SHA256SUMS.txt && cat SHA256SUMS.txt
