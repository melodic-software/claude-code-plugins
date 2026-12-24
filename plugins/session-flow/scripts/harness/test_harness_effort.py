#!/usr/bin/env python3
# test-scope: plugins/session-flow/scripts/**
"""TDD tests for session-flow harness effort handling:
effort passthrough, cli_version, duration_ms, capped classification, and
resume_eval report effort-mismatch warning.
"""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from dataclasses import dataclass
from pathlib import Path
from typing import Any, cast
from unittest import mock

HERE = Path(__file__).resolve().parent
FIXTURES = HERE / "fixtures"
SCRIPTS = HERE.parent
for _entry in (HERE, SCRIPTS):
    if str(_entry) not in sys.path:
        sys.path.insert(0, str(_entry))

import claude_cli  # noqa: E402
import harness_telemetry  # noqa: E402
import hop_chain  # noqa: E402
import resume_eval  # noqa: E402


def _load_fixture_json(name: str) -> Any:
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def _make_fake_popen(
    captured_cmds: list[list[str]],
    *,
    captured_envs: list[dict[str, str]] | None = None,
    stdout: str = "",
    stderr: str = "",
    timeout: bool = False,
) -> type[Any]:
    class FakePopen:
        pid = 99999
        returncode: int | None = None

        def __init__(self, command: list[str], **kwargs: Any) -> None:
            captured_cmds.append(list(command))
            if captured_envs is not None:
                captured_envs.append(dict(kwargs.get("env") or {}))

        def communicate(
            self, _prompt: str = "", timeout: float | None = None
        ) -> tuple[str, str]:
            del timeout
            if timeout_flag:
                raise subprocess.TimeoutExpired(cmd=captured_cmds[-1], timeout=900)
            self.returncode = 0
            return stdout, stderr

    timeout_flag = timeout
    return FakePopen


@dataclass(frozen=True)
class RunOnceCase:
    effort: str | None
    init_version: str | None
    cfg_version: str | None
    want_effort: str
    want_version: str


def _write_graded(path: Path, rows: list[dict[str, Any]]) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
    return path


