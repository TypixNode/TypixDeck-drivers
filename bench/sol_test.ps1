$L='C:\ProgramData\Pi5GraphicsDiagnostics'; $before=Get-Date
Remove-Item "$L\umd-*.txt" -ErrorAction SilentlyContinue
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\bench\sol_start2.ps1
Start-Sleep 35
$p = Get-Process Solitaire -ErrorAction SilentlyContinue
"running: " + [bool]$p + " pid=" + $p.Id
$e = Get-WinEvent -FilterHashtable @{LogName='Application';Id=1000;StartTime=$before} -ErrorAction SilentlyContinue | Where-Object { $_.Message -match 'Solitaire' }
"crashes: " + @($e).Count
$id = if ($p) { $p.Id } elseif ($e) { [Convert]::ToInt32(([regex]'(?i)Faulting process id: 0x([0-9a-f]+)').Match(@($e)[0].Message).Groups[1].Value,16) } else { 0 }
$f = "$L\umd-$id.txt"
if (Test-Path $f) { "log bytes " + (Get-Item $f).Length
  Select-String -Path $f -Pattern 'failed|depth-dependent|skipped|rejected' | ForEach-Object { $_.Line -replace '[0-9A-F]{12,16}','#' } | Group-Object | Sort-Object Count -Descending | Select-Object -First 12 | ForEach-Object { "$($_.Count)x $($_.Name)" } }
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\ddi_status.ps1 | Format-List SkippedDraws,SkippedShaders,CreateDevice,Fault
