from __future__ import annotations

import contextlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from collections.abc import Generator
from pathlib import Path

for _git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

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
    "no-print at warn (no date yet)",
    "no new no-print violations at warn severity (no date yet)",
    "no new no-print violations, warn for now",
    "the rule is at warn severity in the lint config",
    "no-print at warn severity in tools/lint.toml",
    "keep no-print on warn",
    "no-print is a warning for now",
    "no new rule violations at warn severity",
    "no new no-print violations; rule at warn severity (date for error undecided)",
    "rule at warn severity by request; date undecided",
    "no-print runs at warn severity in the logger package",
    "no new violations of no-console at warn severity in rules/",
    "all rules are at warn",
    "no-print was set to warn at the user's request",
    "no-print still warn",
    "no-print is at warn!",
    "no new no-print findings at warn for now",
    "no-print severity: warning",
    "the rule runs in warn mode",
    "no-print runs in warn mode until the team decides",
    "no-print is in warn mode",
    "no-print in warn mode",
    "no new no-print issues at warn; date undecided",
    "no-print stays in `warn` mode for now",
    "keep no-print in warn mode",
    "no-print set to warn mode",
    "no-print runs in warning mode",
    "no-script runs in warn mode",
    "every rule runs in warn mode",
    "no new no-print violations in warn mode",
    "no-print is warn-only until we decide",
    'no new violations (no-print = "warn" in lint.toml)',
    "no new violations - warn, date to be decided",
    "no-print at 'warn' during the rollout",
    "no new no-print violations; currently warn, error date to be decided",
    "no new no-print violations [warn]",
    "the rule currently warns",
    "keep the no-print rule as warn for now",
    "no-print rule on warn until decided",
    "no new no-print findings (warn severity, error later)",
    "no new no-print findings at warn in lint.toml for now",
    "one spawn while no-print is still in warn mode",
    "no-print is the only one in warn mode",
    "no-print is still in the warn mode",
    "the rule is at warn and error later",
    "no-print is at warn and error comes later",
    "the rule stays at warn or info until the team decides",
)
ALLOWED = (
    "no new findings at warning severity",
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
    "no new shellcheck findings at warning severity",
    "no new findings of severity warning",
    "no new spans with level=warn",
    "the rule is at error severity; never set to warn",
    "the rule is at error, not at warn",
    "no-print is at error severity; it was at warn until 2026-12-01",
    "no new CS8618 reported as warning",
    "no new Kubernetes events at warning level",
    "no new telemetry events at level warn",
    "one spawn per hook in warn mode",
    "one spawn per edit in warn mode",
    "no new 'warn!' calls",
    "no new log lines at warn level. Correlation: unproven: pending a week of data",
    "one spawn when the hook runs in warn mode",
    "one spawn per hook that is in warning mode",
    "no extra spawn for warn mode",
    "one spawn per check in warn mode",
    "one spawn when the hook is still in warn mode",
    "one spawn per hook in the warn mode",
    "one spawn when the check runs in warn mode",
    "one spawn per commit in warn mode",
    "one spawn when the hook still runs in warn mode",
    "one process when the command stays in warn mode",
    "warn mode adds no spawn",
    "one spawn when the hook decides to warn",
    "the warn verdict costs one spawn",
    "no new warn-only rules",
    "one spawn when a hook blocks on warn",
    "the hook is warning the user once",
    "hooks still warn the user when a file is missing",
    "no new error, warn and info events",
    "no new warning-severity alerts",
    "the rule is no longer at warn",
    "no new calls to warn",
    "the number of rules at warn severity",
    "no new hooks; warn the user once",
    "no new SC2086 findings at severity warning and above",
    "count of log entries with severity WARNING",
    "warn-free build",
    "no spawn in the warn path",
    "no rule left at warn",
    "one query for the entries that are at warn or above",
    "one query for the logs that are at warn and error events",
    "no warn or error level events",
    "no warn and error severity findings",
)


GIT = (
    shutil.which("git") or "git",
    *("-c", "user.name=test", "-c", "user.email=test@example.invalid"),
    *("-c", "commit.gpgsign=false"),
)
PER_FILE_GOAL = "no new no-print violations"


def run(*args: str, cwd: Path | None = None) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(RATCHET), *args],
        capture_output=True,
        text=True,
        check=False,
        timeout=60,
        cwd=cwd,
    )


def add(
    file: Path, goal: str, *flags: str, command: str = "echo violations=3"
) -> subprocess.CompletedProcess[str]:
    return run(
        *("add", "--file", str(file), "--name", "no-print", "--field", "violations"),
        *("--command", command, "--runs", "1", "--goal", goal, *flags),
    )


