#!/bin/bash
# Build damian5466/rpi5-uefi (21c5034) + CM5 Wi-Fi patch (v5, optional v6 antenna) + RP1 DPI GOP on the host Mac (arm64).
# Needs: Homebrew aarch64-linux-gnu-gcc (cross), acpica (iasl), make (gmake 4.x), gnu-sed, coreutils, python3, Xcode clang (BaseTools).
# Usage: build_host.sh <srcdir> [RP1_DPI_DEFAULT_MODE(0|1|2)] [out.fd]
#   env BL_PERCENT=0..100 (default 100): GPIO18 backlight in the DPI path (0 untouched, 1-99 PWM, 100 GPIO high)
#   env USB_HCD=0|1 (default 1): BCM2712 DWC2 power domain code (patch 0004; with 0005 only when armed by USBPWR.ARM)
#   env USB_TAG=<s>: replaces "usb$USB" in the version string (e.g. usb2arm)
#   srcdir = a rpi5-uefi tree with patches already applied (see apply_patches.sh)
# bash 3.2 compatible (macOS /bin/bash): no ${x,,}, no GNU getopt.
set -e
SRC=${1:?srcdir}; MODE=${2:-0}; OUT=${3:-}
export PATH=/opt/homebrew/opt/gnu-sed/libexec/gnubin:/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/bin:$PATH
export CROSS_COMPILE=aarch64-linux-gnu-
cd "$SRC"
echo "== $(date) mode=$MODE bl=${BL_PERCENT:-100} usb=${USB_HCD:-1}"
# 1) TF-A (BL31), same flags as upstream build.sh
gmake -C arm-trusted-firmware CROSS_COMPILE=$CROSS_COMPILE PLAT=rpi5 \
  PRELOADED_BL33_BASE=0x20000 RPI3_PRELOADED_DTB_BASE=0x1F0000 \
  SUPPORT_VFP=1 SMC_PCI_SUPPORT=1 DEBUG=0 all >tfa.log 2>&1 || { tail -40 tfa.log; exit 1; }
ATF_BUILD_DIR=$PWD/arm-trusted-firmware/build/rpi5/release
# 2) EDK2
export GCC_AARCH64_PREFIX=$CROSS_COMPILE
export WORKSPACE=$PWD
export PACKAGES_PATH=$WORKSPACE/edk2:$WORKSPACE/edk2-platforms:$WORKSPACE/edk2-non-osi
gmake -C edk2/BaseTools >basetools.log 2>&1 || { tail -40 basetools.log; exit 1; }
# Under macOS /bin/bash 3.2 edksetup.sh only finds BaseTools (and creates Conf/*.txt from the
# templates) when EDK_TOOLS_PATH / CONF_PATH are set beforehand; a fresh apply_patches.sh tree has no Conf.
export EDK_TOOLS_PATH=$WORKSPACE/edk2/BaseTools CONF_PATH=$WORKSPACE/edk2/Conf PYTHON_COMMAND=python3
# edksetup.sh parses "$@": clear this script's own arguments before sourcing it.
set --
set +e; source edk2/edksetup.sh >/dev/null; set -e
[ -f "$CONF_PATH/tools_def.txt" ] || { echo "edksetup did not create $CONF_PATH/tools_def.txt"; exit 1; }
export PATH=$EDK_TOOLS_PATH/BinWrappers/PosixLike:$PATH
BL=${BL_PERCENT:-100}
USB=${USB_HCD:-1}
# USB_HCD=0 is also used for trees without 0004 (bisect "null" build): the unused -D is harmless there.
if [ "$USB" != 0 ]; then
  grep -q RPI_USB_HCD_POWER_ON edk2-platforms/Platform/RaspberryPi/RPi5/RPi5.dsc || { echo "patch 0004 missing in $SRC"; exit 1; }
fi
if grep -q "CM5PATCH v6" edk2-platforms/Platform/RaspberryPi/RPi5/Drivers/RpiPlatformDxe/Peripherals.c; then BASE=cm5v6; else BASE=cm5wifi; fi
GIT_COMMIT="21c5034-$BASE-dpi$MODE-bl$BL-${USB_TAG:-usb$USB}"
# -D changes are not tracked by the generated makefiles: always build the platform from scratch.
rm -rf "$WORKSPACE/Build/RPi5"
build -a AARCH64 -t GCC -b RELEASE -n $(sysctl -n hw.ncpu) \
  -p edk2-platforms/Platform/RaspberryPi/RPi5/RPi5.dsc \
  -D TFA_BUILD_ARTIFACTS=$ATF_BUILD_DIR \
  -D RP1_DPI_DEFAULT_MODE=$MODE \
  -D RP1_DPI_BACKLIGHT_PERCENT=$BL \
  -D RPI_USB_HCD_POWER_ON=$USB \
  --pcd gEfiMdeModulePkgTokenSpaceGuid.PcdFirmwareVersionString=L"$GIT_COMMIT" \
  >edk2.log 2>&1 || { grep -n -B2 -A8 -i "error" edk2.log | head -80; tail -20 edk2.log; exit 1; }
tail -3 edk2.log
FD=$WORKSPACE/Build/RPi5/RELEASE_GCC/FV/RPI_EFI.fd
ls -la "$FD"; shasum -a 256 "$FD"
if [ -n "$OUT" ]; then cp "$FD" "$OUT"; shasum -a 256 "$OUT"; fi
echo "== done $(date)"
