param([string]$Aumid)
$user=(Get-CimInstance Win32_ComputerSystem).UserName; $ps="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$a=New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\bench\app_launch.ps1 -Aumid $Aumid"
Register-ScheduledTask -TaskName TypixGpuApp -Action $a -Force -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries) -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited) | Out-Null
Start-ScheduledTask -TaskName TypixGpuApp; Start-Sleep 4; Unregister-ScheduledTask -TaskName TypixGpuApp -Confirm:$false; "launched $Aumid"
