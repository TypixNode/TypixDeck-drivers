# Interactive session: move + repaint a window for N seconds, sample dwm/total CPU.
param([int]$Seconds=20,[string]$Out='C:\pi5setup\gpudpi\bench\move.csv',[string]$Tag='x')
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$job = Start-Job -ArgumentList $Seconds -ScriptBlock { param($s)
  Start-Sleep 2
  $c = Get-Counter '\Process(dwm)\% Processor Time','\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples ($s-4)
  $d = $c.CounterSamples | Where-Object Path -like '*process(dwm)*' | Measure-Object CookedValue -Average
  $t = $c.CounterSamples | Where-Object Path -like '*processor(_total)*' | Measure-Object CookedValue -Average
  "{0:N1},{1:N1}" -f $d.Average,$t.Average }
$f = New-Object Windows.Forms.Form; $f.Text='TypixDeck move test'; $f.Width=420; $f.Height=320; $f.StartPosition='Manual'; $f.TopMost=$true
$f.Left=0; $f.Top=0; $f.BackColor=[Drawing.Color]::SteelBlue
$lbl = New-Object Windows.Forms.Label; $lbl.Dock='Fill'; $lbl.Font=New-Object Drawing.Font('Segoe UI',28); $lbl.ForeColor='White'; $f.Controls.Add($lbl)
$sw=[Diagnostics.Stopwatch]::StartNew(); $frames=0
$t = New-Object Windows.Forms.Timer; $t.Interval=15
$t.Add_Tick({ $e=$sw.Elapsed.TotalSeconds; $f.Left=[int](300+300*[math]::Sin($e*2)); $f.Top=[int](220+200*[math]::Cos($e*1.3)); $script:frames++
  $lbl.Text = "frame $script:frames"; if ($e -ge $Seconds) { $t.Stop(); $f.Close() } })
$f.Add_Shown({ $t.Start() }); [Windows.Forms.Application]::Run($f)
$cpu = Receive-Job $job -Wait -AutoRemoveJob
"$Tag,$frames,$([math]::Round($frames/$sw.Elapsed.TotalSeconds,1)),$cpu" | Out-File $Out -Append -Encoding ascii
