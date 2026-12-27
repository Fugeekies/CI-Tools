# CI-Tools

Workflows GitHub Actions génériques, écrits une fois et appelés par chaque projet. Rien n'est copié : un projet choisit la version qu'il utilise.

Un workflow entre ici seulement s'il fonctionne dans n'importe quel dépôt, quel que soit son langage. Ce qui varie passe par des paramètres. La compilation et les tests restent dans chaque projet.

## `controles.yml`

| Contrôle | Outil | Paramètre | Exceptions du projet |
| --- | --- | --- | --- |
| Secrets dans tout l'historique | gitleaks | `secrets` | `.gitleaks.toml`, `.gitleaksignore` |
| Erreurs dans les workflows | actionlint | `workflows` | `.github/actionlint.yaml` |
| Liens internes des fichiers Markdown | remark-validate-links | `liens` | `.remarkignore` |

Dans un projet, créer `.github/workflows/controles.yml` :

```yaml
name: Contrôles
on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  controles:
    if: github.event_name == 'push' || !github.event.pull_request.draft
    uses: Fugeekies/CI-Tools/.github/workflows/controles.yml@v1
    # with:
    #   liens: false
```

## Versions

Les projets appellent un tag. Une correction compatible déplace `v1`. Un changement qui peut casser un projet crée `v2`.

Ce dépôt doit rester public : un projet public ne peut pas appeler un workflow rangé dans un dépôt privé.
