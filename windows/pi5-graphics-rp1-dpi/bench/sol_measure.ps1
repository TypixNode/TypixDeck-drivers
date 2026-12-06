$Dir='C:\pi5setup\gpudpi'
function J { $a=(powershell -NoProfile -ExecutionPolicy Bypass -File $Dir\ddi_status.ps1 | Out-String); [int](([regex]'JobsSubmitted\s*:\s*(\d+)').Match($a).Groups[1].Value), [int](([regex]'Present\s*:\s*(\d+)').Match($a).Groups[1].Value), [int](([regex]'SkippedDraws\s*:\s*(\d+)').Match($a).Groups[1].Value) }
$p = Get-Process Solitaire* -ErrorAction SilentlyContinue | Select-Object -First 1
if (!$p) { 'solitaire not running'; Get-Process | Sort-Object StartTime -Descending -ErrorAction SilentlyContinue | Select-Object -First 5 Name,Id | Format-Table -AutoSize; exit }
"proc $($p.Name) $($p.Id) pi5d3d=$([bool]($p.Modules.ModuleName -contains 'Pi5D3D.dll')) d3d11=$([bool]($p.Modules.ModuleName -contains 'd3d11.dll'))"
$a = J; $c0 = $p.TotalProcessorTime.TotalSeconds; $t0 = Get-Date
$s = (Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples 20).CounterSamples | Measure-Object CookedValue -Average
$p.Refresh(); $b = J; $el = ((Get-Date)-$t0).TotalSeconds
"seconds=$([math]::Round($el,1)) jobs/s=$([math]::Round(($b[0]-$a[0])/$el,1)) flips/s=$([math]::Round(($b[1]-$a[1])/$el,1)) skipped+=$($b[2]-$a[2]) proc_cpu_pct_one_core=$([math]::Round(($p.TotalProcessorTime.TotalSeconds-$c0)/$el*100,1)) total_cpu=$([math]::Round($s.Average,1))"
