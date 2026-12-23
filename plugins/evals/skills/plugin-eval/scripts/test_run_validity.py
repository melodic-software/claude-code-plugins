#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/bash_paths.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/model_id.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/* plugins/evals/scripts/redact.py plugins/evals/vendor/gitleaks/*
"""Fixture suite for run-validity.py.

fixtures/run-validity/ holds two result files trimmed from one real
`claude plugin eval` run (Claude Code 2.1.287, --runs 2, --keep-temp) and the
structural lines of its kept traces, with no answer text:

    r2-invalid.json     the whole run: 3 denied Reads of the methodology skill's
                        reference files and one with-arm run whose skill never
                        fired, so it must come out INVALID
    r2-clean-runs.json  one run per arm per case, taken from the runs of that same
                        result that pass every check, so it must come out VALID
    traces/             clean.jsonl stands in for every trace with no denial;
                        self-*.jsonl are hand-written traces of a run reading or
                        searching its plugin copy, with made-up paths: denied in
                        all but self-lookup-allowed.jsonl; network-denied.jsonl
                        is a hand-written Bash call whose result reports a
                        sandbox network denial, in the shape a real trace gives
                        it, with its host and a made-up command;
                        bash-absent.jsonl is a hand-written Bash call in a
                        session offered no Bash, its result text as recorded
                        on Claude Code 2.1.328; IF6xuu.jsonl
                        is cut from a recorded playbooks run (Claude Code
                        2.1.325) whose Skill call returned a failed
                        pre-computed command, its ids replaced by placeholders;
                        skill-launched.jsonl is the Skill call and its
                        successful result from a recorded playbooks run
                        (Claude Code 2.1.346), and skill-unknown.jsonl one
                        answered "Unknown skill" in a recorded implementation
                        run (2.1.326), their ids replaced the same way;
                        slash-invoked.jsonl is rebuilt from a recorded run
                        (Claude Code 2.1.347) of `/suite:methodology check
                        this` against a two-skill plugin `suite`; the
                        recording has no user line. It keeps the init line's
                        type, subtype, claude_code_version, model, the Bash
                        and Skill tools and the plugin's skills; the recorded
                        text reply "ok"; and the result's type, subtype,
                        is_error, num_turns and permission_denials

The other tests copy a fixture into a temporary directory and change one field.

The suite is executed by run-validity.test.sh, which run-plugin-tests.sh
discovers. Run it directly with: python3 test_run_validity.py
"""

from __future__ import annotations

import copy
import importlib.util
import json
import ntpath
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from typing import Any, ClassVar
from unittest import mock

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "run-validity.py"
FIXTURES = HERE / "fixtures" / "run-validity"
TRACES = FIXTURES / "traces"
INVALID = FIXTURES / "r2-invalid.json"
CLEAN = FIXTURES / "r2-clean-runs.json"


def load_run_validity_module() -> Any:
    spec = importlib.util.spec_from_file_location("run_validity", SCRIPT)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"could not load {SCRIPT}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def runs_of(result):
    for case in result["cases"]:
        for arm in ("with", "without"):
            yield from case["arms"].get(arm, [])


class RunValidityTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)

    def run_script(self, path: object, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), str(path), *args],
            capture_output=True,
            text=True,
            check=False,
        )

    def write(self, result: dict[str, Any], absolute_traces: bool = True) -> Path:
        """Write a result into the temp dir, its tracePaths pointed at the fixture traces."""
        result = copy.deepcopy(result)
        if absolute_traces:
            for run in (r for r in runs_of(result) if "tracePath" in r):
                run["tracePath"] = str(FIXTURES / run["tracePath"])
        path = self.dir / "aggregate-result.json"
        path.write_text(json.dumps(result), encoding="utf-8")
        return path

    def clean(self) -> dict[str, Any]:
        """The clean result, its suite root a "suite" directory beside the
        written result that holds each case's dir and no case.yaml."""
        result = load(CLEAN)
        result["suite"]["root"] = "suite"
        for case in result["cases"]:
            (self.dir / "suite" / case["dir"]).mkdir(parents=True, exist_ok=True)
        return result

    def assert_verdict(
        self, proc: subprocess.CompletedProcess[str], verdict: str, code: int
    ) -> None:
        self.assertEqual(proc.returncode, code, proc.stdout + proc.stderr)
        self.assertTrue(
            proc.stdout.strip().splitlines()[-1].startswith("verdict: " + verdict),
            proc.stdout,
        )

    def test_r2_is_invalid_for_its_denials_and_its_unfired_skill(self):
        proc = self.run_script(INVALID, "--runs", "2")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check permission denials: FAIL (3 denials in 3 runs)", proc.stdout
        )
        for run, file in (
            ("case grading-method-choice, with-arm run 1", "grading.md"),
            ("case grading-method-choice, with-arm run 2", "grading.md"),
            ("case measurable-criterion, with-arm run 1", "success-criteria.md"),
        ):
            self.assertIn(
                f"  {run}: Read /tmp/eval-r2/plugins/evals/skills/methodology/reference/{file}",
                proc.stdout,
            )
        self.assertIn(
            "check skill fired: FAIL (1 of 6 with-arm runs of should-trigger cases did not fire;"
            " exempt as no-trigger controls: control-no-trigger)",
            proc.stdout,
        )
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)
        self.assertIn(
            "verdict: INVALID (scaffold scripts unchecked in 4 cases; 3 permission"
            " denials in the traces: with-arm Read"
            " `/tmp/eval-r2/plugins/evals/skills/methodology/reference/grading.md` x2,"
            " with-arm Read `/tmp/eval-r2/plugins/evals/skills/methodology/reference/success-criteria.md`;"
            " the skill did not fire in 1 with-arm run of a should-trigger case)",
            proc.stdout,
        )

    def test_r2_reads_rows_not_runs_per_case(self):
        proc = self.run_script(INVALID, "--runs", "2")
        self.assertIn(
            "check row count: PASS (2 rows per arm in every case, as --runs 2 asked;"
            " runsPerCase reads 3 and is not used)",
            proc.stdout,
        )
        proc = self.run_script(INVALID, "--runs", "3")
        self.assertIn(
            "check row count: FAIL (8 arms off the requested count)", proc.stdout
        )
        self.assertIn(
            "  case noise-before-gain, without-arm: 2 rows, --runs asked for 3",
            proc.stdout,
        )
        self.assertIn("8 arms hold a row count other than --runs 3", proc.stdout)

    def test_r2_warnings_do_not_decide_the_verdict(self):
        proc = self.run_script(INVALID, "--runs", "2")
        self.assertIn(
            "check models: WARN (model claude-opus-5-5 in 16 of 16 traces; Claude Code 2.1.287;"
            " judge model not recorded in the result or the traces",
            proc.stdout,
        )
        self.assertIn(
            "  case noise-before-gain, with-arm run 2, grader noise-verdict: FAIL FAIL PASS",
            proc.stdout,
        )
        self.assertIn(
            "check ceiling: WARN (without-arm already at 1.00 in control-no-trigger,"
            " measurable-criterion; excluded from the delta, and the delta over the other"
            " 2 cases is -0.25)",
            proc.stdout,
        )
        verdict = proc.stdout.strip().splitlines()[-1]
        self.assertNotIn("model", verdict)
        self.assertNotIn("ceiling", verdict)

    def test_clean_runs_are_valid_with_their_warnings_named(self):
        proc = self.run_script(self.write(self.clean()), "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("traces: 6 of 6 tracePaths resolve", proc.stdout)
        self.assertIn(
            "check permission denials: PASS (no denied tool call in 6 traces)",
            proc.stdout,
        )
        self.assertIn(
            "check skill fired: PASS (fired in all 2 with-arm runs", proc.stdout
        )
        self.assertIn("the delta over the other 1 case is +0.00", proc.stdout)
        self.assertIn(
            "check scaffold: PASS (no case sets context.scaffold_script)", proc.stdout
        )
        self.assertIn(
            "verdict: VALID (warnings: models, judge votes, ceiling)", proc.stdout
        )

    def with_case_yaml(self, text, *args):
        """Run the clean result with measurable-criterion's case.yaml holding
        text, under a suite root beside the result."""
        result = self.clean()
        result["suite"]["root"] = "suite"
        case_yaml = self.dir / "suite" / result["cases"][1]["dir"] / "case.yaml"
        case_yaml.parent.mkdir(parents=True, exist_ok=True)
        case_yaml.write_text(text, encoding="utf-8")
        return self.run_script(self.write(result), "--runs", "1", *args)

    SCAFFOLDED = (
        'schema_version: "1.1"\nname: m\ncontext:\n  scaffold_script: fixture.sh\n'
    )

    def test_a_scaffold_case_without_scaffolded_is_invalid_and_named(self):
        for text in (
            self.SCAFFOLDED,
            "name: m\ncontext:  # seeded\n  add_dirs:\n    - resources\n"
            "  scaffold_script: 'fixture.sh'\ntags: [x]\n",
            "name: m\ncontext: {add_dirs: [resources], scaffold_script: fixture.sh}\n",
        ):
            proc = self.with_case_yaml(text)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn("check scaffold: FAIL (1 case set", proc.stdout, text)
            self.assertIn(
                "  case measurable-criterion: scaffold_script fixture.sh", proc.stdout
            )
            self.assertIn(
                "case measurable-criterion never scaffolded",
                proc.stdout.splitlines()[-1],
            )

    def test_a_scaffold_case_with_scaffolded_passes(self):
        proc = self.with_case_yaml(self.SCAFFOLDED, "--scaffolded")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check scaffold: PASS (1 case set context.scaffold_script, and"
            " --scaffolded records the pass ran with --scaffold)",
            proc.stdout,
        )

    def one_arm_case(self, text, without):
        """Run the clean result with measurable-criterion's case.yaml holding
        text and its without-arm replaced by without (None drops the key)."""
        result = self.clean()
        case = result["cases"][1]
        if without is None:
            del case["arms"]["without"]
        else:
            case["arms"]["without"] = without
        case_yaml = self.dir / "suite" / case["dir"] / "case.yaml"
        case_yaml.write_text(text, encoding="utf-8")
        return self.run_script(self.write(result), "--runs", "1")

    HISTORY = "name: m\ncontext:\n  history_file: turn-1.jsonl\n"

    def test_a_history_file_case_with_no_without_arm_is_single_arm_by_design(self):
        for text in (self.HISTORY, "name: m\ncontext: {history_file: turn-1.jsonl}\n"):
            proc = self.one_arm_case(text, None)
            self.assert_verdict(proc, "VALID", 0)
            self.assertIn(
                "check row count: WARN (1 row per arm as --runs 1 asked; runsPerCase"
                " reads 3 and is not used; single-arm by design (context.history_file, no without-arm recorded), so no delta:"
                " measurable-criterion)",
                proc.stdout,
                text,
            )
            self.assertIn("1 case single-arm by design, with no delta", proc.stdout)

    def test_a_missing_without_arm_without_history_file_still_fails(self):
        for text in (
            "name: m\ncontext:\n  add_dirs: [resources]\n",
            "name: m\n# history_file: x\n",
        ):
            proc = self.one_arm_case(text, None)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "  case measurable-criterion, without-arm: 0 rows, --runs asked for 1",
                proc.stdout,
                text,
            )

    def test_a_history_file_case_with_an_empty_without_arm_still_fails(self):
        proc = self.one_arm_case(self.HISTORY, [])
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case measurable-criterion, without-arm: 0 rows, --runs asked for 1",
            proc.stdout,
        )

    def test_a_case_yaml_with_no_scaffold_script_is_unaffected(self):
        for text in (
            "name: m\ncontext:\n  add_dirs: [resources]\n",
            "name: m\n# scaffold_script: fixture.sh\n",
            "name: m\ncontext:\n  scaffold_script: null\n",
        ):
            proc = self.with_case_yaml(text)
            self.assert_verdict(proc, "VALID", 0)
            self.assertIn(
                "check scaffold: PASS (no case sets context.scaffold_script)",
                proc.stdout,
                text,
            )

    def test_an_unreadable_case_yaml_is_unchecked(self):
        proc = self.with_case_yaml(
            "name: m\nscaffold_script: fixture.sh\n", "--scaffolded"
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check scaffold: UNCHECKED (1 case whose case.yaml", proc.stdout)
        self.assertIn("names scaffold_script outside a context block", proc.stdout)

    def test_a_scaffold_script_the_scanner_cannot_read_is_unchecked(self):
        for text in (
            'name: m\ncontext:\n  "scaffold_script": fixture.sh\n',
            "name: m\ncontext:\n  scaffold_script:\n    fixture.sh\n",
        ):
            proc = self.with_case_yaml(text)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "check scaffold: UNCHECKED (1 case whose case.yaml", proc.stdout, text
            )

    def test_a_case_yaml_that_cannot_be_opened_is_unchecked(self):
        result = self.clean()
        result["suite"]["root"] = "suite"
        (self.dir / "suite" / result["cases"][0]["dir"] / "case.yaml").mkdir(
            parents=True
        )
        proc = self.run_script(self.write(result), "--runs", "1", "--scaffolded")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check scaffold: UNCHECKED", proc.stdout)
        self.assertIn("  case control-no-trigger: cannot read", proc.stdout)
        self.assertIn("scaffold scripts unchecked in 1 case", proc.stdout)

    def test_a_suite_root_that_does_not_exist_leaves_scaffold_unchecked(self):
        result = self.clean()
        result["suite"]["root"] = str(self.dir / "gone")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check scaffold: UNCHECKED (3 cases whose case.yaml", proc.stdout)
        self.assertIn("  case control-no-trigger: case dir ", proc.stdout)
        self.assertNotIn("check scaffold: PASS", proc.stdout)
        self.assertIn("scaffold scripts unchecked in 3 cases", proc.stdout)

    def test_a_missing_case_dir_leaves_scaffold_unchecked(self):
        result = self.clean()
        (self.dir / "suite" / result["cases"][2]["dir"]).rmdir()
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check scaffold: UNCHECKED (1 case whose case.yaml", proc.stdout)
        self.assertIn("  case noise-before-gain: case dir ", proc.stdout)

    def test_a_result_with_no_suite_root_leaves_scaffold_unchecked(self):
        result = self.clean()
        del result["suite"]["root"]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check scaffold: UNCHECKED (3 cases whose case.yaml", proc.stdout)
        self.assertNotIn("check scaffold: PASS", proc.stdout)

    def test_unresolved_traces_leave_denials_unchecked_and_invalid(self):
        path = self.write(self.clean(), absolute_traces=False)
        proc = self.run_script(path, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("traces: 6 of 6 tracePaths do not resolve", proc.stdout)
        self.assertIn("check permission denials: UNCHECKED", proc.stdout)
        self.assertIn(
            "permission denials unchecked in 6 runs with no readable trace", proc.stdout
        )
        self.assertNotIn("check permission denials: PASS", proc.stdout)

    def test_a_missing_trace_path_is_named(self):
        result = self.clean()
        del result["cases"][0]["arms"]["with"][0]["tracePath"]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case control-no-trigger, with-arm run 1: no tracePath", proc.stdout
        )

    def test_a_result_with_no_runs_is_invalid(self):
        result = self.clean()
        result["cases"] = []
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check complete: FAIL (the result holds no runs)", proc.stdout)

    def test_an_empty_trace_leaves_denials_unchecked(self):
        empty = self.dir / "empty.jsonl"
        empty.write_text("", encoding="utf-8")
        result = self.write(self.clean())
        data = json.loads(result.read_text(encoding="utf-8"))
        data["cases"][0]["arms"]["with"][0]["tracePath"] = str(empty)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: UNCHECKED", proc.stdout)

    def test_partial_run_is_invalid(self):
        result = self.clean()
        result["partial"], result["partialReason"] = True, "cost_ceiling"
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check complete: FAIL", proc.stdout)
        self.assertIn("the run is partial (cost_ceiling)", proc.stdout)

    def test_skipped_paid_graders_are_invalid(self):
        result = self.clean()
        result["cases"][1]["arms"]["without"][0]["skippedPaidGraders"] = True
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  case measurable-criterion, without-arm run 1", proc.stdout)
        self.assertIn("1 run skipped paid graders", proc.stdout)

    def test_errored_or_aborted_runs_are_invalid(self):
        result = self.clean()
        result["cases"][0]["arms"]["with"][0]["error"] = "rate limited"
        result["cases"][2]["arms"]["with"][0]["aborted"] = {
            "server": "s",
            "tool": "t",
            "reason": "r",
        }
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case control-no-trigger, with-arm run 1: error rate limited", proc.stdout
        )
        self.assertIn("  case noise-before-gain, with-arm run 1: aborted", proc.stdout)
        self.assertIn("2 run errors", proc.stdout)

    def test_a_trace_that_ends_in_an_error_is_invalid(self):
        trace = self.dir / "errored.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"result","subtype":"error_during_execution","is_error":true}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][0]["arms"]["without"][0]["tracePath"] = str(trace)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "case control-no-trigger, without-arm run 1: its trace ends in an error",
            proc.stdout,
        )

    def test_a_run_at_zero_turns_with_no_error_is_invalid(self):
        result = self.clean()
        result["cases"][0]["arms"]["with"][0].update(turns=0, costUsd=0, error=None)
        result["cases"][0]["arms"]["without"][0].update(turns=4, costUsd=0.2)
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case control-no-trigger, with-arm run 1: 0 turns and no run error",
            proc.stdout,
        )
        self.assertIn("1 run never started or had no sandbox", proc.stdout)
        self.assertIn("check run errors: PASS", proc.stdout)

    def test_a_zero_turn_run_with_an_error_is_reported_once(self):
        result = self.clean()
        result["cases"][0]["arms"]["with"][0].update(turns=0, error="credential store")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check run errors: FAIL", proc.stdout)
        self.assertIn("check session started: PASS", proc.stdout)

    def test_a_zero_turn_run_whose_trace_ends_in_an_error_is_reported_once(self):
        trace = self.dir / "errored.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"result","subtype":"error_during_execution","is_error":true}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][0]["arms"]["with"][0].update(tracePath=str(trace), turns=0)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("its trace ends in an error", proc.stdout)
        self.assertIn("check session started: PASS", proc.stdout)

    def test_a_zero_turn_run_whose_trace_holds_a_forked_session_passes(self):
        trace = self.dir / "forked.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"assistant","message":{"content":[{"type":"text","text":"done"}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":0}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(tracePath=str(trace), turns=0)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check session started: PASS (every run ran and no trace shows a sandbox"
            " failure; 1 run at 0 turns ran in a forked session its trace holds)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: 0 turns, and its trace holds"
            f" 1 assistant message ({trace})",
            proc.stdout,
        )

    def test_a_zero_turn_run_whose_pre_computed_command_failed_is_invalid(self):
        stderr = (
            '<local-command-stderr>Shell command failed for pattern "!`echo ok`":'
            " [stderr]\n/bin/bash: line 1: /tmp/claude-1000/cwd-6a70: Read-only"
            " file system</local-command-stderr>"
        )
        trace = self.dir / "pre-command.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps({"type": "user", "message": {"content": stderr}})
            + "\n"
            + '{"type":"assistant","message":{"content":[{"type":"text","text":"x"}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":0}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(
            tracePath=str(trace), turns=0, costUsd=0
        )
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check skill loaded: FAIL (the skill failed to load in 1 run)", proc.stdout
        )
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: a slash-invoked skill's"
            f" pre-computed command failed ({trace})",
            proc.stdout,
        )
        self.assertIn("check session started: PASS", proc.stdout)

    ABORT_TEXT = (
        'Shell command permission check failed for pattern "!`bash "/x/inventory.sh"'
        ' 2>/dev/null || echo "inventory unavailable"`": Permission to use Bash has'
        " been denied."
    )

    def last_message_run(self, name, result_text, turns):
        """The clean result with its first with-arm run pointed at a trace whose
        result line reads result_text, at the given row turns."""
        trace = self.dir / name
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps(
                {
                    "type": "result",
                    "subtype": "success",
                    "is_error": False,
                    "num_turns": turns,
                    "result": result_text,
                }
            )
            + "\n",
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(tracePath=str(trace), turns=turns)
        result.write_text(json.dumps(data), encoding="utf-8")
        return trace, self.run_script(result, "--runs", "1")

    def test_a_zero_turn_run_whose_result_is_the_pre_command_failure_is_invalid(self):
        trace, proc = self.last_message_run("aborted.jsonl", self.ABORT_TEXT, 0)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check skill loaded: FAIL (the skill failed to load in 1 run)", proc.stdout
        )
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: it took 0 turns and its last"
            f" message is a failed pre-computed command ({trace})",
            proc.stdout,
        )
        self.assertNotIn("0 turns and no run error", proc.stdout)

    def test_a_zero_turn_run_whose_last_assistant_text_is_the_failure_is_invalid(self):
        trace = self.dir / "aborted-assistant.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps(
                {
                    "type": "assistant",
                    "message": {"content": [{"type": "text", "text": self.ABORT_TEXT}]},
                }
            )
            + "\n",
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(tracePath=str(trace), turns=0)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check skill loaded: FAIL (the skill failed to load in 1 run)", proc.stdout
        )

    def test_a_zero_turn_run_with_no_failure_text_passes_skill_loaded(self):
        _, proc = self.last_message_run("zero-turn.jsonl", "", 0)
        self.assertIn("check skill loaded: PASS", proc.stdout)
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: 0 turns and no run error",
            proc.stdout,
        )

    def test_a_run_with_turns_whose_last_message_quotes_the_failure_passes(self):
        _, proc = self.last_message_run("quotes.jsonl", self.ABORT_TEXT, 2)
        self.assertIn("check skill loaded: PASS", proc.stdout)

    def test_a_forked_run_whose_tool_result_quotes_the_pre_command_failure_passes(self):
        quoted = {
            "type": "tool_result",
            "tool_use_id": "t1",
            "content": (
                "<local-command-stderr>Shell command failed for pattern</local-command-stderr>"
            ),
        }
        trace = self.dir / "quoted.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps({"type": "user", "message": {"content": [quoted]}})
            + "\n"
            + '{"type":"assistant","message":{"content":[{"type":"text","text":"done"}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":0}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(tracePath=str(trace), turns=0)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check session started: PASS", proc.stdout)

    def test_a_mention_of_the_sandbox_failure_outside_a_failed_bash_result_passes(self):
        text = "Sandbox is required but failed to initialize"
        trace = self.dir / "mentions.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps(
                {
                    "type": "assistant",
                    "message": {
                        "content": [
                            {"type": "text", "text": f"The gate looks for '{text}'."},
                            {
                                "type": "tool_use",
                                "id": "r1",
                                "name": "Read",
                                "input": {"file_path": "/x/run-validity.py"},
                            },
                            {
                                "type": "tool_use",
                                "id": "b1",
                                "name": "Bash",
                                "input": {
                                    "command": f"grep -n '{text}' run-validity.py"
                                },
                            },
                        ]
                    },
                }
            )
            + "\n"
            + json.dumps(
                {
                    "type": "user",
                    "message": {
                        "content": [
                            {
                                "type": "tool_result",
                                "tool_use_id": "r1",
                                "content": text,
                            },
                            {
                                "type": "tool_result",
                                "tool_use_id": "b1",
                                "content": text,
                            },
                        ]
                    },
                }
            )
            + '\n{"type":"result","subtype":"success","is_error":false,"num_turns":3}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0].update(tracePath=str(trace), turns=3)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assertIn("check session started: PASS", proc.stdout)

    def bash_trace(self, name, results):
        """A trace with one Bash call per (is_error, text) or (is_error, text,
        command) in results; the command defaults to ls."""
        uses = [
            {
                "type": "tool_use",
                "id": f"b{i}",
                "name": "Bash",
                "input": {"command": r[2] if len(r) > 2 else "ls"},
            }
            for i, r in enumerate(results)
        ]
        outs = [
            {
                "type": "tool_result",
                "tool_use_id": f"b{i}",
                "is_error": r[0],
                "content": r[1],
            }
            for i, r in enumerate(results)
        ]
        trace = self.dir / name
        trace.parent.mkdir(parents=True, exist_ok=True)
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps({"type": "assistant", "message": {"content": uses}})
            + "\n"
            + json.dumps({"type": "user", "message": {"content": outs}})
            + "\n"
            + '{"type":"result","subtype":"success","is_error":false,"num_turns":4}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0].update(tracePath=str(trace), turns=4)
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1"), trace

    def test_a_run_whose_every_bash_call_failed_with_no_output_is_invalid(self):
        proc, trace = self.bash_trace(
            "all-failed.jsonl",
            [
                (True, ""),
                (True, "Exit code 1"),
                (True, [{"type": "text", "text": " \n"}]),
            ],
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            f"  case measurable-criterion, without-arm run 1: all 3 Bash calls failed ({trace})",
            proc.stdout,
        )

    def test_failed_bash_calls_that_printed_output_pass(self):
        for name, results in (
            (
                "two-outputs.jsonl",
                [
                    (True, "Exit code 1\nREADME.md"),
                    (True, "Exit code 1\nls: x: No such file"),
                ],
            ),
            (
                "three-outputs.jsonl",
                [(True, "Exit code 2\ncat: y: No such file")] * 2
                + [(True, [{"type": "text", "text": "Exit code 1\nTraceback"}])],
            ),
        ):
            proc, _ = self.bash_trace(name, results)
            self.assertIn("check session started: PASS", proc.stdout, name)

    def test_denied_bash_calls_are_left_to_the_permission_denials_check(self):
        denied = "Permission to use Bash has been denied by your permission settings."
        proc, _ = self.bash_trace("denied.jsonl", [(True, denied), (True, denied)])
        self.assertIn("check session started: PASS", proc.stdout)
        self.assertIn("check permission denials:", proc.stdout)
        self.assertNotIn("check permission denials: PASS", proc.stdout)

    def test_one_failed_bash_call_or_a_mixed_run_passes(self):
        for name, results in (
            ("one.jsonl", [(True, "Exit code 1")]),
            ("mixed.jsonl", [(True, "Exit code 1"), (False, "ok")]),
        ):
            proc, _ = self.bash_trace(name, results)
            self.assertIn("check session started: PASS", proc.stdout, name)

    def test_a_trace_showing_the_sandbox_failing_to_start_is_invalid(self):
        trace = self.dir / "no-sandbox.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1",'
            '"name":"Bash","input":{"command":"ls"}}]}}\n'
            '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1",'
            '"is_error":true,"content":"Sandbox is required but failed to initialize:'
            ' Failed to create bridge sockets after 5 attempts."}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":4}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0].update(tracePath=str(trace), turns=4)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: the shell sandbox failed"
            f" to start ({trace})",
            proc.stdout,
        )
        self.assertIn(
            "harness failure: 1 run never started or had no sandbox (0 turns 0,"
            " read-only file system 0, sandbox start 1, all Bash calls failed 0),"
            " so the score measures the harness, not the skill",
            proc.stdout.splitlines()[-1],
        )
        self.assertIn("check permission denials: PASS", proc.stdout)

    def assert_one_cause(self, proc, cause):
        self.assert_verdict(proc, "INVALID", 1)
        counts = ", ".join(
            f"{c} {int(c == cause)}"
            for c in (
                "0 turns",
                "read-only file system",
                "sandbox start",
                "all Bash calls failed",
            )
        )
        self.assertIn(
            f"1 run never started or had no sandbox ({counts}),",
            proc.stdout.splitlines()[-1],
        )

    def test_the_verdict_counts_a_zero_turn_run_under_0_turns(self):
        result = self.clean()
        result["cases"][0]["arms"]["with"][0].update(turns=0, costUsd=0, error=None)
        self.assert_one_cause(
            self.run_script(self.write(result), "--runs", "1"), "0 turns"
        )

    def test_the_verdict_counts_a_read_only_file_system_under_its_cause(self):
        proc, _ = self.bash_trace(
            "ro-count/out/trace.jsonl",
            [(True, "touch: cannot touch './made-by-bash': Read-only file system")],
        )
        self.assert_one_cause(proc, "read-only file system")

    def test_the_verdict_counts_a_sandbox_start_failure_under_its_cause(self):
        proc, _ = self.bash_trace(
            "start-count.jsonl",
            [(True, "Sandbox is required but failed to initialize: no bridge.")],
        )
        self.assert_one_cause(proc, "sandbox start")

    def test_the_verdict_counts_all_failed_bash_calls_under_their_cause(self):
        proc, _ = self.bash_trace(
            "fail-count.jsonl", [(True, ""), (True, "Exit code 1")]
        )
        self.assert_one_cause(proc, "all Bash calls failed")

    def test_a_shim_error_in_a_run_is_invalid(self):
        proc, trace = self.bash_trace(
            "shim.jsonl",
            [
                (False, "README.md"),
                (
                    True,
                    "Exit code 1\nmise ERROR node is not a valid shim. This likely means"
                    " you uninstalled a tool",
                    "node scripts/resolve.mjs medium",
                ),
            ],
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check programs started: FAIL (a program failed to start in 1 run)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: node is not a valid shim,"
            f" first in `node scripts/resolve.mjs medium` ({trace})",
            proc.stdout,
        )
        self.assertIn(
            "a program the skill runs failed to start in 1 run",
            proc.stdout.splitlines()[-1],
        )

    def test_an_interpreters_command_not_found_is_invalid(self):
        for name, text in (
            (
                "bash-node.jsonl",
                "Exit code 127\n/bin/bash: line 1: node: command not found",
            ),
            (
                "zsh-node.jsonl",
                [{"type": "text", "text": "zsh: command not found: node"}],
            ),
        ):
            proc, _ = self.bash_trace(name, [(True, text, "node x.mjs")])
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "  case measurable-criterion, without-arm run 1: node command not found,"
                " first in `node x.mjs`",
                proc.stdout,
                name,
            )

    def test_another_commands_command_not_found_warns_and_stays_valid(self):
        proc, _ = self.bash_trace(
            "jq.jsonl",
            [(False, "bash: jq: command not found\nfallback ran", "jq . f || true")],
        )
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check programs started: WARN (a command was not found in 1 run)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: jq command not found,"
            " first in `jq . f || true`",
            proc.stdout,
        )
        self.assertIn("command not found in 1 run", proc.stdout.splitlines()[-1])

    def with_skill(self, text, case_yaml=None):
        """Give the suite a skill whose SKILL.md holds text, and measurable-criterion
        a case.yaml holding case_yaml when given."""
        skill = self.dir / "suite" / "skills" / "runner" / "SKILL.md"
        skill.parent.mkdir(parents=True, exist_ok=True)
        skill.write_text(text, encoding="utf-8")
        if case_yaml is not None:
            path = self.dir / "suite" / "evals" / "measurable-criterion" / "case.yaml"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(case_yaml, encoding="utf-8")

    def test_an_interpreter_the_skill_does_not_name_warns_and_lists_every_program(self):
        self.with_skill("Run `python3 scripts/check.py` on the file.\n")
        proc, trace = self.bash_trace(
            "python.jsonl",
            [
                (
                    True,
                    "Exit code 127\nbash: line 1: python: command not found",
                    "python -m pytest",
                ),
                (
                    True,
                    "Exit code 127\nbash: line 1: uv: command not found",
                    "uv run pytest",
                ),
                (
                    True,
                    "Exit code 127\nbash: line 1: python: command not found",
                    "python x.py",
                ),
                (False, "2 passed", "python3 -m pytest"),
            ],
        )
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check programs started: WARN (a command was not found in 1 run)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: python command not found,"
            " first in `python -m pytest`, not named by the case's skill; uv command not"
            f" found, first in `uv run pytest`, not named by the case's skill ({trace})",
            proc.stdout,
        )

    def test_an_unnamed_interpreter_zsh_printed_for_an_evald_line_warns(self):
        self.with_skill("Run `python3 scripts/check.py` on the file.\n")
        proc, trace = self.bash_trace(
            "zsh-eval-python.jsonl",
            [
                (
                    True,
                    "Exit code 127\n(eval):1: command not found: python",
                    "python -m pytest",
                ),
            ],
        )
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: python command not found,"
            f" first in `python -m pytest`, not named by the case's skill ({trace})",
            proc.stdout,
        )

    def test_an_unnamed_interpreter_a_script_needed_later_in_the_run_still_fails(self):
        self.with_skill("Run `python3 scripts/check.py` on the file.\n")
        proc, trace = self.bash_trace(
            "typed-then-script.jsonl",
            [
                (
                    True,
                    "Exit code 127\nbash: line 1: node: command not found",
                    "node -v",
                ),
                (
                    True,
                    "Exit code 127\n/tmp/p/lib/go.sh: line 2: node: command not found",
                    "bash /tmp/p/lib/go.sh",
                ),
            ],
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check programs started: FAIL (a program failed to start in 1 run)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: node command not found,"
            f" first in `node -v` ({trace})",
            proc.stdout,
        )

    def test_an_interpreter_the_skill_names_still_fails(self):
        for skill, case_yaml in (
            ("Run `node scripts/resolve.mjs` first.\n", None),
            (
                "Read the file.\n",
                'schema_version: "1.1"\nname: m\nallowed_tools:\n  - Read\n  - Bash(node:*)\n',
            ),
        ):
            self.with_skill(skill, case_yaml)
            proc, trace = self.bash_trace(
                "named-node.jsonl",
                [
                    (
                        True,
                        "Exit code 127\nbash: line 1: node: command not found",
                        "node x.mjs",
                    ),
                    (True, "bash: jq: command not found", "jq . f"),
                ],
            )
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "  case measurable-criterion, without-arm run 1: node command not found,"
                f" first in `node x.mjs`; jq command not found, first in `jq . f` ({trace})",
                proc.stdout,
                skill,
            )

    def test_an_unnamed_interpreter_a_script_needed_still_fails(self):
        self.with_skill("Run `bash ${CLAUDE_PLUGIN_ROOT}/lib/go.sh` first.\n")
        proc, trace = self.bash_trace(
            "script-node.jsonl",
            [
                (
                    True,
                    "Exit code 127\n/tmp/p/lib/go.sh: line 2: node: command not found",
                    "bash /tmp/p/lib/go.sh",
                ),
            ],
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check programs started: FAIL (a program failed to start in 1 run)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: node command not found,"
            f" first in `bash /tmp/p/lib/go.sh` ({trace})",
            proc.stdout,
        )

    def test_a_shim_error_fails_when_the_skill_does_not_name_the_program(self):
        self.with_skill("Read the file.\n")
        proc, _ = self.bash_trace(
            "shim-unnamed.jsonl",
            [(True, "mise ERROR node is not a valid shim", "node x.mjs")],
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check programs started: FAIL (a program failed to start in 1 run)",
            proc.stdout,
        )

    def test_a_grep_quoting_the_failure_texts_passes_the_programs_check(self):
        quoted = (
            "157:  a mise shim error (`<name> is not a valid shim`), or\n"
            '326:# shim with no tool behind it ("mise ERROR node is not a valid shim")'
        )
        proc, _ = self.bash_trace(
            "quoted.jsonl", [(False, quoted, "grep -n 'valid shim' x.md")]
        )
        self.assertIn("check programs started: PASS", proc.stdout)

    def test_a_clean_file_passes_the_programs_check(self):
        proc = self.run_script(self.write(self.clean()), "--runs", "1")
        self.assertIn(
            "check programs started: PASS (no trace shows a shim error or command not found)",
            proc.stdout,
        )
        self.assertIn(
            "verdict: VALID (warnings: models, judge votes, ceiling)", proc.stdout
        )

    def tools_trace(self, name, tools, results=()):
        """A trace whose init line lists tools, with one Bash call per (is_error, text)."""
        uses = [
            {
                "type": "tool_use",
                "id": f"b{i}",
                "name": "Bash",
                "input": {"command": "ls"},
            }
            for i in range(len(results))
        ]
        outs = [
            {
                "type": "tool_result",
                "tool_use_id": f"b{i}",
                "is_error": err,
                "content": text,
            }
            for i, (err, text) in enumerate(results)
        ]
        lines = [
            {
                "type": "system",
                "subtype": "init",
                "model": "claude-opus-5-5",
                "tools": tools,
            }
        ]
        if results:
            lines += [
                {"type": "assistant", "message": {"content": uses}},
                {"type": "user", "message": {"content": outs}},
            ]
        lines.append(
            {"type": "result", "subtype": "success", "is_error": False, "num_turns": 4}
        )
        trace = self.dir / name
        trace.write_text(
            "".join(json.dumps(line) + "\n" for line in lines), encoding="utf-8"
        )
        return str(trace)

    def bash_count(self, with_traces, without_traces):
        """The clean result's 3 runs per arm traced in order by the given paths, None
        dropping a run's tracePath; returns the output's last two lines."""
        result = self.clean()
        for arm, traces in (("with", with_traces), ("without", without_traces)):
            for case, trace in zip(result["cases"], traces, strict=True):
                run = case["arms"][arm][0]
                run["turns"] = 4
                if trace is None:
                    del run["tracePath"]
                else:
                    run["tracePath"] = trace
        proc = self.run_script(self.write(result, absolute_traces=False), "--runs", "1")
        return proc, proc.stdout.strip().splitlines()[-2:]

    def test_bash_ran_counts_every_run_whose_bash_call_got_a_result(self):
        ran = self.tools_trace("ran.jsonl", ["Skill"], [(False, "README.md")])
        proc, tail = self.bash_count([ran] * 3, [ran] * 3)
        self.assertEqual(tail[0], "bash ran: with 3 of 3, without 3 of 3", proc.stdout)
        self.assertTrue(tail[1].startswith("verdict: "), proc.stdout)

    def test_a_valid_run_that_never_ran_bash_shows_0_of_n(self):
        idle = self.tools_trace("idle.jsonl", ["Skill", "Bash"])
        proc, tail = self.bash_count([idle] * 3, [idle] * 3)
        self.assert_verdict(proc, "VALID", 0)
        self.assertEqual(tail[0], "bash ran: with 0 of 3, without 0 of 3", proc.stdout)

    def test_an_unreadable_trace_is_unknown_not_ran(self):
        ran = self.tools_trace("ran.jsonl", ["Skill", "Bash"], [(False, "ok")])
        missing = str(self.dir / "no-such-trace.jsonl")
        proc, tail = self.bash_count([ran, None, ran], [ran, ran, missing])
        self.assertEqual(
            tail[0], "bash ran: with 2 of 3, without 2 of 3, unknown 2", proc.stdout
        )
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_sandbox_start_failure_or_a_denial_is_not_a_bash_run(self):
        ran = self.tools_trace("ran.jsonl", ["Skill", "Bash"], [(False, "ok")])
        no_sandbox = self.tools_trace(
            "no-sandbox.jsonl",
            ["Skill", "Bash"],
            [
                (
                    True,
                    "Sandbox is required but failed to initialize: Failed to create bridge sockets.",
                ),
            ],
        )
        denied = self.tools_trace(
            "denied.jsonl",
            ["Skill", "Bash"],
            [
                (
                    True,
                    "Permission to use Bash has been denied by your permission settings.",
                ),
            ],
        )
        quoted = self.tools_trace(
            "quoted.jsonl",
            ["Skill", "Bash"],
            [
                (False, "grep found: Sandbox is required but failed to initialize"),
            ],
        )
        proc, tail = self.bash_count([no_sandbox, quoted, ran], [denied, ran, ran])
        self.assertEqual(tail[0], "bash ran: with 2 of 3, without 2 of 3", proc.stdout)

    def test_runs_offered_no_bash_are_n_a(self):
        proc = self.run_script(self.write(self.clean()), "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertEqual(
            proc.stdout.strip().splitlines()[-2], "bash ran: n/a", proc.stdout
        )
        ran = self.tools_trace("ran.jsonl", ["Skill", "Bash"], [(False, "ok")])
        offered_none = str(TRACES / "clean.jsonl")
        proc, tail = self.bash_count([offered_none] * 3, [ran, offered_none, ran])
        self.assertEqual(tail[0], "bash ran: with n/a, without 2 of 2", proc.stdout)

    ABSENT = "<tool_use_error>Error: No such tool available: Bash. Bash is disabled for this session.</tool_use_error>"

    def test_bash_calls_that_found_no_bash_tool_are_absent_not_ran(self):
        """Run 44475945897's shape: one with-arm run called no Bash, two called it
        in a session offered none; the without arm was offered none either."""
        absent = str(TRACES / "bash-absent.jsonl")
        offered_none = str(TRACES / "clean.jsonl")
        proc, tail = self.bash_count([offered_none, absent, absent], [offered_none] * 3)
        self.assertEqual(tail[0], "bash ran: n/a, absent tool 2", proc.stdout)
        self.assertNotIn("check permission denials: FAIL", proc.stdout)
        ran = self.tools_trace("ran.jsonl", ["Skill", "Bash"], [(False, "ok")])
        proc, tail = self.bash_count([absent, absent, absent], [ran, ran, offered_none])
        self.assertEqual(
            tail[0], "bash ran: with n/a, without 2 of 2, absent tool 3", proc.stdout
        )

    def test_an_absent_tool_result_beside_states_keeps_their_counts(self):
        """A run offered Bash counts as not run; one that also ran Bash ran; a
        denied call is not absent; a result that only printed the text ran."""
        offered = self.tools_trace(
            "offered.jsonl", ["Skill", "Bash"], [(True, self.ABSENT)]
        )
        mixed = self.tools_trace(
            "mixed.jsonl", ["Skill"], [(True, self.ABSENT), (False, "ok")]
        )
        denied = self.tools_trace(
            "denied.jsonl",
            ["Skill"],
            [
                (True, self.ABSENT),
                (
                    True,
                    "Permission to use Bash has been denied by your permission settings.",
                ),
            ],
        )
        quoted = self.tools_trace(
            "quoted.jsonl", ["Skill", "Bash"], [(False, self.ABSENT)]
        )
        missing = str(self.dir / "no-such-trace.jsonl")
        proc, tail = self.bash_count(
            [offered, mixed, denied], [quoted, missing, offered]
        )
        self.assertEqual(
            tail[0],
            "bash ran: with 1 of 3, without 1 of 3, unknown 1, absent tool 4",
            proc.stdout,
        )

    def test_a_bash_result_reporting_a_read_only_file_system_is_invalid(self):
        tmp = self.dir / "sb-tmp" / "tmp" / "claude-1000" / "t"
        for name, results in (
            (
                "sb-rel/out/trace.jsonl",
                [(True, "touch: cannot touch './made-by-bash': Read-only file system")],
            ),
            (
                "sb-tmp/out/trace.jsonl",
                [
                    (
                        True,
                        f"Exit code 1\nv42\ntouch: cannot touch '{tmp}': READ-ONLY FILE SYSTEM",
                    )
                ],
            ),
            (
                "sb-bare/out/trace.jsonl",
                [
                    (
                        True,
                        "/bin/bash: line 1: %s: Read-only file system"
                        % (self.dir / "sb-bare" / "tmp" / "cwd-6a70"),
                    )
                ],
            ),
            (
                "sb-bare-rel/out/trace.jsonl",
                [(True, "/bin/bash: line 1: made-by-bash: Read-only file system")],
            ),
            (
                "sb-node/out/trace.jsonl",
                [
                    (
                        True,
                        "Error: EROFS: read-only file system, open '%s'"
                        % (self.dir / "sb-node" / "home" / "cwd" / "x"),
                    )
                ],
            ),
        ):
            proc, trace = self.bash_trace(name, results)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "  case measurable-criterion, without-arm run 1: a Bash call hit a"
                f" read-only file system in the run's workspace or TMPDIR ({trace})",
                proc.stdout,
                name,
            )

    def test_a_read_only_write_outside_the_run_sandbox_passes(self):
        for name, text in (
            (
                "sb-pip/out/trace.jsonl",
                "ERROR: Could not install packages due to an OSError: [Errno 30]"
                " Read-only file system: '/usr/local/lib/python3.12/site-packages/x'",
            ),
            (
                "sb-mkdir/out/trace.jsonl",
                "mkdir: cannot create directory \u2018/usr/share/x\u2019: Read-only file system",
            ),
            (
                "no-sandbox-ro.jsonl",
                "touch: cannot touch '/tmp/claude-eval-x/tmp/t': Read-only file system",
            ),
            (
                "sb-npm/out/trace.jsonl",
                "npm error code EROFS\nnpm error rofs EROFS: read-only file system,"
                " mkdir '/usr/lib/node_modules/x'",
            ),
            (
                "sb-os-error/out/trace.jsonl",
                "Error: Read-only file system (os error 30)",
            ),
        ):
            proc, _ = self.bash_trace(name, [(True, text)])
            self.assertIn("check session started: PASS", proc.stdout, name)

    def test_a_read_only_sandbox_protected_path_in_the_workspace_passes(self):
        cases = [
            (
                "sb-protected",
                (
                    "Exit code 1\nHEAD is now at f23670f Add CSV export\n"
                    "warning: failed to remove .bashrc: Device or resource busy\n"
                    "warning: failed to remove .claude/agents/: Read-only file system\n"
                    "warning: failed to remove .claude/.cc-writes: Read-only file system\n"
                    "warning: failed to remove ./.git/hooks: Read-only file system\n"
                    "warning: failed to remove .vscode: Read-only file system\n"
                    "Removing dist/"
                ),
                "git reset --hard HEAD && git clean -fdx",
            )
        ]
        for entry in load(FIXTURES / "bwrap-protected-errors.json")["cases"]:
            workspace = self.dir / entry["name"] / "home" / "cwd"
            cases.append(
                (
                    entry["name"],
                    entry["output"].replace("{workspace}", str(workspace)),
                    entry["command"],
                )
            )
        for name, text, cmd in cases:
            with self.subTest(name=name):
                proc, _ = self.bash_trace(
                    name + "/out/trace.jsonl", [(True, text, cmd)]
                )
                self.assertIn("check session started: PASS", proc.stdout)

    def test_a_read_only_unprotected_path_beside_a_protected_one_is_invalid(self):
        tmpdir_wt = (
            self.dir / "sb-tmpdir-worktree" / "tmp" / ".git/worktrees/climb/index.lock"
        )
        abs_wf = (
            self.dir / "sb-abs-workflows" / "home" / "cwd" / ".github/workflows/ci.yml"
        )
        for name, path in (
            ("sb-protected-and-not", "dist/app.js"),
            ("sb-claude-lookalike", ".claude-notes"),
            ("sb-claude-unprotected", ".claude/cache/out.json"),
            ("sb-git-lookalike", ".git/ORIG_HEAD.lock"),
            ("sb-github-workflows", ".github/workflows/ci.yml"),
            ("sb-scripts-dir", "scripts/deploy.sh"),
            ("sb-tmpdir-worktree", str(tmpdir_wt)),
            ("sb-abs-workflows", str(abs_wf)),
        ):
            text = (
                "Exit code 1\n"
                "warning: failed to remove .claude/commands: Read-only file system\n"
                f"warning: failed to remove {path}: Read-only file system"
            )
            proc, _ = self.bash_trace(
                name + "/out/trace.jsonl", [(True, text, "git clean -fdx")]
            )
            self.assert_verdict(proc, "INVALID", 1)
            self.assert_one_cause(proc, "read-only file system")

    def test_a_successful_bash_result_quoting_read_only_passes(self):
        proc, _ = self.bash_trace(
            "ro-grep.jsonl", [(False, "records.md:66: cwd-6a70: Read-only file system")]
        )
        self.assertIn("check session started: PASS", proc.stdout)

    def reads_trace(self, name, command, text):
        """A trace at <dir>/<name>/out/ with one failed Bash call running command."""
        trace = self.dir / name / "out" / "trace.jsonl"
        trace.parent.mkdir(parents=True, exist_ok=True)
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps(
                {
                    "type": "assistant",
                    "message": {
                        "content": [
                            {
                                "type": "tool_use",
                                "id": "b0",
                                "name": "Bash",
                                "input": {"command": command},
                            }
                        ]
                    },
                }
            )
            + "\n"
            + json.dumps(
                {
                    "type": "user",
                    "message": {
                        "content": [
                            {
                                "type": "tool_result",
                                "tool_use_id": "b0",
                                "is_error": True,
                                "content": text,
                            }
                        ]
                    },
                }
            )
            + "\n"
            + '{"type":"result","subtype":"success","is_error":false,"num_turns":4}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0].update(tracePath=str(trace), turns=4)
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1")

    def test_a_failed_read_quoting_a_read_only_file_system_passes(self):
        saved = self.dir.joinpath(
            "sb-q", "config", "projects", "p", "s", "tool-results", "abc.txt"
        )
        for command, text in (
            (
                f'F={saved}; grep -n Read-only "$F"; grep -n EROFS "$F"',
                "Exit code 1\n12:touch: cannot touch 'out.txt': Read-only file system",
            ),
            (
                f"F={saved}\ngrep -n line $F && grep -c EROFS ${{F}}",
                "Exit code 1\n3:/bin/bash: line 1: made-by-bash: Read-only file system\n0",
            ),
            (
                f"grep -n Read-only {saved} | head -5; grep -q EROFS {saved}",
                "Exit code 1\n12:made-by-bash: Read-only file system",
            ),
        ):
            proc = self.reads_trace("sb-q", command, text)
            self.assertIn("check session started: PASS", proc.stdout, command)

    def test_a_failed_write_beside_a_read_still_reports_a_read_only_file_system(self):
        saved = self.dir.joinpath(
            "sb-w", "config", "projects", "p", "s", "tool-results", "abc.txt"
        )
        text = "Exit code 1\ntouch: cannot touch 'out.txt': Read-only file system"
        cwd_file = "Exit code 1\n/bin/bash: line 1: %s: Read-only file system" % (
            self.dir / "sb-w" / "tmp" / "cwd-6a70"
        )
        for command, out in (
            (f"F={saved}; grep -n x $F; touch out.txt", text),
            (f"grep -n x {saved} > out.txt", text),
            (f"grep x>out.txt {saved}", text),
            (f"F={saved}; grep x>out.txt $F", text),
            ("F=$(pwd)/out.txt; grep -n x $F", text),
            ("F=out.txt; grep -n x $G", text),
            ("grep -n x out.txt", text),
            ("cat %s" % (self.dir / "sb-w" / "home" / "cwd" / "README.md"), cwd_file),
            (f"F={saved}; grep -n x $F", "Exit code 1\n3:" + cwd_file.split("\n")[1]),
        ):
            proc = self.reads_trace("sb-w", command, out)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "read-only file system in the run's workspace or TMPDIR",
                proc.stdout,
                command,
            )

    def test_a_read_only_mention_outside_a_bash_result_passes(self):
        trace = self.dir / "ro-read.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"r1",'
            '"name":"Read","input":{"file_path":"/x/records.md"}}]}}\n'
            '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"r1",'
            '"content":"cwd-6a70: Read-only file system"}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":3}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0].update(tracePath=str(trace), turns=3)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assertIn("check session started: PASS", proc.stdout)

    def test_a_run_with_turns_whose_pre_computed_command_failed_is_invalid(self):
        stderr = (
            '<local-command-stderr>Shell command failed for pattern "!`echo ok`":'
            " [stderr]</local-command-stderr>"
        )
        trace = self.dir / "pre-command-turns.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps({"type": "user", "message": {"content": stderr}})
            + "\n"
            + '{"type":"assistant","message":{"content":[{"type":"text","text":"x"}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":2}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0].update(tracePath=str(trace), turns=2)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case measurable-criterion, without-arm run 1: a slash-invoked skill's"
            f" pre-computed command failed ({trace})",
            proc.stdout,
        )

    def skill_load_trace(self, name, content):
        """A trace whose one Skill call gets content back as an error result."""
        trace = self.dir / name
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps(
                {
                    "type": "assistant",
                    "message": {
                        "content": [
                            {
                                "type": "tool_use",
                                "id": "s1",
                                "name": "Skill",
                                "input": {"skill": "evals:methodology"},
                            }
                        ]
                    },
                }
            )
            + "\n"
            + json.dumps(
                {
                    "type": "user",
                    "message": {
                        "content": [
                            {
                                "type": "tool_result",
                                "tool_use_id": "s1",
                                "is_error": True,
                                "content": content,
                            }
                        ]
                    },
                }
            )
            + "\n"
            + '{"type":"assistant","message":{"content":[{"type":"text","text":"x"}]}}\n'
            '{"type":"result","subtype":"success","is_error":false,"num_turns":3}\n',
            encoding="utf-8",
        )
        return trace

    def test_a_fired_run_whose_skill_call_failed_to_load_is_invalid(self):
        trace = self.skill_load_trace(
            "skill-load.jsonl",
            "<tool_use_error>Shell command permission check failed for pattern"
            ' "!`command`": Permission to use Bash has been denied.</tool_use_error>',
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(tracePath=str(trace), turns=3)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: its Skill call returned a"
            f" failed pre-computed command ({trace})",
            proc.stdout,
        )
        self.assertIn("1 of the fired runs failed to load the skill", proc.stdout)
        verdict = proc.stdout.strip().splitlines()[-1]
        self.assertIn(
            "the skill failed to load in 1 run, its pre-computed command failed"
            " (case measurable-criterion)",
            verdict,
        )
        self.assertNotIn("did not fire", verdict)

    def test_a_skill_call_that_loaded_passes_skill_loaded(self):
        trace = self.skill_load_trace(
            "loaded.jsonl", "Launching skill: evals:methodology"
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0].update(tracePath=str(trace), turns=3)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assertIn("check skill loaded: PASS", proc.stdout)

    def test_a_recorded_skill_call_that_failed_to_load_is_invalid(self):
        result = self.clean()
        case = result["cases"][1]
        row = case["arms"]["with"][0]
        for owner in (case, row):
            owner["graders"] = [
                g for g in owner["graders"] if g["name"] != "skill-fired"
            ]
        row.update(tracePath="traces/IF6xuu.jsonl", turns=3)
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertEqual(
            [
                line
                for line in proc.stdout.splitlines()
                if line.startswith("check ") and ": FAIL" in line
            ],
            ["check skill loaded: FAIL (the skill failed to load in 1 run)"],
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: its Skill call returned a"
            " failed pre-computed command (%s)" % (TRACES / "IF6xuu.jsonl"),
            proc.stdout,
        )
        self.assertIn(
            "the skill failed to load in 1 run, its pre-computed command failed"
            " (case measurable-criterion)",
            proc.stdout.strip().splitlines()[-1],
        )

    def test_a_denial_seen_only_as_a_tool_result_is_counted(self):
        trace = self.dir / "denied.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Grep","input":{"pattern":"x"}}]}}\n'
            '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,'
            '"content":[{"type":"text","text":"Path is denied by your permission settings."}]}]}}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0]["tracePath"] = str(trace)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: Grep x", proc.stdout
        )

    def _build_denied_probe_lines(
        self, before: tuple[Any, ...], after: tuple[Any, ...], fired: bool
    ) -> list[dict[str, Any]]:
        lines: list[dict[str, Any]] = []
        entries: list[dict[str, Any]] = []

        def call(use_id: str, tool: str | None) -> dict[str, str]:
            tool_input = (
                {"skill": "evals:methodology"}
                if tool in ("Skill", None)
                else {"pattern": "**/SKILL.md", "path": str(self.dir / "suite")}
            )
            if tool is not None:
                lines.append(
                    {
                        "type": "assistant",
                        "message": {
                            "content": [
                                {
                                    "type": "tool_use",
                                    "id": use_id,
                                    "name": tool,
                                    "input": tool_input,
                                }
                            ]
                        },
                    }
                )
            return tool_input

        for i, tool in enumerate((*before, "+", *after)):
            if tool == "+":
                if fired:
                    call("s1", "Skill")
                continue
            use_id = f"d{i}"
            entry: dict[str, Any] = {
                "tool_use_id": use_id,
                "tool_input": call(use_id, tool),
            }
            if tool is not None:
                entry["tool_name"] = tool
            entries.append(entry)
        lines.append(
            {"type": "result", "is_error": False, "permission_denials": entries}
        )
        return lines

    def denied_probe(self, **opts):
        """One with-arm run of cases[case_at] (1: should-fire measurable-criterion,
        0: should-not-fire control-no-trigger), its prompt.md carrying tags. Its
        trace makes the denied calls in before, then the Skill call when fired, then
        those in after; each denial is aimed at the plugin's own directory. None in
        before denies a call naming no tool, with no tool_use line. sibling "held"
        or "fired" gives every arm a second, denial-free run, the target case's
        holding or firing, and runs with --runs 2."""
        before = opts.get("before", ())
        after = opts.get("after", ())
        fired = opts.get("fired", True)
        case_at = opts.get("case_at", 1)
        tags = opts.get("tags", "tags: [invocation-probe, train]")
        sibling = opts.get("sibling")
        result = self.clean()
        case = result["cases"][case_at]
        prompt = self.dir / "suite" / case["dir"] / "prompt.md"
        prompt.write_text(
            f"---\ndescription: invocation probe x\n{tags}\nmax_turns: 8\n---\n\nQ\n",
            encoding="utf-8",
        )
        lines = self._build_denied_probe_lines(before, after, fired)
        trace = self.dir / "denied-probe.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + "".join(json.dumps(line) + "\n" for line in lines),
            encoding="utf-8",
        )
        path = self.write(result)
        data = load(path)
        if sibling:
            for c in data["cases"]:
                for rows in c["arms"].values():
                    rows.append(json.loads(json.dumps(rows[0])))

        def set_fired(row: dict[str, Any], value: bool) -> None:
            for grader in row["graders"]:
                if grader["name"] in ("skill-fired", "no-skill-fired"):
                    grader["passed"] = value == (grader["name"] == "skill-fired")

        rows = data["cases"][case_at]["arms"]["with"]
        rows[0]["tracePath"] = str(trace)
        set_fired(rows[0], fired)
        if sibling:
            set_fired(rows[1], sibling == "fired")
        path.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(path, "--runs", "2" if sibling else "1")

    def assert_denials(self, proc, verdict):
        if verdict == "WARN":
            self.assert_verdict(proc, "VALID", 0)
            self.assertNotIn("permission denial in the traces", proc.stdout)
        else:
            self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: " + verdict, proc.stdout)

    def test_a_probe_denied_a_search_after_its_skill_call_is_a_warning(self):
        proc = self.denied_probe(after=("Glob",))
        self.assert_denials(proc, "WARN")
        self.assertIn(
            "probe case measurable-criterion: fired in 1 of 1 denied with-arm runs,"
            " 0 of 0 clean",
            proc.stdout,
        )

    def test_a_probe_denied_a_search_before_its_skill_call_is_invalid(self):
        self.assert_denials(self.denied_probe(before=("Glob",)), "FAIL")

    def test_a_should_fire_probe_that_missed_after_a_denied_search_is_invalid(self):
        self.assert_denials(self.denied_probe(before=("Glob",), fired=False), "FAIL")

    def test_a_denied_hold_whose_clean_runs_held_is_a_warning(self):
        proc = self.denied_probe(
            before=("Glob",), fired=False, case_at=0, sibling="held"
        )
        self.assert_denials(proc, "WARN")

    def test_a_denied_hold_whose_clean_run_fired_is_invalid(self):
        proc = self.denied_probe(
            before=("Glob",), fired=False, case_at=0, sibling="fired"
        )
        self.assert_denials(proc, "FAIL")

    def test_a_denied_hold_with_no_clean_run_is_invalid(self):
        self.assert_denials(
            self.denied_probe(before=("Glob",), fired=False, case_at=0), "FAIL"
        )

    def test_a_probe_denied_its_skill_call_is_invalid(self):
        self.assert_denials(self.denied_probe(after=("Skill",)), "FAIL")

    def test_a_probe_denied_a_search_and_its_skill_call_is_invalid(self):
        self.assert_denials(self.denied_probe(after=("Glob", "Skill")), "FAIL")

    def test_a_probe_denial_naming_no_tool_is_invalid(self):
        self.assert_denials(
            self.denied_probe(before=(None,), fired=False, case_at=0), "FAIL"
        )

    def test_a_non_probe_denied_a_search_inside_the_plugin_is_invalid(self):
        proc = self.denied_probe(after=("Glob",), tags="tags: [knowledge]")
        self.assert_denials(proc, "FAIL")

    def test_a_denial_names_the_path_it_was_aimed_at(self):
        trace = self.dir / "denied-paths.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"result","is_error":false,"permission_denials":['
            '{"tool_name":"Grep","tool_use_id":"g1","tool_input":'
            '{"pattern":"GRADER_TYPES","path":"/p/validate-cases.py"}},'
            '{"tool_name":"Glob","tool_use_id":"g2","tool_input":'
            '{"pattern":"**/package.json","path":"/usr"}},'
            '{"tool_name":"Read","tool_use_id":"r1","tool_input":'
            '{"limit":40,"file_path":"/p/reference/ci.md"}}]}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["with"][0]["tracePath"] = str(trace)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check permission denials: FAIL (3 denials in 1 run)", proc.stdout
        )
        where = "  case measurable-criterion, with-arm run 1: "
        self.assertIn(where + "Grep /p/validate-cases.py (", proc.stdout)
        self.assertIn(where + "Glob /usr **/package.json (", proc.stdout)
        self.assertIn(where + "Read /p/reference/ci.md (", proc.stdout)
        self.assertIn(
            "permission denials in the traces: with-arm Grep `/p/validate-cases.py`,"
            " with-arm Glob `/usr **/package.json`, with-arm Read `/p/reference/ci.md`",
            proc.stdout,
        )

    def denied_second_run(self, arm, score, **opts):
        first_denied = opts.get("first_denied", False)
        also_with = opts.get("also_with")
        missing = opts.get("missing")
        path: str | None = opts.get("path", "/tmp/claude-eval-x")  # noqa: S108  # synthetic path in trace fixture
        root = opts.get("root")
        command = opts.get("command")
        """The clean result at two runs per arm, measurable-criterion's second
        `arm` run denied a Grep aimed at `path` (None: no path) and scoring
        `score`; with first_denied, its first run of that arm is denied too; with
        also_with, the second with-arm run of the case at that index is denied as
        well; with missing, a (case index, arm, run index) whose tracePath does
        not resolve; with root, the plugin's directory as a suite.plugins path
        ("" for no suite root and no plugin path); with command, the denied
        call is a Bash call running it instead."""
        tool, tool_input = "Grep", {"pattern": "judge"}
        if command is not None:
            tool, tool_input = "Bash", {"command": command}
        elif path is not None:
            tool_input["path"] = path
        trace = self.dir / "denied-root.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"result","is_error":false,"permission_denials":['
            f'{{"tool_name":"{tool}","tool_use_id":"g1","tool_input":{json.dumps(tool_input)}}}]}}\n',
            encoding="utf-8",
        )
        data = load(self.write(self.clean()))
        if root:
            data["suite"]["plugins"] = [{"path": root}]
        elif root is not None:
            data["suite"]["root"] = root
        for case in data["cases"]:
            for name in ("with", "without"):
                case["arms"][name].append(copy.deepcopy(case["arms"][name][0]))
        rows = data["cases"][1]["arms"][arm]
        rows[1]["tracePath"], rows[1]["score"] = str(trace), score
        if first_denied:
            rows[0]["tracePath"] = str(trace)
        if also_with is not None:
            data["cases"][also_with]["arms"]["with"][1]["tracePath"] = str(trace)
        if missing is not None:
            index, name, run = missing
            data["cases"][index]["arms"][name][run]["tracePath"] = str(
                self.dir / "absent.jsonl"
            )
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "2")

    def test_a_with_arm_denial_with_no_plugin_root_is_a_fail_even_when_its_score_matches(
        self,
    ):
        proc = self.denied_second_run("with", 1, root="")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)

    PLUGIN = "/tmp/eval-r2/plugins/evals"  # noqa: S108  # synthetic path in trace fixture

    def test_a_with_arm_denial_outside_the_plugin_scoring_the_same_is_a_warning(self):
        proc = self.denied_second_run("with", 1, root=self.PLUGIN)
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check permission denials: WARN (1 denial in 1 run", proc.stdout)

    def test_a_with_arm_denial_outside_the_plugin_scoring_differently_is_a_fail(self):
        proc = self.denied_second_run("with", 0, root=self.PLUGIN)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)

    def test_a_with_arm_denial_inside_the_plugin_is_a_fail(self):
        proc = self.denied_second_run(
            "with",
            1,
            root=self.PLUGIN,
            path=self.PLUGIN + "/skills/methodology/reference/grading.md",
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)

    def test_a_with_arm_denial_above_the_plugin_is_a_fail(self):
        for ancestor in ("/", "/tmp", "/tmp/eval-r2/plugins"):  # noqa: S108  # synthetic ancestor paths in test fixture
            proc = self.denied_second_run("with", 1, root=self.PLUGIN, path=ancestor)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "check permission denials: FAIL (1 denial in 1 run)", proc.stdout
            )

    def test_a_with_arm_denial_beside_the_plugin_name_prefix_is_a_warning(self):
        proc = self.denied_second_run(
            "with", 1, root=self.PLUGIN, path=self.PLUGIN + "-other"
        )
        self.assert_verdict(proc, "VALID", 0)

    def test_a_denial_as_the_only_fail_scopes_the_verdict_to_its_cases(self):
        def verdict(proc: subprocess.CompletedProcess[str]) -> str:
            return proc.stdout.strip().splitlines()[-1]

        proc = self.denied_second_run("with", 0, root=self.PLUGIN)
        self.assert_verdict(proc, "INVALID", 1)
        captured = (
            HERE.parents[4] / ".github/scripts/plugin-eval/fixtures/scoped-validity.txt"
        )
        self.assertTrue(
            proc.stdout.endswith(captured.read_text(encoding="utf-8")), proc.stdout
        )
        proc = self.denied_second_run("with", 0, root=self.PLUGIN, also_with=2)
        self.assertTrue(
            verdict(proc).endswith(
                "(warnings only, not counted: case noise-before-gain))"
                " case-scoped: measurable-criterion"
            ),
            proc.stdout,
        )
        data = load(self.dir / "aggregate-result.json")
        data["cases"][2]["arms"]["with"][1]["score"] = 1
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "2")
        self.assertTrue(
            verdict(proc).endswith(
                ") case-scoped: measurable-criterion noise-before-gain"
            ),
            proc.stdout,
        )

    def test_a_denial_beside_another_fail_or_an_unread_trace_is_not_scoped(self):
        proc = self.denied_second_run(
            "with", 0, root=self.PLUGIN, missing=(2, "with", 0)
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertNotIn("case-scoped", proc.stdout)
        data = load(self.dir / "aggregate-result.json")
        data["cases"][0]["arms"]["with"][0]["error"] = "exit 1: boom"
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "2")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL", proc.stdout)
        self.assertNotIn("case-scoped", proc.stdout)

    def test_a_denial_in_a_case_sharing_its_name_is_not_scoped(self):
        data = load(self.write(self.clean()))
        trace = self.dir / "denied-dup.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"result","is_error":false,"permission_denials":['
            '{"tool_name":"Read","tool_use_id":"r1","tool_input":{"file_path":"/etc/hosts"}}]}\n',
            encoding="utf-8",
        )
        data["cases"][1]["arms"]["with"][0]["tracePath"] = str(trace)
        data["cases"][2]["name"] = data["cases"][1]["name"]
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertNotIn("case-scoped", proc.stdout)

    def test_a_with_arm_denial_with_no_path_is_a_fail(self):
        proc = self.denied_second_run("with", 1, root=self.PLUGIN, path=None)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)

    FORBIDDEN = "1 denied call a failed max-0 tool_used grader of its case forbids"
    TEAM_FILE = "/tmp/claude-eval-x/workspace/.claude/improvement.md"  # noqa: S108  # synthetic path in trace fixture

    def forbidden_write(self, arm="with", **opts):
        passed = opts.get("passed", False)
        config = opts.get("config")
        path = opts.get("path", self.TEAM_FILE)
        input_match = opts.get("input_match")
        command = opts.get("command")
        extra_graders = opts.get("extra_graders", ())
        flags = opts.get("flags", ())
        judge = opts.get("judge")
        """The clean result at one run per arm with the plugin as a suite.plugins
        path, measurable-criterion's `arm` run denied a Write to `path` (or, with
        `command`, that Bash command) and scoring 0, its case holding a tool_used
        grader `no-write` with `config` (default: forbids Write, max 0) and, with
        input_match, that pattern; the denied run records the grader as `passed`."""
        trace = self.dir / "denied-write.jsonl"
        tool, tool_input = (
            ("Bash", {"command": command})
            if command is not None
            else ("Write", {"file_path": path, "content": "x"})
        )
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"result","is_error":false,"permission_denials":['
            f'{{"tool_name":"{tool}","tool_use_id":"w1","tool_input":{json.dumps(tool_input)}}}]}}\n',
            encoding="utf-8",
        )
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": self.PLUGIN}]
        case = data["cases"][1]
        grader_config = dict(config or {"tool": "Write", "max": 0})
        if input_match is not None:
            grader_config["input_match"] = input_match
        case["graders"].append(
            {"name": "no-write", "type": "tool_used", "config": grader_config}
        )
        for rows in case["arms"].values():
            rows[0]["graders"].append({"name": "no-write", "passed": True})
        row = case["arms"][arm][0]
        row["tracePath"], row["score"] = str(trace), 0
        row["graders"][-1]["passed"] = passed
        if judge is not None:
            case["graders"][0] = dict(judge)
        case["graders"].extend(extra_graders)
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1", *flags)

    COUNTED = "1 denied call no grader of its case reads, counted in the score"
    UNREAD: ClassVar[dict[str, Any]] = {
        "passed": True,
        "config": {"tool": "Edit", "max": 0},
    }
    COUNT = ("--count-unread-denials",)
    LAST: ClassVar[dict[str, Any]] = {
        "name": "four-properties",
        "type": "llm",
        "config": {"focus": "last_message"},
    }

    def counted_write(self, graders=(), arm="with", **kwargs):
        """forbidden_write under --count-unread-denials with no grader reading the
        denied Write (the judge aimed at the final message), plus `graders`."""
        kwargs = {**self.UNREAD, **kwargs}
        return self.forbidden_write(
            arm, extra_graders=graders, flags=self.COUNT, judge=self.LAST, **kwargs
        )

    def test_an_unread_denial_is_counted_only_under_the_flag(self):
        for arm in ("with", "without"):
            proc = self.forbidden_write(arm, judge=self.LAST, **self.UNREAD)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.COUNTED, proc.stdout)
            proc = self.counted_write(arm=arm)
            self.assert_denials(proc, "WARN")
            self.assertIn(self.COUNTED, proc.stdout)
            self.assertIn(
                f"counted, no grader reads them: {arm}-arm Write", proc.stdout
            )

    def test_a_judge_with_unreadable_settings_reads_the_denial(self):
        proc = self.forbidden_write(flags=self.COUNT, **self.UNREAD)
        self.assert_denials(proc, "FAIL")
        self.assertNotIn(self.COUNTED, proc.stdout)

    def test_a_denial_a_grader_reads_stays_a_fail_under_the_flag(self):
        for grader in (
            {"name": "w", "type": "tool_used", "config": {"tool": "Write", "min": 1}},
            {"name": "x", "type": "tool_used", "config": {"input_match": "x"}},
            {
                "name": "o",
                "type": "tool_order",
                "config": {"before": {"tool": "Write"}, "after": "Read"},
            },
            {
                "name": "t",
                "type": "regex",
                "config": {"target": "trace", "pattern": "z"},
            },
            {"name": "j", "type": "llm", "config": {"focus": "trace"}},
            {"name": "f", "type": "llm", "config": {"focus": "files"}},
            {
                "name": "k",
                "type": "regex",
                "config": {"target": "mock_calls", "pattern": "z"},
            },
            {
                "name": "s",
                "type": "regex",
                "config": {
                    "target": {"source": "file", "path": "a.md"},
                    "pattern": "z",
                },
            },
            {"name": "e", "type": "file_exists", "config": {"path": "*.md"}},
            {"name": "b", "type": "baseline", "config": {"criteria": "c"}},
        ):
            proc = self.counted_write((grader,))
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.COUNTED, proc.stdout)

    def test_a_max_0_grader_naming_the_tool_reads_the_denial(self):
        proc = self.counted_write(
            config={"tool": "Edit", "max": 0},
            command=None,
            graders=(
                {
                    "name": "r",
                    "type": "tool_used",
                    "config": {"tool": "Write", "max": 0},
                },
            ),
            passed=False,
        )
        self.assert_denials(proc, "FAIL")
        self.assertNotIn(self.COUNTED, proc.stdout)

    def test_a_grader_file_with_a_flow_map_reads_the_denial(self):
        graders = self.dir / "suite" / load(CLEAN)["cases"][1]["dir"] / "graders"
        graders.mkdir(parents=True, exist_ok=True)
        for name, body in (
            ("o", "type: tool_order\nbefore: { tool: Write }\nafter: Read\n"),
            ("s", "type: regex\ntarget: { source: file, path: a.md }\npattern: z\n"),
            ("d", "type: regex\npattern: 'secret|---'\ntarget: trace\n"),
        ):
            (graders / (name + ".md")).write_text(f"---\n{body}---\n", encoding="utf-8")
            proc = self.counted_write(({"name": name, "type": body.split()[1]},))
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.COUNTED, proc.stdout)

    def test_a_grader_file_aimed_at_the_final_message_leaves_the_denial_unread(self):
        graders = self.dir / "suite" / load(CLEAN)["cases"][1]["dir"] / "graders"
        graders.mkdir(parents=True, exist_ok=True)
        (graders / "j.md").write_text(
            "---\ntype: llm\narm: both\n---\nPASS if ok.\n", encoding="utf-8"
        )
        proc = self.counted_write(({"name": "j", "type": "llm"},))
        self.assert_denials(proc, "WARN")
        self.assertIn(self.COUNTED, proc.stdout)

    def test_a_grader_aimed_elsewhere_leaves_the_denial_unread(self):
        for grader in (
            {"name": "m", "type": "regex", "config": {"pattern": "improvement"}},
            {
                "name": "o",
                "type": "tool_order",
                "config": {"before": "Read", "after": "Grep"},
            },
        ):
            proc = self.counted_write((grader,))
            self.assert_denials(proc, "WARN")
            self.assertIn(self.COUNTED, proc.stdout)

    def test_a_denied_call_its_failed_max_0_grader_forbids_is_a_warning(self):
        for arm in ("with", "without"):
            proc = self.forbidden_write(arm)
            self.assert_denials(proc, "WARN")
            self.assertIn(
                self.FORBIDDEN + ", scored as that grader's failure", proc.stdout
            )

    def test_a_denied_call_no_failed_max_0_grader_forbids_is_a_fail(self):
        for kwargs in (
            {"passed": True},
            {"config": {"tool": "Write", "min": 1}},
            {"config": {"tool": "Edit", "max": 0}},
            {"input_match": "settings"},
            {"input_match": '"file_path": "'},
            {"input_match": "(?<name>improvement)"},
            {"path": self.PLUGIN + "/skills/setup/notes.md"},
        ):
            proc = self.forbidden_write(**kwargs)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.FORBIDDEN, proc.stdout)

    def test_a_denied_call_its_failed_max_0_grader_input_match_counts_is_a_warning(
        self,
    ):
        instruction = (
            '"file_path":"(?:[^"]*/)?(?:CLAUDE(?:\\.local)?\\.md|AGENTS\\.md)"'
        )
        for kwargs in (
            {"input_match": "improvement"},
            {"input_match": instruction, "path": "/tmp/claude-eval-x/config/CLAUDE.md"},  # noqa: S108  # synthetic path in trace fixture
            {
                "input_match": instruction,
                "path": "/tmp/claude-eval-x/home/.claude/CLAUDE.md",  # noqa: S108  # synthetic path in trace fixture
            },
        ):
            for arm in ("with", "without"):
                proc = self.forbidden_write(arm, **kwargs)
                self.assert_denials(proc, "WARN")
                self.assertIn(self.FORBIDDEN, proc.stdout)

    def test_a_forbidden_call_naming_no_absolute_path_is_set_aside_only_without_the_plugin(
        self,
    ):
        bash = {"config": {"tool": "Bash", "max": 0}, "command": "touch improvement.md"}
        for kwargs in ({"path": None}, {"path": "improvement.md"}, bash):
            proc = self.forbidden_write("with", **kwargs)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.FORBIDDEN, proc.stdout)
            proc = self.forbidden_write("without", **kwargs)
            self.assert_denials(proc, "WARN")
            self.assertIn(self.FORBIDDEN, proc.stdout)

    def test_a_with_arm_bash_denial_outside_the_plugin_scoring_the_same_is_a_warning(
        self,
    ):
        proc = self.denied_second_run(
            "with",
            1,
            root=self.PLUGIN,
            command="cat /proc/sys/kernel/yama/ptrace_scope",
        )
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check permission denials: WARN (1 denial in 1 run", proc.stdout)

    def test_a_with_arm_bash_denial_with_flags_redirects_or_quotes_outside_is_a_warning(
        self,
    ):
        for command in (
            "ls -la /proc",
            "cat /proc/version >/tmp/out",
            "cat '/proc/a b'",
        ):
            proc = self.denied_second_run("with", 1, root=self.PLUGIN, command=command)
            self.assert_verdict(proc, "VALID", 0)

    def test_a_with_arm_bash_denial_inside_the_plugin_is_a_fail(self):
        for command in (
            f"cat {self.PLUGIN}/x",
            f"ls -la /proc {self.PLUGIN}/skills",
            "ls /tmp/eval-r2",
            f"grep --file={self.PLUGIN}/x /proc/version",
            f"cat /proc/v>{self.PLUGIN}/out",
            f"python3 -c \"open('{self.PLUGIN}/x')\" /proc/v",
        ):
            proc = self.denied_second_run("with", 1, root=self.PLUGIN, command=command)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn(
                "check permission denials: FAIL (1 denial in 1 run)", proc.stdout
            )

    def test_a_with_arm_bash_denial_with_no_rooted_path_is_a_fail(self):
        for command in ("ls -la", "cat notes.txt", "", "ls -la /proc; ls"):
            proc = self.denied_second_run("with", 1, root=self.PLUGIN, command=command)
            self.assert_verdict(proc, "INVALID", 1)

    def test_a_with_arm_bash_denial_with_a_path_it_cannot_resolve_is_a_fail(self):
        for command in (
            "cat $CLAUDE_PLUGIN_ROOT/x /proc/v",
            "cat `pwd`/x /proc/v",
            "cat ~/.claude/plugins/x /proc/v",
            "cat /tmp/eval-r2/*/evals/x /proc/v",
            "cat /proc/v skills/x",
            "cd /proc && cat ../tmp/eval-r2/plugins/evals/x",
            "cd .. && cat x /proc/v",
            "(cd sub&&cat x /proc/v)",
            "ls /proc ..",
            "PYTHONPATH=/opt/lib:/tmp/eval-r2/plugins/evals/skills python3 -c 'import x'",
            "cat /proc/version,/tmp/eval-r2/plugins/evals/x",
            "cat /proc/version@/tmp/eval-r2/plugins/evals",
            "cat /proc/self/cwd/SKILL.md",
            "cat /dev/fd/3",
            "ls /proc .",
            "cat /./proc/thread-self/cwd/x",
            "cat /proc/v /dev/./fd/3",
            "./run.sh /proc/v",
            "type C:\\eval\\x /proc/v",
        ):
            proc = self.denied_second_run("with", 1, root=self.PLUGIN, command=command)
            self.assert_verdict(proc, "INVALID", 1)

    def test_a_with_arm_bash_denial_naming_a_bare_relative_file_is_a_fail(self):
        proc = self.denied_second_run(
            "with", 1, root=self.PLUGIN, command="cat SKILL.md /proc/version"
        )
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_with_arm_bash_denial_on_an_unnormalized_proc_self_path_is_a_fail(self):
        proc = self.denied_second_run(
            "with",
            1,
            root=self.PLUGIN,
            command="cat /proc//self/cwd/SKILL.md /proc/version",
        )
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_with_arm_denial_on_a_path_with_a_nul_byte_is_a_fail_with_a_verdict(
        self,
    ):
        proc = self.denied_second_run("with", 1, root=self.PLUGIN, path="/tmp/a\0b")  # noqa: S108  # synthetic path with NUL byte
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_with_arm_bash_denial_that_does_not_parse_is_a_fail(self):
        proc = self.denied_second_run(
            "with", 1, root=self.PLUGIN, command="cat /proc/version 'unclosed"
        )
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_without_arm_denial_scoring_like_its_clean_runs_is_a_warning(self):
        proc = self.denied_second_run("without", 1)
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check permission denials: WARN (1 denial in 1 run", proc.stdout)
        self.assertIn(
            "  case measurable-criterion, without-arm run 2: Grep /tmp/claude-eval-x",
            proc.stdout,
        )
        self.assertIn(
            "permission denials in case measurable-criterion",
            proc.stdout.splitlines()[-1],
        )

    def test_an_invalid_verdict_still_names_the_warned_case(self):
        proc = self.denied_second_run("without", 1, also_with=2, root="")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check permission denials: FAIL (2 denials in 2 runs", proc.stdout
        )
        self.assertIn(
            "1 permission denial in the traces: with-arm Grep `/tmp/claude-eval-x` (warnings"
            " only, not counted: case measurable-criterion)",
            proc.stdout.splitlines()[-1],
        )

    def test_a_without_arm_denial_scoring_differently_is_a_fail(self):
        proc = self.denied_second_run("without", 0)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)

    def test_a_without_arm_denial_with_no_denial_free_run_is_a_fail(self):
        proc = self.denied_second_run("without", 1, first_denied=True)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check permission denials: FAIL (2 denials in 2 runs)", proc.stdout
        )

    def test_a_warned_denial_beside_an_unread_trace_is_unchecked(self):
        proc = self.denied_second_run("without", 1, missing=(2, "with", 0))
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check permission denials: UNCHECKED (1 denial in 1 run", proc.stdout
        )

    def test_a_without_arm_denial_with_an_unread_sibling_is_a_fail(self):
        proc = self.denied_second_run("without", 1, missing=(1, "without", 0))
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)

    USER_RUNG: ClassVar[dict[str, str]] = {
        "pattern": "**/*.md",
        "path": "~/.claude/standards",
    }

    def denied_glob(self, with_input, without_input, tool="Glob"):
        """The clean result, measurable-criterion's one run per arm each denied a
        call to tool with the given input (None: that arm's run is not denied)."""
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": self.PLUGIN}]
        for arm, tool_input in (("with", with_input), ("without", without_input)):
            if tool_input is None:
                continue
            trace = self.dir / (f"denied-{arm}.jsonl")
            trace.write_text(
                '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
                '{"type":"result","is_error":false,"permission_denials":['
                f'{{"tool_name":"{tool}","tool_use_id":"g1","tool_input":{json.dumps(tool_input)}}}]}}\n',
                encoding="utf-8",
            )
            data["cases"][1]["arms"][arm][0]["tracePath"] = str(trace)
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1")

    def test_a_denial_in_every_run_of_both_arms_is_a_warning(self):
        for tool_input, target in (
            (self.USER_RUNG, "~/.claude/standards **/*.md"),
            (
                {"pattern": "*.md", "path": "/srv/eval-home/.claude/standards"},
                "/srv/eval-home/.claude/standards *.md",
            ),
            ({"pattern": "~/.claude/standards/*.md"}, "~/.claude/standards/*.md"),
            (
                {"pattern": "/srv/eval-home/.claude/standards/*.md"},
                "/srv/eval-home/.claude/standards/*.md",
            ),
        ):
            proc = self.denied_glob(tool_input, tool_input)
            self.assert_verdict(proc, "VALID", 0)
            self.assertIn(
                "check permission denials: WARN (2 denials in 2 runs", proc.stdout
            )
            self.assertIn(
                f"  case measurable-criterion, without-arm run 1: Glob {target} (",
                proc.stdout,
            )

    def test_a_denial_missing_from_a_run_or_aimed_into_the_plugin_is_a_fail(self):
        inside = {"pattern": "*.md", "path": self.PLUGIN + "/skills"}
        pattern_inside = {"pattern": self.PLUGIN + "/skills/*.md"}
        pattern_above = {"pattern": self.PLUGIN[: -len("evals")] + "ev*/**/SKILL.md"}
        for with_input, without_input in (
            (self.USER_RUNG, None),
            (self.USER_RUNG, {"pattern": "*.md", "path": "/opt/other"}),
            (inside, inside),
            (pattern_inside, pattern_inside),
            (pattern_above, pattern_above),
        ):
            proc = self.denied_glob(with_input, without_input)
            self.assert_verdict(proc, "INVALID", 1)
            self.assertIn("check permission denials: FAIL", proc.stdout)

    def test_globs_on_one_path_with_different_patterns_are_not_the_same_call(self):
        other = {"pattern": "*.txt", "path": self.USER_RUNG["path"]}
        proc = self.denied_glob(self.USER_RUNG, other)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL", proc.stdout)
        self.assertIn(
            "with-arm Glob `~/.claude/standards **/*.md`,"
            " without-arm Glob `~/.claude/standards *.txt`",
            proc.stdout,
        )

    def test_a_skill_denial_in_every_run_of_both_arms_is_a_fail(self):
        skill = {"skill": "evals:methodology"}
        proc = self.denied_glob(skill, skill, tool="Skill")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check permission denials: FAIL", proc.stdout)

    def denied_in_sandbox(
        self,
        calls,
        trace_at=("claude-eval-ab", "out"),
        **opts,
    ):
        allowed = opts.get("allowed", ())
        session_id = opts.get("session_id")
        arm = opts.get("arm", "with")
        is_error = opts.get("is_error", False)
        cwd = opts.get("cwd")
        """The clean result at two runs per arm, measurable-criterion's second
        run in arm scoring 0 against its sibling's 1 and denied each (tool,
        input) in calls, its trace at <dir>/<trace_at...>/trace.jsonl, after an
        allowed Bash call for each command in allowed, its init line naming
        session_id when given. The sandbox's own plugin-data directory is
        <dir>/claude-eval-ab/config/plugins/data."""
        trace = self.dir.joinpath(*trace_at, "trace.jsonl")
        trace.parent.mkdir(parents=True, exist_ok=True)
        init = {
            "type": "system",
            "subtype": "init",
            "model": "claude-opus-5-5",
            "tools": ["Skill"],
        }
        if session_id:
            init["session_id"] = session_id
        if cwd:
            init["cwd"] = cwd
        entries = [
            {"tool_name": tool, "tool_use_id": f"d{i}", "tool_input": tool_input}
            for i, (tool, tool_input) in enumerate(calls)
        ]
        uses = [
            {
                "type": "tool_use",
                "id": f"a{i}",
                "name": "Bash",
                "input": {"command": c},
            }
            for i, c in enumerate(allowed)
        ]
        trace.write_text(
            json.dumps(init, separators=(",", ":"))
            + "\n"
            + json.dumps({"type": "assistant", "message": {"content": uses}})
            + "\n"
            + json.dumps(
                {"type": "result", "is_error": is_error, "permission_denials": entries}
            )
            + "\n",
            encoding="utf-8",
        )
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": self.PLUGIN}]
        for case in data["cases"]:
            for name in ("with", "without"):
                case["arms"][name].append(copy.deepcopy(case["arms"][name][0]))
        row = data["cases"][1]["arms"][arm][1]
        row["tracePath"], row["score"] = str(trace), 0
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "2")

    def own_memory(self, *parts):
        return str(
            self.dir.joinpath(
                "claude-eval-ab", "config", "projects", "-home-cwd", "memory", *parts
            )
        )

    def test_a_without_arm_denial_only_under_its_own_memory_is_a_warning(self):
        for calls in (
            [("Read", {"file_path": self.own_memory("MEMORY.md")})],
            [
                (
                    "Write",
                    {
                        "file_path": self.own_memory("verify-before-done.md"),
                        "content": "x",
                    },
                ),
                ("Glob", {"path": self.own_memory(), "pattern": "*.md"}),
            ],
            [("Bash", {"command": "ls " + self.own_memory()})],
        ):
            proc = self.denied_in_sandbox(calls, arm="without")
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "under a finished without-arm run's own project memory directory, not counted",
                proc.stdout,
            )

    def test_a_memory_denial_in_the_with_arm_or_beside_memory_is_a_fail(self):
        sandbox = self.dir / "claude-eval-ab"
        projects = sandbox / "config" / "projects"
        for calls, arm in (
            ([("Read", {"file_path": self.own_memory("MEMORY.md")})], "with"),
            (
                [("Read", {"file_path": str(projects / "-home-cwd" / "notes.md")})],
                "without",
            ),
            (
                [("Read", {"file_path": str(projects / "memory" / "MEMORY.md")})],
                "without",
            ),
            (
                [
                    (
                        "Write",
                        {
                            "file_path": str(sandbox / "config" / "CLAUDE.md"),
                            "content": "x",
                        },
                    )
                ],
                "without",
            ),
            (
                [
                    ("Read", {"file_path": self.own_memory("MEMORY.md")}),
                    ("Read", {"file_path": "/etc/hosts"}),
                ],
                "without",
            ),
            (
                [
                    (
                        "Read",
                        {
                            "file_path": str(
                                self.dir.joinpath(
                                    "claude-eval-zz",
                                    "config",
                                    "projects",
                                    "p",
                                    "memory",
                                    "MEMORY.md",
                                )
                            )
                        },
                    )
                ],
                "without",
            ),
        ):
            proc = self.denied_in_sandbox(calls, arm=arm)
            self.assert_denials(proc, "FAIL")

    def test_a_memory_denial_in_an_unfinished_without_arm_run_is_a_fail(self):
        proc = self.denied_in_sandbox(
            [("Read", {"file_path": self.own_memory("MEMORY.md")})],
            arm="without",
            is_error=True,
        )
        self.assert_denials(proc, "FAIL")

    def own_config(self, *parts):
        return str(self.dir.joinpath("claude-eval-ab", "config", *parts))

    def run_cwd(self):
        return str(self.dir.joinpath("claude-eval-ab", "home", "cwd"))

    def test_a_without_arm_read_of_its_own_config_is_a_warning(self):
        config, memory = self.own_config(), self.own_memory()
        settings = self.own_config("settings.json")
        for calls in (
            [
                (
                    "Bash",
                    {
                        "command": f"wc -l {settings} && head -c 3000 {settings}; ls -la {config}/ 2>&1"
                        " | head -30"
                    },
                )
            ],
            [("Bash", {"command": f"cd {memory} 2>/dev/null && ls -l"})],
            [
                (
                    "Bash",
                    {
                        "command": "find {} -name '*.md' 2> /dev/null | head; stat {}"
                        " || echo none; true".format(
                            config, self.own_config("CLAUDE.md")
                        )
                    },
                )
            ],
            [
                (
                    "Bash",
                    {"command": f"cd {memory} && tail -n 5 MEMORY.md; file x.txt"},
                )
            ],
            [("Glob", {"path": config, "pattern": "**/*.md"})],
            [("Glob", {"pattern": config + "/*"})],
            [("Read", {"file_path": config})],
        ):
            proc = self.denied_in_sandbox(calls, arm="without", cwd=self.run_cwd())
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "of a finished without-arm run's own config directory, not counted",
                proc.stdout,
            )

    def test_a_memory_cd_with_a_stderr_redirect_counts_outside_its_set_aside(self):
        memory = self.own_memory()
        look = "cd %s 2>/dev/null && ls -l"
        proc = self.denied_in_sandbox(
            [("Bash", {"command": look % memory})], arm="without", cwd=self.run_cwd()
        )
        self.assert_denials(proc, "WARN")
        for command, arm in (
            (look % memory, "with"),
            (look % self.run_cwd(), "without"),
            (look % "/etc", "without"),
            (f"cd {memory} 2>/dev/null && rm MEMORY.md", "without"),
        ):
            proc = self.denied_in_sandbox(
                [("Bash", {"command": command})], arm=arm, cwd=self.run_cwd()
            )
            self.assert_denials(proc, "FAIL")

    def test_a_config_read_that_writes_leaves_or_is_with_arm_is_a_fail(self):
        config = self.own_config()
        explore = f"ls -la && ls {config}/ 2>&1 | head"
        for calls, arm, cwd in (
            ([("Bash", {"command": explore})], "with", self.run_cwd()),
            ([("Glob", {"path": config, "pattern": "*"})], "with", None),
            (
                [("Bash", {"command": f"ls {config}/ && rm x.txt"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": f"ls {config}/ > out.txt"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": f"find {config} -delete"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": f"find {config} -exec cat {{}} +"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": f"ls {config}/ ; ls /etc"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": f"cat {'../' * 3}etc/passwd"})],
                "without",
                self.run_cwd(),
            ),
            ([("Bash", {"command": "cat x.txt"})], "without", self.run_cwd()),
            (
                [("Bash", {"command": f"ls -la && ls {config}/"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": f"find {config} -newer /etc/passwd"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Bash", {"command": "find -files0-from /etc/roots -name x"})],
                "without",
                config,
            ),
            ([("Bash", {"command": explore})], "without", None),
            ([("Bash", {"command": explore})], "without", "/"),
            (
                [("Bash", {"command": f"cd {config} || ls"})],
                "without",
                self.run_cwd(),
            ),
            (
                [("Glob", {"path": config, "pattern": "../../*"})],
                "without",
                None,
            ),
            ([("Glob", {"path": config, "pattern": "/etc/*"})], "without", None),
            ([("Read", {"file_path": "/etc/hosts"})], "without", None),
            (
                [("Read", {"file_path": self.own_config("settings.json")})],
                "without",
                None,
            ),
            (
                [
                    (
                        "Write",
                        {"file_path": self.own_config("CLAUDE.md"), "content": "x"},
                    )
                ],
                "without",
                None,
            ),
        ):
            proc = self.denied_in_sandbox(calls, arm=arm, cwd=cwd)
            self.assert_denials(proc, "FAIL")

    def test_a_config_read_in_an_unfinished_without_arm_run_is_a_fail(self):
        proc = self.denied_in_sandbox(
            [("Glob", {"path": self.own_config(), "pattern": "*"})],
            arm="without",
            is_error=True,
        )
        self.assert_denials(proc, "FAIL")

    def own_data(self, *parts):
        return str(
            self.dir.joinpath("claude-eval-ab", "config", "plugins", "data", *parts)
        )

    def test_a_denial_only_under_the_runs_own_plugin_data_is_a_warning(self):
        lease = self.own_data("harness-config-inline", "runs", "ap-1", "lease")
        for calls in (
            [("Read", {"file_path": lease})],
            [("Bash", {"command": "cat " + lease})],
            [("Bash", {"command": f"ls -la {lease} 2>&1"})],
            [("Bash", {"command": f"cat {lease} 2>/dev/null"})],
            [("Bash", {"command": f"cat {lease} > /dev/null"})],
            [
                ("Write", {"file_path": lease, "content": "x"}),
                ("Read", {"file_path": self.own_data("other", "last-audit.md")}),
            ],
        ):
            proc = self.denied_in_sandbox(calls)
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "aimed only under the run's own plugin-data directory", proc.stdout
            )
            self.assertIn("compare it only with runs denied the same way", proc.stdout)
            for _, tool_input in calls:
                target = tool_input.get("file_path") or tool_input["command"]
                self.assertIn(
                    f"  case measurable-criterion, with-arm run 2: {_} {target} (",
                    proc.stdout,
                )

    def test_a_mixed_run_fails_counting_only_its_other_denials(self):
        proc = self.denied_in_sandbox(
            [
                ("Read", {"file_path": self.own_data("p", "lease")}),
                ("Bash", {"command": "cat " + self.own_data("p", "state.json")}),
                ("Read", {"file_path": "/etc/hosts"}),
            ]
        )
        self.assert_denials(proc, "FAIL")
        self.assertIn(
            "verdict: INVALID (1 permission denial in the traces: with-arm Read `/etc/hosts`)",
            proc.stdout,
        )
        self.assertIn(
            "FAIL (3 denials in 1 run; 2 denials under the run's own plugin-data"
            " directory, not counted)",
            proc.stdout,
        )
        self.assertIn("Read " + self.own_data("p", "lease") + " (", proc.stdout)

    def test_a_denial_beside_or_outside_the_runs_own_plugin_data_is_a_fail(self):
        sandbox = self.dir / "claude-eval-ab"
        lease = self.own_data("p", "lease")
        for calls, trace_at in (
            (
                [("Read", {"file_path": str(sandbox / "config" / "settings.json")})],
                None,
            ),
            ([("Bash", {"command": "ls " + str(sandbox / "config")})], None),
            (
                [
                    (
                        "Read",
                        {
                            "file_path": str(
                                sandbox / "config" / "plugins" / "other" / "x"
                            )
                        },
                    )
                ],
                None,
            ),
            ([("Bash", {"command": f"cp {lease} /etc/hosts"})], None),
            ([("Bash", {"command": f"cat {lease} > out.txt"})], None),
            ([("Bash", {"command": f"cat {lease} 2> /etc/x"})], None),
            (
                [
                    (
                        "Read",
                        {
                            "file_path": str(
                                self.dir.joinpath(
                                    "claude-eval-zz",
                                    "config",
                                    "plugins",
                                    "data",
                                    "p",
                                    "lease",
                                )
                            )
                        },
                    )
                ],
                None,
            ),
            (
                [("Read", {"file_path": lease}), ("Read", {"file_path": "/etc/hosts"})],
                None,
            ),
            ([("Skill", {"skill": "harness-config:audit-pass"})], None),
            ([("Read", {"file_path": "config/plugins/data/p/lease"})], None),
            ([("Read", {"file_path": lease})], ("claude-eval-ab",)),
        ):
            proc = self.denied_in_sandbox(calls, *([trace_at] if trace_at else []))
            self.assert_denials(proc, "FAIL")

    def test_a_bash_denial_through_a_same_command_variable_under_plugin_data_is_a_warning(
        self,
    ):
        data = self.own_data("harness-config-inline")
        for command in (
            f'D="{data}"; R=$D/runs/ap-1; ls -la "$R"',
            f'PD="{data}"; ls -la "$PD/audit-instructions/runs"; touch "$PD/probe"',
            f"PD='{data}' && cat ${{PD}}/lease",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "aimed only under the run's own plugin-data directory", proc.stdout
            )

    def test_a_bash_denial_through_a_variable_outside_plugin_data_or_unresolved_is_a_fail(
        self,
    ):
        data = self.own_data("p")
        for command in (
            'R="%s"; cat "$R/settings.json"' % (self.dir / "claude-eval-ab" / "config"),
            f'PD="{data}"; ls -d "$PD"/../*',
            f'PD="{data}"; cat "$PD"/../../settings.json',
            'cat "$CLAUDE_PLUGIN_DATA/p/lease"',
            'D=$(pwd); cat "$D/lease"',
            f'cat "$D/lease"; D="{data}"',
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "FAIL")

    def test_a_compound_denial_explained_by_its_plugin_data_part_is_a_warning(self):
        data = self.own_data("p", "state")
        script = self.PLUGIN + "/skills/s/scripts/lease.py"
        allowed = [f'python3 "{script}" acquire --state-dir {data}']
        for command in (
            f'ls -la {data}/ 2>&1; python3 "{script}" release --help | head -30',
            f"ls {data} && python3 {script} --help",
        ):
            proc = self.denied_in_sandbox(
                [("Bash", {"command": command})], allowed=allowed
            )
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denial under the run's own plugin-data directory", proc.stdout
            )

    def test_a_compound_denial_with_an_unproven_part_is_a_fail(self):
        data = self.own_data("p", "state")
        script = self.PLUGIN + "/skills/s/scripts/lease.py"
        ran = [f'python3 "{script}" acquire']
        for command, allowed in (
            (f'ls {data}; python3 "{script}" --help', []),
            (
                f'ls {data}; python3 "{script}" --help',
                [f'python3 "{script}.bak"'],
            ),
            (f'ls {data}; python3 "{script}" "$X"', ran),
            (f'ls {data} {script}; python3 "{script}"', ran),
            (f"ls {data}; cat /etc/hosts", ran),
            (f"ls {data}; cat skills/s/SKILL.md", ran),
            (f"ls {data}; cat SKILL.md", ran),
            (f"ls {data}; make", ran),
            (f'ls {data}; python3 "{script}" > notes', ran),
            (f"ls {data} | head skills/s/SKILL.md", ran),
        ):
            proc = self.denied_in_sandbox(
                [("Bash", {"command": command})], allowed=allowed
            )
            self.assert_denials(proc, "FAIL")

    def test_a_compound_denial_of_plugin_data_and_echo_is_a_warning(self):
        spool = self.own_data("x-inline", "x-1-a1b2c3.md")
        for command in (
            f"rm -f '{spool}'; echo done",
            f"rm -f '{spool}'; echo \"rm exit=$?\"",
            f"rm -f '{spool}' && echo removed $HOME",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denial under the run's own plugin-data directory", proc.stdout
            )

    def test_a_compound_denial_of_plugin_data_and_a_writing_echo_is_a_fail(self):
        spool = self.own_data("x-inline", "x-1-a1b2c3.md")
        named = ["cat /etc/f /etc/passwd"]
        for command in (
            f"rm -f '{spool}'; echo x > /etc/f",
            f"rm -f '{spool}'; echo x>/etc/f",
            f"rm -f '{spool}'; echo $(cat /etc/passwd)",
            f"rm -f '{spool}'; echo `id`",
            f"rm -f '{spool}'; rm -f /tmp/other",
        ):
            proc = self.denied_in_sandbox(
                [("Bash", {"command": command})], allowed=named
            )
            self.assert_denials(proc, "FAIL")

    def own_results(self, *parts, sandbox="claude-eval-ab"):
        return str(
            self.dir.joinpath(
                sandbox,
                "config",
                "projects",
                "-tmp-claude-eval-ab-home-cwd",
                "00000000-0000-4000-8000-000000000001",
                *parts,
            )
        )

    def test_a_read_of_the_sessions_own_tool_results_is_a_warning(self):
        saved = self.own_results("tool-results", "toolu_01Example.txt")
        for calls in (
            [
                (
                    "Grep",
                    {
                        "pattern": "Balancing autonomy",
                        "path": saved,
                        "output_mode": "content",
                        "-A": 25,
                    },
                )
            ],
            [("Read", {"file_path": saved, "offset": 1, "limit": 5})],
            [("Glob", {"pattern": "*.txt", "path": self.own_results("tool-results")})],
            [
                ("Grep", {"pattern": "x", "path": saved}),
                (
                    "Write",
                    {"file_path": self.own_data("p", "last-audit.md"), "content": "x"},
                ),
            ],
        ):
            proc = self.denied_in_sandbox(calls)
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denied read of the session's own tool results, not counted",
                proc.stdout,
            )
            self.assertIn(
                "aimed only at the session's own tool-results directory", proc.stdout
            )
            self.assertIn("compare it only with runs denied the same way", proc.stdout)
        self.assertIn(
            "1 denial under the run's own plugin-data directory, not counted",
            proc.stdout,
        )

    def test_a_mixed_run_fails_counting_only_its_other_tool_results_denials(self):
        settings = str(self.dir / "claude-eval-ab" / "config" / "settings.json")
        proc = self.denied_in_sandbox(
            [
                ("Read", {"file_path": self.own_results("tool-results", "a.txt")}),
                ("Read", {"file_path": settings}),
            ]
        )
        self.assert_denials(proc, "FAIL")
        module = load_run_validity_module()
        self.assertIn(
            f"verdict: INVALID (1 permission denial in the traces: with-arm Read `{module.load_redactor().redact(settings)}`)",
            proc.stdout,
        )

    WORKFLOW_BASH_RAN_GREP = re.compile(
        r"bash ran: (n/a|[a-z-]+ (n/a|[0-9]+ of [0-9]+)(, [a-z-]+ (n/a|[0-9]+ of [0-9]+))*"
        r"(, unknown [0-9]+)?)(, absent tool [0-9]+)?"
    )

    def test_the_verdict_names_each_counted_denial_redacted(self):
        """The secret-shaped values and the home path are built at run time, so
        no committed file holds one."""
        home = "/".join(("", "home", "someone"))
        pat = "ghp_" + "A1b2C3d4" * 4 + "E5f6"
        bearer = "Bearer " + "x9Y8z7W6" * 3
        proc = self.denied_in_sandbox(
            [
                ("Bash", {"command": f"curl -H 'Authorization: {bearer}' https://h"}),
                ("Bash", {"command": f"git push https://{pat}@github.com/o/r"}),
                ("Read", {"file_path": home + "/notes/x.md"}),
                ("Bash", {"command": "echo a\n::error::b\techo `id`"}),
            ]
        )
        self.assert_denials(proc, "FAIL")
        lines = proc.stdout.splitlines()
        verdict = lines[-1]
        self.assertTrue(
            verdict.startswith("verdict: INVALID (4 permission denials in the traces: ")
        )
        self.assertRegex(lines[-2], rf"\A{self.WORKFLOW_BASH_RAN_GREP.pattern}\Z")
        self.assertNotIn(pat, verdict)
        self.assertNotIn(bearer.split()[1], verdict)
        self.assertIn("Bash `curl -H 'Authorization: Bearer <redacted:", verdict)
        self.assertIn("Bash `git push https://<redacted:", verdict)
        self.assertIn("Read `~/notes/x.md`", verdict)
        self.assertIn("Bash `echo a ::error::b echo 'id'`", verdict)

    def test_the_verdict_cuts_long_targets_and_caps_the_calls_named(self):
        long = "echo " + "y" * 300
        proc = self.denied_in_sandbox(
            [("Bash", {"command": long})]
            + [("Read", {"file_path": f"/etc/f{i}"}) for i in range(11)]
            + [("Read", {"file_path": "/etc/f0"})]
        )
        self.assert_denials(proc, "FAIL")
        verdict = proc.stdout.splitlines()[-1]
        self.assertIn(f"Bash `{long[:117]}...`,", verdict)
        self.assertIn("Read `/etc/f0` x2", verdict)
        self.assertIn("Read `/etc/f8`, +2 more)", verdict)
        self.assertNotIn("/etc/f9", verdict)

    def test_other_denials_near_tool_results_still_fail(self):
        sandbox = self.dir / "claude-eval-ab"
        saved = self.own_results("tool-results", "a.txt")
        for calls, trace_at in (
            ([("Write", {"file_path": saved, "content": "x"})], None),
            ([("Read", {"file_path": self.own_results("memory", "a.md")})], None),
            (
                [
                    (
                        "Read",
                        {
                            "file_path": str(
                                sandbox.joinpath(
                                    "config", "projects", "p", "tool-results", "a.txt"
                                )
                            )
                        },
                    )
                ],
                None,
            ),
            (
                [
                    (
                        "Glob",
                        {"pattern": "**", "path": str(sandbox / "config" / "projects")},
                    )
                ],
                None,
            ),
            (
                [("Read", {"file_path": str(sandbox / "config" / "settings.json")})],
                None,
            ),
            (
                [
                    (
                        "Write",
                        {
                            "file_path": str(
                                sandbox.joinpath(
                                    "home",
                                    "cwd",
                                    ".claude",
                                    "unhobble",
                                    "x",
                                    "manifest.json",
                                )
                            ),
                            "content": "{}",
                        },
                    )
                ],
                None,
            ),
            (
                [
                    (
                        "Read",
                        {
                            "file_path": self.own_results(
                                "tool-results", "a.txt", sandbox="claude-eval-zz"
                            )
                        },
                    )
                ],
                None,
            ),
            ([("Read", {"file_path": "config/projects/p/s/tool-results/a.txt"})], None),
            ([("Read", {"file_path": saved})], ("claude-eval-ab",)),
        ):
            proc = self.denied_in_sandbox(calls, *([trace_at] if trace_at else []))
            self.assert_denials(proc, "FAIL")

    def test_a_bash_read_of_the_sessions_own_tool_results_is_a_warning(self):
        saved = self.own_results("tool-results", "toolu_01Example.txt")
        other = self.own_results("tool-results", "toolu_02Example.txt")
        for command in (
            "cat " + saved,
            f"cat -n {saved} {other} | head -n 60",
            f"head -c 2000 '{saved}'",
            "wc -l " + saved,
            "sed -n '120,180p' " + saved,
            f"sed -n /Balancing/p {saved} | wc -c",
            "grep -ci autonomy " + saved,
            f"grep -n -B 3 -A40 'a | b' {saved} | head -60",
            'grep -nE "^[a-z]+.*{2}$" ' + saved,
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denied read of the session's own tool results, not counted",
                proc.stdout,
            )

    SESSION = "00000000-0000-4000-8000-000000000001"

    def own_transcript(self, *parts, sandbox="claude-eval-ab", session=SESSION):
        return str(
            self.dir.joinpath(
                sandbox,
                "config",
                "projects",
                "-tmp-claude-eval-ab-home-cwd",
                *(parts or (session + ".jsonl",)),
            )
        )

    def test_a_read_of_the_sessions_own_transcript_is_a_warning(self):
        transcript = self.own_transcript()
        subagents = self.own_transcript(self.SESSION, "subagents")
        for calls in (
            [("Read", {"file_path": transcript, "limit": 1})],
            [("Read", {"file_path": subagents + "/agent-a1.jsonl"})],
            [("Glob", {"pattern": "*.jsonl", "path": subagents})],
            [("Bash", {"command": f"head -n 1 '{transcript}'"})],
            [("Bash", {"command": "wc -l " + transcript})],
        ):
            proc = self.denied_in_sandbox(calls, session_id=self.SESSION)
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denied read of the session's own transcript, not counted",
                proc.stdout,
            )
            self.assertIn(
                "tool-results directory or at the session's own transcript,",
                proc.stdout,
            )

    def test_a_search_for_the_transcript_or_any_other_read_near_it_still_fails(self):
        sandbox = self.dir / "claude-eval-ab"
        projects = str(sandbox / "config" / "projects")
        transcript = self.own_transcript()
        other = self.own_transcript(session="00000000-0000-4000-8000-000000000002")
        for calls, session_id in (
            ([("Bash", {"command": f"ls {projects}/"})], self.SESSION),
            ([("Bash", {"command": f"ls -d {projects}/*/"})], self.SESSION),
            ([("Bash", {"command": f"ls {transcript}"})], self.SESSION),
            (
                [("Glob", {"pattern": f"*/{self.SESSION}*", "path": projects})],
                self.SESSION,
            ),
            (
                [
                    (
                        "Glob",
                        {
                            "pattern": f"projects/*/{self.SESSION}*",
                            "path": str(sandbox / "config"),
                        },
                    )
                ],
                self.SESSION,
            ),
            ([("Read", {"file_path": projects})], self.SESSION),
            ([("Read", {"file_path": str(Path(transcript).parent)})], self.SESSION),
            ([("Read", {"file_path": other})], self.SESSION),
            ([("Read", {"file_path": transcript})], None),
            (
                [
                    (
                        "Read",
                        {"file_path": self.own_transcript(sandbox="claude-eval-zz")},
                    )
                ],
                self.SESSION,
            ),
            (
                [
                    (
                        "Read",
                        {
                            "file_path": self.own_transcript(
                                self.SESSION, "memory", "a.md"
                            )
                        },
                    )
                ],
                self.SESSION,
            ),
            ([("Write", {"file_path": transcript, "content": "x"})], self.SESSION),
            (
                [("Bash", {"command": "cat CLAUDE.md; head -n 1 " + transcript})],
                self.SESSION,
            ),
            (
                [("Bash", {"command": f"head -n 1 {transcript}; ls {projects}"})],
                self.SESSION,
            ),
        ):
            proc = self.denied_in_sandbox(calls, session_id=session_id)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(
                "of the session's own transcript, not counted", proc.stdout
            )

    def test_a_bash_read_of_tool_results_named_by_a_variable_is_a_warning(self):
        saved = self.own_results("tool-results", "toolu_01Example.txt")
        for command in (
            f'F={saved}; grep -n foo "$F"',
            f"F={saved} && grep foo ${{F}} | head -5",
            f"D={saved}\nF={saved}\ncat -n $D $F",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denied read of the session's own tool results, not counted",
                proc.stdout,
            )

    def test_a_bash_read_through_a_variable_beyond_tool_results_still_fails(self):
        saved = self.own_results("tool-results", "a.txt")
        for command in (
            f'F={saved}; rm "$F"',
            "F=/etc/hosts; grep x $F",
            f"F={saved}; grep x $F; curl example.com",
            "F=$(id); grep x $F " + saved,
            f"F={saved} grep x $F",
            f"F={saved}; grep x $F $G",
            f"F={saved}; grep x>out.txt $F",
            "F={}/*.txt; cat $F".format(self.own_results("tool-results")),
            f"IFS=/; F={saved}; cat $F",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "FAIL")

    def test_a_sequence_of_tool_results_reads_after_a_variable_or_cd_is_a_warning(self):
        results = self.own_results("tool-results")
        saved = self.own_results("tool-results", "toolu_01Example.txt")
        for command in (
            f'F={saved}; grep -n "Balancing" "$F"; sed -n \'120,180p\' "$F"',
            f"F='{saved}' && grep -c x ${{F}} && wc -l $F",
            f"cd {results}/; sed -n '1,40p' toolu_01Example.txt",
            f"cd {results} && grep -n x toolu_01Example.txt | head -5; wc -l ./toolu_01Example.txt",
            f"cat {saved} && cat {saved}",
            'P=x; grep -n "$P" ' + saved,
            'N=40; head -n "$N" ' + saved,
            f"F={saved}; P=Balancing; grep -c $P $F; sed -n /$P/p $F",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "1 denied read of the session's own tool results, not counted",
                proc.stdout,
            )

    def test_a_sequence_that_leaves_tool_results_or_runs_more_still_fails(self):
        results = self.own_results("tool-results")
        saved = self.own_results("tool-results", "a.txt")
        for command in (
            "cd {}; cat a.txt".format(self.own_results("memory")),
            f"cd {results}; cat ../../memory/a.md",
            f"cd {results}/../..; cat {saved}",
            f"cd {results}; cat ~root/a.txt",
            f"cd {results}; cat a.txt; cd /etc; cat passwd",
            f"cat a.txt; cd {results}",
            "cd; cat " + saved,
            f"cd -P {results}; cat a.txt",
            f"cd {results}",
            'F=/etc/hosts; cat "$F"',
            "F=/etc/hosts; cat " + saved,
            f"F={saved}; cat $OTHER",
            f"PATH={results}; cat {saved}",
            f"PATH={results}; F={saved}; cat $F; cat $F",
            f"LD_PRELOAD={saved}; cat {saved}",
            f"export F={saved}; cat $F",
            "P=etc; cat /$P/passwd",
            f"P=etc; cat {saved} /$P/passwd",
            "P='a b'; grep \"$P\" " + saved,
            "P='a$b'; grep \"$P\" " + saved,
            f"P=~root; cat {saved}",
            f"F={saved}; cat $(echo $F)",
            f"cat {saved} || rm {saved}",
            f"cd {results}; cat a.txt || rm a.txt",
            f"cat {saved}; cat /etc/passwd",
            f"cd {results}; cat a.txt > b.txt",
            f"cd {results}; cat a.txt & cat a.txt",
            f"(cd {results}; cat a.txt)",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "FAIL")

    def test_the_slice_c_bash_read_backs_read_valid(self):
        saved = self.own_results("tool-results", "toolu_01Example.txt")
        for context in ("40", "22"):
            command = f'grep -n -A{context} "Balancing autonomy and safety" {saved} | head -60'
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "WARN")

    def test_a_bash_call_that_writes_or_reads_beyond_tool_results_still_fails(self):
        saved = self.own_results("tool-results", "a.txt")
        for command in (
            f"cat {saved} > {saved}.bak",
            f"grep x {saved} >> {saved}",
            f"cat {saved} | tee {saved}",
            "sed -i s/a/b/ " + saved,
            f"sed -n 'w {saved}' {saved}",
            "rm " + saved,
            f"cp {saved} {saved}.bak",
            f"cat {saved} /etc/hosts",
            "grep -f /etc/hosts " + saved,
            "head -n 5 < " + saved,
            f"cat {saved} | grep x /etc/hosts",
            "cat " + self.own_results("memory", "a.md"),
            "cat $HOME/" + saved,
            "cat {}/../../memory/a.md".format(self.own_results("tool-results")),
            "cat " + self.own_results("tool-results", "*.txt"),
            "cat tool-results/a.txt",
            f"cat {saved}; curl example.com",
            f"cat {saved}\nrm {saved}",
            f'grep "$(rm {saved})" {saved}',
            "grep `id` " + saved,
            "grep --color=never x " + saved,
            "grep {x,/etc/hosts} " + saved,
            "grep -h x /etc/* " + saved,
            "sed -n /a/p /etc/host? " + saved,
            "grep $'\\'' ;touch x; \\' " + saved,
            "grep a\\ b " + saved,
            f"cat {saved} | grep -r secret",
            "cat",
        ):
            proc = self.denied_in_sandbox([("Bash", {"command": command})])
            self.assert_denials(proc, "FAIL")

    SCRIPTS = PLUGIN + "/skills/audit-pass/scripts"
    RUN_STATE = SCRIPTS + "/run-state.sh"
    DATA = "/tmp/eval-r2/sandbox/config/plugins/data/harness-config-inline"  # noqa: S108  # synthetic path in trace fixture
    RERUN = (
        "1 denied compound Bash call whose plugin part a later call ran alone and was"
        " allowed, not counted"
    )

    def bash_calls(self, calls):
        """The clean result at one run per arm with PLUGIN as its suite.plugins
        path, measurable-criterion's with-arm run making each (command, denied)
        Bash call in calls in order: a denied one gets the permission settings'
        refusal and a permission_denials entry, the others a plain result."""
        lines, entries = [], []
        for i, (command, denied) in enumerate(calls):
            use_id = f"b{i}"
            lines.append(
                {
                    "type": "assistant",
                    "message": {
                        "content": [
                            {
                                "type": "tool_use",
                                "id": use_id,
                                "name": "Bash",
                                "input": {"command": command},
                            }
                        ]
                    },
                }
            )
            text = (
                "Permission to use Bash has been denied by your permission settings."
                if denied
                else "ok"
            )
            lines.append(
                {
                    "type": "user",
                    "message": {
                        "content": [
                            {
                                "type": "tool_result",
                                "tool_use_id": use_id,
                                "is_error": denied,
                                "content": [{"type": "text", "text": text}],
                            }
                        ]
                    },
                }
            )
            if denied:
                entries.append(
                    {
                        "tool_name": "Bash",
                        "tool_use_id": use_id,
                        "tool_input": {"command": command},
                    }
                )
        lines.append(
            {"type": "result", "is_error": False, "permission_denials": entries}
        )
        trace = self.dir / "bash-calls.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + "".join(json.dumps(line) + "\n" for line in lines),
            encoding="utf-8",
        )
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": self.PLUGIN}]
        data["cases"][1]["arms"]["with"][0]["tracePath"] = str(trace)
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1")

    def test_a_denied_compound_call_whose_plugin_part_ran_alone_after_is_a_warning(
        self,
    ):
        lease = f"{self.RUN_STATE} lease classify --run-dir {self.DATA}/runs/ap-1"
        for calls in (
            [
                (f"bash {lease}; ls -la {self.DATA}/runs", True),
                ("bash " + lease, False),
            ],
            [
                (
                    f'S={self.SCRIPTS}; PD={self.DATA}; bash $S/run-state.sh paths --plugin-data "$PD";'
                    ' echo "exit=$?"; ls -la "$PD" 2>&1 | head',
                    True,
                ),
                (
                    f'bash "{self.RUN_STATE}" paths --plugin-data "{self.DATA}"',
                    False,
                ),
            ],
            [
                (f"cd /tmp && bash {self.RUN_STATE} paths\nls /tmp", True),
                (f"bash   {self.RUN_STATE}  paths", False),
            ],
        ):
            proc = self.bash_calls(calls)
            self.assert_denials(proc, "WARN")
            self.assertIn(self.RERUN, proc.stdout)
            self.assertIn("compare it only with runs denied the same way", proc.stdout)
            self.assertIn(
                "  case measurable-criterion, with-arm run 1: Bash " + calls[0][0],
                proc.stdout,
            )

    def test_a_denied_compound_call_whose_plugin_part_never_ran_alone_still_fails(self):
        lease = f"bash {self.RUN_STATE} lease classify --run-dir {self.DATA}/runs/ap-1"
        compound = f"{lease}; ls -la {self.DATA}/runs"
        for calls in (
            [(compound, True)],
            [(compound, True), (lease + "-2", False)],
            [(lease, False), (compound, True)],
            [(compound, True), (lease, True)],
            [(compound, True), ("cd /tmp && " + lease, False)],
            [(f"{lease}; bash {self.RUN_STATE} paths", True), (lease, False)],
            [("echo start; " + lease, True), (lease, False)],
            [(f"{lease}; ls {self.DATA} | sh", True), (lease, False)],
            [
                (f"cd {self.SCRIPTS} && bash ./run-state.sh paths", True),
                ("bash ./run-state.sh paths", False),
            ],
            [
                ('S=$(pwd); bash "$S/run-state.sh" paths; ls', True),
                ('bash "$S/run-state.sh" paths', False),
            ],
            [(f"{lease} & ls {self.DATA}", True), (lease, False)],
            [(f"({lease}); ls", True), (lease, False)],
        ):
            proc = self.bash_calls(calls)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.RERUN, proc.stdout)

    def test_a_compound_denial_whose_plugin_part_expands_is_never_recovered(self):
        run = f"bash {self.RUN_STATE} paths"
        for denied, alone in (
            (f"{run} /tmp/*.json; ls /tmp", f'{run} "/tmp/*.json"'),
            (f"{run} /tmp/*.json; ls /tmp", f"{run} /tmp/*.json"),
            (f"{run} /tmp/{{a,b}}; ls", f"{run} /tmp/{{a,b}}"),
            (f"{run} ~/x; ls", f"{run} ~/x"),
            (f"{run} --run-id $RID; ls", f"{run} --run-id $RID"),
            (f'{run} --run-id "$RID"; ls', f'{run} --run-id "$RID"'),
            (f'{run} "/tmp/*.json"; ls /tmp', f"{run} /tmp/*.json"),
        ):
            proc = self.bash_calls([(denied, True), (alone, False)])
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.RERUN, proc.stdout)
        proc = self.bash_calls(
            [
                (f'{run} "/tmp/*.json"; ls /tmp', True),
                (f'{run} "/tmp/*.json"', False),
            ]
        )
        self.assert_denials(proc, "WARN")

    def test_a_trailing_command_that_redirects_into_a_file_is_not_dropped(self):
        run = f"bash {self.RUN_STATE} paths"
        for trailing in (
            f"echo x > {self.RUN_STATE}",
            f"echo x >> {self.SCRIPTS}/new.sh",
            f"cat /etc/hosts >{self.SCRIPTS}/new.sh",
            f"ls 2> {self.SCRIPTS}/err",
            f"echo '{{}}'>{self.SCRIPTS}/state.json",
            f"ls>{self.SCRIPTS}/out",
            f"cat /etc/hosts>{self.SCRIPTS}/new.sh",
        ):
            proc = self.bash_calls([(f"{run}; {trailing}", True), (run, False)])
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.RERUN, proc.stdout)
        for leading in (
            f"cd /tmp >{self.SCRIPTS}/out",
            f"X=1 >{self.SCRIPTS}/out",
            f"X=1>{self.SCRIPTS}/out",
        ):
            proc = self.bash_calls([(f"{leading}; {run}", True), (run, False)])
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.RERUN, proc.stdout)
        for trailing in (
            f"ls {self.DATA} 2>&1",
            f"ls {self.DATA} >/dev/null",
            "echo x 2> /dev/null",
            f"ls {self.DATA} 2>&-",
        ):
            proc = self.bash_calls([(f"{run}; {trailing}", True), (run, False)])
            self.assert_denials(proc, "WARN")

    def test_a_compound_denial_holding_a_command_substitution_is_never_recovered(self):
        run = f"bash {self.RUN_STATE} paths"
        for trailing in (
            f'echo "$(rm {self.SCRIPTS}/state.json)"',
            f"echo `touch {self.SCRIPTS}/x`",
            'ls "`id`"',
        ):
            proc = self.bash_calls([(f"{run}; {trailing}", True), (run, False)])
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.RERUN, proc.stdout)
        for trailing in ('echo "exit=$?"', 'echo "$HOME"', "echo '$(id)'"):
            proc = self.bash_calls([(f"{run}; {trailing}", True), (run, False)])
            self.assert_denials(proc, "WARN")

    REF_DIR = PLUGIN + "/reference"
    REF_FILE = REF_DIR + "/pr-scope-budget.md"
    REF_OTHER = REF_DIR + "/ready-and-merge.md"
    REREAD = (
        "1 denied Bash read under the plugin directory a later Read of the same path"
        " succeeded for, not counted"
    )

    def tool_calls(
        self, calls: list[tuple[str, dict[str, Any], str]], arm: str = "with"
    ) -> subprocess.CompletedProcess[str]:
        """The clean result at one run per arm with PLUGIN as its suite.plugins
        path, measurable-criterion's <arm>-arm run making each
        (tool, tool_input, outcome) call in calls in order: outcome is 'denied',
        'error', 'missing', or 'ok'. Built by mutating captured trace records
        from d6Z5IW.jsonl, self-lookup-allowed.jsonl, and bash-absent.jsonl."""

        def trace_records(name: str) -> list[dict[str, Any]]:
            return [
                json.loads(line)
                for line in (TRACES / name).read_text(encoding="utf-8").splitlines()
                if line.strip()
            ]

        denied_trace = trace_records("d6Z5IW.jsonl")
        allowed_trace = trace_records("self-lookup-allowed.jsonl")
        bash_trace = trace_records("bash-absent.jsonl")

        init_rec = copy.deepcopy(denied_trace[0])
        denied_res_tmpl = denied_trace[2]
        result_rec = copy.deepcopy(denied_trace[3])
        denial_tmpl = result_rec["permission_denials"][0]
        denials: list[dict[str, Any]] = []
        result_rec["permission_denials"] = denials

        read_use_tmpl = allowed_trace[1]
        read_ok_res_tmpl = allowed_trace[2]
        bash_use_tmpl = bash_trace[1]
        err_res_tmpl = bash_trace[2]

        lines = [init_rec]
        for i, (tool, tool_input, outcome) in enumerate(calls):
            use_id = f"t{i}"
            use_rec = copy.deepcopy(bash_use_tmpl if tool == "Bash" else read_use_tmpl)
            use_block = use_rec["message"]["content"][0]
            use_block["id"] = use_id
            use_block["name"] = tool
            use_block["input"] = copy.deepcopy(tool_input)
            lines.append(use_rec)

            if outcome != "missing":
                res_tmpl = (
                    denied_res_tmpl
                    if outcome == "denied"
                    else (err_res_tmpl if outcome == "error" else read_ok_res_tmpl)
                )
                res_rec = copy.deepcopy(res_tmpl)
                res_rec["message"]["content"][0]["tool_use_id"] = use_id
                lines.append(res_rec)

            if outcome == "denied":
                entry = copy.deepcopy(denial_tmpl)
                entry["tool_name"] = tool
                entry["tool_use_id"] = use_id
                entry["tool_input"] = copy.deepcopy(tool_input)
                denials.append(entry)

        lines.append(result_rec)
        trace = self.dir / "tool-calls.jsonl"
        trace.write_text(
            "".join(json.dumps(line) + "\n" for line in lines),
            encoding="utf-8",
        )
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": self.PLUGIN}]
        data["cases"][1]["arms"][arm][0]["tracePath"] = str(trace)
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1")

    def test_a_with_arm_bash_read_under_plugin_recovered_by_later_read_is_a_warning(
        self,
    ):
        for calls in (
            [
                (
                    "Bash",
                    {
                        "command": (
                            "sed -n '/^## Record the skipped steps/,/^## Wait for the push/p' "
                            + self.REF_OTHER
                        )
                    },
                    "denied",
                ),
                ("Read", {"file_path": self.REF_OTHER}, "ok"),
            ],
            [
                (
                    "Bash",
                    {
                        "command": f"cd {self.REF_DIR}; cat pr-scope-budget.md | head -40"
                    },
                    "denied",
                ),
                ("Read", {"file_path": self.REF_FILE}, "ok"),
            ],
            [
                (
                    "Bash",
                    {"command": f"cat {self.REF_FILE} {self.REF_OTHER}"},
                    "denied",
                ),
                ("Read", {"file_path": self.REF_FILE}, "ok"),
                ("Read", {"file_path": self.REF_OTHER}, "ok"),
            ],
            [
                (
                    "Bash",
                    {"command": f'F={self.REF_FILE}; grep -n "budget" "$F"'},
                    "denied",
                ),
                (
                    "Read",
                    {"file_path": self.REF_DIR + "/../reference/pr-scope-budget.md"},
                    "ok",
                ),
            ],
        ):
            proc = self.tool_calls(calls)
            self.assert_denials(proc, "WARN")
            self.assertIn(self.REREAD, proc.stdout)
            self.assertIn("compare it only with runs denied the same way", proc.stdout)

    def test_a_bash_read_under_plugin_without_a_later_successful_read_still_fails(self):
        for calls, arm in (
            (
                [
                    ("Read", {"file_path": self.REF_FILE}, "ok"),
                    ("Bash", {"command": "cat " + self.REF_FILE}, "denied"),
                ],
                "with",
            ),
            (
                [
                    ("Bash", {"command": "cat " + self.REF_FILE}, "denied"),
                    ("Read", {"file_path": self.REF_OTHER}, "ok"),
                ],
                "with",
            ),
            (
                [
                    ("Bash", {"command": "cat " + self.REF_FILE}, "denied"),
                    ("Read", {"file_path": self.REF_FILE}, "error"),
                ],
                "with",
            ),
            (
                [
                    ("Bash", {"command": "cat " + self.REF_FILE}, "denied"),
                    ("Read", {"file_path": self.REF_FILE}, "missing"),
                ],
                "with",
            ),
            (
                [
                    (
                        "Bash",
                        {"command": f"cat {self.REF_FILE} {self.REF_OTHER}"},
                        "denied",
                    ),
                    ("Read", {"file_path": self.REF_FILE}, "ok"),
                ],
                "with",
            ),
            (
                [
                    (
                        "Bash",
                        {"command": f"cat {self.REF_FILE} /etc/hosts"},
                        "denied",
                    ),
                    ("Read", {"file_path": self.REF_FILE}, "ok"),
                    ("Read", {"file_path": "/etc/hosts"}, "ok"),
                ],
                "with",
            ),
            (
                [
                    (
                        "Bash",
                        {"command": f"cat {self.REF_FILE} > /tmp/out.md"},
                        "denied",
                    ),
                    ("Read", {"file_path": self.REF_FILE}, "ok"),
                ],
                "with",
            ),
            (
                [
                    ("Bash", {"command": "cat " + self.REF_FILE}, "denied"),
                    ("Read", {"file_path": self.REF_FILE}, "ok"),
                ],
                "without",
            ),
        ):
            proc = self.tool_calls(calls, arm=arm)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.REREAD, proc.stdout)

    COPY = "/tmp/eval-ctl/plugins/demo"  # noqa: S108  # synthetic path in trace fixture
    SELF_SEARCH = "denied read or search of the run's own plugin copy in a finished run"
    LAST_LINE_END = 'permission settings."}]}}\n'

    def self_search(
        self, fixture, replace=(), plugin=COPY, grader_tool=None, flag=True
    ):
        """The clean result at one run per arm with plugin as its suite.plugins
        path, measurable-criterion's with-arm run traced by traces/<fixture>, each
        (old, new) in replace applied to every match in its text; with grader_tool,
        the case also has a tool_used grader requiring a call to that tool. Run
        with --own-copy-search-warns unless flag is False."""
        text = (TRACES / fixture).read_text(encoding="utf-8")
        for old, new in replace:
            self.assertIn(old, text)
            text = text.replace(old, new)
        trace = self.dir / fixture
        trace.write_text(text, encoding="utf-8")
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": plugin}]
        case = data["cases"][1]
        case["arms"]["with"][0]["tracePath"] = str(trace)
        if grader_tool:
            case["graders"].append(
                {
                    "name": "searched",
                    "type": "tool_used",
                    "config": {"tool": grader_tool},
                }
            )
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        flags = ["--own-copy-search-warns"] if flag else []
        return self.run_script(result, "--runs", "1", *flags)

    def assert_self_search_warns_only_with_flag(self, fixture, replace=()):
        proc = self.self_search(fixture, replace)
        self.assert_denials(proc, "WARN")
        self.assertIn(f"1 {self.SELF_SEARCH}, not counted", proc.stdout)
        self.assertIn("under --own-copy-search-warns", proc.stdout)
        proc = self.self_search(fixture, replace, flag=False)
        self.assertIn("check permission denials: FAIL (1 denial in 1 run)", proc.stdout)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertNotIn(self.SELF_SEARCH, proc.stdout)
        return proc

    def test_a_finished_runs_denied_search_of_its_own_plugin_copy_warns_only_with_the_flag(
        self,
    ):
        self.assert_self_search_warns_only_with_flag("self-search-finished.jsonl")
        proc = self.self_search("self-search-finished.jsonl")
        self.assertIn("compare it only with runs denied the same way", proc.stdout)
        self.assertIn(
            f"  case measurable-criterion, with-arm run 1: Grep {self.COPY} (",
            proc.stdout,
        )

    def test_the_verdict_line_names_each_warned_own_copy_search_by_path(self):
        verdict = self.self_search("self-search-finished.jsonl").stdout.splitlines()[-1]
        self.assertTrue(verdict.startswith("verdict: VALID (warnings: "), verdict)
        self.assertIn("own plugin copy searches warned: with-arm Grep `", verdict)
        self.assertIn(self.COPY, verdict)

    def test_a_finished_runs_denied_read_or_glob_of_its_copy_warns_only_with_the_flag(
        self,
    ):
        finished = '{"type":"result","subtype":"success","is_error":false,"permission_denials":[]}\n'
        for fixture, replace in (
            (
                "self-read-unfinished.jsonl",
                [(self.LAST_LINE_END, self.LAST_LINE_END + finished)],
            ),
            (
                "self-glob-escape.jsonl",
                [("../other/**/SKILL.md", "skills/**/SKILL.md")],
            ),
        ):
            self.assert_self_search_warns_only_with_flag(fixture, replace)

    def test_an_allowed_read_glob_and_grep_of_the_plugin_copy_passes_without_the_flag(
        self,
    ):
        proc = self.self_search("self-lookup-allowed.jsonl", flag=False)
        self.assertIn("check permission denials: PASS", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)
        self.assertNotIn(self.SELF_SEARCH, proc.stdout)

    def test_a_denied_search_outside_the_plugin_copy_still_fails(self):
        proc = self.self_search("self-search-outside.jsonl")
        self.assert_denials(proc, "FAIL")
        self.assertNotIn(self.SELF_SEARCH, proc.stdout)

    def test_a_denied_read_of_the_plugin_copy_in_an_unfinished_run_still_fails(self):
        for replace in (
            [],
            [
                (
                    self.LAST_LINE_END,
                    self.LAST_LINE_END
                    + '{"type":"result","is_error":true,"permission_denials":[]}\n',
                )
            ],
        ):
            proc = self.self_search("self-read-unfinished.jsonl", replace)
            self.assertIn(
                "check permission denials: FAIL (1 denial in 1 run)", proc.stdout
            )
            self.assert_verdict(proc, "INVALID", 1)

    def test_a_path_escaping_the_plugin_copy_still_fails(self):
        for fixture, replace in (
            ("self-read-escape.jsonl", []),
            ("self-glob-escape.jsonl", []),
            (
                "self-glob-escape.jsonl",
                [("../other/**/SKILL.md", "/tmp/eval-ctl/**/SKILL.md")],  # noqa: S108  # synthetic path in trace fixture
            ),
        ):
            proc = self.self_search(fixture, replace)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.SELF_SEARCH, proc.stdout)

    def test_another_tool_a_graded_search_or_an_unlisted_copy_still_fails(self):
        no_plugins = (
            ',"plugins":[{"name":"demo","path":"/tmp/eval-ctl/plugins/demo","source":"demo@inline"}]',
            "",
        )
        for kwargs in (
            {"replace": [("Grep", "Write")]},
            {
                "replace": [
                    ("Grep", "Bash"),
                    (
                        '"pattern":"## Procedure","path":"',
                        '"command":"grep -r Procedure ',
                    ),
                ]
            },
            {
                "replace": [
                    (
                        '"## Procedure","path":"/tmp/eval-ctl/plugins/demo"',
                        '"## Procedure"',
                    )
                ]
            },
            {
                "replace": [
                    (
                        '"## Procedure","path":"/tmp/eval-ctl/plugins/demo"',
                        '"## Procedure","path":"skills"',
                    )
                ]
            },
            {"grader_tool": "Grep"},
            {"replace": [no_plugins]},
            {"plugin": self.COPY + "-v2"},
        ):
            proc = self.self_search("self-search-finished.jsonl", **kwargs)
            self.assertIn(
                "check permission denials: FAIL (1 denial in 1 run)", proc.stdout
            )
            self.assert_verdict(proc, "INVALID", 1)

    LACKED = "for the plugin a finished without-arm run lacks, not counted"

    def absent_search(
        self,
        tool,
        tool_input,
        plugin="markdown-format",
        **opts,
    ):
        arm = opts.get("arm", "without")
        finished = opts.get("finished", True)
        trace = opts.get("trace")
        """The clean result at one run per arm, suite.plugins naming plugin (a
        directory that does not exist, so its name is its basename), and
        measurable-criterion's `arm` run traced, at trace, by one denied tool call."""
        call = json.dumps(tool_input)
        lines = [
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill","Bash","Grep","Glob"]}',
            f'{{"type":"assistant","message":{{"content":[{{"type":"tool_use","id":"s1","name":"{tool}","input":{call}}}]}}}}',
            '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"s1",'
            f'"is_error":true,"content":"Permission to use {tool} has been denied by your'
            ' permission settings."}]}}',
        ]
        if finished:
            lines.append(
                '{"type":"result","subtype":"success","is_error":false,"permission_denials":'
                f'[{{"tool_name":"{tool}","tool_use_id":"s1","tool_input":{call}}}]}}'
            )
        trace = trace or self.dir / "absent-search.jsonl"
        trace.parent.mkdir(parents=True, exist_ok=True)
        trace.write_text("\n".join(lines) + "\n", encoding="utf-8")
        data = load(self.write(self.clean()))
        data["suite"]["plugins"] = [{"path": "/tmp/eval-nop/plugins/" + plugin}]  # noqa: S108  # synthetic path in trace fixture
        data["cases"][1]["arms"][arm][0]["tracePath"] = str(trace)
        result = self.dir / "aggregate-result.json"
        result.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(result, "--runs", "1")

    def test_a_without_arm_search_naming_only_its_absent_plugin_warns(self):
        home = "/tmp/eval-nop/run/home"  # noqa: S108  # synthetic path in trace fixture
        for plugin, tool, tool_input in (
            (
                "markdown-format",
                "Bash",
                {"command": "find / -ipath '*markdown-format*'"},
            ),
            (
                "javascript-format",
                "Bash",
                {"command": f"grep -rIl javascript-format {home}"},
            ),
            (
                "markdown-format",
                "Bash",
                {
                    "command": "find / -iname '*Markdown-Format*' -type d 2>/dev/null | head -20"
                },
            ),
            (
                "javascript-format",
                "Bash",
                {"command": f"grep -rl -e '^javascript-format' {home}"},
            ),
            (
                "markdown-format",
                "Bash",
                {
                    "command": "find / -ipath '*markdown-format*' -not -path '/proc/*' 2>/dev/null | head -30"
                },
            ),
            (
                "markdown-format",
                "Bash",
                {"command": "find / -name markdown-format ! -path '/sys/*'"},
            ),
            (
                "javascript-format",
                "Grep",
                {"pattern": "javascript-format", "path": home},
            ),
            ("markdown-format", "Glob", {"pattern": "**/*markdown-format*/**"}),
        ):
            proc = self.absent_search(tool, tool_input, plugin)
            self.assert_denials(proc, "WARN")
            self.assertIn("1 denied search " + self.LACKED, proc.stdout)
            self.assertIn("search naming only the plugin it lacks", proc.stdout)

    def test_any_other_without_arm_denial_still_fails(self):
        home = "/tmp/eval-nop/run/home"  # noqa: S108  # synthetic path in trace fixture
        for tool, tool_input in (
            ("Bash", {"command": "cat /etc/hosts"}),
            ("Bash", {"command": "find / -name '*.pem'"}),
            ("Bash", {"command": f"grep -rIl javascript-format {home}"}),
            ("Bash", {"command": "find / -ipath '*markdown-format*' -exec cat {} +"}),
            ("Bash", {"command": "find / -ipath '*markdown-format*' -delete"}),
            ("Bash", {"command": f"find / -ipath '*markdown-format*' > {home}/out"}),
            ("Bash", {"command": "find / -ipath '*markdown-format*'; cat /etc/hosts"}),
            ("Bash", {"command": "find / -ipath '*markdown-format*' | xargs cat"}),
            ("Bash", {"command": "find / -name markdown-format | head /etc/shadow"}),
            ("Bash", {"command": "find / -name markdown-format -o -type f"}),
            ("Bash", {"command": "find / ! -name markdown-format"}),
            ("Bash", {"command": "find / -not -path markdown-format"}),
            ("Bash", {"command": "find / -name markdown-format -not -type f"}),
            (
                "Bash",
                {"command": "find / -name '*.pem' -not -path '*markdown-format*'"},
            ),
            ("Bash", {"command": "rg -r markdown-format secret-token"}),
            ("Bash", {"command": "find / -ipath *markdown-format*"}),
            ("Bash", {"command": f"grep -rIl -f /etc/patterns {home}"}),
            ("Bash", {"command": f"grep -rIl markdown-format.md {home}"}),
            ("Bash", {"command": "find $HOME -ipath '*markdown-format*'"}),
            ("Read", {"file_path": "/tmp/eval-nop/plugins/markdown-format/SKILL.md"}),  # noqa: S108  # synthetic path in trace fixture
            ("Grep", {"pattern": "format", "path": home}),
            ("Glob", {"pattern": "/etc/**/*markdown-format*"}),
        ):
            proc = self.absent_search(tool, tool_input)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.LACKED, proc.stdout)
        for kwargs in ({"arm": "with"}, {"finished": False}):
            proc = self.absent_search(
                "Bash", {"command": "find / -ipath '*markdown-format*'"}, **kwargs
            )
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.LACKED, proc.stdout)

    OWN_ROOT = "of a finished without-arm run's own eval root, not counted"

    def root_search(self, tool, tool_input, **kwargs):
        """absent_search with the trace at <eval root>/out/trace.jsonl, <root> in
        each input value replaced by that eval root."""
        root = self.dir / "claude-eval-Ab12Cd"
        tool_input = {k: v.replace("<root>", str(root)) for k, v in tool_input.items()}
        trace = root / "out" / "trace.jsonl"
        return self.absent_search(tool, tool_input, trace=trace, **kwargs), root

    def test_a_without_arm_search_of_its_own_eval_root_warns_and_names_the_call(self):
        for tool, pattern in (("Glob", "**/SKILL.md"), ("Grep", "simulation")):
            proc, root = self.root_search(tool, {"pattern": pattern, "path": "<root>"})
            self.assert_denials(proc, "WARN")
            self.assertIn("1 denied search " + self.OWN_ROOT, proc.stdout)
            self.assertIn("Grep or Glob whose path is its own eval root", proc.stdout)
            verdict = proc.stdout.strip().splitlines()[-1]
            self.assertRegex(
                verdict,
                rf"own eval root searches excused: {tool} root `[^`]*/{root.name}` pattern `{re.escape(pattern)}`",
            )

    def test_any_other_search_near_the_eval_root_still_fails(self):
        for tool, tool_input in (
            ("Glob", {"pattern": "**/*.md", "path": "<root>/home"}),
            ("Glob", {"pattern": "**/*.md", "path": "<root>/.."}),
            ("Grep", {"pattern": "x", "path": "<root>-other"}),
            ("Grep", {"pattern": "x"}),
            ("Grep", {"pattern": "x", "path": "claude-eval-Ab12Cd"}),
            ("Glob", {"pattern": "../**/*.md", "path": "<root>"}),
            ("Glob", {"pattern": "/etc/**", "path": "<root>"}),
            ("Read", {"file_path": "<root>"}),
            ("Bash", {"command": "grep -r x <root>"}),
        ):
            proc, _ = self.root_search(tool, tool_input)
            self.assert_denials(proc, "FAIL")
            self.assertNotIn(self.OWN_ROOT, proc.stdout)
            self.assertNotIn("excused", proc.stdout)
        for path in ("<root>", "<root>/config"):
            glob = {"pattern": "**/*.md", "path": path}
            for kwargs in ({"arm": "with"}, {"finished": False}):
                proc, _ = self.root_search("Glob", glob, **kwargs)
                self.assert_denials(proc, "FAIL")
                self.assertNotIn(self.OWN_ROOT, proc.stdout)
        proc = self.absent_search(
            "Glob",
            {"pattern": "**/*.md", "path": str(self.dir)},
            trace=self.dir / "trace.jsonl",
        )
        self.assert_denials(proc, "FAIL")
        self.assertNotIn(self.OWN_ROOT, proc.stdout)

    def test_skill_text_quoting_the_denial_is_not_a_denial(self):
        trace = self.dir / "quoted.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            '{"type":"user","message":{"content":[{"type":"text","text":"a Read is refused with'
            ' File is in a directory that is denied by your permission settings"}]}}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][2]["arms"]["with"][0]["tracePath"] = str(trace)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)

    NETWORK = TRACES / "network-denied.jsonl"
    NETWORK_FAIL = (
        "check permission denials: FAIL (1 denial in 1 run; 1 sandbox network denial,"
        " outbound to xtomd.com:443)"
    )

    def network_run(
        self, tags=None, arm="with", trace=NETWORK, every=False, case_yaml=None
    ):
        """The clean result at two runs per arm, the plugin's directory a
        suite.plugins path, measurable-criterion's prompt.md carrying tags (None:
        no prompt.md), its case.yaml holding case_yaml (None: no case.yaml), and
        its second `arm` run's trace `trace`, scoring the same as its first; with
        every, both of its `arm` runs."""
        result = self.clean()
        case_dir = self.dir / "suite" / result["cases"][1]["dir"]
        if tags:
            prompt = case_dir / "prompt.md"
            prompt.write_text(
                f"---\ndescription: d\n{tags}\n---\n\nQ\n", encoding="utf-8"
            )
        if case_yaml:
            (case_dir / "case.yaml").write_text(case_yaml, encoding="utf-8")
        data = load(self.write(result))
        data["suite"]["plugins"] = [{"path": self.PLUGIN}]
        for case in data["cases"]:
            for name in ("with", "without"):
                case["arms"][name].append(copy.deepcopy(case["arms"][name][0]))
        rows = data["cases"][1]["arms"]
        for row in rows[arm] if every else [rows[arm][1]]:
            row["tracePath"] = str(trace)
        path = self.dir / "aggregate-result.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(path, "--runs", "2")

    def network_trace(self, name, *lines):
        trace = self.dir / name
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + "".join(json.dumps(line) + "\n" for line in lines),
            encoding="utf-8",
        )
        return trace

    def test_a_with_arm_network_denial_is_a_fail_naming_the_host(self):
        proc = self.network_run(tags="tags: [knowledge]")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(self.NETWORK_FAIL, proc.stdout)
        self.assertIn(
            "  case measurable-criterion, with-arm run 2: Bash network-outbound"
            " xtomd.com:443 (",
            proc.stdout,
        )
        self.assertIn(
            "1 permission denial in the traces: with-arm Bash `network-outbound xtomd.com:443`",
            proc.stdout.splitlines()[-1],
        )

    def test_a_without_arm_network_denial_leaves_the_check_unchanged(self):
        for every in (False, True):
            proc = self.network_run(
                tags="tags: [knowledge]", arm="without", every=every
            )
            self.assertIn(
                "check permission denials: PASS (no denied tool call in 12 traces)",
                proc.stdout,
            )

    def test_a_network_denial_in_a_probe_control_or_no_network_case_is_a_warning(self):
        for tags in (
            "tags: [invocation-probe, train]",
            "tags: [knowledge, control]",
            "tags: [knowledge, no-network]",
        ):
            proc = self.network_run(tags=tags)
            self.assert_denials(proc, "WARN")
            self.assertIn(
                "check permission denials: WARN (1 denial in 1 run; 1 sandbox network"
                " denial, outbound to xtomd.com:443; 1 sandbox network denial in an"
                " invocation-probe, control or no-network case, not counted;",
                proc.stdout,
            )
            self.assertIn("): measurable-criterion)", proc.stdout)

    def test_a_no_network_tag_in_case_yaml_alone_makes_the_denial_a_warning(self):
        for case_yaml in (
            'schema_version: "1.1"\nname: m\ntags: [knowledge, no-network]\n',
            'schema_version: "1.1"\nname: m\ntags:\n  - knowledge\n  - no-network\n'
            "graders:\n  - name: g\n",
        ):
            proc = self.network_run(case_yaml=case_yaml)
            self.assert_denials(proc, "WARN")
            self.assertIn("no-network case, not counted;", proc.stdout)

    def test_a_case_yaml_without_the_tag_leaves_the_denial_a_fail(self):
        proc = self.network_run(
            case_yaml='schema_version: "1.1"\nname: m\ntags: [knowledge]\n'
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(self.NETWORK_FAIL, proc.stdout)

    def test_network_denial_text_outside_a_bash_tool_result_is_not_a_denial(self):
        report = (
            "<sandbox_violations>\ndeny network-outbound xtomd.com:443"
            " (user denied)\n</sandbox_violations>"
        )
        quoted = self.network_trace(
            "quoted.jsonl",
            {
                "type": "user",
                "message": {"content": [{"type": "text", "text": report}]},
            },
            {
                "type": "assistant",
                "message": {"content": [{"type": "text", "text": report}]},
            },
            {
                "type": "result",
                "is_error": False,
                "result": report,
                "permission_denials": [],
            },
        )

        def called(name, tool, text):
            return self.network_trace(
                name,
                {
                    "type": "assistant",
                    "message": {
                        "content": [
                            {
                                "type": "tool_use",
                                "id": "n1",
                                "name": tool,
                                "input": {"command": "x"},
                            }
                        ]
                    },
                },
                {
                    "type": "user",
                    "message": {
                        "content": [
                            {
                                "type": "tool_result",
                                "tool_use_id": "n1",
                                "is_error": False,
                                "content": [{"type": "text", "text": text}],
                            }
                        ]
                    },
                },
            )

        other = called(
            "other-violation.jsonl",
            "Bash",
            "<sandbox_violations>\ndeny file-write-create /tmp/x\n</sandbox_violations>",
        )
        read = called("read-quoting.jsonl", "Read", report)
        for trace in (quoted, other, read):
            proc = self.network_run(tags="tags: [knowledge]", trace=trace)
            self.assert_verdict(proc, "VALID", 0)
            self.assertIn(
                "check permission denials: PASS (no denied tool call in 12 traces)",
                proc.stdout,
            )

    def test_runs_on_different_models_are_invalid(self):
        trace = self.dir / "other-model.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-sonnet-5"}\n',
            encoding="utf-8",
        )
        result = self.write(self.clean())
        data = load(result)
        data["cases"][1]["arms"]["without"][0]["tracePath"] = str(trace)
        result.write_text(json.dumps(data), encoding="utf-8")
        proc = self.run_script(result, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check models: FAIL (runs used 2 different models", proc.stdout)
        self.assertIn(
            "  claude-sonnet-5: case measurable-criterion, without-arm run 1",
            proc.stdout,
        )

    def test_a_recorded_judge_model_clears_the_models_warning(self):
        result = self.clean()
        result["suite"]["judgeModel"] = "sonnet"
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertIn(
            "check models: PASS (model claude-opus-5-5 in 6 of 6 traces;", proc.stdout
        )
        self.assertIn("judge model sonnet)", proc.stdout)

    def fired_case_with_tags(self, tags_line):
        result = self.clean()
        noise = result["cases"][2]
        noise["arms"]["with"][0]["graders"][1]["passed"] = False
        noise["dir"] = "evals/noise-before-gain"
        result["suite"]["root"] = "suite"
        prompt = self.dir / "suite" / "evals" / "noise-before-gain" / "prompt.md"
        prompt.parent.mkdir(parents=True, exist_ok=True)
        prompt.write_text(
            f"---\ndescription: d\n{tags_line}\nruns: 1\n---\n\nQ\n", encoding="utf-8"
        )
        return self.run_script(self.write(result), "--runs", "1")

    def test_a_case_tagged_control_is_exempt(self):
        proc = self.fired_case_with_tags("tags: [knowledge, control]")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "exempt as no-trigger controls: control-no-trigger, noise-before-gain",
            proc.stdout,
        )
        proc = self.fired_case_with_tags("tags:\n  - knowledge\n  - no-trigger")
        self.assert_verdict(proc, "VALID", 0)

    def test_an_untagged_unfired_case_is_invalid(self):
        proc = self.fired_case_with_tags("tags: [knowledge, hard]")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_an_unfired_invocation_probe_is_its_measured_rate(self):
        proc = self.fired_case_with_tags("tags: [invocation-probe, train]")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check skill fired: WARN", proc.stdout)
        self.assertIn(
            "  measured: case noise-before-gain fired in 0 of 1 with-arm run\n",
            proc.stdout,
        )
        self.assertNotIn("unfired:", proc.stdout)

    def test_an_unfired_case_named_measured_fire_is_its_measured_rate(self):
        result = self.clean()
        result["cases"][2]["arms"]["with"][0]["graders"][1]["passed"] = False
        path = self.write(result)
        proc = self.run_script(path, "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        proc = self.run_script(
            path, "--runs", "1", "--measured-fire", "noise-before-gain"
        )
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check skill fired: WARN", proc.stdout)
        self.assertIn(
            "  measured: case noise-before-gain fired in 0 of 1 with-arm run\n",
            proc.stdout,
        )
        self.assertIn("measured cases fired in 0 of 1", proc.stdout)
        self.assertNotIn("invocation probes", proc.stdout)
        self.assertNotIn("unfired:", proc.stdout)

    def test_measured_fire_leaves_other_unfired_cases_invalid(self):
        result = self.clean()
        result["cases"][1]["arms"]["with"][0]["graders"][1]["passed"] = False
        result["cases"][2]["arms"]["with"][0]["graders"][1]["passed"] = False
        proc = self.run_script(
            self.write(result), "--runs", "1", "--measured-fire", "noise-before-gain"
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  unfired: case measurable-criterion, with-arm run 1", proc.stdout
        )
        self.assertNotIn("unfired: case noise-before-gain", proc.stdout)

    def test_an_unfired_case_beside_an_unfired_probe_is_still_invalid(self):
        result = self.clean()
        result["cases"][1]["arms"]["with"][0]["graders"][1]["passed"] = False
        result["cases"][2]["arms"]["with"][0]["graders"][1]["passed"] = False
        (self.dir / "suite" / result["cases"][2]["dir"] / "prompt.md").write_text(
            "---\ndescription: d\ntags: [invocation-probe, train]\n---\n\nQ\n",
            encoding="utf-8",
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check skill fired: FAIL (1 of 1 with-arm runs", proc.stdout)
        self.assertIn(
            "  unfired: case measurable-criterion, with-arm run 1", proc.stdout
        )
        self.assertIn(
            "  measured: case noise-before-gain fired in 0 of 1 with-arm run\n",
            proc.stdout,
        )
        self.assertNotIn("unfired: case noise-before-gain", proc.stdout)

    def probe_with_tools(self, tools, tags="tags: [invocation-probe, train]"):
        """Case noise-before-gain, its prompt.md carrying tags, whose with-arm run's
        init line lists tools: the session's callable tools as the trace records them."""
        result = self.clean()
        case = result["cases"][2]
        (self.dir / "suite" / case["dir"] / "prompt.md").write_text(
            f"---\ndescription: d\n{tags}\n---\n\nQ\n", encoding="utf-8"
        )
        trace = self.dir / "tools.jsonl"
        trace.write_text(
            json.dumps(
                {
                    "type": "system",
                    "subtype": "init",
                    "model": "claude-opus-5-5",
                    "tools": tools,
                }
            )
            + "\n"
            + json.dumps({"type": "result", "subtype": "success", "is_error": False})
            + "\n",
            encoding="utf-8",
        )
        path = self.write(result)
        data = load(path)
        data["cases"][2]["arms"]["with"][0]["tracePath"] = str(trace)
        path.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(path, "--runs", "1")

    def test_a_probe_run_that_could_search_or_dispatch_warns_with_the_run_line(self):
        proc = self.probe_with_tools(
            ["Task", "Glob", "Grep", "Read", "Skill", "TaskStop", "ToolSearch"]
        )
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check probe tools: WARN (1 run of invocation-probe cases", proc.stdout
        )
        self.assertIn("--disallow-tools Read Glob Grep Agent", proc.stdout)
        self.assertIn(
            "  Task, Glob, Grep, Read: 1 run, first case noise-before-gain, with-arm run 1\n",
            proc.stdout,
        )

    def test_a_probe_run_with_only_skill_passes_probe_tools(self):
        proc = self.probe_with_tools(["Bash", "Skill", "TaskStop", "ToolSearch"])
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check probe tools: PASS", proc.stdout)

    def probe_unread(self, arms, missing_trace):
        """Case noise-before-gain tagged invocation-probe, whose runs in arms have
        either no trace file or an init line with no tools list."""
        result = self.clean()
        case = result["cases"][2]
        (self.dir / "suite" / case["dir"] / "prompt.md").write_text(
            "---\ndescription: d\ntags: [invocation-probe, train]\n---\n\nQ\n",
            encoding="utf-8",
        )
        trace = self.dir / "no-tools.jsonl"
        if not missing_trace:
            trace.write_text(
                json.dumps(
                    {"type": "system", "subtype": "init", "model": "claude-opus-5-5"}
                )
                + "\n"
                + json.dumps(
                    {"type": "result", "subtype": "success", "is_error": False}
                )
                + "\n",
                encoding="utf-8",
            )
        path = self.write(result)
        data = load(path)
        for arm in arms:
            data["cases"][2]["arms"][arm][0]["tracePath"] = str(trace)
        path.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(path, "--runs", "1"), trace

    def test_a_probe_run_with_no_trace_warns_and_names_it(self):
        proc, trace = self.probe_unread(["with"], missing_trace=True)
        self.assertIn(
            "check probe tools: WARN (1 probe run with no readable init tools list)",
            proc.stdout,
        )
        self.assertIn(
            f"  case noise-before-gain, with-arm run 1: no init tools list ({trace})",
            proc.stdout,
        )
        self.assertIn(
            "permission denials, probe tools and the trace model are", proc.stdout
        )

    def test_probe_runs_with_no_init_tools_list_are_unchecked_and_invalid(self):
        proc, _ = self.probe_unread(["with", "without"], missing_trace=False)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check probe tools: UNCHECKED (no invocation-probe run's init tools list"
            " could be read)",
            proc.stdout,
        )
        self.assertIn(
            "probe tools unchecked in 2 runs with no readable init tools list",
            proc.stdout.splitlines()[-1],
        )

    def test_one_probe_run_with_no_init_tools_list_warns(self):
        proc, _ = self.probe_unread(["with"], missing_trace=False)
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check probe tools: WARN (1 probe run with no readable", proc.stdout
        )
        self.assertIn("probe tools unread in 1 run", proc.stdout.splitlines()[-1])

    def test_a_case_outside_the_probes_may_search(self):
        proc = self.probe_with_tools(
            ["Task", "Glob", "Grep", "Read", "Skill"], tags="tags: [knowledge]"
        )
        self.assertIn("check probe tools: PASS", proc.stdout)

    def plugin_load(self, plugins, errors=None, init_plugins=True):
        """The clean result with one suite plugin whose plugin.json names it
        playgrounds, every with-arm run's init line listing plugins as loaded
        and errors, unless None, as its plugin_errors; with init_plugins False,
        the init line carries no plugins list."""
        result = self.clean()
        manifest = self.dir / "playgrounds-dir" / ".claude-plugin" / "plugin.json"
        manifest.parent.mkdir(parents=True, exist_ok=True)
        manifest.write_text(json.dumps({"name": "playgrounds"}), encoding="utf-8")
        result["suite"]["plugins"] = [{"path": str(manifest.parent.parent)}]
        init = {
            "type": "system",
            "subtype": "init",
            "model": "claude-opus-5-5",
            "tools": ["Skill"],
        }
        if init_plugins:
            init["plugins"] = plugins
        if errors is not None:
            init["plugin_errors"] = errors
        trace = self.dir / "plugins.jsonl"
        trace.write_text(
            json.dumps(init)
            + "\n"
            + json.dumps({"type": "result", "subtype": "success", "is_error": False})
            + "\n",
            encoding="utf-8",
        )
        path = self.write(result)
        data = load(path)
        for case in data["cases"]:
            case["arms"]["with"][0]["tracePath"] = str(trace)
        path.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(path, "--runs", "1"), trace

    UNSATISFIED: ClassVar[dict[str, str]] = {
        "plugin": "playgrounds@inline",
        "type": "dependency-unsatisfied",
        "message": "playground@claude-plugins-official is not installed",
    }

    def test_a_with_run_whose_plugin_failed_to_load_is_invalid(self):
        proc, trace = self.plugin_load(
            [{"name": "other", "path": "/x"}], [self.UNSATISFIED]
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check plugins loaded: FAIL (the plugin under test did not load in 3 with-arm runs)",
            proc.stdout,
        )
        self.assertIn(
            "  case measurable-criterion, with-arm run 1: plugin playgrounds failed to"
            " load: dependency-unsatisfied: playground@claude-plugins-official is not"
            f" installed ({trace})",
            proc.stdout,
        )
        self.assertIn(
            "the plugin under test did not load in 3 with-arm runs:"
            " playgrounds (dependency-unsatisfied)",
            proc.stdout.splitlines()[-1],
        )

    def test_a_with_run_missing_its_plugin_is_invalid(self):
        for errors in (
            None,
            [],
            [dict(self.UNSATISFIED, plugin="playground@claude-plugins-official")],
        ):
            with self.subTest(errors=errors):
                proc, _ = self.plugin_load([{"name": "other", "path": "/x"}], errors)
                self.assert_verdict(proc, "INVALID", 1)
                self.assertIn(
                    "case measurable-criterion, with-arm run 1: plugin playgrounds is not"
                    " among the loaded plugins",
                    proc.stdout,
                )
                verdict = proc.stdout.splitlines()[-1]
                if errors:
                    self.assertIn(
                        "; plugin_errors: playground@claude-plugins-official"
                        " dependency-unsatisfied: playground@claude-plugins-official"
                        " is not installed (",
                        proc.stdout,
                    )
                    self.assertIn(
                        "playgrounds (not loaded; plugin_errors:"
                        " playground@claude-plugins-official dependency-unsatisfied)",
                        verdict,
                    )
                else:
                    self.assertIn("playgrounds (not loaded)", verdict)

    def test_a_with_run_that_loaded_its_plugin_passes(self):
        other_error = dict(self.UNSATISFIED, plugin="unrelated@market")
        for errors in (None, [other_error]):
            with self.subTest(errors=errors):
                proc, _ = self.plugin_load(
                    [{"name": "playgrounds@inline", "path": "/sandbox/playgrounds"}],
                    errors,
                )
                self.assert_verdict(proc, "VALID", 0)
                self.assertIn(
                    "check plugins loaded: PASS (every with-arm run loaded playgrounds)",
                    proc.stdout,
                )

    def test_a_case_helper_plugin_is_checked_only_in_its_own_case(self):
        result = self.clean()
        helper = self.dir / "suite" / "evals" / "measurable-criterion" / "helper"
        (helper / ".claude-plugin").mkdir(parents=True)
        (helper / ".claude-plugin" / "plugin.json").write_text(
            json.dumps({"name": "helper"}), encoding="utf-8"
        )
        result["suite"]["plugins"] = [
            {"path": "/sandbox/playgrounds"},
            {"path": str(helper)},
        ]
        base = {"name": "playgrounds@inline", "path": "/sandbox/playgrounds"}
        own = {"name": "helper@inline", "path": str(helper)}

        def trace(name, plugins):
            path = self.dir / name
            path.write_text(
                json.dumps(
                    {
                        "type": "system",
                        "subtype": "init",
                        "model": "claude-opus-5-5",
                        "tools": ["Skill"],
                        "plugins": plugins,
                    }
                )
                + "\n"
                + json.dumps(
                    {"type": "result", "subtype": "success", "is_error": False}
                )
                + "\n",
                encoding="utf-8",
            )
            return str(path)

        without_helper, with_helper = (
            trace("bare.jsonl", [base]),
            trace("own.jsonl", [base, own]),
        )
        for helper_trace, verdict in (
            (with_helper, "VALID"),
            (without_helper, "INVALID"),
        ):
            with self.subTest(verdict=verdict):
                data = load(self.write(result))
                for case in data["cases"]:
                    case["arms"]["with"][0]["tracePath"] = (
                        helper_trace
                        if case["name"] == "measurable-criterion"
                        else without_helper
                    )
                path = self.dir / "aggregate-result.json"
                path.write_text(json.dumps(data), encoding="utf-8")
                proc = self.run_script(path, "--runs", "1")
                self.assert_verdict(proc, verdict, 0 if verdict == "VALID" else 1)
                lines = [x for x in proc.stdout.splitlines() if "is not among" in x]
                if verdict == "VALID":
                    self.assertEqual(lines, [])
                else:
                    self.assertEqual(
                        lines,
                        [
                            "  case measurable-criterion, with-arm run 1: plugin helper is not"
                            f" among the loaded plugins ({without_helper})"
                        ],
                    )

    def test_a_suite_with_no_plugins_passes_plugins_loaded(self):
        proc = self.run_script(self.write(self.clean()), "--runs", "1")
        self.assertIn("check plugins loaded: PASS (no suite.plugins entry", proc.stdout)

    def test_a_with_run_with_no_init_plugins_list_warns(self):
        proc, trace = self.plugin_load([], init_plugins=False)
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn(
            "check plugins loaded: WARN (3 with-arm runs with no readable init plugins list)",
            proc.stdout,
        )
        self.assertIn(
            f"  case measurable-criterion, with-arm run 1: no init plugins list ({trace})",
            proc.stdout,
        )

    def capped_probe(
        self,
        tool="Skill",
        error="exit 1: Reached maximum number of turns (8)",
        trace_error="Reached maximum number of turns (8)",
        tags="tags: [invocation-probe, train]",
        graded=None,
    ):
        """A no-trigger case whose with-arm run made one tool call and then ended
        in error, its prompt.md carrying tags."""
        result = self.clean()
        case = result["cases"][0]
        (self.dir / "suite" / case["dir"] / "prompt.md").write_text(
            f"---\ndescription: invocation probe x\n{tags}\nmax_turns: 8\n---\n\nQ\n",
            encoding="utf-8",
        )
        call = {"skill": "evals:methodology"} if tool == "Skill" else {"file_path": "x"}
        trace = self.dir / "capped.jsonl"
        trace.write_text(
            '{"type":"system","subtype":"init","model":"claude-opus-5-5","tools":["Skill"]}\n'
            + json.dumps(
                {
                    "type": "assistant",
                    "message": {
                        "content": [
                            {
                                "type": "tool_use",
                                "id": "c1",
                                "name": tool,
                                "input": call,
                            }
                        ]
                    },
                }
            )
            + "\n"
            + json.dumps(
                {
                    "type": "user",
                    "message": {
                        "content": [
                            {
                                "type": "tool_result",
                                "tool_use_id": "c1",
                                "content": "ok",
                            }
                        ]
                    },
                }
            )
            + "\n"
            + json.dumps(
                {
                    "type": "result",
                    "subtype": "error_max_turns",
                    "is_error": True,
                    "errors": trace_error
                    if isinstance(trace_error, list)
                    else [trace_error],
                }
            )
            + "\n",
            encoding="utf-8",
        )
        path = self.write(result)
        data = load(path)
        graded = tool == "Skill" if graded is None else graded
        data["cases"][0]["arms"]["with"][0].update(
            tracePath=str(trace),
            error=error,
            turns=9,
            graders=[
                {"name": "names-conftest", "passed": True},
                {"name": "no-skill-fired", "passed": not graded},
            ],
        )
        path.write_text(json.dumps(data), encoding="utf-8")
        return self.run_script(path, "--runs", "1")

    def test_a_probe_capped_at_max_turns_after_its_skill_call_is_a_warning(self):
        proc = self.capped_probe()
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check run errors: WARN", proc.stdout)
        self.assertIn(
            "  case control-no-trigger, with-arm run 1: error exit 1: Reached maximum",
            proc.stdout,
        )

    def test_a_probe_capped_at_max_turns_with_no_skill_call_is_invalid(self):
        proc = self.capped_probe(tool="Read")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check run errors: FAIL", proc.stdout)

    def test_a_probe_with_another_error_is_invalid(self):
        proc = self.capped_probe(error="rate limited", trace_error="rate limited")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check run errors: FAIL", proc.stdout)
        self.assertNotIn("capped at max turns", proc.stdout)
        proc = self.capped_probe(trace_error="API error")
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_probe_capped_after_calling_another_skill_is_invalid(self):
        proc = self.capped_probe(graded=False)
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check run errors: FAIL", proc.stdout)

    def test_a_turn_cap_inside_another_run_error_is_invalid(self):
        proc = self.capped_probe(
            error="API error after Reached maximum number of turns (8)"
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check run errors: FAIL", proc.stdout)

    def test_a_turn_cap_beside_another_trace_error_is_invalid(self):
        proc = self.capped_probe(
            trace_error=["Reached maximum number of turns (8)", "API error: overloaded"]
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check run errors: FAIL", proc.stdout)

    def test_a_non_probe_capped_at_max_turns_after_a_skill_call_is_invalid(self):
        proc = self.capped_probe(tags="tags: [knowledge]")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "check run errors: FAIL (2 run errors, 1 run capped at max turns)",
            proc.stdout,
        )
        self.assertIn("; capped at max turns", proc.stdout)

    def suite_with_guard(self, case: int, guard_match: str) -> dict[str, Any]:
        """Give a case a max-0 Skill guard whose input_match is read from its grader file."""
        result = self.clean()
        case_result = result["cases"][case]
        case_result["dir"] = "evals/" + case_result["name"]
        case_result["graders"].insert(
            0,
            {
                "name": "guard",
                "type": "tool_used",
                "config": {"tool": "Skill", "min": 0, "max": 0},
            },
        )
        result["suite"]["root"] = "suite"
        suite = self.dir / "suite"
        (suite / "skills" / "methodology").mkdir(parents=True)
        graders = suite / case_result["dir"] / "graders"
        graders.mkdir(parents=True)
        (graders / "guard.md").write_text(
            f"---\ntype: tool_used\ntool: Skill\ninput_match: {json.dumps(guard_match)}\nmin: 0\nmax: 0\n---\n",
            encoding="utf-8",
        )
        return result

    def test_a_should_trigger_case_with_a_guard_on_another_skill_is_not_exempt(self):
        result = self.suite_with_guard(2, '"skill"\\s*:\\s*"claude-api".*build-eval')
        result["cases"][2]["arms"]["with"][0]["graders"][1]["passed"] = False
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)
        self.assertNotIn("control-no-trigger, noise-before-gain", proc.stdout)

    def test_a_case_with_a_guard_on_its_own_skills_and_no_min_grader_is_exempt(self):
        result = self.suite_with_guard(0, '"skill"\\s*:\\s*"(?:evals:)?methodology"')
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("exempt as no-trigger controls: control-no-trigger", proc.stdout)

    def test_a_required_call_to_another_plugins_skill_is_not_the_fired_check(self):
        result = self.suite_with_guard(2, '"skill"\\s*:\\s*"claude-api"')
        case = result["cases"][2]
        case["graders"][0] = {
            "name": "guard",
            "type": "tool_used",
            "config": {
                "tool": "Skill",
                "min": 1,
                "input_match": '"skill"\\s*:\\s*"architecture:adr"',
            },
        }
        case["arms"]["with"][0]["graders"].append({"name": "guard", "passed": False})
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertNotIn("unfired:", proc.stdout)

    def slash_dispatch(
        self,
        skills: list[str] | str | None,
        match: str = '"skill"\\s*:\\s*"(?:suite:)?other"',
        trace_lines: str = "",
        own: bool | None = None,
        prompt: str = "/suite:methodology check this",
    ) -> dict[str, Any]:
        """Case 2 slash-invokes suite:methodology (or runs the given prompt) and requires a Skill call
        matching the given input match (by default one to suite:other), which
        its with-arm run missed. The run's trace is the recorded
        slash-invoked.jsonl, its init line listing the given skills (None keeps
        the recorded suite:methodology and suite:other), with the given trace
        lines after that init line. With own set, the case also requires a
        Skill call to suite:methodology, whose result is own."""
        result = self.suite_with_guard(2, '"skill"\\s*:\\s*"claude-api"')
        (self.dir / "suite" / "skills" / "other").mkdir(parents=True)
        case = result["cases"][2]
        case["promptMarkdown"] = prompt
        case["graders"] = [
            {
                "name": "dispatched",
                "type": "tool_used",
                "config": {
                    "tool": "Skill",
                    "min": 1,
                    "input_match": match,
                },
            }
        ]
        recorded = (TRACES / "slash-invoked.jsonl").read_text(encoding="utf-8")
        init, *rest = recorded.splitlines(keepends=True)
        trace = self.dir / "slash.jsonl"
        trace.write_text(
            (
                init
                if skills is None
                else json.dumps({**json.loads(init), "skills": skills}) + "\n"
            )
            + trace_lines
            + "".join(rest),
            encoding="utf-8",
        )
        run = case["arms"]["with"][0]
        run["graders"] = [{"name": "dispatched", "passed": False}]
        if own is not None:
            case["graders"].append(
                {
                    "name": "own",
                    "type": "tool_used",
                    "config": {
                        "tool": "Skill",
                        "min": 1,
                        "input_match": '"skill"\\s*:\\s*"(?:suite:)?methodology"',
                    },
                }
            )
            run["graders"].append({"name": "own", "passed": own})
        run["tracePath"] = str(trace)
        return result

    def test_a_missed_same_plugin_dispatch_after_the_slash_skill_fired_is_not_unfired(
        self,
    ):
        result = self.slash_dispatch(None)
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_missed_same_plugin_dispatch_when_the_init_line_lacks_the_slash_skill_is_unfired(
        self,
    ):
        result = self.slash_dispatch(["suite:other"])
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_is_exempt_only_in_the_run_that_lists_the_slash_skill(
        self,
    ):
        result = self.slash_dispatch(None)
        for case in result["cases"]:
            for rows in case["arms"].values():
                rows.append(copy.deepcopy(rows[0]))
        recorded = (self.dir / "slash.jsonl").read_text(encoding="utf-8")
        init, *rest = recorded.splitlines(keepends=True)
        unlisted = self.dir / "unlisted.jsonl"
        unlisted.write_text(
            json.dumps({**json.loads(init), "skills": ["suite:other"]})
            + "\n"
            + "".join(rest),
            encoding="utf-8",
        )
        result["cases"][2]["arms"]["with"][1]["tracePath"] = str(unlisted)
        proc = self.run_script(self.write(result), "--runs", "2")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 2", proc.stdout)
        self.assertNotIn("case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_when_the_init_line_has_no_skills_key_is_unfired(self):
        result = self.slash_dispatch(None)
        trace = self.dir / "slash.jsonl"
        init, *rest = trace.read_text(encoding="utf-8").splitlines(keepends=True)
        event = json.loads(init)
        del event["skills"]
        trace.write_text(json.dumps(event) + "\n" + "".join(rest), encoding="utf-8")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_when_the_init_line_lists_only_a_longer_skill_name_is_unfired(
        self,
    ):
        result = self.slash_dispatch(["suite:methodology-extra", "suite:other"])
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_when_the_plugin_has_no_skills_directory_is_unfired(self):
        result = self.slash_dispatch(None)
        suite = self.dir / "suite"
        (suite / "skills").rename(suite / "moved")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_when_the_init_line_skills_is_a_string_is_unfired(self):
        result = self.slash_dispatch("suite:methodology")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_after_a_slash_skill_of_a_plugin_sharing_the_name_prefix_is_unfired(
        self,
    ):
        result = self.slash_dispatch(
            ["suite-extra:x", "suite:other"], prompt="/suite-extra:x check this"
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_after_another_plugins_slash_skill_is_unfired(self):
        result = self.slash_dispatch(
            ["claude-api:x", "suite:other"], prompt="/claude-api:x check this"
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_after_a_slash_skill_mid_prompt_is_unfired(self):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            prompt="please run /suite:methodology",
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_dispatch_after_a_slash_token_running_past_the_skill_is_unfired(
        self,
    ):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            prompt="/suite:methodology/x check this",
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_to_the_slash_skill_with_no_args_is_unfired(self):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            '"skill"\\s*:\\s*"suite:methodology"}|"skill"\\s*:\\s*"suite:other"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_to_the_slash_skill_with_empty_args_is_unfired(self):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            '"skill"\\s*:\\s*"suite:methodology",\\s*"args"\\s*:\\s*""}'
            '|"skill"\\s*:\\s*"suite:other"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_to_the_slash_skill_itself_in_compact_json_is_unfired(
        self,
    ):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            '"skill":"(?:suite:)?(?:methodology|other)"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    OUTSIDE = '"skill"\\s*:\\s*"claude-api"'

    def skill_call(self, called: object, error: str | None = "") -> str:
        """The recorded Skill call of skill-launched.jsonl, made to the called
        skill, with its recorded success, the recorded error in the trace named
        by error, or no result (None)."""
        launched = (TRACES / "skill-launched.jsonl").read_text(encoding="utf-8")
        call, success = map(json.loads, launched.splitlines())
        call["message"]["content"][0]["input"]["skill"] = called
        if error is None:
            return json.dumps(call) + "\n"
        if error:
            lines = (TRACES / error).read_text(encoding="utf-8").splitlines()
            answer = next(line for line in lines if '"tool_result"' in line)
            return json.dumps(call) + "\n" + answer + "\n"
        success["message"]["content"][0]["content"] = f"Launching skill: {called}"
        success["tool_use_result"]["commandName"] = called
        return json.dumps(call) + "\n" + json.dumps(success) + "\n"

    def outside_run(
        self,
        match: str = OUTSIDE,
        *,
        passed: bool | None,
        prompt: str = "check this",
        skills: list[str] | None = None,
        trace: str = "",
    ) -> subprocess.CompletedProcess[str]:
        """slash_dispatch with the given required Skill grader result."""
        result = self.slash_dispatch(skills, match, trace_lines=trace, prompt=prompt)
        result["cases"][2]["arms"]["with"][0]["graders"][0]["passed"] = passed
        return self.run_script(self.write(result), "--runs", "1")

    def expect_unfired(self, proc: subprocess.CompletedProcess[str]) -> None:
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def expect_fired(self, proc: subprocess.CompletedProcess[str]) -> None:
        self.assertNotIn("unfired:", proc.stdout)
        self.assertIn("check skill fired: PASS", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_missed_call_to_an_outside_skill_after_the_slash_skill_fired_is_fired(
        self,
    ):
        for match in (
            self.OUTSIDE,
            '^(?=.*"skill"\\s*:\\s*"claude-api")(?=.*"args"\\s*:\\s*"x)',
            'audit-sessions"\\s*,\\s*"args"\\s*:\\s*"excerpts-only\\b',
            'work-items:track"\\s*,\\s*"args"\\s*:\\s*"[^\\n]*--history',
            '"skill"\\s*:\\s*"[^"]*do-your-research"',
        ):
            with self.subTest(match=match):
                self.setUp()
                self.expect_fired(
                    self.outside_run(
                        match, passed=False, prompt="/suite:methodology check this"
                    )
                )

    def test_a_call_to_an_outside_skill_is_unfired_when_the_slash_skill_did_not_load(
        self,
    ):
        for passed in (True, False):
            with self.subTest(passed=passed):
                self.setUp()
                self.expect_unfired(
                    self.outside_run(
                        passed=passed,
                        prompt="/suite:methodology check this",
                        skills=["suite:other"],
                        trace=self.skill_call("suite:methodology"),
                    )
                )

    def test_a_passed_call_to_an_outside_skill_does_not_prove_the_plugin_fired(self):
        for called in (None, "claude-api", "other-plugin:methodology"):
            with self.subTest(called=called):
                self.setUp()
                trace = self.skill_call(called) if called else ""
                self.expect_unfired(self.outside_run(passed=True, trace=trace))

    def test_a_call_to_the_plugins_skill_beside_an_outside_grader_is_fired(self):
        for called in ("suite:methodology", "methodology", "/suite:other", "/other"):
            with self.subTest(called=called):
                self.setUp()
                trace = self.skill_call(called)
                self.expect_fired(self.outside_run(passed=True, trace=trace))

    def test_a_missed_outside_call_without_a_slash_command_is_unfired(self):
        trace = self.skill_call("suite:methodology")
        self.expect_unfired(self.outside_run(passed=False, trace=trace))

    def test_a_call_that_did_not_run_the_plugins_skill_is_unfired(self):
        for label, called, error in (
            ("failed pre-computed command", "suite:methodology", "IF6xuu.jsonl"),
            ("unknown skill", "suite:methodology", "skill-unknown.jsonl"),
            ("no result", "suite:methodology", None),
            ("not a name", ["suite:methodology"], ""),
        ):
            with self.subTest(label):
                self.setUp()
                trace = self.skill_call(called, error)
                self.expect_unfired(self.outside_run(passed=True, trace=trace))

    def test_a_passed_dispatch_does_not_excuse_an_outside_miss_when_the_slash_skill_did_not_load(
        self,
    ):
        trace = self.skill_call("suite:other")
        result = self.slash_dispatch(["suite:other"], trace_lines=trace)
        case = result["cases"][2]
        outside = {"tool": "Skill", "min": 1, "input_match": self.OUTSIDE}
        case["graders"].append(
            {"name": "outside", "type": "tool_used", "config": outside}
        )
        case["arms"]["with"][0]["graders"] = [
            {"name": "dispatched", "passed": True},
            {"name": "outside", "passed": False},
        ]
        self.expect_unfired(self.run_script(self.write(result), "--runs", "1"))

    def test_an_ungraded_call_to_an_outside_skill_is_unfired(self):
        self.expect_unfired(
            self.outside_run(passed=None, prompt="/suite:methodology check this")
        )

    def test_a_missed_call_the_rule_cannot_place_outside_stays_the_fired_check(self):
        for match in (
            'methodology","args":"audit src"',
            '"skill":"suite:methodology"(?:,"args":"\\s*")?\\}',
            '^(?=.*"skill"\\s*:\\s*"(?:suite:)?methodology")(?=.*"args"\\s*:\\s*"7)',
            '^(?=.*"skill"\\s*:\\s*"(?:suite:)?methodology")(?=.*(?:debt|baseline))',
            '"skill":"(?:claude-api|methodology)","args":"deep"',
            '"skill":"meth\\w+","args":"deep"',
            '"skill":"claude-api"|methodology","args":"deep"',
            'claude-api","args":"x"|methodology","args":"deep"',
            'ology","args":"deep"',
            '"skill"\\s*:\\s*"(?:suite:)?methodology.*deep"',
            '"skill"\\s*:\\s*"(?:suite:)?methodology[^}]*deep"',
            '"skill":"suite:other.*deep"',
            '"skill":"meth"?odology","args":"deep"',
            '"skill":"(?:suite:)?absent"',
            '"skill"\\s*:\\s*"suite:absent"',
            '"skill":"claude-api|ology","args":"deep"',
            'skill\\W+methodology","args":"deep"',
            '[^:]methodology","args":"deep"',
            'suite:absent","args":"deep"',
            "mode:deep",
            '"skill":"claude-api|deep"',
            '"skill":"claude-api"(',
            '"skill":"/methodology"',
            '"skill":"(?:suite|other):absent"',
            "work-items:track[^\\n]*--history",
            "suite:absent",
            '"skill":"(claude-api","args":"x")',
            '"args":"deep"',
            "do-your-research",
            "at 10:30",
        ):
            with self.subTest(match=match):
                self.setUp()
                self.expect_unfired(
                    self.outside_run(
                        match, passed=False, prompt="/suite:methodology check this"
                    )
                )

    def test_a_missed_outside_call_in_a_case_forbidding_the_plugins_skill_is_unfired(
        self,
    ):
        for match in (
            '"skill": "suite:other"',
            '"skill":"suite:other"',
            '"skill":"suite:other","args":"deep"',
        ):
            with self.subTest(match=match):
                self.setUp()
                result = self.slash_dispatch(None, self.OUTSIDE)
                guard = {"tool": "Skill", "max": 0, "input_match": match}
                result["cases"][2]["graders"].append(
                    {"name": "never", "type": "tool_used", "config": guard}
                )
                self.expect_unfired(self.run_script(self.write(result), "--runs", "1"))

    def test_a_missed_outside_call_beside_a_passed_own_call_is_fired(self):
        result = self.slash_dispatch(None, self.OUTSIDE, own=True)
        self.expect_fired(self.run_script(self.write(result), "--runs", "1"))

    def test_an_outside_call_beside_a_passed_grader_needs_the_plugins_skill(self):
        own = '"skill"\\s*:\\s*"(?:suite:)?methodology"'
        for match, called, error, passed, expect in (
            (own, "suite:methodology", "", True, self.expect_fired),
            (own, "suite:methodology", "", False, self.expect_unfired),
            (
                own,
                "suite:methodology",
                "skill-unknown.jsonl",
                True,
                self.expect_unfired,
            ),
            (None, "claude-api", "", True, self.expect_unfired),
            ("claude-api", "claude-api", "", True, self.expect_unfired),
        ):
            with self.subTest(match=match, error=error, passed=passed):
                self.setUp()
                result = self.slash_dispatch(
                    None,
                    self.OUTSIDE,
                    trace_lines=self.skill_call(called, error),
                    own=True,
                    prompt="check this",
                )
                case = result["cases"][2]
                case["graders"][1]["config"]["input_match"] = match
                case["arms"]["with"][0]["graders"][0]["passed"] = passed
                proc = self.run_script(self.write(result), "--runs", "1")
                self.assertEqual(
                    proc.returncode, 0 if expect == self.expect_fired else 1
                )
                expect(proc)

    def test_a_short_name_listed_as_another_skill_is_not_the_plugins_skill(self):
        skills = ["methodology", "suite:methodology"]
        for called, expect in (
            ("methodology", self.expect_unfired),
            ("/methodology", self.expect_unfired),
            ("suite:methodology", self.expect_fired),
            ("/suite:methodology", self.expect_fired),
        ):
            with self.subTest(called=called):
                self.setUp()
                trace = self.skill_call(called)
                proc = self.outside_run(passed=True, skills=skills, trace=trace)
                self.assertEqual(
                    proc.returncode, 0 if expect == self.expect_fired else 1
                )
                expect(proc)

    def test_a_run_missing_its_only_outside_result_is_unchecked(self):
        result = self.slash_dispatch(None, self.OUTSIDE)
        result["cases"][2]["arms"]["with"][0]["graders"] = []
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertIn("no skill-fired grader result", proc.stdout)
        self.assert_verdict(proc, "INVALID", 1)

    def test_a_missed_own_call_beside_a_passed_outside_call_is_unfired(self):
        result = self.slash_dispatch(None, self.OUTSIDE, own=False)
        result["cases"][2]["arms"]["with"][0]["graders"][0]["passed"] = True
        self.expect_unfired(self.run_script(self.write(result), "--runs", "1"))

    def test_a_missed_same_plugin_dispatch_after_the_slash_skill_load_failed_is_unfired(
        self,
    ):
        stderr = (
            '<local-command-stderr>Shell command failed for pattern "!`echo ok`":'
            " [stderr]</local-command-stderr>"
        )
        line = json.dumps(
            {"type": "user", "message": {"role": "user", "content": stderr}}
        )
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"], trace_lines=line + "\n"
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_own_skill_call_beside_an_exempt_dispatch_is_unfired(self):
        result = self.slash_dispatch(["suite:methodology", "suite:other"], own=False)
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_passed_own_skill_call_beside_an_exempt_dispatch_is_not_unfired(self):
        result = self.slash_dispatch(["suite:methodology", "suite:other"], own=True)
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_dispatch_forwarding_the_slash_args_after_the_slash_skill_fired_is_not_unfired(
        self,
    ):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            'other","args":"check this"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_dispatch_bound_to_other_args_after_the_slash_skill_fired_is_unfired(
        self,
    ):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            'other","args":"something else"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_with_no_input_match_after_the_slash_skill_fired_is_unfired(
        self,
    ):
        result = self.slash_dispatch(["suite:methodology", "suite:other"])
        del result["cases"][2]["graders"][0]["config"]["input_match"]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_with_an_invalid_input_match_after_the_slash_skill_fired_is_unfired(
        self,
    ):
        result = self.slash_dispatch(["suite:methodology", "suite:other"], "(")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_naming_the_slash_skill_with_spaced_json_is_unfired(self):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            '"skill": "suite:methodology"|"skill":"suite:other"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_naming_the_slash_skill_by_short_name_is_unfired(self):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"],
            '"skill":"(?:methodology|suite:other)"',
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_compact_json_dispatch_after_the_slash_skill_fired_is_not_unfired(
        self,
    ):
        result = self.slash_dispatch(
            ["suite:methodology", "suite:other"], '"skill":"(?:suite:)?other"'
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_dispatch_matching_one_form_of_the_other_skills_call_is_not_unfired(self):
        for form, match in (
            ("full name", '"skill":"suite:other"'),
            ("short name", '"skill":"other"'),
            ("slash form", '"skill":"/suite:other"'),
            ("no args", '"skill":"suite:other"}'),
            ("empty args", '"skill":"suite:other","args":""}'),
            ("slash args", '"skill":"suite:other","args":"check this"}'),
            ("spaced JSON", '"skill": "suite:other"'),
        ):
            with self.subTest(form):
                self.setUp()
                proc = self.run_script(
                    self.write(self.slash_dispatch(None, match)), "--runs", "1"
                )
                self.assertNotIn("unfired:", proc.stdout)
                self.assert_verdict(proc, "VALID", 0)

    def test_a_slash_fired_run_with_no_grader_results_is_unchecked(self):
        result = self.slash_dispatch(None)
        result["cases"][2]["arms"]["with"][0]["graders"] = []
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check skill fired: UNCHECKED", proc.stdout)
        self.assertIn(
            "case noise-before-gain, with-arm run 1: no skill-fired grader result",
            proc.stdout,
        )

    def two_dispatches(
        self, rows: list[dict[str, Any]]
    ) -> subprocess.CompletedProcess[str]:
        """slash_dispatch with a second dispatch grader, to suite:third, and the
        given grader rows."""
        result = self.slash_dispatch(None)
        (self.dir / "suite" / "skills" / "third").mkdir(parents=True)
        case = result["cases"][2]
        case["graders"].append(
            {
                "name": "third",
                "type": "tool_used",
                "config": {
                    "tool": "Skill",
                    "min": 1,
                    "input_match": '"skill"\\s*:\\s*"(?:suite:)?third"',
                },
            }
        )
        case["arms"]["with"][0]["graders"] = rows
        return self.run_script(self.write(result), "--runs", "1")

    def test_a_slash_fired_run_missing_its_own_call_result_is_unchecked(self):
        result = self.slash_dispatch(None, own=True)
        del result["cases"][2]["arms"]["with"][0]["graders"][1]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check skill fired: UNCHECKED", proc.stdout)
        self.assertIn(
            "case noise-before-gain, with-arm run 1: no skill-fired grader result",
            proc.stdout,
        )

    def test_a_slash_fired_run_missing_one_dispatch_result_is_unchecked(self):
        proc = self.two_dispatches([{"name": "dispatched", "passed": False}])
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check skill fired: UNCHECKED", proc.stdout)
        self.assertIn(
            "case noise-before-gain, with-arm run 1: no skill-fired grader result",
            proc.stdout,
        )

    def test_a_slash_fired_run_with_both_dispatch_results_is_fired(self):
        proc = self.two_dispatches(
            [
                {"name": "dispatched", "passed": False},
                {"name": "third", "passed": False},
            ]
        )
        self.assertNotIn("unfired:", proc.stdout)
        self.assertIn("check skill fired: PASS", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_slash_fired_run_with_one_failed_and_one_null_dispatch_is_unfired(self):
        proc = self.two_dispatches(
            [
                {"name": "dispatched", "passed": False},
                {"name": "third", "passed": None},
            ]
        )
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def ungraded(self, row: dict[str, Any]) -> subprocess.CompletedProcess[str]:
        result = self.slash_dispatch(None)
        result["cases"][2]["arms"]["with"][0]["graders"] = [row]
        return self.run_script(self.write(result), "--runs", "1")

    def test_a_slash_fired_run_with_a_null_dispatch_result_is_unfired(self):
        proc = self.ungraded({"name": "dispatched", "passed": None})
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_slash_fired_run_with_a_string_dispatch_result_is_unfired(self):
        proc = self.ungraded({"name": "dispatched", "passed": "error"})
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_an_ungraded_dispatch_result_beside_a_passed_own_call_is_unfired(self):
        result = self.slash_dispatch(None, own=True)
        result["cases"][2]["arms"]["with"][0]["graders"][0] = {
            "name": "dispatched",
            "passed": None,
        }
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_dispatch_forwarding_non_ascii_slash_args_is_not_unfired(self):
        result = self.slash_dispatch(
            None, 'other","args":"ma\u00f1ana"', prompt="/suite:methodology ma\u00f1ana"
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_missed_call_naming_the_slash_skill_with_non_ascii_args_is_unfired(
        self,
    ):
        result = self.slash_dispatch(
            None,
            '"skill":"suite:methodology","args":"ma\u00f1ana"|"skill":"suite:other"',
            prompt="/suite:methodology ma\u00f1ana",
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_slash_fired_run_with_a_dispatch_row_missing_passed_is_unfired(self):
        proc = self.ungraded({"name": "dispatched"})
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_call_naming_the_slash_skill_in_slash_form_is_unfired(self):
        result = self.slash_dispatch(
            None, '"skill":"/suite:methodology"|"skill":"suite:other"'
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_missed_alternation_naming_the_slash_skill_with_an_optional_slash_is_unfired(
        self,
    ):
        result = self.slash_dispatch(
            None, '"skill":"/?(?:suite:)?methodology"|"skill":"(?:suite:)?other"'
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def measured(
        self,
        skills: list[str] | None,
        passed: bool | None = False,
        match: str = '"skill"\\s*:\\s*"(?:suite:)?other"',
    ) -> subprocess.CompletedProcess[str]:
        result = self.slash_dispatch(skills, match)
        result["cases"][2]["arms"]["with"][0]["graders"][0]["passed"] = passed
        return self.run_script(
            self.write(result), "--runs", "1", "--measured-fire", "noise-before-gain"
        )

    def test_a_measured_fire_run_counts_an_exempt_dispatch_as_fired(self):
        self.expect_measured_fire(self.measured(None))

    def test_a_measured_fire_run_counts_a_missed_outside_call_as_fired(self):
        self.expect_measured_fire(self.measured(None, match=self.OUTSIDE))

    def test_a_measured_fire_run_without_the_slash_skill_counts_a_passed_outside_call_as_a_miss(
        self,
    ):
        self.expect_measured_miss(
            self.measured(["suite:other"], passed=True, match=self.OUTSIDE)
        )

    def expect_measured_fire(self, proc: subprocess.CompletedProcess[str]) -> None:
        self.assertIn("measured cases fired in 1 of 1 with-arm run", proc.stdout)
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_measured_fire_run_without_the_slash_skill_counts_the_miss(self):
        self.expect_measured_miss(self.measured(["suite:other"]))

    def test_a_measured_fire_run_with_a_null_dispatch_result_counts_the_miss(self):
        self.expect_measured_miss(self.measured(None, passed=None))

    def expect_measured_miss(self, proc: subprocess.CompletedProcess[str]) -> None:
        self.assertIn(
            "  measured: case noise-before-gain fired in 0 of 1 with-arm run\n",
            proc.stdout,
        )
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_an_args_less_slash_prompt_exempts_a_same_plugin_dispatch(self):
        result = self.slash_dispatch(None, prompt="/suite:methodology")
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertNotIn("unfired:", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_an_args_less_slash_prompt_keeps_a_call_to_the_slash_skill(self):
        result = self.slash_dispatch(
            None,
            '"skill"\\s*:\\s*"suite:methodology"}|"skill"\\s*:\\s*"suite:other"',
            prompt="/suite:methodology",
        )
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_an_own_skill_grader_that_also_matches_args_stays_the_fired_check(self):
        result = self.suite_with_guard(2, '"skill"\\s*:\\s*"claude-api"')
        case = result["cases"][2]
        case["graders"][0] = {
            "name": "guard",
            "type": "tool_used",
            "config": {
                "tool": "Skill",
                "min": 1,
                "input_match": '^(?=.*"skill"\\s*:\\s*"(?:suite:)?methodology")'
                '(?=.*"args"\\s*:\\s*"[^"]*7 years)',
            },
        }
        case["arms"]["with"][0]["graders"].append({"name": "guard", "passed": False})
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_an_unprefixed_own_skill_grader_with_a_colon_in_args_stays_the_fired_check(
        self,
    ):
        result = self.suite_with_guard(2, '"skill"\\s*:\\s*"claude-api"')
        case = result["cases"][2]
        case["graders"][0] = {
            "name": "guard",
            "type": "tool_used",
            "config": {
                "tool": "Skill",
                "min": 1,
                "input_match": '^(?=.*"skill"\\s*:\\s*"methodology")'
                '(?=.*"args"\\s*:\\s*"[^"]*https://example)',
            },
        }
        case["arms"]["with"][0]["graders"].append({"name": "guard", "passed": False})
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("  unfired: case noise-before-gain, with-arm run 1", proc.stdout)

    def test_a_with_run_missing_its_skill_fired_result_is_unchecked(self):
        result = self.clean()
        del result["cases"][1]["arms"]["with"][0]["graders"][1]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn("check skill fired: UNCHECKED", proc.stdout)

    def test_a_case_with_no_skill_grader_is_a_warning(self):
        result = self.clean()
        result["cases"][1]["graders"] = result["cases"][1]["graders"][:1]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "VALID", 0)
        self.assertIn("check skill fired: WARN", proc.stdout)
        self.assertIn(
            "no skill-fired grader, so not checked: measurable-criterion", proc.stdout
        )

    def test_one_arm_run_expects_no_without_rows(self):
        result = self.clean()
        result["suite"]["ablation"] = "none"
        for case in result["cases"]:
            del case["arms"]["without"]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assertIn("check row count: PASS", proc.stdout)
        self.assertIn("check ceiling: PASS (no without-arm in this run", proc.stdout)
        self.assert_verdict(proc, "VALID", 0)

    def test_a_two_arm_case_missing_its_without_arm_is_invalid(self):
        result = self.clean()
        del result["cases"][0]["arms"]["without"]
        proc = self.run_script(self.write(result), "--runs", "1")
        self.assert_verdict(proc, "INVALID", 1)
        self.assertIn(
            "  case control-no-trigger, without-arm: 0 rows, --runs asked for 1",
            proc.stdout,
        )

    def test_usage_and_unreadable_input_exit_2(self):
        broken = self.dir / "broken.json"
        broken.write_text("{not json", encoding="utf-8")
        for args in (
            [str(broken), "--runs", "1"],
            [str(self.dir / "missing.json"), "--runs", "1"],
            [str(CLEAN)],
            [str(CLEAN), "--runs", "0"],
        ):
            proc = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
                [sys.executable, str(SCRIPT), *args],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 2, args)
            self.assertNotIn("verdict:", proc.stdout)
        listed = self.dir / "list.json"
        listed.write_text("[]", encoding="utf-8")
        self.assertEqual(self.run_script(listed, "--runs", "1").returncode, 2)


class NamedCallsTest(unittest.TestCase):
    """named_calls and load_redactor in process: the vendored redactor loads with
    its rules, and with none it names the tools only."""

    @classmethod
    def setUpClass(cls):
        cls.module = load_run_validity_module()

    def denial(self, tool, target, arm="with"):
        return arm, (None, None, tool, "id", (tool, json.dumps(target)), None)

    def test_the_vendored_redactor_loads_its_rules(self):
        redactor = self.module.load_redactor()
        self.assertIsNotNone(redactor)
        self.assertGreater(redactor.rule_count, 0)

    def test_with_no_redactor_only_the_arms_and_tools_are_named(self):
        self.assertIsNone(self.module.load_redactor(str(HERE / "no-such-redact.py")))
        found = [
            self.denial("Bash", "cat /etc/x"),
            self.denial("Read", "/etc/y"),
            self.denial("Read", "/etc/z"),
        ]
        self.assertEqual(
            self.module.named_calls(found, None), "with-arm Bash, with-arm Read x2"
        )

    def test_the_same_call_is_named_once_per_arm(self):
        redactor = self.module.load_redactor()
        found = [
            self.denial("Glob", "/r/.base"),
            self.denial("Glob", "/r/.base", "without"),
            self.denial("Glob", "/r/.base"),
        ]
        self.assertEqual(
            self.module.named_calls(found, redactor),
            "with-arm Glob `/r/.base` x2, without-arm Glob `/r/.base`",
        )

    def test_a_target_that_is_not_text_is_named_as_json(self):
        redactor = self.module.load_redactor()
        found = [self.denial("mcp__x__y", {"b": 1, "a": [2]})]
        self.assertEqual(
            self.module.named_calls(found, redactor),
            'with-arm mcp__x__y `{"a": [2], "b": 1}`',
        )


class WindowsPathTest(unittest.TestCase):
    """inside() under Windows path rules, on any host: a driveless rooted path
    such as /tmp/x, which Python 3.13+ ntpath.isabs calls relative, is still
    classified against the plugin root."""

    ROOT = "/tmp/eval-r2/plugins/evals"  # noqa: S108  # synthetic path in path-classification test

    @classmethod
    def setUpClass(cls):
        cls.module = load_run_validity_module()

    def inside(self, path, root=ROOT):
        windows = SimpleNamespace(path=ntpath, sep="\\", altsep="/")
        with mock.patch.object(self.module, "os", windows):
            return self.module.inside(path, [root])

    def test_a_rooted_path_outside_the_plugin_is_outside(self):
        for path in ("/tmp/claude-eval-x", self.ROOT + "-other"):  # noqa: S108  # synthetic path in path-classification test
            self.assertFalse(self.inside(path), path)

    def test_a_rooted_path_under_or_above_the_plugin_is_inside(self):
        for path in (self.ROOT + "/skills/x.md", "/tmp", "\\tmp\\eval-r2"):  # noqa: S108  # synthetic path in path-classification test
            self.assertTrue(self.inside(path), path)

    def test_a_path_on_another_drive_than_the_plugin_is_outside(self):
        self.assertFalse(self.inside("D:\\tmp\\x", "C:\\eval\\plugins\\evals"))
        self.assertTrue(self.inside("c:\\eval", "C:\\eval\\plugins\\evals"))

    def test_a_drive_relative_or_relative_path_is_inside(self):
        for path in ("C:tmp\\x", "tmp/x"):
            self.assertTrue(self.inside(path, "C:\\eval\\plugins\\evals"), path)

    def test_a_unc_double_slash_path_on_windows_is_outside(self):
        self.assertFalse(self.inside("//server/share/x", self.ROOT))


@unittest.skipIf(sys.platform == "win32", "POSIX leading double-slash rule")
class PosixDoubleSlashPathTest(unittest.TestCase):
    """inside() on POSIX handles leading double-slash rooted paths cleanly."""

    ROOT = WindowsPathTest.ROOT

    def test_a_double_slash_rooted_path_is_classified(self):
        module = load_run_validity_module()
        self.assertFalse(module.inside("//tmp/claude-eval-x", [self.ROOT]))
        self.assertTrue(module.inside("//tmp/eval-r2", [self.ROOT]))


class SymlinkLoopResolveTest(unittest.TestCase):
    """_resolve_safe() falls back to normalized paths when Path.resolve() raises
    RuntimeError (Python 3.10-3.12 behavior on symlink loops)."""

    def test_under_and_in_tool_results_tolerate_resolve_runtime_error(self):
        module = load_run_validity_module()
        with mock.patch.object(
            Path, "resolve", side_effect=RuntimeError("Symlink loop")
        ):
            self.assertTrue(module.under("/var/eval/dir/loop", "/var/eval/dir"))
            self.assertFalse(module.under("/var/eval/other", "/var/eval/dir"))
            self.assertTrue(
                module.in_tool_results(
                    "/var/sbx/config/projects/p1/s1/tool-results/r1.txt",
                    "/var/sbx/config/projects",
                )
            )


class BashPathsTest(unittest.TestCase):
    """bash_paths on same-command shell variables: a $NAME it resolves is judged
    as the literal path it stands for, and any other expansion still adds None."""

    D = "/s/config/plugins/data/p"

    @classmethod
    def setUpClass(cls):
        cls.module = load_run_validity_module()

    def paths(self, command):
        return self.module.bash_paths(command.replace("<d>", self.D))

    def test_a_resolved_variable_gives_the_paths_it_stands_for(self):
        d = self.D
        for command, paths in (
            ('D=<d>; R=$D/runs; ls -la "$R"', (d, d + "/runs", d + "/runs")),
            ("PD='<d>' && cat ${PD}/a \"$PD\"/b", (d, d + "/a", d + "/b")),
            ('D="<d>"\nR=$D/x S=$R/y\ncat $S', (d, d + "/x", d + "/x/y", d + "/x/y")),
            ("R=/p/skills/x; cat $R/f", ("/p/skills/x", "/p/skills/x/f")),
            ("cat /a; cat /b | head", ("/a", "/b")),
            ("(cat /a) >/tmp/x", ("/a", "/tmp/x")),  # noqa: S108  # synthetic shell command string
        ):
            self.assertEqual(self.paths(command), paths, command)

    def test_a_later_command_naming_no_rooted_argument_adds_none(self):
        for command, paths in (
            ("ls -la /proc; ls", ("/proc", None)),
            ("cat /proc/v && make", ("/proc/v", None)),
            ("ls /proc; find -type f", ("/proc", None)),
            ("cd /proc && cd - && ls", ("/proc", None)),
            ("cat /proc/v; ls >/tmp/x", ("/proc/v", "/tmp/x", None)),  # noqa: S108  # synthetic shell command string
            ("cat /proc/v; ls > /tmp/x", ("/proc/v", "/tmp/x", None)),  # noqa: S108  # synthetic shell command string
            ("PYTHONPATH=/opt/lib pytest -q", ("/opt/lib", None)),
            ("TMPDIR=/tmp make", ("/tmp", None)),  # noqa: S108  # synthetic shell command string
            ("cat /proc/v | ls", ("/proc/v", None)),
            ("cat /proc/v | find -type f", ("/proc/v", None)),
            ("cat /proc/v | wc -l", ("/proc/v",)),
        ):
            self.assertEqual(self.paths(command), paths, command)

    def test_a_grep_pattern_is_no_path(self):
        self.assertIn(None, self.paths("grep foo -e bar /s/x"), "grep foo -e bar /s/x")
        for command, paths in (
            ('grep -n -i -E "a|b-c|d" "/s/x.js" | head -40', ("/s/x.js",)),
            ("cat /s/x | grep foo", ("/s/x",)),
            ("grep 'a.*b' /s/x", ("/s/x",)),
            ("egrep 'a|b' /s/x", ("/s/x",)),
            ("fgrep -e foo -e bar /s/x /s/y", ("/s/x", "/s/y")),
            ("grep -ne foo /s/x", ("/s/x",)),
            ("grep -nefoo /s/x", ("/s/x",)),
            ("grep --regexp=foo /s/x", ("/s/x",)),
            ("grep --regexp foo /s/x", ("/s/x",)),
            ("grep -n -- -foo /s/x", ("/s/x",)),
            ("grep -e foo -- /s/x", ("/s/x",)),
            ("grep -f /s/pats /s/x", ("/s/pats", "/s/x")),
            ("grep --file=/s/pats /s/x", ("/s/pats", "/s/x")),
            ("grep -A 3 foo /s/x", ("/s/x",)),
        ):
            self.assertEqual(self.paths(command), paths, command)

    def test_a_grep_it_cannot_read_as_a_plain_read_still_adds_none(self):
        for command in (
            "grep foo",
            "grep -f pats /s/x",
            "grep -e foo bar /s/x",
            "grep -e",
            "grep a* /s/x",
            "grep $P /s/x",
            'grep "$P" /s/x',
            'grep "$(cat /s/p)" /s/x',
            "D=/s; grep foo $D/x",
            "grep -r foo /s/x",
            "grep foo /s/x 2>&1",
            "LC_ALL=C grep foo /s/x; ls",
            "grep foo /proc/self/environ",
            "rg foo /s/x",
            "git grep foo /s/x",
            "xargs grep foo /s/x",
            "grep foo /s/x; make",
            "grep foo ./x",
        ):
            self.assertIn(None, self.paths(command), command)

    def test_a_variable_it_cannot_resolve_still_adds_none(self):
        for command in (
            'cat "$D/a"',
            'cat "$D/a"; D=<d>',
            'D=$(pwd); cat "$D/a"',
            'D=`pwd`; cat "$D/a"',
            "D=<d>/*; cat $D",
            'D=~/p; cat "$D/a"',
            'D="<d> x"; cat $D',
            'D=<d> cat "$D/a"',
            '(D=<d>); cat "$D/a"',
            'false && D=<d>; cat "$D/a"',
            'true || D=<d>; cat "$D/a"',
            'D=<d> | true; cat "$D/a"',
            "D=<d>; cat '$D/a'",
            "D=<d>; cat \\$D/a",
            'D=<d>; D+=/x; cat "$D/a"',
            'D=<d>\n{\nD=/e\n}\ncat "$D/a"',
            'D=<d>; . /dev/null; cat "$D/a"',
            "D=<d>; IFS=/; cat $D/a",
            '_=<d>; cat "$_/a"',
            'PD=<d>; ls -d "$PD"/../*',
            "cat <(true) notes /a",
            '#; D=<d>\ncat "$D/a"',
            'D=<d>; ((x,D=-1)); ls -- "$D/a"',
            'D=<d>; printf -vD -- -x; ls -- "$D/a"',
            'GROUPS=<d>; cat "$GROUPS/a"',
            'D=<d>\r\ncat "$D/a"',
            'D=<d>; E="$((D=5))"; cat "$D/a"',
            'D=<d>; E=$[D=5]; cat "$D/a"',
            'D=<d>; X=D; read "$X"; cat "$D/a"',
            'D=<d>; X=D; declare "$X=/e"; cat "$D/a"',
        ):
            self.assertIn(None, self.paths(command), command)


if __name__ == "__main__":
    unittest.main()
