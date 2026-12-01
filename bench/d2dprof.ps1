Remove-Item C:\pi5setup\gpudpi\bench\d2d.done -ErrorAction SilentlyContinue
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\bench\d2d_start.ps1 | Out-Null
$t=0; while(!(Test-Path C:\pi5setup\gpudpi\bench\d2d.done) -and $t -lt 120){ Start-Sleep 5; $t+=5 }
Get-Content C:\pi5setup\gpudpi\bench\d2d.csv
$pid1=([regex]'d2d-hw-totalcpu.*pid=(\d+)').Match((Get-Content C:\pi5setup\gpudpi\bench\d2d.csv -Raw)).Groups[1].Value
$f="C:\ProgramData\Pi5GraphicsDiagnostics\umd-$pid1.txt"
if (Test-Path $f) { (Select-String -Path $f -Pattern 'Pi5D3D perf' | Select-Object -Last 1).Line }
