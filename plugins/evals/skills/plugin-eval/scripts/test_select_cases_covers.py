#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/skills/plugin-eval/scripts/suite_refs.py plugins/evals/skills/plugin-eval/scripts/eval_visibility.py plugins/evals/skills/plugin-eval/scripts/no_run_text.py plugins/evals/scripts/case_skills.py plugins/evals/scripts/case_covers.py plugins/evals/skills/validate/scripts/validate-cases.py
"""covers.txt narrowing tests for plugins/evals/skills/plugin-eval/scripts/select-cases.py."""

import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from textwrap import dedent
from types import ModuleType, SimpleNamespace
from typing import Any

SCRIPT = Path(__file__).resolve().parent / "select-cases.py"

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


def git(repo: Path, *args: str) -> None:
    git_exe = shutil.which("git") or "git"
    subprocess.run(  # noqa: S603  # trusted git executable resolved via shutil.which
        [
            git_exe,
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
description: "Run demo checks."
---

# Demo

Read [spoke](context/spoke.md) and [shared](../../reference/shared.md).

## Step 1. Ask

Ask one question at a time.

## Step 2. Answer

Answer with the recommendation first.

### Step 2.1. Corrections

Re-send only the changed question.

## Step 3. Close

Confirm before writing the Brief.

With `--fast`, skip the closing probe.
"""

CASES: dict[str, str | None] = {
    "c-plain": None,
    "c-ask": "skills/demo/SKILL.md#Step 1. Ask\n",
    "c-answer": "skills/demo/SKILL.md#Step 2. Answer\n",
    "c-correct": "skills/demo/SKILL.md#Step 2.1. Corrections\n",
    "c-spoke": "skills/demo/context/spoke.md\n",
    "c-other": "skills/other/SKILL.md#Other\n",
}


class SelectCasesCoversTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name)
        git(self.repo, "init", "-q")
        write(self.repo, "plugins/p/.claude-plugin/plugin.json", '{"name": "p"}\n')
        write(self.repo, "plugins/p/skills/demo/SKILL.md", SKILL)
        write(
            self.repo,
            "plugins/p/skills/demo/context/spoke.md",
            "# Spoke\n\nKeep rows short.\n\n## Rows\n\nNumber each row.\n",
        )
        write(
            self.repo,
            "plugins/p/skills/other/SKILL.md",
            '---\ndescription: "Other."\n---\n\n# Other\n\nDo other things.\n',
        )
        write(self.repo, "plugins/p/reference/shared.md", "# Shared\n\nBe brief.\n")
        for name, covers in CASES.items():
            write(
                self.repo,
                f"plugins/p/evals/{name}/case.yaml",
                f'schema_version: "1.1"\nname: {name}\n'
                "execution:\n  prompt: '/p:demo go'\n"
                "graders:\n  - name: done\n    type: regex\n    pattern: done\n",
            )
            if covers is not None:
                write(self.repo, f"plugins/p/evals/{name}/covers.txt", covers)
        commit_all(self.repo, "base")
        git(self.repo, "branch", "base")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def edit(self, rel_path: str, old: str, new: str) -> None:
        path = self.repo / rel_path
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new), encoding="utf-8")
        commit_all(self.repo, "edit")

    def selection(self) -> tuple[set[str], set[str]]:
        done = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), "base", "--repo", str(self.repo), "--json"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        block = json.loads(done.stdout)["plugins/p"]
        cases: set[str] = set(block["cases"])
        no_run: set[str] = set(block["affected-no-run"])
        return cases, no_run

    def test_a_cut_runs_only_cases_covering_its_section(self) -> None:
        self.edit(
            "plugins/p/skills/demo/SKILL.md", "Ask one question at a time.", "Ask."
        )
        run, no_run = self.selection()
        self.assertEqual({"c-plain", "c-ask", "c-other"}, run)
        self.assertEqual({"c-answer", "c-correct", "c-spoke"}, no_run)

    def test_a_cut_in_a_subsection_runs_cases_covering_its_parent(self) -> None:
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "Re-send only the changed question.",
            "Re-send the round.",
        )
        run, _ = self.selection()
        self.assertEqual({"c-plain", "c-answer", "c-correct", "c-other"}, run)

    def test_a_cut_in_a_parent_s_own_text_runs_cases_covering_its_subsections(
        self,
    ) -> None:
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "Answer with the recommendation first.",
            "Answer.",
        )
        run, _ = self.selection()
        self.assertEqual({"c-plain", "c-answer", "c-correct", "c-other"}, run)

    def test_a_cut_under_the_title_runs_every_case(self) -> None:
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "Read [spoke](context/spoke.md) and ",
            "Read ",
        )
        run, _ = self.selection()
        self.assertEqual(set(CASES), run)

    def test_a_spoke_cut_runs_cases_covering_the_spoke(self) -> None:
        self.edit("plugins/p/skills/demo/context/spoke.md", "Keep rows short.", "Rows.")
        run, _ = self.selection()
        self.assertEqual({"c-plain", "c-spoke", "c-other"}, run)

    def test_a_plugin_level_cut_runs_every_case(self) -> None:
        self.edit("plugins/p/reference/shared.md", "Be brief.", "Be.")
        run, _ = self.selection()
        self.assertEqual(set(CASES), run)

    def test_an_addition_runs_nothing(self) -> None:
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "Ask one question at a time.",
            "Ask one question at a time. Number it.",
        )
        run, _ = self.selection()
        self.assertEqual(set(), run)

    def test_a_covers_only_edit_runs_nothing(self) -> None:
        write(
            self.repo,
            "plugins/p/evals/c-plain/covers.txt",
            "skills/demo/SKILL.md#Step 3. Close\n",
        )
        commit_all(self.repo, "annotate")
        run, no_run = self.selection()
        self.assertEqual(set(), run)
        self.assertEqual({"c-plain"}, no_run)

    def test_a_list_edited_beside_the_cut_covers_everything(self) -> None:
        write(
            self.repo,
            "plugins/p/evals/c-ask/covers.txt",
            "skills/demo/SKILL.md#Step 3. Close\n",
        )
        self.edit(
            "plugins/p/skills/demo/SKILL.md", "Ask one question at a time.", "Ask."
        )
        run, _ = self.selection()
        self.assertIn("c-ask", run)

    def narrow_unlisted_cases(self, *more: str) -> None:
        for name in ("c-plain", "c-other", *more):
            write(
                self.repo,
                f"plugins/p/evals/{name}/covers.txt",
                "skills/demo/SKILL.md#Step 1. Ask\n"
                if more
                else "skills/demo/SKILL.md#Step 2. Answer\n",
            )
        commit_all(self.repo, "annotate")
        git(self.repo, "branch", "-f", "base")

    def block(self) -> dict[str, list[str]]:
        done = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), "base", "--repo", str(self.repo), "--json"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(0, done.returncode, done.stderr)
        block: dict[str, list[str]] = json.loads(done.stdout)["plugins/p"]
        return block

    def test_a_cut_no_case_covers_is_reported(self) -> None:
        self.narrow_unlisted_cases()
        self.edit("plugins/p/skills/demo/SKILL.md", "Confirm before writing", "Write")
        block = self.block()
        self.assertEqual([], block["cases"])
        self.assertEqual(
            ["p:demo(covers:skills/demo/SKILL.md#Step 3. Close)"], block["uncovered"]
        )

    def test_an_uncovered_section_beside_a_covered_one_is_reported(self) -> None:
        self.narrow_unlisted_cases()
        self.edit(
            "plugins/p/skills/demo/SKILL.md", "Ask one question at a time.", "Ask."
        )
        self.edit("plugins/p/skills/demo/SKILL.md", "Confirm before writing", "Write")
        block = self.block()
        self.assertEqual(["c-ask"], block["cases"])
        self.assertEqual(
            ["p:demo(covers:skills/demo/SKILL.md#Step 3. Close)"], block["uncovered"]
        )

    def test_a_whole_file_cut_no_case_covers_is_reported_by_its_path(self) -> None:
        self.narrow_unlisted_cases("c-spoke")
        self.edit("plugins/p/skills/demo/context/spoke.md", "Keep rows short.", "Rows.")
        block = self.block()
        self.assertEqual([], block["cases"])
        self.assertEqual(
            ["p:demo(covers:skills/demo/context/spoke.md)"], block["uncovered"]
        )

    def test_a_spoke_section_cut_no_case_covers_is_reported_by_its_heading(
        self,
    ) -> None:
        self.narrow_unlisted_cases("c-spoke")
        self.edit(
            "plugins/p/skills/demo/context/spoke.md", "Number each row.", "Number."
        )
        block = self.block()
        self.assertEqual([], block["cases"])
        self.assertEqual(
            ["p:demo(covers:skills/demo/context/spoke.md#Rows)"], block["uncovered"]
        )

    def test_a_nested_cut_is_reported_by_its_innermost_section(self) -> None:
        self.narrow_unlisted_cases("c-answer", "c-correct")
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "Re-send only the changed question.",
            "Re-send the round.",
        )
        block = self.block()
        self.assertEqual([], block["cases"])
        self.assertEqual(
            ["p:demo(covers:skills/demo/SKILL.md#Step 2.1. Corrections)"],
            block["uncovered"],
        )

    def test_a_flag_cut_no_passing_case_covers_is_reported_as_covers(self) -> None:
        write(
            self.repo,
            "plugins/p/evals/c-ask/case.yaml",
            'schema_version: "1.1"\nname: c-ask\n'
            "execution:\n  prompt: '/p:demo --fast go'\n"
            "graders:\n  - name: done\n    type: regex\n    pattern: done\n",
        )
        commit_all(self.repo, "flag case")
        git(self.repo, "branch", "-f", "base")
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "With `--fast`, skip the closing probe.",
            "With `--fast`, skip it.",
        )
        done = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), "base", "--repo", str(self.repo), "--json"],
            capture_output=True,
            text=True,
            check=False,
        )
        block = json.loads(done.stdout)["plugins/p"]
        self.assertEqual([], block["cases"])
        self.assertIn("p:demo(covers)", block["uncovered"])

    def test_a_cut_frontmatter_key_runs_every_case(self) -> None:
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            'description: "Run demo checks."\n',
            'description: "Run demo checks."\nallowed-tools: [Read]\n',
        )
        self.edit(
            "plugins/p/skills/demo/SKILL.md",
            "allowed-tools: [Read]\n",
            "allowed-tools: [Grep]\n",
        )
        git(self.repo, "branch", "-f", "base", "HEAD~1")
        run, _ = self.selection()
        self.assertEqual(set(CASES), run)

    def test_an_unreadable_list_keeps_the_case_selected(self) -> None:
        write(self.repo, "plugins/p/evals/c-ask/covers.txt", "reference/shared.md\n")
        commit_all(self.repo, "bad list")
        git(self.repo, "branch", "-f", "base")
        self.edit("plugins/p/skills/demo/SKILL.md", "Confirm before writing", "Write")
        run, _ = self.selection()
        self.assertIn("c-ask", run)


def load_mapping() -> ModuleType:
    spec = importlib.util.spec_from_file_location(
        "select_mapping_under_test", SCRIPT.with_name("select_mapping.py")
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class UncoveredCutsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.mapping: Any = load_mapping()
        self.case = SimpleNamespace(
            plugin="p", covers=[("skills/demo/SKILL.md", "Step 1. Ask")]
        )

    def test_a_path_with_no_cut_section_reports_nothing(self) -> None:
        found = self.mapping.uncovered_cuts(
            "p", "demo", [self.case], {"skills/demo/SKILL.md": []}
        )
        self.assertEqual(set(), found)

    def test_a_cut_section_the_case_does_not_list_is_reported(self) -> None:
        reach = frozenset(["Demo", "Step 3. Close"])
        found = self.mapping.uncovered_cuts(
            "p",
            "demo",
            [self.case],
            {"skills/demo/SKILL.md": [("Step 3. Close", reach)]},
        )
        self.assertEqual({"p:demo(covers:skills/demo/SKILL.md#Step 3. Close)"}, found)


if __name__ == "__main__":
    unittest.main()
