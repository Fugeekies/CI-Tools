# Rapport de performance

Une action GitHub qui transforme les mesures d'un projet en un rapport identique partout, quel que soit le langage. Le projet garde ses benchmarks et écrit ses mesures en JSON. L'action place le rapport dans le résumé de l'exécution et le garde en fichier joint, avec les mesures.

```yaml
- run: ./gradlew :benchmarks:benchmark # commande du projet
- uses: Fugeekies/CI-Tools/actions/benchmark-report@v2
  with:
    file: build/mesures.json
```

## Format des mesures

Exemple complet : [`exemple.json`](exemple.json).

| Champ | Contenu |
| --- | --- |
| `project`, `date`, `runtime`, `os`, `processors` | Nom du projet, date et machine |
| `sections[]` : `title`, `details` (facultatif), `measures[]` | Un tableau par jeu de données ou par sujet |
| `measures[]` : `name`, `median_ms`, `p95_ms`, `min_ms` | Durées en millisecondes |
| `measures[]` : `allocated_bytes` (facultatif) | Mémoire allouée, en octets |

L'action échoue si le fichier manque, si une section est vide ou si une valeur est absente ou incohérente. Elle ne juge pas les durées : un ralentissement ne bloque rien.

## Fonctionnement conseillé

- **À chaque PR prête et sur `main`** : une série courte. Elle montre que les benchmarks tournent encore et fait voir un très gros ralentissement, pas une perte de 20 %.
- **À la demande** : la série longue, à la main.
- **Dans le dépôt** : pas de rapport à chaque PR. En committer un seulement quand une PR vise les performances, dans `docs/benchmarks/AAAA-MM-JJ-sujet.md`, avec l'avant et l'après mesurés à la suite sur la même machine.

En local : `perl actions/benchmark-report/report.pl mesures.json > rapport.md`. Perl est fourni avec Git pour Windows.
