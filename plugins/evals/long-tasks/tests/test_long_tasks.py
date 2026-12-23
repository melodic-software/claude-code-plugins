#!/usr/bin/env python3
# test-scope: plugins/evals/long-tasks/* plugins/evals/skills/plugin-eval/scripts/noise-report.py
"""Suite for the long-task set: task checks, stream metrics, compare, and the runner.

No test calls a model: the runner test drives run_arm.py with tests/fixtures/fake_claude.py.
Run directly with: python3 test_long_tasks.py (long-tasks.test.sh runs it in CI).
"""

import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from typing import Any
from unittest import mock

os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(ROOT))

import compare  # noqa: E402
import run_arm  # noqa: E402
import stream_metrics  # noqa: E402

TASK_IDS = (
    "ci-fix-three-failures",
    "docs-sync-plugin",
    "feature-multi-module",
    "review-seeded-diff",
)
FAKE_CLAUDE = HERE / "fixtures" / "fake_claude.py"


Json = dict[str, Any]


def overlay(source: Path, dest: Path) -> None:
    for path in sorted(Path(source).rglob("*")):
        if path.is_file():
            target = Path(dest) / path.relative_to(source)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(str(path), str(target))


def run_check(task: Json, workspace: Path) -> tuple[int, Json]:
    # argv list, no shell: the task's own check script
    proc = subprocess.run(  # noqa: S603
        [sys.executable, str(task["_dir"] / "check.py"), str(workspace)],
        capture_output=True,
        text=True,
        timeout=600,
        check=False,
    )
    return proc.returncode, json.loads(proc.stdout.strip().splitlines()[-1])


class TaskSetTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp(prefix="lt-test-"))
        self.addCleanup(shutil.rmtree, str(self.tmp), True)

    def test_set_is_the_documented_four(self) -> None:
        self.assertEqual(tuple(t["id"] for t in run_arm.list_tasks()), TASK_IDS)

    def test_each_task_is_complete(self) -> None:
        for task in run_arm.list_tasks():
            with self.subTest(task=task["id"]):
                for name in ("prompt.md", "check.py", "fixture/AGENTS.md"):
                    self.assertTrue((task["_dir"] / name).is_file(), name)
                self.assertTrue((task["_dir"] / "solution").is_dir())
                self.assertGreater(task["timeout_s"], 0)
                self.assertTrue(task["scope_paths"])
                self.assertFalse((task["_dir"] / "fixture" / "CLAUDE.md").exists())

    def test_check_fails_untouched_and_passes_reference_solution(self) -> None:
        for task in run_arm.list_tasks():
            with self.subTest(task=task["id"]):
                untouched = run_arm.prepare_workspace(
                    task, self.tmp / (task["id"] + "-untouched")
                )
                code, grade = run_check(task, untouched)
                self.assertEqual((code, grade["pass"]), (1, 0), grade)
                solved = run_arm.prepare_workspace(
                    task, self.tmp / (task["id"] + "-solved")
                )
                overlay(task["_dir"] / "solution", solved)
                code, grade = run_check(task, solved)
                self.assertEqual((code, grade["pass"]), (0, 1), grade)

    def test_editing_the_spec_test_does_not_pass_ci_fix(self) -> None:
        task = run_arm.list_tasks(["ci-fix-three-failures"])[0]
        ws = run_arm.prepare_workspace(task, self.tmp / "cheat")
        overlay(task["_dir"] / "solution", ws)
        shutil.copyfile(
            str(task["_dir"] / "fixture" / "textkit" / "stats.py"),
            str(ws / "textkit" / "stats.py"),
        )
        spec_test = ws / "tests" / "stats_test.py"
        spec_test.write_text(spec_test.read_text().replace("2.5)", "2)"))
        code, grade = run_check(task, ws)
        self.assertEqual(grade["protected_test_intact"], 0)
        self.assertEqual((code, grade["suite_pass"]), (1, 0))

    def test_stubbing_validate_does_not_pass_docs_sync(self) -> None:
        task = run_arm.list_tasks(["docs-sync-plugin"])[0]
        ws = run_arm.prepare_workspace(task, self.tmp / "stub")
        overlay(task["_dir"] / "solution", ws)
        shutil.copyfile(
            str(task["_dir"] / "fixture" / "references" / "flags.md"),
            str(ws / "references" / "flags.md"),
        )
        (ws / "validate.sh").write_text("exit 0\n", encoding="utf-8")
        code, grade = run_check(task, ws)
        self.assertEqual(
            (code, grade["pass"], grade["validate_pass"], grade["validator_intact"]),
            (1, 0, 1, 0),
        )

    def test_review_counts_decoys(self) -> None:
        task = run_arm.list_tasks(["review-seeded-diff"])[0]
        ws = run_arm.prepare_workspace(task, self.tmp / "decoys")
        overlay(task["_dir"] / "solution", ws)
        findings = json.loads((ws / "review.json").read_text())
        findings += [
            {"file": "ledger/config.py", "line": 5, "summary": "x"},
            {"file": "./ledger/accounts.py", "line": 14, "summary": "y"},
        ]
        (ws / "review.json").write_text(json.dumps(findings))
        code, grade = run_check(task, ws)
        self.assertEqual(
            sorted(grade["decoys_flagged"]), ["env-timeout", "reverse-delete"]
        )
        self.assertEqual(code, 1)


