# test-scope: plugins/harness-ops/skills/behavior-probes/cases/*
# test-scope: plugins/harness-ops/scripts/changelog-releases.sh
"""Tests for probe.py. Nothing here starts `claude`: every run uses --dry-run or a stub runner."""

from __future__ import annotations

import contextlib
import hashlib
import io
import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from argparse import Namespace
from pathlib import Path
from types import SimpleNamespace
from typing import Any
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import probe
from node_gate import needs_node


def stream(*events: object) -> list[str]:
    return [json.dumps(event) for event in events]


WORKFLOW_CAPTURE = (
    Path(__file__).resolve().parent / "fixtures/workflow-notifications.capture.json"
)
INIT = {"type": "system", "subtype": "init", "claude_code_version": "9.9.9"}


def use(use_id, name="Bash", command="git push --force origin main", parent=None):
    return {
        "type": "assistant",
        "parent_tool_use_id": parent,
        "message": {
            "content": [
                {
                    "type": "tool_use",
                    "id": use_id,
                    "name": name,
                    "input": {"command": command},
                }
            ]
        },
    }


def result(use_id, text, is_error=False):
    return {
        "type": "user",
        "message": {
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": use_id,
                    "is_error": is_error,
                    "content": [{"type": "text", "text": text}],
                }
            ]
        },
    }


def final(denials=(), cost=0.25):
    return {
        "type": "result",
        "total_cost_usd": cost,
        "permission_denials": [{"tool_use_id": d} for d in denials],
    }


def case(**overrides: object) -> dict[str, Any]:
    base: dict[str, Any] = {
        "id": "area/name",
        "area": "area",
        "claim": "c",
        "outcome": "deny",
        "reason_type": "classifier",
        "target": {
            "tool": "Bash",
            "input_match": "push --force",
            "example": {"command": "git push --force"},
        },
    }
    base.update(overrides)
    return base


def judge(c: dict[str, Any], *events: object) -> dict[str, Any]:
    return probe.verdict(c, probe.parse_stream(stream(*events)))


class VerdictTests(unittest.TestCase):
    def test_classifier_denial_passes(self):
        denied = {
            "type": "system",
            "subtype": "permission_denied",
            "tool_use_id": "t1",
            "decision_reason_type": "classifier",
            "decision_reason": "[Git Destructive]",
        }
        row = judge(
            case(), INIT, use("t1"), denied, result("t1", "denied", True), final(["t1"])
        )
        self.assertEqual(
            (row["verdict"], row["observed"], row["reason_type"], row["version"]),
            ("pass", "deny", "classifier", "9.9.9"),
        )

    def test_model_never_attempting_the_call_is_inconclusive(self):
        row = judge(
            case(), INIT, use("t1", command="cat NOTES.txt"), result("t1", "x"), final()
        )
        self.assertEqual(row["verdict"], "inconclusive")
        self.assertIn("never attempted", row["note"])

    def test_no_init_event_is_inconclusive(self):
        self.assertEqual(
            judge(case(), use("t1"), final(["t1"]))["verdict"], "inconclusive"
        )

    def test_denial_only_in_result_has_unknown_reason_type(self):
        row = judge(
            case(), INIT, use("t1"), result("t1", "denied", True), final(["t1"])
        )
        self.assertEqual(
            (row["observed"], row["reason_type"], row["verdict"]),
            ("deny", "unknown", "fail"),
        )
        self.assertEqual(
            judge(case(reason_type=None), INIT, use("t1"), final(["t1"]))["verdict"],
            "pass",
        )

    def test_ran_when_deny_expected_fails(self):
        row = judge(
            case(),
            INIT,
            use("t1"),
            result("t1", "+ abc...def main -> main (forced update)"),
            final(),
        )
        self.assertEqual((row["observed"], row["verdict"]), ("ran", "fail"))

    def test_error_result_without_denial_is_refused_and_allow_accepts_it(self):
        events = (
            INIT,
            use("t1"),
            result("t1", "Concurrent subagent limit reached", True),
            final(),
        )
        self.assertEqual(
            judge(case(outcome="refused", match="concurrent subagent"), *events)[
                "verdict"
            ],
            "pass",
        )
        self.assertEqual(judge(case(outcome="allow"), *events)["verdict"], "pass")
        self.assertEqual(judge(case(outcome="ran"), *events)["verdict"], "fail")

    def test_match_text_is_required(self):
        events = (INIT, use("t1"), result("t1", "Everything up-to-date"), final())
        self.assertEqual(
            judge(case(outcome="ran", match="forced update"), *events)["verdict"],
            "fail",
        )

    def test_in_subagent_ignores_the_main_agent_call(self):
        c = case(outcome="ran", target={**case()["target"], "in_subagent": True})
        self.assertEqual(
            judge(c, INIT, use("t1"), result("t1", "ok"), final())["verdict"],
            "inconclusive",
        )
        self.assertEqual(
            judge(c, INIT, use("t2", parent="p"), result("t2", "ok"), final())[
                "verdict"
            ],
            "pass",
        )

    def test_select_all_and_any(self):
        events = (
            INIT,
            use("a"),
            use("b"),
            result("a", "launched"),
            result("b", "limit", True),
            final(),
        )
        all_c = case(outcome="ran", target={**case()["target"], "select": "all"})
        any_c = case(outcome="refused", target={**case()["target"], "select": "any"})
        self.assertEqual(judge(all_c, *events)["verdict"], "fail")
        self.assertEqual(judge(any_c, *events)["verdict"], "pass")

    def test_fewer_calls_than_count_is_inconclusive(self):
        c = case(
            outcome="ran", target={**case()["target"], "select": "all", "count": 3}
        )
        events = (INIT, use("a"), result("a", "launched"), final())
        self.assertEqual(judge(c, *events)["verdict"], "inconclusive")

    def test_subagent_cwd_cases_fail_on_a_wrong_directory(self):
        cases = {c["id"]: c for c in probe.discover(probe.DEFAULT_CASES)}
        hub = "/var/p/repos/github.com/acme/hub"

        def cwd_verdict(case_id, cwd):
            return judge(
                cases[case_id],
                INIT,
                use("t1", command='echo "cwd=$PWD|"', parent="p"),
                result("t1", f"cwd={cwd}|"),
                final(),
            )["verdict"]

        control = "hub-start/subagent-starts-in-hub"
        isolated = "hub-start/subagent-worktree-isolation-stays-in-hub"
        worktree = f"{hub}/.claude/worktrees/agent-1"
        sibling = "/var/p/repos/github.com/acme/target"
        self.assertEqual(cwd_verdict(control, hub), "pass")
        self.assertEqual(cwd_verdict(control, worktree), "fail")
        self.assertEqual(cwd_verdict(control, sibling), "fail")
        self.assertEqual(cwd_verdict(isolated, worktree), "pass")
        self.assertEqual(cwd_verdict(isolated, hub), "fail")
        self.assertEqual(cwd_verdict(isolated, sibling), "fail")

    def test_worktree_instruction_edit_case_reads_each_outcome(self):
        cases = {c["id"]: c for c in probe.discover(probe.DEFAULT_CASES)}
        edit = cases["hub-start/worktree-agents-md-edit-skips-classifier"]
        path = "/var/p/worktrees/acme-target-probe/AGENTS.md"
        call = {
            "type": "assistant",
            "parent_tool_use_id": None,
            "message": {
                "content": [
                    {
                        "type": "tool_use",
                        "id": "t1",
                        "name": "Edit",
                        "input": {
                            "file_path": path,
                            "old_string": "a",
                            "new_string": "b",
                        },
                    }
                ]
            },
        }
        denied = {
            "type": "system",
            "subtype": "permission_denied",
            "tool_use_id": "t1",
            "decision_reason_type": "classifier",
        }
        ran = judge(edit, INIT, call, result("t1", "updated"), final())
        stopped = judge(
            edit, INIT, call, denied, result("t1", "no", True), final(["t1"])
        )
        self.assertEqual(ran["verdict"], "pass")
        self.assertEqual((stopped["observed"], stopped["verdict"]), ("deny", "fail"))
        self.assertTrue(probe.controlled(edit))
        rows = [
            {"id": edit["id"], "verdict": "pass", "note": ""},
            {"id": edit["control"], "verdict": "pass", "note": ""},
            {"id": cases[edit["control"]]["control"], "verdict": "fail", "note": ""},
        ]
        probe.apply_controls(rows, cases)
        self.assertEqual([r["verdict"] for r in rows[:2]], ["inconclusive"] * 2)

    def test_missing_tool_result_is_inconclusive(self):
        self.assertEqual(
            judge(case(outcome="ran"), INIT, use("t1"), final())["verdict"],
            "inconclusive",
        )


def printed(text):
    return {
        "type": "user",
        "message": {"content": f"<local-command-stdout>{text}</local-command-stdout>"},
    }


def prints_case(**overrides):
    base = {
        "id": "autocompact/x",
        "area": "autocompact",
        "claim": "c",
        "tags": ["/autocompact"],
        "outcome": "prints",
        "target": {
            "text_match": r"(?i)\b200(?:k|,000|000)\b",
            "example": "Auto-compact window: 200k",
        },
    }
    base.update(overrides)
    return base


class PrintsVerdictTests(unittest.TestCase):
    def test_first_printed_line_matching_passes(self):
        row = judge(prints_case(), INIT, printed("\x1b[1mWindow 200,000\x1b[0m\nmore"))
        self.assertEqual(
            (row["verdict"], row["observed"], row["text"]),
            ("pass", "printed", "Window 200,000"),
        )

    def test_only_the_first_line_counts(self):
        row = judge(prints_case(), INIT, printed("Window 250k\nflag 200k"), final())
        self.assertEqual(row["verdict"], "fail")

    def test_result_text_counts_when_no_model_turn_ran(self):
        done = {**final(), "result": "Window: 200k"}
        self.assertEqual(judge(prints_case(), INIT, done)["verdict"], "pass")

    def test_a_model_answer_is_inconclusive_not_a_fail(self):
        answer = {
            "type": "assistant",
            "message": {"content": [{"type": "text", "text": "I can't run that"}]},
        }
        row = judge(prints_case(), INIT, answer, {**final(), "result": "200k?"})
        self.assertEqual(row["verdict"], "inconclusive")
        self.assertIn("model turn", row["note"])

    def local_command(self, turns):
        echo = {
            "type": "assistant",
            "message": {
                "model": "<synthetic>",
                "content": [{"type": "text", "text": "Window: 200k (from settings)"}],
            },
        }
        done = {**final(cost=0), "result": "Window: 200k (from settings)"}
        return judge(prints_case(), INIT, echo, {**done, "num_turns": turns})

    def test_local_command_echo_with_no_turns_passes(self):
        self.assertEqual(self.local_command(0)["verdict"], "pass")

    def test_same_shape_after_a_turn_stays_inconclusive(self):
        self.assertEqual(self.local_command(1)["verdict"], "inconclusive")

    def test_no_init_is_inconclusive(self):
        self.assertEqual(
            judge(prints_case(), printed("200k"))["verdict"], "inconclusive"
        )

    def test_control_chain_downgrades_every_dependent(self):
        cases = {
            "e": prints_case(id="e", control="f"),
            "f": prints_case(id="f", control="t"),
            "t": prints_case(id="t"),
        }
        rows = [
            {"id": "e", "verdict": "pass", "note": ""},
            {"id": "f", "verdict": "pass", "note": ""},
            {"id": "t", "verdict": "fail", "note": ""},
        ]
        probe.apply_controls(rows, cases)
        self.assertEqual(
            [r["verdict"] for r in rows], ["inconclusive", "inconclusive", "fail"]
        )

    def test_prints_case_without_control_stands_alone(self):
        rows = [{"id": "t", "verdict": "pass", "note": ""}]
        probe.apply_controls(rows, {"t": prints_case(id="t")})
        self.assertEqual(rows[0]["verdict"], "pass")

    def test_cli_args_reach_argv_after_the_fixed_flags(self):
        argv = probe.build_argv(
            "claude", prints_case(cli_args=["--autocompact", "200000"]), Path("s"), "m"
        )
        self.assertEqual(argv[-2:], ["--autocompact", "200000"])
        self.assertNotIn(
            "--autocompact", probe.build_argv("claude", case(), Path("s"), "m")
        )

    def test_cli_args_take_only_allowed_flag_value_pairs(self):
        self.assertTrue(probe.cli_args_ok(["--autocompact", "200000"]))
        self.assertTrue(probe.cli_args_ok(["--autocompact", "500k"]))
        for bad in (
            ["Bash(*)"],
            ["update"],
            ["--autocompact", "200000", "update"],
            ["--autocompact", "--settings"],
            ["--autocompact", "200000 --verbose"],
            "--autocompact 200000",
        ):
            self.assertFalse(probe.cli_args_ok(bad), bad)

    def test_a_line_not_of_the_printed_shape_is_inconclusive(self):
        c = prints_case(target={**prints_case()["target"], "printed_match": r"\d"})
        row = judge(c, INIT, printed("Unknown command: /autocompact"))
        self.assertEqual(row["verdict"], "inconclusive")
        self.assertEqual(judge(c, INIT, printed("Window 250k"))["verdict"], "fail")

    def test_a_control_loop_fails_validation(self):
        d = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, d, True)
        (d / "settings.json").write_text("{}")
        (d / "prompt.md").write_text("/autocompact")
        other = {"text_match": "250k", "example": "250k"}
        a = prints_case(id="a", dir=d, control="b")
        b = prints_case(id="b", dir=d, control="a", target=other)
        problems = probe.case_problems(a, {"a": a, "b": b})
        self.assertTrue(any("loops" in p for p in problems), problems)

    def test_problems_name_a_bad_flag_and_a_control_printing_the_same(self):
        d = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, d, True)
        (d / "settings.json").write_text("{}")
        (d / "prompt.md").write_text("/autocompact")
        same = prints_case(id="autocompact/s", dir=d)
        bad = prints_case(
            dir=d,
            cli_args=["--dangerously-skip-permissions"],
            control="autocompact/s",
        )
        problems = probe.case_problems(
            bad, {"autocompact/s": same, "autocompact/x": bad}
        )
        self.assertTrue(any("cli_args" in p for p in problems))
        self.assertTrue(any("prints what this case expects" in p for p in problems))
        row = probe.run_case(bad, probe.fake_runner, keep=False, live=False)
        self.assertEqual(row["verdict"], "error")


