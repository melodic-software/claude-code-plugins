#!/usr/bin/env python3
"""What a probe row records: no text from a verdict-only case, and the reason a suite skipped a case."""

from __future__ import annotations

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from typing import Any
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import probe

SECRET = "sk-probe  planted"  # noqa: S105 - a made-up value the row must not hold


def observed(**fields: object) -> dict[str, Any]:
    return {
        "version": "9.9.9",
        "cost": 0.0,
        "timeout": None,
        "usage_limited": False,
        "transcript": [],
        "uses": [],
        "results": {},
        "denied": {},
        "denial_ids": set(),
        "printed": [],
        "result_text": None,
        "result_session": None,
        "result_count": 1,
        "model_turn": False,
        **fields,
    }


TOOL_CALL: dict[str, Any] = {
    "id": "t1",
    "name": "Bash",
    "input": {},
    "subagent": False,
}
JUDGED: list[tuple[str, dict[str, Any], dict[str, Any], str]] = [
    (
        "ran",
        {"tool": "Bash"},
        observed(uses=[TOOL_CALL], results={"t1": {"text": SECRET, "is_error": False}}),
        "sk-probe planted",
    ),
    (
        probe.GREP,
        {"patterns": ["sk-probe"]},
        observed(transcript=[SECRET]),
        "sk-probe planted",
    ),
    (
        probe.REPLY,
        {"reply_match": "sk-probe"},
        observed(result_text=SECRET),
        "sk-probe planted",
    ),
    (probe.PRINTS, {"text_match": "sk-probe"}, observed(printed=[SECRET]), SECRET),
]


class RecordedTextTests(unittest.TestCase):
    def test_every_outcome_records_its_text_unless_verdict_only(self) -> None:
        for outcome, target, obs, text in JUDGED:
            case = {"outcome": outcome, "target": target}
            with self.subTest(outcome=outcome):
                shown = probe.verdict(case, obs)
                self.assertEqual((shown["verdict"], shown["text"]), ("pass", text))
                hidden = probe.verdict({**case, "verdict_only": True}, obs)
                self.assertEqual(hidden, {**shown, "text": ""})
                self.assertEqual(list(hidden), list(shown))

    def test_recorded_text_is_clipped(self) -> None:
        long = "x" * (probe.TEXT_CLIP + 1)
        case = {"outcome": probe.REPLY, "target": {"reply_match": "x"}}
        row = probe.verdict(case, observed(result_text=long))
        self.assertEqual(row["text"], long[:-1])


class SuiteSkipTests(unittest.TestCase):
    def skipped(self, **expect: object) -> dict[str, Any]:
        """The row a live run with no runs left records for one case."""
        with tempfile.TemporaryDirectory() as folder:
            case_dir = Path(folder) / "cases" / "a" / "b"
            case_dir.mkdir(parents=True)
            (case_dir / "expect.json").write_text(
                json.dumps({"outcome": "ran", **expect}), encoding="utf-8"
            )
            out = Path(folder) / "out"
            argv = ["run", "--live", "--max-runs", "0", "--out", str(out)]
            runner = mock.Mock(side_effect=AssertionError("a skipped case ran"))
            with (
                mock.patch.object(probe, "live_runner", return_value=runner),
                contextlib.redirect_stdout(io.StringIO()),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                probe.main([*argv, "--cases", str(case_dir.parents[1])])
            return json.loads((out / "results.jsonl").read_text(encoding="utf-8"))

    def test_an_explicit_case_is_skipped_unless_named(self) -> None:
        row = self.skipped(explicit=True)
        self.assertEqual(
            (row["verdict"], row["note"], row["attempts"]),
            ("skipped", "explicit case: runs live only when --case names it", 0),
        )

    def test_the_suite_ceiling_skips_a_case(self) -> None:
        row = self.skipped()
        self.assertEqual(
            (row["verdict"], row["note"], row["attempts"]),
            ("skipped", "suite ceiling reached (0 runs, 0.00 USD)", 0),
        )


class WindowsBashTests(unittest.TestCase):
    def test_git_comes_from_absolute_path_entries_only(self) -> None:
        exe = ".exe" if os.name == "nt" else ""
        with tempfile.TemporaryDirectory() as tmp:
            roots = {name: Path(tmp).resolve() / name for name in ("here", "installed")}
            for root in roots.values():
                for path in (root / "cmd" / f"git{exe}", root / "bin" / "bash.exe"):
                    path.parent.mkdir(parents=True)
                    path.write_text("", encoding="utf-8")
                    path.chmod(0o755)
            search = os.pathsep.join(["", ".", str(roots["installed"] / "cmd")])
            back = Path.cwd()
            os.chdir(roots["here"] / "cmd")
            try:
                with (
                    mock.patch.dict(os.environ, {"PATH": search}),
                    mock.patch.object(probe.git_bash, "os", SimpleNamespace(name="nt")),
                ):
                    found = probe.git_bash.bash_argv0()
            finally:
                os.chdir(back)
            self.assertEqual(found, str(roots["installed"] / "bin" / "bash.exe"))


if __name__ == "__main__":
    unittest.main()
