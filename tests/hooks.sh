#!/usr/bin/env bash
# Essaie les hooks dans un dépôt temporaire. Demande gitleaks.
set -euo pipefail
racine="$(cd "$(dirname "$0")/.." && pwd)"
depot="$(mktemp -d)"
trap 'rm -rf "$depot"' EXIT
cd "$depot"
git init -q
git config user.name Test
git config user.email test@example.com
mkdir .githooks
cp "$racine"/hooks/* .githooks/
chmod +x .githooks/*
git config core.hooksPath .githooks

# essai <accepte|refuse> <nom> [texte attendu]
essai() {
  local sortie resultat=accepte
  git add -A
  sortie="$(git commit -m "test: $2" 2>&1)" || resultat=refuse
  if [ "$resultat" != "$1" ] || ! grep -qF -- "${3:-}" <<< "$sortie"; then
    echo "ÉCHEC : $2 (attendu : $1, obtenu : $resultat)"
    echo "$sortie"
    exit 1
  fi
  echo "ok : $2"
  if [ "$resultat" = refuse ]; then git reset -q; git clean -fdq; git checkout -q -- .; fi
}

echo "bonjour" > "fichier été.txt"
essai accepte "premier commit, nom avec espace et accent"

# La fausse clé est coupée en deux pour que ce fichier ne déclenche pas gitleaks.
echo "aws_key = \"AKIA""Z7Q2MNBV4XKLPD3S\"" > cle.txt
essai refuse "secret" "gitleaks a échoué ou a trouvé un secret"

printf '<<<<<<< HEAD\na\n=======\nb\n>>>>>>> autre\n' > conflit.txt
essai refuse "conflit de fusion" "conflit.txt"

printf 'ligne avec espaces  \r\n' > espaces.md
essai accepte "espaces en fin de ligne et CRLF"

head -c 6000000 /dev/zero > "gros fichier.bin"
essai refuse "gros fichier" "gros fichier.bin"

git config hooks.maxFileSizeMB 10
head -c 6000000 /dev/zero > gros.bin
essai accepte "limite relevée"

git rm -q gros.bin
essai accepte "suppression d'un fichier"

# message <accepte|refuse> <message>
message() {
  local resultat=accepte
  printf '%s\n' "$2" > "$depot/.git/essai"
  .githooks/commit-msg "$depot/.git/essai" 2> /dev/null || resultat=refuse
  if [ "$resultat" != "$1" ]; then echo "ÉCHEC : message « $2 » (attendu : $1)"; exit 1; fi
  echo "ok : message $1 « ${2%%$'\n'*} »"
}
message accepte "feat: ajoute un écran"
message accepte "fix(widget): corrige la date"
message accepte "refactor(api)!: change le format"
message accepte $'\n# commentaire\ndocs: complète le guide\n\nDu détail.'
message accepte $'fix: corrige la date\r'
message accepte "Merge branch 'main' into feature/x"
message accepte 'Revert "feat: ajoute un écran"'
message accepte "fixup! feat: ajoute un écran"
message refuse "Ajoute un écran"
message refuse "feat ajoute un écran"
message refuse "feat:ajoute un écran"
message refuse "Feat: ajoute un écran"
message refuse "nouveau: ajoute un écran"

# Le hook et la CI doivent appliquer la même norme.
norme="$(sed -n "s/^norme='\(.*\)'$/\1/p" "$racine/hooks/commit-msg")"
if [ -z "$norme" ] || ! grep -qF -- "$norme" "$racine/.github/workflows/checks.yml"; then
  echo "ÉCHEC : la norme diffère entre commit-msg et checks.yml"
  exit 1
fi
echo "ok : même norme dans le hook et la CI"

echo "suite" >> "fichier été.txt"
PATH="$(dirname "$(command -v git)"):/usr/bin:/bin"
if ! command -v gitleaks > /dev/null; then
  essai refuse "gitleaks absent" "n'est pas installé"
fi