def _sample_rows(
    effort: str | None = None, arm: str = "before"
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for case in ("re-a", "re-b"):
        for index in range(2):
            row: dict[str, Any] = {
                "case": case,
                "arm": arm,
                "reader": "claude-code",
                "index": index,
                "probes": {"p1": True},
                "error": None,
                "cli_version": "2.1.347",
            }
            if effort is not None:
                row["effort"] = effort
            rows.append(row)
    return rows


class HarnessTelemetryTests(unittest.TestCase):
    def test_effort_validation_and_cli_args(self) -> None:
        self.assertEqual(
            harness_telemetry.EFFORT_LEVELS,
            ("low", "medium", "high", "xhigh", "max"),
        )
        self.assertIsNone(harness_telemetry.validate_effort(None))
        self.assertEqual(harness_telemetry.effort_cli_args(None), [])
        for level in harness_telemetry.EFFORT_LEVELS:
            self.assertEqual(harness_telemetry.validate_effort(level), level)
            self.assertEqual(
                harness_telemetry.effort_cli_args(level), ["--effort", level]
            )
        for bad in ("", "turbo", "HIGH", "none"):
            with self.assertRaisesRegex(ValueError, "invalid effort"):
                harness_telemetry.validate_effort(bad)
            with self.assertRaisesRegex(ValueError, "invalid effort"):
                harness_telemetry.effort_cli_args(bad)

    def test_resolve_effort_precedence(self) -> None:
        resolve = harness_telemetry.resolve_effort
        self.assertEqual(resolve(None, {}), "unset")
        self.assertEqual(
            resolve(None, {"CLAUDE_CODE_EFFORT_LEVEL": "medium"}), "medium"
        )
        self.assertEqual(resolve("high", {}), "high")
        self.assertEqual(
            resolve("high", {"CLAUDE_CODE_EFFORT_LEVEL": "low"}),
            "low",
        )
        self.assertEqual(
            resolve("high", {"CLAUDE_CODE_EFFORT_LEVEL": "low"}, scrub_env=True),
            "high",
        )
        self.assertEqual(
            resolve(None, {"CLAUDE_CODE_EFFORT_LEVEL": "low"}, scrub_env=True),
            "unset",
        )

    def test_hop_capped_classification_distinguishes_layers(self) -> None:
        classify = harness_telemetry.classify_hop_cap
        cli_events = _load_fixture_json("cli-run-events.json")
        success_result = _load_fixture_json("claude-p-result.json")
        max_turns_result = cli_events["claude-max-turns"][0]
        max_budget_result = _load_fixture_json("claude-max-budget-result.json")
        api_error_result = cli_events["claude-api-error"][0]

        self.assertEqual(classify(success_result), "no")
        self.assertFalse(harness_telemetry.is_capped("no"))

        kill_tree_explicit = classify(
            {"subtype": "error_timeout", "timeout_layer": "kill_tree"}
        )
        self.assertEqual(kill_tree_explicit, "capped:kill_tree")
        self.assertTrue(harness_telemetry.is_capped(kill_tree_explicit))

        self.assertEqual(classify({"subtype": "error_timeout"}), "capped:kill_tree")
        self.assertEqual(
            classify({**api_error_result, "timeout_layer": "cli"}),
            "capped:cli_timeout",
        )
        self.assertEqual(classify(max_turns_result), "capped:max_turns")
        self.assertEqual(classify(max_budget_result), "capped:max_budget_usd")


class HopChainEffortTests(unittest.TestCase):
    def test_preserves_default_caps_and_medium_default_effort(self) -> None:
        cfg = hop_chain.build_parser().parse_args([])
        self.assertEqual(cfg.max_turns, 40)
        self.assertEqual(cfg.budget_usd_per_hop, 3.0)
        self.assertEqual(cfg.timeout_seconds, 900)
        self.assertIsNone(cfg.effort)
        self.assertEqual(hop_chain.DEFAULT_HOP_EFFORT, "medium")
        self.assertEqual(hop_chain.resolve_hop_effort(cfg.effort, {}), "medium")
        self.assertEqual(
            hop_chain.resolve_hop_effort(
                cfg.effort, {"CLAUDE_CODE_EFFORT_LEVEL": "high"}
            ),
            "high",
        )
        self.assertEqual(
            hop_chain.resolve_hop_effort("low", {"CLAUDE_CODE_EFFORT_LEVEL": "high"}),
            "low",
        )
        with self.assertRaisesRegex(ValueError, "invalid effort"):
            hop_chain.resolve_hop_effort(None, {"CLAUDE_CODE_EFFORT_LEVEL": "turbo"})

    def test_rejects_invalid_effort(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as ctx:
            hop_chain.build_parser().parse_args(["--effort", "turbo"])
        self.assertEqual(ctx.exception.code, 2)

    def test_json_output_that_is_not_an_object_is_an_unparsable_hop(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cfg = hop_chain.build_parser().parse_args(
                ["--model", "claude-opus-5-5", "--plugin-dir", str(root)]
            )
            (root / ".work").mkdir()
            with (
                mock.patch.object(
                    hop_chain.shutil, "which", return_value="/fake/claude"
                ),
                mock.patch.object(claude_cli, "_CLAUDE_VERSION_CACHE", (2, 1, 353)),
                mock.patch.object(hop_chain, "NATIVE_WINDOWS", False),
                mock.patch.object(
                    hop_chain.subprocess, "Popen", _make_fake_popen([], stdout="[]")
                ),
            ):
                runner = cast(Any, hop_chain.live_runner(cfg))
                result = runner(
                    hop_chain.HopCall(
                        run=1,
                        hop=1,
                        session_id="sid-1",
                        prompt="hello",
                        fixture=root,
                        projects_root=root / "projects",
                        plugin_dir=root,
                    )
                )
        self.assertEqual(result["subtype"], "error_unparsable_output")
        self.assertEqual(result["session_id"], "sid-1")

    def test_live_runner_effort_default_env_and_flag_overrides(self) -> None:
        cases = (
            ("default_medium", None, None, "medium"),
            ("env_override_high", None, "high", "high"),
            ("flag_low_over_unset_env", "low", None, "low"),
            ("flag_xhigh_over_env_high", "xhigh", "high", "xhigh"),
            ("flag_max_over_env_low", "max", "low", "max"),
        )
        for label, flag_effort, env_effort, want_effort in cases:
            with (
                self.subTest(case=label),
                tempfile.TemporaryDirectory() as tmp,
            ):
                root = Path(tmp)
                plugin = root / "plugin"
                plugin.mkdir()
                fixture = root / "fixture"
                (fixture / ".work").mkdir(parents=True)

                captured: list[list[str]] = []
                captured_envs: list[dict[str, str]] = []
                fixture_result = _load_fixture_json("claude-p-result.json")
                payload = json.dumps(fixture_result)
                argv = ["--model", "claude-opus-5-5", "--plugin-dir", str(plugin)]
                if flag_effort is not None:
                    argv += ["--effort", flag_effort]
                cfg = hop_chain.build_parser().parse_args(argv)
                env_patch = dict(os.environ)
                if env_effort is None:
                    env_patch.pop("CLAUDE_CODE_EFFORT_LEVEL", None)
                else:
                    env_patch["CLAUDE_CODE_EFFORT_LEVEL"] = env_effort
                with (
                    mock.patch.dict(os.environ, env_patch, clear=True),
                    mock.patch.object(
                        hop_chain.shutil, "which", return_value="/fake/claude"
                    ),
                    mock.patch.object(claude_cli, "_CLAUDE_VERSION_CACHE", (2, 1, 353)),
                    mock.patch.object(hop_chain, "NATIVE_WINDOWS", False),
                    mock.patch.object(
                        hop_chain.subprocess,
                        "Popen",
                        _make_fake_popen(
                            captured, captured_envs=captured_envs, stdout=payload
                        ),
                    ),
                ):
                    runner = cast(Any, hop_chain.live_runner(cfg))
                    call = hop_chain.HopCall(
                        run=1,
                        hop=1,
                        session_id="sid-1",
                        prompt="hello",
                        fixture=fixture,
                        projects_root=root / "projects",
                        plugin_dir=plugin,
                    )
                    result = cast(dict[str, Any], runner(call))

                self.assertEqual(len(captured), 1)
                cmd = captured[0]
                self.assertIn("--effort", cmd)
                self.assertEqual(cmd[cmd.index("--effort") + 1], want_effort)
                self.assertNotIn("CLAUDE_CODE_EFFORT_LEVEL", captured_envs[0])
                self.assertEqual(result["hop_effort"], want_effort)
                self.assertEqual(result["hop_cli_version"], "2.1.353")
                self.assertEqual(result["duration_ms"], fixture_result["duration_ms"])

    def test_live_runner_wall_clock_timeout_tags_kill_tree_layer(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            plugin = root / "plugin"
            plugin.mkdir()
            fixture = root / "fixture"
            (fixture / ".work").mkdir(parents=True)

            captured: list[list[str]] = []
            killed: list[Any] = []

            def fake_kill(*procs: Any) -> None:
                killed.extend(procs)

            cfg = hop_chain.build_parser().parse_args(
                [
                    "--model",
                    "claude-opus-5-5",
                    "--plugin-dir",
                    str(plugin),
                    "--effort",
                    "high",
                ]
            )
            with (
                mock.patch.object(
                    hop_chain.shutil, "which", return_value="/fake/claude"
                ),
                mock.patch.object(claude_cli, "_CLAUDE_VERSION_CACHE", (2, 1, 347)),
                mock.patch.object(hop_chain, "NATIVE_WINDOWS", False),
                mock.patch.object(hop_chain, "kill_tree", side_effect=fake_kill),
                mock.patch.object(
                    hop_chain.subprocess,
                    "Popen",
                    _make_fake_popen(captured, timeout=True),
                ),
            ):
                runner = cast(Any, hop_chain.live_runner(cfg))
                result = cast(
                    dict[str, Any],
                    runner(
                        hop_chain.HopCall(
                            run=1,
                            hop=1,
                            session_id="sid-t",
                            prompt="hello",
                            fixture=fixture,
                            projects_root=root / "projects",
                            plugin_dir=plugin,
                        )
                    ),
                )

            self.assertEqual(len(killed), 1)
            self.assertEqual(result["subtype"], "error_timeout")
            self.assertEqual(result["timeout_layer"], "kill_tree")
            self.assertIsInstance(result["duration_ms"], int)
            self.assertGreaterEqual(result["duration_ms"], 0)
            self.assertEqual(result["hop_effort"], "high")
            self.assertEqual(result["hop_cli_version"], "2.1.347")
            self.assertEqual(
                harness_telemetry.classify_hop_cap(result), "capped:kill_tree"
            )

    def test_tsv_and_summary_record_effort_cli_version_duration_and_capped(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            projects = root / "projects"
            work = root / "work"
            plugin = root / "plugin"
            plugin.mkdir()
            (plugin / "README.md").write_text("scratch plugin\n", encoding="utf-8")

            base_fake = cast(Any, hop_chain.make_fake_runner({2: {"turn_limit"}}))

            def runner_factory(cfg: argparse.Namespace) -> Any:
                resolved = hop_chain.resolve_hop_effort(cfg.effort)

                def run(call: hop_chain.HopCall) -> dict[str, Any]:
                    res = cast(dict[str, Any], base_fake(call))
                    res["duration_ms"] = 250 * call.hop
                    res["hop_cli_version"] = "2.1.353"
                    res["hop_effort"] = resolved
                    return res

                return run

            clean_env = {
                k: v for k, v in os.environ.items() if k != "CLAUDE_CODE_EFFORT_LEVEL"
            }
            buf = io.StringIO()
            hop_chain_mod: Any = hop_chain
            with (
                mock.patch.dict(os.environ, clean_env, clear=True),
                contextlib.redirect_stdout(buf),
            ):
                code: int = hop_chain_mod.main(
                    [
                        "--runs",
                        "1",
                        "--hops",
                        "1",
                        "--model",
                        "claude-opus-5-5",
                        "--plugin-dir",
                        str(plugin),
                        "--projects-root",
                        str(projects),
                        "--work-dir",
                        str(work),
                    ],
                    runner_factory=runner_factory,
                )
            output = buf.getvalue()
            self.assertEqual(code, 1)
            self.assertIn("1 capped (capped:max_turns=1)", output)
            self.assertIn("telemetry: effort=medium cli_version=2.1.353", output)

            tsv_lines = (
                (work / "hop-chain.tsv").read_text(encoding="utf-8").splitlines()
            )
            header = tsv_lines[0].split("\t")
            for col in ("effort", "cli_version", "duration_ms", "capped"):
                self.assertIn(col, header)
            row1 = dict(zip(header, tsv_lines[1].split("\t"), strict=True))
            row2 = dict(zip(header, tsv_lines[2].split("\t"), strict=True))
            self.assertEqual(row1["effort"], "medium")
            self.assertEqual(row1["cli_version"], "2.1.353")
            self.assertEqual(row1["duration_ms"], "250")
            self.assertEqual(row1["capped"], "no")
            self.assertEqual(row2["effort"], "medium")
            self.assertEqual(row2["cli_version"], "2.1.353")
            self.assertEqual(row2["duration_ms"], "500")
            self.assertEqual(row2["capped"], "capped:max_turns")


class ResumeEvalEffortTests(unittest.TestCase):
    def setUp(self) -> None:
        self._env_patch = mock.patch.dict(os.environ, {}, clear=False)
        self._env_patch.start()
        os.environ.pop("CLAUDE_CODE_EFFORT_LEVEL", None)
        os.environ.pop("CLAUDE_CODE_REMOTE", None)
        self._sandbox_patch = mock.patch.object(resume_eval, "SANDBOX_WRITABLE", ())
        self._sandbox_patch.start()

    def tearDown(self) -> None:
        self._sandbox_patch.stop()
        self._env_patch.stop()

    def test_rejects_invalid_effort_for_run_and_calibrate(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for subcmd in ("run", "calibrate"):
                with self.subTest(subcmd=subcmd):
                    argv = [
                        subcmd,
                        "--root",
                        str(root / "r"),
                        "--tmpdir",
                        str(root / "t"),
                        "--judge-model",
                        "claude-judge-1",
                    ]
                    if subcmd == "run":
                        argv += [
                            "--model",
                            "claude-test-1",
                            "--arm",
                            "before",
                            "--reader",
                            "claude-code",
                            "--out",
                            str(root / "o"),
                        ]
                    argv += ["--effort", "turbo"]
                    err = io.StringIO()
                    with (
                        contextlib.redirect_stderr(err),
                        self.assertRaises(SystemExit) as ctx,
                    ):
                        resume_eval.main(argv)
                    self.assertEqual(ctx.exception.code, 2)

    def _run_effort_passthrough(
        self, root: Path, label: str, effort: str | None
    ) -> tuple[list[str], dict[str, Any], dict[str, str]]:
        seen_cmds: list[list[str]] = []
        resume_eval_mod: Any = resume_eval

        def capture_call(
            cmd: list[str], _cwd: str, _env: dict[str, str]
        ) -> tuple[int, str, str]:
            seen_cmds.append(list(cmd))
            return 0, "", ""

        cfg_root = root / label / "root"
        run_dir = cfg_root / "runs" / "re-a" / "before" / "0"
        repo = run_dir / "repo"
        repo.mkdir(parents=True)
        cfg = resume_eval.RunConfig(
            root=cfg_root,
            tmpdir=str(root / label / "t"),
            copies={"before": str(root / label / "copy")},
            codex_model="",
            model="m",
            judge_model="j",
            call=capture_call,
            effort=effort,
        )
        resume_eval_mod.write_run_settings({"seed": {}}, run_dir, cfg)
        settings_doc = json.loads(
            (resume_eval.harness_dir(cfg, run_dir) / "settings.json").read_text(
                encoding="utf-8"
            )
        )
        env = harness_telemetry.with_effort_env(
            resume_eval.child_env(
                {"PATH": "/usr/bin"},
                tmpdir="/t",
                stub_bin=None,
                gh_config="/g",
                profiles="/p",
            ),
            effort,
        )
        resume_eval_mod._claude(
            cfg,
            {
                "config": resume_eval.harness_dir(cfg, run_dir),
                "repo": repo,
                "env": env,
            },
            "go",
            resume_eval_mod._ClaudeOptions(arm="before"),
        )
        return seen_cmds[-1], settings_doc, env

    def test_claude_command_settings_and_env_effort_passthrough(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cmd_unset, settings_unset, env_unset = self._run_effort_passthrough(
                root, "unset", None
            )
            self.assertNotIn("--effort", cmd_unset)
            self.assertNotIn("env", settings_unset)
            self.assertNotIn("CLAUDE_CODE_EFFORT_LEVEL", env_unset)

            cmd_pinned, settings_pinned, env_pinned = self._run_effort_passthrough(
                root, "high", "high"
            )
            self.assertEqual(cmd_pinned[cmd_pinned.index("--effort") + 1], "high")
            self.assertEqual(
                settings_pinned["env"], {"CLAUDE_CODE_EFFORT_LEVEL": "high"}
            )
            self.assertEqual(env_pinned["CLAUDE_CODE_EFFORT_LEVEL"], "high")

    def test_judge_forwards_effort_only_when_set(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            seen: list[tuple[list[str], dict[str, str]]] = []

            judge_result = {
                **_load_fixture_json("claude-p-result.json"),
                "result": "PASS",
            }

            def call(
                cmd: list[str], _cwd: str, env: dict[str, str]
            ) -> tuple[int, str, str]:
                seen.append((list(cmd), dict(env)))
                return 0, json.dumps(judge_result), ""

            cfg_unset = resume_eval.RunConfig(
                root=root / "u",
                tmpdir=str(root / "tu"),
                copies={},
                codex_model="",
                model="m",
                judge_model="j",
                call=call,
            )
            self.assertTrue(
                resume_eval.make_judge(cfg_unset, root / "ju", votes=1)("q", "c", "a")
            )
            self.assertNotIn("--effort", seen[0][0])
            self.assertNotIn("CLAUDE_CODE_EFFORT_LEVEL", seen[0][1])

            cfg_set = resume_eval.RunConfig(
                root=root / "s",
                tmpdir=str(root / "ts"),
                copies={},
                codex_model="",
                model="m",
                judge_model="j",
                call=call,
                effort="medium",
            )
            self.assertTrue(
                resume_eval.make_judge(cfg_set, root / "js", votes=1)("q", "c", "a")
            )
            self.assertEqual(seen[1][0][seen[1][0].index("--effort") + 1], "medium")
            self.assertEqual(seen[1][1]["CLAUDE_CODE_EFFORT_LEVEL"], "medium")

    def test_run_once_records_effort_and_cli_version(self) -> None:
        cases = (
            RunOnceCase(None, "2.1.347", None, "unset", "2.1.347"),
            RunOnceCase("low", None, "2.1.340", "low", "2.1.340"),
            RunOnceCase("xhigh", "2.1.350", "2.1.340", "xhigh", "2.1.350"),
            RunOnceCase(None, None, None, "unset", "unknown"),
        )
        for spec_case in cases:
            with (
                self.subTest(case=spec_case),
                tempfile.TemporaryDirectory() as tmp,
            ):
                root = Path(tmp)
                repo = root / "run" / "repo"
                repo.mkdir(parents=True)
                init_event: dict[str, Any] = _load_fixture_json(
                    "claude-init-event.json"
                )
                if spec_case.init_version is None:
                    init_event.pop("claude_code_version", None)
                else:
                    init_event["claude_code_version"] = spec_case.init_version
                writer_events: list[dict[str, Any]] = [init_event]

                run_env: dict[str, str] = {"HOME": str(root)}
                if spec_case.effort is not None:
                    run_env["CLAUDE_CODE_EFFORT_LEVEL"] = spec_case.effort

                seed_result: dict[str, Any] = {
                    "repo": repo,
                    "seed_hash": "a" * 64,
                    "keydir": root / "keys",
                    "chain": [],
                    "env": run_env,
                }
                write_result: dict[str, Any] = {
                    "writer_tokens": {"m1": 10, "m3": 10},
                    "writer_events": writer_events,
                }
                read_result: dict[str, Any] = {
                    "main": {
                        "events": [],
                        "printed": [],
                        "tokens": {"m1": 5},
                        "whole_m1": 5,
                    },
                    "followup_events": [],
                    "followup_text": "done",
                }
                cfg = resume_eval.RunConfig(
                    root=root / "root",
                    tmpdir=str(root / "t"),
                    copies={},
                    codex_model="",
                    model="m",
                    judge_model="j",
                    effort=spec_case.effort,
                    cli_version=spec_case.cfg_version,
                )
                case_doc: dict[str, Any] = {
                    "name": "re-a",
                    "writer": {},
                    "probes": [{"id": "p1"}],
                }
                resume_eval_mod: Any = resume_eval
                with (
                    mock.patch.object(
                        resume_eval, "seed_run", return_value=seed_result
                    ),
                    mock.patch.object(
                        resume_eval, "write_stage", return_value=write_result
                    ),
                    mock.patch.object(
                        resume_eval, "read_stage", return_value=read_result
                    ),
                    mock.patch.object(
                        resume_eval, "grade_run", return_value={"p1": True}
                    ),
                ):
                    rows = cast(
                        list[dict[str, Any]],
                        resume_eval_mod.run_once(
                            resume_eval.RunSpec(
                                case_doc,
                                "before",
                                ["claude-code"],
                                0,
                                root,
                                cfg,
                                root / "out",
                            )
                        ),
                    )
                self.assertEqual(len(rows), 1)
                self.assertEqual(rows[0]["effort"], spec_case.want_effort)
                self.assertEqual(rows[0]["cli_version"], spec_case.want_version)

    def _run_report(self, argv: list[str]) -> tuple[int, str]:
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = resume_eval.main(["report", *argv])
        return code, buf.getvalue()

    def test_report_flags_mismatched_efforts_across_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            f1 = _write_graded(root / "aa1" / "graded.jsonl", _sample_rows("unset"))
            f2 = _write_graded(root / "aa2" / "graded.jsonl", _sample_rows("high"))
            code, out = self._run_report(
                [
                    "--graded",
                    str(f1),
                    "--graded",
                    str(f2),
                    "--baseline",
                    "before.claude-code@1",
                    "--evals-dir",
                    str(root / "no-evals"),
                    "--out",
                    str(root / "rep1"),
                ]
            )
            self.assertEqual(code, 0, out)
            self.assertIn("WARNING: effort mismatch", out)
            self.assertIn("unset", out)
            self.assertIn("high", out)

    def test_report_flags_recorded_vs_legacy_unrecorded_effort(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            f1 = _write_graded(root / "a" / "graded.jsonl", _sample_rows("high"))
            f2 = _write_graded(root / "b" / "graded.jsonl", _sample_rows(None))
            code, out = self._run_report(
                [
                    "--graded",
                    str(f1),
                    "--graded",
                    str(f2),
                    "--out",
                    str(root / "rep2"),
                ]
            )
            self.assertEqual(code, 0, out)
            self.assertIn("WARNING: effort mismatch", out)
            self.assertIn("high", out)
            self.assertIn("unrecorded", out)

    def test_report_no_warning_when_efforts_match_or_both_unrecorded(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for tag, eff in (("same", "high"), ("legacy", None)):
                with self.subTest(tag=tag):
                    f1 = _write_graded(
                        root / tag / "1" / "graded.jsonl", _sample_rows(eff)
                    )
                    f2 = _write_graded(
                        root / tag / "2" / "graded.jsonl", _sample_rows(eff)
                    )
                    code, out = self._run_report(
                        [
                            "--graded",
                            str(f1),
                            "--graded",
                            str(f2),
                            "--out",
                            str(root / tag / "rep"),
                        ]
                    )
                    self.assertEqual(code, 0, out)
                    self.assertNotIn("effort mismatch", out)

    def test_report_flags_mixed_efforts_within_single_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            rows = _sample_rows("medium", arm="before") + _sample_rows(
                "high", arm="after"
            )
            graded = _write_graded(root / "mixed" / "graded.jsonl", rows)
            code, out = self._run_report(
                ["--graded", str(graded), "--out", str(root / "rep3")]
            )
            self.assertEqual(code, 0, out)
            self.assertIn("WARNING: effort mismatch", out)
            self.assertIn("medium", out)
            self.assertIn("high", out)


class StoppedChainRowTests(unittest.TestCase):
    """Rows `execute_chain` records for the hop that stopped a run and the hops after it."""

    def _rows(self, *, tamper: bool) -> list[dict[str, str]]:
        with tempfile.TemporaryDirectory(prefix="hop-stop-") as raw:
            root = Path(raw)
            plugin = root / "plugin"
            plugin.mkdir()

            def runner(call: hop_chain.HopCall) -> dict[str, Any]:
                if tamper:
                    (plugin / "planted.md").write_text("x", encoding="utf-8")
                return {
                    "subtype": "error_max_turns",
                    "session_id": call.session_id,
                    "duration_ms": 12.6,
                    "num_turns": 7,
                    "total_cost_usd": 0.5,
                    "hop_sandbox": "on",
                    "hop_effort": "low",
                    "hop_cli_version": "2.1.400",
                }

            cfg = hop_chain.build_parser().parse_args(
                ["--model", "m", "--runs", "1", "--hops", "1"]
            )
            cfg.plugin_dir = str(plugin)
            outcome = cast(Any, hop_chain).execute_chain(
                cfg, runner, root / "projects", root
            )
            return [
                dict(zip(hop_chain.TSV_HEADER, row.cells(), strict=True))
                for row in outcome.rows
            ]

    def test_stopped_rows_carry_the_hop_telemetry(self) -> None:
        for tamper, turns, cost, later in (
            (True, "", "", "the plugin tree changed; the run stopped"),
            (
                False,
                "7",
                "0.5000",
                "hop 1 produced no rails text; the chain stopped",
            ),
        ):
            with self.subTest(tamper=tamper):
                stopped, skipped = self._rows(tamper=tamper)
                cells = list(stopped.values())
                self.assertEqual(
                    cells[3:11],
                    [
                        "m",
                        "low",
                        "2.1.400",
                        "error_max_turns",
                        "capped:max_turns",
                        "13",
                        turns,
                        cost,
                    ],
                )
                self.assertEqual(cells[13], "on")
                self.assertEqual(stopped["fixture_config_absent"], "PASS")
                self.assertEqual(
                    stopped["plugin_unchanged"], "FAIL" if tamper else "PASS"
                )
                later_cells = list(skipped.values())
                self.assertEqual(
                    later_cells[2:7], ["", "m", "low", "2.1.400", "not_run"]
                )
                self.assertEqual(later_cells[-1], later)


class CopyArgumentTests(unittest.TestCase):
    def test_a_copy_without_an_arm_is_a_usage_error(self) -> None:
        argv = ["run", "--root", "/r", "--tmpdir", "/t", "--out", "/o"]
        argv += ["--model", "claude-test-1", "--judge-model", "claude-judge-1"]
        argv += ["--arm", "before", "--reader", "claude-code", "--copy", "/plugin"]
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as ctx:
            resume_eval.main(argv)
        self.assertEqual(ctx.exception.code, 2)
        self.assertIn("argument --copy", err.getvalue())


class GeneratedChainTests(unittest.TestCase):
    def test_an_over_cap_hop_is_kept_and_recorded(self) -> None:
        real = hop_chain.save_point_in_process
        stdout = "FAIL: OVER-CAP: first\nFAIL: OVER-CAP: second\n"

        def validate_over_cap(args: list[str]) -> subprocess.CompletedProcess[str]:
            if args[0] == "validate":
                return subprocess.CompletedProcess(args, 1, stdout, "")
            return real(args)

        with (
            tempfile.TemporaryDirectory(prefix="hop-over-cap-") as raw,
            mock.patch.object(
                claude_cli, "auth_status_text", return_value=(None, "none")
            ),
            mock.patch.object(hop_chain, "save_point_in_process", validate_over_cap),
        ):
            over_caps: dict[int, str] = {}
            files = hop_chain.generate_chain(
                Path(raw) / "4", 2, shape=4, over_caps=over_caps
            )
            self.assertEqual(len(files), 2)
            self.assertEqual(over_caps, {1: "OVER-CAP: first", 2: "OVER-CAP: first"})
            with self.assertRaisesRegex(
                SystemExit, "generated hop 1 does not validate"
            ):
                hop_chain.generate_chain(Path(raw) / "3", 2, shape=3)


if __name__ == "__main__":
    unittest.main()
