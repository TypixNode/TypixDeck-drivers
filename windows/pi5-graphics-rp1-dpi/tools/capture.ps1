# SPDX-License-Identifier: BSD-2-Clause-Patent
# Collect remote proof of the DPI GPU target into -Out (elevated, read only).
#   pnp.txt         display-class devices, RPI1001 problem/driver version
#   video.txt       Win32_VideoController (name, resolution, refresh)
#   dpi_status.txt  driver escape: DPI DMA address, frames/s, underflows
#   diag.txt        HKLM\HARDWARE\Pi5DisplayDiagnostics / Pi5RenderDiagnostics
#   events.txt      Display/dxgkrnl events of the last 30 minutes
#   dxdiag.txt      dxdiag /t (driver model, feature levels, DDI version)
#   screen.png      desktop capture from the interactive session (if one exists)
# Expected for a working run: problem 0, video name "Pi 5 V3D (TypixDeck RP1 DPI)",
# 1024x768 @ 57 Hz, Owned 1, MeasuredHz ~57.7, Underflows 0, DpiAddress inside
# the WDDM segment (not the PostFramebufferLow address), dxdiag "Feature Levels:
# 10_0". UNTESTED.
param([string]$Out = ('C:\pi5setup\gpudpi\capture_' + (Get-Date -Format yyyyMMdd_HHmmss)), [string]$Dir = 'C:\pi5setup\gpudpi')
New-Item $Out -ItemType Directory -Force | Out-Null
$id = 'ACPI\RPI1001\0'
Get-PnpDevice -Class Display -ErrorAction SilentlyContinue | Format-List FriendlyName, InstanceId, Status, Problem | Out-File "$Out\pnp.txt"
foreach ($k in 'DEVPKEY_Device_ProblemCode', 'DEVPKEY_Device_DriverVersion', 'DEVPKEY_Device_DriverDate') {
    "$k = $((Get-PnpDeviceProperty -InstanceId $id -KeyName $k -ErrorAction SilentlyContinue).Data)" | Out-File "$Out\pnp.txt" -Append
}
Get-CimInstance Win32_VideoController | Format-List Name, PNPDeviceID, Status, DriverVersion, CurrentHorizontalResolution,
    CurrentVerticalResolution, CurrentRefreshRate, VideoModeDescription | Out-File "$Out\video.txt"
& (Join-Path $Dir 'dpi_status.ps1') 2>&1 | Format-List | Out-File "$Out\dpi_status.txt"
foreach ($key in 'HKLM:\HARDWARE\Pi5DisplayDiagnostics', 'HKLM:\HARDWARE\Pi5RenderDiagnostics') {
    "[$key]" | Out-File "$Out\diag.txt" -Append
    $p = Get-ItemProperty $key -ErrorAction SilentlyContinue
    if ($p) { foreach ($n in $p.PSObject.Properties.Name | Where-Object { $_ -notlike 'PS*' }) {
        $v = $p.$n
        if ($v -is [byte[]]) {  # BddTrace records are {Id,Status,A,B} ULONG quadruples
            $w = for ($i = 0; $i + 3 -lt $v.Length; $i += 4) { '{0:X8}' -f [BitConverter]::ToUInt32($v, $i) }
            "$n = $($w -join ' ')" | Out-File "$Out\diag.txt" -Append
        } else { "$n = $v" | Out-File "$Out\diag.txt" -Append }
    } }
}
Get-WinEvent -FilterHashtable @{LogName = 'System'; StartTime = (Get-Date).AddMinutes(-30)} -ErrorAction SilentlyContinue |
    Where-Object { $_.ProviderName -match 'Display|dxgkrnl|Pi5Graphics|Kernel-PnP' -or $_.Message -match 'RPI1001' } |
    Format-List TimeCreated, ProviderName, Id, LevelDisplayName, Message | Out-File "$Out\events.txt"
$dx = Start-Process dxdiag.exe -ArgumentList "/t `"$Out\dxdiag.txt`"" -PassThru
if (!$dx.WaitForExit(90000)) { 'dxdiag timed out' | Out-File "$Out\dxdiag.txt" }
# Desktop capture must run inside the logged-on user's session.
$user = (Get-CimInstance Win32_ComputerSystem).UserName
if ($user) {
    $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $a = New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Dir\screenshot.ps1`" -Path `"$Out\screen.png`""
    Register-ScheduledTask -TaskName TypixGpuDpiShot -Action $a -Force `
        -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest) | Out-Null
    Start-ScheduledTask -TaskName TypixGpuDpiShot; Start-Sleep 8
    Unregister-ScheduledTask -TaskName TypixGpuDpiShot -Confirm:$false
} else { 'no interactive user: no screenshot' | Out-File "$Out\screen.txt" }
"captured to $Out"
Get-Content "$Out\dpi_status.txt"
