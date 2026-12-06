# SPDX-License-Identifier: BSD-2-Clause-Patent
# Prepare a ONE-SHOT boot test: the GPU adapter starts at the next boot only
# (elevated; driver 0.1.0.1163+). Does not reboot - the operator does that.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File bootarm.ps1 [-TimeoutSec 300]
#
# 1. armed.token + startup task TypixGpuDpiBootWatch (SYSTEM, boot trigger, no
#    time trigger). At the next boot it waits for the driver's gate record:
#    - gate opened by the one-shot -> dead-man switch: unless heartbeat.ps1
#      -Token <token> keeps arriving (first within -TimeoutSec of task start),
#      disable the adapter and clean up;
#    - gate not opened -> restore (disable the adapter, clean up).
#    Either way the task unregisters itself when done.
# 2. pnputil /enable-device ACPI\RPI1001\0 with the gate CLOSED: AddDevice
#    refuses (no hardware access); verified here, otherwise rolled back.
# 3. Marker file %SystemRoot%\Pi5GpuEnableOnce.flag. The driver deletes it and
#    flushes the deletion before opening the gate, so it opens at most one boot.
[CmdletBinding()]
param([int]$TimeoutSec = 300, [string]$Dir = 'C:\pi5setup\gpudpi')
$ErrorActionPreference = 'Stop'
$id = 'ACPI\RPI1001\0'
$log = Join-Path $Dir 'arm.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Tee-Object -FilePath $log -Append | Out-Null }
$ver = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_DriverVersion).Data
if ([version]$ver -lt [version]'0.1.0.1164' -or $ver -notmatch '^0\.1\.0\.11\d\d$') { throw "$id driver is $ver; the one-shot needs 0.1.0.1164+." }
if (!(Test-Path (Join-Path $Dir 'bootwatch.ps1'))) { throw "Missing $Dir\bootwatch.ps1" }
$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode).Data
if ($problem -ne 22) { throw "$id must start disabled (problem 22), is $problem. Run disarm.ps1 first." }
$params = 'HKLM:\SYSTEM\CurrentControlSet\Services\Pi5Graphics\Parameters'
$p = Get-ItemProperty $params
if ($p.EnableAtBoot -ne 0 -or $p.BootGate -ne 1) { throw 'BootGate must be 1 and EnableAtBoot 0.' }
if (Test-Path "$params\Session") { throw 'A live session gate is open: run disarm.ps1 first.' }
if (Test-Path (Join-Path $env:SystemRoot 'Pi5GpuEnableOnce.flag')) { throw 'A one-shot marker already exists.' }

# 1. boot watch task
$token = [guid]::NewGuid().ToString('N').Substring(0, 12)
Set-Content (Join-Path $Dir 'armed.token') $token -Encoding ascii
Remove-Item (Join-Path $Dir 'heartbeat.txt') -ErrorAction SilentlyContinue
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$a = New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$Dir\bootwatch.ps1`" -Token $token -TimeoutSec $TimeoutSec -Dir `"$Dir`""
$set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
Register-ScheduledTask -TaskName TypixGpuDpiBootWatch -Action $a -Trigger (New-ScheduledTaskTrigger -AtStartup) `
    -User SYSTEM -RunLevel Highest -Settings $set -Force | Out-Null
L "boot watch task registered, token $token, timeout $TimeoutSec s"

# 2. enable the device with the gate closed
pnputil /enable-device $id | Out-String | ForEach-Object { L $_ }
Start-Sleep 8
$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode).Data
$gate = (Get-ItemProperty 'HKLM:\HARDWARE\Pi5DisplayDiagnostics' -ErrorAction SilentlyContinue).Gate
$open = if ($gate) { [BitConverter]::ToUInt32($gate, 12) } else { 0 }
L "enabled with gate closed: problem=$problem gateOpen=$open"
if ($problem -eq 0 -or $open -ne 0) {
    pnputil /disable-device $id | Out-Null
    Unregister-ScheduledTask -TaskName TypixGpuDpiBootWatch -Confirm:$false
    Remove-Item (Join-Path $Dir 'armed.token') -ErrorAction SilentlyContinue
    throw "Adapter started although the gate is closed (problem=$problem open=$open): rolled back."
}

# 3. one-shot marker (written last)
$marker = Join-Path $env:SystemRoot 'Pi5GpuEnableOnce.flag'
Set-Content $marker 'TypixDeck one-shot GPU boot test' -Encoding ascii
L "$marker written: the NEXT start of the adapter (normally the next boot) opens the gate once"
"token=$token problem=$problem (expected nonzero: refused while the gate is closed); reboot to run the one-shot test"
