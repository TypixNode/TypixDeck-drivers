param([string]$Dir='C:\pi5setup\gpudpi\bench')
$res="$Dir\d2d.csv"; Remove-Item $res -ErrorAction SilentlyContinue
foreach ($m in 'hw','sw') {
  $p = Start-Process "$Dir\apiprobe.exe" -ArgumentList 'd2d',$m,20,"$res" -PassThru -WindowStyle Hidden
  Start-Sleep 2; $cpu=@()
  while (!$p.HasExited) { $s=Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction SilentlyContinue; if($s){$cpu+=$s.CounterSamples[0].CookedValue} }
  "d2d-$m-totalcpu,INFO,avg_total_cpu_pct=$([math]::Round(($cpu|Measure-Object -Average).Average,1)) pid=$($p.Id)" | Out-File $res -Append -Encoding ascii
  Start-Sleep 2
}
"done" | Out-File "$Dir\d2d.done" -Encoding ascii
