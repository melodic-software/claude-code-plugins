# test-scope: plugins/developer-experience/evals/sources/judge/judge.py
"""Tests for optional --effort passthrough and effort/cli_version recording in judge.py."""

from __future__ import annotations

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import ModuleType
from typing import Any
from unittest import mock

JUDGE_PATH = Path(__file__).resolve().parent / "judge.py"
RESULT_FIXTURE = (
    Path(__file__).resolve().parent / "test-fixtures" / "claude-p-result.json"
)


def _load_judge(scratch: Path) -> ModuleType:
    with mock.patch.dict(os.environ, {"DX_JUDGE_SCRATCH": str(scratch)}):
        spec = importlib.util.spec_from_file_location("dx_judge_under_test", JUDGE_PATH)
        if spec is None or spec.loader is None:
            raise AssertionError("could not load judge.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod


def _make_stub_claude(
    bin_dir: Path, calls_file: Path, *, fail_version: bool = False
) -> None:
    bin_dir.mkdir(parents=True, exist_ok=True)
    stub = bin_dir / "claude"
    stub.write_text(
        f"""#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
if sys.argv[1:] == ["--version"]:
    if {fail_version!r}:
        sys.exit(1)
    print("2.1.353 (Claude Code)")
    sys.exit(0)
prompt = sys.stdin.read()
tag = "LABEL" if "LABEL: PASS" in prompt else "VERDICT"
with open({str(calls_file)!r}, "a", encoding="utf-8") as fh:
    fh.write(json.dumps({{
        "argv": sys.argv[1:],
        "effort_env": os.environ.get("CLAUDE_CODE_EFFORT_LEVEL"),
    }}) + "\\n")
payload = json.loads(Path({str(RESULT_FIXTURE)!r}).read_text(encoding="utf-8"))
payload["result"] = f"Looks good.\\n{{tag}}: PASS"
print(json.dumps(payload))
""",
        encoding="utf-8",
    )
    stub.chmod(0o755)


def _setup_workspace(tmp_path: Path, mod: Any) -> None:
    here = tmp_path / "judge"
    evals = tmp_path
    labels = evals / "labels"
    cal = here / "calibration"
    (labels / "S3/7/samples").mkdir(parents=True)
    (here / "inputs/S3/7").mkdir(parents=True)
    (here / "items.json").write_text(
        json.dumps(
            [
                {
                    "scenario": "S3",
                    "item": 7,
                    "rubric": "Check rubric",
                    "context": "Check context",
                    "instructions": "Grade strictly.",
                }
            ]
        ),
        encoding="utf-8",
    )
    (here / "status.json").write_text(
        json.dumps({"S3/7": {"version": 1, "counted": True}}),
        encoding="utf-8",
    )
    (labels / "S3/7/samples/real-A0-run1.md").write_text(
        "sample output", encoding="utf-8"
    )
    (here / "inputs/S3/7/A0-run2.md").write_text("score output", encoding="utf-8")
    mod.HERE = here
    mod.EVALS = evals
    mod.LABELS = labels
    mod.CAL = cal


class TestJudgeEffortAndVersion(unittest.TestCase):
    def test_help_documents_effort(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            env = os.environ.copy()
            env["DX_JUDGE_SCRATCH"] = str(Path(tmp) / "scratch")
            proc = subprocess.run(  # noqa: S603 - invokes repo-local judge.py with sys.executable
                [sys.executable, "-I", str(JUDGE_PATH), "--help"],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0)
            self.assertIn("--effort", proc.stdout)

    def test_invalid_effort_returns_usage_error(self) -> None:
        cases = [
            ["judge.py", "label", "--effort"],
            ["judge.py", "label", "--effort", "turbo"],
            ["judge.py", "--effort", "invalid", "label"],
            ["judge.py", "calibrate", "sonnet", "1", "--effort", "extreme"],
            ["judge.py", "score", "sonnet", "--effort"],
        ]
        with tempfile.TemporaryDirectory() as tmp:
            mod: Any = _load_judge(Path(tmp) / "scratch")
            for argv in cases:
                with self.subTest(argv=argv):
                    self.assertEqual(mod.main(argv), 2)

    def test_label_default_uses_medium_and_strips_child_env(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            calls_file = tmp_path / "calls.jsonl"
            bin_dir = tmp_path / "bin"
            _make_stub_claude(bin_dir, calls_file)
            clean_env = {
                k: v for k, v in os.environ.items() if k != "CLAUDE_CODE_EFFORT_LEVEL"
            }
            clean_env["PATH"] = f"{bin_dir}:{os.environ.get('PATH', '')}"
            with mock.patch.dict(os.environ, clean_env, clear=True):
                mod: Any = _load_judge(tmp_path / "scratch")
                _setup_workspace(tmp_path, mod)
                self.assertEqual(mod.main(["judge.py", "label", "S3/7"]), 0)

            calls = [
                json.loads(line)
                for line in calls_file.read_text(encoding="utf-8").splitlines()
            ]
            self.assertEqual(len(calls), 1)
            idx = calls[0]["argv"].index("--effort")
            self.assertEqual(calls[0]["argv"][idx + 1], "medium")
            self.assertIsNone(calls[0]["effort_env"])

            rows = [
                json.loads(line)
                for line in (tmp_path / "labels/S3/7/labels.jsonl")
                .read_text(encoding="utf-8")
                .splitlines()
            ]
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0]["effort"], "medium")
            self.assertEqual(rows[0]["cli_version"], "2.1.353 (Claude Code)")
            self.assertEqual(rows[0]["model_ids"], ["claude-haiku-5-5"])

    def test_env_effort_overrides_default_while_child_env_stays_isolated(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            calls_file = tmp_path / "calls.jsonl"
            bin_dir = tmp_path / "bin"
            _make_stub_claude(bin_dir, calls_file)
            env_patch = {
                "PATH": f"{bin_dir}:{os.environ.get('PATH', '')}",
                "CLAUDE_CODE_EFFORT_LEVEL": "high",
            }
            with mock.patch.dict(os.environ, env_patch):
                mod: Any = _load_judge(tmp_path / "scratch")
                _setup_workspace(tmp_path, mod)
                self.assertEqual(mod.main(["judge.py", "label", "S3/7"]), 0)

            calls = [
                json.loads(line)
                for line in calls_file.read_text(encoding="utf-8").splitlines()
            ]
            self.assertEqual(len(calls), 1)
            idx = calls[0]["argv"].index("--effort")
            self.assertEqual(calls[0]["argv"][idx + 1], "high")
            self.assertIsNone(calls[0]["effort_env"])

            rows = [
                json.loads(line)
                for line in (tmp_path / "labels/S3/7/labels.jsonl")
                .read_text(encoding="utf-8")
                .splitlines()
            ]
            self.assertEqual(rows[0]["effort"], "high")

    def test_invalid_env_effort_returns_usage_error(self) -> None:
        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.dict(os.environ, {"CLAUDE_CODE_EFFORT_LEVEL": "turbo"}),
        ):
            mod: Any = _load_judge(Path(tmp) / "scratch")
            self.assertEqual(mod.main(["judge.py", "label", "S3/7"]), 2)

    def test_label_calibrate_score_pass_explicit_effort_over_env_and_record_metadata(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            calls_file = tmp_path / "calls.jsonl"
            bin_dir = tmp_path / "bin"
            _make_stub_claude(bin_dir, calls_file)
            env_patch = {
                "PATH": f"{bin_dir}:{os.environ.get('PATH', '')}",
                "CLAUDE_CODE_EFFORT_LEVEL": "xhigh",
            }
            with mock.patch.dict(os.environ, env_patch):
                mod: Any = _load_judge(tmp_path / "scratch")
                _setup_workspace(tmp_path, mod)
                self.assertEqual(
                    mod.main(["judge.py", "label", "--effort", "medium", "S3/7"]), 0
                )
                self.assertEqual(
                    mod.main(
                        [
                            "judge.py",
                            "calibrate",
                            "sonnet",
                            "1",
                            "--effort",
                            "high",
                            "S3/7",
                        ]
                    ),
                    0,
                )
                self.assertEqual(
                    mod.main(
                        ["judge.py", "--effort", "low", "score", "sonnet", "S3/7"]
                    ),
                    0,
                )

            calls = [
                json.loads(line)
                for line in calls_file.read_text(encoding="utf-8").splitlines()
            ]
            self.assertEqual(len(calls), 3)
            for call, expected in zip(calls, ("medium", "high", "low"), strict=True):
                idx = call["argv"].index("--effort")
                self.assertEqual(call["argv"][idx + 1], expected)

            label_row = json.loads(
                (tmp_path / "labels/S3/7/labels.jsonl")
                .read_text(encoding="utf-8")
                .strip()
            )
            cal_row = json.loads(
                (tmp_path / "judge/calibration/sonnet-v1/S3/7.jsonl")
                .read_text(encoding="utf-8")
                .strip()
            )
            score_row = json.loads(
                (tmp_path / "judge/scores/sonnet-v1/S3/7.jsonl")
                .read_text(encoding="utf-8")
                .strip()
            )

            self.assertEqual(label_row["effort"], "medium")
            self.assertEqual(label_row["cli_version"], "2.1.353 (Claude Code)")
            self.assertEqual(cal_row["effort"], "high")
            self.assertEqual(cal_row["cli_version"], "2.1.353 (Claude Code)")
            self.assertEqual(score_row["effort"], "low")
            self.assertEqual(score_row["cli_version"], "2.1.353 (Claude Code)")

    def test_cli_version_falls_back_to_unknown_when_version_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            calls_file = tmp_path / "calls.jsonl"
            bin_dir = tmp_path / "bin"
            _make_stub_claude(bin_dir, calls_file, fail_version=True)
            env_patch = {"PATH": f"{bin_dir}:{os.environ.get('PATH', '')}"}
            with mock.patch.dict(os.environ, env_patch):
                mod: Any = _load_judge(tmp_path / "scratch")
                _setup_workspace(tmp_path, mod)
                self.assertEqual(
                    mod.main(["judge.py", "label", "--effort", "xhigh", "S3/7"]), 0
                )

            label_row = json.loads(
                (tmp_path / "labels/S3/7/labels.jsonl")
                .read_text(encoding="utf-8")
                .strip()
            )
            self.assertEqual(label_row["effort"], "xhigh")
            self.assertEqual(label_row["cli_version"], "unknown")


if __name__ == "__main__":
    unittest.main()
