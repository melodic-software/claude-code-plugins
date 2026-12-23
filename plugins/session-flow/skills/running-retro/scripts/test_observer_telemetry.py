#!/usr/bin/env python3
# test-scope: plugins/session-flow/.claude-plugin/plugin.json
# test-scope: plugins/session-flow/skills/running-retro/scripts/observer.py

from __future__ import annotations

import contextlib
import importlib.util
import json
import sys
import tempfile
import unittest
from collections.abc import Callable, Generator
from pathlib import Path
from typing import Any
from unittest import mock


def _load_observer() -> Any:
    spec = importlib.util.spec_from_file_location(
        "observer_telemetry_under_test",
        str(Path(__file__).with_name("observer.py")),
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


observer = _load_observer()
claude_cli: Any = sys.modules["claude_cli"]

PRODUCED_RUN: dict[str, Any] = json.loads(
    Path(__file__)
    .with_name("fixtures")
    .joinpath("claude-p-result.json")
    .read_text(encoding="utf-8")
)
COMPLETED_RUN: dict[str, Any] = {
    **PRODUCED_RUN,
    "result": "### Checkpoint findings\n\nok",
}
MANIFEST_USER_CONFIG: dict[str, Any] = json.loads(
    (observer._PLUGIN_DIR / ".claude-plugin" / "plugin.json").read_text(
        encoding="utf-8"
    )
)["userConfig"]


def make_observer(
    tmp: Path,
    *,
    session_id: str = "sid",
    min_lines: int = 0,
    extra_args: tuple[str, ...] = (),
) -> Any:
    (tmp / "work").mkdir(exist_ok=True)
    (tmp / "ledger").mkdir(exist_ok=True)
    transcript = tmp / "sess.jsonl"
    if not transcript.exists():
        transcript.write_text("", encoding="utf-8")
    argv = [
        "--transcript",
        str(transcript),
        "--work-dir",
        str(tmp / "work"),
        "--ledger-dir",
        str(tmp / "ledger"),
        "--session-id",
        session_id,
        "--topic",
        "test",
        "--min-lines",
        str(min_lines),
        "--analysis",
        *extra_args,
    ]
    args = observer.build_parser().parse_args(argv)
    return observer.Observer(args)


@contextlib.contextmanager
def fake_analysis_run(
    *,
    stdout: str | None = None,
    on_run: Callable[[], None] | None = None,
) -> Generator[None]:
    class FakeProc:
        returncode = 0
        stderr = ""
        stdout_text = json.dumps(COMPLETED_RUN) if stdout is None else stdout

        def __init__(self) -> None:
            self.stdout = self.stdout_text

    def fake_run(_cmd: list[str], **_kw: Any) -> FakeProc:
        if on_run is not None:
            on_run()
        return FakeProc()

    saved_find = observer._find_claude
    saved_run = observer.subprocess.run
    saved_version = claude_cli._CLAUDE_VERSION_CACHE
    observer._find_claude = lambda: "claude"
    observer.subprocess.run = fake_run
    claude_cli._CLAUDE_VERSION_CACHE = (2, 1, 259)
    with mock.patch.object(observer.Observer, "_stamp_plugin_usage"):
        try:
            yield
        finally:
            observer._find_claude = saved_find
            observer.subprocess.run = saved_run
            claude_cli._CLAUDE_VERSION_CACHE = saved_version


def parse_usage_log_record(log_text: str) -> dict[str, Any]:
    marker = "analysis usage: "
    lines = [line for line in log_text.splitlines() if marker in line]
    if len(lines) != 1:
        raise AssertionError(f"expected 1 usage log line, got {len(lines)}")
    payload = lines[0].split(marker, 1)[1]
    return json.loads(payload)


class ObserverEffortAndTimeoutTelemetry(unittest.TestCase):
    def test_a_family_default_is_stored_with_the_model_that_answered(self) -> None:
        self.assertEqual(
            MANIFEST_USER_CONFIG["observer_analysis_model"]["default"], "opus"
        )
        answered: dict[str, dict[str, int]] = {
            "claude-opus-5-7": {},
            "claude-haiku-5-5": {},
        }
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(Path(d), session_id="family")
            ob.obs_path.write_text('{"t":"user"}\n', encoding="utf-8")
            with fake_analysis_run(
                stdout=json.dumps({**COMPLETED_RUN, "modelUsage": answered})
            ):
                self.assertTrue(ob._run_analysis())
            (run,) = json.loads(ob.status_path.read_text(encoding="utf-8"))[
                "analysis_runs"
            ]
            logged = parse_usage_log_record(ob.log_path.read_text(encoding="utf-8"))
        for record in (run, logged):
            self.assertEqual(record["model"], "opus")
            self.assertEqual(record["model_ids"], sorted(answered))

    def test_successful_analysis_records_model_effort_and_capped_false(self) -> None:
        default_model = str(MANIFEST_USER_CONFIG["observer_analysis_model"]["default"])
        default_effort = str(
            MANIFEST_USER_CONFIG["observer_analysis_effort"]["default"]
        )
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(Path(d), session_id="ok-default")
            ob.obs_path.write_text('{"t":"user"}\n', encoding="utf-8")
            with fake_analysis_run():
                self.assertTrue(ob._run_analysis())

            status: dict[str, Any] = json.loads(
                ob.status_path.read_text(encoding="utf-8")
            )
            (run,) = status["analysis_runs"]
            self.assertEqual(run["model"], default_model)
            self.assertEqual(run["effort"], default_effort)
            self.assertIs(run["capped"], False)
            self.assertEqual(run["duration_ms"], 1855)
            self.assertEqual(run["total_cost_usd"], PRODUCED_RUN["total_cost_usd"])
            self.assertEqual(
                run["usage"],
                {
                    "input_tokens": 2,
                    "cache_creation_input_tokens": 98015,
                    "cache_read_input_tokens": 0,
                    "output_tokens": 4,
                },
            )
            self.assertIn("at", run)

            logged = parse_usage_log_record(ob.log_path.read_text(encoding="utf-8"))
            self.assertEqual(logged["model"], default_model)
            self.assertEqual(logged["effort"], default_effort)
            self.assertIs(logged["capped"], False)
            self.assertEqual(logged["duration_ms"], 1855)
            self.assertEqual(logged["usage"], run["usage"])

    def test_successful_analysis_records_explicit_model_and_effort_overrides(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(
                Path(d),
                session_id="ok-override",
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "low"),
            )
            ob.obs_path.write_text('{"t":"user"}\n', encoding="utf-8")
            with fake_analysis_run():
                self.assertTrue(ob._run_analysis())

            status: dict[str, Any] = json.loads(
                ob.status_path.read_text(encoding="utf-8")
            )
            (run,) = status["analysis_runs"]
            self.assertEqual(run["model"], "claude-sonnet-5-5")
            self.assertEqual(run["effort"], "low")
            self.assertIs(run["capped"], False)

            logged = parse_usage_log_record(ob.log_path.read_text(encoding="utf-8"))
            self.assertEqual(logged["model"], "claude-sonnet-5-5")
            self.assertEqual(logged["effort"], "low")

    def test_timeout_records_model_effort_capped_true_and_timeout_secs(self) -> None:
        default_model = str(MANIFEST_USER_CONFIG["observer_analysis_model"]["default"])
        default_effort = str(
            MANIFEST_USER_CONFIG["observer_analysis_effort"]["default"]
        )
        cases: tuple[tuple[tuple[str, ...], str, str, float], ...] = (
            ((), default_model, default_effort, 600.0),
            (
                (
                    "--model",
                    "claude-sonnet-5-5",
                    "--effort",
                    "high",
                    "--analysis-timeout-seconds",
                    "120",
                ),
                "claude-sonnet-5-5",
                "high",
                120.0,
            ),
        )
        for extra_args, exp_model, exp_effort, exp_timeout in cases:
            with self.subTest(model=exp_model, effort=exp_effort, timeout=exp_timeout):

                def raise_timeout(timeout_val: float = exp_timeout) -> None:
                    raise observer.subprocess.TimeoutExpired("claude", timeout_val)

                with tempfile.TemporaryDirectory() as d:
                    ob = make_observer(
                        Path(d),
                        session_id="timed-out",
                        extra_args=extra_args,
                    )
                    ob.obs_path.write_text('{"t":"user"}\n', encoding="utf-8")
                    with fake_analysis_run(on_run=raise_timeout):
                        self.assertFalse(ob._run_analysis())

                    status: dict[str, Any] = json.loads(
                        ob.status_path.read_text(encoding="utf-8")
                    )
                    (run,) = status["analysis_runs"]
                    self.assertEqual(run["model"], exp_model)
                    self.assertEqual(run["effort"], exp_effort)
                    self.assertIs(run["capped"], True)
                    self.assertEqual(run["timeout_secs"], exp_timeout)
                    self.assertEqual(run["failed"], "TimeoutExpired")
                    self.assertIn("at", run)
                    self.assertTrue(ob.obs_path.exists())

    def test_oserror_records_model_effort_and_capped_false(self) -> None:
        def raise_missing() -> None:
            raise FileNotFoundError("claude")

        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(
                Path(d),
                session_id="oserr",
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "high"),
            )
            ob.obs_path.write_text('{"t":"user"}\n', encoding="utf-8")
            with fake_analysis_run(on_run=raise_missing):
                self.assertFalse(ob._run_analysis())

            status: dict[str, Any] = json.loads(
                ob.status_path.read_text(encoding="utf-8")
            )
            (run,) = status["analysis_runs"]
            self.assertEqual(run["model"], "claude-sonnet-5-5")
            self.assertEqual(run["effort"], "high")
            self.assertIs(run["capped"], False)
            self.assertEqual(run["failed"], "FileNotFoundError")
            self.assertEqual(run["timeout_secs"], 600.0)

    def test_failed_json_run_records_model_effort_and_capped_false(self) -> None:
        failed_body = {
            **COMPLETED_RUN,
            "is_error": True,
            "result": "API Error",
        }
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(
                Path(d),
                session_id="api-err",
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "medium"),
            )
            ob.obs_path.write_text('{"t":"user"}\n', encoding="utf-8")
            with fake_analysis_run(stdout=json.dumps(failed_body)):
                self.assertFalse(ob._run_analysis())

            status: dict[str, Any] = json.loads(
                ob.status_path.read_text(encoding="utf-8")
            )
            (run,) = status["analysis_runs"]
            self.assertEqual(run["model"], "claude-sonnet-5-5")
            self.assertEqual(run["effort"], "medium")
            self.assertIs(run["capped"], False)
            logged = parse_usage_log_record(ob.log_path.read_text(encoding="utf-8"))
            self.assertEqual(logged["model"], "claude-sonnet-5-5")
            self.assertEqual(logged["effort"], "medium")

    def test_skipped_below_min_lines_records_model_effort_and_capped_false(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(
                Path(d),
                session_id="skip-min",
                min_lines=5,
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "low"),
            )
            ob.obs_path.write_text('{"t":"user"}\n' * 2, encoding="utf-8")
            with fake_analysis_run():
                self.assertFalse(ob._run_analysis())

            status: dict[str, Any] = json.loads(
                ob.status_path.read_text(encoding="utf-8")
            )
            (run,) = status["analysis_runs"]
            self.assertEqual(run["model"], "claude-sonnet-5-5")
            self.assertEqual(run["effort"], "low")
            self.assertIs(run["capped"], False)
            self.assertEqual(run["lines"], 2)
            self.assertIn("analysis skipped", run["skipped"])

    def test_timeout_and_model_effort_defaults_unchanged(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(Path(d), session_id="defaults")
            self.assertEqual(ob.analysis_timeout_secs, 600.0)
            self.assertEqual(
                ob.model,
                str(MANIFEST_USER_CONFIG["observer_analysis_model"]["default"]),
            )
            self.assertEqual(
                ob.effort,
                str(MANIFEST_USER_CONFIG["observer_analysis_effort"]["default"]),
            )


if __name__ == "__main__":
    unittest.main()
