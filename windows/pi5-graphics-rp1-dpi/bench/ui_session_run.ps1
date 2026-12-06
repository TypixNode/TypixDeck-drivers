# SPDX-License-Identifier: BSD-2-Clause-Patent
# 以登入使用者的互動工作階段執行一個腳本（不加觸發條件，跑完即刪）
param([string]$Script, [string]$Arg = '', [int]$Wait = 0)
$user = (Get-CimInstance Win32_ComputerSystem).UserName
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$a = New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"C:\pi5setup\gpudpi\$Script`" $Arg"
$n = 'TypixUiTest_' + [IO.Path]::GetFileNameWithoutExtension($Script)
Register-ScheduledTask -TaskName $n -Action $a -Force -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest) | Out-Null
Start-ScheduledTask -TaskName $n
if ($Wait) { Start-Sleep $Wait; Unregister-ScheduledTask -TaskName $n -Confirm:$false }
