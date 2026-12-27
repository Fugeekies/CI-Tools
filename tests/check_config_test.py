"""Essais du contrôle de configuration, sans réseau : python tests/check_config_test.py"""
import contextlib
import copy
import io
import json
import os
import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "repo-config"))
import check_config  # noqa: E402

RULESET = json.loads((ROOT / "repo-config" / "ruleset.json").read_text(encoding="utf-8"))
REFERENCE = json.loads((ROOT / "repo-config" / "reference.json").read_text(encoding="utf-8"))


class CheckConfigTest(unittest.TestCase):
    def setUp(self):
        rules = copy.deepcopy(RULESET["rules"])
        rules[3]["parameters"]["required_status_checks"].append({"context": "build"})
        self.responses = {
            "users/me/repos?type=owner&per_page=100&page=1": [
                {"name": "app", "private": False, "fork": False, "archived": False}],
            "repos/me/app": {"default_branch": "main", "security_and_analysis": {
                "secret_scanning": {"status": "enabled"}, "secret_scanning_push_protection": {"status": "enabled"}}},
            "repos/me/app/git/trees/main?recursive=1": {"tree": [
                {"path": path} for path in REFERENCE["profiles"]["project"]["files"]]},
            "repos/me/app/rules/branches/main?per_page=100": rules,
            "repos/me/app/vulnerability-alerts": None,
        }
        self.rules = rules

    def api(self, path):
        response = self.responses[path]
        if isinstance(response, Exception):
            raise response
        return response

    def run_main(self):
        output, errors = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ), contextlib.redirect_stdout(output), contextlib.redirect_stderr(errors):
            os.environ.pop("GITHUB_STEP_SUMMARY", None)
            code = check_config.main("me", self.api)
        return code, output.getvalue() + errors.getvalue()

    def test_matching_repository_passes(self):
        code, text = self.run_main()
        self.assertEqual(code, 0, text)
        self.assertNotIn("Non vérifié", text)

    def test_private_forked_and_archived_repositories_never_appear(self):
        base = {"private": False, "fork": False, "archived": False}
        self.responses["users/me/repos?type=owner&per_page=100&page=1"] += [
            {**base, "name": "hidden-private", "private": True},
            {**base, "name": "hidden-fork", "fork": True},
            {**base, "name": "hidden-archived", "archived": True}]
        code, text = self.run_main()
        self.assertEqual(code, 0, text)
        self.assertNotIn("hidden", text)

    def test_missing_ruleset_is_reported(self):
        self.rules.clear()
        code, text = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("règle `pull_request` absente", text)

    def test_changed_parameter_and_missing_checks_are_reported(self):
        self.rules[2]["parameters"]["required_approving_review_count"] = 1
        self.rules[3]["parameters"]["required_status_checks"] = [{"context": "checks / Secrets"}]
        code, text = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("`pull_request.required_approving_review_count` : 1 au lieu de 0", text)
        self.assertIn("contrôle obligatoire absent : `checks / Workflows`", text)
        self.assertIn("aucun contrôle obligatoire propre au projet", text)
        self.assertNotIn("absent : `checks / Secrets`", text)

    def test_missing_file_and_disabled_security_are_reported(self):
        self.responses["repos/me/app/git/trees/main?recursive=1"]["tree"].pop(0)
        self.responses["repos/me/app"]["security_and_analysis"]["secret_scanning"]["status"] = "disabled"
        self.responses["repos/me/app/vulnerability-alerts"] = check_config.ApiError(
            "x", 404, "Vulnerability alerts are disabled.")
        code, text = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("fichier absent : `README.md`", text)
        self.assertIn("`secret_scanning` désactivé", text)
        self.assertIn("alertes Dependabot désactivées", text)

    def test_insufficient_rights_are_not_reported_as_a_gap(self):
        del self.responses["repos/me/app"]["security_and_analysis"]
        self.responses["repos/me/app/vulnerability-alerts"] = check_config.ApiError("x", 403, "Not accessible")
        code, text = self.run_main()
        self.assertEqual(code, 0, text)
        self.assertIn("Non vérifié", text)

    def test_unreadable_api_is_an_error(self):
        self.responses["repos/me/app"] = check_config.ApiError("x", 500, "Oups")
        code, text = self.run_main()
        self.assertEqual(code, 2)
        self.assertIn("Lecture impossible", text)


if __name__ == "__main__":
    unittest.main()
