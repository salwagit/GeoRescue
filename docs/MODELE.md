# Modèle GeoRescue

## Périmètre

Ce modèle est une démonstration locale centrée sur Casablanca. Il ne constitue pas une estimation opérationnelle de dommage ou une aide à la décision sismique réelle.

## Emprise

La zone support est définie par les paramètres:

- longitude: -8.05 à -6.95
- latitude: 33.20 à 34.05

Une alerte dont l'épicentre est hors de cette emprise est refusée par l'API avec HTTP 422 et bloquée par le trigger PostgreSQL.

## Zones d'impact

Le niveau `LEGER` est appelé `ressenti` dans l'interface. Les fonctions SQL utilisent trois niveaux: `SEVERE`, `MODERE`, `LEGER`.

Les rayons sont obtenus par `rayon_impact_km(magnitude,niveau)`:

$$
r = 1.5 \times 10^{0.30(m-4)} \times k
$$

avec `k=1` pour sévère, `2.5` pour modéré et `5` pour léger.

## Victimes

Les paramètres sont enregistrés dans `parametres_georescue`:

| Paramètre | Valeur | Statut |
|---|---:|---|
| `COEFF_VICTIMES` | 0.003 | Hypothèse de démonstration |
| `EXP_MAGNITUDE` | 2 | Hypothèse de démonstration |
| `FACTEUR_MODERE_VICTIMES` | 0.20 | Hypothèse de démonstration |
| `PART_BLESSES` | 0.70 | Hypothèse de démonstration |

Une première formule simplifiée est:

$$
V = 0.003 \times P_{exposee} \times (M-3)^2
$$

Seuls les blessés estimés consomment des lits. Les morts estimés ne sont pas affectés à des lits:

$$
V = morts + blesses
$$

## Hôpitaux

Les 10 hôpitaux sont une liste de démonstration dont les capacités peuvent être fictives ou partielles. Le total actuel est 615 lits, en plus des capacités déclarées. Toutes les coordonnées et capacités doivent être vérifiées avant usage réel.

Le K-NN SQL pré-sélectionne 20 candidats avec l'opérateur `<->` sur l'index GiST, puis les trie par `ST_Distance(...::geography)` en mètres. La présélection limite la taille du calcul géographique sans faire de classement par degrés.

## Réservations

Deux modes sont disponibles:

- `CUMULATIF`: les réservations actives réduisent les lits disponibles.
- `INDEPENDANT`: chaque alerte est calculée indépendamment.

Le mode cumulatif est le défaut pour représenter le partage réel des lits. Les réservations expirent après 30 minutes par défaut.

## Limites

- Les secteurs, populations, lits et coefficients ne sont pas un modèle opérationnel.
- Les hôpitaux OSM doivent être complétés ou vérifiés avant exploitation.
- WorldPop/HCP n'est pas intégré automatiquement.
- Aucun routage réseau entre épicentre et hôpital n'est actuellement utilisé.
- La latence dépend du déclenchement synchrone du trigger PostgreSQL.
