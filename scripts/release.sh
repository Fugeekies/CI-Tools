#!/usr/bin/env bash
# Lancé par .github/workflows/release.yml. Attend BUMP, REF, GITHUB_REPOSITORY et GH_TOKEN.
set -euo pipefail

arret() { echo "::error::$1"; exit 1; }

[ "$REF" = "refs/heads/main" ] || arret "Une version se publie depuis main seulement (choisi : $REF)."
commit="$(git rev-parse HEAD)"

etat_ci() {
  gh api "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs?head_sha=$commit&event=push" \
    --jq '.workflow_runs[0] | .conclusion // .status // "absente"'
}
# Juste après une fusion, la CI n'est pas finie, ou pas encore visible (absente).
fin=$((SECONDS + ${ATTENTE_MAX:-600}))
while ci="$(etat_ci)"; [[ "$ci" =~ ^(absente|queued|in_progress|waiting|pending|requested)$ ]]; do
  [ "$SECONDS" -lt "$fin" ] || arret "La CI de main n'est pas finie à temps (état : $ci) : relancer plus tard."
  echo "CI de main en cours (état : $ci), nouvel essai dans ${PAUSE:-15} s."
  sleep "${PAUSE:-15}"
done
[ "$ci" = "success" ] || arret "La CI de main n'est pas verte (état : $ci)."

# GitHub refuse à ce workflow un tag dont les fichiers de workflow ne sont pas ceux d'une branche actuelle.
[ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$commit" ] || arret "main a changé depuis le lancement : relancer."

tags="$(git tag --list 'v*.*.*' --sort=-v:refname)"
derniere="$(sed -nE '/^v[0-9]+\.[0-9]+\.[0-9]+$/{p;q;}' <<< "$tags")"
# Le premier v1 a été créé sans version exacte : il compte comme v1.0.0.
IFS=. read -r majeur mineur patch <<< "${derniere:-v1.0.0}"
majeur="${majeur#v}"
case "$BUMP" in
  Majeur) majeur=$((majeur + 1)); mineur=0; patch=0 ;;
  Mineur) mineur=$((mineur + 1)); patch=0 ;;
  Patch) patch=$((patch + 1)) ;;
  *) arret "Type de version inconnu : $BUMP" ;;
esac
version="v$majeur.$mineur.$patch"

if [ -n "$derniere" ] && [ "$(git rev-parse "$derniere^{commit}")" = "$commit" ]; then
  arret "main est déjà publié en $derniere."
fi

# Les deux tags partent ensemble ou pas du tout.
git push --atomic origin "$commit:refs/tags/$version" "+$commit:refs/tags/v$majeur"
depuis=()
if [ -n "$derniere" ]; then depuis=(--notes-start-tag "$derniere"); fi
gh release create "$version" --repo "$GITHUB_REPOSITORY" --verify-tag --title "$version" --generate-notes "${depuis[@]}"
echo "$version publiée, v$majeur déplacée sur $commit" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
