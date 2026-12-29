# CI-Tools

Contrôles génériques, écrits une fois pour tous les projets :

- `checks.yml`, un workflow GitHub Actions que chaque projet appelle par version, sans le copier ;
- `pages.yml`, un workflow du même genre qui publie le site d'un projet ;
- `dependabot-merge.yml`, qui fusionne seules les petites mises à jour de Dependabot ;
- `actions/`, des actions que les workflows des projets utilisent une par une ;
- `hooks/`, deux hooks Git copiés dans chaque projet, qui voient l'erreur avant l'envoi du code.

Un contrôle entre ici seulement s'il fonctionne dans n'importe quel dépôt, quel que soit son langage. Ce qui varie passe par des paramètres. La compilation et les tests restent dans chaque projet.

## `checks.yml`

| Contrôle | Outil | Paramètre | Exceptions du projet |
| --- | --- | --- | --- |
| Secrets dans tout l'historique | gitleaks | `secrets` | `.gitleaks.toml`, `.gitleaksignore` |
| Erreurs dans les workflows | actionlint | `workflows` | `.github/actionlint.yaml` |
| Titre de la PR selon Conventional Commits | aucun | `pr-title`, désactivé par défaut | PR ouvertes par un bot |
| Guide en plusieurs langues : pages, sélecteur, liens et ancres | [`guide-check`](actions/guide-check/README.md) | `guide`, vide par défaut | aucune |
| Liens entre tous les documents Markdown | [`link-check`](actions/link-check/README.md) | `links`, désactivé par défaut | aucune |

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
    uses: Fugeekies/CI-Tools/.github/workflows/checks.yml@v2
    # with:
    #   secrets: false
    #   pr-title: true # ajouter alors « edited » aux types de pull_request
    #   guide: docs/guide
    #   links: true
```

## `pages.yml`

Publie un dossier du projet sur GitHub Pages, tel quel. Seul ce dossier est publié, jamais le reste du dépôt.

Dans un projet, créer `.github/workflows/pages.yml` :

```yaml
name: Pages
on:
  push:
    branches: [main]
    paths:
      - "site/**"
      - ".github/workflows/pages.yml"
  workflow_dispatch:
permissions:
  contents: read
  pages: write
  id-token: write
jobs:
  pages:
    uses: Fugeekies/CI-Tools/.github/workflows/pages.yml@<commit de CI-Tools>
    # with:
    #   path: docs/site # « site » par défaut
```

- Dans **Settings > Pages** du projet, choisir la source « GitHub Actions ».
- Ne pas ajouter de `concurrency` avec le groupe `pages` : le workflow commun s'en charge déjà.
- Ce workflow peut modifier le site public : le projet désigne donc un commit précis de CI-Tools, et non `@v2`.

## `dependabot-merge.yml`

Active la fusion automatique d'une PR de Dependabot. GitHub la fusionne quand tous les contrôles **obligatoires** de la branche sont verts.

| PR de Dependabot | Fusion |
| --- | --- |
| Correctif ou mineure (`1.2.0` → `1.3.0`) | automatique |
| Majeure, ou type inconnu. Un groupe suit sa plus grosse mise à jour | à la main |
| Modifie un workflow : le jeton de GitHub Actions n'en a pas le droit | à la main |
| Contient un commit qui ne vient pas de Dependabot | à la main |
| Branche sans aucun contrôle obligatoire | à la main |

Dans un projet, créer `.github/workflows/dependabot-merge.yml` :

```yaml
name: Dependabot
on:
  pull_request:
    types: [opened, synchronize, reopened]
permissions: {}
jobs:
  merge:
    permissions:
      contents: write
      pull-requests: write
    uses: Fugeekies/CI-Tools/.github/workflows/dependabot-merge.yml@<commit de CI-Tools>
```

Dans son `.github/dependabot.yml`, grouper les petites mises à jour à part des majeures, et laisser passer quelques jours avant de proposer une nouvelle version :

```yaml
version: 2
updates:
  - package-ecosystem: nuget
    directory: /
    schedule:
      interval: monthly
    cooldown:
      default-days: 7
    groups:
      minor:
        update-types: [minor, patch]
      major:
        update-types: [major]
