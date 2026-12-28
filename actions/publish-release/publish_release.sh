#!/usr/bin/env bash
# Écrit les notes de version d'après les PR fusionnées, puis crée le tag et la release sur le commit courant.
# Attend TAG, GITHUB_REPOSITORY et GH_TOKEN. Facultatifs : PREVIOUS_TAG, TITLE, INTRODUCTION, FILES, DRY_RUN.
set -euo pipefail

arret() { echo "::error::$1" >&2; exit 1; }

[ -n "${TAG:-}" ] || arret "Tag de la version absent."
# Un clone partiel n'a pas tout l'historique : des PR manqueraient dans les notes sans prévenir.
[ "$(git rev-parse --is-shallow-repository)" = "false" ] || arret "Historique absent : ajouter « fetch-depth: 0 » à actions/checkout."

# Tout est vérifié avant de créer le tag : une erreur ne laisse pas un tag sans release.
fichiers=()
while IFS= read -r motif; do
  motif="${motif%$'\r'}"
  [ -n "$motif" ] || continue
  trouve=non
  while IFS= read -r fichier; do
    if [ -f "$fichier" ]; then fichiers+=("$fichier"); trouve=oui; fi
  done < <(compgen -G "$motif")
  [ "$trouve" = oui ] || arret "Aucun fichier à publier pour « $motif »."
done <<< "${FILES:-}"

etendue=HEAD
if [ -n "${PREVIOUS_TAG:-}" ]; then etendue="$PREVIOUS_TAG..HEAD"; fi
# Une fusion en squash finit par « (#N) », un commit de fusion commence par « Merge pull request #N ».
numeros="$(git log --first-parent --format=%s "$etendue" |
  sed -nE 's/.*\(#([0-9]+)\)$/\1/p; s/^Merge pull request #([0-9]+).*/\1/p')"

notes="$(mktemp)"
trap 'rm -f "$notes"' EXIT
{
  if [ -n "${INTRODUCTION:-}" ]; then printf '%s\n\n' "$INTRODUCTION"; fi
  printf '## Changements\n\n'
  if [ -z "$numeros" ]; then echo "Aucune PR fusionnée depuis la version précédente."; fi
  # Le titre est lu sur GitHub : il a pu être corrigé après la fusion.
  for numero in $numeros; do
    gh pr view "$numero" --repo "$GITHUB_REPOSITORY" --json number,title --template '- {{.title}} (#{{.number}}){{"\n"}}'
  done
  if [ -n "${PREVIOUS_TAG:-}" ]; then
    printf '\n**Tous les changements :** https://github.com/%s/compare/%s...%s\n' "$GITHUB_REPOSITORY" "$PREVIOUS_TAG" "$TAG"
  fi
} > "$notes"
tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}" < "$notes"

if [ "${DRY_RUN:-false}" = "true" ]; then echo "Essai : ni tag ni release créés."; exit 0; fi

existant="$(git ls-remote origin "refs/tags/$TAG")"
[ -z "$existant" ] || arret "Le tag $TAG existe déjà."
git push origin "$(git rev-parse HEAD):refs/tags/$TAG"
gh release create "$TAG" "${fichiers[@]}" --repo "$GITHUB_REPOSITORY" --verify-tag --title "${TITLE:-$TAG}" --notes-file "$notes" ||
  arret "Le tag $TAG est créé, mais pas la release : supprimer ce tag avant de relancer."
