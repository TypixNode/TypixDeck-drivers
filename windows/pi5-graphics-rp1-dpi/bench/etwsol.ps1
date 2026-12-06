param([int]$SolPid)
$Etl='C:\pi5setup\gpudpi\etw\trace.etl'
$ev = Get-WinEvent -Path $Etl -Oldest -FilterXPath "*[System[Execution[@ProcessID=$SolPid]]]" -ErrorAction SilentlyContinue
"events for pid ${SolPid}: $($ev.Count)"
$ev | Group-Object { "{0}|{1}|{2}" -f $_.ProviderName.Replace('Microsoft-Windows-',''),$_.Id,$_.LevelDisplayName } | Sort-Object Count -Descending | Select-Object -First 40 | ForEach-Object {
  $e=$_.Group[-1]; $p=($e.Properties | Select-Object -First 8 | ForEach-Object { "$($_.Value)" }) -join ','
  "{0,5} {1} :: {2}" -f $_.Count,$_.Name,$p.Substring(0,[Math]::Min(200,$p.Length)) }
"--- last 30 events"
$ev | Select-Object -Last 30 | ForEach-Object { $p=($_.Properties | Select-Object -First 6 | ForEach-Object { "$($_.Value)" }) -join ','
  "{0} {1}|{2} :: {3}" -f $_.TimeCreated.ToString('ss.fff'),$_.ProviderName.Replace('Microsoft-Windows-',''),$_.Id,$p.Substring(0,[Math]::Min(180,$p.Length)) }