```

- Dans **Settings > General**, cocher « Allow auto-merge ».
- Rendre obligatoires, dans les règles de `main`, tous les contrôles qui doivent bloquer : un contrôle facultatif en échec n'arrête pas la fusion.
- Pour mettre une PR à jour avec `main`, commenter `@dependabot rebase`. Le bouton « Update branch » ajoute un commit, et la PR repasse à la main.
- Une fusion faite par GitHub Actions ne lance pas les workflows de `main` déclenchés par `push` (CI, graphe du code). Ils tournent à la fusion suivante.
- Ce workflow peut écrire dans le dépôt : le projet désigne donc un commit précis de CI-Tools, et non `@v2`.

## Hooks

`pre-commit` regarde seulement les fichiers du commit et s'arrête sur :

- un secret (gitleaks, avec les mêmes exceptions que la CI) ;
- un conflit de fusion oublié ;
- un fichier de plus de 5 Mo. Pour changer la limite : `git config hooks.maxFileSizeMB 20`.

`commit-msg` vérifie que la première ligne du message suit [Conventional Commits](https://www.conventionalcommits.org/fr/v1.0.0/) :

```text
type(portée facultative): description
```

Types : `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Un `!` avant les deux-points signale une rupture de compatibilité. Les messages écrits par Git (fusion, annulation, `fixup!`) passent.

Avec des fusions en « squash », c'est le titre de la PR qui devient le commit de `main` : activer aussi `pr-title`, et choisir « Pull request title » comme message par défaut dans les réglages du dépôt.

Installer dans un projet, une seule fois :

1. Copier les fichiers de `hooks/` dans `.githooks/`.
2. Ajouter `.githooks/* text eol=lf` à `.gitattributes`.
3. Committer avec `git add --chmod=+x .githooks/*`, pour que les hooks démarrent aussi sous Linux et macOS.

Activer sur chaque PC :

1. Installer gitleaks, une fois par PC : `winget install -e --id Gitleaks.Gitleaks` (la CI utilise la version 8.30.1).
2. Dans le projet, après chaque clone : `git config core.hooksPath .githooks`

Dans CI-Tools même, les hooks ne sont pas copiés : `git config core.hooksPath hooks` les active directement.

En cas de fausse alerte, `git commit --no-verify` passe outre. La CI reste la vraie barrière.

## Versions

Les projets suivent un tag majeur, `v2`. Pour publier `main` : onglet Actions, workflow « Release », bouton « Run workflow ». Il attend la fin de la CI de `main` (10 minutes au plus), s'arrête si elle n'est pas verte, crée une version exacte (`v2.1.0`) et déplace `v2` dessus.

- **Patch** ou **Mineur** : les projets reçoivent la nouvelle version sans rien changer.
- **Majeur** : pour un changement qui peut casser un projet. `v3` est créé et `v2` ne bouge pas.

En cas de problème, un projet peut appeler une version exacte, par exemple `@v2.1.0`, le temps de corriger.

### Passer de `v1` à `v2`

Les actions sont maintenant dans `actions/`. `v1` reste en ligne, sans nouveautés.

| Avant | Après |
| --- | --- |
| `Fugeekies/CI-Tools/.github/workflows/checks.yml@v1` | `Fugeekies/CI-Tools/.github/workflows/checks.yml@v2` |
| `Fugeekies/CI-Tools/next-version@v1` | `Fugeekies/CI-Tools/actions/next-version@v2` |
| `Fugeekies/CI-Tools/benchmark-report@v1` | `Fugeekies/CI-Tools/actions/benchmark-report@v2` |
| `code-graph` et `publish-release`, désignés par un commit | `actions/code-graph` et `actions/publish-release`, avec un commit de la `v2` |

Les paramètres et les sorties ne changent pas.

Ce dépôt doit rester public : un projet public ne peut pas appeler un workflow rangé dans un dépôt privé.

## Graphe du code

[`actions/code-graph/`](actions/code-graph/README.md) est une action qui dessine les dépendances d'un projet et les garde à jour sur une branche à part, pour les humains et pour les IA.

## Prochaine version

[`actions/next-version/`](actions/next-version/README.md) est une action qui calcule la prochaine version (Majeur, Mineur ou Patch) d'après le dernier tag. La release de CI-Tools utilise le même calcul.

## Publication d'une version

[`actions/publish-release/`](actions/publish-release/README.md) est une action qui écrit les notes de version d'après les PR fusionnées, puis crée le tag et la release d'un projet. CI-Tools garde son propre script, `scripts/release.sh`, car sa release déplace aussi la version majeure.

## Rapport de performance

[`actions/benchmark-report/`](actions/benchmark-report/README.md) est une action qui transforme les mesures d'un projet en un rapport identique partout, dans le résumé de l'exécution et en fichier joint.

## Structure des projets

L'organisation commune des dossiers et des documents est décrite dans [AI-Tools](https://github.com/Fugeekies/AI-Tools/blob/main/skills/organize-files/SKILL.md), par un skill copié dans chaque projet.

## Configuration des dépôts

[`repo-config/`](repo-config/README.md) compare chaque semaine les réglages et les fichiers des dépôts publics à une référence commune. Le contrôle signale les écarts, sans rien corriger.