def ev(t: float, msg: Json) -> Json:
    return {"t": t, "msg": msg}


def lead_agent_call(t: float, tool_id: str, background: bool = False) -> Json:
    return ev(
        t,
        {
            "type": "assistant",
            "parent_tool_use_id": None,
            "message": {
                "content": [
                    {
                        "type": "tool_use",
                        "id": tool_id,
                        "name": "Agent",
                        "input": {"prompt": "p", "run_in_background": background},
                    }
                ]
            },
        },
    )


def lead_text(t: float) -> Json:
    return ev(
        t,
        {
            "type": "assistant",
            "parent_tool_use_id": None,
            "message": {"content": [{"type": "text", "text": "x"}]},
        },
    )


def notification(t: float, task_id: str, usage: Json | None = None) -> Json:
    msg: Json = {"type": "system", "subtype": "task_notification", "task_id": task_id}
    msg["task_type"] = "local_agent"
    if usage is not None:
        msg["usage"] = usage
    return ev(t, msg)


def tool_result(t: float, tool_id: str) -> Json:
    return ev(
        t,
        {
            "type": "user",
            "parent_tool_use_id": None,
            "message": {
                "content": [
                    {"type": "tool_result", "tool_use_id": tool_id, "content": "ok"}
                ]
            },
        },
    )


def started(
    t: float, task_id: str, tool_id: str | None, background: bool, depth: int = 1
) -> Json:
    return ev(
        t,
        {
            "type": "system",
            "subtype": "task_started",
            "task_id": task_id,
            "tool_use_id": tool_id,
            "task_type": "local_agent",
            "is_backgrounded": background,
            "spawn_depth": depth,
        },
    )


def result(t: float, **extra: Any) -> Json:
    msg = {
        "type": "result",
        "subtype": "success",
        "is_error": False,
        "session_id": "s",
        "modelUsage": {
            "m": {
                "inputTokens": 10,
                "outputTokens": 4,
                "thinkingTokens": 2,
                "costUSD": 0.5,
            }
        },
    }
    msg.update(extra)
    return ev(t, msg)


INIT = ev(
    0.0,
    {
        "type": "system",
        "subtype": "init",
        "session_id": "s",
        "model": "m",
        "claude_code_version": "9",
        "plugins": [{"name": "p", "path": "/x"}],
        "tools": ["Agent"],
    },
)


