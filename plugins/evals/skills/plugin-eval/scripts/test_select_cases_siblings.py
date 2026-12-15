#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/scripts/case_skills.py plugins/evals/skills/validate/scripts/validate-cases.py
"""Sibling-plugin selection tests for plugins/evals/skills/plugin-eval/scripts/select-cases.py."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from textwrap import dedent
from typing import Dict, List, Tuple

SCRIPT = Path(__file__).resolve().parent / "select-cases.py"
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


def write(repo: Path, rel_path: str, content: str) -> None:
    path = repo / rel_path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(dedent(content).lstrip("\n"), encoding="utf-8")


def commit_all(repo: Path, message: str) -> None:
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", message)


SKILL = """
---
description: "Write lyric drafts for songs and verses."
---

# Lyric

Count the syllables in every line.
Keep the chorus to four lines.
"""

SIBLING = 'plugins: ["../..", "../../../host"]\n'
REGEX = "  - name: says\n    type: regex\n    pattern: 'verse'\n    target: 'last_message'\n"
NO_SKILL = "  - name: no-skill\n    type: tool_used\n    tool: 'Skill'\n    max: 0\n"


def case(plugins: str, tags: str, prompt: str, graders: str) -> Tuple[str, str]:
    return (
        "---\n%stags: [%s]\n---\n\n%s\n" % (plugins, tags, prompt),
        "graders:\n%s" % graders,
    )


class SiblingSelection(unittest.TestCase):
    """plugins/guest holds cases that load plugins/host as a sibling and
    cases that load only guest; the host's skill changes. A guest:lyric tag
    names guest's skill, so only bare names reach the sibling."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name)
        git(self.repo, "init", "-q")
        write(
            self.repo, "plugins/host/.claude-plugin/plugin.json", '{"name": "host"}\n'
        )
        write(
            self.repo, "plugins/guest/.claude-plugin/plugin.json", '{"name": "guest"}\n'
        )
        write(self.repo, "plugins/host/skills/lyric/SKILL.md", SKILL)
        cases = {
            "loads-host-tag": case(
                SIBLING, "lyric", "Draft a verse about rain.", REGEX
            ),
            "loads-host-no-fire": case(
                SIBLING, "no-fire", "What time is it?", NO_SKILL
            ),
            "loads-host-guest-tag": case(
                SIBLING, "guest:lyric", "Draft a verse about hail.", REGEX
            ),
            "alone-tag": case("", "lyric", "Draft a verse about snow.", REGEX),
            "alone-no-fire": case("", "no-fire", "What day is it?", NO_SKILL),
        }
        for name, (prompt, graders) in cases.items():
            write(self.repo, "plugins/guest/evals/%s/prompt.md" % name, prompt)
            write(self.repo, "plugins/guest/evals/%s/case.yaml" % name, graders)
        commit_all(self.repo, "base")
        git(self.repo, "tag", "base")

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def guest_cases(self, old: str, new: str) -> List[str]:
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
        return result.get("plugins/guest", {}).get("cases", [])

    def test_body_cut_runs_a_sibling_case_whose_bare_tag_names_the_skill(self) -> None:
        self.assertEqual(
            ["loads-host-tag"], self.guest_cases("Keep the chorus to four lines.\n", "")
        )

    def test_description_cut_runs_a_sibling_cases_no_fire_case(self) -> None:
        self.assertEqual(
            ["loads-host-no-fire", "loads-host-tag"],
            self.guest_cases("songs and verses", "songs"),
        )


if __name__ == "__main__":
    unittest.main()
