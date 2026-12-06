param([string]$Dir='C:\pi5setup\gpudpi\bench')
$res="$Dir\api.csv"; $log="$Dir\probe.log"; Remove-Item $res,$log -ErrorAction SilentlyContinue
"api,result,detail" | Out-File $res -Encoding ascii
"$(Get-Date -Format s) probe" | Out-File $log -Append
$p = Start-Process "$Dir\apiprobe.exe" -ArgumentList 'probe',"$res" -PassThru -WindowStyle Hidden; $p.WaitForExit(120000) | Out-Null
foreach ($m in 'hw','sw') {
  "$(Get-Date -Format s) d2d $m" | Out-File $log -Append
  $p = Start-Process "$Dir\apiprobe.exe" -ArgumentList 'd2d',$m,20,"$res" -PassThru -WindowStyle Hidden
  Start-Sleep 2; $cpu=@()
  while (!$p.HasExited) { $s=Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction SilentlyContinue; if($s){$cpu+=$s.CounterSamples[0].CookedValue} }
  "d2d-$m-totalcpu,INFO,avg_total_cpu_pct=$([math]::Round(($cpu|Measure-Object -Average).Average,1)) samples=$($cpu.Count)" | Out-File $res -Append -Encoding ascii
  Start-Sleep 3
}
"$(Get-Date -Format s) done" | Out-File $log -Append
