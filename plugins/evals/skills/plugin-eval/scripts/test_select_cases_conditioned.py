#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/scripts/case_covers.py
"""Tests for how select-cases maps a SKILL.md cut that applies only under a flag: it selects the
cases whose prompt passes that flag, and reports the skill as uncovered when none does."""

import os
import tempfile
import unittest
from pathlib import Path

import select_mapping
from select_test_helpers import (
    _build_fixture_repo,
    _commit_all,
    _git,
    _parse_blocks,
    _run_select,
    _write,
)

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

SKILL = "plugins/alpha/skills/flagged/SKILL.md"
SKILL_TEXT = """
---
description: "Run flagged checks."
---

# Flagged

Check every item in the target.

With `--deep`, `--wide` or
`--long`, read the extended notes and report each finding.

- With `--fast` (or `--fast=all` for every probe), skip the slow probes.
"""


def _add_case(repo, name, prompt):
    _write(
        repo,
        f"plugins/alpha/evals/{name}/case.yaml",
        f"""
        schema_version: "1.1"
        name: {name}
        description: "Case for alpha:flagged"
        """,
    )
    _write(repo, f"plugins/alpha/evals/{name}/prompt.md", prompt + "\n")
    _write(
        repo,
        f"plugins/alpha/evals/{name}/graders/check.md",
        """
        ---
        type: regex
        pattern: "ok"
        ---
        """,
    )


class SelectCasesConditionedTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name)
        _build_fixture_repo(self.repo)
        _write(self.repo, SKILL, SKILL_TEXT)
        _add_case(self.repo, "fl-plain", "/alpha:flagged check the items")
        _add_case(self.repo, "fl-deep", "/alpha:flagged --deep check the items")
        _add_case(self.repo, "fl-fast", "/alpha:flagged --fast=all check the items")
        _commit_all(self.repo, "add flagged skill")
        _git(self.repo, "branch", "-f", "base")

    def tearDown(self):
        self._tmp.cleanup()

    def _edit(self, old, new):
        path = self.repo / SKILL
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new), encoding="utf-8")
        _commit_all(self.repo, "edit flagged skill")
        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        return _parse_blocks(res.stdout)["plugins/alpha"]

    def test_cut_under_flag_selects_only_cases_passing_the_flag(self):
        block = self._edit("read the extended notes", "open the extended notes")
        self.assertEqual("fl-deep", block["cases"])
        self.assertEqual("fl-fast fl-plain", block["affected-no-run"])
        self.assertNotIn("uncovered", block)

    def test_cut_under_list_item_flag_matches_flag_with_value(self):
        block = self._edit("skip the slow probes", "skip slow probes")
        self.assertEqual("fl-fast", block["cases"])
        self.assertEqual("fl-deep fl-plain", block["affected-no-run"])

    def test_cut_under_flag_no_case_passes_reports_uncovered(self):
        _git(self.repo, "rm", "-q", "-r", "plugins/alpha/evals/fl-deep")
        _commit_all(self.repo, "drop deep case")
        _git(self.repo, "branch", "-f", "base")
        block = self._edit("read the extended notes", "open the extended notes")
        self.assertNotIn("cases", block)
        self.assertEqual("alpha:flagged(--deep,--long,--wide)", block["uncovered"])
        self.assertEqual("fl-fast fl-plain", block["affected-no-run"])

    def test_cut_outside_flag_paragraph_selects_every_case(self):
        block = self._edit("Check every item in the target.", "Check the target.")
        self.assertEqual("fl-deep fl-fast fl-plain", block["cases"])

    def test_cut_dropping_the_flag_condition_selects_every_case(self):
        block = self._edit("With `--deep`, `--wide` or\n`--long`, read", "Read")
        self.assertEqual("fl-deep fl-fast fl-plain", block["cases"])

    def test_deleting_flag_clause_line_left_paragraph_selects_every_case(self):
        path = self.repo / SKILL
        text = path.read_text(encoding="utf-8")
        text = text.replace(
            "Check every item in the target.\n",
            "Check every item in the target.\n\n"
            "With `--deep`, read extended notes.\n"
            "Report every finding before proceeding.\n",
        )
        path.write_text(text, encoding="utf-8")
        _commit_all(self.repo, "add two-line flagged paragraph")
        _git(self.repo, "branch", "-f", "base")
        block = self._edit("With `--deep`, read extended notes.\n", "")
        self.assertEqual("fl-deep fl-fast fl-plain", block["cases"])

    def test_cuts_under_two_flags_select_cases_of_either(self):
        path = self.repo / SKILL
        text = path.read_text(encoding="utf-8")
        text = text.replace("read the extended notes", "open the extended notes")
        text = text.replace("skip the slow probes", "skip slow probes")
        path.write_text(text, encoding="utf-8")
        _commit_all(self.repo, "edit both flagged paragraphs")
        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        block = _parse_blocks(res.stdout)["plugins/alpha"]
        self.assertEqual("fl-deep fl-fast", block["cases"])
        self.assertEqual("fl-plain", block["affected-no-run"])


class LineFlagsTest(unittest.TestCase):
    def test_paragraph_and_list_item_conditions(self):
        flags = select_mapping.line_flags(SKILL_TEXT.lstrip("\n"))
        wide = frozenset(["--deep", "--wide", "--long"])
        fast, none = frozenset(["--fast"]), frozenset()
        self.assertEqual([none] * 8 + [wide, wide, none, fast], flags)

    def test_deleting_flag_clause_checks_surviving_paragraph(self):
        base = "Intro.\n\nWith `--deep`, read notes.\nReport findings.\n"
        head = "Intro.\n\nReport findings.\n"
        self.assertIsNone(select_mapping.cut_hunks_flags(base, head, [(3, 1, 2, 0)]))

    def test_deleting_whole_flag_paragraph_keeps_its_flag(self):
        base = "Intro.\n\nWith `--deep`, read notes.\n\nOutro.\n"
        head = "Intro.\n\nOutro.\n"
        self.assertEqual(
            frozenset(["--deep"]),
            select_mapping.cut_hunks_flags(base, head, [(3, 2, 2, 0)]),
        )

    def test_clause_without_a_flag_is_unconditioned(self):
        flags = select_mapping.line_flags("With care, read `--deep` notes.\n")
        self.assertEqual([frozenset()], flags)


if __name__ == "__main__":
    unittest.main()
