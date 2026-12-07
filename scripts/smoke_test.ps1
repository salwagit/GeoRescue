$ErrorActionPreference='Stop'
docker compose up --build -d
$deadline=(Get-Date).AddSeconds(60)
do {
  try {
    $health=Invoke-RestMethod 'http://localhost:3000/api/health'
    $alerts=Invoke-RestMethod 'http://localhost:3000/api/alertes?limit=1'
    if($health.status -eq 'ok' -and $alerts.Count -gt 0){break}
  } catch { Start-Sleep -Seconds 2 }
} while((Get-Date) -lt $deadline)
if(-not $alerts -or $alerts.Count -eq 0){throw 'Aucune alerte dans les 60 secondes'}
$health|ConvertTo-Json
$alerts|ConvertTo-Json -Depth 3
Invoke-RestMethod 'http://localhost:3000/api/stats'|ConvertTo-Json
Write-Host 'Tableau: http://localhost:3000'
