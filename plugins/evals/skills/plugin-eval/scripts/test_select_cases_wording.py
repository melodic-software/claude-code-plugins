#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/skills/plugin-eval/scripts/select_classifier.py plugins/evals/skills/plugin-eval/scripts/diff_hunks.py plugins/evals/skills/plugin-eval/scripts/case_text.py plugins/evals/skills/plugin-eval/scripts/no_run_text.py
"""Tests for the wording edits select-cases.py runs no case for: letter-case and emphasis edits, and
added text, which it lists as owing evidence.
"""

import json
import tempfile
import unittest
from pathlib import Path
from typing import Any

import select_test_helpers

HELPERS: Any = select_test_helpers
_build_fixture_repo = HELPERS._build_fixture_repo
_commit_all = HELPERS._commit_all
_git = HELPERS._git
_parse_blocks = HELPERS._parse_blocks
_run_select = HELPERS._run_select
_write = HELPERS._write


class SelectCasesWordingTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.repo = Path(self._tmp.name)
        _build_fixture_repo(self.repo)

    def _edit_and_select(self, path: Path, old: str, new: str) -> dict[str, str]:
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new), encoding="utf-8")
        _commit_all(self.repo, "edit skill")
        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        return _parse_blocks(res.stdout)["plugins/alpha"]

    def _set_base_description(self, description: str) -> Path:
        path = self.repo / "plugins/alpha/skills/one/SKILL.md"
        text = path.read_text(encoding="utf-8")
        old = 'description: "Run alpha one checks. Use when checking alpha items."'
        self.assertIn(old, text)
        path.write_text(
            text.replace(old, f'description: "{description}"'), encoding="utf-8"
        )
        _commit_all(self.repo, "set base description")
        _git(self.repo, "branch", "-f", "base", "HEAD")
        return path

    def _base_with_next_section(self) -> Path:
        return self._base_with_body(
            "\n## Next\n\n- Stuck: /alpha:three\n\n## Gotchas\n\n- Keep it short.\n"
        )

    def _base_with_body(self, body: str) -> Path:
        path = self.repo / "plugins/alpha/skills/one/SKILL.md"
        path.write_text(path.read_text(encoding="utf-8") + body, encoding="utf-8")
        _commit_all(self.repo, "add body")
        _git(self.repo, "branch", "-f", "base", "HEAD")
        return path

    def test_letter_case_and_emphasis_edits_are_no_run(self) -> None:
        path = self._base_with_body(
            "\n## Rules\n\n- You MUST **never** skip `Step One`, not EVEN *once*.\n"
        )
        block = self._edit_and_select(
            path,
            "- You MUST **never** skip `Step One`, not EVEN *once*.\n",
            "- You must never skip `Step One`,\n  not **even once**.\n",
        )
        self.assertNotIn("cases", block)
        self.assertNotIn("added-text", block)
        self.assertEqual("0", block["agent-runs"])

    def test_letter_case_edit_of_literal_text_still_cuts(self) -> None:
        body = (
            '\n## Rules\n\nRun `git Status` now.\nWrite "All Clear" last.\n'
            "Then write \u201cAll Done\u201d.\n"
            "Read SKILL.md first.\nMatch *.md files and *.txt files.\n"
            "\n```text\nALL DONE\n```\n"
        )
        path = self._base_with_body(body)
        for old, new in (
            ("`git Status`", "`git status`"),
            ('"All Clear"', '"all clear"'),
            ("\u201cAll Done\u201d", "\u201call done\u201d"),
            ("SKILL.md", "skill.md"),
            ("*.md files and *.txt", ".md files and .txt"),
            ("ALL DONE", "all done"),
        ):
            with self.subTest(old=old):
                block = self._edit_and_select(path, old, new)
                self.assertEqual(
                    "control-no-fire one-basic one-trigger", block.get("cases")
                )
                _git(self.repo, "reset", "-q", "--hard", "base")

    def test_letter_case_edit_inside_a_wrapped_literal_still_cuts(self) -> None:
        body = (
            '\n## Rules\n\nEnd the reply with "Review\nState: Blocked By Owner" exactly.\n'
            "\nRun `git Log\nStatus Now` first.\n"
            "\nThen say \u201cAll\nDone Here\u201d last.\n"
            '\nLeave a 5" gap.\nThen write "All\nClear" LAST.\n'
            "\nKeep this line PLAIN.\n"
        )
        path = self._base_with_body(body)
        for old, new in (
            ('State: Blocked By Owner"', 'state: blocked by owner"'),
            ("Status Now`", "status now`"),
            ("Done Here\u201d", "done here\u201d"),
            ('Clear" LAST', 'clear" LAST'),
        ):
            with self.subTest(old=old):
                block = self._edit_and_select(path, old, new)
                self.assertEqual(
                    "control-no-fire one-basic one-trigger", block.get("cases")
                )
                _git(self.repo, "reset", "-q", "--hard", "base")
        block = self._edit_and_select(path, "line PLAIN.", "line plain.")
        self.assertNotIn("cases", block)

    def test_name_flag_and_glob_edits_still_cut(self) -> None:
        for old, new in (
            ("Create __init__.py first.", "Create init.py first."),
            ("Define __init__ first.", "Define init first."),
            ("Match *test*.py files.", "Match test.py files."),
            ("Pass --Force last.", "Pass --force last."),
            ("Call AskUserQuestion once.", "Call askuserquestion once."),
        ):
            with self.subTest(old=old):
                path = self._base_with_body(f"\n## Rules\n\n{old}\n")
                block = self._edit_and_select(path, old, new)
                self.assertEqual(
                    "control-no-fire one-basic one-trigger", block.get("cases")
                )

    def test_letter_case_edit_with_a_changed_word_still_cuts(self) -> None:
        path = self._base_with_body("\n## Rules\n\nYou MUST stop.\n")
        block = self._edit_and_select(path, "You MUST stop.", "You may stop.")
        self.assertEqual("control-no-fire one-basic one-trigger", block.get("cases"))

    def test_agent_case_edit_is_no_run_only_below_its_frontmatter(self) -> None:
        path = self.repo / "plugins/alpha/agents/helper.md"
        path.write_text(
            "---\ndescription: Helper\ntools: Bash\n---\n\nALWAYS read first.\n",
            encoding="utf-8",
        )
        _commit_all(self.repo, "set agent")
        _git(self.repo, "branch", "-f", "base", "HEAD")
        block = self._edit_and_select(path, "ALWAYS", "Always")
        self.assertNotIn("cases", block)
        block = self._edit_and_select(path, "tools: Bash", "tools: bash")
        self.assertIn("one-basic", block.get("cases", ""))

    def test_description_case_edit_is_exempt(self) -> None:
        path = self._set_base_description("Run alpha one CHECKS on *every* item.")
        block = self._edit_and_select(path, "CHECKS on *every*", "checks on every")
        self.assertNotIn("cases", block)
        self.assertNotIn("run-after-merge", block)
        self.assertIn("alpha:one", block["no-run-exempt"])

    def test_added_text_is_listed_as_owing_evidence(self) -> None:
        path = self._base_with_next_section()
        block = self._edit_and_select(
            path, "- Keep it short.\n", "- Keep it short.\n- Read it twice.\n"
        )
        self.assertNotIn("cases", block)
        self.assertEqual("0", block["agent-runs"])
        self.assertTrue(
            block["added-text"].startswith("plugins/alpha/skills/one/SKILL.md; "),
            block["added-text"],
        )
        self.assertIn("observed failure", block["added-text"])

    def test_added_spoke_and_agent_text_is_listed(self) -> None:
        for rel in ("skills/one/reference/details.md", "agents/helper.md"):
            path = self.repo / "plugins/alpha" / rel
            path.write_text(
                path.read_text(encoding="utf-8") + "\nA new rule.\n", encoding="utf-8"
            )
        _commit_all(self.repo, "add rules")
        res = _run_select(self.repo, as_json=True)
        self.assertEqual(0, res.returncode, res.stderr)
        self.assertEqual(
            [
                "plugins/alpha/agents/helper.md",
                "plugins/alpha/skills/one/reference/details.md",
            ],
            json.loads(res.stdout)["plugins/alpha"]["added-text"],
        )

    def test_renamed_spoke_owes_only_for_its_new_words(self) -> None:
        spokes = self.repo / "plugins/alpha/skills/one/reference"
        old, new = spokes / "details.md", spokes / "moved.md"
        old.write_text("".join(f"Rule {n} holds.\n" for n in range(20)), "utf-8")
        _commit_all(self.repo, "grow spoke")
        _git(self.repo, "branch", "-f", "base", "HEAD")
        old.rename(new)
        _commit_all(self.repo, "rename spoke")
        res = _run_select(self.repo)
        self.assertNotIn("added-text", _parse_blocks(res.stdout)["plugins/alpha"])
        block = self._edit_and_select(
            new, "Rule 19 holds.\n", "Rule 19 holds.\nA new rule.\n"
        )
        self.assertTrue(
            block["added-text"].startswith(
                "plugins/alpha/skills/one/reference/moved.md; "
            ),
            block["added-text"],
        )

    def test_a_file_moved_in_from_outside_the_skills_is_all_new_text(self) -> None:
        text = "".join(f"Rule {n} holds.\n" for n in range(20))
        moves = {
            "docs/rules.md": "plugins/alpha/skills/one/reference/rules.md",
            "plugins/alpha/docs/more.md": "plugins/alpha/skills/one/reference/more.md",
        }
        for number, old in enumerate(moves):
            _write(
                self.repo, old, f"Set {number}.\n{text.replace('Rule', f'R{number}')}"
            )
        _commit_all(self.repo, "add docs")
        _git(self.repo, "branch", "-f", "base", "HEAD")
        for old, new in moves.items():
            (self.repo / old).rename(self.repo / new)
        _commit_all(self.repo, "move docs into the skill")
        res = _run_select(self.repo, as_json=True)
        self.assertEqual(
            sorted(moves.values()),
            json.loads(res.stdout)["plugins/alpha"]["added-text"],
        )

    def test_renamed_skill_and_agent_owe_for_new_rules(self) -> None:
        plugin = self.repo / "plugins/alpha"
        rules = "".join(f"Rule {n} holds.\n" for n in range(20))
        old_files = (
            plugin / "skills/one/SKILL.md",
            plugin / "skills/one/reference/details.md",
            plugin / "agents/helper.md",
        )
        for path in old_files:
            path.write_text(path.read_text("utf-8") + rules, "utf-8")
        _commit_all(self.repo, "grow files")
        _git(self.repo, "branch", "-f", "base", "HEAD")
        (plugin / "skills/one").rename(plugin / "skills/uno")
        (plugin / "agents/helper.md").rename(plugin / "agents/aide.md")
        _commit_all(self.repo, "rename skill and agent")
        res = _run_select(self.repo, as_json=True)
        blocks = json.loads(res.stdout)
        self.assertEqual([], blocks["plugins/alpha"]["added-text"])
        new_files = (
            plugin / "agents/aide.md",
            plugin / "skills/uno/SKILL.md",
            plugin / "skills/uno/reference/details.md",
        )
        for path in new_files:
            path.write_text(path.read_text("utf-8") + "Brand new rule.\n", "utf-8")
        _commit_all(self.repo, "add rules")
        res = _run_select(self.repo, as_json=True)
        self.assertEqual(
            [str(path.relative_to(self.repo)) for path in new_files],
            json.loads(res.stdout)["plugins/alpha"]["added-text"],
        )

    def test_next_lines_cuts_and_new_skills_owe_no_added_text(self) -> None:
        path = self._base_with_next_section()
        block = self._edit_and_select(
            path,
            "- Stuck: /alpha:three\n",
            "- Stuck: /alpha:three\n- Lost: /alpha:two\n",
        )
        self.assertNotIn("added-text", block)
        block = self._edit_and_select(path, "Keep it short.", "Cut it to one line.")
        self.assertNotIn("added-text", block)
        _git(self.repo, "branch", "-f", "base", "HEAD")
        _write(
            self.repo,
            "plugins/alpha/skills/fresh/SKILL.md",
            "---\ndescription: Fresh\n---\n\nDo it.\n",
        )
        _write(self.repo, "plugins/alpha/skills/fresh/reference/a.md", "A rule.\n")
        _commit_all(self.repo, "add skill")
        res = _run_select(self.repo)
        self.assertNotIn("added-text", _parse_blocks(res.stdout)["plugins/alpha"])


if __name__ == "__main__":
    unittest.main()
