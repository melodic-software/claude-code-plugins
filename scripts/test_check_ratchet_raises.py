#!/usr/bin/env python3
"""Tests for check-ratchet-raises.py against throwaway git repositories."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)

GATE = Path(__file__).resolve().parent / "check-ratchet-raises.py"
GOAL = "Only down."


class CheckRatchetRaisesTests(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.git("init", "-q", "-b", "main")
        self.write("lib/a.js", "a")
        self.write("lib/clean.js", "clean")
        self.write_rules("style/useConst")
        self.write("pyrightconfig.json", '{"reportOld": "error"}')
        self.write_ceilings({"lib/a.js": 3})
        self.commit()
        self.git("switch", "-q", "-c", "change")

    def git(self, *args: str) -> None:
        subprocess.run(  # noqa: S603
            ["git", "-C", str(self.root), *args],  # noqa: S607
            check=True,
            capture_output=True,
        )

    def commit(self) -> None:
        self.git("add", "-A")
        self.git(
            "-c",
            "user.name=test",
            "-c",
            "user.email=test@example.com",
            "-c",
            "commit.gpgsign=false",
            "commit",
            "-q",
            "-m",
            "x",
        )

    def write(self, path: str, text: str) -> None:
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def write_rules(self, *rules: str) -> None:
        self.write("scripts/lint-ratchet.py", f"BIOME_BASELINED_RULES = {rules!r}\n")

    def write_ceilings(
        self,
        ceilings: dict[str, int],
        goal: str = GOAL,
        name: str = "biome-violations",
    ) -> None:
        counter = {"name": name, "goal": goal, "ceilings": ceilings}
        self.write(".github/lint-ratchets.json", json.dumps({"counters": [counter]}))

    def run_gate(self, base: str = "main") -> tuple[int, str, str]:
        result = subprocess.run(  # noqa: S603
            [sys.executable, "-I", str(GATE), base],
            cwd=self.root,
            capture_output=True,
            encoding="utf-8",
            check=False,
        )
        return result.returncode, result.stdout, result.stderr

    def assert_refused(self, finding: str) -> None:
        code, out, err = self.run_gate()
        self.assertEqual((1, ""), (code, out), err)
        self.assertIn(finding, err)

    def assert_clean(self) -> None:
        code, _out, err = self.run_gate()
        self.assertEqual((0, ""), (code, err))

    def test_same_or_lower_ceilings_pass(self) -> None:
        self.assert_clean()
        self.write_ceilings({"lib/a.js": 2})
        self.assert_clean()

    def test_a_raised_ceiling_is_refused(self) -> None:
        self.write_ceilings({"lib/a.js": 4})
        self.assert_refused("biome-violations: lib/a.js 3 -> 4")

    def test_a_drop_elsewhere_does_not_pay_for_a_raise(self) -> None:
        self.write_ceilings({"lib/a.js": 0, "lib/clean.js": 1})
        self.assert_refused("biome-violations: lib/clean.js 0 -> 1")

    def test_a_file_that_is_new_since_the_base_is_not_compared(self) -> None:
        self.write("lib/split.js", "new")
        self.write_ceilings({"lib/a.js": 1, "lib/split.js": 2})
        self.commit()
        self.assert_clean()

    def test_an_added_rule_with_its_new_total_may_raise(self) -> None:
        self.write_rules("style/useConst", "style/useTemplate")
        self.write_ceilings(
            {"lib/a.js": 5, "lib/clean.js": 1},
            f"{GOAL} New start 6 with style/useTemplate.",
        )
        self.assert_clean()

    def test_an_added_pyright_rule_may_raise_its_own_counter(self) -> None:
        self.write_ceilings({"lib/a.js": 3}, name="pyright-violations")
        self.commit()
        self.git("branch", "-f", "main")
        self.write_ceilings(
            {"lib/a.js": 4}, "New start 4 with reportNew.", "pyright-violations"
        )
        self.write("pyrightconfig.json", '{"reportNew": "none"}')
        self.assert_refused("pyright-violations: lib/a.js 3 -> 4")
        self.write("pyrightconfig.json", '{"reportNew": "error"}')
        self.assert_clean()

    def test_a_statement_that_does_not_hold_is_refused(self) -> None:
        cases = {
            "no statement": GOAL,
            "wrong total": "New start 9 with style/useTemplate.",
            "rule the base has": "New start 4 with style/useConst.",
            "one unknown rule": "New start 4 with style/useTemplate, style/noVar.",
        }
        self.write_rules("style/useConst", "style/useTemplate")
        for label, goal in cases.items():
            with self.subTest(label):
                self.write_ceilings({"lib/a.js": 4}, goal)
                self.assert_refused("biome-violations: lib/a.js 3 -> 4")

    def test_a_ceiling_lowered_on_main_later_is_not_a_raise(self) -> None:
        self.write("lib/b.js", "b")
        self.commit()
        self.git("switch", "-q", "main")
        self.write_ceilings({"lib/a.js": 1})
        self.commit()
        self.git("switch", "-q", "change")
        self.assert_clean()

    def test_a_base_without_the_file_passes(self) -> None:
        self.git("rm", "-q", ".github/lint-ratchets.json")
        self.commit()
        self.git("branch", "-f", "main")
        self.write_ceilings({"lib/a.js": 4})
        self.assert_clean()

    def test_what_cannot_be_read_exits_2(self) -> None:
        self.assertEqual(2, self.run_gate("no-such-ref")[0])
        self.write(".github/lint-ratchets.json", "{")
        self.assertEqual(2, self.run_gate()[0])


if __name__ == "__main__":
    unittest.main()
