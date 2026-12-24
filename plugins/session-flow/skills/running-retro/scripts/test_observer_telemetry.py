#!/usr/bin/env python3
# test-scope: plugins/session-flow/.claude-plugin/plugin.json
# test-scope: plugins/session-flow/skills/running-retro/scripts/observer.py
# test-scope: plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/session-flow/scripts/claude_cli.py
# test-scope: plugins/session-flow/scripts/plugin_paths.py plugins/session-flow/scripts/transcript_reader.py

from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from typing import Any

from test_observer import (
    COMPLETED_RUN,
    MANIFEST_USER_CONFIG,
    PRODUCED_RUN,
    fake_uncaptured_run,
    make_observer,
    observer,
    read_json,
    ready_observer,
)

DEFAULT_MODEL = str(MANIFEST_USER_CONFIG["observer_analysis_model"]["default"])
DEFAULT_EFFORT = str(MANIFEST_USER_CONFIG["observer_analysis_effort"]["default"])


def parse_usage_log_record(log_text: str) -> dict[str, Any]:
    marker = "analysis usage: "
    lines = [line for line in log_text.splitlines() if marker in line]
    if len(lines) != 1:
        raise AssertionError(f"expected 1 usage log line, got {len(lines)}")
    payload = lines[0].split(marker, 1)[1]
    return json.loads(payload)


class ObserverEffortAndTimeoutTelemetry(unittest.TestCase):
    def analyze(self, ob: Any, expected: bool, **fake: Any) -> dict[str, Any]:
        with fake_uncaptured_run(**fake):
            self.assertIs(ob._run_analysis(), expected)
        (run,) = read_json(ob.status_path)["analysis_runs"]
        return run

    def test_a_family_default_is_stored_with_the_model_that_answered(self) -> None:
        self.assertEqual(
            MANIFEST_USER_CONFIG["observer_analysis_model"]["default"], "opus"
        )
        answered: dict[str, dict[str, int]] = {
            "claude-opus-5-7": {},
            "claude-haiku-5-5": {},
        }
        with tempfile.TemporaryDirectory() as d:
            ob = ready_observer(Path(d), session_id="family")
            run = self.analyze(
                ob, True, stdout=json.dumps({**COMPLETED_RUN, "modelUsage": answered})
            )
            logged = parse_usage_log_record(ob.log_path.read_text(encoding="utf-8"))
        for record in (run, logged):
            self.assertEqual(record["model"], "opus")
            self.assertEqual(record["model_ids"], sorted(answered))

    def test_successful_analysis_records_model_effort_and_capped_false(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            ob = ready_observer(Path(d), session_id="ok-default")
            run = self.analyze(ob, True)
            self.assertEqual(run["model"], DEFAULT_MODEL)
            self.assertEqual(run["effort"], DEFAULT_EFFORT)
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
            self.assertEqual(logged["model"], DEFAULT_MODEL)
            self.assertEqual(logged["effort"], DEFAULT_EFFORT)
            self.assertIs(logged["capped"], False)
            self.assertEqual(logged["duration_ms"], 1855)
            self.assertEqual(logged["usage"], run["usage"])

    def test_successful_analysis_records_explicit_model_and_effort_overrides(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as d:
            ob = ready_observer(
                Path(d),
                session_id="ok-override",
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "low"),
            )
            run = self.analyze(ob, True)
            self.assertEqual(run["model"], "claude-sonnet-5-5")
            self.assertEqual(run["effort"], "low")
            self.assertIs(run["capped"], False)

            logged = parse_usage_log_record(ob.log_path.read_text(encoding="utf-8"))
            self.assertEqual(logged["model"], "claude-sonnet-5-5")
            self.assertEqual(logged["effort"], "low")

    def test_timeout_records_model_effort_capped_true_and_timeout_secs(self) -> None:
        cases: tuple[tuple[tuple[str, ...], str, str, float], ...] = (
            ((), DEFAULT_MODEL, DEFAULT_EFFORT, 600.0),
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
                    ob = ready_observer(
                        Path(d),
                        session_id="timed-out",
                        extra_args=extra_args,
                    )
                    run = self.analyze(ob, False, on_run=raise_timeout)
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
            ob = ready_observer(
                Path(d),
                session_id="oserr",
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "high"),
            )
            run = self.analyze(ob, False, on_run=raise_missing)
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
            ob = ready_observer(
                Path(d),
                session_id="api-err",
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "medium"),
            )
            run = self.analyze(ob, False, stdout=json.dumps(failed_body))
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
            ob = ready_observer(
                Path(d),
                session_id="skip-min",
                lines=2,
                min_lines=5,
                extra_args=("--model", "claude-sonnet-5-5", "--effort", "low"),
            )
            run = self.analyze(ob, False)
            self.assertEqual(run["model"], "claude-sonnet-5-5")
            self.assertEqual(run["effort"], "low")
            self.assertIs(run["capped"], False)
            self.assertEqual(run["lines"], 2)
            self.assertIn("analysis skipped", run["skipped"])

    def test_timeout_and_model_effort_defaults_unchanged(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            ob = make_observer(Path(d), session_id="defaults")
            self.assertEqual(ob.analysis_timeout_secs, 600.0)
            self.assertEqual(ob.model, DEFAULT_MODEL)
            self.assertEqual(ob.effort, DEFAULT_EFFORT)


if __name__ == "__main__":
    unittest.main()
