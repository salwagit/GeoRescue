# Décisions

## Docker

- Kafka est déployé en mode KRaft avec l'image Confluent 7.6.1. ZooKeeper n'est pas conservé.
- Le volume PostgreSQL est nommé `pgdata` et est monté sur `/var/lib/postgresql/data`.
- dbmate est utilisé pour les migrations PostgreSQL. L'approche est légère, disponible comme image autonome et compatible avec les migrations SQL versionnées.
- Les topics `seismes` et `seismes.dlq` sont créés par un service dédié.
- Le profil `usgs` est désactivé par défaut; le simulateur reste activé par défaut.

## Données

- Les données actuelles restent des données de démonstration, activées par défaut.
- Les hôpitaux restent au nombre de 10 dans le seed actuel.
- Le total actuel des lits est 615.
- Les lits manquants lors d'un import OSM doivent être marqués `HYPOTHESE`.
- WorldPop ou HCP ne sont pas téléchargés automatiquement.

## Modèle

- Le rayon maximal d'examen des hôpitaux est fixé à 80 km comme hypothèse de démonstration.
- Le mode cumulatif est choisi par défaut.
- L'expiration des réservations est fixée à 30 minutes comme hypothèse de démonstration.
- Le facteur modéré de capacité est fixé à 0.20.
- Le niveau `LEGER` est affiché comme `ressenti` dans l'interface.

## Interface et sécurité

- CORS reste désactivé par défaut en absence de `CORS_ORIGIN`, car l'API sert directement l'interface depuis la même origine.
- `SCENARIO_API_KEY` reste désactivée par défaut pour conserver une démonstration simple.
- Helmet, une limite de corps de 32 Ko, class-validator et le throttling sont activés.
- Le réseau externe USGS reste optionnel et ne bloque pas le démarrage standard.

## Livrables

- La licence reste indéterminée. TODO dans le README.
- Les tests SQL, API, Python et Docker sont conservés séparés afin que chaque niveau puisse être diagnostiqué.
