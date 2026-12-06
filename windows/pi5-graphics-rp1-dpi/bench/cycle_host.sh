#!/bin/bash
# usage: cycle.sh <pkgdir-on-host> <tag>   (kills current hb loops, disarm, install, rearm, new hb loop)
set -u
W=${GPU_DPI_WORK:?}; PKG=$1; TAG=$2
K="-o UserKnownHostsFile=/tmp/cm5wifi_kh -o BatchMode=yes -o ConnectTimeout=10"
bash /tmp/r.sh 30 "Remove-Item C:\pi5setup\gpudpi\pkg\* -Force; 'cleared'"
cd $PKG; for f in *; do for i in 1 2 3 4; do scp -q $K $f ${TARGET:?user@host}:C:/pi5setup/gpudpi/pkg/$f && break; sleep 4; done; done
pkill -f hb_loop; echo "$(date +%T) loops killed ($TAG)" >> $W/hb_loop.log
bash /tmp/r.sh 120 "powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\disarm.ps1"
bash /tmp/r.sh 200 "powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\install.ps1 -Dir C:\pi5setup\gpudpi\pkg"
out=$(bash /tmp/r.sh 120 "powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\rearm.ps1"); echo "$out" | grep -E "token|dwm|Present |CreateDevice|Fault"
T=$(echo "$out" | grep -o 'token=[0-9a-f]*' | cut -d= -f2)
[ -z "$T" ] && { echo "REARM FAILED"; exit 1; }
sed "s/f10df73821e4/$T/" $W/hb_loop.sh > $W/hb_loop_$TAG.sh; chmod +x $W/hb_loop_$TAG.sh
(nohup $W/hb_loop_$TAG.sh >/dev/null 2>&1 &)
echo "$(date +%T) new loop hb_loop_$TAG.sh token $T" >> $W/hb_loop.log; echo "token $T loop hb_loop_$TAG.sh"
