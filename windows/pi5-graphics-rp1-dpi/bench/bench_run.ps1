# Runs inside the interactive session (scheduled task without trigger).
param([string]$Dir='C:\pi5setup\gpudpi\bench',[int]$Seconds=20)
$res="$Dir\results.csv"; $mon="$Dir\monitor.csv"; $log="$Dir\run.log"
Remove-Item $res,$mon,$log -ErrorAction SilentlyContinue
"adapter,mode,description,featurelevel,seconds,frames,fps,avg_ms,p95_ms,draws_per_s,mpix_per_s,cpu_s,cpu_pct_one_core" | Out-File $res -Encoding ascii
"config,samples,total_cpu_pct,bench_gpu3d_pct_max_engine,dwm_gpu3d_pct,jobs_before,jobs_after" | Out-File $mon -Encoding ascii
function Jobs { try { (& powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\ddi_status.ps1 | Select-Object -ExpandProperty JobsSubmitted) } catch { -1 } }
foreach ($cfg in @(@('hw','offscreen'),@('warp','offscreen'),@('hw','onscreen'),@('warp','onscreen'))) {
  $name="$($cfg[0])-$($cfg[1])"; "$(Get-Date -Format s) start $name" | Out-File $log -Append
  $j0 = Jobs
  $p = Start-Process "$Dir\gpubench.exe" -ArgumentList $cfg[0],$cfg[1],$Seconds,"$res" -PassThru -WindowStyle Hidden
  $cpu=@(); $g=@(); $d=@(); $dwm=(Get-Process dwm -ErrorAction SilentlyContinue).Id
  Start-Sleep 2
  while (!$p.HasExited) {
    $s = Get-Counter '\Processor(_Total)\% Processor Time','\GPU Engine(*engtype_3D)\Utilization Percentage' -ErrorAction SilentlyContinue
    if ($s) {
      $cpu += ($s.CounterSamples | Where-Object Path -like '*processor(_total)*').CookedValue
      $eng = $s.CounterSamples | Where-Object InstanceName -like "pid_$($p.Id)_*"
      $g += (($eng | Measure-Object CookedValue -Maximum).Maximum + 0)
      $d += ((($s.CounterSamples | Where-Object InstanceName -like "pid_$($dwm)_*") | Measure-Object CookedValue -Sum).Sum + 0)
    }
  }
  $j1 = Jobs
  $avg = { param($a) if ($a.Count) { [math]::Round(($a | Measure-Object -Average).Average,1) } else { '' } }
  "$name,$($cpu.Count),$(& $avg $cpu),$(& $avg $g),$(& $avg $d),$j0,$j1" | Out-File $mon -Append -Encoding ascii
  "$(Get-Date -Format s) end $name exit=$($p.ExitCode)" | Out-File $log -Append
  Start-Sleep 3
}
"$(Get-Date -Format s) all done" | Out-File $log -Append
