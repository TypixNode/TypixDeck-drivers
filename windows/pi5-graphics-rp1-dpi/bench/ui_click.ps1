# SPDX-License-Identifier: BSD-2-Clause-Patent
# 測試 GpuToggle.ps1 用：在互動工作階段按「GPU 切換」視窗的按鈕（yes/no/ok/keep/back）。
param([string]$What)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -Namespace W -Name U -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
'@
$log = 'C:\pi5setup\gpudpi\click.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Out-File $log -Append -Encoding utf8 }
$id = @{ yes = 6; no = 7; ok = 2 }[$What]
if ($id) {  # 傳統 MessageBox：直接送 WM_COMMAND
    $h = [W.U]::FindWindow('#32770', 'GPU 切換')
    if ($h -eq [IntPtr]::Zero) { L "$What : no messagebox"; exit 1 }
    [W.U]::PostMessage($h, 0x111, [IntPtr]$id, [IntPtr]::Zero) | Out-Null
    L "$What : WM_COMMAND $id"; exit 0
}
$pat = @{ yes = '^(Yes|是)'; no = '^(No|否)'; ok = '^(OK|確定)'; keep = '^保留'; back = '^切回' }[$What]
$A = [System.Windows.Automation.AutomationElement]
$T = [System.Windows.Automation.TreeScope]
$C = [System.Windows.Automation.Condition]::TrueCondition
$win = $A::RootElement.FindAll($T::Children, $C) | ? { $_.Current.Name -eq 'GPU 切換' } | select -First 1
if (!$win) { L "$What : no window"; exit 1 }
$btn = $win.FindAll($T::Descendants, $C) | ? { $_.Current.Name -match $pat } | select -First 1
if (!$btn) { L "$What : no button (have: $(($win.FindAll($T::Descendants,$C) | % { $_.Current.Name }) -join '|'))"; exit 1 }
[W.U]::PostMessage([IntPtr]$btn.Current.NativeWindowHandle, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null  # BM_CLICK
L "$What : clicked '$($btn.Current.Name)'"