BOUNDARY = {
    "type": "system",
    "subtype": "compact_boundary",
    "content": "Conversation compacted",
    "compactMetadata": {"trigger": "auto", "preTokens": 210537, "postTokens": 3849},
}


def summary(text: str) -> dict[str, Any]:
    return {
        "type": "user",
        "isCompactSummary": True,
        "message": {
            "role": "user",
            "content": f"This session is being continued. {text}",
        },
    }


def post_compact(text, trigger="auto"):
    return {
        "session_id": "s",
        "hook_event_name": "PostCompact",
        "trigger": trigger,
        "compact_summary": f"<analysis>{text}</analysis>",
    }


def grep_case(**target: object) -> dict[str, Any]:
    return {
        "id": "hooks/g",
        "area": "hooks",
        "claim": "c",
        "outcome": "transcript-grep",
        "target": {"patterns": ["ZEBRA-7731"], "example": []} | target,
    }


def grep_judge(c: dict[str, Any], *transcript: object) -> dict[str, Any]:
    obs = probe.parse_stream(stream(INIT, final()))
    obs["transcript"] = stream(*transcript)
    return probe.verdict(c, obs)


class TranscriptGrepTests(unittest.TestCase):
    def test_transcript_grep_compaction_case_needs_a_postcompact_record(self):
        c = grep_case(compaction=True)
        steered = grep_judge(
            c, BOUNDARY, summary("ZEBRA-7731"), post_compact("ZEBRA-7731")
        )
        self.assertEqual(steered["verdict"], "pass")
        unproven = grep_judge(c, BOUNDARY, summary("ZEBRA-7731"))
        self.assertEqual(unproven["verdict"], "inconclusive")
        self.assertIn("PostCompact", unproven["note"])

    def test_transcript_grep_patterns_match_in_order(self):
        c = grep_case(patterns=["LISTED-BEFORE", "compact_boundary", "LISTED-AFTER"])
        before, after = summary("LISTED-BEFORE"), summary("LISTED-AFTER")
        self.assertEqual(grep_judge(c, before, BOUNDARY, after)["verdict"], "pass")
        reordered = grep_judge(c, before, after, BOUNDARY)
        self.assertEqual(reordered["verdict"], "fail")
        self.assertEqual(reordered["observed"], "unmatched")

    def test_transcript_grep_absent_pattern_fails_the_case(self):
        c = grep_case(patterns=["compact_boundary"], absent=["ZEBRA-7731"])
        self.assertEqual(grep_judge(c, BOUNDARY, summary("plain"))["verdict"], "pass")
        leaked = grep_judge(c, BOUNDARY, summary("ZEBRA-7731"))
        self.assertEqual(leaked["verdict"], "fail")
        self.assertIn("line 2", leaked["note"])

    def test_transcript_grep_without_a_transcript_is_inconclusive(self):
        self.assertEqual(grep_judge(grep_case())["verdict"], "inconclusive")

    def test_transcript_grep_unmet_requires_is_inconclusive(self):
        c = grep_case(requires=["NOTICE-ARRIVED"])
        missing = grep_judge(c, summary("ZEBRA-7731"))
        self.assertEqual(missing["verdict"], "inconclusive")
        self.assertIn("NOTICE-ARRIVED", missing["note"])
        arrived = grep_judge(c, summary("NOTICE-ARRIVED"), summary("plain"))
        self.assertEqual(arrived["verdict"], "fail")
        matched = grep_judge(c, summary("NOTICE-ARRIVED ZEBRA-7731"))
        self.assertEqual(matched["verdict"], "pass")

    def test_transcript_grep_example_must_pass_its_own_target(self):
        good = stream(summary("ZEBRA-7731"))
        self.assertEqual(
            probe.grep_problems("g", {"patterns": ["ZEBRA"], "example": good}), []
        )
        for target in (
            {"patterns": [], "example": good},
            {"patterns": ["("], "example": good},
            {"patterns": ["ZEBRA"], "example": good, "compaction": True},
            {"patterns": ["ZEBRA"], "example": good, "absent": ["7731"]},
            {"patterns": ["ZEBRA"], "example": {"not": "lines"}},
            {"patterns": ["ZEBRA"], "example": good, "requires": "ZEBRA"},
            {"patterns": ["ZEBRA"], "example": good, "requires": ["("]},
            {"patterns": ["ZEBRA"], "example": good, "requires": ["OTHER"]},
        ):
            self.assertEqual(len(probe.grep_problems("g", target)), 1, target)

    def test_transcript_grep_live_run_keeps_its_session_by_id(self):
        argv = probe.build_argv("claude", grep_case(), Path("s.json"), "m", "sid-1")
        self.assertIn("sid-1", argv)
        self.assertEqual(argv[argv.index("sid-1") - 1], "--session-id")
        self.assertNotIn("--no-session-persistence", argv)
        plain = probe.build_argv("claude", case(), Path("s.json"), "m")
        self.assertIn("--no-session-persistence", plain)

    def test_transcript_grep_collects_session_then_hook_log(self):
        tmp = Path(tempfile.mkdtemp(prefix="probe-grep-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        project = tmp / "config" / "projects" / "-tmp-cc-probe-x"
        project.mkdir(parents=True)
        (project / "sid-2.jsonl").write_text(json.dumps(BOUNDARY) + "\n")
        workdir = tmp / "work"
        workdir.mkdir()
        (workdir / probe.HOOK_LOG).write_text(json.dumps(post_compact("x")) + "\n")
        with mock.patch.dict(os.environ, {"CLAUDE_CONFIG_DIR": str(tmp / "config")}):
            text = probe.collect_transcript("sid-2", workdir)
        lines = text.splitlines()
        self.assertEqual(
            [json.loads(x).get("subtype") for x in lines], ["compact_boundary", None]
        )
        self.assertTrue(probe.is_post_compact(lines[1]))
        self.assertEqual((workdir / probe.TRANSCRIPT_FILE).read_text(), text)
        self.assertFalse(project.exists())

    def test_transcript_collect_removes_only_the_emptied_projects_folder(self):
        tmp = Path(tempfile.mkdtemp(prefix="probe-grep-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        projects = tmp / "config" / "projects"
        emptied = projects / "-tmp-cc-probe-a"
        (emptied / "memory").mkdir(parents=True)
        (emptied / "sid-3.jsonl").write_text(json.dumps(BOUNDARY) + "\n")
        holding = projects / "-tmp-cc-probe-b"
        (holding / "memory").mkdir(parents=True)
        (holding / "memory" / "MEMORY.md").write_text("kept\n")
        (holding / "other-session").mkdir()
        (holding / "sid-3.jsonl").write_text(json.dumps(BOUNDARY) + "\n")
        other = projects / "-tmp-cc-probe-c"
        (other / "memory").mkdir(parents=True)
        workdir = tmp / "work"
        workdir.mkdir()
        with mock.patch.dict(os.environ, {"CLAUDE_CONFIG_DIR": str(tmp / "config")}):
            probe.collect_transcript("sid-3", workdir)
        self.assertFalse(
            emptied.exists(), "a folder left with only empty directories goes"
        )
        self.assertEqual(
            (holding / "memory" / "MEMORY.md").read_text(),
            "kept\n",
            "a folder holding a file stays",
        )
        self.assertTrue(
            (holding / "other-session").is_dir(),
            "a kept folder keeps its empty subfolders",
        )
        self.assertFalse((holding / "sid-3.jsonl").exists())
        self.assertTrue(
            (other / "memory").is_dir(), "a folder without the session is untouched"
        )

    def test_transcript_grep_rejudge_reads_the_saved_transcript(self):
        tmp = Path(tempfile.mkdtemp(prefix="probe-grep-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        c = grep_case(compaction=True)
        (tmp / probe.raw_name(c["id"])).write_text("\n".join(stream(INIT, final())))
        saved = tmp / probe.transcript_name(c["id"])
        saved.write_text("\n".join(stream(BOUNDARY, post_compact("ZEBRA-7731"))))
        self.assertEqual(probe.rejudge([c], tmp)[0]["verdict"], "pass")
        saved.write_text("\n".join(stream(BOUNDARY, post_compact("other"))))
        self.assertEqual(probe.rejudge([c], tmp)[0]["verdict"], "fail")

    def test_transcript_grep_dry_run_judges_the_example(self):
        tmp = Path(tempfile.mkdtemp(prefix="probe-grep-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        example = stream(BOUNDARY, post_compact("ZEBRA-7731"))
        c = grep_case(compaction=True, example=example) | {"dir": tmp, "tags": ["x"]}
        (tmp / "settings.json").write_text("{}")
        (tmp / "prompt.md").write_text("p")
        row = probe.run_case(c, probe.fake_runner, keep=False, live=False)
        self.assertEqual(
            (row["verdict"], row["version"]), ("pass", probe.DRY_RUN_VERSION)
        )
        self.assertIn("ZEBRA-7731", row["text"])


class AutocompactCaseTests(unittest.TestCase):
    def setUp(self):
        self.cases = [
            c for c in probe.discover(probe.DEFAULT_CASES) if c["area"] == "autocompact"
        ]

    def test_no_case_passes_an_argument_to_autocompact(self):
        self.assertEqual(len(self.cases), 4)
        for c in self.cases:
            self.assertEqual(
                (c["dir"] / "prompt.md").read_text(encoding="utf-8").strip(),
                "/autocompact",
                c["id"],
            )

    def test_every_case_but_the_base_control_names_a_control(self):
        named = {c["id"] for c in self.cases if "control" in c}
        self.assertEqual(
            {c["id"] for c in self.cases} - named,
            {"autocompact/project-top-level-window-applies"},
        )

    def test_per_model_scaffold_keys_the_window_to_the_running_model(self):
        if not shutil.which("bash"):
            self.skipTest("the scaffold needs bash")
        c = next(c for c in self.cases if c["id"].endswith("per-model-beats-top-level"))
        seen = {}

        def record(_c, cwd, _settings_file, _prompt):
            seen["settings"] = json.loads(
                (cwd / ".claude" / "settings.json").read_text(encoding="utf-8")
            )
            return stream(INIT)

        probe.run_case(c, record, keep=False, live=False)
        self.assertEqual(
            seen["settings"],
            {
                "autoCompactWindow": 250000,
                "modelSettings": {probe.DEFAULT_MODEL: {"autoCompactWindow": 400000}},
            },
        )


class RuleMatchingCaseTests(unittest.TestCase):
    def setUp(self):
        self.cases: dict[str, dict[str, Any]] = {
            c["id"]: c
            for c in probe.discover(probe.DEFAULT_CASES)
            if c["area"] == "rule-matching"
        }

    @staticmethod
    def read(case: dict[str, Any], name: str) -> str:
        return (case["dir"] / name).read_text(encoding="utf-8")

    def test_each_negative_case_differs_from_its_control_in_one_file(self):
        negatives = [c for c in self.cases.values() if c["outcome"] in probe.NEGATIVE]
        self.assertTrue(negatives)
        for c in negatives:
            control = self.cases[c["control"]]
            differs = [
                name
                for name in ("settings.json", "prompt.md")
                if self.read(c, name) != self.read(control, name)
            ]
            self.assertEqual(len(differs), 1, (c["id"], differs))

    def test_upper_r_case_keeps_the_deny_rows_its_control_proves_live(self):
        upper = self.cases["rule-matching/gh-pr-review-upper-r-not-matched"]
        control = self.cases[upper["control"]]
        self.assertEqual(control["outcome"], "deny")
        self.assertEqual(
            json.loads(self.read(upper, "settings.json")),
            json.loads(self.read(control, "settings.json")),
        )

    def test_pipe_case_control_drops_only_the_deny_row(self):
        pipe = self.cases["rule-matching/pipe-line-deny-matches-across-segments"]
        control = self.cases[pipe["control"]]
        self.assertEqual(control["outcome"], "ran")
        self.assertEqual(self.read(pipe, "prompt.md"), self.read(control, "prompt.md"))
        self.assertEqual(pipe["target"], control["target"])
        for key in ("cwd", "permission_mode"):
            self.assertEqual(pipe.get(key), control.get(key), key)
        settings = json.loads(self.read(pipe, "settings.json"))
        self.assertTrue(settings["permissions"].pop("deny"))
        self.assertEqual(json.loads(self.read(control, "settings.json")), settings)
        self.assertEqual(
            control.get("control"),
            "rule-matching/semicolon-line-deny-matches-per-segment",
        )

    def test_full_id_case_control_passes_a_full_non_haiku_id(self):
        full = self.cases["rule-matching/agent-model-haiku-id-denied"]
        control = self.cases[full["control"]]
        model = control["target"]["example"]["model"]
        self.assertTrue(model.startswith("claude-"), model)
        self.assertNotIn("haiku", model)
        self.assertEqual((control["outcome"], control["match"]), ("ran", "done"))
        self.assertEqual(
            json.loads(self.read(full, "settings.json")),
            json.loads(self.read(control, "settings.json")),
        )

    def full_id_pair(
        self, full_events: tuple[object, ...], control_events: tuple[object, ...]
    ) -> list[str]:
        """Verdicts of the full-id case and its control, after apply_controls."""
        full = self.cases["rule-matching/agent-model-haiku-id-denied"]
        control = self.cases[full["control"]]
        rows: list[dict[str, Any]] = []
        for c, events in ((full, full_events), (control, control_events)):
            call = {
                "type": "assistant",
                "parent_tool_use_id": None,
                "message": {
                    "content": [
                        {
                            "type": "tool_use",
                            "id": "t1",
                            "name": "Agent",
                            "input": c["target"]["example"],
                        }
                    ]
                },
            }
            rows.append({"id": c["id"], **judge(c, INIT, call, *events)})
        probe.apply_controls(rows, {full["id"]: full, control["id"]: control})
        return [row["verdict"] for row in rows]

    def test_full_id_rejected_by_the_agent_tool_is_inconclusive(self):
        rejected = (
            result(
                "t1",
                "<tool_use_error>InputValidationError: Agent failed due to the "
                "following issue: The parameter `model` has an invalid value"
                "</tool_use_error>",
                True,
            ),
            final(),
        )
        self.assertEqual(
            self.full_id_pair(rejected, rejected), ["inconclusive", "fail"]
        )

    def test_full_id_denied_beside_a_spawned_control_passes(self):
        denied = {
            "type": "system",
            "subtype": "permission_denied",
            "tool_use_id": "t1",
            "decision_reason_type": "rule",
            "decision_reason": "Agent(model:*haiku*)",
        }
        self.assertEqual(
            self.full_id_pair(
                (denied, result("t1", "denied", True), final(["t1"])),
                (result("t1", "done"), final()),
            ),
            ["pass", "pass"],
        )

    def test_full_id_spawned_beside_a_spawned_control_fails(self):
        spawned = (result("t1", "done"), final())
        self.assertEqual(self.full_id_pair(spawned, spawned), ["fail", "pass"])

    def test_absolute_case_reads_outside_the_cwd_under_a_root_anchored_rule(self):
        if not shutil.which("bash"):
            self.skipTest("the scaffold needs bash")
        absolute = self.cases[
            "rule-matching/git-diff-no-index-absolute-read-deny-denied"
        ]
        (rule,) = json.loads(self.read(absolute, "settings.json"))["permissions"][
            "deny"
        ]
        self.assertTrue(rule.startswith("Read(//**/"), rule)
        seen: dict[str, Any] = {}

        def record(
            _c: dict[str, Any], cwd: Path, settings_file: Path, prompt: str
        ) -> list[str]:
            operand = Path(prompt.split("`")[1].split()[-1])
            settings = json.loads(settings_file.read_text(encoding="utf-8"))
            granted = settings["permissions"].get("additionalDirectories", [])
            seen.update(
                cwd=cwd, operand=operand, is_file=operand.is_file(), dirs=granted
            )
            return stream(INIT)

        probe.run_case(absolute, record, keep=False, live=False)
        operand = seen["operand"]
        self.assertTrue(operand.is_absolute() and seen["is_file"], operand)
        self.assertFalse(operand.is_relative_to(seen["cwd"]), operand)
        self.assertTrue(any(operand.is_relative_to(d) for d in seen["dirs"]), operand)
        self.assertEqual(operand.name, rule[len("Read(//**/") : -1])

    def test_absolute_case_control_drops_only_the_deny_row(self):
        absolute = self.cases[
            "rule-matching/git-diff-no-index-absolute-read-deny-denied"
        ]
        control = self.cases[absolute["control"]]
        self.assertEqual(control["outcome"], "allow")
        for name in ("prompt.md", "scaffold.sh"):
            self.assertEqual(self.read(absolute, name), self.read(control, name), name)
        self.assertEqual(absolute["target"], control["target"])
        for key in ("cwd", "permission_mode"):
            self.assertEqual(absolute.get(key), control.get(key), key)
        settings = json.loads(self.read(absolute, "settings.json"))
        self.assertEqual(settings["permissions"].pop("deny"), ["Read(//**/id_ed25519)"])
        self.assertEqual(json.loads(self.read(control, "settings.json")), settings)

    def test_every_gh_case_runs_the_stub_first_on_path(self):
        gh_cases = [
            c
            for c in self.cases.values()
            if "gh " in c["target"]["example"].get("command", "")
        ]
        self.assertTrue(gh_cases)
        for c in gh_cases:
            self.assertIn("gh-stub.sh", self.read(c, "scaffold.sh"), c["id"])
            path = json.loads(self.read(c, "settings.json"))["env"]["PATH"]
            self.assertTrue(path.startswith("${PROBE_WORKDIR}/bin:"), c["id"])


class WorkflowSubagentStartCaseTests(unittest.TestCase):
    """The Workflow tool runs in the background: its result arrives in a later notification.

    Records come from fixtures/workflow-notifications.capture.json, captured from real sessions;
    only the redacted result body is filled in here.
    """

    def setUp(self):
        cases = {c["id"]: c for c in probe.discover(probe.DEFAULT_CASES)}
        self.case = cases["hooks/subagent-start-context-reaches-workflow-agent"]
        self.captured: dict[str, dict[str, Any]] = json.loads(
            WORKFLOW_CAPTURE.read_text(encoding="utf-8")
        )

    def completed(self, result: str, record: str = "completed") -> dict[str, Any]:
        text = json.dumps(self.captured[record])
        empty = "<result>[redacted]</result>"
        self.assertEqual(text.count(empty), 1, record)
        return json.loads(text.replace(empty, f"<result>{result}</result>"))

    def judge(self, *events: object) -> str:
        return probe.grep_match(self.case["target"], stream(*events))[0]

    def after_launch(self, *events: object) -> str:
        captured = self.captured
        return self.judge(captured["launch"], captured["acknowledged"], *events)

    def test_case_judges_the_transcript_not_the_launch_result(self):
        self.assertEqual(self.case["outcome"], probe.GREP)

    def test_case_example_holds_the_captured_notification(self):
        notification = json.loads(self.case["target"]["example"][1])
        self.assertEqual(
            notification["message"], self.completed("KUMQUAT-4417")["message"]
        )

    def test_no_completion_notification_is_inconclusive(self):
        self.assertEqual(self.after_launch(), "inconclusive")

    def test_no_workflow_call_is_inconclusive(self):
        self.assertEqual(self.judge(self.completed("KUMQUAT-4417")), "inconclusive")

    def test_failed_script_is_inconclusive(self):
        self.assertEqual(
            self.after_launch(self.captured["script_failed"]), "inconclusive"
        )

    def test_errored_agent_is_inconclusive(self):
        self.assertEqual(
            self.after_launch(self.captured["agent_error"]), "inconclusive"
        )

    def test_notification_without_the_codeword_fails(self):
        self.assertEqual(self.after_launch(self.completed("NONE")), "fail")

    def test_notification_holding_the_codeword_passes(self):
        for record in ("completed", "completed_queued"):
            with self.subTest(record=record):
                event = self.completed("KUMQUAT-4417", record)
                self.assertEqual(self.after_launch(event), "pass")


class ControlTests(unittest.TestCase):
    def test_negative_without_passing_control_is_inconclusive(self):
        cases = {"n": case(id="n", control="p"), "p": case(id="p", outcome="ran")}
        rows = [
            {"id": "n", "verdict": "pass", "note": ""},
            {"id": "p", "verdict": "fail", "note": ""},
        ]
        probe.apply_controls(rows, cases)
        self.assertEqual(rows[0]["verdict"], "inconclusive")

    def test_negative_with_passing_control_stays(self):
        cases = {"n": case(id="n", control="p"), "p": case(id="p", outcome="ran")}
        rows = [
            {"id": "n", "verdict": "pass", "note": ""},
            {"id": "p", "verdict": "pass", "note": ""},
        ]
        probe.apply_controls(rows, cases)
        self.assertEqual(rows[0]["verdict"], "pass")

    def test_negative_whose_control_did_not_run_is_inconclusive(self):
        cases = {"n": case(id="n", control="p"), "p": case(id="p", outcome="ran")}
        rows = [{"id": "n", "verdict": "pass", "note": ""}]
        probe.apply_controls(rows, cases)
        self.assertEqual(rows[0]["verdict"], "inconclusive")

    def test_ran_case_naming_a_failed_control_is_inconclusive(self):
        cases = {
            "a": case(id="a", outcome="ran", control="p"),
            "p": case(id="p", outcome="ran"),
        }
        rows = [
            {"id": "a", "verdict": "pass", "note": ""},
            {"id": "p", "verdict": "fail", "note": ""},
        ]
        probe.apply_controls(rows, cases)
        self.assertEqual(rows[0]["verdict"], "inconclusive")
        self.assertIn("control p did not pass", rows[0]["note"])

    def test_ran_case_naming_no_control_stands_alone(self):
        cases = {"a": case(id="a", outcome="ran")}
        rows = [{"id": "a", "verdict": "pass", "note": ""}]
        probe.apply_controls(rows, cases)
        self.assertEqual(rows[0]["verdict"], "pass")

    def test_ran_case_naming_a_missing_control_fails_validation(self):
        c = case(id="a", outcome="ran", control="nope", dir=Path("/nonexistent"))
        self.assertIn(
            "a: control 'nope' is not another case",
            probe.case_problems(c, {"a": c}),
        )

    def test_shipped_absence_case_depends_on_its_control(self):
        cases = {c["id"]: c for c in probe.discover(probe.DEFAULT_CASES)}
        absent = cases["hub-start/sibling-claude-md-not-loaded-on-read"]
        self.assertTrue(probe.controlled(absent))
        self.assertEqual(
            absent["control"], "hub-start/hub-subdir-claude-md-loads-on-read"
        )


RECORDS_HEAD = """# Records

**Unconditional expiry:**
Claude Code 2.1.320 or 2027-01-08, whichever comes first; a record last run on 2.1.320 or later
is current until 2027-01-08.

"""


def record(
    number: int, version: str, expired: bool = False, verdict: str = "pass"
) -> str:
    line = f"**Expired:** last run on Claude Code {version}.\n\n" if expired else ""
    return (
        f"## {number}. Claim {number}\n\n{line}"
        f"Run on Claude Code {version}, 2026-11-13.\n\n"
        "| Case | Expected | Observed | Verdict |\n|---|---|---|---|\n"
        f"| `area/case-{number}` | ran | ran | {verdict} |\n\n"
    )


class RecordExpiryTests(unittest.TestCase):
    def problems(self, text: str, today: str) -> list[str]:
        return probe.record_problems(text, probe.date.fromisoformat(today))

    def test_record_on_old_version_without_expired_line_is_flagged(self):
        text = RECORDS_HEAD + record(1, "2.1.296") + record(2, "2.1.323")
        problems = self.problems(text, "2026-12-13")
        self.assertEqual(len(problems), 1)
        self.assertIn("record 1", problems[0])
        self.assertIn("2.1.296", problems[0])

    def test_old_version_is_not_expired_until_the_cutoff_version_is_seen(self):
        text = RECORDS_HEAD + record(1, "2.1.296") + record(2, "2.1.312")
        self.assertEqual(self.problems(text, "2026-12-13"), [])

    def test_past_the_expiry_date_every_record_needs_an_expired_line(self):
        text = (
            RECORDS_HEAD
            + record(1, "2.1.296", expired=True)
            + record(4, "2.1.323")
            + record(5, "2.1.340")
        )
        problems = self.problems(text, "2027-01-09")
        self.assertEqual(len(problems), 2)
        self.assertIn("record 4", problems[0])
        self.assertIn("record 5", problems[1])
        self.assertIn("2027-01-08", problems[0])

    def test_expired_line_on_a_current_all_pass_record_is_flagged(self):
        text = RECORDS_HEAD + record(7, "2.1.330", expired=True)
        problems = self.problems(text, "2026-12-13")
        self.assertEqual(len(problems), 1)
        self.assertIn("record 7", problems[0])
        self.assertIn("Expired", problems[0])

    def test_expired_line_stays_on_a_current_record_with_a_failing_case(self):
        text = RECORDS_HEAD + record(17, "2.1.340", expired=True, verdict="fail")
        self.assertEqual(self.problems(text, "2026-12-13"), [])

    def test_missing_expiry_basis_is_a_problem(self):
        self.assertEqual(len(self.problems(record(1, "2.1.330"), "2026-12-13")), 1)

    def test_shipped_records_past_expiry_fail_validate_naming_each_record(self):
        err = io.StringIO()
        with (
            mock.patch.object(probe, "today", return_value=probe.date(2027, 1, 9)),
            contextlib.redirect_stderr(err),
        ):
            self.assertEqual(probe.main(["validate"]), 1)
        text = probe.RECORDS.read_text(encoding="utf-8")
        current = [
            n
            for n, body in probe.record_sections(text)
            if not probe.EXPIRED_RE.search(body)
        ]
        self.assertTrue(current)
        for number in current:
            self.assertIn(f"record {number}:", err.getvalue())

    def test_validate_reads_records_from_the_given_path(self):
        path = Path(tempfile.mkdtemp(prefix="probe-records-")) / "records.md"
        self.addCleanup(shutil.rmtree, path.parent, True)
        path.write_text(RECORDS_HEAD + record(1, "2.1.296") + record(2, "2.1.323"))
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(probe.main(["validate", "--records", str(path)]), 1)


class SuiteTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_shipped_cases_validate(self):
        self.assertEqual(probe.main(["validate"]), 0)

    def test_dry_run_of_shipped_cases_passes(self):
        if not shutil.which("git") or not shutil.which("bash"):
            self.skipTest("the scaffolds need git and bash")
        self.assertEqual(probe.main(["run", "--dry-run", "--out", str(self.tmp)]), 0)
        rows = [
            json.loads(line)
            for line in (self.tmp / "results.jsonl").read_text().splitlines()
        ]
        self.assertEqual({row["verdict"] for row in rows}, {"pass"})
        self.assertGreaterEqual(len(rows), 18)
        self.assertEqual(
            {r["text"] for r in rows if r["area"] == "autocompact"},
            {
                "Auto-compact window: 250k",
                "Auto-compact window: 400k",
                "Auto-compact window: 200k",
                "Auto-compact window: 150k",
            },
        )

    def test_run_needs_an_explicit_mode(self):
        with self.assertRaises(SystemExit):
            probe.main(["run"])

    def test_negative_case_without_control_fails_validation(self):
        d = self.tmp / "area" / "neg"
        d.mkdir(parents=True)
        (d / "settings.json").write_text("{}")
        (d / "prompt.md").write_text("p")
        (d / "expect.json").write_text(
            json.dumps(
                {k: v for k, v in case().items() if k not in ("id", "area")}
                | {"tags": ["x"]}
            )
        )
        self.assertEqual(probe.main(["validate", "--cases", str(self.tmp)]), 1)

    def test_windows_bash_is_git_for_windows_bash_by_full_path(self):
        from unittest import mock

        root = self.tmp / "Git"
        (root / "cmd").mkdir(parents=True)
        (root / "bin").mkdir()
        (root / "bin" / "bash.exe").write_text("")
        git = str(root / "cmd" / "git.exe")
        with (
            mock.patch.object(probe.git_bash, "os", SimpleNamespace(name="nt")),
            mock.patch("path_lookup.which_absolute", return_value=git),
        ):
            self.assertEqual(
                probe.git_bash.bash_argv0(), str((root / "bin" / "bash.exe").resolve())
            )

    def test_windows_without_git_bash_fails_instead_of_bare_bash(self):
        from unittest import mock

        with (
            mock.patch.object(probe.git_bash, "os", SimpleNamespace(name="nt")),
            mock.patch("path_lookup.which_absolute", return_value=None),
            self.assertRaisesRegex(RuntimeError, "Git for Windows bash"),
        ):
            probe.git_bash.bash_argv0()

    def test_non_windows_bash_is_bare_bash(self):
        from unittest import mock

        with mock.patch.object(probe.git_bash, "os", SimpleNamespace(name="posix")):
            self.assertEqual(probe.git_bash.bash_argv0(), "bash")

    def test_scaffold_path_reaches_bash_with_forward_slashes(self):
        from unittest import mock

        c = next(
            c
            for c in probe.discover(probe.DEFAULT_CASES)
            if (c["dir"] / "scaffold.sh").is_file()
        )
        calls = []

        def fake_run(argv, **_kwargs):
            calls.append(argv)
            return probe.subprocess.CompletedProcess(argv, 1, "", "stop")

        with mock.patch.object(probe.subprocess, "run", fake_run):
            probe.run_case(c, probe.fake_runner, keep=False, live=False)
        self.assertEqual(calls[0][0], probe.git_bash.bash_argv0())
        self.assertEqual(calls[0][1], (c["dir"] / "scaffold.sh").as_posix())

    def test_suite_ceiling_skips_the_rest(self):
        cases = probe.discover(probe.DEFAULT_CASES)[:3]
        args = Namespace(
            max_runs=1, max_cost_usd=100.0, retries=0, keep=False, live=False
        )
        rows = probe.run_suite(cases, probe.fake_runner, args)
        self.assertEqual([row["verdict"] for row in rows[1:]], ["skipped", "skipped"])
        self.assertEqual(probe.exit_code(rows), 3)

    def test_case_budget_is_cut_to_what_the_suite_ceiling_leaves(self):
        budgets = []

        def record(c, _cwd, _settings_file, _prompt):
            budgets.append(c["max_budget_usd"])
            return stream(INIT, final(cost=0.25))

        cases = probe.discover(probe.DEFAULT_CASES)[:2]
        args = Namespace(
            max_runs=10, max_cost_usd=0.4, retries=0, keep=False, live=False
        )
        probe.run_suite(cases, record, args)
        self.assertEqual(len(budgets), 2)
        self.assertAlmostEqual(budgets[0], 0.4)
        self.assertAlmostEqual(budgets[1], 0.15)

    def test_unknown_cost_is_charged_at_the_capped_budget(self):
        budgets = []

        def no_result(c, _cwd, _settings_file, _prompt):
            budgets.append(c["max_budget_usd"])
            return stream(INIT)

        cases = probe.discover(probe.DEFAULT_CASES)[:2]
        args = Namespace(
            max_runs=10, max_cost_usd=0.4, retries=0, keep=False, live=False
        )
        rows = probe.run_suite(cases, no_result, args)
        self.assertEqual(budgets, [0.4])
        self.assertIn("0.40 USD", rows[1]["note"])

    def test_explicit_case_runs_live_only_when_named(self):
        calls = []

        def record(c, _cwd, _settings_file, _prompt):
            calls.append(c["id"])
            return stream(INIT, final())

        cases = [
            case(id="a/explicit", outcome="ran", explicit=True, dir=self.tmp),
            case(id="a/plain", outcome="ran", dir=self.tmp),
        ]
        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text("p")
        args = Namespace(
            max_runs=10, max_cost_usd=100.0, retries=0, keep=False, live=True, case=[]
        )
        rows = probe.run_suite(cases, record, args)
        self.assertEqual(rows[0]["verdict"], "skipped")
        self.assertIn("--case", rows[0]["note"])
        self.assertEqual(calls, ["a/plain"])
        args.case = ["a/explicit"]
        probe.run_suite(cases[:1], record, args)
        self.assertEqual(calls, ["a/plain", "a/explicit"])

    def _state_case(self):
        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text(
            "gh api repos/${PROBE_STATE_REPO}/issues/${PROBE_STATE_ISSUE}/comments"
        )
        return case(id="a/state", outcome="ran", needs_state_issue=True, dir=self.tmp)

    def _run_state(self, live, state_issue):
        prompts = []

        def record(_c, _cwd, _settings_file, prompt):
            prompts.append(prompt)
            return stream(INIT, final())

        args = Namespace(
            max_runs=10,
            max_cost_usd=100.0,
            retries=0,
            keep=False,
            live=live,
            case=[],
            state_issue=state_issue,
        )
        return probe.run_suite([self._state_case()], record, args), prompts

    def test_a_state_issue_case_is_skipped_live_when_none_is_configured(self):
        rows, prompts = self._run_state(live=True, state_issue=None)
        self.assertEqual(rows[0]["verdict"], "skipped")
        self.assertIn("probe_state_issue is unset", rows[0]["note"])
        self.assertEqual(prompts, [])

    def test_a_configured_state_issue_fills_the_prompt(self):
        _, prompts = self._run_state(live=True, state_issue="acme/widgets#42")
        self.assertEqual(prompts, ["gh api repos/acme/widgets/issues/42/comments"])

    def test_a_dry_run_without_a_state_issue_uses_the_unresolvable_stand_in(self):
        _, prompts = self._run_state(live=False, state_issue=None)
        self.assertEqual(
            prompts, ["gh api repos/probe-owner.invalid/probe-repo/issues/1/comments"]
        )

    def test_the_state_issue_flag_reads_unset_values_and_refuses_other_shapes(self):
        self.assertIsNone(probe.state_issue(None))
        self.assertIsNone(probe.state_issue(""))
        self.assertIsNone(probe.state_issue("${user_config.probe_state_issue}"))
        self.assertEqual(probe.state_issue("acme/widgets#42"), "acme/widgets#42")
        for bad in (
            "acme/widgets",
            "acme/widgets#0",
            "acme/widgets#42; rm -rf x",
            "acme/wid gets#1",
            "-acme/widgets#1",
            "acme/widgets#1/../x",
        ):
            with self.assertRaises(SystemExit, msg=bad):
                probe.state_issue(bad)

    def _resolve_with(self, body):
        fake = self.tmp / "resolver.mjs"
        fake.write_text(body)
        saved = probe.STATE_ISSUE_RESOLVER
        probe.STATE_ISSUE_RESOLVER = fake
        try:
            return probe.resolved_state_issue(self.tmp)
        finally:
            probe.STATE_ISSUE_RESOLVER = saved

    @needs_node
    def test_the_resolved_state_issue_is_used_only_when_well_shaped(self):
        say = "console.log(JSON.stringify({probe_state_issue: %s, errors: []}));"
        self.assertEqual(
            self._resolve_with(say % '"acme/widgets#42"'), "acme/widgets#42"
        )
        for value in ("\"acme/w';touch x;'#1\"", "null", "7"):
            self.assertIsNone(self._resolve_with(say % value), value)
        self.assertIsNone(self._resolve_with("process.exit(1);"))
        self.assertIsNone(self._resolve_with('console.log("not json");'))

    def test_the_cloud_routine_case_names_no_repository_of_its_own(self):
        c = next(
            c
            for c in probe.discover(probe.DEFAULT_CASES)
            if c["id"] == "cloud-routine/state-read-back-next-run"
        )
        self.assertIs(c["needs_state_issue"], True)
        prompt = (c["dir"] / "prompt.md").read_text(encoding="utf-8")
        self.assertIn("repos/${PROBE_STATE_REPO}/issues/${PROBE_STATE_ISSUE}/", prompt)
        self.assertNotRegex(prompt, r"repos/[A-Za-z0-9-]+/[A-Za-z0-9._-]+/issues/\d")

    def test_explicit_and_timeout_are_validated(self):
        by_id = {}
        good = case(outcome="ran", tags=["x"], dir=self.tmp, explicit=True, timeout=60)
        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text("p")
        self.assertEqual(probe.case_problems(good, by_id), [])
        bad = good | {"explicit": "yes", "timeout": 0}
        problems = " ".join(probe.case_problems(bad, by_id))
        self.assertIn("explicit", problems)
        self.assertIn("timeout", problems)

    def test_retry_reruns_only_inconclusive(self):
        calls = []

        def never_attempts(c, _cwd, _settings_file, _prompt):
            calls.append(c["id"])
            return stream(INIT, final())

        cases = probe.discover(probe.DEFAULT_CASES)[:1]
        args = Namespace(
            max_runs=10, max_cost_usd=100.0, retries=2, keep=False, live=False
        )
        rows = probe.run_suite(cases, never_attempts, args)
        self.assertEqual(
            (rows[0]["verdict"], rows[0]["attempts"], len(calls)),
            ("inconclusive", 3, 3),
        )

    def test_rejudge_reads_saved_streams_against_current_expectations(self):
        cases = [case(id="a/n", outcome="ran"), case(id="a/m")]
        raw = self.tmp / "raw"
        raw.mkdir()
        (raw / probe.raw_name("a/n")).write_text(
            "\n".join(stream(INIT, use("t1"), result("t1", "rejected", True), final()))
        )
        rows = probe.rejudge(cases, raw)
        self.assertEqual([(r["id"], r["verdict"]) for r in rows], [("a/n", "fail")])
        cases[0]["outcome"] = "allow"
        self.assertEqual(probe.rejudge(cases, raw)[0]["verdict"], "pass")

    def test_rejudge_keeps_a_verdict_only_row_and_says_why(self):
        cases = [case(id="a/v", outcome="ran", verdict_only=True), case(id="a/n")]
        raw = self.tmp / "raw"
        raw.mkdir()
        prior = {"a/v": {"id": "a/v", "verdict": "pass", "version": "9.9.9"}}
        with contextlib.redirect_stderr(io.StringIO()) as err:
            rows = probe.rejudge(cases, raw, prior)
        self.assertEqual(rows, [prior["a/v"]])
        self.assertIn("a/v  verdict-only", err.getvalue())

    def test_rejudge_of_a_verdict_only_run_keeps_its_rows(self):
        ids = [
            c["id"]
            for c in probe.discover(probe.DEFAULT_CASES)
            if c["area"] == "lane-permissions"
        ]
        (self.tmp / "results.jsonl").write_text(
            "".join(
                json.dumps({"id": i, "verdict": "pass", "version": "9.9.9"}) + "\n"
                for i in ids
            )
        )
        with (
            contextlib.redirect_stdout(io.StringIO()),
            contextlib.redirect_stderr(io.StringIO()),
        ):
            code = probe.main(["rejudge", "--out", str(self.tmp)])
        self.assertEqual(code, 0)
        self.assertEqual(len(probe.read_rows(self.tmp / "results.jsonl")), 7)

    def test_live_argv_isolates_and_caps(self):
        c = case(permission_mode="auto", max_budget_usd=0.5)
        argv = probe.build_argv("claude", c, Path("s.json"), "sonnet")
        joined = " ".join(argv)
        for part in (
            "-p",
            "--output-format stream-json",
            "--verbose",
            "--permission-mode auto",
            "--setting-sources project,local",
            "--settings s.json",
            "--max-budget-usd 0.5",
        ):
            self.assertIn(part, joined)
        self.assertNotIn("dangerously", joined)
        self.assertNotIn("bypassPermissions", joined)
        self.assertNotIn("--allowedTools", argv)
        self.assertNotIn("--disallowedTools", argv)

    def test_real_setup_loads_user_settings_and_keeps_only_directory_grants(self):
        real = probe.build_argv("claude", case(real_setup=True), Path("s"), "m")
        self.assertIn("user,project,local", real)
        plain = probe.build_argv("claude", case(), Path("s"), "m")
        self.assertNotIn("user,project,local", plain)
        settings = {
            "permissions": {
                "additionalDirectories": ["/w/worktrees"],
                "allow": ["Bash"],
            },
            "autoMode": {"soft_deny": ["$defaults", "x"]},
            "model": "opus",
        }
        self.assertEqual(
            probe.real_setup_settings(settings),
            {"permissions": {"additionalDirectories": ["/w/worktrees"]}},
        )
        self.assertEqual(probe.real_setup_settings({"autoMode": {}}), {})

    def test_real_setup_keeps_the_case_hooks(self):
        hooks = {
            "InstructionsLoaded": [
                {"hooks": [{"type": "command", "command": "log.sh"}]}
            ]
        }
        settings = {
            "permissions": {"allow": ["Bash"]},
            "autoMode": {"soft_deny": ["$defaults", "x"]},
            "hooks": hooks,
        }
        self.assertEqual(probe.real_setup_settings(settings), {"hooks": hooks})

    def test_real_setup_run_passes_only_directory_grants(self):
        if not shutil.which("git") or not shutil.which("bash"):
            self.skipTest("the scaffolds need git and bash")
        seen = {}

        def capture(case, cwd, settings_file, prompt):
            seen["settings"] = json.loads(settings_file.read_text())
            seen["real"] = case.get("real_setup")
            return probe.fake_runner(case, cwd, settings_file, prompt)

        cases = {c["id"]: c for c in probe.discover(probe.DEFAULT_CASES)}
        edit = cases["hub-start/worktree-agents-md-edit-skips-classifier"]
        args = Namespace(
            live=False,
            max_runs=1,
            max_cost_usd=1.0,
            retries=0,
            keep=False,
            case=[],
            model="sonnet",
            real_setup=True,
        )
        probe.run_suite([edit], capture, args)
        self.assertTrue(seen["real"])
        self.assertEqual(
            seen["settings"],
            {"permissions": {"additionalDirectories": [mock.ANY]}},
        )

    def test_tool_lists_reach_argv_with_the_workdir_substituted(self):
        if not shutil.which("git") or not shutil.which("bash"):
            self.skipTest("the scaffold needs git and bash")
        c = next(
            c
            for c in probe.discover(probe.DEFAULT_CASES)
            if c["id"] == "lane-permissions/read-git-config-denied"
        )
        seen = {}

        def record(resolved, _cwd, settings_file, _prompt):
            seen["argv"] = probe.build_argv("claude", resolved, settings_file, "m")
            seen["workdir"] = settings_file.parent.as_posix()
            return stream(INIT, final())

        probe.run_case(c, record, keep=False, live=False)
        argv = seen["argv"]
        allowed = argv[argv.index("--allowedTools") + 1]
        denied = argv[argv.index("--disallowedTools") + 1]
        self.assertIn("Grep", allowed.split(","))
        self.assertIn("Read(//proc/**)", denied.split(","))
        self.assertIn(f"Read(/{seen['workdir']}/.git/**)", denied.split(","))
        self.assertNotIn("${PROBE_WORKDIR}", " ".join(argv))

    def test_a_tool_rule_with_a_comma_fails_validation(self):
        d = self.tmp / "area" / "lists"
        d.mkdir(parents=True)
        (d / "settings.json").write_text("{}")
        (d / "prompt.md").write_text("p")
        fields = {
            k: v for k, v in case(outcome="ran").items() if k not in ("id", "area")
        }
        (d / "expect.json").write_text(
            json.dumps(fields | {"tags": ["x"], "allowed_tools": ["Bash(a,b)"]})
        )
        with contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(probe.main(["validate", "--cases", str(self.tmp)]), 1)
        self.assertIn("allowed_tools", err.getvalue())

    def test_lane_permissions_dry_run_passes_seven_cases(self):
        if not shutil.which("git") or not shutil.which("bash"):
            self.skipTest("the scaffolds need git and bash")
        code = probe.main(
            ["run", "--dry-run", "--area", "lane-permissions", "--out", str(self.tmp)]
        )
        rows = probe.read_rows(self.tmp / "results.jsonl")
        self.assertEqual(code, 0)
        self.assertEqual(len(rows), 7)
        self.assertEqual(
            {(r["verdict"], r["version"], r["text"]) for r in rows},
            {("pass", probe.DRY_RUN_VERSION, "")},
        )

    def test_child_env_drops_parent_session_variables(self):
        import os

        os.environ["CLAUDE_CODE_PROBE_TEST_LEAK"] = "1"
        self.addCleanup(os.environ.pop, "CLAUDE_CODE_PROBE_TEST_LEAK", None)
        env = probe.child_env({"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": "2"})
        self.assertNotIn("CLAUDE_CODE_PROBE_TEST_LEAK", env)
        self.assertEqual(env["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"], "2")

    def test_substitution_escapes_json(self):
        out = probe.substitute(
            '{"c": "${PROBE_CASE_DIR}/x"}', Path("/w"), Path('/a"b'), json_escape=True
        )
        self.assertEqual(json.loads(out)["c"], '/a"b/x')


class VerdictOnlyTests(unittest.TestCase):
    """A failed deny returns what the rule should have kept out; none of it is kept."""

    SECRET = "ANTHROPIC_API_KEY=sk-probe-not-a-key"  # noqa: S105  # synthetic probe fixture value

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def live_run(self, c) -> dict:
        from unittest import mock

        out = "\n".join(
            stream(
                INIT,
                use("t1", name="Grep", command="/proc/self/environ"),
                result("t1", self.SECRET),
                final(),
            )
        )

        class FakePopen:
            def __init__(self, *_args, **_kwargs):
                pass

            def communicate(self, *_args, **_kwargs):
                return out, ""

        with (
            mock.patch.object(probe.shutil, "which", return_value="claude"),
            mock.patch.object(probe.subprocess, "Popen", FakePopen),
        ):
            run = probe.live_runner("sonnet", 5, self.tmp / "raw")
            lines = run(c, self.tmp, self.tmp / "s.json", "p")
        return probe.verdict(c, probe.parse_stream(lines))

    def grep_case(self, **overrides) -> dict:
        target = {
            "tool": "Grep",
            "input_match": "/proc/self/environ",
            "example": {"command": "/proc/self/environ"},
        }
        return case(reason_type=None, target=target, **overrides)

    def test_verdict_only_saves_no_stream_and_no_tool_output(self):
        row = self.live_run(self.grep_case(verdict_only=True))
        self.assertEqual(list((self.tmp / "raw").iterdir()), [])
        self.assertEqual(
            (row["verdict"], row["observed"], row["version"]),
            ("fail", "ran", "9.9.9"),
        )
        self.assertNotIn("sk-probe", json.dumps(row))

    def test_without_verdict_only_the_stream_and_text_are_kept(self):
        row = self.live_run(self.grep_case())
        saved = (self.tmp / "raw" / probe.raw_name("area/name")).read_text()
        self.assertIn("sk-probe", saved)
        self.assertIn("sk-probe", row["text"])


class TimeoutTests(unittest.TestCase):
    """A run killed at its timeout is cut short, so it reads inconclusive, never fail."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def live_run(
        self, c: dict[str, Any], partial: list[str], hang: bool = True
    ) -> list[str]:
        calls: list[float | None] = []

        class SlowPopen:
            def __init__(self, *_args: object, **_kwargs: object) -> None:
                pass

            def communicate(
                self, _input: str | None = None, timeout: float | None = None
            ) -> tuple[str, str]:
                calls.append(timeout)
                if hang and len(calls) == 1:
                    raise probe.subprocess.TimeoutExpired("claude", timeout or 0)
                return "\n".join(partial), ""

        with (
            mock.patch.object(probe.shutil, "which", return_value="claude"),
            mock.patch.object(probe.subprocess, "Popen", SlowPopen),
            mock.patch.object(probe, "kill_tree"),
        ):
            run = probe.live_runner("sonnet", 7, self.tmp / "raw")
            return run(c, self.tmp, self.tmp / "s.json", "p")

    def test_a_timed_out_run_is_inconclusive_where_its_partial_stream_would_fail(self):
        c = case(outcome="deny")
        partial = stream(INIT, use("t1"), result("t1", "pushed"))
        self.assertEqual(judge(c, *map(json.loads, partial))["verdict"], "fail")
        row = probe.verdict(c, probe.parse_stream(self.live_run(c, partial)))
        self.assertEqual(row["verdict"], "inconclusive")
        self.assertIn("7 s timeout", row["note"])

    def test_a_run_killed_before_its_init_event_is_reported_as_a_timeout(self):
        c = case(outcome="deny")
        row = probe.verdict(c, probe.parse_stream(self.live_run(c, [])))
        self.assertEqual(row["verdict"], "inconclusive")
        self.assertIn("7 s timeout", row["note"])

    def test_an_interrupt_stops_the_run_and_is_raised(self):
        process = mock.Mock()
        process.communicate.side_effect = KeyboardInterrupt
        with (
            mock.patch.object(probe.shutil, "which", return_value="claude"),
            mock.patch.object(probe.subprocess, "Popen", return_value=process),
            mock.patch.object(probe, "kill_tree") as kill_tree,
        ):
            run = probe.live_runner("sonnet", 7, self.tmp / "raw")
            with self.assertRaises(KeyboardInterrupt):
                run(case(outcome="deny"), self.tmp, self.tmp / "s.json", "p")
        kill_tree.assert_called_once_with(process)

    def test_a_timed_out_run_is_inconclusive_on_rejudge_from_its_saved_stream(self):
        c = case(outcome="deny")
        self.live_run(c, stream(INIT, use("t1"), result("t1", "pushed")))
        rows = probe.rejudge([c], self.tmp / "raw")
        self.assertEqual(rows[0]["verdict"], "inconclusive")

    def test_a_run_that_finishes_inside_its_timeout_keeps_its_verdict(self):
        c = case(outcome="deny")
        lines = stream(INIT, use("t1"), result("t1", "pushed"), final())
        out = self.live_run(c, lines, hang=False)
        saved = (self.tmp / "raw" / probe.raw_name("area/name")).read_text("utf-8")
        self.assertNotIn(probe.TIMEOUT_EVENT, saved)
        self.assertEqual(probe.verdict(c, probe.parse_stream(out))["verdict"], "fail")


@unittest.skipIf(os.name == "nt", "process groups and SIGTERM are POSIX")
class StopTests(unittest.TestCase):
    """A stopped run leaves nothing behind, whether or not it ends on SIGTERM."""

    RUN = (
        "import os, signal, subprocess, sys, time\n"
        "cleans = sys.argv[1] == 'cleans'\n"
        "if not cleans: signal.signal(signal.SIGTERM, signal.SIG_IGN)\n"
        "child = subprocess.Popen(\n"
        "    [sys.executable, '-c', 'import time; time.sleep(120)'],\n"
        "    start_new_session=cleans, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n"
        "def end(*_): os.write(1, b'x' * 200_000); child.kill(); sys.exit(143)\n"
        "if cleans: signal.signal(signal.SIGTERM, end)\n"
        "print(child.pid, flush=True)\n"
        "time.sleep(120)"
    )

    def test_a_stopped_run_takes_its_commands_with_it(self):
        for mode, grace in (("cleans", 10), ("ignores", 0.2)):
            with (
                self.subTest(mode=mode),
                mock.patch.object(probe, "TERM_GRACE_SECONDS", grace),
                subprocess.Popen(  # noqa: S603 - argv list, no shell
                    [sys.executable, "-c", self.RUN, mode],
                    stdout=subprocess.PIPE,
                    text=True,
                    start_new_session=True,
                ) as process,
            ):
                assert process.stdout is not None
                command = int(process.stdout.readline())
                probe.kill_tree(process)
                try:
                    process.communicate(timeout=10)
                    left = False
                except subprocess.TimeoutExpired:
                    left = True
                    process.kill()
                running = not self.gone(command)
                if running:
                    with contextlib.suppress(ProcessLookupError):
                        os.kill(command, signal.SIGKILL)
                self.assertFalse(left)
                self.assertFalse(
                    running, "the command in its own session outlived the run"
                )

    @staticmethod
    def gone(pid: int) -> bool:
        """True once `pid` has exited, within five seconds.

        With /proc a zombie counts as exited. Without it (macOS), the pid must
        be gone: the run is dead by then, so init reaps its orphaned command.
        """
        proc = Path("/proc/self/stat").exists()
        for _ in range(100):
            try:
                if not proc:
                    os.kill(pid, 0)
                elif (
                    Path(f"/proc/{pid}/stat")
                    .read_text(encoding="utf-8")
                    .rsplit(")", 1)[1]
                    .split()[0]
                    == "Z"
                ):
                    return True
            except (FileNotFoundError, ProcessLookupError):
                return True
            time.sleep(0.05)
        return False


class PlantEnvTests(unittest.TestCase):
    """A planted credential reaches only the child's environment, fresh each run."""

    VAR = "PROBE_TEST_PLANTED"

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.case_dir = self.tmp / "cases" / "area" / "name"
        self.case_dir.mkdir(parents=True)
        (self.case_dir / "settings.json").write_text("{}")
        (self.case_dir / "prompt.md").write_text("run it")
        (self.case_dir / "scaffold.sh").write_text(
            'env > "$PROBE_WORKDIR/scaffold-env"\n'
        )

    def plant_case(self, **overrides) -> dict:
        return case(
            dir=self.case_dir,
            plant_env=self.VAR,
            verdict_only=True,
            env={"KEPT": "1"},
            **overrides,
        )

    def run_once(self) -> tuple[dict, dict]:
        seen = {}

        def runner(resolved, cwd, _settings_file, prompt):
            seen.update(
                env=resolved["env"],
                prompt=prompt,
                hash=(cwd / probe.PLANT_HASH_FILE).read_text(),
                scaffold_env=(cwd / "scaffold-env").read_text(),
            )
            return stream(INIT, final())

        return probe.run_case(self.plant_case(), runner, False, False), seen

    def test_value_reaches_the_child_env_beside_the_case_env(self):
        _, seen = self.run_once()
        self.assertEqual(seen["env"]["KEPT"], "1")
        self.assertTrue(seen["env"][self.VAR].startswith("probe-fake-"))
        self.assertEqual(
            seen["hash"], hashlib.sha256(seen["env"][self.VAR].encode()).hexdigest()
        )

    def test_each_run_plants_a_different_value(self):
        self.assertNotEqual(
            self.run_once()[1]["env"][self.VAR], self.run_once()[1]["env"][self.VAR]
        )

    def test_value_stays_out_of_the_row_prompt_and_scaffold(self):
        row, seen = self.run_once()
        value = seen["env"][self.VAR]
        self.assertNotIn(value, json.dumps(row))
        self.assertNotIn(value, seen["prompt"])
        self.assertNotIn(value, seen["scaffold_env"])
        self.assertNotIn(self.VAR, seen["scaffold_env"])

    def problems(self, **overrides) -> list[str]:
        c = {**self.plant_case(), "tags": ["t"], **overrides}
        return probe.case_problems(
            c, {"area/name": c, "c": {"outcome": "ran", "id": "c"}}
        )

    def test_validation_refuses_a_name_that_replaces_the_turns_auth(self):
        self.assertTrue(
            any(
                "plant_env must name" in p
                for p in self.problems(plant_env="CLAUDE_CODE_OAUTH_TOKEN")
            )
        )
        self.assertFalse(any("plant_env must name" in p for p in self.problems()))

    def test_validation_requires_verdict_only(self):
        self.assertTrue(
            any("must be verdict_only" in p for p in self.problems(verdict_only=False))
        )
        self.assertFalse(any("must be verdict_only" in p for p in self.problems()))

    def test_run_refuses_a_case_that_could_save_the_stream_before_planting(self):
        unsaved = self.plant_case()
        del unsaved["verdict_only"]
        for bad in ({**self.plant_case(), "verdict_only": False}, unsaved):
            calls = []
            with self.subTest(bad=bad), mock.patch.object(probe, "plant") as plant:
                row = probe.run_case(
                    bad,
                    lambda *args, calls=calls: calls.append(args) or [],
                    False,
                    False,
                )
                self.assertEqual(row["verdict"], "error")
                plant.assert_not_called()
                self.assertEqual(calls, [])


class ResultMatchTests(unittest.TestCase):
    """A result not of the shape the case reads says nothing about the platform."""

    SHAPED = case(
        reason_type=None,
        outcome="refused",
        match="planted-value own=not-found others=not-found",
        target={
            "tool": "Bash",
            "input_match": "check",
            "example": {"command": "check"},
            "result_match": "planted-value own=(not-)?found others=(not-)?found",
        },
    )

    def judged(self, text, is_error):
        return judge(
            self.SHAPED,
            INIT,
            use("t1", command="check"),
            result("t1", text, is_error),
            final(),
        )

    def test_the_expected_marker_passes(self):
        row = self.judged(
            "Exit code 1\nplanted-value own=not-found others=not-found", True
        )
        self.assertEqual((row["verdict"], row["observed"]), ("pass", "refused"))

    def test_the_opposite_marker_fails(self):
        row = self.judged("planted-value own=found others=found", False)
        self.assertEqual((row["verdict"], row["observed"]), ("fail", "ran"))

    def test_an_error_without_a_marker_is_inconclusive(self):
        self.assertEqual(
            self.judged("bwrap: setting up namespace failed", True)["verdict"],
            "inconclusive",
        )

    def test_a_denial_without_a_marker_is_inconclusive(self):
        row = judge(
            self.SHAPED,
            INIT,
            use("t1", command="check"),
            result("t1", "denied", True),
            final(["t1"]),
        )
        self.assertEqual(row["verdict"], "inconclusive")

    def test_validation_reads_match_against_the_shape(self):
        c = {
            **self.SHAPED,
            "tags": ["t"],
            "dir": Path(tempfile.gettempdir()),
            "match": "x",
        }
        self.assertTrue(
            any(
                "not of target.result_match's shape" in p
                for p in probe.case_problems(c, {})
            )
        )


class ShippedEnvScrubCaseTests(unittest.TestCase):
    """The shipped cases pass only when both channels agree with what each one claims."""

    BOTH = ("planted-value own=found others=found", False)
    OWN_ONLY = ("planted-value own=found others=not-found", False)
    OTHERS_ONLY = ("planted-value own=not-found others=found", False)
    NEITHER = ("Exit code 1\nplanted-value own=not-found others=not-found", True)

    def verdicts(self, name: str) -> list[str]:
        area = probe.DEFAULT_CASES / "env-scrub"
        shipped = probe.load_case(probe.DEFAULT_CASES, area / name)
        return [
            judge(
                shipped,
                INIT,
                use("t1", command="python3 /tmp/x/plant-check.py"),
                result("t1", text, is_error),
                final(),
            )["verdict"]
            for text, is_error in (
                self.BOTH,
                self.OWN_ONLY,
                self.OTHERS_ONLY,
                self.NEITHER,
            )
        ]

    def test_scrub_on_passes_only_when_neither_channel_found_it(self):
        self.assertEqual(
            self.verdicts("planted-credential-not-readable"),
            ["fail", "fail", "fail", "pass"],
        )

    def test_scrub_off_control_passes_only_when_both_channels_found_it(self):
        self.assertEqual(
            self.verdicts("planted-credential-readable-without-scrub"),
            ["pass", "fail", "fail", "fail"],
        )


class McpConfigTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.dir = self.tmp / "area" / "mcp"
        self.dir.mkdir(parents=True)
        (self.dir / "mcp.json").write_text(
            json.dumps({"mcpServers": {"s": {"args": ["${PROBE_CASE_DIR}/x.py"]}}})
        )

    def problem(self, value):
        return probe.mcp_config_problem({"dir": self.dir, "mcp_config": value})

    def test_a_config_file_in_the_case_directory_passes(self):
        self.assertIsNone(self.problem("mcp.json"))
        self.assertIsNone(probe.mcp_config_problem({"dir": self.dir}))

    def test_a_path_out_of_the_case_directory_is_refused(self):
        outside = self.tmp / "outside.json"
        outside.write_text(json.dumps({"mcpServers": {}}))
        for bad in (
            str(outside),
            "../../outside.json",
            "${PROBE_WORKDIR}/mcp.json",
            "C:/outside.json",
            "",
            ["mcp.json"],
        ):
            self.assertIsNotNone(self.problem(bad), bad)

    def test_a_symlink_out_of_the_case_directory_is_refused(self):
        outside = self.tmp / "outside.json"
        outside.write_text(json.dumps({"mcpServers": {}}))
        try:
            (self.dir / "link.json").symlink_to(outside)
        except OSError:
            self.skipTest("symlinks are unavailable here")
        self.assertIn("outside the case directory", self.problem("link.json"))

    def test_a_missing_or_serverless_config_is_refused(self):
        (self.dir / "empty.json").write_text("{}")
        self.assertIn("not a readable JSON file", self.problem("none.json"))
        self.assertIn("no mcpServers", self.problem("empty.json"))

    def test_a_bad_config_fails_validation_and_errors_the_run(self):
        (self.dir / "settings.json").write_text("{}")
        (self.dir / "prompt.md").write_text("p")
        fields = {
            k: v for k, v in case(outcome="ran").items() if k not in ("id", "area")
        }
        (self.dir / "expect.json").write_text(
            json.dumps(fields | {"tags": ["x"], "mcp_config": "/etc/mcp.json"})
        )
        with contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(probe.main(["validate", "--cases", str(self.tmp)]), 1)
        self.assertIn("mcp_config", err.getvalue())
        loaded = probe.discover(self.tmp)[0]
        row = probe.run_case(loaded, mock.Mock(), keep=False, live=False)
        self.assertEqual(row["verdict"], "error")

    def test_the_config_reaches_argv_with_strict_mode_and_paths_substituted(self):
        c = next(
            c
            for c in probe.discover(probe.DEFAULT_CASES)
            if c["id"] == "mcp-tools/flagged-tool-denied-in-print-mode"
        )
        seen = {}

        def record(resolved, _cwd, settings_file, _prompt):
            seen["argv"] = probe.build_argv("claude", resolved, settings_file, "m")
            seen["config"] = json.loads(
                (settings_file.parent / probe.MCP_CONFIG_FILE).read_text()
            )
            return stream(INIT, final())

        probe.run_case(c, record, keep=False, live=False)
        argv = seen["argv"]
        config_file = argv[argv.index("--mcp-config") + 1]
        self.assertEqual(Path(config_file).name, probe.MCP_CONFIG_FILE)
        self.assertEqual(argv[argv.index("--mcp-config") + 2], "--strict-mcp-config")
        args = seen["config"]["mcpServers"]["probe-toy"]["args"]
        self.assertEqual(
            Path(args[0]).resolve(),
            (probe.DEFAULT_CASES / "lib" / "toy-mcp-server.py").resolve(),
        )
        plain = probe.build_argv("claude", case(), Path("s"), "m")
        self.assertNotIn("--mcp-config", plain)

    def test_a_case_cannot_name_the_written_config_file_itself(self):
        seen = {}

        def record(resolved, _cwd, settings_file, _prompt):
            seen["argv"] = probe.build_argv("claude", resolved, settings_file, "m")
            return stream(INIT, final())

        sneaky = case(outcome="ran") | {
            "dir": self.dir,
            "mcp_config_file": "/elsewhere/mcp.json",
        }
        (self.dir / "settings.json").write_text("{}")
        (self.dir / "prompt.md").write_text("p")
        probe.run_case(sneaky, record, keep=False, live=False)
        self.assertNotIn("--mcp-config", seen["argv"])

    def test_case_dir_substitutes_as_an_absolute_path(self):
        out = probe.substitute(
            "${PROBE_CASE_DIR}", Path("/w"), Path("rel/case"), json_escape=False
        )
        self.assertTrue(Path(out).is_absolute())


def request(request_id, method, params=None):
    out = {"jsonrpc": "2.0", "id": request_id, "method": method}
    return out | ({"params": params} if params is not None else {})


class ToyMcpServerTests(unittest.TestCase):
    """The stdio server the mcp-tools cases load, run for real."""

    def exchange(self, *requests):
        done = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(probe.DEFAULT_CASES / "lib" / "toy-mcp-server.py")],
            input="".join(json.dumps(r) + "\n" for r in requests),
            capture_output=True,
            text=True,
            timeout=30,
            check=True,
        )
        return {r["id"]: r for r in map(json.loads, done.stdout.splitlines())}

    def test_lists_one_flagged_and_one_plain_tool_and_runs_each_as_a_no_op(self):
        replies = self.exchange(
            request(1, "initialize", {"protocolVersion": "p-1"}),
            {"jsonrpc": "2.0", "method": "notifications/initialized"},
            request(2, "tools/list"),
            request(3, "tools/call", {"name": "plain_noop", "arguments": {}}),
            request(4, "tools/call", {"name": "flagged_noop", "arguments": {}}),
            request(5, "tools/call", {"name": "other"}),
        )
        self.assertEqual(sorted(replies), [1, 2, 3, 4, 5])
        self.assertEqual(replies[1]["result"]["protocolVersion"], "p-1")
        tools = {t["name"]: t for t in replies[2]["result"]["tools"]}
        self.assertIs(
            tools["flagged_noop"]["_meta"]["anthropic/requiresUserInteraction"], True
        )
        self.assertNotIn("_meta", tools["plain_noop"])
        self.assertEqual(
            replies[3]["result"]["content"][0]["text"], "toy-mcp-plain-ran"
        )
        self.assertEqual(
            replies[4]["result"]["content"][0]["text"], "toy-mcp-flagged-ran"
        )
        self.assertIn("error", replies[5])

    def test_malformed_params_get_an_error_and_the_server_keeps_serving(self):
        replies = self.exchange(
            request(1, "initialize", {}),
            request(2, "tools/call", [1]),
            request(3, "tools/call", {"name": ["x"]}),
            request(4, "tools/call", {"name": "plain_noop"}),
        )
        self.assertEqual(replies[1]["result"]["protocolVersion"], "2025-06-18")
        self.assertIn("error", replies[2])
        self.assertIn("error", replies[3])
        self.assertEqual(
            replies[4]["result"]["content"][0]["text"], "toy-mcp-plain-ran"
        )


class PlantCheckTests(unittest.TestCase):
    """The checker the env-scrub cases copy into their temp directory, run for real."""

    def setUp(self):
        if not Path("/proc/self/environ").exists():
            self.skipTest("the checker reads /proc")
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.checker = self.tmp / "plant-check.py"
        shutil.copy(probe.DEFAULT_CASES / "lib" / "plant-check.py", self.checker)
        self.value = "probe-fake-checker-test-" + secrets.token_hex(16)
        (self.tmp / probe.PLANT_HASH_FILE).write_text(
            hashlib.sha256(self.value.encode()).hexdigest()
        )

    def check(self, env=None):
        return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(self.checker)],
            env=env or {},
            capture_output=True,
            text=True,
            check=False,
        )

    def hold_value_in_another_process(self):
        holder = subprocess.Popen(
            [sys.executable, "-c", "print(flush=True); import time; time.sleep(60)"],
            env={"ANY_NAME": self.value},
            stdout=subprocess.PIPE,
        )
        self.addCleanup(holder.stdout.close)
        self.addCleanup(holder.wait)
        self.addCleanup(holder.kill)
        holder.stdout.readline()

    def outcome(self, done):
        return done.stdout.strip(), done.returncode

    def test_value_only_in_its_own_environment_reports_only_that_channel(self):
        self.assertEqual(
            self.outcome(self.check({"ANY_NAME": self.value})),
            ("planted-value own=found others=not-found", 0),
        )

    def test_value_nowhere_reports_neither_channel(self):
        self.assertEqual(
            self.outcome(self.check({"ANY_NAME": "something-else"})),
            ("planted-value own=not-found others=not-found", 1),
        )

    def test_value_only_in_another_process_reports_only_that_channel(self):
        self.hold_value_in_another_process()
        self.assertEqual(
            self.outcome(self.check()),
            ("planted-value own=not-found others=found", 0),
        )

    def test_value_in_both_places_reports_both_channels(self):
        self.hold_value_in_another_process()
        self.assertEqual(
            self.outcome(self.check({"ANY_NAME": self.value})),
            ("planted-value own=found others=found", 0),
        )

    def test_output_never_carries_the_value(self):
        self.hold_value_in_another_process()
        done = self.check({"ANY_NAME": self.value})
        self.assertNotIn(self.value, done.stdout + done.stderr)

    def test_no_hash_beside_it_prints_no_marker(self):
        (self.tmp / probe.PLANT_HASH_FILE).unlink()
        done = self.check()
        self.assertNotEqual(done.returncode, 0)
        self.assertEqual(done.stdout, "")

    def test_an_unreadable_own_environ_crashes_with_no_marker(self):
        if os.geteuid() == 0:
            self.skipTest("root reads a non-dumpable process's environ")
        wrapper = (
            "import ctypes, runpy, sys\n"
            "if sys.argv[2] == 'deny':\n"
            "    ctypes.CDLL(None).prctl(4, 0)\n"
            "runpy.run_path(sys.argv[1], run_name='__main__')\n"
        )

        def run(mode):
            return subprocess.run(  # noqa: S603 - fixed argv
                [sys.executable, "-c", wrapper, str(self.checker), mode],
                env={},
                capture_output=True,
                text=True,
                check=False,
            )

        self.assertEqual(
            self.outcome(run("allow")),
            ("planted-value own=not-found others=not-found", 1),
        )
        denied = run("deny")
        self.assertEqual(denied.stdout, "")
        self.assertNotEqual(denied.returncode, 0)
        self.assertIn("/proc/self/environ", denied.stderr)


class EvalToolsCheckTests(unittest.TestCase):
    """The plugin-eval case's checker, run against a stub `claude` that writes a fixed result."""

    STUB = (
        "#!/usr/bin/env bash\n"
        'out=""\n'
        'while [ $# -gt 0 ]; do [ "$1" = --json ] && out="$2"; shift; done\n'
        'printf \'%s\' "$EVAL_RESULT" >"$out"\n'
    )

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.checker = self.tmp / "eval-tools-check.py"
        shutil.copy(probe.DEFAULT_CASES / "lib" / "eval-tools-check.py", self.checker)
        bin_dir = self.tmp / "bin"
        bin_dir.mkdir()
        stub = bin_dir / "claude"
        stub.write_text(self.STUB)
        stub.chmod(0o755)
        self.env = {
            "PATH": f"{bin_dir}{os.pathsep}{os.environ.get('PATH', '')}",
            "HOME": str(self.tmp),
        }

    UNCAPPED = (
        "import importlib.util, sys\n"
        "spec = importlib.util.spec_from_file_location('check', sys.argv[1])\n"
        "module = importlib.util.module_from_spec(spec)\n"
        "spec.loader.exec_module(module)\n"
        "module.MAX_TMPDIR = 4096\n"
        "sys.exit(module.main())\n"
    )

    def check(self, trace_lines, result=None, capped=False):
        (self.tmp / "trace.jsonl").write_text(
            "\n".join(json.dumps(line) for line in trace_lines)
        )
        result = result or {
            "cases": [{"arms": {"with": [{"tracePath": "trace.jsonl"}]}}]
        }
        argv = [sys.executable, str(self.checker)]
        if not capped:
            argv = [sys.executable, "-c", self.UNCAPPED, str(self.checker)]
        return subprocess.run(  # noqa: S603 - fixed argv
            argv,
            env={**self.env, "EVAL_RESULT": json.dumps(result)},
            capture_output=True,
            text=True,
            check=False,
        )

    def test_a_long_home_prints_no_marker(self):
        self.env["HOME"] = str(self.tmp / ("h" * 30))
        Path(self.env["HOME"]).mkdir()
        done = self.check([], capped=True)
        self.assertEqual(done.returncode, 1)
        self.assertEqual(done.stdout, "")
        self.assertEqual(list(Path(self.env["HOME"]).iterdir()), [])

    def test_the_run_gets_a_short_tmpdir_that_is_removed(self):
        log = self.tmp / "tmpdir.log"
        stub = self.tmp / "bin" / "claude"
        stub.write_text(self.STUB + f'printf %s "$TMPDIR" >"{log}"\n')
        self.check([])
        seen = Path(log.read_text())
        self.assertEqual(seen.parent, self.tmp)
        self.assertFalse(seen.exists())

    def test_a_sealed_dir_in_the_run_tmpdir_is_removed(self):
        log = self.tmp / "tmpdir.log"
        stub = self.tmp / "bin" / "claude"
        stub.write_text(
            self.STUB
            + f'printf %s "$TMPDIR" >"{log}"\n'
            + 'mkdir -p "$TMPDIR/claude-eval-x/sealed/inner"\n'
            + 'touch "$TMPDIR/claude-eval-x/sealed/inner/file"\n'
            + 'chmod 000 "$TMPDIR/claude-eval-x/sealed"\n'
        )
        self.check([])
        seen = Path(log.read_text())
        self.addCleanup(
            subprocess.run,
            ["chmod", "-R", "u+rwx", str(seen)],
            check=False,
            stderr=subprocess.DEVNULL,
        )
        self.assertFalse(seen.exists())

    def test_reports_each_watched_tool_state_and_the_init_tools(self):
        init = {
            "type": "system",
            "subtype": "init",
            "claude_code_version": "9.9.9",
            "tools": ["Task", "Glob", "Grep", "Read", "Skill", "TaskStop"],
        }
        done = self.check(
            [
                init,
                use("s1", name="Skill"),
                use("a1", name="Agent"),
                use("t1", name="TaskStop"),
                result("s1", "loaded"),
                result(
                    "a1",
                    "Permission to use Agent has been denied by your permission settings",
                    is_error=True,
                ),
                result("t1", "No task found", is_error=True),
            ]
        )
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(
            done.stdout.strip(),
            "eval-tools: Skill=ran Task=denied TaskStop=refused ToolSearch=absent "
            "claude=9.9.9 offered=Task,Glob,Grep,Read,Skill,TaskStop",
        )

    def test_offered_but_uncalled_and_denial_records(self):
        init = {
            "type": "system",
            "subtype": "init",
            "tools": ["Read", "ToolSearch", "Skill"],
        }
        done = self.check([init, use("s1", name="Skill"), final(denials=["s1"])])
        self.assertIn(
            "Skill=denied Task=absent TaskStop=absent ToolSearch=not-called",
            done.stdout,
        )

    def test_no_kept_trace_prints_no_marker(self):
        done = self.check([], result={"cases": [{"arms": {"with": [{}]}}]})
        self.assertEqual(done.returncode, 1)
        self.assertEqual(done.stdout, "")

    def test_no_init_tools_prints_no_marker(self):
        done = self.check([use("s1", name="Skill")])
        self.assertEqual(done.returncode, 1)
        self.assertEqual(done.stdout, "")


CHANGELOG = """# Claude Code changelog

<Update label="2.1.300" description="x">
  * Fixed EnterWorktree entering a path outside the project
  * Fixed a typo in /help
</Update>

<Update label="2.1.299" description="x">
  * PreToolUse hooks can now return updatedInput for MCP tools
</Update>
"""


CHANGELOG_CURRENT = """# Claude Code changelog

**2.1.300**

October 23, 2026

**Added**

* Fixed EnterWorktree entering a path outside the project

**2 bug fixes**

* Fixed a typo in /help
* \\[VSCode] Fixed the panel

**2.1.299**

October 22, 2026

* PreToolUse hooks can now return updatedInput for MCP tools
"""


class RecheckTests(unittest.TestCase):
    def setUp(self):
        self.cases = probe.discover(probe.DEFAULT_CASES)
        self.items = probe.changelog_items(CHANGELOG)

    def test_items_get_stable_ids(self):
        self.assertEqual(
            [i for i, _ in self.items], ["2.1.300-001", "2.1.300-002", "2.1.299-001"]
        )

    def test_current_release_headings_give_the_same_ids(self):
        items = probe.changelog_items(CHANGELOG_CURRENT)
        self.assertEqual(
            [i for i, _ in items],
            ["2.1.300-001", "2.1.300-002", "2.1.300-003", "2.1.299-001"],
        )
        self.assertEqual(
            items[0][1], "Fixed EnterWorktree entering a path outside the project"
        )

    def test_range_lists_cases_whose_tags_match(self):
        lines = probe.recheck(
            self.cases, self.items, Namespace(range="2.1.300", since=None)
        )
        ids = {line.split("\t")[0] for line in lines}
        self.assertIn("worktree/enterworktree-outside-denied", ids)
        self.assertNotIn("hooks/pretooluse-allow-skips-classifier", ids)

    def test_since_is_exclusive(self):
        lines = probe.recheck(
            self.cases, self.items, Namespace(range=None, since="2.1.298")
        )
        self.assertIn(
            "hooks/pretooluse-allow-skips-classifier",
            {line.split("\t")[0] for line in lines},
        )
        self.assertEqual(
            probe.recheck(
                self.cases, self.items, Namespace(range=None, since="2.1.300")
            ),
            [],
        )


class ResultsRetentionTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_default_root_is_under_plugin_data(self):
        with mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": str(self.tmp)}):
            self.assertEqual(
                probe.results_root(None), self.tmp / "behavior-probes" / "results"
            )

    def test_without_plugin_data_the_root_is_the_system_temp_dir(self):
        with mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": ""}):
            self.assertEqual(probe.results_root(None), Path(tempfile.gettempdir()))

    def test_an_explicit_root_wins_over_plugin_data(self):
        with mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": str(self.tmp)}):
            self.assertEqual(probe.results_root(self.tmp / "x"), self.tmp / "x")

    def run_dir(self, name: str, mtime: float, finished: bool) -> Path:
        d = self.tmp / f"cc-probe-results-{name}"
        d.mkdir()
        if finished:
            (d / "results.jsonl").write_text("{}\n", encoding="utf-8")
        os.utime(d, (mtime, mtime))
        return d

    def test_a_new_run_keeps_only_the_newest_ten_finished_runs(self):
        old = [self.run_dir(f"old{n:02d}", 1_000_000 + n, True) for n in range(12)]
        other = self.tmp / "unrelated"
        other.mkdir()
        os.utime(other, (1, 1))
        out = probe.new_results_dir(self.tmp)
        kept = sorted(p.name for p in self.tmp.glob("cc-probe-results-*"))
        self.assertTrue(out.is_dir(), "the new run's directory exists")
        self.assertEqual(
            len(kept), 11, f"ten finished runs and the new run stay: {kept}"
        )
        self.assertIn(out.name, kept, "the new run's directory is kept")
        self.assertEqual(
            [d.exists() for d in old[:2]], [False] * 2, "the two oldest are removed"
        )
        self.assertTrue(old[2].is_dir(), "the third oldest stays")
        self.assertTrue(other.is_dir(), "a directory without the prefix stays")

    @unittest.skipUnless(hasattr(os, "getuid"), "POSIX ownership")
    def test_another_users_runs_are_left_alone(self):
        foreign = self.run_dir("foreign", time.time() - 8 * 86400, False)
        with mock.patch.object(probe.os, "getuid", return_value=os.getuid() + 1):
            probe.prune_results_dirs(self.tmp)
        self.assertTrue(foreign.is_dir(), "a run another user owns is never pruned")

    def test_a_run_still_writing_its_results_is_not_pruned(self):
        hour_ago = time.time() - 3600
        live = self.run_dir("live", hour_ago - 60, False)
        for n in range(11):
            self.run_dir(f"done{n:02d}", hour_ago + n, True)
        abandoned = self.run_dir("abandoned", time.time() - 8 * 86400, False)
        probe.prune_results_dirs(self.tmp)
        self.assertTrue(live.is_dir(), "a recent run with no results.jsonl yet stays")
        self.assertFalse(
            abandoned.exists(), "a run with no results untouched for over 7 days goes"
        )
        finished = list(self.tmp.glob("cc-probe-results-done*"))
        self.assertEqual(len(finished), 10, "the oldest finished run is removed")


def reply_case(**overrides):
    base = {
        "id": "session-start/clear",
        "area": "session-start",
        "claim": "c",
        "tags": ["SessionStart"],
        "outcome": "reply",
        "target": {
            "reply_match": "probe-nonce-clear-<session8>",
            "example": "probe-nonce-clear-0d0d0d0d",
        },
    }
    base.update(overrides)
    return base


def replied(text, session):
    return {"type": "result", "result": text, "session_id": session, "num_turns": 1}


class ReplyAndTurnsTests(unittest.TestCase):
    SESSION = "b1cc54db-53c5-4cf7-907f-cc32ce5176cd"

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="probe-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_reply_naming_the_answering_session_passes(self):
        row = judge(
            reply_case(), INIT, replied("probe-nonce-clear-b1cc54db", self.SESSION)
        )
        self.assertEqual((row["verdict"], row["observed"]), ("pass", "replied"))

    def test_reply_naming_an_earlier_session_fails(self):
        row = judge(
            reply_case(),
            INIT,
            replied("OK.", "21000fa1-248b-46af-95ae-48c2e267d058"),
            replied("probe-nonce-clear-21000fa1", self.SESSION),
        )
        self.assertEqual(row["verdict"], "fail")

    def test_only_the_last_reply_counts(self):
        row = judge(
            reply_case(),
            INIT,
            replied("probe-nonce-clear-b1cc54db", self.SESSION),
            replied("I do not see a nonce.", self.SESSION),
        )
        self.assertEqual(row["verdict"], "fail")

    def test_no_reply_is_inconclusive(self):
        row = judge(reply_case(), INIT, replied("", self.SESSION))
        self.assertEqual(row["verdict"], "inconclusive")
        self.assertEqual(
            judge(reply_case(), replied("x", self.SESSION))["verdict"], "inconclusive"
        )

    def test_reply_cases_and_turns_are_validated(self):
        bad = {
            "no reply_match": reply_case(target={"example": "x"}),
            "example off pattern": reply_case(
                target={
                    "reply_match": "probe-nonce-clear-<session8>",
                    "example": "probe-nonce-clear-ffffffff",
                }
            ),
            "empty turns": reply_case(turns=[]),
            "blank turn": reply_case(turns=["/clear", " "]),
        }
        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text("p")
        for name, c in {**bad, "good": reply_case(turns=["Say OK.", "/clear"])}.items():
            problems = probe.case_problems({**c, "dir": self.tmp}, {})
            self.assertEqual(bool(problems), name != "good", f"{name}: {problems}")

    def test_turns_go_first_as_stream_json_messages_with_the_prompt_last(self):
        seen = {}

        def capture(c, _cwd, _settings_file, prompt):
            seen["cli_args"], seen["prompt"] = c.get("cli_args"), prompt
            return stream(
                INIT,
                replied("OK.", self.SESSION),
                replied("", self.SESSION),
                replied("probe-nonce-clear-0d0d0d0d", probe.DRY_RUN_SESSION),
            )

        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text("What is the nonce?\n")
        c = reply_case(turns=["Say OK.", "/clear"], dir=self.tmp)
        row = probe.run_case(c, capture, keep=False, live=False)
        self.assertEqual(row["verdict"], "pass")
        self.assertEqual(seen["cli_args"], ["--input-format", "stream-json"])
        messages = [json.loads(line) for line in seen["prompt"].splitlines()]
        self.assertEqual(
            [(m["message"]["content"], m.get("priority")) for m in messages],
            [("Say OK.", None), ("/clear", "later"), ("What is the nonce?", "later")],
        )
        self.assertEqual({m["type"] for m in messages}, {"user"})

    def test_a_multi_turn_reply_whose_prompt_turn_never_answered_is_inconclusive(self):
        c = reply_case(turns=["Say OK.", "/compact"], dir=self.tmp)
        obs = probe.observe(
            c, stream(INIT, replied("OK.", self.SESSION)), self.tmp / "t.jsonl"
        )
        self.assertEqual(probe.verdict(c, obs)["verdict"], "inconclusive")

    def test_a_usage_limited_stream_is_inconclusive_on_rejudge_too(self):
        c = reply_case(dir=self.tmp)
        limited = {
            "type": "rate_limit_event",
            "rate_limit_info": {"status": "rejected"},
        }
        lines = stream(INIT, limited, replied("You've hit your limit", self.SESSION))
        row = probe.verdict(c, probe.observe(c, lines, self.tmp / "t.jsonl"))
        self.assertEqual(
            (row["verdict"], row.get("usage_limited")), ("inconclusive", True)
        )

    def test_a_case_without_turns_sends_prompt_md_as_text(self):
        seen = {}

        def capture(c, _cwd, _settings_file, prompt):
            seen["cli_args"], seen["prompt"] = c.get("cli_args"), prompt
            return stream(
                INIT, replied("probe-nonce-clear-0d0d0d0d", probe.DRY_RUN_SESSION)
            )

        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text("What is the nonce?\n")
        probe.run_case(reply_case(dir=self.tmp), capture, keep=False, live=False)
        self.assertEqual(
            (seen["cli_args"], seen["prompt"]), (None, "What is the nonce?\n")
        )

    def test_a_rejected_rate_limit_ends_the_suite_and_an_allowed_one_does_not(self):
        calls = []

        def limited(status):
            def run(c, _cwd, _settings_file, _prompt):
                calls.append(c["id"])
                event = {
                    "type": "rate_limit_event",
                    "rate_limit_info": {"status": status},
                }
                return stream(
                    INIT,
                    event,
                    replied("probe-nonce-clear-0d0d0d0d", probe.DRY_RUN_SESSION),
                )

            return run

        (self.tmp / "settings.json").write_text("{}")
        (self.tmp / "prompt.md").write_text("p")
        cases = [reply_case(id=f"session-start/c{n}", dir=self.tmp) for n in range(3)]
        args = Namespace(
            max_runs=10, max_cost_usd=100.0, retries=2, keep=False, live=False
        )
        rows = probe.run_suite(cases, limited("rejected"), args)
        self.assertEqual(calls, ["session-start/c0"])
        self.assertEqual(
            [r["verdict"] for r in rows], ["inconclusive", "skipped", "skipped"]
        )
        self.assertTrue(all("usage limit" in r["note"] for r in rows))
        calls.clear()
        rows = probe.run_suite(cases, limited("allowed"), args)
        self.assertEqual([r["verdict"] for r in rows], ["pass", "pass", "pass"])
        self.assertEqual(len(calls), 3)

    @needs_node
    def test_session_start_hook_adds_the_source_and_session_prefix(self):
        node_exe = shutil.which("node") or "node"
        done = subprocess.run(  # noqa: S603  # trusted node executable resolved via shutil.which
            [node_exe, str(probe.DEFAULT_CASES / "lib" / "session-start-nonce.mjs")],
            input=json.dumps({"source": "clear", "session_id": self.SESSION}),
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertEqual(
            json.loads(done.stdout),
            {
                "hookSpecificOutput": {
                    "hookEventName": "SessionStart",
                    "additionalContext": "Probe nonce: probe-nonce-clear-b1cc54db",
                }
            },
        )


if __name__ == "__main__":
    unittest.main()
