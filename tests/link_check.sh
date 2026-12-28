#!/usr/bin/env bash
# Essaie actions/link-check/check_links.pl sur un petit dépôt, puis avec des liens abîmés.
set -euo pipefail
script="$(cd "$(dirname "$0")/.." && pwd)/actions/link-check/check_links.pl"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"

depot() {
  rm -rf depot && mkdir -p depot/docs/adr && cd depot
  git init -q
  printf '%s\n' '# Accueil' '[Architecture](docs/architecture.md#mes-règles)' '[Dossier](docs/adr/)' '[Racine](/docs/architecture.md)' \
    '[Web](https://example.com/absent)' '`[code](absent.md)`' '```' '[bloc](absent.md)' '```' '[réf]: docs/architecture.md' > README.md
  printf '%s\r\n' '# Architecture' '## Mes règles' '[Retour](../README.md)' > docs/architecture.md
  echo '# Décision' > docs/adr/0001-choix.md
  echo 'prive.md' > .gitignore
  echo '# Privé' > prive.md
}
reussit() { perl "$script" . > ../sortie 2>&1 || { echo "ÉCHEC : $1"; cat ../sortie; exit 1; }; echo "ok : $1"; }
# essai <nom> <texte attendu> <commande qui abîme le dépôt>
essai() {
  depot
  eval "$3"
  if perl "$script" . > ../sortie 2>&1 || ! grep -qF -- "$2" ../sortie; then echo "ÉCHEC : $1"; cat ../sortie; exit 1; fi
  cd ..
  echo "ok : $1"
}

depot
reussit "dépôt correct, sans rien de committé"
grep -qxF "3 documents, 5 liens internes, 0 erreur(s)." ../sortie || { echo "ÉCHEC : compte"; cat ../sortie; exit 1; }
git add -A
rm docs/adr/0001-choix.md
sed -i '/Dossier/d' README.md
reussit "fichier supprimé mais encore dans l'index"
cd ..

essai "lien cassé, avec sa ligne" "README.md:11 : lien cassé : docs/absent.md" "echo '[x](docs/absent.md)' >> README.md"
essai "document renommé" "lien cassé : ../README.md" "mv README.md LISEZMOI.md"
essai "majuscule fausse" "lien cassé : docs/Architecture.md" "echo '[x](docs/Architecture.md)' >> README.md"
essai "fichier ignoré par Git" "lien cassé : prive.md" "echo '[x](prive.md)' >> README.md"
essai "ancre absente" "aucun titre pour l'ancre : docs/architecture.md#autre" "echo '[x](docs/architecture.md#autre)' >> README.md"
essai "image absente" "lien cassé : logo.png" "echo '<img src=\"logo.png\">' >> README.md"
essai "référence cassée" "lien cassé : absent.md" "echo '[y]: absent.md' >> README.md"
essai "chemin hors du dépôt" "lien cassé : ../autre.md" "echo '[x](../autre.md)' >> README.md"

mkdir vide
if GIT_CEILING_DIRECTORIES="$dossier" perl "$script" vide > sortie 2>&1 || ! grep -qF "est-ce un dépôt Git" sortie; then echo "ÉCHEC : hors dépôt"; cat sortie; exit 1; fi
echo "ok : dossier sans dépôt Git"
