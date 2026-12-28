#!/usr/bin/env bash
# Essaie actions/publish-release/publish_release.sh sur un dépôt temporaire, avec une fausse commande gh.
set -euo pipefail
script="$(cd "$(dirname "$0")/.." && pwd)/actions/publish-release/publish_release.sh"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"
mkdir bin
cat > bin/gh <<'FAUX'
#!/usr/bin/env bash
# « pr view » donne un titre ; « release create » garde ses arguments et les notes.
if [ "$1" = pr ]; then echo "- Titre $3 (#$3)"; exit 0; fi
if [ -n "${GH_ECHEC:-}" ]; then exit 1; fi
printf '%s\n' "$@" > "$RECU/arguments"
while [ $# -gt 0 ]; do
  if [ "$1" = --notes-file ]; then cp "$2" "$RECU/notes"; fi
  shift
done
FAUX
chmod +x bin/gh
export PATH="$dossier/bin:$PATH" GITHUB_REPOSITORY=test/test RECU="$dossier"
unset GITHUB_STEP_SUMMARY
git init -q --bare -b main origin.git
git clone -q origin.git projet 2> /dev/null
cd projet
git switch -q -c main 2> /dev/null || true
git config user.name Test
git config user.email test@example.com
nouveau() { git commit -q --allow-empty -m "$1"; git push -q origin HEAD:main; }

echec() { echo "ÉCHEC : $1"; cat ../sortie; exit 1; }
publie() { bash "$script" > ../sortie 2>&1 || echec "$1"; echo "ok : $1"; }
# refus <texte attendu> : aucun tag ne doit être créé.
refus() {
  local avant
  avant="$(git ls-remote --tags origin)"
  if bash "$script" > ../sortie 2>&1; then echec "refus attendu « $1 »"; fi
  grep -qF -- "$1" ../sortie || echec "texte attendu « $1 »"
  [ "$(git ls-remote --tags origin)" = "$avant" ] || echec "tag créé malgré le refus"
  echo "ok : refus, $1"
}
notes() { diff <(printf '%s\n' "$@") ../notes > ../sortie || echec "notes différentes"; }
argument() { grep -qxF -- "$1" ../arguments || { cp ../arguments ../sortie; echec "argument absent « $1 »"; }; }

nouveau "chore: sans PR"
TAG=v0.1.0 publie "première version, sans PR"
notes "## Changements" "" "Aucune PR fusionnée depuis la version précédente."
argument v0.1.0
[ "$(git ls-remote origin refs/tags/v0.1.0 | cut -f1)" = "$(git rev-parse HEAD)" ] || echec "tag mal placé"
git fetch -q --tags

nouveau "feat: un (#1)"
nouveau "Merge pull request #2 from test/branche"
nouveau "fix: corrige #7 sans PR"
mkdir output
echo a > "output/Appli 1.apk"
echo b > output/Appli-Setup.exe
export PREVIOUS_TAG=v0.1.0

DRY_RUN=true TAG=v0.2.0 publie "essai sans publier"
[ -z "$(git ls-remote origin refs/tags/v0.2.0)" ] || echec "tag créé pendant un essai"
grep -qF "Titre 1 (#1)" ../sortie || echec "notes absentes de l'essai"

TAG="" refus "Tag de la version absent"
TAG=v0.2.0 FILES=$'output/*.apk\noutput/*.msi' refus "Aucun fichier à publier pour « output/*.msi »"
TAG=v0.1.0 refus "Le tag v0.1.0 existe déjà"
PREVIOUS_TAG=v9.9.9 TAG=v0.2.0 refus "v9.9.9"

# Les motifs avec espace et le texte à caractères spéciaux arrivent intacts.
TAG=v0.2.0 TITLE="Appli v0.2.0" INTRODUCTION=$'## Installation\n\n`$HOME` et "guillemets"' \
  FILES=$'output/Appli *.apk\noutput/*.exe\n' publie "introduction, titre et fichiers"
notes "## Installation" "" '`$HOME` et "guillemets"' "" "## Changements" "" "- Titre 2 (#2)" "- Titre 1 (#1)" "" \
  "**Tous les changements :** https://github.com/test/test/compare/v0.1.0...v0.2.0"
argument "output/Appli 1.apk"
argument output/Appli-Setup.exe
argument "Appli v0.2.0"

if GH_ECHEC=1 TAG=v0.3.0 bash "$script" > ../sortie 2>&1; then echec "échec de gh ignoré"; fi
grep -qF "supprimer ce tag" ../sortie || echec "conseil absent"
echo "ok : release refusée par GitHub"

git clone -q --depth 1 "file://$dossier/origin.git" ../partiel
cd ../partiel
TAG=v0.4.0 refus "fetch-depth: 0"
