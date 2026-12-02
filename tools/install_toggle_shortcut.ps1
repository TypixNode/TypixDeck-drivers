# SPDX-License-Identifier: BSD-2-Clause-Patent
# 在目前使用者桌面建立「GPU 切換」捷徑（以系統管理員身分執行 GpuToggle.ps1）。
param([string]$Dir = 'C:\pi5setup\gpudpi')
$desk = [Environment]::GetFolderPath('Desktop')
$lnk = Join-Path $desk 'GpuToggle.lnk'   # WScript.Shell 存不了非 ASCII 檔名，先用英文名再改名
$final = Join-Path $desk 'GPU 切換.lnk'
Remove-Item $final -ErrorAction SilentlyContinue
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut($lnk)
$s.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$s.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Dir\GpuToggle.ps1`""
$s.WorkingDirectory = $Dir
$s.IconLocation = "$env:SystemRoot\System32\dxdiag.exe,0"
$s.Description = '在 CPU 顯示與 GPU（Pi 5 V3D）之間切換；重開機後回到 CPU'
$s.Save()
# 捷徑旗標 SLDF_RUNAS_USER（位元組 0x15 的 0x20）：雙擊時要求系統管理員
$b = [IO.File]::ReadAllBytes($lnk); $b[0x15] = $b[0x15] -bor 0x20; [IO.File]::WriteAllBytes($lnk, $b)
Move-Item $lnk $final -Force
"created $final runas=$(([IO.File]::ReadAllBytes($final)[0x15] -band 0x20) -ne 0)"
