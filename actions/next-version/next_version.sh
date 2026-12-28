#!/usr/bin/env bash
# Calcule la prochaine version d'après le dernier tag vX.Y.Z. Ne crée rien.
# Attend BUMP (Majeur, Mineur ou Patch). DEPART remplace le dernier tag quand il n'y en a aucun.
# Écrit version, tag et previous-tag sur la sortie standard, le reste sur la sortie d'erreur.
set -euo pipefail

arret() { echo "::error::$1" >&2; exit 1; }

# Un clone partiel n'a pas les tags : la numérotation repartirait de zéro sans prévenir.
[ "$(git rev-parse --is-shallow-repository)" = "false" ] || arret "Tags absents : ajouter « fetch-depth: 0 » à actions/checkout."

tags="$(git tag --list 'v*.*.*' --sort=-v:refname)"
derniere="$(sed -nE '/^v[0-9]+\.[0-9]+\.[0-9]+$/{p;q;}' <<< "$tags")"
base="${derniere:-${DEPART:-v0.0.0}}"
IFS=. read -r majeur mineur patch <<< "${base#v}"
case "${BUMP:-}" in
  Majeur) majeur=$((majeur + 1)); mineur=0; patch=0 ;;
  Mineur) mineur=$((mineur + 1)); patch=0 ;;
  Patch) patch=$((patch + 1)) ;;
  *) arret "Type de version inconnu : ${BUMP:-aucun}" ;;
esac
version="$majeur.$mineur.$patch"

echo "Dernier tag : ${derniere:-aucun} -> v$version ($BUMP)" >&2
echo "version=$version"
echo "tag=v$version"
echo "previous-tag=$derniere"
