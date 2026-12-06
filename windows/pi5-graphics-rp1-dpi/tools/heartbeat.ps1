# SPDX-License-Identifier: BSD-2-Clause-Patent
# Refresh the watchdog's dead-man switch. Must be repeated more often than
# arm.ps1 -TimeoutSec for as long as the adapter should stay enabled; stop
# sending it (or run disarm.ps1) and the watchdog rolls back by itself.
param([Parameter(Mandatory)][string]$Token, [string]$Dir = 'C:\pi5setup\gpudpi')
Set-Content (Join-Path $Dir 'heartbeat.txt') $Token -Encoding ascii
"heartbeat $Token $(Get-Date -Format s)"
