# SPDX-License-Identifier: BSD-2-Clause-Patent
# Started by arm.ps1 as a SYSTEM scheduled task (no trigger; started once).
# Dead-man switch: while armed.token still holds this run's token, the
# operator must keep refreshing heartbeat.txt (heartbeat.ps1 -Token <token>).
# If the last heartbeat is older than -TimeoutSec (counted from arm time when
# none has arrived yet), it rolls back exactly like disarm.ps1: disable
# ACPI\RPI1001\0 (dxgkrnl hands the POST framebuffer back to Basic Display),
# close the volatile gate and remove the bring-up tasks.
# It never reboots the machine: if the disable does not complete it only logs
# (an unattended reboot would also drop this boot's USB host driver).
# The task ends when disarm.ps1 removes armed.token or after a rollback.
param([Parameter(Mandatory)][string]$Token, [int]$TimeoutSec = 240, [string]$Dir = 'C:\pi5setup\gpudpi')
$id = 'ACPI\RPI1001\0'
$log = Join-Path $Dir 'watchdog.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Out-File $log -Append -Encoding utf8 }
$hb = Join-Path $Dir 'heartbeat.txt'
$tokenFile = Join-Path $Dir 'armed.token'
$armed = Get-Date
L "start token=$Token timeout=$TimeoutSec (continuous heartbeat)"
while ($true) {
    $current = (Get-Content $tokenFile -Raw -ErrorAction SilentlyContinue)
    if (!$current -or $current.Trim() -ne $Token) { L 'token gone or replaced: watchdog ends (disarmed or re-armed)'; exit 0 }
    $last = $armed
    if ((Test-Path $hb) -and ((Get-Content $hb -Raw -ErrorAction SilentlyContinue) -match [regex]::Escape($Token))) {
        $t = (Get-Item $hb).LastWriteTime; if ($t -gt $last) { $last = $t }
    }
    if (((Get-Date) - $last).TotalSeconds -gt $TimeoutSec) { break }
    Start-Sleep 5
}
L "no heartbeat for $TimeoutSec s: rolling back"
$job = Start-Job { pnputil /disable-device 'ACPI\RPI1001\0' 2>&1 | Out-String }
if (Wait-Job $job -Timeout 90) { L (Receive-Job $job) } else { L 'pnputil did not return within 90 s' }
try {
    $base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Services\Pi5Graphics\Parameters', $true)
    if ($base) { if ($base.GetSubKeyNames() -contains 'Session') { $base.DeleteSubKeyTree('Session') }; $base.Close() }
    L 'gate closed (Session key removed)'
} catch { L "closing gate failed: $_" }
Remove-Item $tokenFile -ErrorAction SilentlyContinue
$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode -ErrorAction SilentlyContinue).Data
L "problem after disable: $problem (22 = disabled)"
if ($problem -ne 22) { L 'ADAPTER NOT DISABLED: needs manual disarm.ps1 (no automatic reboot by design)' }
Unregister-ScheduledTask -TaskName TypixGpuDpiRestore -Confirm:$false -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName TypixGpuDpiWatchdog -Confirm:$false -ErrorAction SilentlyContinue
L 'tasks removed'
