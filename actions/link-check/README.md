# Contrôle des liens

Vérifie que les liens, les images et les ancres de tous les fichiers Markdown du dépôt mènent quelque part. Utile surtout quand des documents changent de place ou de nom.

- La liste des fichiers vient de Git : un lien vers un fichier ignoré est cassé, et une majuscule fausse est signalée même sous Windows.
- Les blocs de code et les adresses web sont ignorés. Un chemin cité sans lien (`` `docs/roadmap.md` ``) n'est pas vérifié.

Dans un projet, l'activer dans `checks.yml` :

```yaml
    uses: Fugeekies/CI-Tools/.github/workflows/checks.yml@v2
    with:
      links: true
```

En local : `perl actions/link-check/check_links.pl ../mon-projet`. Perl est fourni avec Git pour Windows.
