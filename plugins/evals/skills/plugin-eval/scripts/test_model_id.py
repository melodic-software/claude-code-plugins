#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/bash_paths.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/* plugins/evals/skills/plugin-eval/scripts/fixtures/model-pairs.json plugins/evals/scripts/redact.py plugins/evals/vendor/gitleaks/*
"""Tests for model_id.py and for the scripts that decide with it. Python 3.10+, standard library only."""

from __future__ import annotations

import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

SCRIPTS = Path(__file__).resolve().parent
CLEAN = SCRIPTS / "fixtures/run-validity/r2-clean-runs.json"
PAIRS = SCRIPTS / "fixtures/model-pairs.json"

_SPEC = importlib.util.spec_from_file_location("model_id", SCRIPTS / "model_id.py")
assert _SPEC is not None
assert _SPEC.loader is not None
MODEL_ID = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(MODEL_ID)

NEW, OLD = "claude-sonnet-5-6", "claude-sonnet-5-5"


def init(model: str) -> dict[str, object]:
    return {"type": "system", "subtype": "init", "model": model}


def reply(model: str, parent: str | None = None) -> dict[str, object]:
    return {
        "type": "assistant",
        "parent_tool_use_id": parent,
        "message": {"model": model},
    }


def result(model: str, judge: str, version: str = "2.1.357") -> dict[str, object]:
    return {
        "claudeVersion": version,
        "suite": {"modelOverride": model, "judgeModel": judge},
    }


class ModelIdTest(unittest.TestCase):
    def test_a_lead_that_switched_model_shows_both(self) -> None:
        self.assertEqual(MODEL_ID.lead_models([init(NEW), reply(OLD)]), [NEW, OLD])

    def test_subagents_and_synthetic_replies_are_left_out(self) -> None:
        trace = [init(NEW), reply("claude-haiku-5-5", "t1"), reply("<synthetic>")]
        self.assertEqual(MODEL_ID.lead_models(trace), [NEW])

    def test_a_date_or_long_context_mark_is_the_same_model(self) -> None:
        trace = [init(f"{NEW}[1m]"), reply(NEW), reply(f"{NEW}-20261221")]
        self.assertEqual(MODEL_ID.lead_models(trace), [f"{NEW}-20261221"])
        dated = result(f"{NEW}-20261221", NEW)
        self.assertIsNone(MODEL_ID.other_models(result(NEW, NEW), dated))

    def test_the_shared_pairs_get_their_expected_answer(self) -> None:
        for first, second, same in json.loads(PAIRS.read_text(encoding="utf-8")):
            with self.subTest(first=first, second=second):
                self.assertIs(MODEL_ID.same_model(first, second), same)
                self.assertIs(MODEL_ID.same_model(second, first), same)

    def test_two_release_dates_are_two_models(self) -> None:
        early, late = f"{NEW}-20261001", f"{NEW}-20261215"
        for trace in ([NEW, early, late], [early, NEW, late], [early, late, NEW]):
            with self.subTest(trace=trace):
                found = MODEL_ID.lead_models([init(trace[0]), *map(reply, trace[1:])])
                self.assertEqual(found, [early, late])
        self.assertIn(
            f"different models ({early}; {late})",
            MODEL_ID.other_models(result(early, NEW), result(late, NEW)) or "",
        )

    def test_another_reader_model_does_not_compare(self) -> None:
        def read_by(reader: str, version: str = "2.1.357") -> dict[str, object]:
            return result(f"{NEW} read by {reader}", NEW, version)

        first = read_by("gpt-5.5-codex")
        self.assertIsNone(
            MODEL_ID.other_models(first, read_by("gpt-5.5-codex", "2.1.353"))
        )
        for other in (read_by("gpt-5.6-codex"), result(NEW, NEW)):
            self.assertIn("different models", MODEL_ID.other_models(first, other) or "")

    def test_another_model_or_judge_does_not_compare(self) -> None:
        self.assertIsNone(MODEL_ID.other_models(result(NEW, NEW), result(NEW, NEW)))
        for other in (result(OLD, NEW), result(NEW, OLD), {}):
            self.assertIsNotNone(MODEL_ID.other_models(result(NEW, NEW), other))

    def test_a_family_name_is_one_model_only_within_one_version(self) -> None:
        first = result("sonnet", "sonnet")
        self.assertIsNone(MODEL_ID.other_models(first, result("sonnet", "sonnet")))
        other = result("sonnet", "sonnet", "2.1.353")
        self.assertIsNotNone(MODEL_ID.other_models(first, other))
        exact = result(NEW, NEW, "2.1.353")
        self.assertIsNone(MODEL_ID.other_models(result(NEW, NEW), exact))

    def test_a_result_that_does_not_tell_its_models_does_not_compare(self) -> None:
        version = {"claudeVersion": "2.1.357"}
        no_model = {**version, "suite": {"judgeModel": NEW}}
        no_judge = {**version, "suite": {"modelOverride": NEW, "judgeModel": None}}
        no_version = {"suite": {"modelOverride": "sonnet", "judgeModel": "sonnet"}}
        for untold, role in (
            (version, "model"),
            (no_model, "model"),
            (no_judge, "judge"),
            (no_version, "model"),
        ):
            with self.subTest(untold=untold):
                reason = f"a result does not say which {role} it ran on"
                for pair in ((untold, untold), (untold, result(NEW, NEW))):
                    self.assertIn(reason, MODEL_ID.other_models(*pair) or "")

    def test_only_another_version_gets_a_note(self) -> None:
        self.assertEqual(MODEL_ID.version_note(result(NEW, NEW), result(NEW, NEW)), [])
        older = result(NEW, NEW, "2.1.353")
        self.assertIn(
            "(2.1.353; 2.1.357)", MODEL_ID.version_note(result(NEW, NEW), older)[0]
        )
        self.assertIn("not recorded", MODEL_ID.version_note(older, {})[0])