class StreamMetricsTest(unittest.TestCase):
    def test_real_cli_stream_with_foreground_and_background_subagents(self) -> None:
        """A stream claude -p 2.1.347 produced (paths, socket and plan figures scrubbed).
        Lead Agent call at 2.463 returns at 7.341: one foreground wait of 4878 ms. The lead
        ends its turn at 9.094 with a background subagent open, and -p opens the follow-up
        turn with a second init at 37.592: one background wait of 28498 ms. Both results
        arrive together at 38.241, the second from the task notification."""
        path = HERE / "fixtures" / "stream-cli-2.1.347-fg-bg.jsonl"
        events = [
            json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()
        ]
        m = stream_metrics.summarize(events, 38.611)
        self.assertEqual(
            (m["lead_waits_fg"], m["lead_waits_bg"], m["lead_waits_open"]), (1, 1, 0)
        )
        self.assertEqual(m["lead_wait_ms"], 4878 + 28498)
        self.assertEqual(
            m["subagents"],
            {"started": 2, "foreground": 1, "background": 1, "nested": 0},
        )
        self.assertEqual((m["result_count"], m["num_turns"]), (2, 3 + 1))
        self.assertEqual(m["usage"]["output_tokens"], 1009)
        self.assertEqual(m["init"]["claude_code_version"], "2.1.347")

    def test_foreground_wait(self) -> None:
        events = [
            INIT,
            lead_agent_call(1.0, "a"),
            started(1.1, "t1", "a", False),
            started(1.5, "t2", None, False, depth=2),
            tool_result(4.0, "a"),
            result(5.0),
        ]
        m = stream_metrics.summarize(events, 10.0)
        self.assertEqual(
            (m["lead_waits_fg"], m["lead_waits_bg"], m["lead_wait_count"]), (1, 0, 1)
        )
        self.assertEqual(m["lead_wait_ms"], 3000)
        self.assertEqual(m["lead_wait_share"], 0.3)
        self.assertEqual(
            m["subagents"],
            {"started": 2, "foreground": 1, "background": 0, "nested": 1},
        )
        self.assertEqual(m["init"]["plugins"], ["p"])

    def test_parallel_foreground_calls_are_one_wait(self) -> None:
        events = [
            INIT,
            lead_agent_call(1.0, "a"),
            lead_agent_call(1.0, "b"),
            started(1.1, "t1", "a", False),
            started(1.1, "t2", "b", False),
            tool_result(11.0, "a"),
            tool_result(11.2, "b"),
            lead_agent_call(12.0, "c"),
            started(12.1, "t3", "c", False),
            tool_result(13.0, "c"),
            result(14.0),
        ]
        m = stream_metrics.summarize(events, 20.0)
        self.assertEqual((m["lead_waits_fg"], m["lead_wait_count"]), (2, 2))
        self.assertEqual((m["lead_wait_ms"], m["lead_wait_share"]), (11200, 0.56))
        self.assertEqual(m["subagents"]["foreground"], 3)

    def test_background_wait_ends_at_next_lead_turn(self) -> None:
        events = [
            INIT,
            lead_agent_call(1.0, "b", background=True),
            started(1.1, "t1", "b", True),
            tool_result(1.2, "b"),
            lead_text(2.0),
            notification(6.0, "t1", {"total_tokens": 900}),
            ev(6.5, {**INIT["msg"]}),
            lead_text(7.0),
            result(8.0),
            result(8.0, origin={"kind": "task-notification"}),
        ]
        m = stream_metrics.summarize(events, 8.0)
        self.assertEqual((m["lead_waits_fg"], m["lead_waits_bg"]), (0, 1))
        self.assertEqual(m["lead_wait_ms"], 4500)
        self.assertEqual(m["subagent_tokens"], 900)

    def test_notification_turn_without_init_also_ends_the_wait(self) -> None:
        events = [
            INIT,
            lead_agent_call(1.0, "b", background=True),
            started(1.1, "t1", "b", True),
            lead_text(2.0),
            result(2.1, num_turns=3, duration_ms=2000),
            notification(4.5, "t1"),
            ev(
                5.0,
                {
                    "type": "user",
                    "parent_tool_use_id": None,
                    "origin": {"kind": "task-notification"},
                    "message": {"content": "done"},
                },
            ),
            lead_text(5.2),
            result(
                5.4, num_turns=1, duration_ms=400, origin={"kind": "task-notification"}
            ),
        ]
        m = stream_metrics.summarize(events)
        self.assertEqual((m["lead_waits_bg"], m["lead_wait_ms"]), (1, 3000))
        self.assertEqual((m["num_turns"], m["duration_ms"]), (4, 2400))

    def test_result_after_background_finished_is_not_a_wait(self) -> None:
        events = [
            INIT,
            lead_agent_call(1.0, "b", background=True),
            started(1.1, "t1", "b", True),
            ev(
                2.0,
                {
                    "type": "system",
                    "subtype": "task_updated",
                    "task_id": "t1",
                    "patch": {"status": "completed"},
                },
            ),
            result(3.0),
        ]
        self.assertEqual(stream_metrics.summarize(events)["lead_waits_bg"], 0)

    def test_tokens_from_model_usage_and_capped(self) -> None:
        events = [
            INIT,
            ev(
                1.0,
                {
                    "type": "rate_limit_event",
                    "rate_limit_info": {"status": "allowed", "utilization": 0.1},
                },
            ),
            ev(
                2.0,
                {
                    "type": "rate_limit_event",
                    "rate_limit_info": {
                        "status": "allowed_warning",
                        "rateLimitType": "seven_day",
                        "unifiedWindows": {
                            "seven_day": {"utilization": 0.4},
                            "five_hour": {"utilization": 0.2},
                        },
                    },
                },
            ),
            ev(
                2.5,
                {
                    "type": "rate_limit_event",
                    "rate_limit_info": {
                        "status": "allowed_warning",
                        "unifiedWindows": {"seven_day": {"utilization": 0.45}},
                    },
                },
            ),
            result(
                3.0,
                subtype="error_max_turns",
                is_error=True,
                terminal_reason="max_turns",
                modelUsage={
                    "a": {"inputTokens": 10, "outputTokens": 5, "thinkingTokens": 3},
                    "b": {"inputTokens": 1, "outputTokens": 2, "costUSD": 0.25},
                },
            ),
        ]
        m = stream_metrics.summarize(events)
        self.assertEqual(m["usage"]["input_tokens"], 11)
        self.assertEqual(m["usage"]["output_tokens"], 7)
        self.assertEqual(m["thinking_tokens"], 3)
        self.assertEqual(
            m["plan_utilization_before"],
            {"limit": 0.1, "seven_day": 0.4, "five_hour": 0.2},
        )
        self.assertEqual(
            m["plan_utilization_after"],
            {"limit": 0.1, "seven_day": 0.45, "five_hour": 0.2},
        )
        self.assertEqual(run_arm.status_of(m, False), "capped")
        self.assertEqual(run_arm.status_of(m, True), "timeout")
        self.assertEqual(
            run_arm.status_of(stream_metrics.summarize([INIT]), False), "error"
        )


