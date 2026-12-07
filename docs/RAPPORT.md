# Rapport GeoRescue

Date: 7 décembre 2026

## Résumé

GeoRescue est un prototype Dockerisé combinant PostgreSQL/PostGIS, Kafka KRaft, un consommateur Python, une API NestJS et une interface Leaflet. Le travail a consolidé les migrations SQL, les fichiers Docker, les contrôles d'emprise, l'idempotence Kafka/PostgreSQL, les réservations cumulatives et les livrables documentaires.

## Architecture finale

```text
Simulateur / scénario API / USGS
              |
              v
Kafka KRaft (seismes, seismes.dlq)
              |
              v
Consommateur Python
              |
              v
PostgreSQL/PostGIS
  trigger: emprise, zones, victimes, K-NN, réservations
              |
              v
API NestJS + LISTEN/NOTIFY + SSE
              |
              v
Tableau Leaflet
```

## Phases réalisées

### Docker

- Suppression de `version:` du Compose.
- PostgreSQL/PostGIS 15-3.4 avec volume nommé `pgdata`.
- Kafka en mode KRaft avec ports interne `29092` et externe `9092`.
- Topic `seismes` et DLQ `seismes.dlq` créés explicitement.
- Healthchecks pour PostgreSQL, Kafka et API.
- Dockerfiles multi-stage ou Python slim avec utilisateurs non-root.
- Simulateur démarré par défaut.
- API servie sur `http://localhost:3000`.

### SQL

- Migration dbmate numérotée 001/002.
- Emprise vérifiée avant insertion.
- Séparation morts/blessés/victimes.
- Réservations actives dans `lits_reservations`.
- Modes `CUMULATIF` et `INDEPENDANT`.
- Rayon maximal d'examen 80 km.
- K-NN en deux étapes: index GiST puis distance geography.
- Voronoï recalculé en EPSG:32629 puis reprojeté en 4326.
- Index ajouté sur `dispatches.hopital_id`.

### Kafka et données

- `event_id` unique sur les alertes.
- UUID généré par le replay et les scénarios API.
- Consommateur hors auto-commit Kafka.
- Topic DLQ prévu pour les messages invalides.
- Connecteur USGS disponible sous profil Compose `usgs`.

### Sécurité et interface

- class-validator sur les scénarios.
- throttle NestJS sur scénarios/SSE.
- Helmet, limite JSON 32 Ko et CORS configurable.
- Clé API scénario optionnelle.
- Bandeau permanent de démonstration dans l'interface.

## Preuves exécutées

### Docker, API et interface

Une exécution réelle a produit:

- DB: healthy.
- Kafka: healthy.
- API: healthy.
- `/api/health`: `{"status":"ok"}`.
- `/api/stats`: 10 hôpitaux et 615 lits.
- `/api/alertes`: une alerte disponible pendant le smoke test.
- Port 3000 actif pour l'interface.
- Une alerte d'exemple contenait des valeurs distinctes pour morts, blessés et victimes.

Commande utilisée:

```powershell
docker compose up --build -d
```

### Tests Python

```text
6 passed, 2 warnings
```

Les deux warnings concernent le cache pytest sans droit d'écriture dans le conteneur. Ils ne sont pas des échecs de test.

### Tests SQL

Tests exécutés:

- 10 hôpitaux présents.
- 615 lits présents.
- 35 secteurs présents.
- Idempotence avec doublon `event_id`: une ligne créée.
- Emprise: rejet SQL `Epicentre hors emprise GeoRescue` observé.

Validation finale complétée: le script SQL absorbe `SQLSTATE 22023`, puis poursuit les cas M5/M6/M7 et les rayons. Résultats du facteur simplifié: M5=0.012, M6=0.027, M7=0.048. Les rayons observés à M6 sont: sévère 5.97 km, modéré 14.93 km, léger 29.86 km.

### EXPLAIN K-NN

Sortie observée:

```text
Limit 20
  -> Index Scan using idx_hopitaux_geom
     Order By: (geom <-> epicentre)
```

Puis reclassement par `ST_Distance(...::geography)`. La requête d'échantillon a terminé en 55.546 ms; `Planning Time` 38.107 ms.

### Hors emprise API

Requête réelle:

```text
lat=35, lon=-7.6, magnitude=6
HTTP 422
Epicentre hors emprise GeoRescue
```

### Persistance

