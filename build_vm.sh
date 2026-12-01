#!/bin/bash
# usage: build_vm.sh <tag> [Release|Debug]
# Copies ~/pi5win_work/gpu_dpi/src (build.ps1, common, pi5-graphics) to the Windows
# build VM under C:\pi5win\gpudpi\<tag>, builds pi5-graphics with the repo build.ps1
# (/W4 /WX), copies the package to ~/pi5win_work/gpu_dpi/out/<tag>, cleans the VM.
set -e
T=${1:?tag}; C=${2:-Release}
W=~/pi5win_work/gpu_dpi
V="ssh -o BatchMode=yes <user>@<build-vm>"
$V "powershell -NoProfile -Command \"Remove-Item -Recurse -Force C:\\pi5win\\gpudpi\\$T -EA 0; New-Item -ItemType Directory -Force C:\\pi5win\\gpudpi\\$T\\src | Out-Null\""
cd $W/src
scp -q -r build.ps1 common pi5-graphics <user>@<build-vm>:C:/pi5win/gpudpi/$T/src/
LOG=$W/out/build_$T.log
set +e
$V "powershell -NoProfile -ExecutionPolicy Bypass -File C:\\pi5win\\gpudpi\\$T\\src\\build.ps1 -Driver pi5-graphics -Configuration $C -Output C:\\pi5win\\gpudpi\\$T\\build" > $LOG 2>&1
RC=$?
set -e
if [ $RC -ne 0 ]; then tail -40 $LOG; $V "powershell -NoProfile -Command \"Remove-Item -Recurse -Force C:\\pi5win\\gpudpi\\$T -EA 0\""; exit 1; fi
rm -rf $W/out/$T && mkdir -p $W/out/$T
scp -q -r "<user>@<build-vm>:C:/pi5win/gpudpi/$T/build/pi5-graphics" $W/out/$T/
$V "powershell -NoProfile -Command \"Remove-Item -Recurse -Force C:\\pi5win\\gpudpi\\$T -EA 0\""
grep -i -E "warning|error C|error LNK" $LOG | grep -v -E "^Errors:|^Warnings:" | head -20 || true
tail -6 $LOG
cd $W/out/$T && find . -type f | sort | xargs shasum -a 256
