#!/bin/bash
# Build damian5466/rpi5-uefi (21c5034) + CM5 v6 patches + RP1 DPI GOP on the host Mac (arm64).
# Needs: Homebrew aarch64-linux-gnu-gcc (cross), acpica (iasl), make (gmake 4.x), gnu-sed, coreutils, python3, Xcode clang (BaseTools).
# Usage: build_host.sh <srcdir> [RP1_DPI_DEFAULT_MODE(0|1|2)] [out.fd]
#   srcdir = a rpi5-uefi tree with patches already applied (see apply_patches.sh)
# bash 3.2 compatible (macOS /bin/bash): no ${x,,}, no GNU getopt.
set -e
SRC=${1:?srcdir}; MODE=${2:-0}; OUT=${3:-}
export PATH=/opt/homebrew/opt/gnu-sed/libexec/gnubin:/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/bin:$PATH
export CROSS_COMPILE=aarch64-linux-gnu-
cd "$SRC"
echo "== $(date) mode=$MODE"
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
set +e; source edk2/edksetup.sh >/dev/null; set -e
# edksetup does not always export these when sourced from a non-interactive bash 3.2 script
export EDK_TOOLS_PATH=$WORKSPACE/edk2/BaseTools CONF_PATH=$WORKSPACE/edk2/Conf PYTHON_COMMAND=python3
export PATH=$EDK_TOOLS_PATH/BinWrappers/PosixLike:$PATH
GIT_COMMIT="21c5034-cm5v6-dpi$MODE"
# -D changes are not tracked by the generated makefiles: always build the platform from scratch.
rm -rf "$WORKSPACE/Build/RPi5"
build -a AARCH64 -t GCC -b RELEASE -n $(sysctl -n hw.ncpu) \
  -p edk2-platforms/Platform/RaspberryPi/RPi5/RPi5.dsc \
  -D TFA_BUILD_ARTIFACTS=$ATF_BUILD_DIR \
  -D RP1_DPI_DEFAULT_MODE=$MODE \
  --pcd gEfiMdeModulePkgTokenSpaceGuid.PcdFirmwareVersionString=L"$GIT_COMMIT" \
  >edk2.log 2>&1 || { grep -n -B2 -A8 -i "error" edk2.log | head -80; tail -20 edk2.log; exit 1; }
tail -3 edk2.log
FD=$WORKSPACE/Build/RPi5/RELEASE_GCC/FV/RPI_EFI.fd
ls -la "$FD"; shasum -a 256 "$FD"
if [ -n "$OUT" ]; then cp "$FD" "$OUT"; shasum -a 256 "$OUT"; fi
echo "== done $(date)"
