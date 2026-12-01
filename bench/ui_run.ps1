param([string]$What='settings')
$Dir='C:\pi5setup\gpudpi\bench'
$user=(Get-CimInstance Win32_ComputerSystem).UserName; $ps="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$a=New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Dir\ui.ps1`" -What $What"
Register-ScheduledTask -TaskName TypixGpuUi -Action $a -Force -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries) -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited) | Out-Null
Start-ScheduledTask -TaskName TypixGpuUi; Start-Sleep 4; Unregister-ScheduledTask -TaskName TypixGpuUi -Confirm:$false; "ui $What sent"
