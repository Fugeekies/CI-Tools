#!/usr/bin/env bash
# Essaie actions/guide-check/check_guide.pl sur un petit guide temporaire.
set -euo pipefail
script="$(cd "$(dirname "$0")/.." && pwd)/actions/guide-check/check_guide.pl"
dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
cd "$dossier"

# Un guide juste, en français et en anglais, avec les cas qui ne doivent pas alerter.
prepare() {
  rm -rf depot
  mkdir -p depot/docs/guide/fr depot/docs/guide/en "depot/docs/mes images"
  cd depot
  echo image > "docs/mes images/été.png"
  printf '%s\n' '[Français](#français) · [English](#english) · <img src="docs/mes%20images/%C3%A9t%C3%A9.png">' '## Français' \
    '[Guide](docs/guide/fr/README.md)' '## English' '[Guide](docs/guide/en/README.md)' > README.md
  printf '%s\n' '**Français** · [English](../en/README.md)' '# Sommaire' '[Réglages](page.md#à-propos---mise-à-jour-)' > docs/guide/fr/README.md
  printf '%s\n' '← [Sommaire](README.md) · **Français** · [English](../en/page.md)' '# Page' '## À propos : « mise à jour »' '## Suite' '## Suite' \
    '[Second](#suite-1) [Web](https://example.com/absent#x) `[code](absent.md)`' '```' '[bloc](absent.md)' '# Faux titre' '```' > docs/guide/fr/page.md
  printf '%s\r\n' '[Français](../fr/README.md) · **English**' '# Contents' '![Image](<../../mes%20images/%C3%A9t%C3%A9.png>)' > docs/guide/en/README.md
  printf '%s\n' '← [Contents](README.md) · [Français](../fr/page.md) · **English**' '# Page' '[Folder](../fr)' > docs/guide/en/page.md
}
# essai <nom> <texte attendu, vide si tout est juste> <commande qui abîme le guide>
essai() {
  local resultat=juste attendu=juste
  prepare
  eval "$3"
  cd ..
  if [ -n "$2" ]; then attendu=erreur; fi
  perl "$script" depot "${GUIDE:-docs/guide}" > sortie 2>&1 || resultat=erreur
  if [ "$resultat" != "$attendu" ] || ! grep -qF -- "$2" sortie; then echo "ÉCHEC : $1"; cat sortie; exit 1; fi
  # Une seule faute ne doit donner qu'une alerte.
  if [ -n "$2" ] && [ "$(grep -c '^::error' sortie)" != "${ALERTES:-1}" ]; then echo "ÉCHEC : $1, nombre d'alertes"; cat sortie; exit 1; fi
  echo "ok : $1"
}

essai "guide juste" "" true
GUIDE=./docs/guide/ essai "dossier avec ./ et / final" "" true
# Deux alertes : la page absente, et le lien du sélecteur vers elle.
ALERTES=2 essai "page absente" "docs/guide/en/seule.md:1 : page absente en « en »" \
  "sed 's#en/page.md#en/seule.md#' docs/guide/fr/page.md > docs/guide/fr/seule.md"
essai "lien de langue absent" "n'a pas [English](../en/page.md)" "sed -i '1s/ · \[English\].*//' docs/guide/fr/page.md"
essai "lien de langue vers une autre page" "n'a pas [English](../en/page.md)" "sed -i '1s#../en/page.md#../en/README.md#' docs/guide/fr/page.md"
essai "langue de la page pas en gras" "n'a pas **English**" "sed -i '1s/\*\*English\*\*/English/' docs/guide/en/page.md"
essai "sommaire absent du sélecteur" "pas de lien vers le sommaire" "sed -i '1s/← \[Sommaire\](README.md) · //' docs/guide/fr/page.md"
essai "README sans une langue" "pas de lien vers docs/guide/en/README.md" "sed -i '\$d' README.md"
essai "lien cassé" "docs/guide/fr/page.md:11 : lien cassé : absent.md" "echo '[x](absent.md)' >> docs/guide/fr/page.md"
essai "image cassée" "lien cassé : non.png" "echo '<img alt=\"x\" src=\"non.png\">' >> README.md"
essai "ancre d'une autre page" "aucun titre pour l'ancre : page.md#absente" "echo '[x](page.md#absente)' >> docs/guide/en/README.md"
essai "ancre du README" "aucun titre pour l'ancre : #deutsch" "echo '[Deutsch](#deutsch)' >> README.md"
essai "titre dans un bloc de code" "aucun titre pour l'ancre : #faux-titre" "echo '[x](#faux-titre)' >> docs/guide/fr/page.md"
essai "une seule langue" "Moins de deux langues" "rm -r docs/guide/en"
GUIDE=docs/absent essai "dossier absent" "Moins de deux langues" true
