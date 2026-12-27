#!/usr/bin/env python3
"""Compare la configuration des dépôts publics d'un compte à une référence, sans rien modifier.

Usage : GH_TOKEN=... python check_config.py <compte>

Code de sortie : 0 si tout est conforme, 1 s'il y a un écart, 2 si la lecture échoue.
"""
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import quote

HERE = Path(__file__).resolve().parent
API = "https://api.github.com"


class ApiError(Exception):
    def __init__(self, path, status, message):
        super().__init__(f"{path} : HTTP {status}, {message}")
        self.status = status
        self.message = message


def get(path):
    """Lit une adresse de l'API. Seule la méthode GET est utilisée dans ce script."""
    request = urllib.request.Request(f"{API}/{path}", headers={
        "Accept": "application/vnd.github+json", "User-Agent": "repo-config"})
    if token := os.environ.get("GH_TOKEN"):
        # Non redirigé : le jeton ne suit pas une redirection vers un autre hôte.
        request.add_unredirected_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            body = response.read()
    except urllib.error.HTTPError as error:
        try:
            message = json.loads(error.read()).get("message", "")
        except ValueError:
            message = error.reason
        raise ApiError(path, error.code, message) from None
    return json.loads(body) if body else None


def list_public_repositories(owner, api):
    """Le rapport est public : un dépôt privé ne doit jamais y entrer, même si le jeton le voit."""
    names, page = [], 1
    while True:
        batch = api(f"users/{quote(owner)}/repos?type=owner&per_page=100&page={page}")
        names += [r["name"] for r in batch if r.get("private") is False and not r["fork"] and not r["archived"]]
        if len(batch) < 100:
            return sorted(names, key=str.lower)
        page += 1


def as_text(value):
    return json.dumps(value, ensure_ascii=False)


def compare_rules(actual, ruleset, own_required_check):
    """Compare les règles actives sur la branche par défaut, quel que soit le ruleset qui les porte."""
    gaps = []
    for expected in ruleset["rules"]:
        kind = expected["type"]
        found = [rule.get("parameters") or {} for rule in actual if rule["type"] == kind]
        if not found:
            gaps.append(f"règle `{kind}` absente")
            continue
        for name, value in expected.get("parameters", {}).items():
            if name == "required_status_checks":
                present = {check["context"] for rule in found for check in rule.get(name, [])}
                shared = {check["context"] for check in value}
                gaps += [f"contrôle obligatoire absent : `{context}`" for context in sorted(shared - present)]
                if own_required_check and not present - shared:
                    gaps.append("aucun contrôle obligatoire propre au projet (compilation, tests)")
            elif all(rule.get(name) != value for rule in found):
                gaps.append(f"`{kind}.{name}` : {as_text(found[0].get(name))} au lieu de {as_text(value)}")
    return gaps


def check_repository(owner, name, profile, ruleset, api):
    """Renvoie les écarts et ce que le jeton ne permet pas de lire."""
    base = f"repos/{quote(owner)}/{quote(name)}"
    gaps, unread = [], []
    repository = api(base)
    branch = quote(repository["default_branch"], safe="")

    tree = api(f"{base}/git/trees/{branch}?recursive=1")
    files = {entry["path"] for entry in tree["tree"]}
    missing = [path for path in profile["files"] if path not in files]
    if tree.get("truncated") and missing:
        unread.append("liste des fichiers incomplète")
    else:
        gaps += [f"fichier absent : `{path}`" for path in missing]

    gaps += compare_rules(api(f"{base}/rules/branches/{branch}?per_page=100"), ruleset, profile["own_required_check"])

    security = repository.get("security_and_analysis")
    for feature in profile["security"]:
        status = ((security or {}).get(feature) or {}).get("status")
        if status is None:
            unread.append(f"`{feature}`")
        elif status != "enabled":
            gaps.append(f"`{feature}` désactivé")

    if profile["dependabot_alerts"]:
        try:
            api(f"{base}/vulnerability-alerts")
        except ApiError as error:
            # Sans le droit nécessaire, GitHub répond aussi par une erreur : seul ce message prouve l'écart.
            if error.status == 404 and "disabled" in error.message.lower():
                gaps.append("alertes Dependabot désactivées")
            else:
                unread.append("alertes Dependabot")
    return gaps, unread


def report(results):
    lines = ["# Configuration des dépôts", ""]
    for name, profile, gaps, unread in results:
        lines += [f"## {'❌' if gaps else '✅'} {name} ({profile})", ""]
        lines += [f"- {gap}" for gap in gaps] or ["- Aucun écart."]
        if unread:
            lines.append(f"- Non vérifié, droits insuffisants : {', '.join(unread)}")
        lines.append("")
    return "\n".join(lines)


def main(owner, api=get):
    reference = json.loads((HERE / "reference.json").read_text(encoding="utf-8"))
    ruleset = json.loads((HERE / "ruleset.json").read_text(encoding="utf-8"))
    results = []
    try:
        for name in list_public_repositories(owner, api):
            if name in reference["ignored"]:
                continue
            profile = reference["repositories"].get(name, reference["default_profile"])
            results.append((name, profile, *check_repository(
                owner, name, reference["profiles"][profile], ruleset, api)))
    except (ApiError, OSError) as error:
        print(f"Lecture impossible : {error}", file=sys.stderr)
        return 2
    if not results:
        print("Aucun dépôt à contrôler.", file=sys.stderr)
        return 2
    text = report(results)
    print(text)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as file:
            file.write(text + "\n")
    return 1 if any(gaps for _, _, gaps, _ in results) else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1]))
