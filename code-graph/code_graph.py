#!/usr/bin/env python3
"""Graphe du code d'un dépôt Git, sans dépendance externe.

Usage : python code_graph.py <dépôt> <dossier de sortie>

Écrit deux fichiers :
  README.md        diagrammes Mermaid, affichés par GitHub
  code-graph.json  une ligne par fichier (déclare, utilise, utilisé par), pour les outils et les IA

L'analyse lit le texte, sans compiler : un lien existe quand un fichier cite un nom déclaré par un autre.
"""
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path, PurePosixPath
from urllib.parse import quote

SOURCES = set(".kt .java .scala .cs .razor .vue .svelte .ts .tsx .js .jsx .mjs .py .go .rs .swift .dart .php .rb".split())
# Fichiers qui déclarent un composant portant leur nom.
COMPONENTS = {".razor", ".vue", ".svelte"}
# Langages où chaque fichier donne son paquet et importe les noms un par un.
PACKAGED = {".kt", ".java", ".scala"}
MANIFESTS = {"build.gradle", "build.gradle.kts", "pom.xml", "package.json", "Cargo.toml", "go.mod",
             "pyproject.toml", "pubspec.yaml", "composer.json", "Package.swift"}

C_NOISE = re.compile(
    r'"""[\s\S]*?"""|//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'')
HASH_NOISE = re.compile(
    r'"""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|#[^\n]*|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'')
# Dans une page, les attributs entre guillemets contiennent du code : seuls les commentaires partent.
MARKUP_NOISE = re.compile(r'@\*[\s\S]*?\*@|<!--[\s\S]*?-->|/\*[\s\S]*?\*/')
# Les textes simples en argument partent en premier : ils peuvent être imbriqués dans une chaîne ou un attribut.
ARGUMENT = re.compile(r'([(\[,][ \t]*)"[\w. -]*"')

TYPE = re.compile(
    r"^([ \t]*)((?:[\w@]+(?:\([^)\n]*\))?[ \t]+)*?)"
    r"(?:class|interface|object|record|struct|enum|trait|protocol|typealias|type)[ \t]+"
    r"(?:(?:class|struct)[ \t]+)?([A-Z]\w*)", re.M)
FUNCTION = re.compile(
    r"^((?:\w+[ \t]+)*?)(?:fun|function|def|func|fn)[ \t]+(?:<[^>\n]*>[ \t]*)?(?:[\w.<>?*, ]+\.)?(\w+)[ \t]*[(<\[]", re.M)
EXTENSION = re.compile(r"\bstatic[ \t]+[^\n=;(]*?(\w+)(?:<[^>\n]*>)?\(\s*this\s")  # C#
VALUE = re.compile(r"^((?:\w+[ \t]+)*?)(?:val|var|const|let)[ \t]+(?:[\w<>?]+\.)?(\w+)", re.M)
PACKAGE = re.compile(r"^\s*package\s+([\w.]+)", re.M)
IMPORT = re.compile(r"^\s*import\s+(?:static\s+)?([\w.]+)(\.\*)?", re.M)
TEST = re.compile(r"(?i:^(?:.*[._-])?(?:tests?|__tests__|specs?)$)|[a-z]Tests?$")


def sources(repo):
    out = subprocess.run(["git", "-C", str(repo), "ls-files", "-z"], capture_output=True, check=True).stdout
    return sorted(p for p in out.decode("utf-8", "surrogateescape").split("\0") if p)


def read(repo, path):
    file = repo / path
    # Un lien symbolique pourrait sortir du dépôt.
    if file.is_symlink() or not file.is_file():
        return ""
    return file.read_text(encoding="utf-8-sig", errors="replace")


def find_modules(repo, paths):
    """Dossier de chaque module -> nom, dépendances déclarées (None si le format n'est pas lu)."""
    modules, by_project = {}, {}
    for path in paths:
        p = PurePosixPath(path)
        if p.suffix in (".csproj", ".fsproj", ".vbproj"):
            modules[str(p.parent)] = {"name": p.stem, "manifest": path}
        elif p.name in MANIFESTS:
            name = repo.name if str(p.parent) == "." else p.parent.name
            modules.setdefault(str(p.parent), {"name": name, "manifest": path})
    modules.setdefault(".", {"name": repo.name, "manifest": None})
    names = Counter(m["name"] for m in modules.values())
    for folder, m in modules.items():
        if names[m["name"]] > 1:
            m["name"] = folder if folder != "." else f"{m['name']} (racine)"
        by_project[folder.replace("/", ".").lower()] = folder

    for folder, m in modules.items():
        m["declared"] = None
        manifest = m["manifest"] or ""
        text = read(repo, manifest) if manifest else ""
        found = set()
        if manifest.endswith("proj"):
            for ref in re.findall(r'<ProjectReference\s+Include="([^"]+)"', text):
                target = os.path.normpath(os.path.join(folder, ref.replace("\\", "/"))).replace("\\", "/")
                found.add(str(PurePosixPath(target).parent))
        elif "build.gradle" in manifest:
            text = C_NOISE.sub(lambda n: n[0] if n[0][0] in "\"'" else " ", text)
            refs = re.findall(r"\bprojects((?:\.\w+)+)", text)
            refs += re.findall(r"""\bproject\(\s*(?:path\s*[:=]\s*)?["']:([^"']+)["']""", text)
            for ref in refs:
                key = re.sub(r"[-_]", "", ref.strip(".:").replace(":", ".")).lower()
                matches = [f for k, f in by_project.items()
                           if re.sub(r"[-_]", "", k) == key or re.sub(r"[-_]", "", k).endswith("." + key)]
                if len(matches) == 1:
                    found.add(matches[0])
        else:
            continue
        m["declared"] = {f for f in found if f in modules and f != folder}
    return modules


def owner(path, modules):
    for parent in PurePosixPath(path).parents:
        if str(parent) in modules:
            return str(parent)
    return "."


def parse(path, raw):
    ext = PurePosixPath(path).suffix
    noise = MARKUP_NOISE if ext in COMPONENTS else HASH_NOISE if ext in (".py", ".rb") else C_NOISE
    code = noise.sub(" ", ARGUMENT.sub(r"\1", raw))
    # Les types imbriqués sont plus en retrait que les types du fichier.
    types = [(len(m[1].expandtabs(4)), m[2], m[3]) for m in TYPE.finditer(code)]
    level = min((t[0] for t in types), default=0)
    declared = {name for indent, mods, name in types if indent == level and "private" not in mods.split()}
    if ext in COMPONENTS:
        declared = {PurePosixPath(path).stem}
    else:
        declared |= {m[2] for m in FUNCTION.finditer(code) if "private" not in m[1].split()}
        # Ailleurs, une valeur au premier niveau peut être une simple variable de script.
        declared |= {m[2] for m in VALUE.finditer(code)
                     if ("export" in m[1].split() or ext in PACKAGED) and "private" not in m[1].split()}
    extensions = set(EXTENSION.findall(code)) if ext == ".cs" else set()
    package = PACKAGE.search(code) if ext in PACKAGED else None
    body = IMPORT.sub(" ", code) if ext in PACKAGED else code
    return {
        "declares": declared | extensions,
        "extensions": extensions,
        "package": package[1] if package else "",
        "imports": {m[1] for m in IMPORT.finditer(code) if not m[2]} if ext in PACKAGED else set(),
        "wildcards": {m[1] for m in IMPORT.finditer(code) if m[2]} if ext in PACKAGED else set(),
        "names": set(re.findall(r"(?<![\w.])[A-Za-z_]\w*", body)),
        "calls": set(re.findall(r"\b[A-Za-z_]\w*(?=[ \t]*[(<])|(?<=::)[a-z]\w*", body)),
        "tags": set(re.findall(r"(?:<|typeof\((?:\w+\.)*)([A-Z]\w*)", body)),
        "members": set(re.findall(r"\.([A-Za-z_]\w*)[ \t]*[(<]", body)),
    }


def link(files, modules):
    """Pour chaque fichier, les fichiers dont il cite une déclaration."""
    index = defaultdict(set)
    for path, f in files.items():
        for name in f["declares"]:
            index[name].add(path)

    reachable = {}
    for folder in modules:
        seen, todo = {folder}, [folder]
        while todo:
            for dep in modules[todo.pop()]["declared"] or ():
                if dep not in seen:
                    seen.add(dep)
                    todo.append(dep)
        reachable[folder] = None if modules[folder]["declared"] is None else seen

    def packaged(path, f):
        found = set()
        for name in f["imports"]:
            parts = name.split(".")
            for i in range(1, len(parts)):  # a.b.Type ou a.b.Type.Membre
                found |= {t for t in index.get(parts[i], ()) if files[t]["package"] == ".".join(parts[:i])}
        for name in f["names"] | f["calls"]:
            if name[0].isupper() or name in f["calls"]:
                found |= {t for t in index.get(name, ())
                          if files[t]["package"] in f["wildcards"] | {f["package"]}}
        return found

    def loose(path, f):
        found = set()
        for name in f["names"] | f["members"]:
            # Une méthode d'extension est la seule déclaration appelée derrière un point.
            if name not in f["names"]:
                found |= {t for t in index.get(name, ()) if name in files[t]["extensions"]
                          and (reachable[f["module"]] is None or files[t]["module"] in reachable[f["module"]])}
                continue
            # Un nom en minuscules est trop courant pour être rattaché sans import lisible.
            targets = index.get(name, set()) - {path}
            # Un composant s'emploie comme balise ; ailleurs, c'est un type du même nom.
            if name not in f["tags"]:
                targets = {t for t in targets if PurePosixPath(t).suffix not in COMPONENTS}
            if not targets or (not name[0].isupper() and (name not in f["calls"] or len(targets) > 1)):
                continue
            allowed = reachable[f["module"]]
            if allowed is not None:
                targets = {t for t in targets if files[t]["module"] in allowed}
            for near in (lambda t: PurePosixPath(t).parent == PurePosixPath(path).parent,
                         lambda t: files[t]["module"] == f["module"]):
                if len(targets) > 1:
                    targets = {t for t in targets if near(t)} or targets
            if len(targets) <= 3:  # au-delà, le nom est trop ambigu
                found |= targets
        return found

    for path, f in files.items():
        f["uses"] = (packaged if f["package"] else loose)(path, f) - {path}
        f["used_by"] = set()
    for path, f in files.items():
        for target in f["uses"]:
            files[target]["used_by"].add(path)


def mermaid(nodes, edges, dashed=()):
    ids = {n: f"n{i}" for i, n in enumerate(nodes)}
    label = lambda n: re.sub(r'["<>`\n]', "", n)
    lines = ["```mermaid", "flowchart TD"]
    lines += [f'  {ids[n]}["{label(n)}"]' for n in nodes]
    lines += [f"  {ids[a]} -->|{n}| {ids[b]}" if n else f"  {ids[a]} -.-> {ids[b]}"
              for (a, b), n in sorted(edges.items())]
    if any(n in dashed for n in nodes):
        lines.append("  classDef test stroke-dasharray: 4 4")
        lines.append("  class " + ",".join(ids[n] for n in nodes if n in dashed) + " test")
    return "\n".join(lines + ["```"])


def groups(paths, files, module):
    """Groupe de chaque fichier : son paquet ou son dossier, sans le début commun à tous."""
    parts = {}
    for path in paths:
        f = files[path]
        if f["package"]:
            parts[path] = f["package"].split(".")
        else:
            parts[path] = list(PurePosixPath(path).parent.relative_to(module).parts)
    common = os.path.commonprefix(list(parts.values()))
    return {p: "/".join(v[len(common):]) or "(racine)" for p, v in parts.items()}


def report(files, modules, module_edges, commit, base):
    link_to = lambda p: f"[`{PurePosixPath(p).name}`]({base}/{quote(p)})" if base else f"`{p}`"
    main = [p for p, f in files.items() if not f["test"]]
    used = sorted({f["module"] for f in files.values()})
    name = lambda m: modules[m]["name"]
    tests = {name(m) for m in used if all(f["test"] for f in files.values() if f["module"] == m)}
    out = ["# Graphe du code", "",
           f"Généré depuis le commit `{commit[:7]}`. **Ne pas modifier : cette branche est réécrite à chaque "
           "changement de la branche principale.**", "",
           "Une flèche va du code qui utilise vers le code utilisé. Son nombre compte les liens entre fichiers.", "",
           "## Modules", "",
           mermaid([name(m) for m in used], {(name(a), name(b)): n for (a, b), n in module_edges.items()}, tests), "",
           "En pointillés : modules de tests, et dépendances déclarées sans usage repéré.", ""]
    for m in used:
        inside = [p for p in main if files[p]["module"] == m]
        group = groups(inside, files, m) if inside else {}
        if len(set(group.values())) < 2:
            continue
        edges = Counter((group[p], group[t]) for p in inside for t in files[p]["uses"]
                        if t in group and group[t] != group[p])
        if not edges:
            continue
        # GitHub refuse les diagrammes de plus de 500 liens, illisibles bien avant.
        kept = dict(edges.most_common(60))
        out += [f"## {name(m)}", "", mermaid(sorted(set(group.values())), kept), ""]
        if len(edges) > len(kept):
            out += [f"Les {len(kept)} liens les plus forts sur {len(edges)}.", ""]
    top = sorted(main, key=lambda p: (-sum(not files[u]["test"] for u in files[p]["used_by"]), p))[:15]
    out += ["## Fichiers les plus utilisés", "", "Les modifier touche le plus de code.", "",
            "| Fichier | Module | Utilisé par | Dont tests |", "| --- | --- | ---: | ---: |"]
    for p in top:
        by = files[p]["used_by"]
        if by:
            out.append(f"| {link_to(p)} | {name(files[p]['module'])} | {len(by)} | {sum(files[u]['test'] for u in by)} |")
    out += ["", "## Pour les outils et les IA", "",
            "[`code-graph.json`](code-graph.json) donne une ligne par fichier : ce qu'il déclare (`declares`), "
            "ce qu'il utilise (`uses`) et ce qui l'utilise (`used_by`). Sans changer de branche :", "",
            "```sh", "git fetch origin code-graph", 'git show FETCH_HEAD:code-graph.json | grep "NomCherché"', "```", "",
            "## Limites", "",
            "L'analyse lit le texte sans compiler. Elle ne voit pas les appels par réflexion ou par injection, et "
            "un nom déclaré à plusieurs endroits peut être mal rattaché. "
            "Vérifier dans le code avant de supprimer quelque chose.", ""]
    return "\n".join(out)


def build(repo):
    paths = sources(repo)
    modules = find_modules(repo, paths)
    files = {}
    for path in paths:
        p = PurePosixPath(path)
        if p.suffix in SOURCES and ".min." not in p.name:
            raw = read(repo, path)
            files[path] = {**parse(path, raw), "module": owner(path, modules),
                           "test": any(TEST.search(part) for part in p.parent.parts)}
    link(files, modules)
    edges = Counter((f["module"], files[t]["module"]) for f in files.values() for t in f["uses"]
                    if files[t]["module"] != f["module"])
    for folder, m in modules.items():
        for dep in m["declared"] or ():
            if any(f["module"] == folder for f in files.values()) and any(f["module"] == dep for f in files.values()):
                edges.setdefault((folder, dep), 0)
    return files, modules, edges


def to_json(files, modules, edges, commit):
    dump = lambda v: json.dumps(v, ensure_ascii=False)
    used = sorted({f["module"] for f in files.values()})
    mods = [f"    {dump(modules[m]['name'])}: " + dump(
        {"path": m, "uses": sorted(modules[b]["name"] for a, b in edges if a == m)}) for m in used]
    rows = [f"    {dump(p)}: " + dump(
        {"module": modules[f["module"]]["name"], "test": f["test"], "declares": sorted(f["declares"]),
         "uses": sorted(f["uses"]), "used_by": sorted(f["used_by"])}) for p, f in files.items()]
    return ('{\n  "commit": ' + dump(commit) + ',\n  "modules": {\n' + ",\n".join(mods)
            + '\n  },\n  "files": {\n' + ",\n".join(rows) + "\n  }\n}\n")


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    repo, out = Path(sys.argv[1]).resolve(), Path(sys.argv[2])
    commit = subprocess.run(["git", "-C", str(repo), "rev-parse", "HEAD"],
                            capture_output=True, text=True, check=True).stdout.strip()
    server, slug = os.environ.get("GITHUB_SERVER_URL"), os.environ.get("GITHUB_REPOSITORY")
    base = f"{server}/{slug}/blob/{commit}" if server and slug else ""
    files, modules, edges = build(repo)
    if not files:
        sys.exit("Aucun fichier de code reconnu.")
    out.mkdir(parents=True, exist_ok=True)
    for name, text in (("README.md", report(files, modules, edges, commit, base)),
                       ("code-graph.json", to_json(files, modules, edges, commit))):
        (out / name).write_text(text, encoding="utf-8", errors="replace", newline="\n")
    print(f"{len(files)} fichiers, {sum(len(f['uses']) for f in files.values())} liens")


if __name__ == "__main__":
    main()
