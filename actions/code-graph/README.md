# Graphe du code

Une action GitHub qui dessine les dépendances d'un projet et les garde à jour toute seule. Aucune dépendance externe : un script Python qui n'utilise que la bibliothèque standard.

À chaque changement de `main`, elle réécrit la branche `code-graph` du projet :

- `README.md` : diagrammes des modules et de leurs dossiers, et fichiers les plus utilisés, affichés par GitHub ;
- `code-graph.json` : une ligne par fichier (ce qu'il déclare, utilise, et ce qui l'utilise), pour n'importe quelle IA.

Le graphe a sa propre branche pour deux raisons : `main` peut rester protégée, et aucune pull request n'est encombrée par un fichier généré.

## Installer dans un projet

1. Créer `.github/workflows/code-graph.yml` :

   ```yaml
   name: Code graph
   on:
     push:
       branches: [main]
     workflow_dispatch:
   concurrency:
     group: code-graph
     cancel-in-progress: true
   permissions:
     contents: write
   jobs:
     graph:
       if: github.ref == 'refs/heads/main'
       runs-on: ubuntu-latest
       timeout-minutes: 5
       steps:
         - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
         - uses: Fugeekies/CI-Tools/actions/code-graph@<commit de CI-Tools>
   ```

2. Signaler le graphe aux IA dans `AGENTS.md` :

   ```markdown
   ## Graphe du code

   La branche `code-graph`, générée à chaque changement de `main`, donne pour chaque fichier ce qu'il déclare (`declares`), utilise (`uses`) et ce qui l'utilise (`used_by`). Avant de modifier du code partagé, chercher ce qui en dépend : `git fetch origin code-graph`, puis `git show FETCH_HEAD:code-graph.json | grep "NomCherché"`. L'analyse est textuelle et date du dernier `main` : vérifier dans le code.
   ```

`contents: write` sert seulement à écrire la branche `code-graph`. Le projet désigne un commit précis de CI-Tools : une modification faite ici ne s'exécute pas chez lui avec ce droit avant d'avoir été choisie.

## Ce qu'elle sait lire

- Langages : Kotlin, Java, Scala, C#, Razor, TypeScript, JavaScript, Vue, Svelte, Python, Go, Rust, Swift, Dart, PHP, Ruby. Kotlin et C# ont été vérifiés sur de vrais projets, les autres sont seulement prévus.
- Modules : projets .NET et Gradle avec leurs dépendances déclarées. Pour les autres (`package.json`, `Cargo.toml`, `go.mod`, `pom.xml`…), les liens viennent du code.

Essayer en local : `python actions/code-graph/code_graph.py ../mon-projet sortie`
