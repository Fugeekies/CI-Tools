"""Essais de code-graph sur de petits dépôts temporaires : python tests/code_graph_test.py"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "actions/code-graph"))
import code_graph  # noqa: E402


def git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), "-c", "user.name=Test", "-c", "user.email=test@example.com", *args],
                          check=True, capture_output=True, text=True).stdout


class CodeGraphTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.temp = Path(temp.name)
        self.repo = self.temp / "projet"
        self.repo.mkdir()
        git(self.repo, "init", "-q")

    def build(self, files):
        for path, text in files.items():
            file = self.repo / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(text, encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-q", "-m", "essai")
        return code_graph.build(self.repo)

    def test_kotlin_suit_les_imports_et_le_paquet(self):
        files, modules, edges = self.build({
            "domain/build.gradle.kts": "",
            "ui/build.gradle.kts": "implementation(projects.domain)",
            "domain/src/Event.kt": "package app.domain\ndata class Event(val id: Int)\nfun String.toEvent() = Event(1)",
            "domain/src/Rules.kt": "package app.domain\n// Screen\nfun rule(e: Event) = \"Screen\"",
            "ui/src/Screen.kt": "package app.ui\nimport app.domain.toEvent\nfun Screen() { \"a\".toEvent() }",
            "ui/src/Other.kt": "package app.ui\nimport androidx.Event\nval x = Event()\nval y = ::Screen",
        })
        self.assertEqual(files["domain/src/Rules.kt"]["uses"], {"domain/src/Event.kt"})
        self.assertEqual(files["ui/src/Screen.kt"]["uses"], {"domain/src/Event.kt"})
        self.assertEqual(files["ui/src/Other.kt"]["uses"], {"ui/src/Screen.kt"})
        self.assertEqual(modules["ui"]["declared"], {"domain"})
        self.assertEqual(dict(edges), {("ui", "domain"): 1})

    def test_csharp_references_extensions_et_pages(self):
        ref = '<ProjectReference Include="..\\Core\\Core.csproj" />'
        files, _, edges = self.build({
            "Core/Core.csproj": "<Project/>", "App/App.csproj": ref, "Core.Tests/Core.Tests.csproj": ref,
            "Lost/Lost.csproj": ref,
            "Core/Lap.cs": "public record Lap { public enum Kind { A } }",
            "Core/LapTools.cs": "public static class LapTools { public static int? Rank<T>(this Lap lap) => 1; }",
            "App/Pages/Lap.razor": "<p>@T[\"Lap.Title\"] @lap.Rank()</p><Panel Title=\"@x\" />",
            "App/Panel.razor": "@code { Lap lap; }",
            "App/Text.cs": "class Text { string s = $\"{T(\"Lap.Title\")}\"; }",
            "Core.Tests/LapTests.cs": "class LapTests { Lap lap; }",
            "Lost/Empty.cs": "class Empty { }",
        })
        self.assertEqual(files["App/Pages/Lap.razor"]["uses"], {"Core/LapTools.cs", "App/Panel.razor"})
        self.assertEqual(files["App/Panel.razor"]["uses"], {"Core/Lap.cs"})
        self.assertEqual(files["App/Text.cs"]["uses"], set())
        self.assertTrue(files["Core.Tests/LapTests.cs"]["test"])
        self.assertFalse(files["Core/Lap.cs"]["test"])
        self.assertEqual(edges[("Lost", "Core")], 0)

    def test_python_sans_module_declare(self):
        files, _, _ = self.build({
            "a.py": "class Store:\n    class Inner: pass\n\ndef load(): pass\n",
            "b.py": "from a import Store, load\n# Inner\nload(Store())\n",
        })
        self.assertEqual(files["a.py"]["declares"], {"Store", "load"})
        self.assertEqual(files["b.py"]["uses"], {"a.py"})

    def test_publie_sans_toucher_a_la_branche_courante(self):
        self.build({"a.py": "class A: pass\n", "b.py": "import a\nA()\n"})
        remote, out = self.temp / "remote.git", self.temp / "out"
        git(self.temp, "init", "-q", "--bare", str(remote))
        git(self.repo, "remote", "add", "origin", str(remote))
        head = git(self.repo, "rev-parse", "HEAD")
        for _ in range(2):
            subprocess.run([sys.executable, str(ROOT / "actions/code-graph/code_graph.py"), str(self.repo), str(out)], check=True)
            subprocess.run(["bash", str(ROOT / "actions/code-graph/publish.sh"), str(out)], check=True, cwd=self.repo,
                           capture_output=True)
        self.assertEqual(git(remote, "rev-list", "--count", "code-graph").strip(), "1")
        self.assertIn("```mermaid", git(remote, "show", "code-graph:README.md"))
        graph = json.loads(git(remote, "show", "code-graph:code-graph.json"))
        self.assertEqual(graph["files"]["a.py"]["used_by"], ["b.py"])
        self.assertEqual(graph["commit"], head.strip())
        self.assertEqual(git(self.repo, "rev-parse", "HEAD"), head)
        self.assertEqual(git(self.repo, "status", "--porcelain"), "")


if __name__ == "__main__":
    unittest.main()
