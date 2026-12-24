from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

RATCHET = Path(__file__).with_name("ratchet.py")
NEEDS_END_DATE = (
    "no new no-print violations while the rule is at warn",
    "no-print at warn severity; fix existing ones down to 0",
    "no new no-print violations (rule at `warn`, error date not decided yet)",
    "no-print set to warn for now",
    "no new log statements while the rule is at warn",
    'no new violations; no-print = "warn"',
    "no-print: warn",
    "severity: warn, fix existing ones down to 0",
    "the rule stays at warning level until the team decides",
    "the rule runs with warning severity",
    "Rule is WARN; fix down to 0",
    "no new no-print violations; warn for now",
    "warn until later, then error",
    "no new no-print violations; warn until <YYYY-MM-DD>, then error",
    "no new no-print violations; warn until 2099-02-30, then error",
    "no new no-print violations; warn until 2099-3-1, then error",
    "no new no-print violations; warn until Q3, then error",
    "no new no-print violations; warn until 2099-03-31",
)
ALLOWED = (
    "no new no-print violations; warn until 2099-03-31, then error",
    "the rule is at warn severity; warn until 2099-03-31, then error.",
    "no new no-print violations; fix existing ones down to 0",
    "no new compiler warnings; fix existing ones down to 0",
    "no new warnings at build time",
    "no new `console.warn` calls",
    "no new calls to logger.warn()",
    "no new `warnings.warn` calls",
    "hold the calls to warn() at today's count",
    "one hook call to warn the user",
    "one spawn is enough to warn",
    "hooks warn until the user replies",
    "the hook warns once per session",
    "no new warning-level log lines",
    "no new log messages at warn level",
    "one spawn per edit with mode=warn",
    "no new rule at warn severity; move existing ones to error",
    "fewer rules set to warn",
    "no new warning suppressions",
    "one early-warning query per request",
    "no new error, warning and info events",
)


def run(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(RATCHET), *args],
        capture_output=True,
        text=True,
        check=False,
        timeout=60,
    )


def add(file: Path, goal: str) -> subprocess.CompletedProcess[str]:
    return run(
        *("add", "--file", str(file), "--name", "no-print", "--field", "violations"),
        *("--command", "echo violations=3", "--runs", "1", "--goal", goal),
    )


def recorded(work: str, goal: str) -> Path:
    file = Path(work, "ratchets.json")
    counter = {
        "name": "no-print",
        "command": "echo violations=3",
        "field": "violations",
        "ceiling": 3,
        "goal": goal,
    }
    file.write_text(json.dumps({"counters": [counter]}), encoding="utf-8")
    return file


class WarnGoal(unittest.TestCase):
    def assert_message(self, output: str, file: Path) -> None:
        for part in (
            str(file),
            "'no-print'",
            "ask the user for the date",
            "error severity",
            "Inventing a date",
            "is not a fix",
        ):
            self.assertIn(part, output)

    def test_add_refuses_a_warn_goal_without_a_real_end_date(self) -> None:
        for goal in NEEDS_END_DATE:
            with self.subTest(goal=goal), tempfile.TemporaryDirectory() as work:
                file = Path(work, "ratchets.json")
                result = add(file, goal)
                self.assertEqual(result.returncode, 2, result.stdout)
                self.assert_message(result.stderr, file)
                self.assertFalse(file.exists())

    def test_add_accepts_a_dated_warn_goal_and_other_senses_of_warn(self) -> None:
        for goal in ALLOWED:
            with self.subTest(goal=goal), tempfile.TemporaryDirectory() as work:
                result = add(Path(work, "ratchets.json"), goal)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_check_fails_a_recorded_warn_goal_until_it_has_a_date(self) -> None:
        with tempfile.TemporaryDirectory() as work:
            file = recorded(work, "the rule is at warn")
            result = run("check", "--file", str(file))
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assert_message(result.stdout, file)
            file = recorded(work, "warn until 2099-03-31, then error")
            result = run("check", "--file", str(file))
            self.assertEqual(result.returncode, 0, result.stdout)


if __name__ == "__main__":
    unittest.main()
