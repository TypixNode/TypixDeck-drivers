# SPDX-License-Identifier: BSD-2-Clause-Patent
# 桌面「GPU 切換」捷徑執行的程式（要系統管理員權限）。
# - 目前是 CPU（Basic Display）：確認後用 arm.ps1 啟用 V3D、重啟 DWM，
#   再跳出倒數視窗；按「保留」才留下 GPU，倒數結束沒按（例如畫面黑了看不到）
#   就自動切回 CPU。arm.ps1 的看門狗是第二道保險（程式本身掛掉時）。
# - 目前是 GPU：確認後用 disarm.ps1 切回 CPU。
# 重開機後一律回到 CPU（arm.ps1 的閘門是揮發性的，restore.ps1 開機時停用 V3D）。
param([string]$Dir = 'C:\pi5setup\gpudpi', [int]$KeepSeconds = 30)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (!$me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

$title = 'GPU 切換'
$id = 'ACPI\RPI1001\0'
$log = Join-Path $Dir 'toggle.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Out-File $log -Append -Encoding utf8 }
function Ask([string]$text) {
    [System.Windows.Forms.MessageBox]::Show($text, $title, 'YesNo', 'Question') -eq 'Yes'
}
function Info([string]$text, [string]$icon = 'Information') {
    [System.Windows.Forms.MessageBox]::Show($text, $title, 'OK', $icon) | Out-Null
}
function Run([string]$script, [string]$extra = '') {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Dir $script) $extra.Split(' ', [StringSplitOptions]::RemoveEmptyEntries) 2>&1 | Out-String
}
function ToCpu {
    $o = Run 'disarm.ps1'; L "disarm: $($o.Trim())"
}

$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode).Data
if ($problem -eq 0) {
    if (Ask "現在用的是 GPU（Pi 5 V3D）。`n`n要切回 CPU 顯示（Basic Display）嗎？") {
        L 'user: GPU -> CPU'
        ToCpu
        Info '已切回 CPU 顯示。'
    }
    exit
}

if (!(Ask "現在用的是 CPU 顯示（Basic Display）。`n`n要啟用 GPU（Pi 5 V3D）嗎？`n`n• 畫面會黑幾秒，約 40 秒內完成。`n• 之後會問你畫面是否正常；$KeepSeconds 秒內沒按「保留」就自動切回 CPU。`n• 重開機後一律回到 CPU。")) { exit }
L 'user: CPU -> GPU'

# 進度提示（重啟 DWM 前關掉）
$busy = New-Object System.Windows.Forms.Form -Property @{
    Text = $title; Width = 380; Height = 120; TopMost = $true; StartPosition = 'CenterScreen'
    FormBorderStyle = 'FixedDialog'; ControlBox = $false
}
$busy.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = '正在啟用 GPU，請稍候…'; AutoSize = $false; Dock = 'Fill'; TextAlign = 'MiddleCenter'
    Font = New-Object System.Drawing.Font('Microsoft JhengHei UI', 11)
}))
$busy.Show(); [System.Windows.Forms.Application]::DoEvents()

# 看門狗給 180 秒：涵蓋 arm 的 20 秒、DWM 重啟、倒數視窗
$o = Run 'arm.ps1' '-TimeoutSec 180'
L "arm: $($o.Trim())"
$tok = ([regex]'token=([0-9a-f]+) problem=(\d+)').Match($o)
if (!$tok.Success -or $tok.Groups[2].Value -ne '0') {
    $busy.Close()
    ToCpu
    Info "GPU 啟用失敗，已切回 CPU。`n`n記錄：$Dir\arm.log" 'Warning'
    exit
}
$token = $tok.Groups[1].Value
Run 'heartbeat.ps1' "-Token $token" | Out-Null
$busy.Close(); [System.Windows.Forms.Application]::DoEvents()

# DWM 重啟後才會改用 V3D 合成
Start-Sleep 2
Get-Process dwm -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 12
Run 'heartbeat.ps1' "-Token $token" | Out-Null

# 倒數確認
$script:left = $KeepSeconds
$script:keep = $false
$f = New-Object System.Windows.Forms.Form -Property @{
    Text = $title; Width = 420; Height = 190; TopMost = $true; StartPosition = 'CenterScreen'
    FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false
}
$font = New-Object System.Drawing.Font('Microsoft JhengHei UI', 11)
$lbl = New-Object System.Windows.Forms.Label -Property @{ Left = 16; Top = 16; Width = 380; Height = 60; Font = $font }
$bKeep = New-Object System.Windows.Forms.Button -Property @{ Text = '保留 GPU'; Left = 90; Top = 90; Width = 110; Height = 36; Font = $font }
$bBack = New-Object System.Windows.Forms.Button -Property @{ Text = '切回 CPU'; Left = 220; Top = 90; Width = 110; Height = 36; Font = $font }
$bKeep.Add_Click({ $script:keep = $true; $f.Close() })
$bBack.Add_Click({ $f.Close() })
$f.Controls.AddRange(@($lbl, $bKeep, $bBack))
$f.AcceptButton = $bKeep
$upd = { $lbl.Text = "GPU 已啟用。畫面正常嗎？`n$($script:left) 秒後自動切回 CPU。" }
& $upd
$t = New-Object System.Windows.Forms.Timer -Property @{ Interval = 1000 }
$t.Add_Tick({ $script:left--; & $upd; if ($script:left -le 0) { $f.Close() } })
$t.Start(); $f.ShowDialog() | Out-Null; $t.Stop()

if ($script:keep) {
    # 移除 token 讓看門狗自行結束；restore 開機工作保留（重開機回 CPU）
    Remove-Item (Join-Path $Dir 'armed.token'), (Join-Path $Dir 'heartbeat.txt') -ErrorAction SilentlyContinue
    Stop-ScheduledTask -TaskName TypixGpuDpiWatchdog -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName TypixGpuDpiWatchdog -Confirm:$false -ErrorAction SilentlyContinue
    L 'user kept GPU until reboot'
    Info 'GPU 已保留，會一直用到下次重開機。'
} else {
    L 'not kept (timeout or user): back to CPU'
    ToCpu
    Info '已切回 CPU 顯示。'
}
