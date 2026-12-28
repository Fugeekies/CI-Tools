# Configuration des dépôts

Chaque lundi, le workflow `Repo config` compare les dépôts publics du compte à une référence commune. Il signale les écarts et ne corrige rien. Un écart met le workflow en échec, et le détail est dans le résumé de l'exécution. Un nouveau dépôt public est contrôlé sans rien déclarer.

| Fichier | Contenu |
| --- | --- |
| `reference.json` | Fichiers attendus, réglages de sécurité, profil de chaque dépôt |
| `ruleset.json` | Règles attendues sur la branche par défaut, au format d'import de GitHub |
| `check_config.py` | La comparaison, en lecture seule et sans dépendance externe |

## Profils

- `project`, par défaut : un projet complet, avec au moins un contrôle obligatoire qui lui est propre (compilation, tests).
- `tool` : un dépôt d'outils, à déclarer dans `repositories`.

`ignored` liste les dépôts à ne pas contrôler. Les forks et les dépôts archivés sont toujours ignorés.

## Droits

Sans jeton, le contrôle lit les fichiers et les règles de branche. La détection de secrets et les alertes Dependabot apparaissent en « Non vérifié ».

Pour les lire aussi, créer un jeton « fine-grained » limité aux dépôts à contrôler, avec la seule permission « Administration » en lecture. L'ajouter à ce dépôt comme secret d'Actions, sous le nom `CONFIG_READ_TOKEN`.

## Limites

- Les dépôts privés ne sont pas contrôlés : les exécutions de ce dépôt sont publiques.
- Les réglages de fusion du dépôt (titre du commit de squash, suppression de la branche) ne sont pas contrôlés : les lire demande un droit d'écriture.
- Les exceptions du ruleset (`bypass_actors`) ne sont pas comparées.
- GitHub suspend les workflows planifiés d'un dépôt public après 60 jours sans activité. Il suffit alors de réactiver le workflow dans l'onglet Actions.
- La structure des dossiers, décrite dans [AI-Tools](https://github.com/Fugeekies/AI-Tools/blob/main/skills/organize-files/SKILL.md), n'est pas encore contrôlée.

## Aligner un dépôt

Dans **Settings > Rules > Rulesets**, importer `ruleset.json`, puis ajouter les contrôles propres au projet à la liste des contrôles obligatoires. Supprimer ensuite l'ancien ruleset : GitHub applique la règle la plus stricte quand deux rulesets se recouvrent.

Lancer la comparaison à la main : onglet **Actions**, workflow **Repo config**, bouton **Run workflow**.
