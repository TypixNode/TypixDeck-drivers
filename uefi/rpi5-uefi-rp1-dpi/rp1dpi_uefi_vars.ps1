# Read the RP1 DPI firmware diagnostics (Rp1DpiStatus) and the display mode (Rp1DpiMode)
# from Windows, optionally change the mode.  Run in an elevated PowerShell on the CM5.
# Rp1DpiStatus layout: version 1 = 96 bytes; version 2 = 152 bytes (backlight block at offset 96).
#
#   .\rp1dpi_uefi_vars.ps1                 # show mode + last DPI bring-up status
#   .\rp1dpi_uefi_vars.ps1 -SetMode 1      # 0 HDMI, 1 Auto, 2 RP1 DPI  (UNVERIFIED: the
#                                          #  Pi UEFI may not persist runtime SetVariable)
param([ValidateSet(0,1,2)][int]$SetMode = -1)

$guid = '{677a7ac5-7d92-4288-8bf0-97048102d11c}'   # gRpiPlatformFormSetGuid

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Fw {
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
  public static extern uint GetFirmwareEnvironmentVariableExW(string name, string guid, byte[] buf, uint size, out uint attr);
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
  public static extern bool SetFirmwareEnvironmentVariableExW(string name, string guid, byte[] buf, uint size, uint attr);
  [DllImport("advapi32.dll", SetLastError=true)]
  static extern bool OpenProcessToken(IntPtr h, uint acc, out IntPtr tok);
  [DllImport("advapi32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
  static extern bool LookupPrivilegeValue(string sys, string name, out long luid);
  [StructLayout(LayoutKind.Sequential, Pack=1)]
  struct TP { public int Count; public long Luid; public int Attr; }
  [DllImport("advapi32.dll", SetLastError=true)]
  static extern bool AdjustTokenPrivileges(IntPtr tok, bool all, ref TP st, int len, IntPtr p, IntPtr r);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  public static void Enable() {
    IntPtr tok; OpenProcessToken(GetCurrentProcess(), 0x28, out tok);
    TP tp = new TP(); tp.Count = 1; tp.Attr = 2;
    LookupPrivilegeValue(null, "SeSystemEnvironmentPrivilege", out tp.Luid);
    AdjustTokenPrivileges(tok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
  }
}
'@
[Fw]::Enable()

function Get-FwVar([string]$name) {
  $buf = New-Object byte[] 4096; $attr = 0
  $n = [Fw]::GetFirmwareEnvironmentVariableExW($name, $guid, $buf, $buf.Length, [ref]$attr)
  if ($n -eq 0) { return $null }
  return ,($buf[0..($n-1)])
}

if ($SetMode -ge 0) {
  # NV + BS + RT = 7
  $ok = [Fw]::SetFirmwareEnvironmentVariableExW('Rp1DpiMode', $guid, [byte[]]@([byte]$SetMode), 1, 7)
  "SetVariable Rp1DpiMode=$SetMode -> $ok (err $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))"
}

$m = Get-FwVar 'Rp1DpiMode'
$names = @{0='HDMI';1='Auto';2='RP1 DPI'}
if ($m) { "Rp1DpiMode   = $($m[0]) ($($names[[int]$m[0]]))" } else { 'Rp1DpiMode   = (not present: firmware without the DPI patch?)' }

$d = Get-FwVar 'Rp1DpiStatus'
if (-not $d) { 'Rp1DpiStatus = (not present: DPI was not attempted this boot)'; return }
$b = [byte[]]$d
function U32($o) { [BitConverter]::ToUInt32($b, $o) }
function U64($o) { [BitConverter]::ToUInt64($b, $o) }
$stages = @{1='locate RP1';2='VIDEO_OUT_CFG id';3='fb alloc';4='PLL/CLK_DPI';5='pin mux';6='wait idle';7='RUNNING'}
'Rp1DpiStatus (v{0}): stage {1} = {2}, EFI status 0x{3:X}' -f (U32 0), (U32 4), $stages[[int](U32 4)], (U64 8)
'  RP1 BAR1      0x{0:X}   framebuffer 0x{1:X}' -f (U64 16), (U64 24)
'  VOCFG id      0x{0:X8} (expect 564F4346)' -f (U32 32)
'  PLL_VIDEO     CS 0x{0:X8} (bit31 lock) PWR 0x{1:X} FBDIV {2}+{3}/2^24 PRIM 0x{4:X8}' -f (U32 36), (U32 40), (U32 44), (U32 48), (U32 52)
'  CLK_DPI       CTRL 0x{0:X8} DIV {1} SEL 0x{2:X}' -f (U32 56), (U32 60), (U32 64)
'  VOCFG SEL     0x{0:X}' -f (U32 68)
'  DPI           CTRL 0x{0:X8} STATUS 0x{1:X8} IRQ_FLAGS 0x{2:X8} (bit1 underflow) PANICS 0x{3:X8}' -f (U32 72), (U32 76), (U32 80), (U32 84)
'  GPIO0 CTRL    0x{0:X8}  GPIO25 CTRL 0x{1:X8} (funcsel [4:0] should be 1)' -f (U32 88), (U32 92)
if ((U32 0) -lt 2 -or $b.Length -lt 152) { '  (version 1 layout: no backlight fields)'; return }
$blModes = @{0='untouched';1='GPIO18 output high';2='PWM0 ch2';3='GPIO18 high (PWM failed)';4='FAILED'}
$g18 = U32 112; $out = U32 120; $oe = U32 124; $in = U32 128
'  Backlight     mode {0} = {1}, build percent {2}, EFI status 0x{3:X}' -f (U32 96), $blModes[[int](U32 96)], (U32 100), (U64 104)
'  GPIO18        CTRL 0x{0:X8} (funcsel {1}: 5 GPIO, 3 PWM0)  PAD 0x{2:X8}  RIO out={3} oe={4} in={5}' -f $g18, ($g18 -band 31), (U32 116), (($out -shr 18) -band 1), (($oe -shr 18) -band 1), (($in -shr 18) -band 1)
'  PWM0          GLOBAL 0x{0:X8} (bit2 = ch2 on)  CH2 CTRL 0x{1:X8} RANGE {2} DUTY {3}  CLK_PWM0 CTRL 0x{4:X8}' -f (U32 132), (U32 136), (U32 140), (U32 144), (U32 148)
