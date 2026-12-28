# Contrôle du guide multilingue

Vérifie un guide Markdown rangé avec un dossier par langue (`docs/guide/fr/`, `docs/guide/en/`…) :

- les mêmes pages existent dans toutes les langues, avec un sommaire `README.md` ;
- chaque page commence par le sélecteur de langue : la langue de la page en gras, un lien vers la même page dans les autres, et le retour au sommaire ;
- le `README.md` du dépôt mène au guide de chaque langue ;
- les liens, les images et les ancres du guide et de ce `README.md` mènent quelque part.

Première ligne attendue, ici pour `fr/faq.md` :

```markdown
← [Sommaire](README.md) · [English](../en/faq.md) · **Français**
```

Les langues viennent des dossiers et leurs noms des liens : rien n'est à déclarer. Les adresses web ne sont pas appelées, et la qualité des traductions n'est pas jugée.

Dans un projet, donner le dossier du guide à `checks.yml` :

```yaml
    uses: Fugeekies/CI-Tools/.github/workflows/checks.yml@v2
    with:
      guide: docs/guide
```

En local : `perl actions/guide-check/check_guide.pl ../mon-projet docs/guide`. Perl est fourni avec Git pour Windows.
