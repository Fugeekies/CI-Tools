#!/usr/bin/env bash
# Essaie actions/next-version/next_version.sh sur un dépôt temporaire.
set -euo pipefail
script="$(cd "$(dirname "$0")/.." && pwd)/actions/next-version/next_version.sh"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"
git init -q -b main projet
cd projet
git config user.name Test
git config user.email test@example.com
git commit -q --allow-empty -m "test: un"

# essai <type> <version attendue> <dernier tag attendu>
essai() {
  local sortie attendu
  attendu="$(printf 'version=%s\ntag=v%s\nprevious-tag=%s' "$2" "$2" "$3")"
  sortie="$(BUMP="$1" bash "$script" 2> /dev/null)" || sortie="arrêt inattendu"
  if [ "$sortie" != "$attendu" ]; then echo "ÉCHEC : $1, attendu $2, reçu : $sortie"; exit 1; fi
  echo "ok : ${3:-aucun tag}, $1 -> $2"
}
# refus <type> <texte attendu> : rien ne doit sortir sur la sortie standard.
refus() {
  if BUMP="$1" bash "$script" > ../sortie 2> ../erreur || [ -s ../sortie ] || ! grep -qF -- "$2" ../erreur; then
    echo "ÉCHEC : refus attendu « $2 »"; cat ../sortie ../erreur; exit 1
  fi
  echo "ok : refus, $2"
}

essai Patch 0.0.1 ""
essai Mineur 0.1.0 ""
essai Majeur 1.0.0 ""
DEPART=v1.0.0 essai Mineur 1.1.0 ""
git tag v1.9.9
git tag v1.10.3
essai Patch 1.10.4 v1.10.3
essai Mineur 1.11.0 v1.10.3
essai Majeur 2.0.0 v1.10.3
DEPART=v5.0.0 essai Patch 1.10.4 v1.10.3
# Ni version majeure mobile, ni préversion, ni autre tag.
git tag v3
git tag v2.0.0-beta
git tag vieux.tag.1
essai Patch 1.10.4 v1.10.3
refus Autre "Type de version inconnu : Autre"
refus "" "Type de version inconnu : aucun"
git commit -q --allow-empty -m "test: deux"
git clone -q --depth 1 "file://$PWD" ../partiel
cd ../partiel
refus Patch "fetch-depth: 0"
