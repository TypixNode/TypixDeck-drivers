# SPDX-License-Identifier: BSD-2-Clause-Patent
# Start the GPU adapter on the RP1 DPI panel for THIS boot only, under a
# watchdog (elevated). No reboot: the adapter takes the POST display from
# Microsoft Basic Display live.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File arm.ps1 [-TimeoutSec 240]
#
# 1. volatile HKLM\...\Services\Pi5Graphics\Parameters\Session Enable=1
#    (the driver refuses the adapter without it; it vanishes at any reboot)
# 2. startup task TypixGpuDpiRestore: on the next boot, disable ACPI\RPI1001\0
#    again (back to today's known-good state) and delete itself
# 3. watchdog task TypixGpuDpiWatchdog (SYSTEM, no trigger, started once):
#    dead-man switch - unless heartbeat.ps1 -Token <token> keeps refreshing
#    heartbeat.txt at least every -TimeoutSec, disable the adapter and close
#    the gate. It never reboots.
# 4. pnputil /enable-device ACPI\RPI1001\0
# Prints the token. Keep it alive with heartbeat.ps1 -Token <token>.
[CmdletBinding()]
param([int]$TimeoutSec = 240, [string]$Dir = 'C:\pi5setup\gpudpi', [switch]$NoSessionGate)
$ErrorActionPreference = 'Stop'
$id = 'ACPI\RPI1001\0'
New-Item $Dir -ItemType Directory -Force | Out-Null
$log = Join-Path $Dir 'arm.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Tee-Object -FilePath $log -Append | Out-Null }

$ver = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_DriverVersion).Data
if ($ver -notmatch '^0\.1\.0\.11[6-9]\d$') { throw "$id driver is $ver, not a TypixDeck DPI build 0.1.0.1161+ (run install.ps1)." }
foreach ($f in 'watchdog.ps1', 'restore.ps1') { if (!(Test-Path (Join-Path $Dir $f))) { throw "Missing $Dir\$f" } }

# 1. gate (-NoSessionGate: rely on a one-shot marker instead; used to test it live)
if (!$NoSessionGate) {
$params = 'SYSTEM\CurrentControlSet\Services\Pi5Graphics\Parameters'
$base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($params, $true)
if (!$base) { throw 'No Pi5Graphics\Parameters key (INF not installed?).' }
try {
    if ([int]$base.GetValue('EnableAtBoot', 0) -ne 0) { throw 'EnableAtBoot is set: refusing (it would survive a crash).' }
    if ($base.GetSubKeyNames() -contains 'Session') { $base.DeleteSubKeyTree('Session') }
    $s = $base.CreateSubKey('Session', [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree,
                            [Microsoft.Win32.RegistryOptions]::Volatile)
    $s.SetValue('Enable', 1, [Microsoft.Win32.RegistryValueKind]::DWord); $s.Close()
} finally { $base.Close() }
L 'gate armed (volatile Session\Enable=1)'
} else { L 'no session gate (-NoSessionGate)' }

# 2. restore at next boot
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$a = New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$Dir\restore.ps1`" -Dir `"$Dir`""
# Battery-powered handheld: the default task settings refuse to start (or
# stop) on battery, which would silently disable both safety tasks.
$set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
Register-ScheduledTask -TaskName TypixGpuDpiRestore -Action $a -Trigger (New-ScheduledTaskTrigger -AtStartup) `
    -User SYSTEM -RunLevel Highest -Settings $set -Force | Out-Null
L 'restore-at-boot task registered'

# 3. watchdog
$token = [guid]::NewGuid().ToString('N').Substring(0, 12)
Set-Content (Join-Path $Dir 'armed.token') $token -Encoding ascii
Remove-Item (Join-Path $Dir 'heartbeat.txt') -ErrorAction SilentlyContinue
$a = New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$Dir\watchdog.ps1`" -Token $token -TimeoutSec $TimeoutSec -Dir `"$Dir`""
Register-ScheduledTask -TaskName TypixGpuDpiWatchdog -Action $a -User SYSTEM -RunLevel Highest -Force -Settings $set | Out-Null
Start-ScheduledTask -TaskName TypixGpuDpiWatchdog
Start-Sleep 3
if ((Get-ScheduledTask -TaskName TypixGpuDpiWatchdog).State -ne 'Running') { throw 'Watchdog task is not running: not enabling the adapter.' }
L "watchdog started, token $token, timeout $TimeoutSec s"

# 4. start the adapter
L "pnputil /enable-device $id"
pnputil /enable-device $id | Out-String | ForEach-Object { L $_ }
Start-Sleep 20
$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode).Data
$diag = Get-ItemProperty 'HKLM:\HARDWARE\Pi5DisplayDiagnostics' -ErrorAction SilentlyContinue
$start = if ($diag -and $diag.Start) { [BitConverter]::ToUInt32($diag.Start, 0) } else { 'none' }
L "after enable: problem=$problem Start.stage=$start (10 = RP1 DPI adopted)"
"token=$token problem=$problem startStage=$start  (keep alive: heartbeat.ps1 -Token $token)"