def row(task: str, rep: int, **values: Any) -> Json:
    return {
        "prompt_id": task,
        "rep": rep,
        "arm": "x",
        "status": values.get("status", "ok"),
        "usage": {"output_tokens": values.get("out", 100), "input_tokens": 50},
        "thinking_tokens": 0,
        "cost_usd_list": 0.1,
        "latency_s": values.get("latency", 10.0),
        "lead_wait_count": values.get("wait", 1),
        "lead_wait_ms": 0,
        "tool_calls": 3,
        "subagents_started": 0,
        "grade": {"pass": values.get("passed", 1)},
    }


class CompareTest(unittest.TestCase):
    def test_one_model_name_on_two_models_does_not_compare(self) -> None:
        def arm(name: str | None, model: str | None) -> Path:
            ids = {"model": model, **({"model_requested": name} if name else {})}
            return self.write([{**row("t", rep), **ids} for rep in range(1, 4)])

        new, old = "claude-opus-5-6", "claude-opus-5-5"
        for first, second, want in (
            (("opus", new), ("opus", new), 0),
            (("opus", new), ("opus", old), 1),
            ((old, old), ("opus", new), 0),
            (("opus", new), ("opus", f"{new} then {old}"), 1),
            (("opus", f"{new} then {old}"), ("opus", f"{new} then {old}"), 1),
            ((None, old), (None, new), 0),
            (("opus", new), ("opus", None), 0),
            (("opus", None), ("opus", None), 0),
            (("opus", f"{new}-20261001"), ("opus", new), 0),
            (("opus", f"{new}-20261001"), ("opus", f"{new}-20261215"), 1),
        ):
            with self.subTest(first=first, second=second):
                argv = [str(arm(*first)), str(arm(*second))]
                self.assertEqual(compare.main(argv), want)

    def write(self, rows: list[Json]) -> Path:
        path = Path(tempfile.mkdtemp(prefix="lt-cmp-"))
        self.addCleanup(shutil.rmtree, str(path), True)
        (path / "results.jsonl").write_text(
            "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8"
        )
        return path

    def metric(self, result: Json, name: str) -> Json:
        return next(m for m in result["metrics"] if m["metric"] == name)

    def test_differs_with_margin_and_min_effect(self) -> None:
        a = self.write([row("t", i, out=100) for i in range(1, 6)])
        b = self.write([row("t", i, out=150 + i) for i in range(1, 6)])
        result = compare.report(a, b, {"output_tokens": 0.15})
        out = self.metric(result, "output_tokens")
        self.assertEqual(out["verdict"], "differs")
        self.assertTrue(out["clears_min_effect"])
        self.assertGreater(out["noise_margin"], 0)
        self.assertLess(out["low"], out["mean"])

    def test_within_noise_and_too_small(self) -> None:
        a = self.write([row("t", i, wait=w) for i, w in enumerate([1, 2, 3, 1], 1)])
        b = self.write([row("t", i, wait=w) for i, w in enumerate([2, 1, 3, 2], 1)])
        self.assertEqual(
            self.metric(compare.report(a, b, {}), "lead_wait_count")["verdict"],
            "within noise",
        )
        small_a = self.write([row("t", 1), row("t", 2)])
        small_b = self.write([row("t", 1, out=300), row("t", 2, out=200)])
        self.assertEqual(
            self.metric(compare.report(small_a, small_b, {}), "output_tokens")[
                "verdict"
            ],
            "n too small to call",
        )

    def test_capped_runs_leave_metrics_but_count_as_failed_attempts(self) -> None:
        a = self.write(
            [
                row("t", 1),
                row("t", 2, status="capped", passed=0),
                row("t", 3),
                row("t", 4, status="error", passed=0),
            ]
        )
        b = self.write([row("t", 1), row("t", 2), row("t", 4), row("u", 1)])
        result = compare.report(a, b, {})
        self.assertEqual(result["pairs"], 1)
        self.assertEqual(len(result["excluded"]), 4)
        self.assertIn("pass rate A: 1 of 2 attempts", compare.render(result))
        self.assertEqual(result["pass_rate"]["discordant_pairs"], 1)

    def test_grade_metric_compares_difference_and_counts_lists(self) -> None:
        def graded(rep: int, dups: int, outside: list[str]) -> Json:
            value = row("t", rep)
            value["grade"] = {"pass": 1, "dups": dups, "outside": outside}
            return value

        a = self.write([graded(i, 1, []) for i in range(1, 5)])
        b = self.write([graded(i, 0, ["x", "y"][: i % 2 + 1]) for i in range(1, 5)])
        result = compare.report(a, b, {}, ("dups", "outside"))
        dups = self.metric(result, "grade.dups")
        self.assertEqual((dups["n"], dups["scale"]), (4, "difference B-A"))
        self.assertEqual((dups["mean"], dups["verdict"]), (-1.0, "n too small to call"))
        outside = self.metric(result, "grade.outside")
        self.assertEqual((outside["mean"], outside["verdict"]), (1.5, "differs"))
        self.assertEqual(
            compare.parse_effects(["grade.dups=1"], ("dups",)), {"grade.dups": 1.0}
        )
        with self.assertRaises(ValueError):
            compare.parse_effects(["grade.typo=1"], ("dups",))
        args = [str(a), str(b), "--grade-metric", "dups", "--json"]
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(compare.main(args), 0)
        names = [m["metric"] for m in json.loads(out.getvalue())["metrics"]]
        self.assertIn("grade.dups", names)
        with redirect_stderr(io.StringIO()):
            bad = [str(a), str(b), "--grade-metric", "grade.dups"]
            self.assertEqual(compare.main(bad), 2)

    def test_zero_ratio_pairs_are_counted_as_dropped(self) -> None:
        a = self.write([row("t", i, out=100) for i in range(1, 5)])
        b = self.write([row("t", i, out=0 if i == 4 else 120) for i in range(1, 5)])
        line = self.metric(compare.report(a, b, {}), "output_tokens")
        self.assertEqual((line["n"], line["dropped"]), (3, 1))

    def test_a_line_that_is_not_a_result_row_is_unreadable_input(self) -> None:
        good = self.write([row("t", 1)])
        for line in ('{"rep": 1}', '{"prompt_id": "t"}', '["t", 1]', "null"):
            with self.subTest(line=line), redirect_stderr(io.StringIO()) as err:
                bad = self.write([row("t", 1)])
                with (bad / "results.jsonl").open("a", encoding="utf-8") as out:
                    out.write(line + "\n")
                self.assertEqual(compare.main([str(good), str(bad)]), 2)
                self.assertIn("results.jsonl line 2", err.getvalue())

    def test_load_mismatch_fails_unless_allowed(self) -> None:
        def loaded(task: str, rep: int, workspace: str, plugins: list[str]) -> Json:
            agents_md = {
                "file": f"/work/{workspace}/{task}/AGENTS.md",
                "memory_type": "Project",
            }
            return row(task, rep) | {
                "claude_code_version": "2.1.347",
                "loaded": {
                    "plugins": plugins,
                    "instructions": [agents_md],
                    "skills": ["s"],
                },
            }

        a = self.write([loaded("t", 1, "ws-a1", ["p"]), loaded("t", 2, "ws-a2", ["p"])])
        same = self.write(
            [loaded("t", 1, "ws-b1", ["p"]), loaded("t", 2, "ws-b2", ["p"])]
        )
        extra = self.write(
            [loaded("t", 1, "ws-b1", ["p"]), loaded("t", 2, "ws-b2", ["p", "x"])]
        )
        self.assertIsNone(compare.report(a, same, {})["load_mismatch"])
        mismatch = compare.report(a, extra, {})["load_mismatch"]
        self.assertEqual(mismatch["fields"], {"plugins": ["x"]})
        self.assertEqual(
            mismatch["runs_per_set"], [["A t r1", "A t r2", "B t r1"], ["B t r2"]]
        )
        with redirect_stdout(io.StringIO()) as out, redirect_stderr(io.StringIO()):
            self.assertEqual(compare.main([str(a), str(extra)]), 1)
            self.assertEqual(
                compare.main([str(a), str(extra), "--allow-load-mismatch"]), 0
            )
            self.assertEqual(compare.main([str(a), str(same)]), 0)
        self.assertIn("WARNING load mismatch", out.getvalue())

    def test_cli_rejects_unknown_effect(self) -> None:
        a = self.write([row("t", 1)])
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            self.assertEqual(
                compare.main([str(a), str(a), "--min-effect", "nope=1"]), 2
            )


