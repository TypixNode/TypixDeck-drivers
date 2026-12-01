# SPDX-License-Identifier: BSD-2-Clause-Patent
# Startup task registered by arm.ps1: after any reboot put ACPI\RPI1001\0 back
# to the known-good state (disabled, Basic Display on the DPI GOP) and remove
# the bring-up tasks. The boot gate already refused the adapter at this boot.
param([string]$Dir = 'C:\pi5setup\gpudpi')
$log = Join-Path $Dir 'restore.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Out-File $log -Append -Encoding utf8 }
L 'boot: disabling ACPI\RPI1001\0'
pnputil /disable-device 'ACPI\RPI1001\0' 2>&1 | Out-String | ForEach-Object { L $_ }
foreach ($t in 'TypixGpuDpiWatchdog', 'TypixGpuDpiRestore') {
    Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue
}
L 'tasks removed'
