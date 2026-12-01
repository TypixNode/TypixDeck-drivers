# SPDX-License-Identifier: BSD-2-Clause-Patent
# Read the PI5_DDI_STATUS escape (magic 'P5DD', 128 bytes, driver 0.1.0.1163+):
# how often dxgkrnl called each DDI, the last SetVidPnSourceAddress, and the
# V3D job fences. Works from session 0 (SSH) by enumerating WDDM adapters.
# Read only.
# Note (0.1.0.1171+): SkippedDraws/SkippedShaders stay 0 - the UMD no longer
# reports skips through an escape (that crashed the D3D11 runtime); skips are
# logged by the debug UMD in C:\ProgramData\Pi5GraphicsDiagnostics\umd-<pid>.txt.
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Pi5Ddi {
    [StructLayout(LayoutKind.Sequential)]
    public struct Escape { public uint hAdapter, hDevice; public int Type; public uint Flags;
        public IntPtr pPrivateDriverData; public uint PrivateDriverDataSize; public uint hContext; }
    [StructLayout(LayoutKind.Sequential)]
    public struct AdapterInfo { public uint hAdapter; public uint LuidLow; public int LuidHigh; public uint NumOfSources; public int Precise; }
    [StructLayout(LayoutKind.Sequential)]
    public struct EnumAdapters2 { public uint NumAdapters; public IntPtr pAdapters; }
    [DllImport("gdi32.dll")] public static extern int D3DKMTEnumAdapters2(ref EnumAdapters2 e);
    [DllImport("gdi32.dll")] public static extern int D3DKMTEscape(ref Escape e);
    [DllImport("gdi32.dll")] public static extern int D3DKMTCloseAdapter(ref uint h);
    public static uint[] Query() {
        var e = new EnumAdapters2();
        if (D3DKMTEnumAdapters2(ref e) != 0 || e.NumAdapters == 0) return null;
        int sz = Marshal.SizeOf(typeof(AdapterInfo));
        e.pAdapters = Marshal.AllocHGlobal(sz * (int)e.NumAdapters);
        IntPtr buf = Marshal.AllocHGlobal(128);
        try {
            if (D3DKMTEnumAdapters2(ref e) != 0) return null;
            uint[] found = null;
            for (int i = 0; i < e.NumAdapters; i++) {
                var a = (AdapterInfo)Marshal.PtrToStructure(e.pAdapters + i * sz, typeof(AdapterInfo));
                if (found == null) {
                    for (int b = 0; b < 128; b++) Marshal.WriteByte(buf, b, 0);
                    Marshal.WriteInt32(buf, 0, 0x50354444); Marshal.WriteInt32(buf, 4, 1);
                    var x = new Escape { hAdapter = a.hAdapter, Type = 0, pPrivateDriverData = buf, PrivateDriverDataSize = 128 };
                    if (D3DKMTEscape(ref x) == 0 && (uint)Marshal.ReadInt32(buf, 0) == 0x50354444) {
                        found = new uint[32]; for (int k = 0; k < 32; k++) found[k] = (uint)Marshal.ReadInt32(buf, k * 4);
                    }
                }
                uint h = a.hAdapter; D3DKMTCloseAdapter(ref h);
            }
            return found;
        } finally { Marshal.FreeHGlobal(e.pAdapters); Marshal.FreeHGlobal(buf); }
    }
}
'@
$r = [Pi5Ddi]::Query()
if (!$r) { 'No Pi5Graphics adapter answered the P5DD escape (driver not active or older than 0.1.0.1163)'; exit 1 }
$c = $r[2..17]
[pscustomobject]@{
    Present = $c[0]; PresentErrors = $c[10]; SetVidPnSourceAddress = $c[2]; SourceAddressErrors = $c[11]
    SubmitCommand = $c[3]; Render = $c[4]; CommitVidPn = $c[5]; CreateDevice = $c[6]; CreateAllocation = $c[7]
    VsyncOn = $c[8]; VsyncOff = $c[9]; Escapes = $c[12]; SkippedDraws = $c[13]
    SkippedShaders = ($r[26..31] | Where-Object { $_ } | ForEach-Object { '{0:x8}' -f $_ }) -join ' '
    LastSourceAddress = '0x{0:X}' -f (([uint64]$r[19] -shl 32) -bor $r[18]); LastSourceId = $r[20]; LastSourceFlags = '0x{0:X}' -f $r[21]
    JobsSubmitted = $r[22]; JobsCompleted = $r[23]; Fault = $r[24]; OnceConsumed = $r[25]
}