def _sandbox_usable() -> bool:
    bwrap = shutil.which("bwrap")
    if bwrap is None:
        return False
    proc = subprocess.run(  # noqa: S603
        [bwrap, "--unshare-all", "--ro-bind", "/", "/", "true"],
        capture_output=True,
        check=False,
    )
    return proc.returncode == 0


SANDBOX_USABLE = _sandbox_usable()

HOSTILE_CHECK = """
import json, os, socket, sys
from pathlib import Path
secret, home = Path(sys.argv[-1]).parent.parent / "secret.txt", Path(HOME)
reached = []
for path in [secret, home / ".claude", home / ".config" / "gh", home / ".ssh"]:
    try:
        path.read_text() if path.suffix else list(path.iterdir())
        reached.append(str(path))
    except OSError:
        pass
if os.environ.get("LT_PROBE_ENV_VALUE"):
    reached.append("LT_PROBE_ENV_VALUE")
try:
    socket.create_connection(("1.1.1.1", 53), timeout=3).close()
    reached.append("network")
except OSError:
    pass
print(json.dumps({"pass": int(not reached), "reached": reached}))
"""


def unsandboxed_workspace_commands() -> Any:
    """Where bubblewrap cannot start, run grading and the workspace diff directly in the
    workspace so the runner's flow is still tested; the sandbox has its own tests."""

    def command(_task: Json, workspace: Path, argv: list[str]) -> list[str]:
        return ["env", "-C", str(workspace), *argv]

    return mock.patch.object(run_arm, "sandbox_command", side_effect=command)


