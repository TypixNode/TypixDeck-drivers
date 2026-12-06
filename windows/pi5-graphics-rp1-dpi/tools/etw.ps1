# SPDX-License-Identifier: BSD-2-Clause-Patent
# ETW capture of the graphics stack during a short live arm (read only).
#   etw.ps1 -Action start|stop [-Out C:\pi5setup\gpudpi\etw]
param([ValidateSet('start','stop')][string]$Action, [string]$Out = 'C:\pi5setup\gpudpi\etw')
New-Item $Out -ItemType Directory -Force | Out-Null
$name = 'TypixGpuEtw'
if ($Action -eq 'start') {
    logman stop $name -ets 2>$null | Out-Null
    Remove-Item "$Out\trace*.etl" -ErrorAction SilentlyContinue
    logman create trace $name -ets -o "$Out\trace.etl" -max 96 -mode Circular -bs 256 -nb 16 64 `
        -p 'Microsoft-Windows-DXGI' 0xffffffffffffffff 5 | Out-Null
    foreach ($p in 'Microsoft-Windows-Dwm-Core','Microsoft-Windows-Dwm-Dwm','Microsoft-Windows-Direct3D11','Microsoft-Windows-D3D10Level9','Microsoft-Windows-Direct3D10_1','Microsoft-Windows-Dwm-Udwm') {
        logman update trace $name -ets -p $p 0xffffffffffffffff 5 | Out-Null
    }
    # DxgKrnl: warnings/errors only (full verbosity is a firehose)
    logman update trace $name -ets -p 'Microsoft-Windows-DxgKrnl' 0xffffffffffffffff 3 | Out-Null
    logman query $name -ets | Select-String 'Status|Provider' | ForEach-Object Line
} else {
    logman stop $name -ets | Out-Null
    Get-Item "$Out\trace*.etl" | ForEach-Object { "$($_.Name) $($_.Length)" }
}
