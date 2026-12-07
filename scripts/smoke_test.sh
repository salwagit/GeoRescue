#!/usr/bin/env sh
set -eu
docker compose up --build -d
end=$(( $(date +%s) + 60 ))
while [ "$(date +%s)" -lt "$end" ]; do
  if curl -fsS http://localhost:3000/api/health >/dev/null && curl -fsS 'http://localhost:3000/api/alertes?limit=1' | grep -q 'magnitude'; then break; fi
  sleep 2
done
curl -fsS http://localhost:3000/api/health
curl -fsS 'http://localhost:3000/api/alertes?limit=1'
curl -fsS http://localhost:3000/api/stats
if docker compose exec -T db psql -U user -d georescue -f /dev/stdin <<'SQL' >/dev/null
SELECT 1;
SQL
then echo 'PostgreSQL smoke: OK'; fi
echo 'Tableau: http://localhost:3000'
