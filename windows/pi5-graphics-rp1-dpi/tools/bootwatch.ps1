# SPDX-License-Identifier: BSD-2-Clause-Patent
# Startup task registered by bootarm.ps1 (TypixGpuDpiBootWatch, SYSTEM).
# Never reboots. Always unregisters itself when it finishes.
#  - If the driver's gate record says the one-shot opened the gate on THIS
#    boot: dead-man switch. heartbeat.ps1 -Token <token> must refresh
#    heartbeat.txt at least every -TimeoutSec (the first one counted from this
#    task's start); otherwise disable the adapter (Basic Display takes over).
#    Ends quietly when disarm.ps1 removes armed.token.
#  - Otherwise (gate closed, driver not loaded, a later boot): restore the
#    known-good state at once.
param([Parameter(Mandatory)][string]$Token, [int]$TimeoutSec = 300, [string]$Dir = 'C:\pi5setup\gpudpi')
$id = 'ACPI\RPI1001\0'
$log = Join-Path $Dir 'bootwatch.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Out-File $log -Append -Encoding utf8 }
$tokenFile = Join-Path $Dir 'armed.token'
$hb = Join-Path $Dir 'heartbeat.txt'
$start = Get-Date
function Restore([string]$why) {
    L "restore: $why"
    $job = Start-Job { pnputil /disable-device 'ACPI\RPI1001\0' 2>&1 | Out-String }
    if (Wait-Job $job -Timeout 90) { L (Receive-Job $job) } else { L 'pnputil did not return within 90 s' }
    try {
        $base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Services\Pi5Graphics\Parameters', $true)
        if ($base) {
            if ($base.GetSubKeyNames() -contains 'Session') { $base.DeleteSubKeyTree('Session') }
            $base.DeleteValue('EnableOnce', $false); $base.Close()
        }
        Remove-Item (Join-Path $env:SystemRoot 'Pi5GpuEnableOnce.flag') -ErrorAction SilentlyContinue
    } catch { L "registry cleanup failed: $_" }
    Remove-Item $tokenFile -ErrorAction SilentlyContinue
    $p = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode -ErrorAction SilentlyContinue).Data
    L "problem after disable: $p (22 = disabled)"
    Unregister-ScheduledTask -TaskName TypixGpuDpiBootWatch -Confirm:$false -ErrorAction SilentlyContinue
    L 'task removed'
}
L "boot start, token=$Token timeout=$TimeoutSec"
$gate = $null
for ($i = 0; $i -lt 18 -and !$gate; $i++) {
    $gate = (Get-ItemProperty 'HKLM:\HARDWARE\Pi5DisplayDiagnostics' -ErrorAction SilentlyContinue).Gate
    if (!$gate) { Start-Sleep 5 }
}
$open = 0; $once = 0
if ($gate) {
    $open = [BitConverter]::ToUInt32($gate, 12)
    if ($gate.Length -ge 20) { $once = [BitConverter]::ToUInt32($gate, 16) }
}
L "gate record: $(if ($gate) { ($gate | ForEach-Object { '{0:X2}' -f $_ }) -join '' } else { 'none' }) open=$open once=$once"
if ($open -ne 1 -or $once -ne 1) { Restore 'gate not opened by the one-shot on this boot'; exit 0 }
L 'one-shot boot: dead-man switch running'
while ($true) {
    $current = Get-Content $tokenFile -Raw -ErrorAction SilentlyContinue
    if (!$current -or $current.Trim() -ne $Token) {
        L 'token gone (disarmed): ending'
        Unregister-ScheduledTask -TaskName TypixGpuDpiBootWatch -Confirm:$false -ErrorAction SilentlyContinue
        exit 0
    }
    $last = $start
    if ((Test-Path $hb) -and ((Get-Content $hb -Raw -ErrorAction SilentlyContinue) -match [regex]::Escape($Token))) {
        $t = (Get-Item $hb).LastWriteTime; if ($t -gt $last) { $last = $t }
    }
    if (((Get-Date) - $last).TotalSeconds -gt $TimeoutSec) { break }
    Start-Sleep 5
}
Restore "no heartbeat for $TimeoutSec s"
