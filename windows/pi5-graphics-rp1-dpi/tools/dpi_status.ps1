# SPDX-License-Identifier: BSD-2-Clause-Patent
# Read the RP1 DPI target state from Pi5Graphics through the driver-private
# PI5_DISPLAY_STATUS escape (184 bytes, magic 'P5DI', version 3). Two samples
# one second apart give the measured refresh rate. Read only. UNTESTED.
param([int]$IntervalMs = 1000)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Pi5Kmt {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct OpenByName { [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        public uint hAdapter; public uint LuidLow; public int LuidHigh; public uint VidPnSourceId; }
    [StructLayout(LayoutKind.Sequential)]
    public struct Escape { public uint hAdapter, hDevice; public int Type; public uint Flags;
        public IntPtr pPrivateDriverData; public uint PrivateDriverDataSize; public uint hContext; }
    [DllImport("gdi32.dll")] public static extern int D3DKMTOpenAdapterFromGdiDisplayName(ref OpenByName o);
    [DllImport("gdi32.dll")] public static extern int D3DKMTEscape(ref Escape e);
    [DllImport("gdi32.dll")] public static extern int D3DKMTCloseAdapter(ref uint h);
    [StructLayout(LayoutKind.Sequential)]
    public struct AdapterInfo { public uint hAdapter; public uint LuidLow; public int LuidHigh; public uint NumOfSources; public int Precise; }
    [StructLayout(LayoutKind.Sequential)]
    public struct EnumAdapters2 { public uint NumAdapters; public IntPtr pAdapters; }
    [DllImport("gdi32.dll")] public static extern int D3DKMTEnumAdapters2(ref EnumAdapters2 e);
    public static uint[] Query(string display) {
        var o = new OpenByName { DeviceName = display };
        if (D3DKMTOpenAdapterFromGdiDisplayName(ref o) != 0) return null;
        try { return QueryHandle(o.hAdapter); } finally { uint h = o.hAdapter; D3DKMTCloseAdapter(ref h); }
    }
    // Session 0 (SSH) has no GDI display names: walk every WDDM adapter instead.
    public static uint[] QueryAll() {
        var e = new EnumAdapters2();
        if (D3DKMTEnumAdapters2(ref e) != 0 || e.NumAdapters == 0) return null;
        int sz = Marshal.SizeOf(typeof(AdapterInfo));
        e.pAdapters = Marshal.AllocHGlobal(sz * (int)e.NumAdapters);
        try {
            if (D3DKMTEnumAdapters2(ref e) != 0) return null;
            uint[] found = null;
            for (int i = 0; i < e.NumAdapters; i++) {
                var a = (AdapterInfo)Marshal.PtrToStructure(e.pAdapters + i * sz, typeof(AdapterInfo));
                var r = found == null ? QueryHandle(a.hAdapter) : null;
                if (r != null && r[0] == 0x50354449) found = r;
                uint h = a.hAdapter; D3DKMTCloseAdapter(ref h);
            }
            return found;
        } finally { Marshal.FreeHGlobal(e.pAdapters); }
    }
    static uint[] QueryHandle(uint hAdapter) {
        var o = new OpenByName { hAdapter = hAdapter };
        IntPtr buf = Marshal.AllocHGlobal(184);
        try {
            for (int i = 0; i < 184; i++) Marshal.WriteByte(buf, i, 0);
            Marshal.WriteInt32(buf, 0, 0x50354449); Marshal.WriteInt32(buf, 4, 3);
            var e = new Escape { hAdapter = o.hAdapter, Type = 0, pPrivateDriverData = buf, PrivateDriverDataSize = 184 };
            if (D3DKMTEscape(ref e) != 0) return null;
            var r = new uint[46]; for (int i = 0; i < 46; i++) r[i] = (uint)Marshal.ReadInt32(buf, i * 4); return r;
        } finally { Marshal.FreeHGlobal(buf); }
    }
}
'@
$name = $null; $a = $null
foreach ($n in 1..4) { $a = [Pi5Kmt]::Query("\\.\DISPLAY$n"); if ($a -and $a[0] -eq 0x50354449) { $name = "\\.\DISPLAY$n"; break } }
if (!$name) { $a = [Pi5Kmt]::QueryAll(); if ($a) { $name = 'enum' } }
if (!$name) { 'No Pi5Graphics adapter answered the PI5_DISPLAY_STATUS escape (driver not active?)'; exit 1 }
Start-Sleep -Milliseconds $IntervalMs
$b = if ($name -eq 'enum') { [Pi5Kmt]::QueryAll() } else { [Pi5Kmt]::Query($name) }
$hz = if ($b) { ($b[6] - $a[6]) * 1000.0 / $IntervalMs } else { 0 }
function Hx($v) { '0x{0:X8}' -f $v }
[pscustomobject]@{
    Display = $name; Owned = $b[3]; Fault = $b[4]; TargetId = $b[20]
    FlagMode = $b[5]; Frames = $b[6]; MeasuredHz = [math]::Round($hz, 2); VsyncNotified = $b[7]; Polls = $b[10]
    VsyncEnabled = $b[22]; ControlCalls = $b[21]; Presents = $b[38]
    Mode = "$($b[16])x$($b[17]) pitch $($b[18]) pixclk $($b[23]) Hz"
    DpiAddress = Hx(([uint64]$b[9] -shl 32) -bor $b[8]); DriverScanout = Hx(([uint64]$b[35] -shl 32) -bor $b[34])
    PostFramebufferLow = Hx($b[19]); DpiCtrl = Hx($b[12]); DpiStatus = Hx($b[13]); IrqEnable = Hx($b[14]); IrqFlags = Hx($b[15])
    Stride = $b[24]; Visible = Hx($b[25]); Sync = Hx($b[26]); Back = Hx($b[27]); Front = Hx($b[28]); Panics = Hx($b[29])
    Qos = Hx($b[30]); Omask = Hx($b[31]); Underflows = $b[32]; PollUs = $b[33]; Rp1ChipId = Hx($b[41])
    Samples = ($b[42..45] | ForEach-Object { Hx($_) }) -join ' '
}
