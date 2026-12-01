param([string]$Tag='x')
$Dir='C:\pi5setup\gpudpi\bench'
$user=(Get-CimInstance Win32_ComputerSystem).UserName; $ps="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$a=New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Dir\move.ps1`" -Tag $Tag"
Register-ScheduledTask -TaskName TypixGpuMove -Action $a -Force -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries) -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest) | Out-Null
Start-ScheduledTask -TaskName TypixGpuMove; "started $Tag"
