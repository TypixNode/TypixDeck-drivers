$user=(Get-CimInstance Win32_ComputerSystem).UserName
$a=New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\bench\sol_launch.ps1'
Register-ScheduledTask -TaskName TypixGpuSol -Action $a -Force -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries) -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited) | Out-Null
Start-ScheduledTask -TaskName TypixGpuSol; Start-Sleep 5; Unregister-ScheduledTask -TaskName TypixGpuSol -Confirm:$false
"launched"
