# Publication d'une version

Une action GitHub qui écrit les notes de version à partir des PR fusionnées depuis la version précédente, puis crée le tag et la release avec ses fichiers. Elle se place après [`next-version`](../next-version/README.md), quand tout est compilé et testé.

```yaml
permissions:
  contents: write # tag et release
  pull-requests: read # titres des PR
steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
    with:
      ref: ${{ github.sha }}
      fetch-depth: 0 # l'historique est nécessaire
  # Ici, récupérer dans output/ les fichiers à publier.
  - uses: Fugeekies/CI-Tools/actions/publish-release@<commit de CI-Tools>
    with:
      tag: v${{ needs.version.outputs.version }}
      previous-tag: ${{ needs.version.outputs.previous_tag }}
      title: MonProjet v${{ needs.version.outputs.version }}
      files: output/*
```

| Paramètre | Rôle |
| --- | --- |
| `tag` | Tag à créer sur le commit courant, obligatoire |
| `previous-tag` | Version précédente, vide pour une première version |
| `title` | Titre de la release, le tag par défaut |
| `introduction` | Texte Markdown placé avant la liste des changements, par exemple l'installation |
| `files` | Fichiers à joindre, un chemin ou un motif par ligne |
| `dry-run` | `true` : écrit les notes dans le résumé de l'exécution, sans rien créer |

L'action s'arrête avant de créer le tag si un fichier manque, si l'historique est incomplet ou si le tag existe déjà.

Elle écrit dans le dépôt : comme pour [`code-graph`](../code-graph/README.md), le projet désigne un commit précis de CI-Tools, et non `@v2`.