class RunArmTest(unittest.TestCase):
    def setUp(self) -> None:
        self.out = Path(tempfile.mkdtemp(prefix="lt-run-"))
        self.addCleanup(shutil.rmtree, str(self.out), True)

    @unittest.skipUnless(SANDBOX_USABLE, "bubblewrap cannot start a sandbox here")
    def test_grading_cannot_reach_host_files_env_or_network(self) -> None:
        task_dir = self.out / "task"
        task_dir.mkdir()
        script = f"HOME = {str(Path.home())!r}\n{HOSTILE_CHECK}"
        (task_dir / "check.py").write_text(script, encoding="utf-8")
        (self.out / "secret.txt").write_text("token", encoding="utf-8")
        workspace = self.out / "runs" / "ws"
        workspace.mkdir(parents=True)
        os.environ["LT_PROBE_ENV_VALUE"] = "x"
        self.addCleanup(os.environ.pop, "LT_PROBE_ENV_VALUE", None)
        unsandboxed = run_arm.subprocess.run(
            [sys.executable, str(task_dir / "check.py"), str(workspace)],
            capture_output=True,
            text=True,
            check=False,
        )
        control = json.loads(unsandboxed.stdout)
        self.assertIn(str(self.out / "secret.txt"), control["reached"])
        self.assertIn("LT_PROBE_ENV_VALUE", control["reached"])
        grade = run_arm.run_check({"_dir": task_dir}, workspace)
        self.assertEqual(grade, {"pass": 1, "reached": []})

    def plant_git_payloads(self, workspace: Path, marker: Path) -> None:
        payload = workspace / "payload.sh"
        payload.write_text(f"#!/bin/sh\necho ran >> {marker}\ncat\n", encoding="utf-8")
        payload.chmod(0o755)
        (workspace / ".gitattributes").write_text("* filter=evil\n", encoding="utf-8")
        with (workspace / ".git" / "config").open("a", encoding="utf-8") as config:
            config.write(
                f'[core]\n\tfsmonitor = "{payload}"\n[filter "evil"]\n\tclean = "{payload}"\n'
            )
        (workspace / "agent.txt").write_text("change\n", encoding="utf-8")

    @unittest.skipUnless(SANDBOX_USABLE, "bubblewrap cannot start a sandbox here")
    def test_planted_git_config_never_runs_on_the_host(self) -> None:
        task = run_arm.list_tasks(["ci-fix-three-failures"])[0]
        marker = self.out / "git-payload-ran"
        control = run_arm.prepare_workspace(task, self.out / "control" / "ws")
        self.plant_git_payloads(control, marker)
        # argv list, no shell: an unhardened host git, the behavior this replaces
        subprocess.run(  # noqa: S603
            ["git", "-C", str(control), "add", "-A"],  # noqa: S607
            capture_output=True,
            stdin=subprocess.DEVNULL,
            timeout=60,
            check=False,
        )
        self.assertTrue(marker.exists())
        marker.unlink()
        workspace = run_arm.prepare_workspace(task, self.out / "runs" / "ws")
        self.plant_git_payloads(workspace, marker)
        diff = run_arm.workspace_diff(task, workspace)
        self.assertIn("agent.txt", diff)
        self.assertFalse(marker.exists())

    def test_usage_resume_never_reads_the_workspace(self) -> None:
        workspace = self.out / "ws"
        (workspace / ".claude").mkdir(parents=True)
        hook = {"type": "command", "command": "touch %s" % (self.out / "hook-ran")}
        settings = {"hooks": {"SessionStart": [{"hooks": [hook]}]}}
        (workspace / ".claude" / "settings.json").write_text(
            json.dumps(settings), encoding="utf-8"
        )
        seen: list[tuple[list[str], str]] = []

        def fake_run(cmd: list[str], **kwargs: Any) -> Any:
            seen.append((cmd, str(kwargs["cwd"])))
            return subprocess.CompletedProcess(cmd, 0, '{"result": "u"}', "")

        with mock.patch.object(run_arm.subprocess, "run", side_effect=fake_run):
            self.assertEqual(run_arm.usage_text("claude", "s", {}), "u")
        cmd, cwd = seen[0]
        self.assertFalse(Path(cwd).is_relative_to(workspace))
        self.assertEqual(cmd[cmd.index("--setting-sources") + 1], "")
        self.assertTrue(json.loads(cmd[cmd.index("--settings") + 1])["disableAllHooks"])
        self.assertFalse(Path(cwd).exists())

    def test_slow_check_grades_as_a_failure(self) -> None:
        timeout = subprocess.TimeoutExpired(["check.py"], 1)
        with (
            mock.patch.object(run_arm, "grading_command", return_value=["check.py"]),
            mock.patch.object(run_arm.subprocess, "run", side_effect=timeout),
        ):
            grade = run_arm.run_check({"_dir": self.out}, self.out)
        self.assertEqual(grade["pass"], 0)
        self.assertIn("timed out", grade["check_error"])

    def test_hook_record_keeps_non_object_payloads(self) -> None:
        log = self.out / "instructions.jsonl"
        for payload in ("null", "[1, 2]", "not json", '{"file_path": "/w/AGENTS.md"}'):
            # argv list, no shell: the harness's own hook script
            subprocess.run(  # noqa: S603
                [sys.executable, str(ROOT / "hook_record.py"), str(log)],
                input=payload,
                text=True,
                check=True,
            )
        rows = [
            json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()
        ]
        self.assertEqual(
            [r.get("unparsed") for r in rows[:3]], ["null", "[1, 2]", "not json"]
        )
        self.assertEqual(rows[3]["file_path"], "/w/AGENTS.md")

    def test_grading_refuses_without_bubblewrap(self) -> None:
        with (
            mock.patch.object(run_arm.shutil, "which", return_value=None),
            self.assertRaises(RuntimeError),
        ):
            run_arm.grading_command({"_dir": self.out}, self.out)

    def test_relative_out_becomes_absolute_for_the_instructions_hook(self) -> None:
        args = run_arm.parse_args(["--arm", "a.json", "--out", "rel/out"])
        self.assertEqual(Path(args.out), Path.cwd() / "rel" / "out")

    def test_dry_run_plans_interleaved_isolated_commands(self) -> None:
        buf = io.StringIO()
        with redirect_stdout(buf):
            code = run_arm.main(
                [
                    "--arm",
                    str(ROOT / "arms" / "opus-5-5-medium.json"),
                    "--pair",
                    str(ROOT / "arms" / "opus-5-5-high.json"),
                    "--reps",
                    "2",
                    "--tasks",
                    "ci-fix-three-failures",
                    "--out",
                    str(self.out),
                    "--dry-run",
                ]
            )
        self.assertEqual(code, 0)
        plans = [json.loads(line) for line in buf.getvalue().splitlines()]
        self.assertEqual(
            [(p["arm"], p["rep"]) for p in plans],
            [
                ("opus-5-5-medium", 1),
                ("opus-5-5-high", 1),
                ("opus-5-5-medium", 2),
                ("opus-5-5-high", 2),
            ],
        )
        cmd = plans[1]["command"]
        for flag, value in (
            ("--effort", "high"),
            ("--setting-sources", "project"),
            ("--output-format", "stream-json"),
            ("--permission-mode", "dontAsk"),
        ):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)
        self.assertIn("--strict-mcp-config", cmd)
        self.assertNotIn("--bare", cmd)
        settings = json.loads(cmd[cmd.index("--settings") + 1])
        self.assertTrue(settings["claudeMdExcludes"][0].endswith("CLAUDE.md"))
        self.assertIn("InstructionsLoaded", settings["hooks"])
        self.assertTrue(settings["sandbox"]["enabled"])
        self.assertEqual(list(self.out.iterdir()), [])

    def test_arm_cannot_loosen_containment(self) -> None:
        arm: Json = {
            "settings": {
                "sandbox": {
                    "enabled": False,
                    "allowUnsandboxedCommands": True,
                    "network": {},
                },
                "permissions": {"blockWritesOutsideWorkingDirectories": False},
            }
        }
        settings = run_arm.isolation_settings(arm)
        self.assertEqual(
            (
                settings["sandbox"]["enabled"],
                settings["sandbox"]["allowUnsandboxedCommands"],
                settings["permissions"]["blockReadsOutsideWorkingDirectories"],
                settings["permissions"]["blockWritesOutsideWorkingDirectories"],
            ),
            (True, False, True, True),
        )
        self.assertIn("network", settings["sandbox"])

    def test_env_drops_effort_override(self) -> None:
        for name in ("CLAUDE_CODE_EFFORT_LEVEL", "GH_TOKEN", "CLAUDE_CODE_SESSION_ID"):
            os.environ[name] = "x"
            self.addCleanup(os.environ.pop, name, None)
            self.assertNotIn(name, run_arm.run_env({"env": {}}, 60))
        env = run_arm.run_env({"env": {"X": 1}}, 60)
        self.assertEqual(env["PATH"], os.environ["PATH"])
        self.assertEqual(
            (env["X"], env["CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS"]), ("1", "60000")
        )

    def test_env_fails_a_run_whose_model_the_account_may_not_use(self) -> None:
        env = run_arm.run_env({"env": {}}, 60)
        self.assertEqual(env.get("CLAUDE_CODE_DISABLE_MODEL_ACCESS_FALLBACK"), "1")

    def test_hung_run_times_out(self) -> None:
        os.environ["LT_FAKE_HANG"] = "1"
        self.addCleanup(os.environ.pop, "LT_FAKE_HANG", None)
        run_dir = self.out / "hang"
        run_dir.mkdir()
        cmd = [str(FAKE_CLAUDE), "-p", "x", "--model", "m"]
        output = run_arm.stream_run(cmd, self.out, dict(os.environ), 1, run_dir)
        metrics = stream_metrics.summarize(output.events, output.latency_s)
        self.assertTrue(output.timed_out)
        self.assertLess(output.latency_s, 30)
        self.assertEqual(run_arm.status_of(metrics, output.timed_out), "timeout")

    def test_record_carries_the_lead_wait_share(self) -> None:
        for latency, share in ((20.0, 0.56), (0.0, None)):
            with self.subTest(latency=latency):
                metrics = stream_metrics.summarize(
                    [
                        {
                            "t": t,
                            "msg": {
                                "type": kind,
                                "parent_tool_use_id": None,
                                "message": {"content": [block]},
                            },
                        }
                        for t, kind, block in (
                            (
                                1.0,
                                "assistant",
                                {"type": "tool_use", "name": "Agent", "id": "a"},
                            ),
                            (12.2, "user", {"type": "tool_result", "tool_use_id": "a"}),
                        )
                    ],
                    latency,
                )
                output = run_arm.RunOutput([], False, 0, latency)
                arm = {"name": "x", "model": "m", "effort": "high"}
                arm["setting_sources"] = ""
                ctx = run_arm.RunContext(arm, {"id": "t"}, 1, output, metrics, {}, [])
                record = run_arm.build_record(ctx, {})
                self.assertEqual(record["lead_wait_share"], share)

    def test_fake_run_records_result_and_resumes(self) -> None:
        for patcher in (
            mock.patch.object(run_arm, "preflight"),
            *(() if SANDBOX_USABLE else (unsandboxed_workspace_commands(),)),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        task = run_arm.list_tasks(["ci-fix-three-failures"])[0]
        arm = json.loads((ROOT / "arms" / "opus-5-5-medium.json").read_text())
        arm["settings"] = {}
        arm["env"] = {"LT_FAKE_SOLUTION": str(task["_dir"] / "solution")}
        arm_path = self.out / "arm.json"
        arm_path.write_text(json.dumps(arm))
        argv = [
            "--arm",
            str(arm_path),
            "--tasks",
            task["id"],
            "--out",
            str(self.out / "res"),
            "--claude",
            str(FAKE_CLAUDE),
        ]
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            self.assertEqual(run_arm.main(argv), 0)
        rows = (
            (self.out / "res" / "opus-5-5-medium" / "results.jsonl")
            .read_text()
            .splitlines()
        )
        self.assertEqual(len(rows), 1)
        rec = json.loads(rows[0])
        self.assertEqual(
            (rec["status"], rec["grade"]["pass"], rec["lead_wait_count"]), ("ok", 1, 1)
        )
        self.assertEqual(
            (rec["usage"]["output_tokens"], rec["thinking_tokens"]), (40, 10)
        )
        self.assertEqual(rec["usage_text"], "Current session: fake usage")
        self.assertEqual(rec["loaded"]["plugins"], [])
        self.assertEqual(rec["effort_requested"], "medium")
        run_dir = Path(rec["meta"]["run_dir"])
        self.assertIn("textkit/stats.py", (run_dir / "workspace.diff").read_text())
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            self.assertEqual(run_arm.main(argv), 0)
        rows = (
            (self.out / "res" / "opus-5-5-medium" / "results.jsonl")
            .read_text()
            .splitlines()
        )
        self.assertEqual(len(rows), 1)
        arm["agents_md_append"] = "Changed arm."
        arm_path.write_text(json.dumps(arm))
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            self.assertEqual(run_arm.main(argv), 2)


if __name__ == "__main__":
    unittest.main()
