#!/usr/bin/env bash
# Essaie actions/benchmark-report/report.pl sur l'exemple et sur des mesures abîmées.
set -euo pipefail
racine="$(cd "$(dirname "$0")/.." && pwd)"
script="$racine/actions/benchmark-report/report.pl"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"
tr -d '\r' < "$racine/actions/benchmark-report/exemple.json" > exemple.json

cat > attendu.md <<'RAPPORT'
# Rapport de performance MonProjet

- Date : 2026-12-28T20:00:00+01:00
- Environnement : OpenJDK 21.0.8, Windows 11, 8 processeurs
- Durées en millisecondes. Deux exécutions du même code peuvent varier du simple au double : pour comparer deux versions, les mesurer à la suite sur la même machine.

## Fichiers réels

342 fichiers, 25,8 Mo

| Mesure | Médiane | P95 | Minimum | Mémoire allouée |
|---|---:|---:|---:|---:|
| Chargement complet | 203.3 | 240.0 | 173.4 | 81.1 Mio |
| Page d'accueil | 0.332 | 0.642 | 0.188 | – |
RAPPORT
perl "$script" exemple.json > rapport.md
diff attendu.md rapport.md || { echo "ÉCHEC : exemple"; exit 1; }
echo "ok : exemple, sans retour chariot ni écart"

# contient <nom> <texte attendu> <commande sed appliquée à l'exemple>
contient() {
  sed -E "$3" exemple.json > m.json
  perl "$script" m.json > rapport.md 2>&1 || { echo "ÉCHEC : $1"; cat rapport.md; exit 1; }
  grep -qxF -- "$2" rapport.md || { echo "ÉCHEC : $1"; cat rapport.md; exit 1; }
  echo "ok : $1"
}
# refus <texte attendu> <commande sed> : rien sur la sortie standard, pour ne pas publier un rapport coupé.
refus() {
  sed -E "$2" exemple.json > m.json
  if perl "$script" m.json > rapport.md 2> erreur || [ -s rapport.md ] || ! grep -qF -- "$1" erreur; then
    echo "ÉCHEC : refus attendu « $1 »"; cat rapport.md erreur; exit 1
  fi
  echo "ok : refus, $1"
}

contient "sans mémoire, pas de colonne" "| Mesure | Médiane | P95 | Minimum |" 's/, "allocated_bytes": [0-9]+//'
contient "barre verticale dans un nom" "| Page a \\| b | 0.332 | 0.642 | 0.188 | – |" "s/Page d'accueil/Page a | b/"
contient "petite mémoire en Kio" "| Chargement complet | 203.3 | 240.0 | 173.4 | 2.0 Kio |" 's/85039513/2048/'
contient "notation scientifique" "| Page d'accueil | 0.332 | 0.642 | 0.000 | – |" 's/0\.188/1.5E-4/'
contient "marque d'ordre des octets" "## Fichiers réels" '1s/^/\xEF\xBB\xBF/'
refus "JSON invalide" '$d'
refus "project absent" 's/"project"/"projet"/'
refus "details absent" 's/"342 fichiers, 25,8 Mo"/""/'
refus "p95_ms de « Page d'accueil » : nombre positif attendu" 's/"p95_ms": 0\.642/"p95_ms": "NaN"/'
refus "median_ms de « Page d'accueil » : nombre positif attendu" 's/"median_ms": 0\.332, //'
refus "minimum, médiane et P95 dans le désordre" 's/"min_ms": 0\.188/"min_ms": 0.5/'
refus "aucune section" 's/"sections"/"autre"/'
refus "section « Fichiers réels » sans mesure" 's/"measures"/"mesures"/'
if perl "$script" absent.json 2> erreur || ! grep -qF "fichier illisible" erreur; then echo "ÉCHEC : fichier absent"; exit 1; fi
echo "ok : refus, fichier absent"
