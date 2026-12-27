# CI-Tools

Contrôles génériques, écrits une fois pour tous les projets :

- `checks.yml`, un workflow GitHub Actions que chaque projet appelle par version, sans le copier ;
- `hooks/pre-commit`, un hook Git copié dans chaque projet, qui voit l'erreur avant l'envoi du code.

Un contrôle entre ici seulement s'il fonctionne dans n'importe quel dépôt, quel que soit son langage. Ce qui varie passe par des paramètres. La compilation et les tests restent dans chaque projet.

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

## `hooks/pre-commit`

Il regarde seulement les fichiers du commit et s'arrête sur :

- un secret (gitleaks, avec les mêmes exceptions que la CI) ;
- un conflit de fusion oublié ;
- un fichier de plus de 5 Mo. Pour changer la limite : `git config hooks.maxFileSizeMB 20`.

Installer dans un projet, une seule fois :

1. Copier `hooks/pre-commit` dans `.githooks/pre-commit`.
2. Ajouter `.githooks/* text eol=lf` à `.gitattributes`.
3. Committer avec `git add --chmod=+x .githooks/pre-commit`, pour que le hook démarre aussi sous Linux et macOS.

Activer sur chaque PC :

1. Installer gitleaks, une fois par PC : `winget install -e --id Gitleaks.Gitleaks` (la CI utilise la version 8.30.1).
2. Dans le projet, après chaque clone : `git config core.hooksPath .githooks`

En cas de fausse alerte, `git commit --no-verify` passe outre. La CI reste la vraie barrière.

## Versions

Pour les workflows, les projets appellent un tag. Une correction compatible déplace `v1`. Un changement qui peut casser un projet crée `v2`.

Ce dépôt doit rester public : un projet public ne peut pas appeler un workflow rangé dans un dépôt privé.
