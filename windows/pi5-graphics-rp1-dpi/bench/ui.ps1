param([string]$What='settings')
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class K { [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  public static void Combo(byte a, byte b){ keybd_event(a,0,0,UIntPtr.Zero); if(b!=0){keybd_event(b,0,0,UIntPtr.Zero); keybd_event(b,0,2,UIntPtr.Zero);} keybd_event(a,0,2,UIntPtr.Zero);} }
'@
switch ($What) {
  'settings' { Start-Process 'ms-settings:display' }
  'start'    { [K]::Combo(0x5B,0) }          # Win
  'quick'    { [K]::Combo(0x5B,0x41) }       # Win+A
  'notify'   { [K]::Combo(0x5B,0x4E) }       # Win+N
  'esc'      { [K]::Combo(0x1B,0) }
  'closesettings' { Get-Process SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force }
}
