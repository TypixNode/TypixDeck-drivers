param([string]$Tag='x',[int]$Minutes=2)
$ev = Get-WinEvent -FilterHashtable @{LogName='Application';StartTime=(Get-Date).AddMinutes(-$Minutes)} -ErrorAction SilentlyContinue | Where-Object { $_.Id -in 1000,1001,1002 }
"crash/hang events: " + (($ev | ForEach-Object { "$($_.Id):" + ([regex]'(?:Faulting application name|P1): ([^,\r\n]+)').Match($_.Message).Groups[1].Value }) -join ' ; ')
"procs: " + ((Get-Process SystemSettings,StartMenuExperienceHost,ShellExperienceHost,ShellHost -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)#$($_.Id)@$($_.StartTime.ToString('HH:mm:ss'))" }) -join ' ')
