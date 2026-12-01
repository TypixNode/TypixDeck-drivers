# SPDX-License-Identifier: BSD-2-Clause-Patent
# Install the TypixDeck RP1 DPI build of Pi5Graphics on the target (elevated).
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Dir C:\pi5setup\gpudpi\pkg
#
# Re-signs the three binaries and a fresh catalog with the local test
# certificate (same certificates as the Wi-Fi / USB bring-up), then
# pnputil /add-driver /install. ACPI\RPI1001\0 is expected to be DISABLED
# (problem 22) before and after: installing never starts the adapter, and the
# INF sets Parameters\BootGate=1 so even an enabled device is refused until
# arm.ps1 opens the gate for the current boot only. UNTESTED on hardware.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Dir,
    [string[]]$CertSubject = @('CN=CM5 Test Driver Signing', 'CN=CYW43455 Test Driver Signing'),
    [string]$LogDir = 'C:\pi5setup\gpudpi'
)
$ErrorActionPreference = 'Stop'
$id = 'ACPI\RPI1001\0'
New-Item $LogDir -ItemType Directory -Force | Out-Null
$log = Join-Path $LogDir 'install.log'
function L([string]$m) { "$(Get-Date -Format s) $m" | Tee-Object -FilePath $log -Append | Out-Null }

$Dir = (Resolve-Path $Dir).Path
$inf = Join-Path $Dir 'pi5graphics.inf'
if (!(Test-Path $inf)) { throw "Missing $inf" }
if ((Get-Content $inf -Raw -Encoding Unicode) -notmatch 'TypixDeck RP1 DPI') { throw 'This is not the TypixDeck DPI build of pi5graphics.inf.' }
if ((bcdedit /enum '{current}' | Out-String) -notmatch 'testsigning\s+Yes') { throw 'Test signing is off.' }
$dev = Get-PnpDevice -InstanceId $id -ErrorAction Stop
$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode).Data
L "before: $id status=$($dev.Status) problem=$problem"
if ($problem -ne 22) { throw "$id is not disabled (problem=$problem). Disable it first: pnputil /disable-device $id" }

$cert = $null
foreach ($s in $CertSubject) { if (!$cert) { $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq $s | Select-Object -First 1 } }
if (!$cert) { throw 'No test signing certificate in LocalMachine\My.' }
L "certificate $($cert.Subject) $($cert.Thumbprint)"
foreach ($f in 'Pi5Graphics.sys', 'Pi5GraphicsPower.sys', 'Pi5D3D.dll') {
    $p = Join-Path $Dir $f
    L ("$f sha256 before signing " + (Get-FileHash $p -Algorithm SHA256).Hash)
    $r = Set-AuthenticodeSignature $p -Certificate $cert -HashAlgorithm SHA256
    L "sign $f : $($r.Status)"
}
Remove-Item (Join-Path $Dir 'pi5graphics.cat'), (Join-Path $Dir '*.pdb'), (Join-Path $Dir '*.ilk') -ErrorAction SilentlyContinue
$tmp = Join-Path $env:TEMP 'pi5graphics.cat'
New-FileCatalog -Path $Dir -CatalogFilePath $tmp -CatalogVersion 2.0 | Out-Null
Move-Item $tmp (Join-Path $Dir 'pi5graphics.cat') -Force
$r = Set-AuthenticodeSignature (Join-Path $Dir 'pi5graphics.cat') -Certificate $cert -HashAlgorithm SHA256
L "sign cat: $($r.Status)"

L "pnputil /add-driver $inf /install"
pnputil /add-driver $inf /install | Out-String | ForEach-Object { L $_ }
Start-Sleep 3
$problem = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_ProblemCode).Data
$ver = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_DriverVersion).Data
$gate = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Pi5Graphics\Parameters' -ErrorAction SilentlyContinue).BootGate
L "after: problem=$problem driverVersion=$ver BootGate=$gate"
"$id problem=$problem driver=$ver BootGate=$gate (expected 22 / 0.1.0.116x / 1)"
