# SPDX-License-Identifier: BSD-2-Clause-Patent
# End a bring-up run: disable the GPU adapter (Basic Display takes the panel
# back), close the gate (volatile session and one-shot EnableOnce) and remove
# the tasks (live watchdog, restore, boot watch). Leaves today's known-good state.
param([string]$Dir = 'C:\pi5setup\gpudpi')
$log = Join-Path $Dir 'arm.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Tee-Object -FilePath $log -Append | Out-Null }
# Removing the token first makes a running watchdog exit instead of racing us.
Remove-Item (Join-Path $Dir 'armed.token'), (Join-Path $Dir 'heartbeat.txt') -ErrorAction SilentlyContinue
pnputil /disable-device 'ACPI\RPI1001\0' 2>&1 | Out-String | ForEach-Object { L $_ }
$base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Services\Pi5Graphics\Parameters', $true)
if ($base) { if ($base.GetSubKeyNames() -contains 'Session') { $base.DeleteSubKeyTree('Session') }; $base.DeleteValue('EnableOnce', $false); $base.Close() }
Remove-Item (Join-Path $env:SystemRoot 'Pi5GpuEnableOnce.flag') -ErrorAction SilentlyContinue
foreach ($t in 'TypixGpuDpiWatchdog', 'TypixGpuDpiRestore', 'TypixGpuDpiBootWatch') {
    Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue
}
$p = (Get-PnpDeviceProperty -InstanceId 'ACPI\RPI1001\0' -KeyName DEVPKEY_Device_ProblemCode).Data
L "disarmed, problem=$p (22 = disabled)"
"disarmed, problem=$p"
