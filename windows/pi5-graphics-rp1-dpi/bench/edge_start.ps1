param([string]$Extra='')
$Dir='C:\pi5setup\gpudpi\bench'; $prof="$Dir\edgeprof"
$edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"; if(!(Test-Path $edge)){ $edge="$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe" }
$user=(Get-CimInstance Win32_ComputerSystem).UserName
$args2 = "--remote-debugging-port=9222 --user-data-dir=`"$prof`" --no-first-run --no-default-browser-check --start-maximized $Extra about:blank"
$a=New-ScheduledTaskAction -Execute $edge -Argument $args2
Register-ScheduledTask -TaskName TypixGpuEdge -Action $a -Force -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)) -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited) | Out-Null
Start-ScheduledTask -TaskName TypixGpuEdge; Start-Sleep 6; Unregister-ScheduledTask -TaskName TypixGpuEdge -Confirm:$false
"edge=$edge started extra='$Extra'"
