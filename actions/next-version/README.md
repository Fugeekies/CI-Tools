# Prochaine version

Une action GitHub qui calcule la prochaine version d'un projet d'après son dernier tag `vX.Y.Z`. Elle ne crée ni tag ni release. Elle fonctionne sous Linux et Windows.

```yaml
- uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
  with:
    fetch-depth: 0 # les tags sont nécessaires
- id: version
  uses: Fugeekies/CI-Tools/actions/next-version@v2
  with:
    bump: ${{ inputs.bump }} # Majeur, Mineur ou Patch
```

| Sortie | Exemple | Contenu |
| --- | --- | --- |
| `version` | `1.2.0` | Prochaine version |
| `tag` | `v1.2.0` | Tag à créer |
| `previous-tag` | `v1.1.3` | Dernier tag, vide pour une première version |

Sans aucun tag, le calcul part de `0.0.0`. Les tags d'une autre forme (`v1`, `v1.2.0-beta`) sont ignorés. Sans `fetch-depth: 0`, l'action s'arrête au lieu de repartir de zéro.

Vérifier que la version part bien de `main` reste à la charge du projet.
