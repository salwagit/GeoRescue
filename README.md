# GeoRescue

GeoRescue est un prototype français d'aide à la décision pour les secours après un séisme autour de Casablanca. Il combine PostgreSQL/PostGIS, Kafka, un consommateur Python, une API NestJS, Server-Sent Events (SSE) et une carte Leaflet.

> **Modèle de démonstration : résultats non opérationnels.** Les populations, les lits, les hôpitaux et les coefficients sont simulés ou hypothétiques. Ne pas utiliser cette application pour une intervention réelle.

## Démarrage

Prérequis: Docker Desktop avec Docker Compose.

Depuis la racine du projet:

```powershell
docker compose up --build
```

Puis ouvrir:

- Tableau de bord: http://localhost:3000
- Santé: http://localhost:3000/api/health
- Dernières alertes: http://localhost:3000/api/alertes
- Statistiques: http://localhost:3000/api/stats

Aucun `npm install`, environnement Python ou autre terminal n'est nécessaire.

## Architecture

```text
simulateur Python
      | messages JSON UUID, topic seismes
      v
Kafka KRaft
      | consommateur Python
      v
PostgreSQL/PostGIS
      | trigger SQL: emprise, zones, victimes, réservations, dispatch
      v
API NestJS + LISTEN/NOTIFY
      | SSE /api/stream
      v
Tableau Leaflet
```

Le trigger PostgreSQL reste le cœur du calcul. Les séismes envoyés par le simulateur, les scénarios API et USGS passent par l'insertion dans `alertes_sismiques`.

## Services Docker

| Service | Rôle |
|---|---|
| `db` | PostgreSQL/PostGIS 15-3.4 |
| `kafka` | Courtier Kafka en mode KRaft |
| `kafka-init` | Création explicite des topics `seismes` et `seismes.dlq` |
| `migrations` | Application des migrations dbmate avant l'application |
| `api` | API NestJS, fichiers statiques et SSE |
| `processor` | Consommateur Python avec validation, idempotence et DLQ |
| `simulator` | Générateur d'alertes toutes les 5 secondes par défaut |
| `usgs` | Connecteur USGS optionnel avec `--profile usgs` |
| `tests` | Tests Python avec `--profile test` |

Les données PostgreSQL sont conservées dans le volume nommé `pgdata`.

```powershell
docker compose down       # conserve les données
docker compose down -v    # détruit les données
docker compose up --build
```

## API

| Méthode | Route | Fonction |
|---|---|---|
| `GET` | `/api/health` | Santé PostgreSQL |
| `GET` | `/api/hopitaux` | Hôpitaux et lits effectifs |
| `GET` | `/api/secteurs` | Secteurs avec populations de démonstration |
| `GET` | `/api/failles` | Failles de démonstration |
| `GET` | `/api/voronoi` | Polygones Voronoï calculés en UTM 29N |
| `GET` | `/api/clusters` | Agrégation temporelle des alertes |
| `GET` | `/api/stats` | Compteurs globaux |
| `GET` | `/api/alertes?limit=10` | Alertes récentes, zones et dispatch |
| `GET` | `/api/alertes/:id` | Détail d'une alerte |
| `GET` | `/api/dispatch?lat=33.58&lon=-7.62` | Trois hôpitaux voisins en distance réelle |
| `POST` | `/api/scenario` | Scénario JSON `{lat,lon,magnitude}` |
| `POST` | `/api/reservations/reset` | Remise à zéro des réservations |
| `GET` | `/api/stream` | Flux SSE |

Exemples:

```powershell
Invoke-RestMethod http://localhost:3000/api/alertes
Invoke-RestMethod 'http://localhost:3000/api/dispatch?lat=33.58&lon=-7.62'
Invoke-RestMethod -Method Post -Uri http://localhost:3000/api/scenario -ContentType 'application/json' -Body '{"lat":33.58,"lon":-7.62,"magnitude":6}'
```

Un scénario hors emprise HTTP renvoie `422` avec le message `Epicentre hors emprise GeoRescue`.

## Configuration

Copier `.env.example` vers `.env` pour surcharger les valeurs de démonstration:

```powershell
Copy-Item .env.example .env
```

Principales variables:

- `POSTGRES_PASSWORD`: mot de passe de démonstration, à remplacer hors environnement local.
- `SIMULATOR_ENABLED`: démarrage du simulateur, `true` par défaut.
- `SIMULATOR_INTERVAL`: intervalle en secondes.
- `MODE_ALLOCATION`: `CUMULATIF` par défaut; `INDEPENDANT` disponible.
- `RAYON_MAX_KM`: rayon maximal d'examen des hôpitaux, 80 km par défaut.
- `CORS_ORIGIN`: origines autorisées; vide désactive une restriction explicite derrière le même origine.
- `SCENARIO_API_KEY`: clé optionnelle pour créer un scénario.
- `SSE_MAX_CONNECTIONS`: plafond des connexions SSE, 100 par défaut.
- `USGS_FEED_URL`, `USGS_MAG_MIN`, `USGS_POLL_SECONDS`: paramètres du profil USGS.

## USGS et données externes

Le connecteur USGS est désactivé par défaut:

```powershell
docker compose --profile usgs up --build
```

Il publie des événements USGS dans `seismes` avec leur identifiant comme `event_id`. La majorité des événements USGS mondiaux sont hors de l'emprise Casablanca configurée.

Option d'import des hôpitaux OSM:

```text
data/import_osm_hopitaux.py
```

Le script documente son périmètre et les hypothèses; les lits absents dans OSM sont marqués `HYPOTHESE`. Les données OSM sont soumises à la licence ODbL. WorldPop doit être consulté séparément et n'est pas téléchargé automatiquement.

## Tests

Tests Python Dockerisés:

```powershell
docker compose --profile test run --rm tests
```

Tests SQL:

```powershell
Get-Content sql\tests_acceptation.sql | docker compose exec -T db psql -U user -d georescue -v ON_ERROR_STOP=1
```

Diagnostic K-NN:

```powershell
Get-Content sql\diagnostics_knn.sql | docker compose exec -T db psql -U user -d georescue
```

Smoke test:

```powershell
.\scripts\smoke_test.ps1
```

## Structure

```text
backend/       API NestJS et tableau Leaflet
processor/     consommateur Kafka Python
simulateur/    producteur, replay
connecteurs/   ingestion USGS
migrations/    migrations dbmate
scripts/       smoke tests et benchmark
sql/           tests SQL et diagnostics
migrations/    schéma PostgreSQL/PostGIS versionné
data/          outils d'import de données
.github/       GitHub Actions
```

Documentation détaillée: [docs/MODELE.md](docs/MODELE.md), [docs/DECISIONS.md](docs/DECISIONS.md) et [docs/RAPPORT.md](docs/RAPPORT.md).

## Développement sans Docker

Non recommandé pour la livraison: utiliser Node.js 20, Python 3.12 et PostgreSQL/PostGIS est possible pour le développement isolé, mais Docker reste le chemin de validation officiel.

## Licence

**TODO: choisir une licence avant toute redistribution.** Aucun choix de licence n'a été effectué.