def write(file: Path, *counters: dict[str, object], **keys: object) -> None:
    file.write_text(json.dumps({**keys, "counters": counters}), encoding="utf-8")


def single(goal: str) -> dict[str, object]:
    return {
        "name": "no-print",
        "command": "echo violations=3",
        "field": "violations",
        "ceiling": 3,
        "goal": goal,
    }


def per_file(goal: str) -> dict[str, object]:
    return {
        "name": "no-print",
        "command": "echo a.py violations=3",
        "field": "violations",
        "ceilings": {"a.py": 3},
        "goal": goal,
    }


@contextlib.contextmanager
def merged(counter: dict[str, object]) -> Generator[Path, None, None]:
    with tempfile.TemporaryDirectory() as work:
        file = Path(work, "ratchets.json")
        write(file, counter)
        for args in (
            ("init", "--quiet"),
            ("add", "ratchets.json"),
            ("commit", "--quiet", "--message", "base"),
        ):
            subprocess.run([*GIT, *args], cwd=work, check=True)
        yield file


def check_merged(file: Path) -> subprocess.CompletedProcess[str]:
    return run("check", "--file", str(file), "--base-ref", "HEAD", cwd=file.parent)


class WarnGoal(unittest.TestCase):
    def assert_message(self, output: str, file: Path) -> None:
        for part in (
            str(file),
            "'no-print'",
            "ask the user for the date",
            "error severity",
            "no new findings at warning severity",
            "Inventing a date",
            "is not a fix",
        ):
            self.assertIn(part, output)

    def undated(self, goals: tuple[str, ...]) -> list[str]:
        with tempfile.TemporaryDirectory() as work:
            file = Path(work, "ratchets.json")
            write(file, *({**single(goal), "name": goal} for goal in goals))
            result = run("check", "--file", str(file))
        lines = result.stdout.splitlines()
        self.assertEqual(sum(line.startswith("OK ") for line in lines), len(goals))
        self.assertEqual(result.returncode, int(len(lines) > len(goals)), result.stderr)
        return [
            goal
            for goal in goals
            if any(
                line.startswith(f"UNDATED {file}, counter {goal!r}:") for line in lines
            )
        ]

    def test_a_goal_that_puts_the_rule_at_warn_needs_a_real_end_date(self) -> None:
        self.assertEqual(self.undated(NEEDS_END_DATE), list(NEEDS_END_DATE))

    def test_a_dated_goal_or_another_sense_of_warn_passes(self) -> None:
        self.assertEqual(self.undated(ALLOWED), [])

    def test_add_writes_nothing_until_the_warn_goal_has_a_date(self) -> None:
        with tempfile.TemporaryDirectory() as work:
            file = Path(work, "ratchets.json")
            result = add(file, "no-print at warn (no date yet)")
            self.assertEqual(result.returncode, 2, result.stdout)
            self.assert_message(result.stderr, file)
            self.assertFalse(file.exists())
            result = add(file, "warn until 2099-03-31, then error")
            self.assertEqual(result.returncode, 0, result.stderr)

    def test_check_fails_a_merged_warn_goal_until_it_has_a_date(self) -> None:
        with merged(single("the rule is at warn")) as file:
            result = check_merged(file)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assert_message(result.stdout, file)
            write(file, single("warn until 2099-03-31, then error"))
            result = check_merged(file)
            self.assertEqual(result.returncode, 0, result.stdout)

    def test_moving_a_single_ceiling_to_error_as_told_clears_the_check(self) -> None:
        with merged(single("the rule is at warn")) as file:
            told = check_merged(file).stdout
            for step in ("remove this entry", "add --per-file", '"reasons"'):
                self.assertIn(step, told)
            write(file, reasons={"no-print": "per-file ceilings at error severity"})
            command = "echo a.py violations=3"
            result = add(file, PER_FILE_GOAL, "--per-file", command=command)
            self.assertEqual(result.returncode, 0, result.stderr)
            result = check_merged(file)
            self.assertEqual(result.returncode, 0, result.stdout)

    def test_moving_per_file_ceilings_to_error_as_told_clears_the_check(self) -> None:
        with merged(per_file("the rule is at warn")) as file:
            told = check_merged(file).stdout
            self.assertIn("take warn out of the goal", told)
            self.assertNotIn("add --per-file", told)
            write(file, per_file(PER_FILE_GOAL))
            result = check_merged(file)
            self.assertEqual(result.returncode, 0, result.stdout)


if __name__ == "__main__":
    unittest.main()
