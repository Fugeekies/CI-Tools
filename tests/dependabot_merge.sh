#!/usr/bin/env bash
# Essaie la décision de .github/workflows/dependabot-merge.yml, avec une fausse commande gh.
set -euo pipefail
workflow="$(cd "$(dirname "$0")/.." && pwd)/.github/workflows/dependabot-merge.yml"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"
# Le script de l'étape « Décision », sans l'indentation du YAML.
awk '/^      - name: Décision/ { etape = 1 } etape && /^        run: \|/ { script = 1; next } script { sub(/^          /, ""); print }' "$workflow" > decision.sh
grep -q 'gh pr merge' decision.sh || { echo "ÉCHEC : script introuvable dans le workflow"; exit 1; }
mkdir bin
cat > bin/gh <<'FAUX'
#!/usr/bin/env bash
case "$*" in
  "pr merge "*) echo "$*" >> "$RECU"; if [ -n "${ECHEC_FUSION:-}" ]; then echo "Auto merge is not allowed for this repository" >&2; exit 1; fi ;;
  "pr view "*) echo "$ACTIVEE_PAR" ;;
  *"/commits "*) if [ -n "${ECHEC_API:-}" ]; then exit 1; fi; printf '%b' "$COMMITS" ;;
  *"/files "*) printf '%b' "$FICHIERS" ;;
  *"/rules/branches/"*) echo "$CONTROLES" ;;
  *) echo "appel inattendu : $*" >&2; exit 1 ;;
esac
FAUX
chmod +x bin/gh
export PATH="$dossier/bin:$PATH" RECU="$dossier/recu" GH_REPO=test/test PR=7 HEAD=abc BASE=main
export UPDATE_TYPE=version-update:semver-patch COMMITS='dependabot[bot] true\n' FICHIERS='package.json\n' CONTROLES=3 ACTIVEE_PAR=""

echec() { echo "ÉCHEC : $1"; cat sortie "$RECU"; exit 1; }
# essai <description> <appel attendu à gh pr merge, ou vide>
essai() {
  : > "$RECU"
  bash decision.sh > sortie 2>&1 || echec "$1"
  [ "$(cat "$RECU")" = "$2" ] || echec "$1 (appel attendu : « $2 »)"
  echo "ok : $1"
}
fusion="pr merge 7 --auto --squash --match-head-commit abc"

essai "correctif : fusion automatique" "$fusion"
UPDATE_TYPE=version-update:semver-minor essai "mineure : fusion automatique" "$fusion"
COMMITS='dependabot[bot] true\ndependabot[bot] true\n' essai "deux commits de Dependabot : fusion automatique" "$fusion"
FICHIERS='docs/.github/workflows/exemple.yml\n' essai "fichier qui ressemble à un workflow : fusion automatique" "$fusion"

UPDATE_TYPE=version-update:semver-major essai "majeure : à la main" ""
UPDATE_TYPE="" essai "type inconnu : à la main" ""
UPDATE_TYPE=null essai "type illisible : à la main" ""
COMMITS='dependabot[bot] true\nquelquun true\n' essai "commit ajouté par quelqu'un : à la main" ""
COMMITS='dependabot[bot] false\n' essai "commit non signé : à la main" ""
COMMITS='null true\n' essai "auteur inconnu : à la main" ""
COMMITS='' essai "aucun commit lu : à la main" ""
FICHIERS='package.json\n.github/workflows/ci.yml\n' essai "workflow modifié : à la main" ""
CONTROLES=0 essai "aucun contrôle obligatoire : à la main" ""
CONTROLES="" essai "contrôles illisibles : à la main" ""

UPDATE_TYPE=version-update:semver-major ACTIVEE_PAR='app/github-actions' essai "PR devenue majeure : fusion annulée" "pr merge 7 --disable-auto"
UPDATE_TYPE=version-update:semver-major ACTIVEE_PAR=quelquun essai "fusion choisie par une personne : gardée" ""

: > "$RECU"
if ECHEC_API=1 bash decision.sh > sortie 2>&1; then echec "une erreur de lecture doit arrêter le job"; fi
[ ! -s "$RECU" ] || echec "fusion malgré une erreur de lecture"
echo "ok : erreur de lecture, rien n'est fusionné"
if ECHEC_FUSION=1 bash decision.sh > sortie 2>&1; then echec "un refus de GitHub doit se voir"; fi
grep -q "not allowed" sortie || echec "message de GitHub absent"
echo "ok : refus de GitHub visible"
