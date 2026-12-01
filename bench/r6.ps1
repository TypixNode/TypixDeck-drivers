$B='C:\pi5setup\gpudpi\bench'
function Ddi($k){ $a=powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\ddi_status.ps1 | Out-String; ([regex]($k+'\s*:\s*(\S*)')).Match($a).Groups[1].Value }
$c0=Ddi 'CreateDevice'; Start-Sleep 15; "dwm " + ((Get-Process dwm | ForEach-Object Id) -join ',') + " CreateDevice $c0 -> $(Ddi 'CreateDevice') Fault=$(Ddi 'Fault')"
$before=Get-Date
foreach($app in @(@('Solitaire','Microsoft.MicrosoftSolitaireCollection_8wekyb3d8bbwe!App'),@('CalculatorApp','Microsoft.WindowsCalculator_8wekyb3d8bbwe!App'),@('Notepad','Microsoft.WindowsNotepad_8wekyb3d8bbwe!App'))){
  Get-Process $app[0] -ErrorAction SilentlyContinue | Stop-Process -Force
  powershell -NoProfile -ExecutionPolicy Bypass -File $B\app_start.ps1 -Aumid $app[1] | Out-Null
  Start-Sleep 25
  $p=Get-Process $app[0] -ErrorAction SilentlyContinue | Select-Object -First 1
  if($p){ $c=$p.TotalProcessorTime.TotalSeconds; Start-Sleep 10; $p.Refresh(); "$($app[0]) running pi5d3d=$([bool]($p.Modules.ModuleName -contains 'Pi5D3D.dll')) cpu_pct_one_core=$([math]::Round(($p.TotalProcessorTime.TotalSeconds-$c)*10,1))" } else { "$($app[0]) NOT running" }
}
"crashes since start: " + ((Get-WinEvent -FilterHashtable @{LogName='Application';Id=1000;StartTime=$before} -ErrorAction SilentlyContinue | ForEach-Object { ([regex]'Faulting application name: ([^,]+)').Match($_.Message).Groups[1].Value }) -join ',')
"dwm after CreateDevice=$(Ddi 'CreateDevice') Fault=$(Ddi 'Fault')"
