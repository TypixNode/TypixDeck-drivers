#!/bin/bash
# Make a patched rpi5-uefi work tree from the pristine host copy (damian5466/rpi5-uefi 21c5034,
# edk2-platforms 313a891) and apply:
#   0001 CM5 Wi-Fi base = "cm5wifi v5" (D0 sd2 fsel=1, SDIO2 cfg: card-detect / CQ_CAP / SD_PIN_SEL);
#        this is exactly the code the CM5 runs today
#   0003 (only with --antenna) "v6" delta: AON5/6 antenna switch + TF non-removable (not tested on hardware)
#   0002 RP1 DPI GOP + GPIO18 backlight
#   0004 BCM2712 DWC2 "USB" power domain on at ReadyToBoot (ACPI mode); build switch RPI_USB_HCD_POWER_ON
#   0005 makes 0004 one-shot and file-armed (USBPWR.ARM) with a log on the boot volume (USBPWR.LOG)
# Usage: apply_patches.sh [--antenna] [pristine_src] [workdir]   (runs on the host Mac; git only on the host)
set -e
ANT=0; if [ "$1" = "--antenna" ]; then ANT=1; shift; fi
SRC=${1:-$HOME/pi5win_work/uefi_src/rpi5-uefi}
DST=${2:-$HOME/pi5win_work/dpi/rpi5-uefi}
HERE=$(cd "$(dirname "$0")" && pwd)
[ -e "$DST" ] && { echo "$DST exists; remove it first"; exit 1; }
cp -a "$SRC" "$DST"
rm -rf "$DST/Build"
cd "$DST/edk2-platforms"
git apply --whitespace=nowarn "$HERE/patches/0001-cm5-wifi-base-v5.patch"
[ $ANT = 1 ] && git apply --whitespace=nowarn "$HERE/patches/0003-cm5-v6-antenna-broken-cd.patch"
git apply --whitespace=nowarn "$HERE/patches/0002-rp1-dpi-gop.patch"
git apply --whitespace=nowarn "$HERE/patches/0004-bcm2712-usb-hcd-power.patch"
git apply --whitespace=nowarn "$HERE/patches/0005-usb-hcd-power-armed-logged.patch"
git status --short
