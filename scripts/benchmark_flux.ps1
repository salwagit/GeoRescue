$count = if ($args.Count -gt 0) { [int]$args[0] } else { 100 }
$rate = if ($args.Count -gt 1) { [double]$args[1] } else { 10 }
$started = Get-Date
Write-Host "Rejeu de $count événements à $rate msg/s"
& docker compose run --rm simulator python replay.py --count $count --rate $rate
$latencies=@()
for($i=0;$i -lt $count;$i++){ $t=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(); try { Invoke-RestMethod -Uri 'http://localhost:3000/api/alertes?limit=1' | Out-Null } catch {}; $latencies += ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()-$t) }
$sorted=$latencies|Sort-Object
$p50=$sorted[[Math]::Floor(($sorted.Count-1)*0.50)]
$p95=$sorted[[Math]::Floor(($sorted.Count-1)*0.95)]
Write-Host ("Temps total API-requêtes: {0:N2}s" -f ((Get-Date)-$started).TotalSeconds)
Write-Host ("p50 API ms: {0}; p95 API ms: {1}" -f $p50,$p95)
