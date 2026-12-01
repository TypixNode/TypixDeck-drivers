param([string]$Aumid)
Start-Process explorer.exe -ArgumentList "shell:AppsFolder\$Aumid"
