# Minimal Chrome DevTools Protocol client (Edge started with --remote-debugging-port=9222).
#   cdp.ps1 -Expr "<javascript>" [-Navigate <url>] [-WaitSec n]
param([string]$Expr='document.title',[string]$ExprFile,[string]$Navigate,[int]$WaitSec=0,[int]$Port=9222)
$ErrorActionPreference='Stop'
$t = (Invoke-RestMethod "http://127.0.0.1:$Port/json") | Where-Object type -eq 'page' | Select-Object -First 1
$ws = New-Object Net.WebSockets.ClientWebSocket
$ct = [Threading.CancellationToken]::None
$ws.ConnectAsync([uri]$t.webSocketDebuggerUrl,$ct).Wait()
$script:id=0
function Call($method,$params){
  $script:id++; $msg = @{id=$script:id;method=$method;params=$params} | ConvertTo-Json -Depth 6 -Compress
  $b=[Text.Encoding]::UTF8.GetBytes($msg); $ws.SendAsync([ArraySegment[byte]]$b,'Text',$true,$ct).Wait()
  $buf=New-Object byte[] 1048576
  while($true){ $sb=New-Object Text.StringBuilder
    do { $r=$ws.ReceiveAsync([ArraySegment[byte]]$buf,$ct); $r.Wait(); [void]$sb.Append([Text.Encoding]::UTF8.GetString($buf,0,$r.Result.Count)) } while(!$r.Result.EndOfMessage)
    $o=$sb.ToString() | ConvertFrom-Json; if($o.id -eq $script:id){ return $o } }
}
if($ExprFile){ $Expr = Get-Content $ExprFile -Raw }
if($Navigate){ [void](Call 'Page.navigate' @{url=$Navigate}) }
if($WaitSec){ Start-Sleep $WaitSec }
$r = Call 'Runtime.evaluate' @{expression=$Expr;returnByValue=$true;awaitPromise=$true}
if($r.result.result.value -ne $null){ $r.result.result.value } else { $r | ConvertTo-Json -Depth 6 -Compress }
$ws.Dispose()
