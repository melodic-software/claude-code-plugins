#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/scripts/case_skills.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/skills/plugin-eval/scripts/fixtures/select-siblings/**
"""Sibling-plugin selection tests for plugins/evals/skills/plugin-eval/scripts/select-cases.py."""

import json
import shutil
import tempfile
import unittest
from pathlib import Path
from typing import Any

import select_test_helpers

HELPERS: Any = select_test_helpers
git = HELPERS._git
commit_all = HELPERS._commit_all
FIXTURE = Path(__file__).resolve().parent / "fixtures" / "select-siblings"


class SiblingSelection(unittest.TestCase):
    """fixtures/select-siblings: plugins/guest holds cases that load
    plugins/host as a sibling and cases that load only guest; the host's
    skill changes. A guest:lyric tag names guest's skill, so only bare
    names reach the sibling."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name)
        shutil.copytree(FIXTURE, self.repo, dirs_exist_ok=True)
        git(self.repo, "init", "-q")
        commit_all(self.repo, "base")
        git(self.repo, "tag", "base")

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def guest_block(self, old: str, new: str) -> dict[str, list[str]]:
        path = self.repo / "plugins/host/skills/lyric/SKILL.md"
        text = path.read_text(encoding="utf-8")
        path.write_text(text.replace(old, new), encoding="utf-8")
        commit_all(self.repo, "edit")
        done = HELPERS._run_select(self.repo, as_json=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        result: dict[str, dict[str, list[str]]] = json.loads(done.stdout)
        return result.get("plugins/guest", {})

    def guest_cases(self, old: str, new: str) -> list[str]:
        return self.guest_block(old, new).get("cases", [])

    def test_body_cut_runs_a_sibling_case_whose_bare_tag_names_the_skill(self) -> None:
        self.assertEqual(
            ["loads-host-tag"], self.guest_cases("Keep the chorus to four lines.\n", "")
        )

    def test_description_cut_runs_a_sibling_cases_no_fire_case(self) -> None:
        self.assertEqual(
            ["loads-host-no-fire", "loads-host-tag"],
            self.guest_cases("songs and verses", "songs"),
        )

    def test_unread_grader_of_a_sibling_case_is_reported(self) -> None:
        block = self.guest_block("Keep the chorus to four lines.\n", "")
        self.assertEqual(["loads-host-unread/scouts"], block.get("unread-graders"))

    def test_sibling_case_is_suite_only_when_its_plugin_is_unchanged(self) -> None:
        HELPERS._add_compare_arms(self.repo)
        block = self.guest_block("Keep the chorus to four lines.\n", "")
        self.assertEqual([], block.get("cases"))
        self.assertEqual(["loads-host-tag"], block.get("suite-only"))


if __name__ == "__main__":
    unittest.main()