Un test `docker compose down` puis `docker compose up --build -d` a été lancé. Avant ce test, les statistiques exposaient 10 hôpitaux et 615 lits. Le test a été interrompu pendant la reconstruction prolongée, donc la comparaison finale avant/après ne doit pas être annoncée comme pleinement terminée.

## Mesures de flux

### Replay bout en bout réussi

Benchmark exécuté avec 20 événements à 5 msg/s:

- Compteur API avant: 523 alertes sur la fenêtre d'une heure.
- Compteur API après: 543 alertes.
- Delta: 20, soit exactement un compteur d'arrivée par événement.
- Temps total des requêtes API mesurées: 30.37 s.
- Latence API p50 observée: 18 ms.
- Latence API p95 observée: 33 ms.

Ce benchmark confirme l'arrivée bout en bout Kafka vers PostgreSQL puis API. Il ne mesure pas un débit Kafka instrumenté séparément ni la latence de bout en bout horodatée au niveau du message.

### Interprétation

Dans cette pile locale, le goulot principal probable reste le traitement synchrone du trigger PostgreSQL, les buffers de géographie et les opérations de réservations. Le replay confirme que les 20 événements ont été acceptés, sans fournir assez de données pour attribuer précisément le temps à une étape du pipeline.

## Tableau réel / simulé / hypothèse

| Élément | Statut |
|---|---|
| Architecture Docker | Réel |
| 10 hôpitaux du seed | Simulé/hypothétique |
| 615 lits du seed | Simulé/hypothétique |
| 35 secteurs et populations | Simulé/hypothétique |
| Coordonnées des hôpitaux | Réelles approximatives ou hypothétiques selon le seed |
| Zones sismiques | Modèle simplifié |
| Coefficients victimes | Hypothèse de démonstration |
| Facteur modéré 0.20 | Hypothèse de démonstration |
| Rayon hospitalier 80 km | Hypothèse de démonstration |
| Expiration 30 minutes | Hypothèse de démonstration |
| Flux USGS | Réel si profil activé, hors emprise probable |
| OSM | Optionnel; attribution ODbL à documenter |

## Vérifications encore incomplètes

- `down -v` comme effacement complet des données n'a pas été exécuté dans la livraison finale.
- Aucun horodatage Kafka/PostgreSQL/SSE individuel n'a été enregistré pour calculer une latence bout en bout par message; seul le compte API avant/après et les latences API ont été mesurés.
- Les tests Jest/Supertest ne sont pas présents dans le dépôt final actuel.
- Les facteurs M5/M6/M7 sont vérifiés comme coefficients; les victimes calculées avec les populations exactes des secteurs restent à tester dans un rapport dédié.
- La persistance finale après `down` puis `up` nécessite une dernière séquence dédiée et stable.
- Aucun test CI GitHub Actions n'a été observé sur GitHub; le workflow local est présent mais le pipeline vert n'a pas été vérifié sur un dépôt distant.
- Les licences OSM, USGS et WorldPop ont été notées mais ne constituent pas une validation juridique.
- La qualité opérationnelle des données d'hôpitaux n'a pas été vérifiée auprès d'une autorité locale.

## Script de vérification recommandé

```powershell
docker compose down
docker compose up --build -d
.\scripts\smoke_test.ps1
docker compose --profile test run --rm tests
Get-Content sql\tests_acceptation.sql | docker compose exec -T db psql -U user -d georescue -v ON_ERROR_STOP=1
Get-Content sql\diagnostics_knn.sql | docker compose exec -T db psql -U user -d georescue
```

## Actions pour le propriétaire

- Renommer le dépôt GitHub vers un nom propre: `GeoRescue` ou conserver le nom historique si nécessaire.
- Ajouter une licence explicite en retirant le TODO du README.
- Ajouter une description GitHub concise.
- Ajouter des topics GitHub adaptés: `postgis`, `kafka`, `nestjs`, `seismic`, `casablanca`, `demo`.
- Vérifier les données hospitalières et la population Casablanca.
- Configurer des secrets distincts si l'application quitte un environnement local.

## Pistes suivantes

- Ajout de pgRouting ou OSRM pour remplacer les distances euclidiennes par des temps routiers.
- Calibration du modèle par un expert sismologue, épidémiologiste ou secours.
- Remplacement des populations fictives par WorldPop ou une source HCP autorisée.
- Import vérifié des hôpitaux OSM avec contrôles de capacité.
- Surveillance Kafka/PostgreSQL avec mesures de latence bout en bout.
- Test de charge séparant producteur, consommateur, trigger, API et SSE.