FAKE_CLAUDE = f"""#!{sys.executable}
import json, sys
models = {{"sonnet": "{NEW}", "best": "claude-opus-5-6", "default": "{NEW}", "typo": "typo"}}
if sys.argv[-1] in models:
    print("not JSON")
    print(json.dumps({{"type": "system", "subtype": "init", "model": models[sys.argv[-1]]}}))
"""


class CommandTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.bin = Path(tmp.name)

    def run_command(self, *args: str) -> tuple[int, str, str]:
        done = subprocess.run(  # noqa: S603 -- a script of this repository
            [sys.executable, str(SCRIPTS / "model_id.py"), *args],
            env={"PATH": str(self.bin)},
            capture_output=True,
            text=True,
            check=False,
        )
        return done.returncode, done.stdout, done.stderr

    def test_a_full_id_is_printed_as_it_is_and_needs_no_claude(self) -> None:
        for name in (OLD, f"{OLD}-20260928", "claude-3-5-haiku-20241022"):
            self.assertEqual(self.run_command(name), (0, f"{name}\n", ""))

    def test_a_name_that_can_move_or_is_cut_off_is_no_full_id(self) -> None:
        for name in (
            *("claude-3-5-sonnet-latest", "claude-3-5-sonnet-latest[1m]"),
            *(f"{NEW}-", f"{NEW}.", f"{NEW}-[1m]"),
        ):
            with self.subTest(name=name):
                self.assertFalse(MODEL_ID.is_full(name))
                code, out, err = self.run_command(name)
                self.assertEqual((code, out), (1, ""))
                self.assertIn("is not a full model ID or a family name", err)

    def test_a_missing_claude_is_named(self) -> None:
        code, out, err = self.run_command("sonnet")
        self.assertEqual((code, out), (1, ""))
        self.assertIn("claude is not installed", err)

    def test_only_a_family_name_is_looked_up(self) -> None:
        fake = self.bin / "claude"
        fake.write_text(FAKE_CLAUDE, encoding="utf-8")
        fake.chmod(0o755)
        self.assertEqual(self.run_command("sonnet"), (0, f"{NEW}\n", ""))
        for name in ("best", "default", "typo", "", "-p", "opus;id", "sonnet\nx=1"):
            with self.subTest(name=name):
                code, out, err = self.run_command(name)
                self.assertEqual((code, out), (1, ""))
                self.assertIn("is not a full model ID or a family name", err)
        self.assertIn("claude named no model", self.run_command("opus")[2])
        self.assertEqual(self.run_command()[0], 2)


def scored(model: str, judge: str, version: str = "2.1.357") -> dict[str, Any]:
    """Three cases below the ceiling, which every score rule of the scripts lets pass."""

    def runs(score: float) -> list[dict[str, Any]]:
        return [{"score": score, "error": None, "skippedPaidGraders": False}] * 3

    arms = {"with": runs(0.5), "without": runs(0.2)}
    cases = [{"name": name, "arms": arms} for name in "abc"]
    return {**result(model, judge, version), "cases": cases}


class ScriptsTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)

    def write(self, name: str, text: str) -> str:
        path = self.dir / name
        path.write_text(text, encoding="utf-8")
        return str(path)

    def run_script(self, name: str, *args: str) -> tuple[int, str]:
        done = subprocess.run(  # noqa: S603 -- a script of this repository
            [sys.executable, str(SCRIPTS / name), *args],
            capture_output=True,
            text=True,
            check=False,
        )
        return done.returncode, done.stdout + done.stderr

    def compared(self, other: dict[str, Any]) -> tuple[str, tuple[int, str]]:
        """What noise-report and win-test say of one result against another."""
        first = self.write("a.json", json.dumps(scored(NEW, NEW)))
        second = self.write("b.json", json.dumps(other))
        _, report = self.run_script("noise-report.py", first, "--baseline", second)
        return report, self.run_script("win-test.py", "--a", first, "--a2", second)

    def test_results_on_another_model_or_judge_are_not_compared(self) -> None:
        for role, other in (("model", (OLD, NEW)), ("judge", (NEW, OLD))):
            with self.subTest(role=role):
                report, (code, win) = self.compared(scored(*other))
                reason = f"the results ran on different {role}s ({NEW}; {OLD})"
                self.assertIn(f"compare verdict: not comparable: {reason}", report)
                self.assertNotIn("with-arm change", report)
                self.assertEqual(
                    (code, win), (1, f"gate: models: passes a and a2: {reason}\n")
                )

    def test_a_result_without_names_is_not_compared(self) -> None:
        unnamed = scored(NEW, NEW)
        del unnamed["suite"]
        report, (code, win) = self.compared(unnamed)
        reason = "a result does not say which model it ran on"
        self.assertIn(f"compare verdict: not comparable: {reason}", report)
        self.assertEqual(code, 1)
        self.assertIn(f"gate: models: passes a and a2: {reason}", win)

    def test_only_another_version_compares_with_a_note(self) -> None:
        note = "note: the Claude Code version differs (2.1.353; 2.1.357)"
        report, (code, win) = self.compared(scored(NEW, NEW, "2.1.353"))
        self.assertIn(note, report)
        self.assertIn("compare verdict: non-inferior", report)
        self.assertIn(note, win)
        self.assertEqual(code, 0, win)
        same, (_, same_win) = self.compared(scored(NEW, NEW))
        self.assertNotIn("note:", same + same_win)

    def models_check(self, trace: list[dict[str, Any]], asked: str = "") -> str:
        """run-validity's line on a clean result whose first run has this trace."""
        data: dict[str, Any] = json.loads(CLEAN.read_text(encoding="utf-8"))
        runs = [run for c in data["cases"] for arm in c["arms"].values() for run in arm]
        for run in runs:
            run["tracePath"] = str(CLEAN.parent / run["tracePath"])
        lines = "".join(json.dumps(line) + "\n" for line in trace)
        runs[0]["tracePath"] = self.write("trace.jsonl", lines)
        if asked:
            data["suite"]["modelOverride"] = asked
        path = self.write("result.json", json.dumps(data))
        _, output = self.run_script("run-validity.py", path, "--runs", "1")
        return next(x for x in output.splitlines() if x.startswith("check models:"))

    def test_a_second_model_in_the_lead_session_is_invalid(self) -> None:
        ran = "claude-opus-5-5"
        failed = "check models: FAIL (runs used 2 different models"
        self.assertIn(failed, self.models_check([init(ran), reply(OLD)]))
        subagent = self.models_check([init(ran), reply(OLD, "toolu_1")])
        self.assertIn(f"(model {ran} in 6 of 6 traces", subagent)

    def test_the_model_asked_for_is_the_one_that_answered(self) -> None:
        ran = "claude-opus-5-5"
        self.assertIn("FAIL", self.models_check([init(ran)], asked=NEW))
        for asked in (ran, "opus"):
            line = self.models_check([init(ran)], asked=asked)
            self.assertIn(f"(model {ran} in 6 of 6 traces", line)

    def test_a_date_joins_the_undated_name_but_not_another_date(self) -> None:
        early, late = "claude-opus-5-5-20261001", "claude-opus-5-5-20261215"
        line = self.models_check([init(early)])
        self.assertIn(f"(model {early} in 6 of 6 traces", line)
        self.assertIn("FAIL", self.models_check([init(early)], asked=late))


if __name__ == "__main__":
    unittest.main()
