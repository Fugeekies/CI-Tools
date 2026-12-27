#!/usr/bin/env bash
# Essaie scripts/release.sh sur un dépôt temporaire, avec une fausse commande gh.
set -euo pipefail
script="$(cd "$(dirname "$0")/.." && pwd)/scripts/release.sh"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"
mkdir bin
cat > bin/gh <<'FIN'
#!/usr/bin/env bash
# CI contient les états successifs : chaque appel lit le premier, le dernier reste.
if [ "$1" = api ]; then
  read -r etat suite < "$ETATS"
  echo "$etat"
  if [ -n "$suite" ]; then echo "$suite" > "$ETATS"; fi
else
  echo "gh $*"
fi
FIN
chmod +x bin/gh
export PATH="$dossier/bin:$PATH" GITHUB_REPOSITORY=test/test REF=refs/heads/main CI=success ETATS="$dossier/etats" PAUSE=0
unset GITHUB_STEP_SUMMARY
git init -q --bare -b main origin.git
git clone -q origin.git projet 2> /dev/null
cd projet
git config user.name Test
git config user.email test@example.com
nouveau() { git commit -q --allow-empty -m "test: $1"; git push -q origin HEAD:main; }

# essai <accepte|refuse> <type> <texte attendu>
essai() {
  local sortie resultat=accepte
  echo "$CI" > "$ETATS"
  sortie="$(BUMP="$2" bash "$script" 2>&1)" || resultat=refuse
  git fetch -q --tags --force
  if [ "$resultat" != "$1" ] || ! grep -qF -- "$3" <<< "$sortie"; then
    echo "ÉCHEC : $2, attendu « $3 »"; echo "$sortie"; exit 1
  fi
  echo "ok : $2, $3"
}
meme() { [ "$(git rev-parse "$1")" = "$(git rev-parse "$2")" ] || { echo "ÉCHEC : $1 et $2 diffèrent"; exit 1; }; }

git switch -q -c main 2> /dev/null || true
nouveau un
git tag v1 && git push -q origin v1
nouveau deux
essai accepte Mineur "v1.1.0 publiée"
meme v1 HEAD
essai refuse Patch "déjà publié en v1.1.0"
nouveau trois
CI=failure essai refuse Patch "n'est pas verte"
CI="in_progress failure" essai refuse Patch "n'est pas verte"
CI=in_progress ATTENTE_MAX=0 essai refuse Patch "pas finie à temps"
REF=refs/heads/autre essai refuse Patch "depuis main seulement"
meme v1 v1.1.0
CI="absente queued in_progress success" essai accepte Patch "v1.1.1 publiée"
nouveau quatre
essai accepte Majeur "v2.0.0 publiée"
meme v2 HEAD
meme v1 v1.1.1
git commit -q --allow-empty -m "test: en retard"
essai refuse Patch "main a changé"
