param([switch]$SkipSolitaire)
$B='C:\pi5setup\gpudpi\bench'; $L='C:\ProgramData\Pi5GraphicsDiagnostics'
function Ddi($k){ $a=powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\ddi_status.ps1 | Out-String; ([regex]($k+'\s*:\s*(\S*)')).Match($a).Groups[1].Value }
"dwm: " + ((Get-Process dwm | ForEach-Object { "$($_.Id)@$($_.StartTime.ToString('HH:mm:ss'))" }) -join ' ') + " CreateDevice=" + (Ddi 'CreateDevice')
if (!$SkipSolitaire) {
  Get-Process Solitaire -ErrorAction SilentlyContinue | Stop-Process -Force
  $before=Get-Date; powershell -NoProfile -ExecutionPolicy Bypass -File $B\sol_start2.ps1 | Out-Null; Start-Sleep 45
  $p=Get-Process Solitaire -ErrorAction SilentlyContinue
  "solitaire running=" + [bool]$p + " crashes=" + @(Get-WinEvent -FilterHashtable @{LogName='Application';Id=1000;StartTime=$before} -ErrorAction SilentlyContinue | Where-Object { $_.Message -match 'Solitaire' }).Count
  foreach($x in @($p)){ if($x){ $f="$L\umd-$($x.Id).txt"; if(Test-Path $f){ Select-String -Path $f -Pattern 'failed|skipped shader|depth-dependent' | ForEach-Object { $_.Line } | Group-Object | ForEach-Object { "  $($_.Count)x $($_.Name)" }; (Select-String -Path $f -Pattern 'Pi5D3D perf' | Select-Object -Last 1).Line } } }
}
"apps crashed (5 min): " + ((Get-WinEvent -FilterHashtable @{LogName='Application';Id=1000;StartTime=(Get-Date).AddMinutes(-5)} -ErrorAction SilentlyContinue | ForEach-Object { ([regex]'Faulting application name: ([^,]+)').Match($_.Message).Groups[1].Value }) -join ',')
"dwm after: CreateDevice=" + (Ddi 'CreateDevice') + " Fault=" + (Ddi 'Fault')
