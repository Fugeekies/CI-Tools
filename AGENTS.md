# Consignes de CI-Tools

## Projet

Contrôles, actions et hooks écrits une fois pour tous les projets. Rien ici ne dépend d'un projet ou d'un langage : ce qui varie passe par des paramètres.

## Commandes

```bash
for t in tests/*.sh; do bash "$t"; done          # essais, sous Linux ou Git Bash (gitleaks nécessaire pour hooks.sh)
for t in tests/*_test.py; do python3 "$t"; done  # essais des scripts Python
```

## Organisation

- `.github/workflows/` : `checks.yml`, `pages.yml` et `dependabot-merge.yml` sont appelés par les projets ; les autres servent à ce dépôt.
- `actions/<nom>/` : une action par dossier (`action.yml`, son script, son `README.md`). `actions/lib/` : code partagé entre actions.
- `hooks/` : hooks Git copiés dans les projets.
- `repo-config/` : référence commune (fichiers attendus, réglages) et contrôle hebdomadaire.
- `scripts/` : publication de ce dépôt. `tests/` : un fichier d'essais par script.

## Conventions

- Textes et commentaires en français. Noms des actions, dossiers et paramètres en anglais.
- Scripts sans dépendance à installer, qui marchent sous Linux et Windows : bash, Perl ou la bibliothèque standard de Python.
- Chaque action a des essais, y compris de ses refus, pas seulement du cas normal.
- Actions externes désignées par leur commit complet, avec la version en commentaire.
- Jamais de commit direct sur `main`. PR en brouillon, titre selon Conventional Commits, description en français.

## Versions

Les projets suivent `v2`. Renommer ou retirer une action, un paramètre ou une sortie peut casser un projet : version Majeur. Un workflow réutilisable qui appelle une action de ce dépôt la désigne par la version majeure en cours.
