# Arm the next boot's one-shot USB power-domain experiment of firmware 0005 ("usb2arm"), or show its log.
# Run elevated on the CM5 under Windows. -Boot is the root of the mounted PI5BOOT FAT partition
# (the volume holding RPI_EFI.fd), e.g. P:\
#   usbpwr_arm.ps1 -Boot P:\ -Mode 4     # read-only mailbox GETs on the next boot
#   usbpwr_arm.ps1 -Boot P:\ -Mode 1     # Linux-style power on (no wait bit) + polling
#   usbpwr_arm.ps1 -Boot P:\ -Show       # log tail, arm-file state, UsbHcdPowerStatus of this boot
#   usbpwr_arm.ps1 -Boot P:\ -Disarm
# The firmware deletes USBPWR.ARM before it touches the mailbox, so a hang never repeats.
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Boot, [ValidateRange(1, 4)][int]$Mode = 0,
      [switch]$Show, [switch]$Disarm, [switch]$LogEveryBoot)
$ErrorActionPreference = 'Stop'
if (!(Test-Path (Join-Path $Boot 'RPI_EFI.fd'))) { throw "$Boot does not hold RPI_EFI.fd" }
$arm = Join-Path $Boot 'USBPWR.ARM'; $log = Join-Path $Boot 'USBPWR.LOG'
if ($Disarm) { Remove-Item $arm -ErrorAction SilentlyContinue; 'disarmed'; exit 0 }
if ($LogEveryBoot -and !(Test-Path $log)) { New-Item $log -ItemType File | Out-Null }
if ($Mode) {
    [IO.File]::WriteAllText($arm, "$Mode`r`n", [Text.Encoding]::ASCII)
    "armed mode $Mode for the next boot ($arm)"
}
if ($Show -or !$Mode) {
    "arm file: " + $(if (Test-Path $arm) { (Get-Content $arm -Raw).Trim() } else { 'none' })
    if (Test-Path $log) { '--- USBPWR.LOG (last 40 lines)'; Get-Content $log -Tail 40 } else { 'no USBPWR.LOG' }
    Add-Type -Namespace U -Name V -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
public static extern uint GetFirmwareEnvironmentVariableExW(string n, string g, byte[] b, uint s, out uint a);
'@
    $b = New-Object byte[] 64; $attr = 0
    $n = [U.V]::GetFirmwareEnvironmentVariableExW('UsbHcdPowerStatus', '{677a7ac5-7d92-4288-8bf0-97048102d11c}', $b, 64, [ref]$attr)
    if ($n -ge 4) { 'UsbHcdPowerStatus: ' + ((0..($n / 4 - 1)) | ForEach-Object { '0x{0:X8}' -f [BitConverter]::ToUInt32($b, $_ * 4) }) -join ' ' }
    else { 'UsbHcdPowerStatus not readable (needs an elevated shell with SeSystemEnvironmentPrivilege enabled)' }
}
