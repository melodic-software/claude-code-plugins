#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/scripts/case_skills.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/skills/plugin-eval/scripts/fixtures/select-siblings/**
"""Sibling-plugin selection tests for plugins/evals/skills/plugin-eval/scripts/select-cases.py."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List

SCRIPT = Path(__file__).resolve().parent / "select-cases.py"
FIXTURE = SCRIPT.parent / "fixtures" / "select-siblings"
COMPARE_ARMS = SCRIPT.parents[5] / ".github/scripts/plugin-eval/compare-arms.sh"
GIT = shutil.which("git") or "git"

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


def git(repo: Path, *args: str) -> None:
    subprocess.run(  # noqa: S603 - fixed argv, no shell
        [
            GIT,
            "-C",
            str(repo),
            "-c",
            "commit.gpgsign=false",
            "-c",
            "core.hooksPath=" + os.devnull,
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.com",
            *args,
        ],
        capture_output=True,
        text=True,
        check=True,
    )


def commit_all(repo: Path, message: str) -> None:
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", message)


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

    def guest_block(self, old: str, new: str) -> Dict[str, List[str]]:
        path = self.repo / "plugins/host/skills/lyric/SKILL.md"
        text = path.read_text(encoding="utf-8")
        path.write_text(text.replace(old, new), encoding="utf-8")
        commit_all(self.repo, "edit")
        done = subprocess.run(  # noqa: S603 - fixed argv, no shell
            [sys.executable, str(SCRIPT), "base", "--repo", str(self.repo), "--json"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(done.returncode, 0, done.stderr)
        result: Dict[str, Dict[str, List[str]]] = json.loads(done.stdout)
        return result.get("plugins/guest", {})

    def guest_cases(self, old: str, new: str) -> List[str]:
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
        target = self.repo / ".github/scripts/plugin-eval/compare-arms.sh"
        target.parent.mkdir(parents=True)
        shutil.copyfile(COMPARE_ARMS, target)
        block = self.guest_block("Keep the chorus to four lines.\n", "")
        self.assertEqual([], block.get("cases"))
        self.assertEqual(["loads-host-tag"], block.get("suite-only"))


if __name__ == "__main__":
    unittest.main()
