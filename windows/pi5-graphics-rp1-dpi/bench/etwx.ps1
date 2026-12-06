param([int]$SolPid,[string]$Ids='494,76,21')
$Etl='C:\pi5setup\gpudpi\etw\trace.etl'
foreach($id in $Ids.Split(',')){
 $e = Get-WinEvent -Path $Etl -Oldest -FilterXPath "*[System[Execution[@ProcessID=$SolPid] and EventID=$id]]" -MaxEvents 1 -ErrorAction SilentlyContinue
 if($e){ $x=[xml]$e.ToXml(); "== $id task=$($e.TaskDisplayName) op=$($e.OpcodeDisplayName)"; ($x.Event.EventData.Data | ForEach-Object { "  $($_.Name)=$($_.'#text')" }) -join "`n" }
}
