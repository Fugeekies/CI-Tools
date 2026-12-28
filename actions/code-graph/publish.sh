#!/usr/bin/env bash
# Remplace la branche code-graph par un seul commit qui contient les fichiers du dossier donné.
# Ni la branche courante ni les fichiers du dépôt ne sont touchés.
set -euo pipefail
dossier="$1"
arbre="$(for fichier in "$dossier"/*; do
  printf '100644 blob %s\t%s\n' "$(git hash-object -w --no-filters "$fichier")" "$(basename "$fichier")"
done | git mktree)"
commit="$(git -c user.name='github-actions[bot]' \
  -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
  commit-tree "$arbre" -m "Graphe du code de $(git rev-parse --short HEAD)")"
git push --force origin "$commit:refs/heads/code-graph"
