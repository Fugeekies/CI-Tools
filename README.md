# CI-Tools

Workflows GitHub Actions génériques, écrits une fois et appelés par chaque projet. Rien n'est copié : un projet choisit la version qu'il utilise.

Un workflow entre ici seulement s'il fonctionne dans n'importe quel dépôt, quel que soit son langage. Ce qui varie passe par des paramètres. La compilation et les tests restent dans chaque projet.

## `checks.yml`

| Contrôle | Outil | Paramètre | Exceptions du projet |
| --- | --- | --- | --- |
| Secrets dans tout l'historique | gitleaks | `secrets` | `.gitleaks.toml`, `.gitleaksignore` |
| Erreurs dans les workflows | actionlint | `workflows` | `.github/actionlint.yaml` |

Dans un projet, créer `.github/workflows/checks.yml` :

```yaml
name: Checks
on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  checks:
    if: github.event_name == 'push' || !github.event.pull_request.draft
    uses: Fugeekies/CI-Tools/.github/workflows/checks.yml@v1
    # with:
    #   secrets: false
```

## Versions

Les projets appellent un tag. Une correction compatible déplace `v1`. Un changement qui peut casser un projet crée `v2`.

Ce dépôt doit rester public : un projet public ne peut pas appeler un workflow rangé dans un dépôt privé.

## Graphe du code

[`code-graph/`](code-graph/README.md) est une action qui dessine les dépendances d'un projet et les garde à jour sur une branche à part, pour les humains et pour les IA.
