#!/usr/bin/env bash
# Essaie hooks/pre-commit dans un dépôt temporaire. Demande gitleaks.
set -euo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/hooks/pre-commit"
depot="$(mktemp -d)"
trap 'rm -rf "$depot"' EXIT
cd "$depot"
git init -q
git config user.name Test
git config user.email test@example.com
mkdir .githooks
cp "$hook" .githooks/pre-commit
chmod +x .githooks/pre-commit
git config core.hooksPath .githooks

# essai <accepte|refuse> <nom> [texte attendu]
essai() {
  local sortie resultat=accepte
  git add -A
  sortie="$(git commit -m "$2" 2>&1)" || resultat=refuse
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

echo "suite" >> "fichier été.txt"
PATH="$(dirname "$(command -v git)"):/usr/bin:/bin"
if ! command -v gitleaks > /dev/null; then
  essai refuse "gitleaks absent" "n'est pas installé"
fi
