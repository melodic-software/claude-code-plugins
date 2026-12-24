#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

GIT = shutil.which("git") or "git"
GATE = Path(__file__).resolve().parent / "check-ratchet-raises.py"
APPROVALS = ".github/approved-ceiling-raises.txt"


class CheckRatchetRaisesTests(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.git("init", "-q", "-b", "main")
        self.write("lib/a.js", "a")
        self.write_ceilings({"lib/a.js": 3})
        self.commit()
        self.git("switch", "-q", "-c", "change")

    def run_command(self, *command: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603 # false-positive: no shell and no outside input, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            command,
            cwd=self.root,
            capture_output=True,
            encoding="utf-8",
            check=False,
        )

    def git(self, *args: str) -> None:
        result = self.run_command(GIT, *args)
        self.assertEqual(0, result.returncode, result.stderr)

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

    def write_counters(self, *counters: dict[str, object]) -> None:
        stated = [{"goal": "Only down.", **counter} for counter in counters]
        self.write(".github/lint-ratchets.json", json.dumps({"counters": stated}))

    def write_ceilings(
        self, ceilings: dict[str, float], name: str = "biome-violations"
    ) -> None:
        self.write_counters({"name": name, "ceilings": ceilings})

    def approve(self, *lines: str) -> None:
        self.write(APPROVALS, "".join(f"{line}\n" for line in lines))
        self.git("add", APPROVALS)

    def rebase_onto_checkout(self) -> None:
        self.commit()
        self.git("branch", "-f", "main")

    def run_gate(self, base: str = "main") -> tuple[int, str, str]:
        result = self.run_command(sys.executable, "-I", str(GATE), base)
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

    def test_a_renamed_counter_keeps_no_ceiling(self) -> None:
        self.write_ceilings({"lib/a.js": 4}, name="biome-findings")
        self.assert_refused("biome-findings: lib/a.js 0 -> 4")

    def test_a_renamed_file_keeps_no_ceiling(self) -> None:
        self.git("mv", "lib/a.js", "lib/b.js")
        self.write_ceilings({"lib/b.js": 4})
        self.commit()
        self.assert_refused("biome-violations: lib/b.js 0 -> 4")

    def test_a_changed_rule_set_does_not_excuse_a_raise(self) -> None:
        self.write_ceilings({"lib/a.js": 3}, name="pyright-violations")
        self.write("pyrightconfig.json", '{"typeCheckingMode": "strict"}')
        self.rebase_onto_checkout()
        self.write(
            "pyrightconfig.json",
            '{"typeCheckingMode": "strict", "reportUnusedImport": "warning"}',
        )
        goal = "New start 503 with reportUnusedImport."
        self.write_counters(
            {"name": "pyright-violations", "goal": goal, "ceilings": {"lib/a.js": 503}}
        )
        self.assert_refused("pyright-violations: lib/a.js 3 -> 503")

    def test_a_counter_with_one_ceiling_is_compared(self) -> None:
        self.write_counters({"name": "spawns", "ceiling": 6})
        self.rebase_onto_checkout()
        self.assert_clean()
        self.write_counters({"name": "spawns", "ceiling": 5.5})
        self.assert_clean()
        self.write_counters({"name": "spawns", "ceiling": 6.1})
        self.assert_refused("spawns: (whole counter) 6 -> 6.1")
        self.approve("spawns +0.1 one more probe")
        self.assert_clean()

    def test_a_change_of_ceiling_shape_is_a_new_ceiling(self) -> None:
        self.write_counters({"name": "biome-violations", "ceiling": 3})
        self.assert_refused("biome-violations: (whole counter) 0 -> 3")

    def test_an_approval_of_the_exact_raise_passes(self) -> None:
        self.write_ceilings({"lib/a.js": 5, "lib/clean.js": 1})
        self.approve("biome-violations +3 adds style/useTemplate")
        self.assert_clean()
        self.commit()
        self.assert_clean()

    def test_an_approval_that_does_not_match_is_refused(self) -> None:
        cases = {
            "smaller": "biome-violations +1 reason",
            "larger": "biome-violations +3 reason",
            "other counter": "pyright-violations +2 reason",
            "no reason": "biome-violations +2",
        }
        self.write_ceilings({"lib/a.js": 5})
        for label, line in cases.items():
            with self.subTest(label):
                self.approve(line)
                self.assert_refused("biome-violations: lib/a.js 3 -> 5")

    def test_an_approval_from_the_base_is_used_up(self) -> None:
        self.approve("biome-violations +2 first")
        self.rebase_onto_checkout()
        self.write_ceilings({"lib/a.js": 5})
        self.assert_refused("biome-violations: raised by 2, approved 0")
        self.approve()
        self.assert_refused("biome-violations: raised by 2, approved 0")
        self.approve("biome-violations +2 first", "biome-violations +2 second")
        self.assert_clean()

    def test_a_moved_or_reworded_approval_is_not_a_new_one(self) -> None:
        first, other = "biome-violations +2 first", "pyright-violations +9 other"
        self.approve(first, other)
        self.rebase_onto_checkout()
        self.write_ceilings({"lib/a.js": 5})
        cases = {
            "moved": [other, first],
            "reworded": [f"{first}.", other],
            "replaced": [other, "biome-violations +2 second"],
        }
        for label, lines in cases.items():
            with self.subTest(label):
                self.approve(*lines)
                self.assert_refused("biome-violations: raised by 2, approved 0")

    def test_switching_break_glass_on_needs_an_approval(self) -> None:
        path = ".github/lint-ratchets.json"
        ceilings = json.loads((self.root / path).read_text(encoding="utf-8"))
        self.write(path, json.dumps({**ceilings, "break_glass": False}))
        self.assert_clean()
        self.write(path, json.dumps({**ceilings, "break_glass": True}))
        self.assert_refused("break_glass: raised by 1, approved 0")
        self.approve("break_glass +1 reason")
        self.assert_clean()
        self.rebase_onto_checkout()
        self.assert_clean()

    def test_a_removed_counter_needs_an_approval(self) -> None:
        self.write_counters()
        self.assert_refused("biome-violations: (counter removed) 0 -> 1")
        self.approve("biome-violations +1 replaced by a comparison with the merge base")
        self.assert_clean()
        self.rebase_onto_checkout()
        self.assert_clean()

    def test_a_renamed_counter_counts_as_a_removed_one(self) -> None:
        self.write_ceilings({"lib/a.js": 3}, name="biome-findings")
        self.approve("biome-findings +3 clearer name")
        self.assert_refused("biome-violations: (counter removed) 0 -> 1")
        self.approve(
            "biome-findings +3 clearer name", "biome-violations +1 clearer name"
        )
        self.assert_clean()

    def test_a_changed_measurement_needs_an_approval(self) -> None:
        base: dict[str, object] = {
            "name": "biome-violations",
            "command": "count lib",
            "field": "violations",
            "ceilings": {"lib/a.js": 3},
        }
        self.write_counters(base)
        self.rebase_onto_checkout()
        for key in ("command", "field"):
            with self.subTest(key):
                self.write_counters({**base, key: "true"})
                self.approve()
                self.assert_refused(f"biome-violations: ({key} changed) 0 -> 1")
                self.approve("biome-violations +1 counts one more folder")
                self.assert_clean()
        self.write_counters({**base, "goal": "Reworded."})
        self.approve()
        self.assert_clean()

    def test_a_changed_command_does_not_hide_a_raise(self) -> None:
        self.write_counters(
            {
                "name": "biome-violations",
                "command": "true",
                "ceilings": {"lib/a.js": 5},
            }
        )
        self.approve("biome-violations +1 new command")
        self.assert_refused("biome-violations: raised by 3, approved 1")
        self.approve("biome-violations +3 new command that finds two more")
        self.assert_clean()

    def test_the_stated_fix_clears_the_gate(self) -> None:
        before = (self.root / ".github/lint-ratchets.json").read_text(encoding="utf-8")
        self.write_counters()
        _code, _out, err = self.run_gate()
        for part in ("FIX", "restore", "Not a fix", APPROVALS):
            self.assertIn(part, err)
        self.write(".github/lint-ratchets.json", before)
        self.assert_clean()

    def test_the_stated_fix_clears_a_leftover_approval(self) -> None:
        self.approve("biome-violations +2 two more findings")
        self.assert_refused("biome-violations: raised by 0, approved 2")
        self.assert_refused("Remove a line for a counter that is not raised")
        self.approve()
        self.assert_clean()

    def test_the_stated_fix_clears_a_wrong_sum(self) -> None:
        self.write_ceilings({"lib/a.js": 6})
        self.approve("biome-violations +1 new rule")
        self.assert_refused("biome-violations: raised by 3, approved 1")
        self.assert_refused("Correct a line with a wrong sum")
        self.approve("biome-violations +3 new rule")
        self.assert_clean()

    def test_a_ceiling_lowered_on_main_later_is_not_a_raise(self) -> None:
        self.write("lib/b.js", "b")
        self.commit()
        self.git("switch", "-q", "main")
        self.write_ceilings({"lib/a.js": 1})
        self.commit()
        self.git("switch", "-q", "change")
        self.assert_clean()

    def test_what_cannot_be_read_exits_2(self) -> None:
        self.assertEqual(2, self.run_gate("no-such-ref")[0])
        self.write(".github/lint-ratchets.json", "{")
        self.assertEqual(2, self.run_gate()[0])
        self.git("rm", "-q", "-f", ".github/lint-ratchets.json")
        self.rebase_onto_checkout()
        self.write_ceilings({"lib/a.js": 4})
        self.assertEqual(2, self.run_gate()[0])


if __name__ == "__main__":
    unittest.main()
