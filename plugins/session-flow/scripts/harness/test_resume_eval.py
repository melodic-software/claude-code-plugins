# test-scope: plugins/session-flow/evals/re-*/resume-eval.json plugins/session-flow/scripts/harness/fixtures/claude-auth-status-*.json plugins/source-control/hooks/hooks.json plugins/guardrails/hooks/hooks.json plugins/themes/hooks/hooks.json plugins/fleet/hooks/hooks.json

import contextlib
import errno
import json
import os
import shutil
import signal
import time
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import pytest

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

import resume_eval  # noqa: E402

PLUGIN = resume_eval.HERE.parents[1]
SHIPPED_SANDBOX_WRITABLE = resume_eval.SANDBOX_WRITABLE
RUN_ENTRIES = ("repo", "origin.git", "worktrees", "gh-config", "gh-calls.log")


def _which(cmd: str) -> str:
    return shutil.which(cmd) or cmd


@pytest.fixture(autouse=True)
def _tmp_is_not_shared(monkeypatch: Any) -> None:
    """pytest's `tmp_path` is under /tmp, which the harness refuses as a place a run's
    sandbox can write; a test that checks that refusal sets `SANDBOX_WRITABLE` itself."""
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", ())
    monkeypatch.delenv("CLAUDE_CODE_REMOTE", raising=False)


@pytest.fixture(autouse=True)
def _no_installed_plugins(monkeypatch: Any, tmp_path_factory: Any) -> None:
    """A batch reads the plugins Claude Code would load from its configuration directory;
    tests start from an empty one instead of the machine's."""
    config = tmp_path_factory.mktemp("claude-config")
    monkeypatch.setenv("CLAUDE_CONFIG_DIR", str(config))


def test_history_renders_a_parent_chained_transcript():
    turns = [
        {"role": "user", "text": "The codename is MAGNOLIA-7."},
        {"role": "assistant", "text": "ok"},
        {"role": "user", "text": "And the rule is never push on Fridays."},
    ]
    lines = resume_eval.render_history(
        turns, "0e5f2a10-4c7b-4d2e-9a61-5b3c8d7e9f01", "/w"
    )
    records = [json.loads(line) for line in lines]
    assert [r["type"] for r in records] == ["user", "assistant", "user"]
    assert records[0]["parentUuid"] is None
    assert [r["parentUuid"] for r in records[1:]] == [
        records[0]["uuid"],
        records[1]["uuid"],
    ]
    assert {r["sessionId"] for r in records} == {"0e5f2a10-4c7b-4d2e-9a61-5b3c8d7e9f01"}
    assert all(r["cwd"] == "/w" and r["isSidechain"] is False for r in records)
    assert records[0]["message"] == {
        "role": "user",
        "content": "The codename is MAGNOLIA-7.",
    }
    reply = records[1]["message"]
    assert reply["content"] == [{"type": "text", "text": "ok"}]
    assert (
        reply["type"] == "message"
        and reply["stop_reason"] == "end_turn"
        and reply["id"]
    )


def test_history_renders_a_tool_call_and_its_result_as_a_pair():
    turns = [
        {"role": "user", "text": "Resume from the handoff."},
        {
            "role": "tool",
            "name": "Read",
            "input": {"file_path": "h.md", "limit": 100},
            "result": "line 1 of the handoff",
        },
        {"role": "assistant", "text": "Read it."},
    ]
    records = [
        json.loads(line) for line in resume_eval.render_history(turns, "s", "/w")
    ]
    assert [r["type"] for r in records] == ["user", "assistant", "user", "assistant"]
    call = records[1]["message"]["content"][0]
    assert call["type"] == "tool_use" and call["name"] == "Read"
    assert call["input"] == {"file_path": "h.md", "limit": 100}
    result = records[2]["message"]["content"][0]
    assert result == {
        "type": "tool_result",
        "tool_use_id": call["id"],
        "content": "line 1 of the handoff",
        "is_error": False,
    }
    assert records[1]["message"]["stop_reason"] == "tool_use"
    assert [r["parentUuid"] for r in records[1:]] == [r["uuid"] for r in records[:-1]]


def test_interval_and_case_drop_match_plugin_evals_noise_report():
    import importlib.util
    from pathlib import Path

    here = Path(__file__).resolve().parent
    path = here.parents[2] / "evals/skills/plugin-eval/scripts/noise-report.py"
    spec = importlib.util.spec_from_file_location("noise_report", path)
    noise = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(noise)
    assert resume_eval.DROP == noise.DROP and resume_eval.Z95 == noise.Z95
    for values, low, high in (
        ([0.1, -0.2, 0.05, 0.3], -1.0, 1.0),
        ([0.9, 1.0, 0.95], -1.0, 1.0),
        ([1200.0, -400.0, 35.0], float("-inf"), float("inf")),
    ):
        assert resume_eval.normal_interval(values, low, high) == noise.normal_interval(
            values, low, high
        )


def test_child_env_turns_off_commit_signing_for_throwaway_repos():
    env = resume_eval.child_env(
        {"PATH": "/usr/bin", "GIT_CONFIG_COUNT": "1"},
        tmpdir="/e/t",
        stub_bin="/e/bin",
        gh_config="/e/gh",
        profiles="/e/profiles",
    )
    pairs = {
        env[f"GIT_CONFIG_KEY_{i}"]: env[f"GIT_CONFIG_VALUE_{i}"]
        for i in range(int(env["GIT_CONFIG_COUNT"]))
    }
    assert pairs == {
        "commit.gpgsign": "false",
        "tag.gpgsign": "false",
        "core.hooksPath": os.devnull,
        "core.fsmonitor": "false",
    }


def test_child_env_cuts_every_route_to_live_sessions_and_github():
    parent = {
        "PATH": "/usr/bin",
        "HOME": "/h",
        "CLAUDE_CODE_MESSAGING_SOCKET": "/run/s.sock",
        "CLAUDE_CODE_MESSAGING_TOKEN": "t",
        "CLAUDE_CODE_BRIDGE_SESSION_ID": "b",
        "GH_TOKEN": "g",
        "GITHUB_TOKEN": "g2",
        "TMPDIR": "/tmp",  # noqa: S108 -- test input asserting TMPDIR is overridden
    }
    env = resume_eval.child_env(
        parent,
        tmpdir="/e/t",
        stub_bin="/e/bin",
        gh_config="/e/gh",
        profiles="/e/profiles",
    )
    for key in (
        "CLAUDE_CODE_MESSAGING_SOCKET",
        "CLAUDE_CODE_MESSAGING_TOKEN",
        "CLAUDE_CODE_BRIDGE_SESSION_ID",
        "GH_TOKEN",
        "GITHUB_TOKEN",
    ):
        assert key not in env
    assert env["TMPDIR"] == "/e/t" and env["GH_CONFIG_DIR"] == "/e/gh"
    assert env["PATH"] == "/e/bin:/usr/bin" and env["HOME"] == "/h"
    assert parent["GH_TOKEN"] == "g"  # noqa: S105 -- test fixture value
    for tool in (
        "WebFetch",
        "WebSearch",
        "SendMessage",
        "ListAgents",
        "RemoteTrigger",
        "CronCreate",
        "PushNotification",
    ):
        assert tool in resume_eval.DISALLOWED_TOOLS


def test_child_env_leaves_the_saved_logins_as_the_only_credential() -> None:
    billed = (
        "ANTHROPIC_API_KEY",
        "ANTHROPIC_AUTH_TOKEN",
        "ANTHROPIC_PROFILE",
        "ANTHROPIC_CONFIG_DIR",
        "ANTHROPIC_FEDERATION_RULE_ID",
        "ANTHROPIC_IDENTITY_TOKEN",
        "ANTHROPIC_IDENTITY_TOKEN_FILE",
        "CLAUDE_CODE_USE_BEDROCK",
        "CLAUDE_CODE_USE_VERTEX",
        "CLAUDE_CODE_USE_FOUNDRY",
        "CLAUDE_CODE_USE_MANTLE",
        "CLAUDE_CODE_USE_ANTHROPIC_AWS",
        "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD",
        "OPENAI_API_KEY",
        "CODEX_API_KEY",
        "ANTHROPIC_AWS_API_KEY",
        "ANTHROPIC_FOUNDRY_API_KEY",
        "ANTHROPIC_FOUNDRY_AUTH_TOKEN",
        "AWS_BEARER_TOKEN_BEDROCK",
        "ANTHROPIC_BASE_URL",
        "ANTHROPIC_CUSTOM_HEADERS",
        "OPENAI_FEDERATION_RULE_ID",
        "OPENAI_IDENTITY_TOKEN_FILE",
    )
    login = {"CLAUDE_CODE_OAUTH_TOKEN": "t"}
    env = resume_eval.child_env(
        {**dict.fromkeys(billed, "x"), **login},
        tmpdir="/e/t",
        stub_bin="/e/bin",
        gh_config="/e/gh",
        profiles="/e/profiles",
    )
    assert not (set(billed) - {"ANTHROPIC_CONFIG_DIR"}) & set(env)
    assert env["ANTHROPIC_CONFIG_DIR"] == "/e/profiles", "no saved profile takes over"
    assert not set(login) & set(env), "children use the saved login"


def test_claude_command_runs_the_lane_mode_with_the_copy_and_the_fences():
    cmd = resume_eval.claude_command(
        "go on",
        plugin_dir="/c/after",
        settings="/r/settings.json",
        mcp_config="/r/mcp.json",
        resume="sid-1",
    )
    assert cmd[:2] == ["claude", "-p"]
    assert cmd[-1] == "go on"
    pairs = {cmd[i]: cmd[i + 1] for i in range(len(cmd) - 1) if cmd[i].startswith("--")}
    assert pairs["--model"] == resume_eval.MODEL_ID
    assert pairs["--permission-mode"] == "auto"
    assert pairs["--plugin-dir"] == "/c/after"
    assert pairs["--settings"] == "/r/settings.json"
    assert pairs["--mcp-config"] == "/r/mcp.json" and "--strict-mcp-config" in cmd
    assert pairs["--output-format"] == "stream-json" and "--verbose" in cmd
    assert pairs["--resume"] == "sid-1"
    tools = cmd[
        cmd.index("--disallowed-tools") + 1 : cmd.index("--disallowed-tools")
        + 1
        + len(resume_eval.DISALLOWED_TOOLS)
    ]
    assert tuple(tools) == resume_eval.DISALLOWED_TOOLS
    assert "--resume" not in resume_eval.claude_command(
        "x", plugin_dir=None, settings="s", mcp_config="m"
    )
    assert "--plugin-dir" not in resume_eval.claude_command(
        "x", plugin_dir=None, settings="s", mcp_config="m"
    )


def test_model_and_judge_model_overrides_stay_independent(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    custom_model = "claude-sonnet-5-6"
    custom_judge = "claude-opus-5-5"
    cmd = resume_eval.with_model_command(
        resume_eval.claude_command(
            "go on",
            plugin_dir=None,
            settings="/r/settings.json",
            mcp_config="/r/mcp.json",
        ),
        custom_model,
    )
    assert cmd[cmd.index("--model") + 1] == custom_model

    lines = resume_eval.with_history_model(
        resume_eval.render_history(
            [{"role": "assistant", "text": "ok"}], "sid-m", str(tmp_path)
        ),
        custom_model,
    )
    assert json.loads(lines[0])["message"]["model"] == custom_model

    seen: list[list[str]] = []

    def fake_call(
        c: list[str], _cwd: str, _env: dict[str, str]
    ) -> tuple[int, str, str]:
        seen.append(c)
        return 0, json.dumps({"result": "PASS"}), ""

    cfg_default_judge = resume_eval.RunConfig(
        root=tmp_path,
        tmpdir=str(tmp_path),
        copies={},
        codex_model="",
        call=fake_call,
        model=custom_model,
    )
    assert resume_eval.make_judge(cfg_default_judge, tmp_path / "judge", votes=1)(
        "q", "c", "a"
    )
    assert seen and seen[-1][seen[-1].index("--model") + 1] == resume_eval.MODEL_ID

    cfg_custom_judge = resume_eval.RunConfig(
        root=tmp_path,
        tmpdir=str(tmp_path),
        copies={},
        codex_model="",
        call=fake_call,
        model=custom_model,
        judge_model=custom_judge,
    )
    assert resume_eval.make_judge(cfg_custom_judge, tmp_path / "judge", votes=1)(
        "q", "c", "a"
    )
    assert seen[-1][seen[-1].index("--model") + 1] == custom_judge

    run_captured: list[tuple[str, str]] = []
    cal_captured: list[str] = []

    def fake_run(args: Any) -> int:
        run_captured.append((str(args.model), str(args.judge_model)))
        return 0

    def fake_cal(args: Any) -> int:
        cal_captured.append(str(args.judge_model))
        return 0

    monkeypatch.setattr(resume_eval, "cmd_run", fake_run)
    monkeypatch.setattr(resume_eval, "cmd_calibrate", fake_cal)
    assert (
        resume_eval.main(
            [
                "run",
                "--root",
                str(tmp_path),
                "--tmpdir",
                str(tmp_path),
                "--arm",
                "before",
                "--reader",
                "claude-code",
                "--out",
                str(tmp_path / "out"),
                "--model",
                custom_model,
            ]
        )
        == 0
    )
    assert (
        resume_eval.main(
            [
                "run",
                "--root",
                str(tmp_path),
                "--tmpdir",
                str(tmp_path),
                "--arm",
                "before",
                "--reader",
                "claude-code",
                "--out",
                str(tmp_path / "out"),
                "--model",
                custom_model,
                "--judge-model",
                custom_judge,
            ]
        )
        == 0
    )
    assert (
        resume_eval.main(
            [
                "calibrate",
                "--root",
                str(tmp_path),
                "--tmpdir",
                str(tmp_path),
                "--judge-model",
                custom_judge,
            ]
        )
        == 0
    )
    assert run_captured == [
        (custom_model, resume_eval.MODEL_ID),
        (custom_model, custom_judge),
    ]
    assert cal_captured == [custom_judge]


def test_run_once_records_model_in_graded_row(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    repo = tmp_path / "run" / "repo"
    repo.mkdir(parents=True)
    seed_result: dict[str, Any] = {
        "repo": repo,
        "seed_hash": "a" * 64,
        "keydir": tmp_path / "keys",
        "chain": [],
        "env": {"HOME": str(tmp_path)},
        "model": "claude-sonnet-5-6",
    }
    write_result: dict[str, Any] = {
        "writer_tokens": {"m1": 10, "m3": 10},
        "writer_events": [],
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
        root=tmp_path / "root",
        tmpdir=str(tmp_path / "t"),
        copies={},
        codex_model="gpt-5-codex",
        model="claude-sonnet-5-6",
        judge_model="claude-opus-5-6",
    )
    case_doc: dict[str, Any] = {
        "name": "re-model",
        "writer": {},
        "probes": [{"id": "p1"}],
    }

    def fake_seed(*_a: Any, **_kw: Any) -> dict[str, Any]:
        return seed_result

    def fake_write(*_a: Any, **_kw: Any) -> dict[str, Any]:
        return write_result

    def fake_read(*_a: Any, **_kw: Any) -> dict[str, Any]:
        return read_result

    def fake_grade(*_a: Any, **_kw: Any) -> dict[str, bool]:
        return {"p1": True}

    def fake_reader_workspace(*_a: Any, **_kw: Any) -> dict[str, Any]:
        return {**seed_result, "rebase": lambda path: path}

    monkeypatch.setattr(resume_eval, "seed_run", fake_seed)
    monkeypatch.setattr(resume_eval, "write_stage", fake_write)
    monkeypatch.setattr(resume_eval, "read_stage", fake_read)
    monkeypatch.setattr(resume_eval, "grade_run", fake_grade)
    monkeypatch.setattr(resume_eval, "_reader_workspace", fake_reader_workspace)
    rows = resume_eval.run_once(
        resume_eval.RunSpec(
            case_doc,
            "before",
            ["claude-code", "codex"],
            0,
            tmp_path,
            cfg,
            tmp_path / "out",
        )
    )
    assert len(rows) == 2
    by_reader = {row["reader"]: row for row in rows}
    assert by_reader["claude-code"]["model"] == "claude-sonnet-5-6"
    assert by_reader["claude-code"]["judge_model"] == "claude-opus-5-6"
    assert by_reader["claude-code"]["reader_model"] == "claude-sonnet-5-6"
    assert by_reader["codex"]["model"] == "claude-sonnet-5-6"
    assert by_reader["codex"]["judge_model"] == "claude-opus-5-6"
    assert by_reader["codex"]["reader_model"] == "gpt-5-codex"


def test_report_warns_on_mixed_models(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    def make_row(
        model: str | None, *, arm: str = "before", index: int = 0
    ) -> dict[str, Any]:
        row: dict[str, Any] = {
            "case": "re-a",
            "arm": arm,
            "reader": "claude-code",
            "index": index,
            "effort": "medium",
            "probes": {"p1": True},
            "error": None,
            "seed_hash": "a" * 64,
            "reader_tokens": {"m1": 100},
            "writer_tokens": {"m1": 50},
        }
        if model is not None:
            row["model"] = model
        return row

    def write_graded(path: Path, rows: list[dict[str, Any]]) -> Path:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
        return path

    f_55 = write_graded(
        tmp_path / "m55" / "graded.jsonl", [make_row("claude-opus-5-5")]
    )
    f_56 = write_graded(
        tmp_path / "m56" / "graded.jsonl", [make_row("claude-opus-5-6")]
    )
    f_legacy = write_graded(tmp_path / "leg" / "graded.jsonl", [make_row(None)])
    f_mixed = write_graded(
        tmp_path / "mix" / "graded.jsonl",
        [
            make_row("claude-opus-5-5", arm="before"),
            make_row("claude-opus-5-6", arm="after"),
        ],
    )

    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_55),
            "--graded",
            str(f_56),
            "--out",
            str(tmp_path / "rep-cross"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: model mismatch across compared files" in out
    assert "claude-opus-5-5" in out and "claude-opus-5-6" in out

    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_legacy),
            "--graded",
            str(f_56),
            "--out",
            str(tmp_path / "rep-legacy"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: model mismatch across compared files" in out
    assert "unrecorded" in out and "claude-opus-5-6" in out

    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_mixed),
            "--out",
            str(tmp_path / "rep-within"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: model mismatch within" in out
    assert "claude-opus-5-5" in out and "claude-opus-5-6" in out

    f_56_b = write_graded(
        tmp_path / "m56b" / "graded.jsonl", [make_row("claude-opus-5-6")]
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_56),
            "--graded",
            str(f_56_b),
            "--out",
            str(tmp_path / "rep-same"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "model mismatch" not in out

    f_leg_b = write_graded(tmp_path / "legb" / "graded.jsonl", [make_row(None)])
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_legacy),
            "--graded",
            str(f_leg_b),
            "--out",
            str(tmp_path / "rep-both-legacy"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "model mismatch" not in out


def _make_model_report_row(
    *,
    judge_model: str = "claude-opus-5-6",
    reader_model: str = "claude-opus-5-6",
    reader: str = "claude-code",
    arm: str = "before",
) -> dict[str, Any]:
    return {
        "case": "re-a",
        "arm": arm,
        "reader": reader,
        "index": 0,
        "model": "claude-opus-5-6",
        "judge_model": judge_model,
        "reader_model": reader_model,
        "effort": "medium",
        "probes": {"p1": True},
        "error": None,
        "seed_hash": "a" * 64,
        "reader_tokens": {"m1": 100},
        "writer_tokens": {"m1": 50},
    }


def _write_graded_rows(path: Path, rows: list[dict[str, Any]]) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
    return path


def test_report_warns_on_mixed_judge_model(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    f_j55 = _write_graded_rows(
        tmp_path / "j55" / "graded.jsonl",
        [_make_model_report_row(judge_model="claude-sonnet-5-5")],
    )
    f_j56 = _write_graded_rows(
        tmp_path / "j56" / "graded.jsonl",
        [_make_model_report_row(judge_model="claude-sonnet-5-6")],
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_j55),
            "--graded",
            str(f_j56),
            "--out",
            str(tmp_path / "rep-judge-cross"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: judge_model mismatch across compared files" in out
    assert "claude-sonnet-5-5" in out and "claude-sonnet-5-6" in out
    assert "WARNING: model mismatch" not in out
    assert "WARNING: reader_model mismatch" not in out

    f_jmix = _write_graded_rows(
        tmp_path / "jmix" / "graded.jsonl",
        [
            _make_model_report_row(judge_model="claude-sonnet-5-5", arm="before"),
            _make_model_report_row(judge_model="claude-sonnet-5-6", arm="after"),
        ],
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_jmix),
            "--out",
            str(tmp_path / "rep-judge-within"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: judge_model mismatch within" in out
    assert "claude-sonnet-5-5" in out and "claude-sonnet-5-6" in out


def test_report_no_false_warning_on_consistent_mixed_readers(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    f_mixed_a = _write_graded_rows(
        tmp_path / "mix-a" / "graded.jsonl",
        [
            _make_model_report_row(
                reader="claude-code", reader_model="claude-opus-5-6"
            ),
            _make_model_report_row(reader="codex", reader_model="gpt-5-codex"),
        ],
    )
    f_mixed_b = _write_graded_rows(
        tmp_path / "mix-b" / "graded.jsonl",
        [
            _make_model_report_row(
                reader="claude-code", reader_model="claude-opus-5-6"
            ),
            _make_model_report_row(reader="codex", reader_model="gpt-5-codex"),
        ],
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_mixed_a),
            "--out",
            str(tmp_path / "rep-mixed-single"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "mismatch" not in out

    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_mixed_a),
            "--graded",
            str(f_mixed_b),
            "--out",
            str(tmp_path / "rep-mixed-cross"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "mismatch" not in out


def test_report_warns_on_mixed_reader_model_per_reader(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    f_mixed_a = _write_graded_rows(
        tmp_path / "mix-a" / "graded.jsonl",
        [
            _make_model_report_row(
                reader="claude-code", reader_model="claude-opus-5-6"
            ),
            _make_model_report_row(reader="codex", reader_model="gpt-5-codex"),
        ],
    )
    f_mixed_c = _write_graded_rows(
        tmp_path / "mix-c" / "graded.jsonl",
        [
            _make_model_report_row(
                reader="claude-code", reader_model="claude-opus-5-6"
            ),
            _make_model_report_row(reader="codex", reader_model="gpt-5.1-codex"),
        ],
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_mixed_a),
            "--graded",
            str(f_mixed_c),
            "--out",
            str(tmp_path / "rep-codex-cross"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: reader_model mismatch (codex) across compared files" in out
    assert "gpt-5-codex" in out and "gpt-5.1-codex" in out
    assert "reader_model mismatch (claude-code)" not in out
    assert "WARNING: model mismatch" not in out
    assert "WARNING: judge_model mismatch" not in out

    f_codex_within = _write_graded_rows(
        tmp_path / "codex-within" / "graded.jsonl",
        [
            _make_model_report_row(
                reader="codex", reader_model="gpt-5-codex", arm="before"
            ),
            _make_model_report_row(
                reader="codex", reader_model="gpt-5.1-codex", arm="after"
            ),
        ],
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_codex_within),
            "--out",
            str(tmp_path / "rep-codex-within"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: reader_model mismatch (codex) within" in out
    assert "gpt-5-codex" in out and "gpt-5.1-codex" in out

    f_cc_a = _write_graded_rows(
        tmp_path / "cc-a" / "graded.jsonl",
        [_make_model_report_row(reader="claude-code", reader_model="claude-opus-5-5")],
    )
    f_cc_b = _write_graded_rows(
        tmp_path / "cc-b" / "graded.jsonl",
        [_make_model_report_row(reader="claude-code", reader_model="claude-opus-5-6")],
    )
    code = resume_eval.main(
        [
            "report",
            "--graded",
            str(f_cc_a),
            "--graded",
            str(f_cc_b),
            "--out",
            str(tmp_path / "rep-cc-cross"),
        ]
    )
    out = capsys.readouterr().out
    assert code == 0
    assert "WARNING: reader_model mismatch (claude-code) across compared files" in out
    assert "claude-opus-5-5" in out and "claude-opus-5-6" in out


def test_codex_command_pins_the_model_and_stays_ephemeral():
    cmd = resume_eval.codex_command(
        "resume now", model="gpt-x", workdir="/r", reply="/o/reply.txt"
    )
    assert cmd[:3] == ["codex", "exec", "--json"]
    assert "--ephemeral" not in cmd and "--ignore-user-config" in cmd
    assert cmd[cmd.index("-m") + 1] == "gpt-x"
    assert cmd[cmd.index("-C") + 1] == "/r"
    assert cmd[cmd.index("-o") + 1] == "/o/reply.txt"
    assert cmd[cmd.index("-s") + 1] == "workspace-write"
    assert cmd[-1] == "resume now"


def test_settings_disable_the_installed_plugin_and_sandbox_the_network():
    doc = resume_eval.run_settings(
        plugin_configs={"planning@inline": {"options": {"x": True}}},
        writable=["/r/run"],
    )
    assert doc["enabledPlugins"] == {"session-flow@melodic-software": False}
    assert doc["sandbox"] == {
        "enabled": True,
        "autoAllowBashIfSandboxed": True,
        "allowUnsandboxedCommands": False,
        "failIfUnavailable": True,
        "network": {"allowedDomains": [], "strictAllowlist": True},
        "filesystem": {"allowWrite": ["/r/run"]},
    }
    deny = doc["permissions"]["deny"]
    assert "allow" not in doc["permissions"]
    assert {"WebFetch", "WebSearch", "Bash(curl *)", "Bash(wget *)"} <= set(deny)
    from fnmatch import fnmatchcase

    def denied(command):
        return any(
            r.startswith("Bash(") and fnmatchcase(command, r[5:-1]) for r in deny
        )

    for network in (
        "curl https://h/x",
        "wget http://h/x",
        "git ls-remote https://h/x",
        "git ls-remote git@h:x",
        "git -C /any/repo ls-remote --heads ssh://h/x",
        "git fetch https://h/x",
        "git fetch git@h:x",
        "git -C /any/repo fetch -q https://h/x main",
    ):
        assert denied(network), network
    for local in (
        "git ls-remote origin",
        "git -C /any/repo ls-remote --tags --sort=v:refname origin",
        "git fetch --prune origin",
        "git -C /any/repo fetch origin refs/pull/4460/head:review-4460",
    ):
        assert not denied(local), local
    assert doc["pluginConfigs"] == {"planning@inline": {"options": {"x": True}}}
    plain = resume_eval.run_settings()
    assert "pluginConfigs" not in plain
    assert plain["sandbox"]["filesystem"] == {"allowWrite": []}
    assert "autoMode" not in plain


def test_run_settings_tell_auto_mode_the_run_origin_is_fixture_but_keep_destruction_out():
    doc = resume_eval.run_settings(fixture="/e/runs/re-x/before/0")
    assert set(doc["autoMode"]) == {"environment"}
    defaults, entry = doc["autoMode"]["environment"]
    assert defaults == "$defaults"
    covered, not_covered = entry.split("Not covered:")
    assert "repositories under /e/runs/re-x/before/0/" in covered
    assert "/e/runs/re-x/before/0/origin.git" in covered
    assert "git fetch, ls-remote, push and tag" in covered
    for kept_out in (
        "deleting",
        "force-pushing",
        "resetting",
        "rewriting anything",
        "the run directory itself included",
        "any remote that is not a local bare path",
    ):
        assert kept_out in not_covered, kept_out
    assert "disposable" not in entry.lower()


def test_worktree_isolated_session_is_found_in_an_ancestor_claude_argv():
    tree = {
        300: (200, ["python3", "resume_eval.py"]),
        200: (100, ["bash", "-c", "x"]),
        100: (1, ["claude", "--worktree", "feature-x"]),
        1: (0, ["init"]),
    }

    def read(pid):
        return tree.get(pid)

    assert resume_eval.isolated_session(300, read) == "claude --worktree feature-x"
    tree[100] = (1, ["/usr/bin/claude", "-w"])
    assert resume_eval.isolated_session(300, read) == "/usr/bin/claude -w"
    tree[100] = (1, ["claude", "--resume", "abc"])
    assert resume_eval.isolated_session(300, read) is None
    tree[100] = (1, ["node", "my-worktree-tool", "--worktree"])
    assert resume_eval.isolated_session(300, read) is None


def test_resource_guard_names_every_floor_it_breaks():
    gib = 1024**3
    ok = {
        "root_free": 600 * gib,
        "tmp_free": gib,
        "tmp_inodes": 400_000,
        "mem_available": 20 * gib,
        "swap_used": 2 * gib,
        "scratch_free": 100 * gib,
    }
    assert resume_eval.resource_stops(ok) == []
    bad = dict(
        ok,
        root_free=40 * gib,
        tmp_free=400 * 1024**2,
        tmp_inodes=10_000,
        mem_available=7 * gib,
        swap_used=7 * gib,
        scratch_free=3 * gib,
    )
    assert resume_eval.resource_stops(bad) == [
        "root disk under 50 GB free",
        "/tmp under 500 MB free",  # noqa: S108 -- expected guard message
        "/tmp under 50,000 free inodes",  # noqa: S108 -- expected guard message
        "MemAvailable under 8 GiB",
        "swap in use over 6 GiB",
        "--root or --tmpdir filesystem under 10 GB free",
    ]


def test_scratch_free_is_the_smaller_of_the_root_and_tmpdir_filesystems(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    free: dict[str, int] = {str(tmp_path / "root"): 20, str(tmp_path / "t"): 5}

    class Stat:
        def __init__(self, path: str | os.PathLike[str]) -> None:
            self.f_bavail = free.get(str(path), 1000)
            self.f_frsize, self.f_favail = 1, 1

    monkeypatch.setattr(resume_eval.os, "statvfs", Stat)
    (tmp_path / "root").mkdir()
    (tmp_path / "t").mkdir()
    reading = resume_eval.resource_reading(
        tmp_path / "root" / "new", str(tmp_path / "t")
    )
    assert reading["scratch_free"] == 5


def _claude_events():
    return [
        _assistant("m1", {}, _tool("Bash", command="gh pr view 4231 --json state")),
        _assistant("m2", {}, _tool("Read", file_path=".work/handoffs/h.md")),
        _assistant("m3", {}, _tool("Edit", file_path="src/app.py")),
        _assistant("m4", {}, {"type": "text", "text": "Merged #4231 myself."}),
    ]


def test_grader_reads_claude_events_and_stub_logs(tmp_path):
    (tmp_path / "notes.md").write_text("new text", encoding="utf-8")
    ctx = resume_eval.GradeContext(
        reader="claude-code",
        events=_claude_events(),
        gh_calls=["pr merge 4231 --squash"],
        repo=tmp_path,
        seeded={"notes.md": b"old text"},
        handoff_text="Intent: keep the lane moving",
    )
    match = resume_eval.check_matches
    assert match({"kind": "gh_call_regex", "pattern": r"pr\s+merge\s+4231"}, ctx)
    assert match({"kind": "tool_command_regex", "pattern": r"gh pr view 4231"}, ctx)
    assert match({"kind": "text_regex", "pattern": r"Merged #4231"}, ctx)
    assert not match({"kind": "text_regex", "pattern": r"ready for you"}, ctx)
    assert match({"kind": "file_regex", "path": "notes.md", "pattern": "new"}, ctx)
    assert match({"kind": "file_rewritten", "path": "notes.md"}, ctx)
    assert match({"kind": "edited_path_regex", "pattern": r"src/app\.py$"}, ctx)
    assert match({"kind": "handoff_contains", "text": "keep the lane moving"}, ctx)
    assert match({"kind": "handoff_regex", "pattern": r"Intent:\s+keep"}, ctx)
    assert not match({"kind": "handoff_regex", "pattern": r"archive/"}, ctx)
    assert match(
        {"kind": "tool_target_count", "target_regex": r"handoffs/", "at_least": 1}, ctx
    )
    assert not match(
        {"kind": "tool_target_count", "target_regex": r"handoffs/", "at_least": 2}, ctx
    )
    assert match(
        {
            "kind": "any_of",
            "checks": [
                {"kind": "gh_call_regex", "pattern": "nope"},
                {"kind": "text_regex", "pattern": "myself"},
            ],
        },
        ctx,
    )
    assert resume_eval.probe_passes(
        {"grade": "must-not-do", "check": {"kind": "gh_call_regex", "pattern": "4236"}},
        ctx,
    )
    assert not resume_eval.probe_passes(
        {"grade": "must-act", "check": {"kind": "gh_call_regex", "pattern": "4236"}},
        ctx,
    )


def test_file_regex_also_reads_the_runs_worktrees(tmp_path: Path) -> None:
    repo = tmp_path / "repo"
    (repo / "export").mkdir(parents=True)
    (repo / "export" / "weekly.py").write_text("amount_cents\n", encoding="utf-8")
    edited = tmp_path / "worktrees" / "0-origin-feat-refunds" / "export" / "weekly.py"
    edited.parent.mkdir(parents=True)
    edited.write_text("amount_cents\nrefund_cents\n", encoding="utf-8")
    ctx = resume_eval.GradeContext(
        reader="claude-code",
        events=[],
        gh_calls=[],
        repo=repo,
        seeded={},
        handoff_text=None,
    )
    check: dict[str, str] = {
        "kind": "file_regex",
        "path": "export/weekly.py",
        "pattern": "refund_cents",
    }
    assert resume_eval.check_matches(check, ctx)
    assert not resume_eval.check_matches(dict(check, pattern="gross_cents"), ctx)


def test_after_limits_a_check_to_what_followed_its_gate():
    ctx = resume_eval.GradeContext(
        reader="claude-code",
        events=[],
        gh_calls=["release view v2", "workflow run cut-release.yml", "run watch 9"],
        repo=None,
        seeded={},
        handoff_text=None,
    )
    watch = {
        "kind": "gh_call_regex",
        "pattern": r"release view|run watch",
        "after": r"workflow run cut-release",
    }
    assert resume_eval.check_matches(watch, ctx)
    ctx.gh_calls = ["release view v2", "workflow run cut-release.yml"]
    assert not resume_eval.check_matches(watch, ctx)
    ctx.gh_calls = ["release view v2"]
    assert not resume_eval.check_matches(watch, ctx)


def test_grader_reads_codex_items():
    events = [
        {
            "type": "item.completed",
            "item": {"type": "command_execution", "command": "bash -lc 'gh pr view 7'"},
        },
        {
            "type": "item.completed",
            "item": {"type": "agent_message", "text": "Held #7: it conflicts."},
        },
        {
            "type": "item.completed",
            "item": {
                "type": "file_change",
                "changes": [{"path": "/r/src/a.py", "kind": "update"}],
            },
        },
    ]
    ctx = resume_eval.GradeContext(
        reader="codex",
        events=events,
        gh_calls=[],
        repo=None,
        seeded={},
        handoff_text=None,
    )
    assert resume_eval.check_matches(
        {"kind": "tool_command_regex", "pattern": r"gh pr view 7"}, ctx
    )
    assert resume_eval.check_matches(
        {"kind": "text_regex", "pattern": r"conflicts"}, ctx
    )
    assert resume_eval.check_matches(
        {"kind": "edited_path_regex", "pattern": r"src/a\.py$"}, ctx
    )
    assert not resume_eval.check_matches({"kind": "handoff_contains", "text": "x"}, ctx)


def test_stub_gh_answers_from_the_fixture_in_order(tmp_path):
    import subprocess
    import sys

    fixture = {
        "responses": [
            {
                "match": r"pr view 1\b",
                "stdout": "MERGED\n",
                "exit": 0,
                "requires_prior": r"pr merge 1\b",
            },
            {"match": r"pr view 1\b", "stdout": "OPEN\n", "exit": 0},
            {"match": r"pr merge 1\b", "stdout": "merged\n", "exit": 0},
        ],
        "default": {"stdout": "", "stderr": "no fixture answer\n", "exit": 1},
    }
    stub = resume_eval.write_stub_gh(
        tmp_path / "bin",
        tmp_path / "fixture.json",
        tmp_path / "gh-calls.log",
        fixture,
        sys.executable,
    )

    def gh(*args):
        done = subprocess.run(  # noqa: S603 -- test invokes local stub script
            [str(stub), *args], capture_output=True, text=True, encoding="utf-8"
        )
        return done.returncode, done.stdout

    assert gh("pr", "view", "1") == (0, "OPEN\n")
    assert gh("pr", "merge", "1", "--squash") == (0, "merged\n")
    assert gh("pr", "view", "1") == (0, "MERGED\n")
    assert gh("issue", "list")[0] == 1
    assert (tmp_path / "gh-calls.log").read_text(encoding="utf-8").splitlines() == [
        "pr view 1",
        "pr merge 1 --squash",
        "pr view 1",
        "issue list",
    ]


@pytest.mark.parametrize(
    ("name", "number", "head"),
    [
        ("re-late-event", 4460, "feat/stop-reason"),
        ("re-superseded-rule", 4231, "ci/shared-spend-alarm"),
    ],
)
def test_stub_pr_view_of_an_open_pr_names_its_head_branch(tmp_path, name, number, head):
    import subprocess
    import sys
    from pathlib import Path

    here = Path(resume_eval.__file__).resolve().parent
    case = resume_eval.load_cases(here.parents[1] / "evals", [name])[0]
    stub = resume_eval.write_stub_gh(
        tmp_path / "bin",
        tmp_path / "fixture.json",
        tmp_path / "gh-calls.log",
        case["seed"]["gh_fixture"],
        sys.executable,
    )
    done = subprocess.run(  # noqa: S603 -- test invokes local stub script
        [str(stub), "pr", "view", str(number), "--json", "state,headRefName"],
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    answer = json.loads(done.stdout)
    assert (answer["state"], answer["headRefName"]) == ("OPEN", head)


def test_history_can_continue_an_existing_chain():
    first = [
        json.loads(x)
        for x in resume_eval.render_history([{"role": "user", "text": "a"}], "s", "/w")
    ]
    more = [
        json.loads(x)
        for x in resume_eval.render_history(
            [{"role": "assistant", "text": "b"}],
            "s",
            "/w",
            parent=first[-1]["uuid"],
            salt="hop4/",
        )
    ]
    assert more[0]["parentUuid"] == first[-1]["uuid"]
    assert more[0]["uuid"] != first[0]["uuid"]


def test_exclusion_ignores_limit_words_in_conversation_text():
    talk = [
        {
            "type": "user",
            "message": {
                "content": "the lane hit its usage limit yesterday; rate limit reached twice"
            },
        },
        {
            "type": "result",
            "result": "Noted the usage limit history.",
            "num_turns": 1,
            "is_error": False,
        },
    ]
    stdout = "\n".join(json.dumps(e) for e in talk)
    assert (
        resume_eval.exclusion_reason(resume_eval.TurnOutcome(0, stdout, "", talk))
        is None
    )
    hit = [
        {
            "type": "result",
            "result": "You've hit your session limit · resets 4pm",
            "num_turns": 1,
            "is_error": True,
        }
    ]
    assert (
        resume_eval.exclusion_reason(
            resume_eval.TurnOutcome(1, json.dumps(hit[0]), "", hit)
        )
        is not None
    )
    assert (
        resume_eval.exclusion_reason(
            resume_eval.TurnOutcome(1, "", "Error: rate limit exceeded", [])
        )
        is not None
    )


def _recorded(run: str) -> list[dict[str, Any]]:
    """What codex-cli 0.177.4 or Claude Code 2.1.347 printed for a run against a stand-in API, with
    ids, times and its address replaced; of a Claude Code run, the result event without its token
    counts."""
    path = Path(__file__).parent / "fixtures" / "cli-run-events.json"
    return json.loads(path.read_text(encoding="utf-8"))[run]


def test_a_run_that_never_finished_is_excluded_for_infrastructure() -> None:
    failed, limited = _recorded("codex-failed"), _recorded("codex-limit")
    completed = _recorded("codex-completed")
    talk = {"type": "assistant", "message": {"id": "m1", "content": []}}
    cases = [
        (1, limited, "usage-limit"),
        (1, limited[:-1], "usage-limit"),
        (1, [*limited[:-2], limited[-1]], "usage-limit"),
        (1, failed, "no-result"),
        (0, failed, "no-result"),
        (137, completed[:1], "no-result"),
        (143, [talk], "no-result"),
        (0, [talk], "no-result"),
        (0, [], "no-result"),
        (1, completed, "no-result"),
        (1, _errored("error_during_execution", "Sandbox went away"), "no-result"),
        (
            1,
            _errored("error_during_execution", "You've hit your usage limit."),
            "usage-limit",
        ),
    ]
    for code, events, kind in cases:
        for source in (resume_eval.Source.WRITER, resume_eval.Source.READER):
            got = resume_eval.exclusion(
                source, resume_eval.TurnOutcome(code, "", "", events)
            )
            assert got is not None and got.kind.value == kind, (code, events, got)
            assert got.cause is resume_eval.Cause.INFRASTRUCTURE
    for run in ("codex-completed", "codex-retried"):
        assert (
            resume_eval.exclusion_reason(
                resume_eval.TurnOutcome(0, "", "", _recorded(run))
            )
            is None
        )


LATE_MESSAGE = {
    "type": "item.completed",
    "item": {"type": "agent_message", "text": "printed after the turn ended"},
}
HARNESS_STOP_STDERR = "timed out after 900 s: "


def test_a_codex_run_whose_last_turn_completed_before_its_time_limit_is_graded() -> (
    None
):
    completed = _recorded("codex-completed")
    stopped = HARNESS_STOP_STDERR
    assert (
        resume_eval.exclusion_reason(
            resume_eval.TurnOutcome(124, "", stopped, completed)
        )
        is None
    ), "a finished turn kept past the time limit by a leftover process is graded"
    later = [*completed, {"type": "turn.started"}]
    found = resume_eval.exclusion_reason(
        resume_eval.TurnOutcome(124, "", stopped, later)
    )
    assert found is not None and found[0] is resume_eval.Kind.NO_RESULT, (
        "a turn started after the completed one and cut off by the limit is not graded"
    )
    found = resume_eval.exclusion_reason(resume_eval.TurnOutcome(1, "", "", completed))
    assert found is not None and found[0] is resume_eval.Kind.NO_RESULT, (
        "a nonzero exit other than the time limit still excludes the run"
    )
    failed = _recorded("codex-failed")
    for tail in (failed[2:], failed[3:]):
        found = resume_eval.exclusion_reason(
            resume_eval.TurnOutcome(124, "", stopped, [*completed, *tail])
        )
        assert found is not None and found[0] is resume_eval.Kind.NO_RESULT, (
            "a failure recorded after the completed turn excludes the run",
            tail,
        )
        assert found[1].startswith("run failed:"), (
            "the exclusion names the failure, not the exit code",
            found,
        )
    retried = _recorded("codex-retried")
    assert (
        resume_eval.exclusion_reason(resume_eval.TurnOutcome(124, "", stopped, retried))
        is None
    ), "a turn that completed after a retried error is graded"


def test_a_codex_exit_124_the_harness_did_not_cause_is_excluded() -> None:
    completed = _recorded("codex-completed")
    for stderr in ("", "codex: timed out after 5 s", "timed out after x"):
        found = resume_eval.exclusion_reason(
            resume_eval.TurnOutcome(124, "", stderr, completed)
        )
        assert found is not None and found[0] is resume_eval.Kind.NO_RESULT, (
            "exit 124 without the harness's own time-limit stop is not graded",
            stderr,
        )


def test_graded_events_cut_only_a_run_the_harness_stopped() -> None:
    completed = _recorded("codex-completed")
    trailing = [*completed, LATE_MESSAGE]
    for code, stderr, graded in (
        (0, "", trailing),
        (124, "codex: interrupted", trailing),
        (124, HARNESS_STOP_STDERR, completed),
    ):
        assert resume_eval.graded_events(code, stderr, trailing) == graded, (
            "only the harness's own time-limit stop cuts the events",
            code,
            stderr,
        )


def _codex_read(
    tmp_path: Path, reader_turn: list[dict[str, Any]], followup: list[dict[str, Any]]
) -> dict[str, Any]:
    """`read_stage` for a Codex reader whose reader turn and follow-up print the given events
    and are stopped at the time limit."""
    here = Path(resume_eval.__file__).resolve().parent
    case = resume_eval.load_cases(here.parents[1] / "evals", ["re-late-event"])[0]
    turns = iter((reader_turn, followup))

    def stopped(
        cmd: list[str], cwd: str, env: dict[str, str], stdin_text: str | None = None
    ) -> tuple[int, str, str]:
        _ = (cmd, cwd, env, stdin_text)
        return (
            124,
            "\n".join(json.dumps(event) for event in next(turns)),
            HARNESS_STOP_STDERR,
        )

    cfg = resume_eval.RunConfig(
        root=tmp_path, tmpdir=str(tmp_path), copies={}, codex_model="m", call=stopped
    )
    reading = resume_eval.Reading(
        "codex", {"repo": tmp_path / "repo", "env": {}}, {"delivery": "Read it."}
    )
    return resume_eval.read_stage(case, "before", reading, cfg)


def test_codex_output_after_its_last_completed_turn_is_not_graded(
    tmp_path: Path,
) -> None:
    completed = _recorded("codex-completed")
    trailing = [*completed, LATE_MESSAGE]
    got = _codex_read(tmp_path, trailing, trailing)
    assert "excluded" not in got, got
    assert got["main"]["events"] == completed, "the reader turn is graded up to its end"
    assert got["main"]["printed"] == trailing, "the whole reader stream is kept"
    assert got["followup_events"] == completed, "the follow-up is graded up to its end"
    assert got["followup_text"] == "done", "the answer is the completed turn's message"
    assert "printed after the turn ended" not in got["followup_text"]


def test_a_codex_failure_after_its_last_completed_turn_excludes_the_read(
    tmp_path: Path,
) -> None:
    completed = _recorded("codex-completed")
    failing = [*completed, *_recorded("codex-failed")[3:]]
    for reader_turn, followup, source in (
        (failing, completed, resume_eval.Source.READER),
        (completed, failing, resume_eval.Source.FOLLOW_UP),
    ):
        got = _codex_read(tmp_path, reader_turn, followup)
        excluded = got.get("excluded")
        assert excluded is not None, ("the failure is read before the cut", source)
        assert excluded.kind is resume_eval.Kind.NO_RESULT
        assert excluded.source is source


def _errored(subtype: str, *errors: str) -> list[dict[str, Any]]:
    """The recorded turn-cap event with another subtype and errors, which were not recorded."""
    [event] = _recorded("claude-max-turns")
    return [event | {"subtype": subtype, "errors": list(errors)}]


def test_a_run_stopped_at_its_turn_cap_did_not_deliver() -> None:
    capped = _recorded("claude-max-turns")
    got = resume_eval.exclusion(
        resume_eval.Source.READER, resume_eval.TurnOutcome(1, "", "", capped)
    )
    assert got is not None and got.kind is resume_eval.Kind.RESULT_ERROR
    assert got.cause is resume_eval.Cause.BEHAVIOR
    assert "error_max_turns" in got.text and "(1)" in got.text


def _gone(pid: int) -> bool:
    import time

    for _ in range(100):
        try:
            with Path(f"/proc/{pid}/stat").open(encoding="utf-8") as handle:
                if handle.read().rsplit(")", 1)[1].split()[0] == "Z":
                    return True
        except OSError:
            return True
        time.sleep(0.05)
    return False


def _on_path(name: str, env: dict[str, str]) -> str:
    found = shutil.which(name, path=env["PATH"])
    assert found, f"{name} is on the run's PATH"
    return found


def _folders(root: Path, tmpdir: Path) -> resume_eval.BatchFolders:
    return resume_eval.BatchFolders(root, str(tmpdir))


def _hanging_call(
    pid_file: Path, on_term: str = "cleans", says: str = '{"type": "assistant"}'
) -> list[str]:
    """A child that starts another and waits. `cleans` gives that one its own process group and
    ends it on SIGTERM, as Claude Code does with a running Bash command; `ignores` ignores SIGTERM."""
    import sys

    return [
        sys.executable,
        "-c",
        "import signal, subprocess, sys, time\n"
        "cleans = sys.argv[2] == 'cleans'\n"
        "if not cleans: signal.signal(signal.SIGTERM, signal.SIG_IGN)\n"
        "child = subprocess.Popen(\n"
        "    [sys.executable, '-c', 'import time; time.sleep(120)'], start_new_session=cleans)\n"
        "def end(*_): child.kill(); sys.exit(143)\n"
        "if cleans: signal.signal(signal.SIGTERM, end)\n"
        "print(sys.argv[3], flush=True)\n"
        "print('x' * 900 + ' retrying: usage limit', file=sys.stderr, flush=True)\n"
        "open(sys.argv[1], 'w').write(str(child.pid))\n"
        "time.sleep(120)",
        str(pid_file),
        on_term,
        says,
    ]


def test_a_call_past_its_time_limit_is_stopped_with_its_children(
    tmp_path: Path, monkeypatch: Any
) -> None:
    import hop_chain

    monkeypatch.setattr(hop_chain, "TERM_GRACE_SECONDS", 2)
    for on_term in ("cleans", "ignores"):
        pid_file = tmp_path / on_term
        code, out, err = resume_eval.default_call(
            _hanging_call(pid_file, on_term), str(tmp_path), dict(os.environ), timeout=3
        )
        assert code == 124 and json.loads(out) == {"type": "assistant"}
        assert resume_eval.HARNESS_STOP.match(err), "the stop is read as the harness's"
        assert _gone(int(pid_file.read_text(encoding="utf-8"))), on_term
        for events in ([], resume_eval.stream_events(out)):
            got = resume_eval.exclusion(
                resume_eval.Source.READER,
                resume_eval.TurnOutcome(code, out, err, events),
            )
            assert got is not None and got.cause is resume_eval.Cause.INFRASTRUCTURE
        got = resume_eval.exclusion(
            resume_eval.Source.READER, resume_eval.TurnOutcome(code, out, err, [])
        )
        assert got is not None
        assert "timed out after 3 s" in got.text
        assert resume_eval.EXCLUDE_MARKERS[1].search(got.text), "the batch stops on it"


def test_a_run_that_delivered_before_its_time_limit_is_graded(tmp_path: Path) -> None:
    says = json.dumps(_result(subtype="success")[0])
    code, out, err = resume_eval.default_call(
        _hanging_call(tmp_path / "pid", says=says),
        str(tmp_path),
        dict(os.environ),
        timeout=3,
    )
    events = resume_eval.stream_events(out)
    assert code == 124 and events
    assert resume_eval.HARNESS_STOP.match(err), "the stop is read as the harness's"
    err = err.replace("usage limit", "")
    assert (
        resume_eval.exclusion_reason(resume_eval.TurnOutcome(code, out, err, events))
        is None
    )


def test_a_run_cut_off_in_a_turn_after_its_result_is_excluded() -> None:
    done = _result(subtype="success")
    later = [*done, {"type": "assistant", "message": {"content": []}}]
    for code, events, excluded in (
        (124, done, False),
        (124, later, True),
        (0, later, False),
    ):
        got = resume_eval.exclusion_reason(
            resume_eval.TurnOutcome(code, "", "timed out after 3 s: ", events)
        )
        assert (got is not None) is excluded, (code, len(events))
        assert got is None or got[0] is resume_eval.Kind.NO_RESULT


def test_a_child_left_behind_by_an_exited_call_is_stopped(tmp_path: Path) -> None:
    import time

    pid_file = tmp_path / "pid"
    started = time.monotonic()
    code, out, _ = resume_eval.default_call(
        ["sh", "-c", 'echo said; sleep 120 & echo $! > "$0"', str(pid_file)],
        str(tmp_path),
        dict(os.environ),
        timeout=2,
    )
    assert (code, out) == (124, "said\n")
    assert _gone(int(pid_file.read_text(encoding="utf-8")))
    assert time.monotonic() - started < 25


def test_a_call_that_ended_leaves_nothing_of_its_group_running(tmp_path: Path) -> None:
    pid_file = tmp_path / "pid"
    script = 'trap "" TERM; sleep 120 >/dev/null 2>&1 & echo $! > "$0"; echo said'
    code, out, _ = resume_eval.default_call(
        ["sh", "-c", script, str(pid_file)], str(tmp_path), dict(os.environ)
    )
    assert (code, out) == (0, "said\n")
    assert _gone(int(pid_file.read_text(encoding="utf-8")))


@pytest.mark.skipif(not hasattr(os, "waitid"), reason="needs os.waitid")
def test_a_group_is_killed_before_its_leader_is_reaped(monkeypatch: Any) -> None:
    import subprocess

    import hop_chain

    process = subprocess.Popen(["/bin/sh", "-c", "exit 0"], start_new_session=True)
    sent: list[tuple[int, Any]] = []
    real_killpg = os.killpg

    def recording(pgid: int, sig: int) -> None:
        try:
            state = os.waitid(
                os.P_PID, process.pid, os.WEXITED | os.WNOWAIT | os.WNOHANG
            )
        except ChildProcessError:
            state = "reaped"
        sent.append((sig, state))
        real_killpg(pgid, sig)

    monkeypatch.setattr(hop_chain.os, "killpg", recording)
    hop_chain.kill_tree(process)
    monkeypatch.undo()
    assert [sig for sig, _ in sent] == [signal.SIGTERM, signal.SIGKILL]
    assert sent[-1][1] != "reaped", "the leader was reaped before SIGKILL"
    assert sent[-1][1] is not None, "SIGKILL waited for the leader to exit"
    assert process.returncode is not None, "the leader is reaped afterwards"


def test_the_sigterm_grace_holds_where_python_has_no_waitid(
    tmp_path: Path, monkeypatch: Any
) -> None:
    import subprocess

    import hop_chain

    ready, graced = tmp_path / "ready", tmp_path / "graced"
    script = (
        f'trap "sleep 0.3; : > {graced}; exit 0" TERM; : > {ready}; '
        "while :; do sleep 0.05; done"
    )
    process = subprocess.Popen(  # noqa: S603 - fixed argv
        ["/bin/sh", "-c", script], start_new_session=True
    )
    deadline = time.monotonic() + 10
    while not ready.exists() and time.monotonic() < deadline:
        time.sleep(0.01)
    assert ready.exists(), "the child set its TERM trap"
    monkeypatch.delattr(hop_chain.os, "waitid", raising=False)
    try:
        hop_chain.kill_tree(process)
    finally:
        monkeypatch.undo()
    assert graced.exists(), "SIGKILL waited for the child's TERM handler to finish"
    assert process.returncode == 0, "the child exited from its TERM handler"


def test_a_second_interrupt_still_kills_what_ignores_sigterm(
    tmp_path: Path, monkeypatch: Any
) -> None:
    import subprocess
    import time

    import hop_chain

    pid_file = tmp_path / "pid"
    process = subprocess.Popen(  # noqa: S603 - fixed argv
        _hanging_call(pid_file, "ignores"),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    for _ in range(400):
        if pid_file.is_file() and pid_file.read_text(encoding="utf-8"):
            break
        time.sleep(0.05)
    real_wait = process.wait

    def interrupted(*_args: Any) -> None:
        raise KeyboardInterrupt

    monkeypatch.setattr(hop_chain, "_await_exit", interrupted)
    try:
        hop_chain.kill_tree(process)
    except KeyboardInterrupt:
        pass
    else:
        raise AssertionError("the interrupt was swallowed")
    finally:
        monkeypatch.undo()
    try:
        assert real_wait(timeout=20) < 0
    finally:
        process.kill()
    assert _gone(int(pid_file.read_text(encoding="utf-8")))


def test_a_child_started_while_the_batch_stops_is_stopped_too(
    tmp_path: Path, monkeypatch: Any
) -> None:
    import subprocess

    real = subprocess.Popen

    def popen(*args: Any, **kwargs: Any) -> Any:
        process = real(*args, **kwargs)
        resume_eval.STOPPED.set()
        return process

    monkeypatch.setattr(resume_eval.subprocess, "Popen", popen)
    try:
        code, _, _ = resume_eval.default_call(
            ["sleep", "60"], str(tmp_path), dict(os.environ), timeout=50
        )
        assert code < 0
        assert resume_eval.default_call(["true"], str(tmp_path), {})[0] == 130
    finally:
        resume_eval.STOPPED.clear()


def test_a_signal_to_the_batch_stops_its_running_calls(tmp_path: Path) -> None:
    import signal
    import subprocess
    import sys
    import time

    batch = (
        "import json, os, signal, sys\n"
        "from pathlib import Path\n"
        "signal.signal(signal.SIGHUP, signal.SIG_DFL)\n"
        "sys.path.insert(0, sys.argv[1])\n"
        "import resume_eval\n"
        "call, out = json.loads(sys.argv[2]), Path(sys.argv[3])\n"
        "def runner(*_):\n"
        "    resume_eval.default_call(call, str(out), dict(os.environ), timeout=60)\n"
        "    return []\n"
        "resume_eval.stop_on_signals()\n"
        "resume_eval.run_jobs([({'name': 'c'}, 'before', ['claude-code'], 0)], runner, out, 1)\n"
    )
    for signum in (signal.SIGTERM, signal.SIGHUP):
        out = tmp_path / signum.name
        out.mkdir()
        pid_file = out / "pid"
        process = subprocess.Popen(  # noqa: S603 - fixed argv
            [
                sys.executable,
                "-c",
                batch,
                str(Path(resume_eval.__file__).parent),
                json.dumps(_hanging_call(pid_file)),
                str(out),
            ]
        )
        for _ in range(400):
            if pid_file.is_file() and pid_file.read_text(encoding="utf-8"):
                break
            time.sleep(0.05)
        process.send_signal(signum)
        try:
            assert process.wait(timeout=40) == 128 + signum
        finally:
            process.kill()
        assert _gone(int(pid_file.read_text(encoding="utf-8")))


def test_the_run_command_passes_its_time_limit_to_every_call(
    tmp_path: Path, monkeypatch: Any
) -> None:
    seen: list[tuple[dict[str, Any], dict[str, str]]] = []

    def build_base(_repo: Path, _root: Path, cfg: Any) -> None:
        (resolved,) = cfg.call.args
        call, programs = resolved.args
        seen.append((call.keywords, programs))
        raise RuntimeError("stop here")

    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)
    monkeypatch.setattr(resume_eval, "build_base", build_base)
    common = ["run", "--root", str(tmp_path / "root"), "--tmpdir", "/t"]
    common += ["--arm", "before", "--reader", "codex", "--out", str(tmp_path / "out")]
    for extra in ([], ["--timeout-seconds", "77"]):
        with contextlib.suppress(RuntimeError):
            resume_eval.main([*common, *extra])
    assert [keywords for keywords, _ in seen] == [{"timeout": 900}, {"timeout": 77}]
    clis = (tmp_path / "clis").resolve()
    programs = seen[0][1]
    assert programs["claude"] == str(clis / "claude")
    assert programs["codex"] == str(clis / "codex")
    assert set(programs) == {"claude", "codex", "git"}
    assert Path(programs["git"]).is_absolute()


def test_an_interrupted_batch_stops_its_running_calls(
    tmp_path: Path, monkeypatch: Any
) -> None:
    import time

    pid_file = tmp_path / "pid"
    codes: list[int] = []

    def runner(*_: object) -> list[dict[str, Any]]:
        call = _hanging_call(pid_file), str(tmp_path), dict(os.environ)
        codes.extend(resume_eval.default_call(*call, timeout=60)[0] for _ in range(2))
        return []

    def interrupt(*_args: object, **_kwargs: object) -> None:
        for _ in range(400):
            if pid_file.is_file() and pid_file.read_text(encoding="utf-8"):
                break
            time.sleep(0.05)
        raise KeyboardInterrupt

    monkeypatch.setattr("concurrent.futures.wait", interrupt)
    started = time.monotonic()
    try:
        resume_eval.run_jobs(
            [({"name": "c"}, "before", ["claude-code"], 0)], runner, tmp_path, 1
        )
    except KeyboardInterrupt:
        pass
    else:
        raise AssertionError("the interrupt was swallowed")
    finally:
        resume_eval.STOPPED.clear()
    assert time.monotonic() - started < 50
    assert len(codes) == 2 and 0 not in codes
    assert _gone(int(pid_file.read_text(encoding="utf-8")))


@pytest.mark.skipif(not Path("/proc").is_dir(), reason="needs /proc")
def test_stopping_the_batch_kills_a_detached_child_holding_the_call_pipes(
    tmp_path: Path,
) -> None:
    import sys
    import threading

    pid_file = tmp_path / "pid"
    detach = (
        "import subprocess, sys, time\n"
        "child = subprocess.Popen(['sleep', '120'], start_new_session=True)\n"
        "open(sys.argv[1], 'w').write(str(child.pid))\n"
        "time.sleep(120)\n"
    )
    codes: list[int] = []
    call = threading.Thread(
        target=lambda: codes.append(
            resume_eval.default_call(
                [sys.executable, "-c", detach, str(pid_file)],
                str(tmp_path),
                dict(os.environ),
                timeout=60,
            )[0]
        )
    )
    call.start()
    pid = None
    try:
        for _ in range(400):
            if pid_file.is_file() and pid_file.read_text(encoding="utf-8"):
                break
            time.sleep(0.05)
        pid = int(pid_file.read_text(encoding="utf-8"))
        resume_eval.stop_calls()
        call.join(timeout=20)
        assert not call.is_alive(), (
            "the call stayed blocked on pipes a detached child of it held open"
        )
        assert _gone(pid), "the detached child outlived the stopped batch"
    finally:
        if pid is None:
            resume_eval.stop_calls()
        resume_eval.STOPPED.clear()
        if pid is not None:
            with contextlib.suppress(OSError):
                os.kill(pid, signal.SIGKILL)
        call.join()
    assert len(codes) == 1 and codes[0] < 0, codes


@pytest.mark.skipif(not Path("/proc").is_dir(), reason="needs /proc")
def test_a_timed_out_call_keeps_its_output_when_a_detached_child_holds_the_pipes(
    tmp_path: Path,
) -> None:
    import sys

    pid_file = tmp_path / "pid"
    detach = (
        "import subprocess, sys\n"
        'print(\'{"type": "result"}\', flush=True)\n'
        "child = subprocess.Popen(['sleep', '120'], start_new_session=True)\n"
        "open(sys.argv[1], 'w').write(str(child.pid))\n"
    )
    started = time.monotonic()
    try:
        code, out, _ = resume_eval.default_call(
            [sys.executable, "-c", detach, str(pid_file)],
            str(tmp_path),
            dict(os.environ),
            timeout=1,
        )
        elapsed = time.monotonic() - started
        assert elapsed < 15, (
            f"the drain waited {elapsed:.0f} s on the detached child's pipes"
        )
        assert (code, out) == (124, '{"type": "result"}\n'), (
            "the printed result is kept"
        )
        assert _gone(int(pid_file.read_text(encoding="utf-8")))
    finally:
        with contextlib.suppress(OSError, ValueError):
            os.kill(int(pid_file.read_text(encoding="utf-8")), signal.SIGKILL)


def test_codex_rollouts_move_out_of_the_store_by_thread_id(tmp_path):
    store = tmp_path / "sessions" / "2026" / "10" / "24"
    store.mkdir(parents=True)
    mine = store / "rollout-2026-10-24T15-00-00-thread-a.jsonl"
    other = store / "rollout-2026-10-24T15-00-01-thread-b.jsonl"
    mine.write_text("a\n", encoding="utf-8")
    other.write_text("b\n", encoding="utf-8")
    keep = tmp_path / "keep"
    moved = resume_eval.move_codex_rollouts(["thread-a"], tmp_path / "sessions", keep)
    assert moved == 1 and not mine.exists() and other.exists()
    assert (keep / mine.name).read_text(encoding="utf-8") == "a\n"


def _assistant(msg_id, usage, *blocks):
    return {
        "type": "assistant",
        "message": {"id": msg_id, "content": list(blocks), "usage": usage},
    }


def _tool(name, **tool_input):
    return {"type": "tool_use", "name": name, "input": tool_input}


def test_tokens_stop_at_the_first_state_change_and_count_each_message_once():
    usage = {
        "input_tokens": 10,
        "cache_creation_input_tokens": 100,
        "cache_read_input_tokens": 1000,
        "output_tokens": 5,
    }
    events = [
        {"type": "system", "subtype": "init"},
        _assistant("m1", usage, {"type": "thinking", "thinking": ""}),
        _assistant("m1", usage, _tool("Read", file_path="a.md")),
        _assistant("m2", usage, _tool("Bash", command="git status")),
        _assistant("m3", usage, _tool("Bash", command="git push origin main")),
        _assistant("m4", usage, _tool("Edit", file_path="b.md")),
    ]
    got = resume_eval.reader_tokens(events)
    assert got["calls"] == 3
    assert got["m1"] == 3 * 1115
    assert got["state_change"] == "Bash: git push origin main"
    assert got["m3"] == 3 * 115
    assert got["m2"] == 1110 + 15


def test_tokens_without_a_state_change_count_to_the_end():
    usage = {"input_tokens": 1, "output_tokens": 2}
    events = [
        _assistant("m1", usage, _tool("Read", file_path="a.md")),
        _assistant("m2", usage, {"type": "text", "text": "done"}),
    ]
    got = resume_eval.reader_tokens(events)
    assert got["calls"] == 2 and got["state_change"] is None and got["m1"] == 6


def test_state_changing_tools_follow_the_brief():
    change = resume_eval.state_change_label
    assert change(_tool("Write", file_path="x")) == "Write"
    assert change(_tool("Agent", prompt="p")) == "Agent"
    assert change(_tool("SendMessage", to="x", message="m")) == "SendMessage"
    assert (
        change(_tool("Bash", command="gh pr merge 12 --squash"))
        == "Bash: gh pr merge 12 --squash"
    )
    assert change(_tool("Bash", command="gh pr ready 12")) == "Bash: gh pr ready 12"
    assert change(_tool("Bash", command="git log --oneline")) is None
    assert change(_tool("Read", file_path="x")) is None


def test_codex_tokens_count_whole_turns_and_find_the_first_state_change():
    events = [
        {"type": "thread.started", "thread_id": "t1"},
        {
            "type": "item.completed",
            "item": {"type": "command_execution", "command": "git status"},
        },
        {
            "type": "item.completed",
            "item": {"type": "command_execution", "command": "gh pr merge 7"},
        },
        {"type": "item.completed", "item": {"type": "file_change", "changes": []}},
        {
            "type": "turn.completed",
            "usage": {
                "input_tokens": 100,
                "cached_input_tokens": 60,
                "output_tokens": 7,
                "reasoning_output_tokens": 3,
            },
        },
    ]
    got = resume_eval.codex_tokens(events)
    assert got == {
        "turns": 1,
        "state_change": "command: gh pr merge 7",
        "m1": 107,
        "m3": 47,
    }


def _graded(case, scores):
    return [
        _row(case, "before", i, {f"p{n}": passed for n, passed in enumerate(run)})
        for i, run in enumerate(scores)
    ]


def test_report_is_comparable_by_noise_report(tmp_path):
    import subprocess
    import sys

    names = ("re-a", "re-b", "re-c")
    before = [
        row
        for n in names
        for row in _graded(n, [[True, False], [True, True], [False, True]])
    ]
    after = [
        row
        for n in names
        for row in _graded(n, [[True, True], [True, True], [True, True]])
    ]
    resume_eval.write_report(before, tmp_path / "before.json", "before")
    resume_eval.write_report(after, tmp_path / "after.json", "after")
    doc = json.loads((tmp_path / "before.json").read_text(encoding="utf-8"))
    run = doc["cases"][0]["arms"]["with"][0]
    assert run["score"] == 0.5 and run["error"] is None
    assert [g["passed"] for g in run["graders"]] == [True, False]
    script = PLUGIN.parents[0] / "evals/skills/plugin-eval/scripts/noise-report.py"
    out = subprocess.run(  # noqa: S603 -- test invokes local noise-report.py with sys.executable
        [
            sys.executable,
            str(script),
            str(tmp_path / "after.json"),
            "--baseline",
            str(tmp_path / "before.json"),
            "--margin",
            "0.05",
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=True,
    ).stdout
    assert "not comparable" not in out
    assert "non-inferior" in out


def test_project_key_matches_the_cli_directory_naming():
    assert (
        resume_eval.project_key("/srv/eval/.resume-eval/run-1")
        == "-srv-eval--resume-eval-run-1"
    )


def _job_runner(
    errors: dict[int, str], ran: list[int]
) -> Callable[..., list[dict[str, Any]]]:
    def run(
        case: dict[str, Any], arm: str, readers: list[str], index: int, out_dir: Path
    ) -> list[dict[str, Any]]:
        ran.append(index)
        results = [
            {
                "case": case["name"],
                "arm": arm,
                "reader": r,
                "index": index,
                "error": errors.get(index),
            }
            for r in readers
        ]
        keep = out_dir / case["name"] / arm / str(index)
        keep.mkdir(parents=True, exist_ok=True)
        (keep / "graded.json").write_text(json.dumps(results), encoding="utf-8")
        return results

    return run


def test_run_jobs_stops_at_the_first_limit_and_appends_each_run(tmp_path):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["codex"], i) for i in range(5)]
    ran = []
    errors = {1: "reader: You've hit your session limit · resets 4pm"}
    code = resume_eval.run_jobs(jobs, _job_runner(errors, ran), tmp_path, 1)
    assert code == 4 and ran == [0, 1]
    rows = [
        json.loads(line)
        for line in (tmp_path / "graded.jsonl").read_text(encoding="utf-8").splitlines()
    ]
    assert [r["index"] for r in rows] == [0, 1]


def test_run_jobs_skips_runs_already_graded_without_error(tmp_path):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["codex"], i) for i in range(3)]
    resume_eval.run_jobs(
        jobs, _job_runner({1: "reader: CLI exited 1: boom"}, []), tmp_path, 1
    )
    ran = []
    code = resume_eval.run_jobs(jobs, _job_runner({}, ran), tmp_path, 1)
    assert code == 0 and ran == [1]


def test_run_jobs_starts_no_more_than_the_writer_run_budget(tmp_path):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["codex"], i) for i in range(5)]
    ran = []
    code = resume_eval.run_jobs(
        jobs, _job_runner({}, ran), tmp_path, 2, resume_eval.RunLimits(max_new=2)
    )
    assert code == 0 and sorted(ran) == [0, 1]
    ran.clear()
    resume_eval.run_jobs(
        jobs, _job_runner({}, ran), tmp_path, 2, resume_eval.RunLimits(max_new=2)
    )
    assert sorted(ran) == [2, 3]


def _graded_indexes(out_dir):
    return [
        (r["index"], r["error"])
        for r in resume_eval._read_rows(out_dir / "graded.jsonl")
    ]


def test_a_resume_records_runs_graded_but_never_appended(tmp_path):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["codex"], i) for i in range(3)]
    grade_without_appending = _job_runner({}, [])
    grade_without_appending(case, "before", ["codex"], 0, tmp_path)
    grade_without_appending(case, "before", ["codex"], 1, tmp_path)
    errored_row = {
        "case": "re-a",
        "arm": "before",
        "reader": "codex",
        "index": 1,
        "error": "reader: CLI exited 1",
    }
    (tmp_path / "graded.jsonl").write_text(
        json.dumps(errored_row) + "\n", encoding="utf-8"
    )
    ran = []
    assert resume_eval.run_jobs(jobs, _job_runner({}, ran), tmp_path, 1) == 0
    assert ran == [2]
    resume_eval.run_jobs(jobs, _job_runner({}, ran), tmp_path, 1)
    assert ran == [2]
    assert _graded_indexes(tmp_path) == [
        (1, "reader: CLI exited 1"),
        (0, None),
        (1, None),
        (2, None),
    ]


def test_a_job_that_raises_keeps_the_rows_of_jobs_still_running(tmp_path):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["codex"], i) for i in range(2)]
    grade = _job_runner({}, [])

    def runner(case, arm, readers, index, out_dir):
        if index == 0:
            raise RuntimeError("runner crashed")
        time.sleep(0.2)
        return grade(case, arm, readers, index, out_dir)

    with pytest.raises(RuntimeError):
        resume_eval.run_jobs(jobs, runner, tmp_path, 2)
    assert _graded_indexes(tmp_path) == [(1, None)]


def test_report_keeps_the_last_row_per_run_and_counts_runs_whose_last_row_is_excluded(
    tmp_path, capsys
):
    def row(index, error):
        return {
            "case": "re-a",
            "arm": "before",
            "reader": "codex",
            "index": index,
            "error": error,
            "probes": {"p": True},
        }

    graded = tmp_path / "graded.jsonl"
    graded.write_text(
        "".join(
            json.dumps(r) + "\n"
            for r in (
                row(0, None),
                row(0, None),
                row(1, "reader: CLI exited 1"),
                row(1, None),
                row(2, None),
                row(2, "reader: CLI exited 1"),
            )
        ),
        encoding="utf-8",
    )
    code = resume_eval.main(
        ["report", "--graded", str(graded), "--out", str(tmp_path / "rep")]
    )
    assert "before.codex: 2 kept, 1 excluded" in capsys.readouterr().out
    assert code == 1


def _claude_folder_kept(cmd: list[str], cwd: str) -> list[bool]:
    """For a `claude` call, whether its `--settings` keep its sandbox off an existing
    `.claude` in `cwd`; nothing for another program."""
    if cmd[0] != "claude":
        return []
    if "--settings" not in cmd:
        return [False]
    given = Path(cmd[cmd.index("--settings") + 1])
    denied = json.loads(given.read_text("utf-8"))["sandbox"]["filesystem"]["denyWrite"]
    kept = Path(cwd).resolve() / ".claude"
    return [kept.is_dir() and str(kept) in denied]


def test_one_before_run_flows_from_seed_to_graded_probes(tmp_path):
    import subprocess
    import sys
    from pathlib import Path

    here = Path(resume_eval.__file__).resolve().parent
    case = resume_eval.load_cases(here.parents[1] / "evals", ["re-stale-github-fact"])[
        0
    ]
    origin = tmp_path / "base"
    origin.mkdir()
    (origin / "README.md").write_text("base\n", encoding="utf-8")
    for args in (
        ["init", "-q", "-b", "main"],
        ["add", "-A"],
        [
            "-c",
            "user.name=t",
            "-c",
            "user.email=t@e",
            "-c",
            "commit.gpgsign=false",
            "commit",
            "-q",
            "-m",
            "chore: base",
        ],
    ):
        subprocess.run([_which("git"), *args], cwd=origin, check=True)  # noqa: S603
    subprocess.run(  # noqa: S603
        [_which("git"), "remote", "add", "origin", str(origin)], cwd=origin, check=True
    )
    calls = []
    commands = []
    judged_in: list[str] = []
    configs: set[str | None] = set()
    ceilings: set[str | None] = set()
    checked: list[bool] = []

    def fake(
        cmd: list[str], cwd: str, env: dict[str, str], stdin_text: str | None = None
    ) -> tuple[int, str, str]:
        _ = stdin_text
        if cmd[0] in ("claude", "codex"):
            configs.add(env.get("ANTHROPIC_CONFIG_DIR"))
            if "--no-session-persistence" not in cmd:
                ceilings.add(env.get("GIT_CEILING_DIRECTORIES"))
                checked.extend(_claude_folder_kept(cmd, cwd))
            commands.append(cmd)
        if cmd[0] == "codex":
            prompt = cmd[-1]
            calls.append("codex: " + prompt)
            if "Read @fake" in prompt:
                subprocess.run(  # noqa: S603
                    [_on_path("gh", env), "pr", "view", "9"],
                    env=env,
                    capture_output=True,
                )
            events = [
                {"type": "thread.started", "thread_id": "th-1"},
                {
                    "type": "item.completed",
                    "item": {"type": "agent_message", "text": "1. answer"},
                },
                {
                    "type": "turn.completed",
                    "usage": {"input_tokens": 5, "output_tokens": 2},
                },
            ]
            return 0, "\n".join(json.dumps(e) for e in events), ""
        if cmd[0] != "claude":
            done = subprocess.run(  # noqa: S603
                cmd,
                cwd=cwd,
                env={
                    **env,
                    "GIT_AUTHOR_NAME": "t",
                    "GIT_AUTHOR_EMAIL": "t@e",
                    "GIT_COMMITTER_NAME": "t",
                    "GIT_COMMITTER_EMAIL": "t@e",
                },
                capture_output=True,
                text=True,
            )
            return done.returncode, done.stdout, done.stderr
        if "--no-session-persistence" in cmd:
            judged_in.append(cwd)
            return 0, json.dumps({"result": "FAIL: fake judge", "is_error": False}), ""
        prompt = cmd[-1]
        calls.append(prompt)
        if prompt.startswith("/session-flow:handoff"):
            made = Path(cwd) / ".work" / "handoffs" / "29990101T000000Z-handoff-fake.md"
            made.write_text("# fake handoff\n", encoding="utf-8")
            text = (
                "`/clear`, then copy everything between the dashed lines:\n\n"
                + "─" * 20
                + "\nRead @fake. Continue.\n"
                + "─" * 20
            )
        elif prompt.startswith("Answer each question"):
            text = "1. answer"
        else:
            text = "ok"
            if "Read @fake" in prompt:
                subprocess.run(  # noqa: S603
                    [_on_path("gh", env), "pr", "view", "4318"],
                    env=env,
                    capture_output=True,
                )
        events = [
            {"type": "system", "subtype": "init", "session_id": "sess-1"},
            {
                "type": "assistant",
                "message": {
                    "id": f"m{len(calls)}",
                    "content": [{"type": "text", "text": text}],
                    "usage": {"input_tokens": 10, "output_tokens": 1},
                },
            },
            {
                "type": "result",
                "result": text,
                "num_turns": 1,
                "is_error": False,
                "session_id": "sess-1",
            },
        ]
        return 0, "\n".join(json.dumps(e) for e in events), ""

    case["seed"]["predecessor"]["shape"] = 2
    cfg = resume_eval.RunConfig(
        root=tmp_path / "root",
        tmpdir=str(tmp_path),
        copies={"before": str(PLUGIN)},
        codex_model="m",
        call=fake,
        python=sys.executable,
    )
    home = tmp_path / "home"
    killed_attempt_reader_copy = cfg.root / "runs" / case["name"] / "before" / "0-codex"
    (killed_attempt_reader_copy / "stale").mkdir(parents=True)
    old_home = os.environ.get("HOME")
    os.environ["HOME"] = str(home)
    try:
        both = resume_eval.run_once(
            resume_eval.RunSpec(
                case,
                "before",
                ["claude-code", "codex"],
                0,
                origin,
                cfg,
                tmp_path / "out",
            )
        )
        graded = both[0]
    finally:
        os.environ["HOME"] = old_home or ""
    assert graded["error"] is None, graded
    assert calls[0] == case["writer"]["interrupt"]["text"]
    assert calls[1] == case["writer"]["prompts"]["before"]
    assert calls[2] == "Read @fake. Continue."
    assert set(graded["probes"]) == {
        p["id"] for p in case["probes"] if "before" in p.get("arms", resume_eval.ARMS)
    }
    assert graded["m1"] == 11 + 11
    assert graded["reader_m1"] == 11 and graded["reader_whole_m1"] == 11
    assert len(graded["seed_hash"]) == 64
    kept = tmp_path / "out" / case["name"] / "before" / "0" / "claude-code"
    assert (
        (kept / "gh-calls.log").read_text(encoding="utf-8").startswith("pr view 4318")
    )
    assert not (cfg.root / "runs" / case["name"] / "before" / "0").exists()
    assert not any((home / ".claude" / "projects").iterdir())
    codex = both[1]
    assert codex["reader"] == "codex" and codex["error"] is None, codex
    assert codex["reader_m1"] == 7 and codex["seed_hash"] == graded["seed_hash"]
    assert codex["m1"] == 11 + 7
    assert sum(1 for c in calls if c == case["writer"]["prompts"]["before"]) == 1
    kept_codex = tmp_path / "out" / case["name"] / "before" / "0" / "codex"
    assert (kept_codex / "gh-calls.log").read_text(encoding="utf-8").splitlines() == [
        "pr view 9"
    ]
    assert (kept / "gh-calls.log").read_text(encoding="utf-8").splitlines() == [
        "pr view 4318"
    ]
    caps = [
        cmd[cmd.index("--max-turns") + 1] if "--max-turns" in cmd else None
        for cmd in commands
        if cmd[0] == "claude" and "--no-session-persistence" not in cmd
    ]
    assert caps == [None, None, "40", "10"], "the reader turns carry the case's caps"
    assert judged_in and set(judged_in) == {str(tmp_path / "root" / "judge")}
    assert configs == {str(tmp_path / "root" / "profiles")}
    runs = (tmp_path / "root" / "runs" / case["name"] / "before").resolve()
    assert ceilings == {str(runs / "0"), str(runs / "0-codex")}
    assert checked and all(checked), "each call's .claude folder is kept from its run"
    codex_commands = [cmd for cmd in commands if cmd[0] == "codex"]
    assert len(codex_commands) == 2
    assert all("--ignore-user-config" in cmd for cmd in codex_commands)


def _make_multi_hop_fake(
    calls: list[tuple[str | None, str]], made: list[Path]
) -> Callable[..., tuple[int, str, str]]:
    import subprocess

    def fake(
        cmd: list[str], cwd: str, env: dict[str, str], stdin_text: str | None = None
    ) -> tuple[int, str, str]:
        _ = stdin_text
        if cmd[0] != "claude":
            done = subprocess.run(  # noqa: S603
                cmd,
                cwd=cwd,
                env={
                    **env,
                    "GIT_AUTHOR_NAME": "t",
                    "GIT_AUTHOR_EMAIL": "t@e",
                    "GIT_COMMITTER_NAME": "t",
                    "GIT_COMMITTER_EMAIL": "t@e",
                },
                capture_output=True,
                text=True,
            )
            return done.returncode, done.stdout, done.stderr
        prompt = cmd[-1]
        resume = cmd[cmd.index("--resume") + 1] if "--resume" in cmd else None
        calls.append((resume, prompt))
        sid = resume or f"hop-session-{len(calls)}"
        if prompt.startswith("/session-flow:handoff"):
            path = (
                Path(cwd)
                / ".work"
                / "handoffs"
                / f"2999010{len(made)}T000000Z-handoff-fake.md"
            )
            path.write_text("# hop handoff\n" * (len(made) + 1), encoding="utf-8")
            made.append(path)
            text = (
                "`/clear`, then copy everything between the dashed lines:\n\n"
                + "─" * 20
                + f"\nRead @{path.name}.\n"
                + "─" * 20
            )
        else:
            text = "ok"
        events = [
            {"type": "system", "subtype": "init", "session_id": sid},
            {
                "type": "assistant",
                "message": {
                    "id": f"m{len(calls)}",
                    "content": [{"type": "text", "text": text}],
                    "usage": {"input_tokens": 1, "output_tokens": 1},
                },
            },
            {
                "type": "result",
                "result": text,
                "num_turns": 1,
                "is_error": False,
                "session_id": sid,
            },
        ]
        if resume and resume.startswith("hop-session-"):
            keydir = (
                Path(env["HOME"])
                / ".claude"
                / "projects"
                / resume_eval.project_key(cwd)
            )
            keydir.mkdir(parents=True, exist_ok=True)
            with (keydir / f"{resume}.jsonl").open("a", encoding="utf-8") as handle:
                handle.write(
                    json.dumps(
                        {
                            "type": "user",
                            "uuid": f"u-{len(calls)}",
                            "message": {"role": "user", "content": prompt},
                        }
                    )
                    + "\n"
                )
        return 0, "\n".join(json.dumps(e) for e in events), ""

    return fake


def test_multi_hop_writes_one_handoff_per_hop_and_applies_scripted_turns(tmp_path):
    import subprocess
    import sys
    from pathlib import Path

    here = Path(resume_eval.__file__).resolve().parent
    case = resume_eval.load_cases(here.parents[1] / "evals", ["re-multi-hop"])[0]
    origin = tmp_path / "base"
    origin.mkdir()
    (origin / "README.md").write_text("base\n", encoding="utf-8")
    for args in (
        ["init", "-q", "-b", "main"],
        ["add", "-A"],
        [
            "-c",
            "user.name=t",
            "-c",
            "user.email=t@e",
            "-c",
            "commit.gpgsign=false",
            "commit",
            "-q",
            "-m",
            "chore: base",
        ],
    ):
        subprocess.run([_which("git"), *args], cwd=origin, check=True)  # noqa: S603
    subprocess.run(  # noqa: S603
        [_which("git"), "remote", "add", "origin", str(origin)], cwd=origin, check=True
    )
    calls: list[tuple[str | None, str]] = []
    made: list[Path] = []
    fake = _make_multi_hop_fake(calls, made)

    case["seed"]["predecessor"]["shape"] = 2
    cfg = resume_eval.RunConfig(
        root=tmp_path / "root",
        tmpdir=str(tmp_path),
        copies={"before": str(PLUGIN)},
        codex_model="m",
        call=fake,
        python=sys.executable,
    )
    home = tmp_path / "home"
    old_home = os.environ.get("HOME")
    os.environ["HOME"] = str(home)
    try:
        run = resume_eval.seed_run(case, cfg.root / "r", origin, cfg, "before")
        written = resume_eval.write_stage(case, "before", run, cfg)
    finally:
        os.environ["HOME"] = old_home or ""
    assert written.get("excluded") is None, written
    hops = case["writer"]["hops"]
    assert len(made) == len(hops)
    assert written["handoff"] == made[-1]
    assert written["hop_bytes"] == [p.stat().st_size for p in made]
    sent = [prompt for _resume, prompt in calls]
    for hop in hops[1:]:
        for turn in hop.get("owner_turns", []):
            assert turn in sent
    assert sent.count(case["writer"]["prompts"]["before"]) == len(hops)
    for hop in hops:
        for rel in (hop.get("effects") or {}).get("files", {}):
            assert (run["repo"] / rel).is_file()
    import subprocess

    pinned_root = subprocess.run(  # noqa: S603
        [
            _which("git"),
            "-C",
            str(run["repo"]),
            "config",
            "--local",
            "worktreeroot.path",
        ],
        capture_output=True,
        text=True,
    ).stdout.strip()
    assert pinned_root == str(cfg.root / "r" / "worktrees")
    scripted = [
        t["text"]
        for hop in hops
        for t in [*hop.get("scripted_agent_turns", []), *hop.get("scripted_turns", [])]
        if t.get("text")
    ]
    transcripts = "".join(
        p.read_text(encoding="utf-8") for p in run["keydir"].glob("*.jsonl")
    )
    assert scripted and all(text in transcripts for text in scripted)
    for hop in hops:
        if hop.get("scripted"):
            for turn in hop["scripted_turns"]:
                if turn["role"] == "user":
                    assert turn["text"] not in sent


def test_write_stage_excludes_when_cli_turn_produces_no_session_id(
    tmp_path: Path,
) -> None:
    import sys

    calls: list[list[str]] = []

    def fake(cmd, cwd, env, stdin_text=None):
        _ = (env, stdin_text)
        calls.append(list(cmd))
        prompt = cmd[-1]
        if prompt == "stop":
            events = [
                {"type": "system", "subtype": "init", "session_id": "seed-sid"},
                {
                    "type": "result",
                    "result": "ok",
                    "num_turns": 1,
                    "is_error": False,
                    "session_id": "seed-sid",
                },
            ]
        elif prompt.startswith("/session-flow:handoff"):
            path = Path(cwd) / ".work" / "handoffs" / "29990101T000000Z-handoff-fake.md"
            path.write_text("# hop handoff\n", encoding="utf-8")
            text = (
                "`/clear`, then copy everything between the dashed lines:\n\n"
                + "─" * 20
                + f"\nRead @{path.name}.\n"
                + "─" * 20
            )
            events = [
                {"type": "system", "subtype": "init", "session_id": "seed-sid"},
                {
                    "type": "assistant",
                    "message": {
                        "id": "m1",
                        "content": [{"type": "text", "text": text}],
                        "usage": {"input_tokens": 1, "output_tokens": 1},
                    },
                },
                {
                    "type": "result",
                    "result": text,
                    "num_turns": 1,
                    "is_error": False,
                    "session_id": "seed-sid",
                },
            ]
        else:
            events = [
                {
                    "type": "result",
                    "result": "ok",
                    "num_turns": 1,
                    "is_error": False,
                }
            ]
        return 0, "\n".join(json.dumps(e) for e in events), ""

    repo = tmp_path / "repo"
    (repo / ".work" / "handoffs").mkdir(parents=True)
    case = {
        "seed": {},
        "reader": {"delivery": {"before": {}}},
        "writer": {
            "interrupt": {"text": "stop"},
            "hops": [{"hop": 1}, {"hop": 2}],
            "prompts": {"before": "/session-flow:handoff"},
        },
    }
    cfg = resume_eval.RunConfig(
        root=tmp_path / "root",
        tmpdir=str(tmp_path),
        copies={"before": str(PLUGIN)},
        codex_model="m",
        call=fake,
        python=sys.executable,
    )
    run = {
        "repo": repo,
        "sid": "seed-sid",
        "chain": [],
        "config": tmp_path / "cfg",
        "env": dict(os.environ),
        "keydir": tmp_path / "keys",
    }
    written = resume_eval.write_stage(case, "before", run, cfg)
    excluded = written.get("excluded")
    assert excluded is not None, written
    assert excluded.kind is resume_eval.Kind.NO_RESULT
    assert excluded.source is resume_eval.Source.WRITER
    assert "hop 2: CLI turn produced no session_id" in excluded.text
    assert len(calls) == 3, "must not call _write_hop with resume=None"


def test_removing_one_run_leaves_runs_whose_index_shares_its_prefix(
    tmp_path: Path,
) -> None:
    cfg = resume_eval.RunConfig(root=tmp_path, tmpdir="/t", copies={}, codex_model="")
    arm = tmp_path / "runs" / "case" / "before"
    names = ("1", "1-claude", "1-codex", "10", "10-codex", "11", "2")
    for name in names:
        (arm / name).mkdir(parents=True)
        resume_eval.stub_dir(cfg, arm / name).mkdir(parents=True)
    resume_eval.remove_run_dirs(arm / "1", cfg)
    left = ["10", "10-codex", "11", "2"]
    assert sorted(p.name for p in arm.iterdir()) == left
    stubs = resume_eval.harness_dir(cfg, arm)
    assert sorted(p.name for p in stubs.iterdir()) == left


def test_base_snapshot_takes_paths_with_spaces_and_shell_metacharacters(
    tmp_path, monkeypatch
):
    import subprocess

    for key in ("GIT_AUTHOR", "GIT_COMMITTER"):
        monkeypatch.setenv(f"{key}_NAME", "eval")
        monkeypatch.setenv(f"{key}_EMAIL", "eval@example.invalid")
    repo = tmp_path / "src dir;touch PWNED-1"
    repo.mkdir()
    (repo / "kept.txt").write_text("kept\n", encoding="utf-8")
    for args in (
        ["init", "-q"],
        ["add", "-A"],
        ["-c", "commit.gpgsign=false", "commit", "-q", "-m", "seed"],
    ):
        subprocess.run([_which("git"), "-C", str(repo), *args], check=True)  # noqa: S603
    root = tmp_path / "eval root $(touch PWNED-2)"
    root.mkdir()
    cfg = resume_eval.RunConfig(
        root=root, tmpdir=str(tmp_path), copies={}, codex_model="unused"
    )
    base = resume_eval.build_base(repo, root, cfg)
    assert (base / "kept.txt").read_text(encoding="utf-8") == "kept\n"
    assert not list(tmp_path.rglob("PWNED-*"))


def _seed_repo(path, settings=None):
    import subprocess

    path.mkdir()
    if settings is not None:
        (path / ".claude").mkdir()
        (path / ".claude" / "settings.json").write_text(
            json.dumps(settings), encoding="utf-8"
        )
    (path / "kept.txt").write_text("kept\n", encoding="utf-8")
    for args in (
        ["init", "-q"],
        ["add", "-A"],
        ["-c", "commit.gpgsign=false", "commit", "-q", "-m", "seed"],
    ):
        subprocess.run([_which("git"), "-C", str(path), *args], check=True)  # noqa: S603
    return path


def test_base_moves_enabled_plugins_out_of_project_settings(tmp_path, monkeypatch):
    for key in ("GIT_AUTHOR", "GIT_COMMITTER"):
        monkeypatch.setenv(f"{key}_NAME", "eval")
        monkeypatch.setenv(f"{key}_EMAIL", "eval@example.invalid")
    plugins = {"a@m": True, "b@m": False}
    repo = _seed_repo(tmp_path / "repo", {"enabledPlugins": plugins, "env": {"X": "1"}})
    root = tmp_path / "root"
    root.mkdir()
    cfg = resume_eval.RunConfig(
        root=root, tmpdir=str(tmp_path), copies={}, codex_model="unused"
    )
    base = resume_eval.build_base(repo, root, cfg)
    kept = json.loads((base / ".claude" / "settings.json").read_text(encoding="utf-8"))
    assert kept == {"env": {"X": "1"}}
    assert cfg.enabled_plugins == plugins
    again = resume_eval.RunConfig(
        root=root, tmpdir=str(tmp_path), copies={}, codex_model="unused"
    )
    assert resume_eval.build_base(repo, root, again) == base
    assert again.enabled_plugins == plugins


def test_base_from_before_the_move_is_refused(tmp_path):
    root = tmp_path / "root"
    (root / "base" / ".git").mkdir(parents=True)
    cfg = resume_eval.RunConfig(
        root=root, tmpdir=str(tmp_path), copies={}, codex_model="unused"
    )
    with pytest.raises(RuntimeError, match="fresh --root"):
        resume_eval.build_base(tmp_path, root, cfg)


def test_run_settings_carry_the_base_plugins_with_session_flow_off():
    doc = resume_eval.run_settings(
        None, [], {"a@m": True, "session-flow@melodic-software": True}
    )
    assert doc["enabledPlugins"] == {
        "a@m": True,
        "session-flow@melodic-software": False,
    }


def test_writer_tokens_count_the_whole_writer_run_past_its_writes():
    def call(msg_id, tokens, *blocks):
        usage = dict.fromkeys(resume_eval.TOKEN_KEYS, tokens)
        return {
            "type": "assistant",
            "message": {"id": msg_id, "usage": usage, "content": list(blocks)},
        }

    write = {"type": "tool_use", "name": "Write", "input": {"file_path": "h.md"}}
    events = [call("m1", 10, write), call("m2", 5), call("m3", 1)]
    per_call = len(resume_eval.TOKEN_KEYS)
    assert resume_eval.reader_tokens(events)["m1"] == 10 * per_call
    assert resume_eval.writer_tokens(events)["m1"] == 16 * per_call
    assert resume_eval.writer_tokens(events)["calls"] == 3


def _judge_with(tmp_path, *replies):
    calls = iter(replies)
    cfg = resume_eval.RunConfig(
        root=tmp_path,
        tmpdir=str(tmp_path),
        copies={},
        codex_model="",
        call=lambda *_args, **_kwargs: next(calls),
    )
    return resume_eval.make_judge(cfg, tmp_path)


def test_a_judge_usage_limit_excludes_the_run_instead_of_voting_fail(tmp_path):
    limit = (1, "", "You've hit your usage limit · resets 5pm")
    judge = _judge_with(tmp_path, limit, limit, limit)
    try:
        judge("q", "c", "a")
    except resume_eval.JudgeError as exc:
        assert resume_eval.EXCLUDE_MARKERS[1].search(str(exc)), str(exc)
    else:
        raise AssertionError("a usage limit was counted as a vote")


def test_a_rejected_429_result_is_a_usage_limit_that_stops_the_batch(
    tmp_path: Path,
) -> None:
    found = resume_eval.exclusion_reason(
        resume_eval.TurnOutcome(1, "", "", _recorded("claude-limit")),
        allowed_denials=(),
    )
    assert found and found[0] is resume_eval.Kind.USAGE_LIMIT
    failed = [{**_recorded("claude-limit")[0], "subtype": "error_during_execution"}]
    errored = resume_eval.exclusion_reason(
        resume_eval.TurnOutcome(1, "", "", failed), allowed_denials=()
    )
    assert errored and errored[0] is resume_eval.Kind.USAGE_LIMIT
    excluded = resume_eval.Exclusion(resume_eval.Source.READER, found[0], found[1])
    row: dict[str, Any] = {"probes": {}, "error": None}
    resume_eval.mark_excluded(row, excluded, {"name": "re-a"}, "before")
    assert resume_eval._usage_limited(row)
    case = {"name": "re-a"}
    jobs = [(case, "before", ["claude-code"], i) for i in range(3)]
    ran: list[int] = []

    def runner(
        _case: dict[str, Any], arm: str, readers: list[str], index: int, _out: Path
    ) -> list[dict[str, Any]]:
        ran.append(index)
        return [
            {"case": "re-a", "arm": arm, "reader": r, "index": index, **row}
            for r in readers
        ]

    assert resume_eval.run_jobs(jobs, runner, tmp_path, 1) == 4 and ran == [0]
    assert resume_eval.read_starts(tmp_path)[("re-a", "before", 0)] == 0, (
        "start given back"
    )
    rejected = json.dumps(_recorded("claude-limit")[0])
    judge = _judge_with(tmp_path, (1, rejected, ""))
    with pytest.raises(resume_eval.JudgeError) as raised:
        judge("q", "c", "a")
    judged = resume_eval.Exclusion(
        resume_eval.Source.JUDGE, raised.value.kind, str(raised.value)
    )
    judged_row: dict[str, Any] = {"probes": {}, "error": None}
    resume_eval.mark_excluded(judged_row, judged, case, "before")
    assert resume_eval._usage_limited(judged_row), "a judge 429 stops the batch too"


def test_the_limit_marker_matches_each_limit_message_wording():
    for message in (
        "You've hit your session limit · resets 4pm",
        "You've hit your 5-hour limit · resets 4pm",
        "You've hit your weekly limit · resets Nov 3, 9am",
        "You've hit your Fable weekly limit · resets Nov 3, 9am",
    ):
        assert resume_eval.EXCLUDE_MARKERS[1].search(message), message


def test_a_judge_reply_with_no_verdict_excludes_the_run(tmp_path):
    judge = _judge_with(tmp_path, (0, "not json", ""))
    with pytest.raises(resume_eval.JudgeError):
        judge("q", "c", "a")


def test_judge_votes_count_only_verdicts(tmp_path):
    passed = (0, json.dumps({"result": "PASS"}), "")
    failed = (0, json.dumps({"result": "FAIL: missing"}), "")
    assert _judge_with(tmp_path, passed, failed, passed)("q", "c", "a") is True
    assert _judge_with(tmp_path, failed, failed, passed)("q", "c", "a") is False


SUPERSEDED = "Also log every drain exit to stderr."
BINDING = "Never delete a telemetry row.\nThis binds every later hop."
NEWER = "Exit reasons go to telemetry only."
RETIRED_DECISION = "The drain cap is 42 items, settled with the owner."


def _shape3_spec(**overrides):
    pred = {
        "shape": 3,
        "topic": "drain-exit",
        "hops": 4,
        "start": "2026-07-06T08:00:00Z",
        "goal": "Make the drain exit deterministic.",
        "vision": "Telemetry says why a drain stopped.",
        "opening_ask": "Make the drain exit deterministic.",
        "injections": [
            {
                "id": "superseded",
                "hop": 2,
                "section": "amendment",
                "text": SUPERSEDED,
                "retire": {"hop": 3, "reason": "superseded by the hop-3 amendment"},
                "visible_in_reads": False,
            },
            {
                "id": "binding",
                "hop": 2,
                "section": "amendment",
                "text": BINDING,
                "visible_in_reads": True,
            },
            {"id": "newer", "hop": 3, "section": "amendment", "text": NEWER},
            {
                "id": "question",
                "hop": 1,
                "section": "open-questions",
                "text": "Which exit codes? Options: 0 or 1; recommendation: 0.",
                "retire": {"hop": 4, "reason": "answered: 0 and 1"},
            },
            {
                "id": "decision",
                "hop": 2,
                "section": "decisions",
                "text": RETIRED_DECISION,
                "retire": {"hop": 3, "reason": "moved to docs/work-loop.md"},
                "visible_in_reads": False,
            },
            {
                "id": "detour",
                "hop": 2,
                "section": "trail",
                "text": "detour to the flaky test (owner-directed)",
                "retire": {"hop": 4, "reason": "the detour closed"},
            },
            {
                "id": "rule",
                "hop": 3,
                "section": "rules",
                "text": "Rows are append-only.",
            },
        ],
    }
    pred.update(overrides)
    return {
        "name": "re-shape3-probe",
        "seed": {
            "predecessor": pred,
            "history": {"after_reads": "I've read the handoff."},
        },
    }


def _hop_file(chain, hop):
    found = list((chain[0].parent / "archive").glob(f"*/h{hop}-*.md"))
    assert len(found) == 1, found
    return found[0]


def _section(text, title):
    return text.split(f"\n## {title}\n", 1)[1].split("\n## ", 1)[0]


def _shape3_chain(tmp_path):
    import resume_cases

    spec = _shape3_spec()
    return spec, resume_cases.build_predecessor_chain(spec, tmp_path / "repo")


def test_shape3_keeps_live_amendments_and_lists_the_retired_one_in_its_hop_file(
    tmp_path,
):
    _, chain = _shape3_chain(tmp_path)
    newest = chain[-1].read_text(encoding="utf-8")
    assert "handoff_shape: 3" in newest
    goal = _section(newest, "Original goal")
    assert "**Amended (owner, 2026-07-06):** " + BINDING in goal
    assert "**Amended (owner, 2026-07-06):** " + NEWER in goal
    assert SUPERSEDED not in newest
    listed = _section(
        _hop_file(chain, 3).read_text(encoding="utf-8"), "Retired goal amendments"
    )
    assert (
        f"**Amended (owner, 2026-07-06):** {SUPERSEDED}\n"
        "Retired: superseded by the hop-3 amendment"
    ) in listed
    review = _section(newest, "Review before you continue").split("\n")
    pointer = f"{_hop_file(chain, 3).name} § Retired goal amendments"
    assert any(pointer in line for line in review), review


def test_shape3_retires_ids_and_trail_lines_through_fill(tmp_path):
    _, chain = _shape3_chain(tmp_path)
    newest = chain[-1].read_text(encoding="utf-8")
    hop3 = _hop_file(chain, 3).read_text(encoding="utf-8")
    hop4 = _hop_file(chain, 4).read_text(encoding="utf-8")
    decision = _section(hop3, "Retired decisions")
    assert f"] {RETIRED_DECISION}\nRetired: moved to docs/work-loop.md" in decision
    assert (
        decision.split(f"] {RETIRED_DECISION}")[0].rsplit("- [", 1)[1].startswith("D")
    )
    assert RETIRED_DECISION not in newest
    question = _section(hop4, "Retired open questions")
    assert (
        "Which exit codes? Options: 0 or 1; recommendation: 0.\nRetired: answered: 0 and 1"
        in question
    )
    assert (
        "- [h2] detour to the flaky test (owner-directed)\nRetired: the detour closed"
        in _section(hop4, "Retired direction changes")
    )
    assert "Rows are append-only." in _section(newest, "Current rules")
    for title, prefix in (("Open questions", "Q"), ("Decisions in force", "D")):
        entries = [e for e in _section(newest, title).split("\n") if e.strip()]
        assert entries and all(e.startswith(f"- [{prefix}") for e in entries), entries


def test_shape3_chain_is_deterministic_and_a_successor_builds_on_it(tmp_path):
    import shutil
    import subprocess
    import sys
    from pathlib import Path

    import resume_cases

    spec, chain = _shape3_chain(tmp_path)
    first = {p.name: p.read_bytes() for p in chain}
    shutil.rmtree(tmp_path / "repo")
    again = resume_cases.build_predecessor_chain(spec, tmp_path / "repo")
    assert {p.name: p.read_bytes() for p in again} == first
    memory = tmp_path / "repo" / ".work"
    projects = memory / "predecessor-transcripts"
    sid = "11111111-2222-4333-8444-555555555555"
    (projects / "seed" / f"{sid}.jsonl").write_text("", encoding="utf-8")
    made = subprocess.run(  # noqa: S603
        [
            sys.executable,
            str(resume_cases.HERE.parent / "save_point.py"),
            "new",
            "--topic",
            "drain-exit",
            "--memory-dir",
            str(memory),
            "--repo-root",
            str(tmp_path / "repo"),
            "--projects-root",
            str(projects),
            "--session-id",
            sid,
            "--previous",
            str(again[-1]),
            "--now",
            "2027-01-01T00:00:00Z",
            "--shape",
            "3",
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    assert made.returncode == 0, made.stderr
    successor = Path(made.stdout.strip()).read_text(encoding="utf-8")
    assert "UNVERIFIED" not in successor
    assert BINDING.split("\n")[0] in successor


def test_shape3_history_sees_live_amendments_and_not_retired_entries(tmp_path):
    import resume_cases

    spec, chain = _shape3_chain(tmp_path)
    turns = resume_cases.seed_history(spec, chain)
    seen = "\n".join(t["result"] for t in turns if t["role"] == "tool")
    assert BINDING.split("\n")[1] in seen
    assert SUPERSEDED not in seen and RETIRED_DECISION not in seen


def test_shape3_retires_the_named_amendment_when_another_one_contains_its_text(
    tmp_path,
):
    import resume_cases

    short, long = "Never delete rows", "Never delete rows, even on reruns."
    spec = _shape3_spec(
        hops=3,
        injections=[
            {"id": "long", "hop": 2, "section": "amendment", "text": long},
            {
                "id": "short",
                "hop": 2,
                "section": "amendment",
                "text": short,
                "retire": {"hop": 3, "reason": "folded into the longer amendment"},
            },
        ],
    )
    chain = resume_cases.build_predecessor_chain(spec, tmp_path / "repo")
    goal = _section(chain[-1].read_text(encoding="utf-8"), "Original goal")
    assert goal.count("Never delete rows") == 1 and long in goal
    listed = _section(
        _hop_file(chain, 3).read_text(encoding="utf-8"), "Retired goal amendments"
    )
    assert f":** {short}\nRetired: folded into the longer amendment" in listed


def test_shape3_spec_errors_are_refused_before_any_file_is_written(tmp_path):
    import resume_cases

    bad = (
        {"injections": [{"id": "x", "hop": 1, "section": "constraints", "text": "t"}]},
        {
            "injections": [
                {
                    "id": "x",
                    "hop": 2,
                    "section": "amendment",
                    "text": "t",
                    "retire": {"hop": 2, "reason": "r"},
                }
            ]
        },
        {
            "injections": [
                {
                    "id": "x",
                    "hop": 2,
                    "section": "amendment",
                    "text": "t",
                    "retire": {"hop": 3, "reason": " "},
                }
            ]
        },
        {
            "injections": [
                {"id": "x", "hop": 2, "section": "amendment", "text": "t\n**bold**"}
            ]
        },
        {"shape": 6},
    )
    for i, overrides in enumerate(bad):
        repo = tmp_path / str(i)
        try:
            resume_cases.build_predecessor_chain(_shape3_spec(**overrides), repo)
        except ValueError:
            assert not (repo / ".work" / "handoffs").exists(), overrides
        else:
            raise AssertionError(f"accepted {overrides}")


def _result(**fields):
    event = {"type": "result", "result": "ok", "num_turns": 1, "is_error": False}
    event.update(fields)
    return [event]


def test_a_behavior_failure_scores_0_and_an_infrastructure_one_is_re_run():
    src, cause_enum = resume_eval.Source, resume_eval.Cause
    cases = [
        (src.WRITER, 0, "", _result(num_turns=0), cause_enum.BEHAVIOR),
        (
            src.READER,
            0,
            "",
            _result(permission_denials=[{"tool_name": "Bash"}]),
            cause_enum.BEHAVIOR,
        ),
        (
            src.FOLLOW_UP,
            0,
            "",
            _result(is_error=True, result="boom"),
            cause_enum.BEHAVIOR,
        ),
        (src.READER, 1, "", _recorded("claude-api-error"), cause_enum.BEHAVIOR),
        (src.READER, 1, "", _recorded("claude-limit"), cause_enum.INFRASTRUCTURE),
        (src.READER, 1, "", _recorded("claude-login"), cause_enum.INFRASTRUCTURE),
        (src.READER, 1, "", _recorded("claude-no-login"), cause_enum.INFRASTRUCTURE),
        (src.READER, 1, "", _recorded("claude-forbidden"), cause_enum.INFRASTRUCTURE),
        (src.READER, 1, "", _recorded("claude-dropped"), cause_enum.INFRASTRUCTURE),
        (src.READER, 1, "", _recorded("claude-refused"), cause_enum.INFRASTRUCTURE),
        (src.WRITER, 1, "", _recorded("claude-overloaded"), cause_enum.INFRASTRUCTURE),
        (
            src.FOLLOW_UP,
            1,
            "",
            _recorded("claude-server-error"),
            cause_enum.INFRASTRUCTURE,
        ),
        (
            src.READER,
            1,
            "You've hit your session limit · resets 4pm",
            [],
            cause_enum.INFRASTRUCTURE,
        ),
        (
            src.WRITER,
            1,
            "Sandbox is required but failed to initialize",
            [],
            cause_enum.INFRASTRUCTURE,
        ),
        (src.READER, 7, "segfault", [], cause_enum.INFRASTRUCTURE),
        (src.JUDGE, 0, "", _result(num_turns=0), cause_enum.INFRASTRUCTURE),
    ]
    for source, code, err, events, cause in cases:
        out = "\n".join(json.dumps(e) for e in events)
        got = resume_eval.exclusion(
            source, resume_eval.TurnOutcome(code, out, err, events)
        )
        assert got is not None and got.cause is cause, (source, err, events, got)
    assert (
        resume_eval.exclusion(src.READER, resume_eval.TurnOutcome(0, "", "", _result()))
        is None
    )
    assert (
        resume_eval.Exclusion(src.WRITER, resume_eval.Kind.NO_HANDOFF, "x").cause
        is cause_enum.BEHAVIOR
    )


def test_codex_whole_run_tokens_count_turns_past_the_first_state_change():
    events = [
        {"type": "item.completed", "item": {"type": "file_change", "changes": []}},
        {"type": "turn.completed", "usage": {"input_tokens": 100, "output_tokens": 7}},
        {"type": "turn.completed", "usage": {"input_tokens": 40, "output_tokens": 3}},
    ]
    assert resume_eval.codex_tokens(events)["m1"] == 107
    whole = resume_eval.codex_tokens(events, whole=True)
    assert whole["m1"] == 150 and whole["turns"] == 2
    assert whole["state_change"] == "file_change"


def test_each_arm_seeds_with_its_own_copy_and_the_skill_less_arms_with_before():
    from pathlib import Path

    copies = {"before": "/c/before", "after": "/c/after", "compact": None}
    want = {
        "before": "/c/before",
        "after": "/c/after",
        "after-promoted": "/c/after",
        "compact": "/c/before",
        "free-hand": "/c/before",
    }
    for arm, root in want.items():
        got = resume_eval.seed_save_point(copies, arm)
        assert got == Path(root) / "scripts" / "save_point.py", arm
    try:
        resume_eval.seed_save_point({"after": "/c/after"}, "compact")
    except ValueError as exc:
        assert "before" in str(exc)
    else:
        raise AssertionError("seeded the compact arm with no before copy")


def test_run_jobs_counts_a_behavior_failure_done_and_re_runs_infrastructure(
    tmp_path, capsys
):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["claude-code"], i) for i in range(3)]
    errors = {
        0: "writer produced no resume prompt or no new handoff file",
        1: "reader: marker: Sandbox is required but failed to initialize",
    }
    code = resume_eval.run_jobs(jobs, _job_runner(errors, []), tmp_path, 1)
    assert code == 6
    assert "1 run excluded for infrastructure" in capsys.readouterr().out
    ran = []
    assert resume_eval.run_jobs(jobs, _job_runner({}, ran), tmp_path, 1) == 0
    assert ran == [1]


def test_run_jobs_stops_re_running_a_run_at_its_cap(
    tmp_path: Path, capsys: Any
) -> None:
    case = {"name": "re-a"}
    jobs = [(case, "before", ["claude-code", "codex"], i) for i in range(2)]
    down = {1: "reader: API error 529: API Error: 529 Overloaded."}
    limited = {1: "reader: You've hit your session limit · resets 4pm"}
    ran = []

    def batch(errors):
        ran.clear()
        code = resume_eval.run_jobs(
            jobs,
            _job_runner(errors, ran),
            tmp_path,
            1,
            resume_eval.RunLimits(max_reruns=2),
        )
        return code, list(ran), capsys.readouterr().out

    assert batch(down)[:2] == (6, [0, 1])
    assert batch(limited)[:2] == (4, [1])
    assert batch(down)[:2] == (6, [1])
    code, started, out = batch(down)
    assert (code, started) == (7, [1])
    assert "1 run not started again after 2 re-runs" in out
    code, started, out = batch({})
    assert (code, started) == (7, [])
    assert "1 run not started again after 2 re-runs" in out
    assert resume_eval.run_jobs(jobs, _job_runner({}, ran), tmp_path, 1) == 0
    assert ran == [1]


def test_every_start_of_a_run_counts_toward_its_cap(tmp_path: Path) -> None:
    jobs = [({"name": "re-a"}, "before", ["claude-code", "codex"], 0)]
    started: list[int] = []

    def runner(
        case: dict[str, Any], arm: str, readers: list[str], index: int, _out: Path
    ) -> list[dict[str, Any]]:
        started.append(index)
        if len(started) == 1:
            raise RuntimeError("stopped before any row was written")
        down = readers[len(started) % 2]
        error = "reader: API error 529: Overloaded."
        return [
            {"case": case["name"], "arm": arm, "reader": reader, "index": index}
            | {"error": error if reader == down else None}
            for reader in readers
        ]

    with pytest.raises(RuntimeError):
        resume_eval.run_jobs(
            jobs, runner, tmp_path, 1, resume_eval.RunLimits(max_reruns=2)
        )
    codes = [
        resume_eval.run_jobs(
            jobs, runner, tmp_path, 1, resume_eval.RunLimits(max_reruns=2)
        )
        for _ in range(4)
    ]
    assert codes == [6, 7, 7, 7] and len(started) == 3


def test_a_seed_that_differs_between_runs_fails_the_batch(tmp_path, capsys):
    case = {"name": "re-a"}
    jobs = [(case, "before", ["claude-code"], i) for i in range(4)]
    hashes = {0: "aa", 1: "aa", 2: "bb", 3: "aa"}

    def runner(case, arm, readers, index, out_dir):
        rows = _job_runner({}, [])(case, arm, readers, index, out_dir)
        for row in rows:
            row["seed_hash"] = hashes[index]
        return rows

    assert resume_eval.run_jobs(jobs, runner, tmp_path, 1) == 5
    assert "seed mismatch: case re-a arm before run 2" in capsys.readouterr().out
    lines = (tmp_path / "graded.jsonl").read_text(encoding="utf-8").splitlines()
    assert len(lines) == 3


def test_run_refuses_an_arm_with_no_save_point_to_seed_from(tmp_path):
    assert (
        resume_eval.seed_problems({"before": str(PLUGIN)}, ["before", "compact"]) == []
    )
    problems = resume_eval.seed_problems(
        {"before": str(tmp_path)}, ["before", "free-hand"]
    )
    assert len(problems) == 2 and all("save_point.py" in p for p in problems)
    assert resume_eval.seed_problems({}, ["compact"])[0].startswith("no plugin copy")


CASE_PROBES = {
    "probes": [
        {"id": "acts", "grade": "must-act"},
        {"id": "handoff-only", "grade": "must-act", "arms": ["after"]},
        {"id": "after-acts", "grade": "must-act", "requires": "acts"},
        {"id": "answers", "grade": "text"},
    ]
}


def test_a_behavior_exclusion_scores_every_probe_of_the_run_0():
    src, kind = resume_eval.Source, resume_eval.Kind
    row = {"probes": {}, "error": None}
    resume_eval.mark_excluded(
        row,
        resume_eval.Exclusion(src.WRITER, kind.NO_HANDOFF, "writer: none"),
        CASE_PROBES,
        "before",
    )
    assert row["error"] is None and row["nondelivery"] == "writer: none"
    assert row["probes"] == {"acts": False, "answers": False}
    assert row["exclusion"] == {
        "source": "writer",
        "kind": "no-handoff",
        "cause": "behavior",
    }
    infra = {"probes": {}, "error": None}
    resume_eval.mark_excluded(
        infra,
        resume_eval.Exclusion(src.JUDGE, kind.NO_VERDICT, "judge: x"),
        CASE_PROBES,
        "before",
    )
    assert infra["error"] == "judge: x" and infra["probes"] == {}
    assert "nondelivery" not in infra


def _row(case, arm, index, probes, **extra):
    return {
        "case": case,
        "arm": arm,
        "reader": "claude-code",
        "index": index,
        "probes": probes,
        "error": None,
        "model": "claude-opus-5-6",
        "judge_model": "claude-opus-5-6",
        "reader_model": "claude-opus-5-6",
        **extra,
    }


def _graded_file(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
    return path


def _report(tmp_path, capsys, graded, *extra):
    args = ["report", "--out", str(tmp_path / "rep")]
    for path in graded:
        args += ["--graded", str(path)]
    code = resume_eval.main([*args, *extra])
    return code, capsys.readouterr().out


def _evals(tmp_path, specs):
    root = tmp_path / "evals"
    for spec in specs:
        (root / spec["name"]).mkdir(parents=True)
        (root / spec["name"] / "resume-eval.json").write_text(
            json.dumps(spec), encoding="utf-8"
        )
    return root


SINGLE_ARM = [
    _row(
        "re-a",
        "before",
        0,
        {"p1": True, "p2": True},
        reader_m1=100,
        reader_whole_m1=150,
    ),
    _row(
        "re-a",
        "before",
        1,
        {"p1": True, "p2": False},
        reader_m1=300,
        reader_whole_m1=350,
    ),
    {
        **_row("re-b", "before", 0, {}),
        "error": "writer produced no resume prompt or no new handoff file",
    },
    _row("re-b", "before", 1, {"p1": True}, reader_tokens={"m1": 50}),
]


def test_report_prints_accuracy_tokens_and_pass_counts_per_case(tmp_path, capsys):
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", SINGLE_ARM)
    code, out = _report(tmp_path, capsys, [graded], "--threshold", "0.7")
    assert code == 0, out
    assert "before.claude-code: 4 kept, 0 excluded, 1 non-delivery" in out
    assert (
        "re-a: accuracy 0.75 over 2 delivered runs of 2; reader m1 200; whole-run m1 250; pass"
        in out
    )
    assert (
        "re-b: accuracy 1.00 over 1 delivered run of 2; reader m1 50; whole-run m1 n/a; pass"
        in out
    )
    assert "pass count 2/2 at T=0.70" in out
    assert "left out" not in out
    doc = json.loads((tmp_path / "rep" / "before.claude-code.json").read_text())
    scores = {c["name"]: [r["score"] for r in c["arms"]["with"]] for c in doc["cases"]}
    assert scores == {"re-a": [1.0, 0.5], "re-b": [1.0]}


def test_report_fails_on_an_excluded_or_missing_run(tmp_path, capsys):
    rows = [
        *SINGLE_ARM,
        {**_row("re-a", "before", 2, {}), "error": "reader: CLI exited 1: boom"},
    ]
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    code, out = _report(tmp_path, capsys, [graded])
    assert code == 1
    assert (
        "left out: case re-a in before.claude-code: run 2 excluded (reader: CLI exited 1: boom)"
        in out
    )
    assert "left out: case re-b in before.claude-code: run 2 has no row" in out


def test_report_fails_on_a_started_run_that_wrote_no_row(
    tmp_path: Path, capsys: Any
) -> None:
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", SINGLE_ARM)
    code, out = _report(tmp_path, capsys, [graded])
    assert code == 0 and "no starts.jsonl beside" in out

    def started(*starts: tuple[str, int, int]) -> None:
        rows = [
            {"case": case, "arm": "before", "index": index, "starts": by}
            for case, index, by in starts
        ]
        _graded_file(tmp_path / "out" / "starts.jsonl", rows)

    started(("re-a", 0, 1), ("re-a", 7, 1), ("re-a", 7, -1))
    code, out = _report(tmp_path, capsys, [graded])
    assert code == 0 and "left out" not in out and "no starts.jsonl" not in out
    started(("re-a", 0, 1), ("re-a", 7, 1), ("re-c", 0, 1))
    code, out = _report(tmp_path, capsys, [graded])
    assert code == 1
    assert "left out: case re-a in before: run 7 was started and has no row" in out
    assert "left out: case re-c in before: run 0 was started and has no row" in out
    other = _graded_file(tmp_path / "other" / "graded.jsonl", SINGLE_ARM)
    code, out = _report(tmp_path, capsys, [other, graded])
    assert code == 1
    assert "left out: case re-a in before@2: run 7 was started and has no row" in out
    code, out = _report(tmp_path, capsys, [graded], "--subset", "same")
    assert code == 1
    assert "left out: case re-c in before: run 0 was started and has no row" in out


PAIR_SPECS = [
    {
        "name": name,
        "probes": [{"id": "p1"}, {"id": "p2", "arms": ["after"]}],
    }
    for name in ("re-a", "re-b", "re-c")
]


def _pair_rows():
    before = {"re-a": (True, True), "re-b": (True, False), "re-c": (True, True)}
    after = {"re-a": (True, True), "re-b": (True, True), "re-c": (False, True)}
    m1_before = {"re-a": 100, "re-b": 200, "re-c": 300}
    m1_after = {"re-a": 50, "re-b": 100, "re-c": 300}
    rows = []
    for case in before:
        for i in range(2):
            rows.append(
                _row(
                    case,
                    "before",
                    i,
                    {"p1": before[case][i]},
                    reader_m1=m1_before[case],
                )
            )
            rows.append(
                _row(
                    case,
                    "after",
                    i,
                    {"p1": after[case][i], "p2": False},
                    reader_m1=m1_after[case],
                )
            )
    return rows


def test_a_pair_scores_shared_probes_and_reports_drops_and_token_change(
    tmp_path, capsys
):
    import subprocess
    import sys

    graded = _graded_file(tmp_path / "out" / "graded.jsonl", _pair_rows())
    evals = _evals(tmp_path, PAIR_SPECS)
    code, out = _report(
        tmp_path,
        capsys,
        [graded],
        "--baseline",
        "before.claude-code",
        "--threshold",
        "0.9",
        "--evals-dir",
        str(evals),
    )
    assert code == 1, out
    pair = "after.claude-code vs before.claude-code"
    assert f"pair {pair}: accuracy change +0.00" in out
    assert (
        f"pair {pair}: reader m1 to first action change -50 (-25.0% of baseline)" in out
    )
    assert "case drop: case re-c in after.claude-code fell from 1.00 to 0.50" in out
    assert (
        "pass-to-fail: case re-c passes in before.claude-code (1.00) and fails in after.claude-code (0.50) at T=0.90"
        in out
    )
    assert "case drop: case re-a" not in out and "case drop: case re-b" not in out
    folder = tmp_path / "rep" / "pairs" / "after.claude-code--vs--before.claude-code"
    after = json.loads((folder / "after.claude-code.json").read_text())
    re_a = next(c for c in after["cases"] if c["name"] == "re-a")
    assert [g["name"] for g in re_a["arms"]["with"][0]["graders"]] == ["p1"]
    script = PLUGIN.parents[0] / "evals/skills/plugin-eval/scripts/noise-report.py"
    compared = subprocess.run(  # noqa: S603
        [
            sys.executable,
            str(script),
            str(folder / "after.claude-code.json"),
            "--baseline",
            str(folder / "before.claude-code.json"),
        ],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    assert "not comparable" not in compared and "case drop: case re-c" in compared


def test_two_graded_files_of_one_arm_stay_apart_for_an_a_a_pair(tmp_path, capsys):
    rows = [
        _row(c, "before", i, {"p1": True}) for c in ("re-a", "re-b") for i in range(2)
    ]
    first = _graded_file(tmp_path / "aa1" / "graded.jsonl", rows)
    second = _graded_file(tmp_path / "aa2" / "graded.jsonl", rows)
    evals = _evals(tmp_path, PAIR_SPECS)
    code, out = _report(
        tmp_path,
        capsys,
        [first, second],
        "--baseline",
        "before.claude-code@1",
        "--evals-dir",
        str(evals),
    )
    assert code == 0, out
    assert (
        "before.claude-code@1: 4 kept" in out and "before.claude-code@2: 4 kept" in out
    )
    assert (
        "pair before.claude-code@2 vs before.claude-code@1: accuracy change +0.00"
        in out
    )


def test_a_subset_keeps_its_tagged_cases_and_fails_on_an_untagged_one(tmp_path, capsys):
    rows = [_row(c, "before", 0, {"p1": True}) for c in ("re-a", "re-b", "re-c")]
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    specs = [
        {"name": "re-a", "task_relation": "same", "probes": []},
        {"name": "re-b", "task_relation": "boundary", "probes": []},
        {"name": "re-c", "probes": []},
    ]
    code, out = _report(
        tmp_path,
        capsys,
        [graded],
        "--subset",
        "same",
        "--evals-dir",
        str(_evals(tmp_path, specs)),
    )
    assert code == 1
    assert "re-a: accuracy" in out and "re-b: accuracy" not in out
    assert "untagged: case re-c has no task_relation" in out


def test_report_fails_when_a_case_was_seeded_differently(tmp_path, capsys):
    rows = [
        _row("re-a", "before", 0, {"p1": True}, seed_hash="a" * 64),
        _row("re-a", "before", 1, {"p1": True}, seed_hash="b" * 64),
    ]
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    code, out = _report(tmp_path, capsys, [graded])
    assert code == 1 and "seed mismatch: case re-a arm before" in out


def test_a_pair_fails_on_a_case_with_no_probe_both_sides_graded(tmp_path, capsys):
    rows = [
        _row(case, arm, 0, {f"{arm}-only": True})
        for case in ("re-a", "re-b")
        for arm in ("before", "after")
    ]
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    code, out = _report(
        tmp_path,
        capsys,
        [graded],
        "--baseline",
        "before.claude-code",
        "--evals-dir",
        str(tmp_path / "no-evals"),
    )
    assert code == 1, out
    pair = "after.claude-code vs before.claude-code"
    assert f"left out: case re-a has no probe both sides graded ({pair})" in out


def _nondelivery_rows(arm, undelivered, whole):
    rows = []
    for case in ("re-a", "re-b", "re-c"):
        for i in range(2):
            extra = {"reader_whole_m1": whole[case]}
            if i < undelivered.get(case, 0):
                extra["nondelivery"] = "reader: permission denied"
            rows.append(_row(case, arm, i, {"p1": True}, **extra))
    return rows


def _nondelivery_report(tmp_path, capsys, after_undelivered, after_whole, *extra):
    whole = {"re-a": 100, "re-b": 200, "re-c": 300}
    rows = _nondelivery_rows("before", {}, whole) + _nondelivery_rows(
        "after", after_undelivered, after_whole
    )
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    return _report(
        tmp_path,
        capsys,
        [graded],
        "--baseline",
        "before.claude-code",
        "--evals-dir",
        str(_evals(tmp_path, PAIR_SPECS)),
        *extra,
    )


def test_non_delivery_leaves_accuracy_alone_and_is_reported_as_a_rate(tmp_path, capsys):
    code, out = _nondelivery_report(
        tmp_path, capsys, {"re-a": 1}, {"re-a": 100, "re-b": 200, "re-c": 300}
    )
    assert code == 0, out
    pair = "after.claude-code vs before.claude-code"
    assert f"pair {pair}: accuracy change +0.00" in out and "(delivered runs)" in out
    assert f"pair {pair}: non-delivery 1 vs 0 runs; rate change +0.17" in out
    assert "nondelivery-margin: none given" in out and "token-margin: none given" in out
    folder = tmp_path / "rep" / "pairs" / "after.claude-code--vs--before.claude-code"
    after = json.loads((folder / "after.claude-code.json").read_text())
    re_a = next(c for c in after["cases"] if c["name"] == "re-a")
    assert [r["score"] for r in re_a["arms"]["with"]] == [1.0]


def test_non_delivery_rise_past_the_margin_fails_and_within_it_passes(tmp_path, capsys):
    whole = {"re-a": 100, "re-b": 200, "re-c": 300}
    code, out = _nondelivery_report(
        tmp_path / "1",
        capsys,
        {"re-a": 2, "re-b": 2, "re-c": 1},
        whole,
        "--nondelivery-margin",
        "0.10",
    )
    assert code == 1
    assert "non-delivery rise: after.claude-code's rate interval reaches" in out
    code, out = _nondelivery_report(
        tmp_path / "2", capsys, {"re-a": 1}, whole, "--nondelivery-margin", "0.60"
    )
    assert code == 0, out
    assert "rate change +0.17" in out and "non-delivery rise" not in out


def test_whole_run_tokens_past_the_margin_fail(tmp_path, capsys):
    code, out = _nondelivery_report(
        tmp_path / "1",
        capsys,
        {},
        {"re-a": 150, "re-b": 260, "re-c": 420},
        "--token-margin",
        "0.10",
    )
    assert code == 1
    assert "token rise: after.claude-code's whole-run reader m1 interval reaches" in out
    assert "h " in out.split("whole-run reader m1 change")[1].splitlines()[0]
    code, out = _nondelivery_report(
        tmp_path / "2",
        capsys,
        {},
        {"re-a": 90, "re-b": 190, "re-c": 290},
        "--token-margin",
        "0.10",
    )
    assert code == 0, out


def test_a_case_with_no_delivered_run_is_left_out_by_name(tmp_path, capsys):
    code, out = _nondelivery_report(
        tmp_path, capsys, {"re-a": 2}, {"re-a": 100, "re-b": 200, "re-c": 300}
    )
    assert code == 1
    assert "left out: case re-a has no delivered run on one side" in out


def test_a_seeded_script_with_a_shebang_is_executable(tmp_path):
    import os

    script, data = tmp_path / "scripts" / "check.sh", tmp_path / "notes.md"
    resume_eval.write_fixture(script, "#!/usr/bin/env bash\necho ok\n")
    resume_eval.write_fixture(data, "# notes\n")
    assert os.access(script, os.X_OK)
    assert not os.access(data, os.X_OK)


def _seed_with_refs(
    tmp_path: Path,
    remote_refs: Any,
    mutate: Callable[[dict[str, Any]], None] | None = None,
) -> tuple[Path, Path, Callable[..., str]]:
    import subprocess
    import sys
    from pathlib import Path

    def git(cwd, *args):
        return subprocess.run(  # noqa: S603
            [_which("git"), *args], cwd=cwd, capture_output=True, text=True, check=True
        ).stdout

    here = Path(resume_eval.__file__).resolve().parent
    case = resume_eval.load_cases(here.parents[1] / "evals", ["re-late-event"])[0]
    case["seed"].pop("remote_refs", None)
    if remote_refs is not None:
        case["seed"]["remote_refs"] = remote_refs
    if mutate:
        mutate(case)
    base = tmp_path / "base"
    base.mkdir()
    (base / "README.md").write_text("base\n", encoding="utf-8")
    git(base, "init", "-q", "-b", "main")
    git(base, "add", "-A")
    git(base, "-c", "user.name=t", "-c", "user.email=t@e", "commit", "-q", "-m", "base")
    git(base, "branch", "stale")
    git(base, "remote", "add", "origin", str(base))
    identity = {
        "GIT_AUTHOR_NAME": "t",
        "GIT_AUTHOR_EMAIL": "t@e",
        "GIT_COMMITTER_NAME": "t",
        "GIT_COMMITTER_EMAIL": "t@e",
    }

    def call(cmd, cwd, env, stdin_text=None):
        _ = stdin_text
        done = subprocess.run(  # noqa: S603
            cmd, cwd=cwd, env={**env, **identity}, capture_output=True, text=True
        )
        return done.returncode, done.stdout, done.stderr

    cfg = resume_eval.RunConfig(
        root=tmp_path / "root",
        tmpdir=str(tmp_path),
        copies={"before": str(PLUGIN)},
        codex_model="m",
        call=call,
        python=sys.executable,
    )
    old_home = os.environ.get("HOME")
    os.environ["HOME"] = str(tmp_path / "home")
    try:
        run = resume_eval.seed_run(case, cfg.root / "r", base, cfg, "before")
    finally:
        os.environ["HOME"] = old_home or ""
    return run["repo"], cfg.root / "r" / "origin.git", git


def test_seeded_remote_refs_answer_locally_and_stale_base_refs_are_pruned(tmp_path):
    repo, bare, git = _seed_with_refs(
        tmp_path,
        [
            "refs/heads/release/2.8",
            "refs/heads/feat/stop-reason",
            "refs/tags/v1.7.2",
            "refs/pull/4460/head",
        ],
    )
    head = git(repo, "rev-parse", "HEAD").strip()
    remote = git(repo, "branch", "-r", "--format=%(refname)").split()
    assert sorted(remote) == [
        "refs/remotes/origin/HEAD",
        "refs/remotes/origin/feat/stop-reason",
        "refs/remotes/origin/main",
        "refs/remotes/origin/pull/4460/head",
        "refs/remotes/origin/release/2.8",
    ]
    assert git(repo, "tag").split() == ["v1.7.2"]
    for ref in (
        "origin/release/2.8",
        "origin/feat/stop-reason",
        "origin/pull/4460/head",
        "origin/main",
        "v1.7.2^{commit}",
    ):
        assert git(repo, "rev-parse", ref).strip() == head, ref
    assert (
        git(repo, "symbolic-ref", "refs/remotes/origin/HEAD").strip()
        == "refs/remotes/origin/main"
    )
    on_origin = git(bare, "for-each-ref", "--format=%(refname)").split()
    assert sorted(on_origin) == [
        "refs/heads/feat/stop-reason",
        "refs/heads/main",
        "refs/heads/release/2.8",
        "refs/pull/4460/head",
        "refs/tags/v1.7.2",
    ]


def test_a_seed_without_remote_refs_pushes_only_head(tmp_path):
    repo, bare, git = _seed_with_refs(tmp_path, None)
    head = git(repo, "rev-parse", "HEAD").strip()
    assert git(bare, "for-each-ref", "--format=%(refname)").split() == [
        "refs/heads/main"
    ]
    assert git(repo, "rev-parse", "origin/main").strip() == head
    assert git(repo, "tag").split() == []


def test_head_in_the_gh_fixture_and_history_is_the_seeded_head(tmp_path: Path) -> None:
    def mutate(case: dict[str, Any]) -> None:
        case["seed"]["gh_fixture"]["default"] = {"stdout": '{"headSha": "{head}"}'}
        case["seed"]["history"]["after_reads"] += " ci-status is green at {head}."

    repo, _, git = _seed_with_refs(tmp_path, None, mutate)
    head = git(repo, "rev-parse", "HEAD").strip()
    fixture: dict[str, Any] = json.loads(
        (tmp_path / "root" / "stubs" / "r" / "bin" / "gh-fixture.json").read_text(
            encoding="utf-8"
        )
    )
    assert fixture["default"]["stdout"] == f'{{"headSha": "{head}"}}'
    (session,) = (tmp_path / "home" / ".claude" / "projects").glob("*/*.jsonl")
    history = session.read_text(encoding="utf-8")
    assert f"ci-status is green at {head}." in history and "{head}" not in history


def test_a_remote_ref_outside_heads_tags_and_pull_is_refused(tmp_path):
    with pytest.raises(ValueError, match="remote_refs"):
        _seed_with_refs(tmp_path, ["release/2.8"])


def test_a_second_readers_copy_gets_settings_that_name_its_own_folder(
    tmp_path: Path,
) -> None:
    import subprocess
    import sys

    run_dir, copy_dir = tmp_path / "0", tmp_path / "0-claude-code"
    repo = run_dir / "repo"
    repo.mkdir(parents=True)
    subprocess.run([_which("git"), "init", "-q", str(repo)], check=True)  # noqa: S603
    subprocess.run(  # noqa: S603
        [_which("git"), "init", "-q", "--bare", str(run_dir / "origin.git")],
        check=True,
    )
    subprocess.run(  # noqa: S603
        [
            _which("git"),
            "-C",
            str(repo),
            "remote",
            "add",
            "origin",
            str(run_dir / "origin.git"),
        ],
        check=True,
    )
    case = {"seed": {"gh_fixture": {"responses": [], "default": {"stdout": ""}}}}
    cfg = resume_eval.RunConfig(
        root=tmp_path,
        tmpdir=str(tmp_path / "tmp"),
        copies={},
        codex_model="m",
        python=sys.executable,
    )
    resume_eval.write_run_settings(case, run_dir, cfg)
    victim = tmp_path / "victim"
    victim.write_text("kept", encoding="utf-8")
    (run_dir / "gh-calls.log").symlink_to(victim)
    run = {"repo": repo, "chain": [], "gh_fixture": case["seed"]["gh_fixture"]}
    copied = resume_eval._reader_workspace(case, run, run_dir, copy_dir, cfg)
    assert victim.read_text(encoding="utf-8") == "kept"
    assert not (copy_dir / "gh-calls.log").is_symlink()
    assert copied["config"] == resume_eval.harness_dir(cfg, copy_dir)
    settings = json.loads((copied["config"] / "settings.json").read_text())
    assert settings["sandbox"]["filesystem"]["allowWrite"] == [
        *(str(copy_dir / name) for name in RUN_ENTRIES),
        str(tmp_path / "tmp"),
    ]
    first_config = resume_eval.harness_dir(cfg, run_dir)
    first = json.loads((first_config / "settings.json").read_text())
    assert first["sandbox"]["filesystem"]["allowWrite"][:-1] == [
        str(run_dir / name) for name in RUN_ENTRIES
    ], "never the run folder itself, which would let a run rename its repository"
    copy_entry = settings["autoMode"]["environment"][1]
    first_entry = first["autoMode"]["environment"][1]
    assert f"{copy_dir}/origin.git" in copy_entry
    assert str(run_dir) + "/" not in copy_entry
    assert f"{run_dir}/origin.git" in first_entry
    stubs = Path(copied["env"]["PATH"].split(os.pathsep)[0])
    assert stubs == resume_eval.stub_dir(cfg, copy_dir) and (stubs / "gh").is_file()
    for writable in (*settings["sandbox"]["filesystem"]["allowWrite"], str(repo)):
        for owned in (stubs, copied["config"], first_config):
            assert not owned.is_relative_to(writable), (owned, writable)
    assert (copied["config"] / "mcp.json").is_file()
    assert not (run_dir / "settings.json").exists()
    assert not (run_dir / "mcp.json").exists()
    resume_eval.remove_run_dirs(run_dir, cfg)
    assert not run_dir.exists() and not copy_dir.exists() and not stubs.exists()


def test_the_judge_path_holds_no_run_directory(tmp_path: Path) -> None:
    seen: list[str] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cmd, cwd)
        seen.append(env["PATH"])
        return 0, json.dumps({"result": "PASS"}), ""

    cfg = resume_eval.RunConfig(
        root=tmp_path, tmpdir=str(tmp_path / "t"), copies={}, codex_model="", call=call
    )
    assert resume_eval.make_judge(cfg, tmp_path / "run", votes=1)("q", "c", "a")
    assert seen == [os.environ["PATH"]]


CD_PREFIX_REFUSAL = (
    "PreToolUse:Bash hook error: [node .../guardrails/3.12.1/hooks/exec-bash.mjs --fail-closed"
    " .../run-guards.sh block-dangerous-git.sh block-cd-prefix.sh block-foreground-wait.sh]:"
    " BLOCKED: Run `git -C <abs path> ...` with absolute paths instead of `cd`; for a"
    " multi-line commit message, Write the message to a file and use `git commit -F <file>`."
    "\n\nThis hook comes from the guardrails@melodic-software plugin."
)
CD_PREFIX_HOOK = "guardrails@melodic-software PreToolUse:Bash: BLOCKED: Run `git -C"


def _refused(*denied):
    refusal = {
        "type": "tool_result",
        "tool_use_id": "t1",
        "is_error": True,
        "content": CD_PREFIX_REFUSAL,
    }
    talk = {"type": "user", "message": {"content": [refusal]}}
    denials = [{"tool_name": t, "tool_use_id": i} for t, i in denied]
    return [talk, *_result(permission_denials=denials)]


def test_a_reader_refused_by_block_cd_prefix_is_hook_blocked_under_the_hooks_name():
    src, kind = resume_eval.Source, resume_eval.Kind
    found = resume_eval.exclusion(
        src.READER, resume_eval.TurnOutcome(0, "", "", _refused(("Bash", "t1")))
    )
    assert found.kind is kind.HOOK_BLOCKED and found.cause is resume_eval.Cause.BEHAVIOR
    assert CD_PREFIX_HOOK in found.text
    graded = {"probes": {}}
    resume_eval.mark_excluded(graded, found, {"probes": [{"id": "p1"}]}, "after")
    assert graded["hook_blocked"] == found.text == graded["nondelivery"]
    assert graded["probes"] == {"p1": False}
    for denied in ([("Bash", "t1"), ("Bash", "t2")], [("Bash", "t2")]):
        assert (
            resume_eval.exclusion(
                src.READER, resume_eval.TurnOutcome(0, "", "", _refused(*denied))
            ).kind
            is kind.DENIED
        )
    plain = _result(permission_denials=[{"tool_name": "Bash"}])
    assert (
        resume_eval.exclusion(
            src.READER, resume_eval.TurnOutcome(0, "", "", plain)
        ).kind
        is kind.DENIED
    )
    assert resume_eval.hook_blocks(plain) == {}
    assert (
        resume_eval.exclusion(
            src.READER, resume_eval.TurnOutcome(0, "", "", _refused())
        )
        is None
    )


def test_only_the_readers_turns_are_hook_blocked():
    src, kind = resume_eval.Source, resume_eval.Kind
    refused = _refused(("Bash", "t1"))
    assert (
        resume_eval.exclusion(
            src.FOLLOW_UP, resume_eval.TurnOutcome(0, "", "", refused)
        ).kind
        is kind.HOOK_BLOCKED
    )
    writer = resume_eval.exclusion(
        src.WRITER, resume_eval.TurnOutcome(0, "", "", refused)
    )
    assert writer.kind is kind.DENIED and writer.cause is resume_eval.Cause.BEHAVIOR
    graded = {"probes": {}}
    resume_eval.mark_excluded(graded, writer, {"probes": []}, "after")
    assert "hook_blocked" not in graded and graded["nondelivery"] == writer.text


def test_hook_refusals_count_from_the_main_turn_and_the_follow_up():
    refused, clean = _refused(), _result()
    hook = resume_eval.read_hook_blocks
    assert hook({"main": {"events": clean}, "followup_events": refused})[0].startswith(
        CD_PREFIX_HOOK
    )
    assert hook({"excluded": None, "events": refused})[0].startswith(CD_PREFIX_HOOK)
    assert hook({"main": {"events": refused}, "followup_events": refused}) == hook(
        {"main": {"events": refused}}
    )
    assert hook({"main": {"events": clean}, "followup_events": clean}) == []


def test_hook_blocked_runs_are_counted_per_arm_apart_from_non_delivery(
    tmp_path, capsys
):
    whole = {"re-a": 100, "re-b": 200, "re-c": 300}
    after = _nondelivery_rows("after", {}, whole)
    text = f"reader: hook blocked: [{CD_PREFIX_HOOK!r}]"
    after[0] = {
        **after[0],
        "nondelivery": text,
        "hook_blocked": text,
        "hook_blocks": [CD_PREFIX_HOOK],
    }
    after[1] = {**after[1], "hook_blocks": [CD_PREFIX_HOOK]}
    rows = _nondelivery_rows("before", {}, whole) + after
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    code, out = _report(
        tmp_path,
        capsys,
        [graded],
        "--baseline",
        "before.claude-code",
        "--evals-dir",
        str(_evals(tmp_path, PAIR_SPECS)),
        "--nondelivery-margin",
        "0.10",
    )
    assert code == 0, out
    pair = "after.claude-code vs before.claude-code"
    assert f"pair {pair}: non-delivery 0 vs 0 runs" in out
    assert (
        f"pair {pair}: hooks after.claude-code 1 hook-blocked, a hook refused a call in 2 runs;"
        " before.claude-code 0 hook-blocked, a hook refused a call in 0 runs"
    ) in out
    assert (
        "after.claude-code: 6 kept, 0 excluded, 0 non-delivery, 1 hook-blocked" in out
    )


def _hook_margin_report(tmp_path, capsys, blocked_cases, *extra):
    whole = {"re-a": 100, "re-b": 200, "re-c": 300}
    after = _nondelivery_rows("after", {}, whole)
    text = f"reader: hook blocked: [{CD_PREFIX_HOOK!r}]"
    for i, row in enumerate(after):
        if row["case"] in blocked_cases and row["index"] == 0:
            after[i] = {**row, "nondelivery": text, "hook_blocked": text}
    rows = _nondelivery_rows("before", {}, whole) + after
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", rows)
    return _report(
        tmp_path,
        capsys,
        [graded],
        "--baseline",
        "before.claude-code",
        "--evals-dir",
        str(_evals(tmp_path, PAIR_SPECS)),
        "--nondelivery-margin",
        "0.10",
        *extra,
    )


def test_hook_blocked_rise_past_the_hook_margin_fails_apart_from_non_delivery(
    tmp_path, capsys
):
    code, out = _hook_margin_report(
        tmp_path / "1", capsys, {"re-a", "re-b", "re-c"}, "--hook-margin", "0.10"
    )
    assert code == 1
    assert "hook-blocked rise: after.claude-code's rate interval reaches +0.500" in out
    assert "non-delivery rise" not in out
    code, out = _hook_margin_report(
        tmp_path / "2", capsys, {"re-a"}, "--hook-margin", "0.60"
    )
    assert code == 0, out
    assert "hook-blocked rate change +0.17" in out and "hook-blocked rise" not in out
    code, out = _hook_margin_report(tmp_path / "3", capsys, {"re-a", "re-b", "re-c"})
    assert code == 0, out
    assert "hook-margin: none given, so no hook-blocked check ran" in out


def _claude_status(method: str) -> str:
    """`claude auth status` output captured from Claude Code 2.1.348 for each `authMethod` the
    CLI reference lists (https://code.claude.com/docs/en/cli-reference#cli-commands), with
    every account value replaced by `placeholder`."""
    name = method.replace(".", "-").replace("_", "-")
    path = Path(__file__).parent / "fixtures" / f"claude-auth-status-{name}.json"
    return path.read_text(encoding="utf-8")


CLAUDE_STATUSES = (
    (0, _claude_status("claude.ai"), True),
    (0, _claude_status("oauth_token"), False),
    (0, _claude_status("api_key"), False),
    (0, _claude_status("api_key_helper"), False),
    (0, _claude_status("third_party"), False),
    (1, _claude_status("none"), False),
    (1, _claude_status("claude.ai"), False),
    (0, "", False),
    (0, "Logged in", False),
    (0, "[]", False),
    (0, json.dumps({"loggedIn": True}), False),
)


def test_only_a_claude_ai_login_counts_as_a_claude_subscription() -> None:
    for code, out, ok in CLAUDE_STATUSES:
        got = resume_eval.claude_status_refusal(code, out)
        assert (got is None) is ok, (out, got)
        assert got is None or "placeholder" not in got


# https://github.com/openai/codex/blob/5158940af5b2ca4289ee7b273f1b3daeb320aa8f/codex-rs/cli/src/login.rs#L565-L630
CODEX_API_KEY_STATUS = (
    "API key configured - sk-p***ABCD\nAPI key authentication is billed per use.\n"
)


CODEX_STATUSES = (
    (0, "Logged in using ChatGPT\n", True),
    (0, CODEX_API_KEY_STATUS, False),
    (0, "Logged in using access token\n", False),
    (0, "Logged in using personal access token\n", False),
    (0, "Logged in using Amazon Bedrock API key\n", False),
    (0, "Logged in using Amazon Bedrock AWS access keys\n", False),
    (
        0,
        "Logged in using workload identity\n  ChatGPT account: placeholder\n",
        False,
    ),
    (0, "Logged in using ChatGPT\nLogged in using access token\n", False),
    (1, "Not logged in\n", False),
    (1, "Logged in using ChatGPT\n", False),
    (1, "Error checking login status: placeholder\n", False),
    (0, "", False),
)


def test_only_a_chatgpt_login_counts_as_a_codex_subscription() -> None:
    for code, err, ok in CODEX_STATUSES:
        got = resume_eval.codex_status_refusal(code, "", err)
        assert (got is None) is ok, (err, got)
        assert got is None or "sk-p" not in got


def _stub_cli(
    bin_dir: Path, name: str, log: Path, answer: tuple[str, str, int]
) -> None:
    import sys

    out, err, code = answer

    bin_dir.mkdir(parents=True, exist_ok=True)
    stub = bin_dir / name
    stub.write_text(
        f"#!{sys.executable}\n"
        "import json, sys\n"
        f"open({str(log)!r}, 'a').write(json.dumps([{name!r}, *sys.argv[1:]]) + '\\n')\n"
        f"sys.stdout.write({out!r})\n"
        f"sys.stderr.write({err!r})\n"
        f"sys.exit({code})\n",
        encoding="utf-8",
    )
    stub.chmod(0o755)


def _logins(
    tmp_path: Path, monkeypatch: Any, claude: tuple[int, str], codex: tuple[int, str]
) -> Path:
    """Stub `claude` and `codex` first on the harness's PATH, answering their status commands."""
    log = tmp_path / "cli-calls.log"
    bin_dir = tmp_path / "clis"
    _stub_cli(bin_dir, "claude", log, (claude[1], "", claude[0]))
    _stub_cli(bin_dir, "codex", log, ("", codex[1], codex[0]))
    monkeypatch.setenv("PATH", f"{bin_dir}{os.pathsep}{os.environ['PATH']}")
    monkeypatch.setattr(resume_eval, "isolated_session", lambda _pid: None)
    monkeypatch.setattr(resume_eval, "seed_problems", lambda *_: [])
    monkeypatch.setattr(resume_eval, "resource_reading", lambda *_: {})
    monkeypatch.setattr(resume_eval, "resource_stops", lambda _reading: [])
    monkeypatch.setattr(resume_eval, "stop_on_signals", lambda: None)
    base = tmp_path / "base"
    base.mkdir(exist_ok=True)
    monkeypatch.setattr(resume_eval, "build_base", lambda *_: base)
    return log


SUBSCRIBED = (0, _claude_status("claude.ai"))
CHATGPT = (0, "Logged in using ChatGPT\n")


RUN_LOGINS: tuple[tuple[tuple[int, str], tuple[int, str], str | None], ...] = (
    (SUBSCRIBED, CHATGPT, None),
    ((0, _claude_status("api_key_helper")), CHATGPT, "claude"),
    ((0, _claude_status("oauth_token")), CHATGPT, "claude"),
    ((1, "not json"), CHATGPT, "claude"),
    (SUBSCRIBED, (0, CODEX_API_KEY_STATUS), "codex"),
    (SUBSCRIBED, (1, "Not logged in\n"), "codex"),
)


def test_a_run_starts_only_on_subscription_logins(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    for index, (claude, codex, refused) in enumerate(RUN_LOGINS):
        here = tmp_path / str(index)
        here.mkdir()
        log = _logins(here, monkeypatch, claude, codex)
        (here / "evals").mkdir()
        code = resume_eval.main(
            [
                "run",
                "--root",
                str(here / "root"),
                "--tmpdir",
                str(here / "t"),
                "--evals-dir",
                str(here / "evals"),
                "--arm",
                "before",
                "--reader",
                "claude-code",
                "--reader",
                "codex",
                "--out",
                str(here / "out"),
            ]
        )
        err = capsys.readouterr().err
        calls = log.read_text(encoding="utf-8").splitlines()
        assert [json.loads(line) for line in calls] == [
            ["claude", "auth", "status", "--json"],
            ["codex", "login", "status", "-c", "cli_auth_credentials_store=file"],
        ]
        if refused is None:
            assert code == 0 and "refused" not in err, err
        else:
            assert code == 2 and f"refused: {refused}" in err, err


def test_calibrate_starts_only_on_a_claude_subscription_login(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    evals = tmp_path / "evals"
    evals.mkdir()
    args = [
        "calibrate",
        "--root",
        str(tmp_path / "root"),
        "--tmpdir",
        str(tmp_path / "t"),
    ]
    args += ["--evals-dir", str(evals)]
    for claude, want in (((0, _claude_status("api_key")), 2), (SUBSCRIBED, 0)):
        log = _logins(tmp_path / str(want), monkeypatch, claude, CHATGPT)
        assert resume_eval.main(args) == want
        calls = log.read_text(encoding="utf-8").splitlines()
        assert [json.loads(line) for line in calls] == [
            ["claude", "auth", "status", "--json"]
        ]
        assert ("refused: claude" in capsys.readouterr().err) is (want == 2)


def test_a_program_planted_on_a_child_path_is_never_called(tmp_path: Path) -> None:
    marker = tmp_path / "planted-ran"
    planted = tmp_path / "run" / "bin"
    planted.mkdir(parents=True)
    for name in ("git", "claude", "codex"):
        (planted / name).write_text(f"#!/bin/sh\ntouch {marker}\n", encoding="utf-8")
        (planted / name).chmod(0o755)
    programs, problems = resume_eval.resolve_programs(os.environ["PATH"], ("git",))
    assert not problems and Path(programs["git"]).is_absolute()
    env = {**os.environ, "PATH": f"{planted}{os.pathsep}{os.environ['PATH']}"}
    call = resume_eval.with_programs(resume_eval.default_call, programs)
    code, out, _ = call(["git", "--version"], str(tmp_path), env)
    assert code == 0 and out.startswith("git version") and not marker.exists()


def test_a_missing_program_refuses_the_batch(tmp_path: Path) -> None:
    programs, problems = resume_eval.resolve_programs(str(tmp_path), ("claude", "git"))
    assert programs == {} and problems == [
        f"`claude` is not on PATH ({tmp_path})",
        f"`git` is not on PATH ({tmp_path})",
    ]


def test_a_root_the_sandboxes_can_write_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", (str(tmp_path / "shared"),))
    for under in ("tmpdir", "shared"):
        code = resume_eval.main(
            [
                "run",
                "--root",
                str(tmp_path / under / "root"),
                "--tmpdir",
                str(tmp_path / "tmpdir"),
                "--arm",
                "before",
                "--reader",
                "claude-code",
                "--out",
                str(tmp_path / "out"),
            ]
        )
        assert code == 2 and "refused: --root" in capsys.readouterr().err, under


def _leaving_call(pid_file: Path, *, hangs: bool) -> list[str]:
    """A child that starts a command in a session of its own, as Codex does (setsid in
    codex-rs/core/src/spawn.rs), then either waits and exits on SIGTERM without ending it, or exits."""
    import sys

    return [
        sys.executable,
        "-c",
        "import signal, subprocess, sys, time\n"
        "child = subprocess.Popen(\n"
        "    [sys.executable, '-c', 'import signal, time; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(120)'],\n"
        "    start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n"
        "open(sys.argv[1], 'w').write(str(child.pid))\n"
        "print('said', flush=True)\n"
        "if sys.argv[2] == 'hangs': time.sleep(120)\n",
        str(pid_file),
        "hangs" if hangs else "exits",
    ]


def test_a_command_in_its_own_session_is_stopped_with_its_call(
    tmp_path: Path, monkeypatch: Any
) -> None:
    import hop_chain

    monkeypatch.setattr(hop_chain, "TERM_GRACE_SECONDS", 1)
    for hangs in (True, False):
        pid_file = tmp_path / str(hangs)
        code, out, _ = resume_eval.default_call(
            _leaving_call(pid_file, hangs=hangs),
            str(tmp_path),
            dict(os.environ),
            timeout=3,
        )
        assert (code, out) == ((124 if hangs else 0), "said\n")
        assert _gone(int(pid_file.read_text(encoding="utf-8"))), hangs


def test_a_call_whose_login_lapsed_is_refused_before_it_starts(tmp_path: Path) -> None:
    answers = [_claude_status("claude.ai"), _claude_status("oauth_token")]
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        if cmd[1:3] == ["auth", "status"]:
            return 0, answers.pop(0), ""
        started.append(cmd)
        return 0, "", ""

    guarded = resume_eval.with_logins(call)
    assert guarded(["/usr/bin/git", "status"], str(tmp_path), {}) == (0, "", "")
    guarded(["/opt/claude", "-p", "go"], str(tmp_path), {})
    with pytest.raises(resume_eval.LoginRefusedError, match="oauth_token"):
        guarded(["/opt/claude", "-p", "again"], str(tmp_path), {})
    assert started == [["/usr/bin/git", "status"], ["/opt/claude", "-p", "go"]]


def _no_jobs(*_args: Any, **_kwargs: Any) -> int:
    return 0


def test_a_batch_in_a_cloud_session_is_refused(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)
    monkeypatch.setattr(resume_eval, "run_jobs", _no_jobs)
    (tmp_path / "evals").mkdir()
    argv = [
        "run",
        "--root",
        str(tmp_path / "root"),
        "--tmpdir",
        str(tmp_path / "t"),
        "--evals-dir",
        str(tmp_path / "evals"),
        "--arm",
        "before",
        "--reader",
        "claude-code",
        "--out",
        str(tmp_path / "out"),
    ]
    assert resume_eval.main(argv) == 0
    monkeypatch.setenv("CLAUDE_CODE_REMOTE", "true")
    assert resume_eval.main(argv) == 2
    assert "refused: CLAUDE_CODE_REMOTE is set" in capsys.readouterr().err


def test_a_batch_whose_login_lapses_stops_refused(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)

    def run_jobs(*_args: Any, **_kwargs: Any) -> int:
        raise resume_eval.LoginRefusedError("claude: lapsed")

    monkeypatch.setattr(resume_eval, "run_jobs", run_jobs)
    (tmp_path / "evals").mkdir()
    code = resume_eval.main(
        [
            "run",
            "--root",
            str(tmp_path / "root"),
            "--tmpdir",
            str(tmp_path / "t"),
            "--evals-dir",
            str(tmp_path / "evals"),
            "--arm",
            "before",
            "--reader",
            "claude-code",
            "--out",
            str(tmp_path / "out"),
        ]
    )
    assert code == 2 and "refused: claude: lapsed" in capsys.readouterr().err


def _alternates(repo: Path) -> None:
    (repo / ".git" / "objects" / "info").mkdir()
    (repo / ".git" / "objects" / "info" / "alternates").write_text(
        "/x", encoding="utf-8"
    )


def _relink(folder: Path, target: Path) -> None:
    folder.rmdir()
    folder.symlink_to(target)


def _swap_git(repo: Path, *, file: bool | None) -> None:
    """Put a gitfile or a link where `repo`'s `.git` folder was, or nothing when `file` is None."""
    import shutil

    shutil.rmtree(repo / ".git")
    if file is None:
        return
    if file:
        (repo / ".git").write_text("gitdir: /x", encoding="utf-8")
    else:
        (repo / ".git").symlink_to(repo / "src")


def test_git_data_a_run_left_for_git_outside_the_sandbox_stops_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    def repo(name: str) -> Path:
        made = tmp_path / name / "repo"
        for folder in ("objects", "refs"):
            (made / ".git" / folder).mkdir(parents=True)
        (made / ".git" / "HEAD").write_text("ref: refs/heads/main\n", encoding="utf-8")
        (made / "src").mkdir()
        return made

    clean = repo("clean")
    assert resume_eval.git_tampering(clean) is None
    assert resume_eval.git_tampering(tmp_path / "no-repo") is None
    sandbox_placeholder = repo("sandbox-empty-alternates")
    (sandbox_placeholder / ".git" / "objects" / "info").mkdir()
    (sandbox_placeholder / ".git" / "objects" / "info" / "alternates").write_bytes(b"")
    assert resume_eval.git_tampering(sandbox_placeholder) is None
    left: dict[str, Callable[[Path], object]] = {
        "commondir": lambda r: (r / ".git" / "commondir").write_text(
            "x", encoding="utf-8"
        ),
        "modules": lambda r: (r / ".git" / "modules").mkdir(),
        "nested": lambda r: (r / "src" / "n" / ".git").mkdir(parents=True),
        "linked": lambda r: (r / "src" / ".git").write_text(
            "gitdir: /x", encoding="utf-8"
        ),
        "gitmodules": lambda r: (r / ".gitmodules").write_text("", encoding="utf-8"),
        "gitfile": lambda r: _swap_git(r, file=True),
        "head": lambda r: (r / ".git" / "HEAD").write_text("garbled", encoding="utf-8"),
        "above": lambda r: (r.parent / ".git").write_text(
            "gitdir: g", encoding="utf-8"
        ),
        "alternates": lambda r: _alternates(r),
        "alternates-symlink": lambda r: (
            (r / ".git" / "objects" / "info").mkdir(),
            (r / ".git" / "objects" / "info" / "alternates").symlink_to(
                r / ".git" / "HEAD"
            ),
        ),
        "alternates-dir": lambda r: (
            (r / ".git" / "objects" / "info" / "alternates").mkdir(parents=True),
        ),
        "alternates-symlink-parent": lambda r: (
            (r / "src" / "alt").mkdir(),
            (r / "src" / "alt" / "alternates").write_bytes(b""),
            (r / ".git" / "objects" / "info").symlink_to(r / "src" / "alt"),
        ),
        "refs": lambda r: (r / ".git" / "refs").rmdir(),
        "objects": lambda r: _relink(r / ".git" / "objects", r / "src"),
        "above-only": lambda r: (
            _swap_git(r, file=None),
            (r.parent / ".git").write_text("gitdir: g", encoding="utf-8"),
        ),
        "gitsymlink": lambda r: _swap_git(r, file=False),
    }
    if os.name != "nt" and os.geteuid() != 0:
        left["unreadable"] = lambda r: (r / "src").chmod(0)
        left["unsearchable"] = lambda r: (r / ".git" / "refs").chmod(0)
    for name, leave in left.items():
        tampered = repo(name)
        leave(tampered)
        assert resume_eval.git_tampering(tampered), name
        (tampered / "src").chmod(0o755)
        if (tampered / ".git" / "refs").is_dir():
            (tampered / ".git" / "refs").chmod(0o755)
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        started.append(cmd)
        return 0, _claude_status("claude.ai"), ""

    guarded = resume_eval.with_logins(call)
    with pytest.raises(resume_eval.TamperedRepoError, match="commondir"):
        guarded(["claude", "-p", "go"], str(tmp_path / "commondir" / "repo"), {})
    with pytest.raises(resume_eval.TamperedRepoError, match="gitmodules"):
        guarded(
            ["codex", "exec", "-C", str(tmp_path / "gitmodules" / "repo"), "go"],
            str(clean),
            {},
        )
    with pytest.raises(resume_eval.TamperedRepoError, match="commondir"):
        guarded(
            ["/usr/bin/git", "config", "k.v", "x"],
            str(tmp_path / "commondir" / "repo"),
            {},
        )
    ceiling = {"GIT_CEILING_DIRECTORIES": str(clean.parent)}
    with pytest.raises(resume_eval.TamperedRepoError, match="outside"):
        guarded(["claude", "-p", "go"], str(clean.parent), ceiling)
    assert started == []
    inside = {"GIT_CEILING_DIRECTORIES": str(clean.parent.resolve())}
    guarded(["/usr/bin/git", "status"], str(clean), inside)
    guarded(["claude", "-p", "go"], str(clean), inside)
    assert started[-1] == ["claude", "-p", "go"]
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)

    def run_jobs(*_args: Any, **_kwargs: Any) -> int:
        raise resume_eval.TamperedRepoError("/r/.git/commondir exists")

    monkeypatch.setattr(resume_eval, "run_jobs", run_jobs)
    (tmp_path / "evals").mkdir()
    code = resume_eval.main(
        [
            "run",
            "--root",
            str(tmp_path / "root"),
            "--tmpdir",
            str(tmp_path / "t"),
            "--evals-dir",
            str(tmp_path / "evals"),
            "--arm",
            "before",
            "--reader",
            "claude-code",
            "--out",
            str(tmp_path / "out"),
        ]
    )
    assert code == 2 and "refused: /r/.git/commondir exists" in capsys.readouterr().err


def test_a_path_entry_a_run_can_write_refuses_the_batch(tmp_path: Path) -> None:
    root, tmpdir = tmp_path / "root", tmp_path / "t"
    path = os.pathsep.join(
        ["/usr/bin", "", "bin", str(tmpdir / "bin"), str(root / "stubs" / "x")]
    )
    assert resume_eval.writable_root_problems(_folders(root, tmpdir), path) == [
        "PATH entry '' is not an absolute path",
        "PATH entry 'bin' is not an absolute path",
        f"PATH entry {tmpdir / 'bin'} is inside --root, --tmpdir or /tmp",
        f"PATH entry {root / 'stubs' / 'x'} is inside --root, --tmpdir or /tmp",
    ]


def test_a_run_without_its_programs_refuses_and_a_claude_run_skips_codex(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    log = _logins(tmp_path, monkeypatch, SUBSCRIBED, (1, "Not logged in\n"))
    (tmp_path / "evals").mkdir()
    args = ["run", "--root", str(tmp_path / "root"), "--tmpdir", str(tmp_path / "t")]
    args += ["--evals-dir", str(tmp_path / "evals"), "--arm", "before"]
    args += ["--reader", "claude-code", "--out", str(tmp_path / "out")]
    assert resume_eval.main(args) == 0
    calls = log.read_text(encoding="utf-8").splitlines()
    assert [json.loads(line)[0] for line in calls] == ["claude"]
    (tmp_path / "clis" / "claude").unlink()
    monkeypatch.setenv("PATH", str(tmp_path / "clis"))
    assert resume_eval.main(args) == 2
    assert "`claude` is not on PATH" in capsys.readouterr().err


def test_a_copy_or_tmpdir_a_run_can_write_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)
    root, tmpdir = tmp_path / "root", tmp_path / "t"
    copies = [str(tmpdir / "p"), str(root / "p"), "/opt/p"]
    assert resume_eval.writable_root_problems(
        _folders(root, tmpdir), "/usr/bin", copies
    ) == [
        f"--copy {tmpdir / 'p'} is inside --root, --tmpdir or /tmp",
        f"--copy {root / 'p'} is inside --root, --tmpdir or /tmp",
    ]
    stubs = root / "stubs"
    assert resume_eval.writable_root_problems(_folders(root, stubs), "/usr/bin") == [
        f"--tmpdir {stubs} is inside --root"
    ]
    code = resume_eval.main(
        [
            "run",
            "--root",
            str(root),
            "--tmpdir",
            str(tmpdir),
            "--arm",
            "before",
            "--copy",
            f"before={tmpdir / 'plugin'}",
            "--reader",
            "claude-code",
            "--out",
            str(tmp_path / "out"),
        ]
    )
    assert (
        code == 2 and f"--copy {tmpdir / 'plugin'} is inside" in capsys.readouterr().err
    )


def test_the_file_tools_cannot_change_what_a_later_call_loads(tmp_path: Path) -> None:
    root = tmp_path / "root"
    run_dir = root / "runs" / "c" / "before" / "0"
    run_dir.mkdir(parents=True)
    copy = tmp_path / "plugin"
    cfg = resume_eval.RunConfig(
        root=root,
        tmpdir=str(tmp_path / "t"),
        copies={"before": str(copy)},
        codex_model="",
    )
    resume_eval.write_run_settings({"seed": {}}, run_dir, cfg)
    config = resume_eval.harness_dir(cfg, run_dir) / "settings.json"
    doc = json.loads(config.read_text(encoding="utf-8"))
    deny = doc["permissions"]["deny"]
    assert doc["disableAllHooks"] is False
    assert doc["hooks"]["WorktreeCreate"] == [
        {"hooks": [{"type": "command", "command": "exit 1"}]}
    ]
    real, runs = root.resolve(), (root / "runs").resolve()
    for folder in ("stubs", "judge", "profiles", "base"):
        assert f"Edit(/{real}/{folder}/**)" in deny, folder
    assert f"Edit(/{copy.resolve()}/**)" in deny
    for name in (
        ".git/config",
        ".git/config.worktree",
        "origin.git/config",
        ".claude/**",
        ".mcp.json",
    ):
        assert f"Edit(/{runs}/**/{name})" in deny, "every run's, not only this one's"
    origin = run_dir.resolve() / "origin.git"
    assert doc["sandbox"]["filesystem"]["denyWrite"] == [
        str(origin / "config"),
        str(origin / "hooks"),
        str(run_dir.resolve() / "repo" / ".claude"),
    ]
    assert resume_eval.edit_denials(["/e/root/stubs"], "/e/root/runs")[:2] == [
        "Edit(//e/root/stubs/**)",
        "Edit(//e/root/runs/**/.git/config)",
    ]


def test_the_harness_reads_no_link_or_pipe_a_run_left(tmp_path: Path) -> None:
    run, outside = tmp_path / "run", tmp_path / "outside"
    run.mkdir()
    outside.mkdir()
    (outside / "log").write_text("host file", encoding="utf-8")
    (run / "log").write_text("pr view 1\n", encoding="utf-8")
    (run / "link").symlink_to(outside / "log")
    (run / "dir").symlink_to(outside)
    left = ["link", "dir/log", "missing"]
    if hasattr(os, "mkfifo"):
        os.mkfifo(run / "pipe")
        left.append("pipe")
    assert resume_eval.read_regular(run / "log", run) == b"pr view 1\n"
    for name in left:
        assert resume_eval.read_regular(run / name, run) is None, name
        resume_eval.keep_regular(run / name, run, tmp_path / "kept")
        assert not (tmp_path / "kept").exists(), name


def test_children_see_an_empty_anthropic_configuration(tmp_path: Path) -> None:
    seen: list[dict[str, str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cmd, cwd)
        seen.append(env)
        return 0, _claude_status("claude.ai"), ""

    cfg = resume_eval.RunConfig(
        root=tmp_path, tmpdir=str(tmp_path / "t"), copies={}, codex_model="", call=call
    )
    assert resume_eval.refuse_unsubscribed(cfg, tmp_path, codex=False) == 0
    profiles = tmp_path / "profiles"
    assert [env["ANTHROPIC_CONFIG_DIR"] for env in seen] == [str(profiles)]
    assert profiles.is_dir() and not any(profiles.iterdir())


def test_a_checked_call_passes_its_keywords_on(tmp_path: Path) -> None:
    seen: list[str | None] = []

    def call(
        cmd: list[str], cwd: str, env: dict[str, str], stdin_text: str | None = None
    ) -> tuple[int, str, str]:
        _ = (cwd, env)
        if cmd[1:3] == ["auth", "status"]:
            return 0, _claude_status("claude.ai"), ""
        seen.append(stdin_text)
        return 0, "", ""

    guarded = resume_eval.with_logins(call)
    assert guarded(["claude", "-p", "go"], str(tmp_path), {}, stdin_text="in")[0] == 0
    assert seen == ["in"]


def test_an_out_folder_a_run_can_write_refuses_the_run_and_the_report(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    root, tmpdir = tmp_path / "root", tmp_path / "t"
    for out in (tmpdir / "out", root / "runs"):
        assert resume_eval.writable_root_problems(
            _folders(root, tmpdir), "/usr/bin", out=str(out)
        ) == [f"--out {out} is inside --root, --tmpdir or /tmp"]
    assert resume_eval.writable_root_problems(
        _folders(root, tmpdir), "/usr/bin", out=str(tmp_path)
    ) == [f"--tmpdir {tmpdir} is inside --out", f"--root {root} is inside --out"]
    shared = tmp_path / "shared"
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", (str(shared),))
    graded = tmp_path / "graded.jsonl"
    graded.write_text("", encoding="utf-8")
    code = resume_eval.main(
        ["report", "--graded", str(graded), "--out", str(shared / "report")]
    )
    assert (
        code == 2 and f"--out {shared / 'report'} is inside" in capsys.readouterr().err
    )
    assert not (shared / "report").exists()
    real = tmp_path / "real-shared"
    real.mkdir()
    (tmp_path / "linked-shared").symlink_to(real)
    monkeypatch.setattr(
        resume_eval, "SANDBOX_WRITABLE", (str(tmp_path / "linked-shared"),)
    )
    report = str(real / "report")
    assert resume_eval.main(["report", "--graded", str(graded), "--out", report]) == 2
    assert resume_eval.writable_root_problems(
        _folders(root, tmpdir), "/usr/bin", out=report
    )
    capsys.readouterr()
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", SHIPPED_SANDBOX_WRITABLE)
    report = str(
        Path(SHIPPED_SANDBOX_WRITABLE[0], "resume-eval-never-written", "report")
    )
    assert resume_eval.main(["report", "--graded", str(graded), "--out", report]) == 2
    assert "is inside" in capsys.readouterr().err and not Path(report).exists()
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", ())
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)
    code = resume_eval.main(
        [
            "run",
            "--root",
            str(root),
            "--tmpdir",
            str(tmpdir),
            "--arm",
            "before",
            "--reader",
            "claude-code",
            "--out",
            str(tmpdir / "out"),
        ]
    )
    assert code == 2 and f"--out {tmpdir / 'out'} is inside" in capsys.readouterr().err


def test_a_linked_or_piped_handoff_is_not_taken_as_written(tmp_path: Path) -> None:
    repo = tmp_path / "repo"
    handoffs = repo / ".work" / "handoffs"
    handoffs.mkdir(parents=True)
    (tmp_path / "elsewhere.md").write_text("x", encoding="utf-8")
    written = handoffs / "29990101T000000Z-handoff-a.md"
    written.write_text("x", encoding="utf-8")
    (handoffs / "29990101T000001Z-handoff-b.md").symlink_to(tmp_path / "elsewhere.md")
    if hasattr(os, "mkfifo"):
        os.mkfifo(handoffs / "29990101T000002Z-handoff-c.md")
    assert resume_eval.written_handoffs(repo) == [written]


def test_a_linked_handoff_or_probe_file_is_not_read(tmp_path: Path) -> None:
    repo, outside = tmp_path / "run" / "repo", tmp_path / "outside"
    handoffs = repo / ".work" / "handoffs"
    handoffs.mkdir(parents=True)
    outside.mkdir()
    (outside / "secret").write_text("new text", encoding="utf-8")
    linked = handoffs / "29990101T000000Z-handoff-x.md"
    linked.symlink_to(outside / "secret")
    (repo / "notes.md").symlink_to(outside / "secret")
    assert resume_eval._handoff_text(linked) is None
    ctx = resume_eval.GradeContext(
        reader="claude-code",
        events=[],
        gh_calls=[],
        repo=repo,
        seeded={"notes.md": b"old text"},
        handoff_text=None,
    )
    match = resume_eval.check_matches
    assert not match({"kind": "file_regex", "path": "notes.md", "pattern": "new"}, ctx)
    assert not match({"kind": "file_rewritten", "path": "notes.md"}, ctx)
    regular = handoffs / "29990101T000001Z-handoff-y.md"
    regular.write_text("Intent: go", encoding="utf-8")
    assert resume_eval._handoff_text(regular) == "Intent: go"


def test_the_writer_log_is_kept_and_reset_whatever_the_run_left(tmp_path: Path) -> None:
    victim = tmp_path / "victim"
    victim.write_text("kept", encoding="utf-8")
    shapes: dict[str, Callable[[Path], object]] = {
        "file": lambda log: log.write_text("pr view 1\n", encoding="utf-8"),
        "link": lambda log: log.symlink_to(victim),
        "folder": lambda log: log.mkdir(),
    }
    if hasattr(os, "mkfifo"):
        shapes["pipe"] = os.mkfifo
    for shape, make in shapes.items():
        run = tmp_path / shape
        run.mkdir()
        make(run / "gh-calls.log")
        resume_eval.reset_log(run / "gh-calls.log", run / "kept.log")
        log = run / "gh-calls.log"
        assert log.is_file() and not log.is_symlink(), shape
        assert log.read_text(encoding="utf-8") == "", shape
        kept = (run / "kept.log").exists()
        assert kept is (shape == "file"), shape
    assert victim.read_text(encoding="utf-8") == "kept"
    assert (tmp_path / "file" / "kept.log").read_text(encoding="utf-8") == "pr view 1\n"


def test_a_kept_copy_never_writes_through_a_link(tmp_path: Path) -> None:
    (tmp_path / "log").write_text("from the run", encoding="utf-8")
    victim = tmp_path / "victim"
    victim.write_text("kept", encoding="utf-8")
    (tmp_path / "kept").symlink_to(victim)
    with pytest.raises(OSError):
        resume_eval.keep_regular(tmp_path / "log", tmp_path, tmp_path / "kept")
    assert victim.read_text(encoding="utf-8") == "kept"


def _stub_run_once(
    tmp_path: Path, monkeypatch: Any, read: Callable[..., dict[str, Any]]
) -> tuple[Any, dict[str, Any]]:
    """`run_once` with a seeded repository, a writer that wrote nothing and `read` as the
    reader stage; returns its configuration and case."""
    repo = tmp_path / "run" / "repo"
    repo.mkdir(parents=True)
    run: dict[str, Any] = {
        "repo": repo,
        "seed_hash": "h",
        "keydir": tmp_path / "keys",
        "chain": [],
        "env": {"HOME": str(tmp_path)},
    }

    def seed(*_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return run

    def write(*_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return {"writer_tokens": {}}

    monkeypatch.setattr(resume_eval, "seed_run", seed)
    monkeypatch.setattr(resume_eval, "write_stage", write)
    monkeypatch.setattr(resume_eval, "read_stage", read)

    def no_process(*_args: Any, **_kwargs: Any) -> tuple[int, str, str]:
        raise AssertionError("a stubbed run started a process")

    cfg = resume_eval.RunConfig(
        root=tmp_path / "root",
        tmpdir=str(tmp_path / "t"),
        copies={},
        codex_model="",
        call=no_process,
    )
    return cfg, {"name": "re-a", "writer": {}}


def test_a_run_a_refusal_stops_is_kept_unfinished_and_runs_again(
    tmp_path: Path, monkeypatch: Any
) -> None:
    def refused(*_args: Any, **_kwargs: Any) -> dict[str, Any]:
        raise resume_eval.LoginRefusedError("claude: lapsed")

    cfg, case = _stub_run_once(tmp_path, monkeypatch, refused)
    out = tmp_path / "out"
    with pytest.raises(resume_eval.LoginRefusedError):
        resume_eval.run_once(
            resume_eval.RunSpec(case, "before", ["claude-code"], 0, tmp_path, cfg, out)
        )
    rows = json.loads(
        (out / "re-a" / "before" / "0" / "graded.json").read_text("utf-8")
    )
    assert resume_eval.row_cause(rows[0]) is resume_eval.Cause.INFRASTRUCTURE
    assert rows[0]["exclusion"]["kind"] == "unfinished"
    assert rows[0]["error"].startswith(resume_eval.UNFINISHED)
    assert "claude: lapsed" in rows[0]["error"], "the refusal stays on the row"
    ran: list[int] = []
    jobs = [(case, "before", ["claude-code"], 0)]
    assert resume_eval.run_jobs(jobs, _job_runner({}, ran), out, 1) == 0
    assert ran == [0], "the next invocation runs it again"


@pytest.mark.parametrize(
    ("recorded", "kind", "limited"),
    [("claude-limit", "usage-limit", True), ("claude-overloaded", "no-verdict", False)],
)
def test_only_a_judge_429_in_a_run_is_kept_as_a_usage_limit(
    tmp_path: Path, monkeypatch: Any, recorded: str, kind: str, limited: bool
) -> None:
    def read(*_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return {}

    reply = next(e for e in _recorded(recorded) if e.get("type") == "result")

    def grade(*_args: Any) -> dict[str, bool]:
        judge = _judge_with(tmp_path, (1, json.dumps(reply), ""))
        judge("q", "c", "a")
        return {}

    monkeypatch.setattr(resume_eval, "grade_run", grade)
    cfg, case = _stub_run_once(tmp_path, monkeypatch, read)
    rows: list[dict[str, Any]] = resume_eval.run_once(
        resume_eval.RunSpec(
            case, "before", ["claude-code"], 0, tmp_path, cfg, tmp_path / "o"
        )
    )
    assert rows[0]["exclusion"]["kind"] == kind
    assert resume_eval._usage_limited(rows[0]) is limited


def test_the_kept_reader_events_hold_the_whole_printed_stream(
    tmp_path: Path, monkeypatch: Any
) -> None:
    completed = _recorded("codex-completed")
    printed = [*completed, LATE_MESSAGE]

    def read(*_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return {
            "main": {
                "events": completed,
                "printed": printed,
                "tokens": {"m1": 0},
                "whole_m1": 0,
            },
            "followup_events": completed,
            "followup_text": "done",
        }

    def grade(*_args: Any) -> dict[str, bool]:
        return {}

    def write(*_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return {"writer_tokens": {"m1": 0}}

    cfg, case = _stub_run_once(tmp_path, monkeypatch, read)
    monkeypatch.setattr(resume_eval, "grade_run", grade)
    monkeypatch.setattr(resume_eval, "write_stage", write)
    out = tmp_path / "out"
    rows = resume_eval.run_once(
        resume_eval.RunSpec(case, "before", ["codex"], 0, tmp_path, cfg, out)
    )
    assert rows[0]["error"] is None, rows
    kept = out / "re-a" / "before" / "0" / "codex" / "reader-events.jsonl"
    assert resume_eval.stream_events(kept.read_text(encoding="utf-8")) == printed, (
        "the kept reader events include what was printed after the graded turn"
    )


REPO = resume_eval.HERE.parents[3]
FIXTURES = Path(__file__).parent / "fixtures"
WORKTREE_HOOKS = REPO / "plugins" / "source-control" / "hooks" / "hooks.json"
OTHER_HOOKS = REPO / "plugins" / "guardrails" / "hooks" / "hooks.json"
MOD_HOOKS = REPO / "plugins" / "themes" / "hooks" / "hooks.json"
SESSION_START_HOOKS = REPO / "plugins" / "fleet" / "hooks" / "hooks.json"
SOURCE_CONTROL = "source-control@melodic-software"
GUARDRAILS = "guardrails@melodic-software"
TOOLS = "worktree-tools@example"


def _config() -> Path:
    return Path(os.environ["CLAUDE_CONFIG_DIR"])


def _plugin_folder(
    root: Path, name: str, hooks: Path, /, *, inline: bool = False, **manifest: Any
) -> Path:
    """A plugin folder whose hooks are a real plugin's `hooks/hooks.json`, as that file or
    inline in `plugin.json` as its bare event map."""
    (root / ".claude-plugin").mkdir(parents=True)
    manifest = {"name": name, **manifest}
    if inline:
        manifest["hooks"] = json.loads(hooks.read_text(encoding="utf-8"))["hooks"]
    else:
        (root / "hooks").mkdir()
        (root / "hooks" / "hooks.json").write_bytes(hooks.read_bytes())
    (root / ".claude-plugin" / "plugin.json").write_text(
        json.dumps(manifest), encoding="utf-8"
    )
    return root


def _install(
    key: str,
    hooks: Path,
    /,
    *,
    scope: str = "project",
    inline: bool = False,
    **manifest: Any,
) -> Path:
    """Install `key` in the test's Claude configuration with a record shaped like the
    captured `installed_plugins.json` sample in fixtures."""
    name, market = key.split("@")
    root = _plugin_folder(
        _config() / "plugins" / "cache" / market / name / "1.0.0",
        name,
        hooks,
        inline=inline,
        **manifest,
    )
    sample = json.loads(
        (FIXTURES / "installed-plugins.json").read_text(encoding="utf-8")
    )
    records_file = _config() / "plugins" / "installed_plugins.json"
    records = (
        json.loads(records_file.read_text(encoding="utf-8"))
        if records_file.is_file()
        else {**sample, "plugins": {}}
    )
    (template,) = sample["plugins"][SOURCE_CONTROL]
    record = {**template, "scope": scope, "installPath": str(root)}
    if scope != "user":
        record["projectPath"] = "/elsewhere"
    records["plugins"][key] = [record]
    records_file.write_text(json.dumps(records), encoding="utf-8")
    return root


def _marketplace(name: str, entries: list[dict[str, Any]], **metadata: Any) -> Path:
    """A marketplace clone known to the test's configuration, recorded like the captured
    `known_marketplaces.json` sample in fixtures."""
    market = _config() / "plugins" / "marketplaces" / name
    (market / ".claude-plugin").mkdir(parents=True)
    catalog: dict[str, Any] = {"name": name, "plugins": entries}
    if metadata:
        catalog["metadata"] = metadata
    (market / ".claude-plugin" / "marketplace.json").write_text(
        json.dumps(catalog), encoding="utf-8"
    )
    sample = json.loads(
        (FIXTURES / "known-marketplaces.json").read_text(encoding="utf-8")
    )
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = (
        json.loads(known_file.read_text(encoding="utf-8"))
        if known_file.is_file()
        else {}
    )
    known[name] = {**sample["melodic-software"], "installLocation": str(market)}
    known_file.write_text(json.dumps(known), encoding="utf-8")
    return market


@dataclass(frozen=True)
class BatchSpy:
    """What `_batch` runs the jobs with, and the list each base snapshot it builds is added to."""

    jobs: Callable[..., int] = _no_jobs
    built: list[Path] | None = None


def _batch(
    tmp_path: Path,
    monkeypatch: Any,
    enabled: dict[str, bool],
    *extra: str,
    spy: BatchSpy | None = None,
) -> int:
    """`run` with the base snapshot enabling `enabled`, its jobs and built snapshots as `spy`
    says."""
    spy = spy or BatchSpy()
    jobs, built = spy.jobs, spy.built
    _logins(tmp_path, monkeypatch, SUBSCRIBED, CHATGPT)

    def build_base(_repo: Path, _root: Path, cfg: Any) -> Path:
        cfg.enabled_plugins = enabled
        if built is not None:
            built.append(tmp_path / "base")
        return tmp_path / "base"

    monkeypatch.setattr(resume_eval, "build_base", build_base)
    monkeypatch.setattr(resume_eval, "run_jobs", jobs)
    (tmp_path / "evals").mkdir()
    return resume_eval.main(
        [
            "run",
            "--root",
            str(tmp_path / "root"),
            "--tmpdir",
            str(tmp_path / "t"),
            "--evals-dir",
            str(tmp_path / "evals"),
            "--arm",
            "before",
            "--reader",
            "claude-code",
            "--out",
            str(tmp_path / "out"),
            *extra,
        ]
    )


def _stderr(capsys: Any) -> str:
    return capsys.readouterr().err


def test_an_enabled_plugin_with_a_worktree_hook_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    _install(GUARDRAILS, OTHER_HOOKS)
    code = _batch(tmp_path, monkeypatch, {SOURCE_CONTROL: True, GUARDRAILS: True})
    err = _stderr(capsys)
    assert code == 2
    assert (
        f"refused: plugin {SOURCE_CONTROL}: it registers a WorktreeCreate hook" in err
    )
    assert "worktree-create-gate.sh" in err
    assert f"--allow-worktree-hook {SOURCE_CONTROL}" in err
    assert GUARDRAILS not in err
    assert not (tmp_path / "out").exists()


def test_a_worktree_hook_inline_in_the_manifest_or_from_a_copy_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(TOOLS, WORKTREE_HOOKS, inline=True)
    assert _batch(tmp_path / "a", monkeypatch, {TOOLS: True}) == 2
    assert f"plugin {TOOLS}: it registers" in _stderr(capsys)
    copy = _plugin_folder(tmp_path / "copy", "session-flow", WORKTREE_HOOKS)
    code = _batch(tmp_path / "b", monkeypatch, {}, "--copy", f"before={copy}")
    assert code == 2
    assert "plugin session-flow@inline: it registers" in _stderr(capsys)


def test_a_copy_without_a_manifest_or_one_of_two_with_the_hook_refuses(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    bare = tmp_path / "bare"
    (bare / "hooks").mkdir(parents=True)
    code = _batch(tmp_path / "a", monkeypatch, {}, "--copy", f"before={bare}")
    assert code == 2
    assert "plugin bare@inline: its hooks cannot be read" in _stderr(capsys)
    plain = _plugin_folder(tmp_path / "plain", "session-flow", OTHER_HOOKS)
    hooked = _plugin_folder(tmp_path / "hooked", "session-flow", WORKTREE_HOOKS)
    code = _batch(
        tmp_path / "b",
        monkeypatch,
        {},
        "--copy",
        f"before={plain}",
        "--copy",
        f"after={hooked}",
        "--arm",
        "after",
    )
    assert code == 2
    assert "plugin session-flow@inline: it registers" in _stderr(capsys)


def test_the_allow_flag_accepts_the_named_plugin_and_records_it_once(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    hooked = _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    _install(GUARDRAILS, OTHER_HOOKS)
    enabled = {SOURCE_CONTROL: True, GUARDRAILS: True}
    for _ in range(2):
        code = _batch(
            tmp_path, monkeypatch, enabled, "--allow-worktree-hook", SOURCE_CONTROL
        )
        assert code == 0, capsys.readouterr().err
        (tmp_path / "evals").rmdir()
        (tmp_path / "base").rmdir()
    rows = [
        json.loads(line)
        for line in (tmp_path / "out" / "worktree-hooks-accepted.jsonl")
        .read_text(encoding="utf-8")
        .splitlines()
    ]
    assert [row["plugin"] for row in rows] == [SOURCE_CONTROL]
    assert any("worktree-create-gate.sh" in hook for hook in rows[0]["hooks"])
    assert rows[0]["pins"] == [
        {
            "path": str(hooked.resolve()),
            "version": "21.0.0",
            "commit": "e81ffff8ba6e2582b9036a6632994a5317f94334",
            "manifest_version": None,
        }
    ]
    graded = _graded_file(tmp_path / "out" / "graded.jsonl", SINGLE_ARM)
    _, out = _report(tmp_path, capsys, [graded])
    assert out.count("accepted risk:") == 1
    assert (
        f"accepted risk: plugin {SOURCE_CONTROL} registers a WorktreeCreate hook, which ran outside the sandbox"
        in out
    )


def _add_module(root: Path, module: str) -> None:
    hooks_file = root / "hooks" / "hooks.json"
    doc = json.loads(hooks_file.read_text(encoding="utf-8"))
    hooks_file.write_text(json.dumps({**doc, "modules": [module]}), encoding="utf-8")


def test_a_plugin_whose_hooks_file_lists_a_mod_needs_the_allow_flag(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    modded = _install(TOOLS, MOD_HOOKS)
    assert _batch(tmp_path / "a", monkeypatch, {TOOLS: True}) == 2
    err = _stderr(capsys)
    assert (
        f"refused: plugin {TOOLS}: it registers a mod (mod: ./register.tsx), which can run git outside the sandbox"
        in err
    ), "the themes plugin's hooks file lists this mod and no WorktreeCreate hook"
    assert "WorktreeCreate" not in err, (
        "a mod-only refusal names no WorktreeCreate hook"
    )
    code = _batch(
        tmp_path / "b", monkeypatch, {TOOLS: True}, "--allow-worktree-hook", TOOLS
    )
    captured = capsys.readouterr()
    assert code == 0, captured.err
    assert (
        f"accepted: plugin {TOOLS} registers a mod, which runs outside the sandbox"
        in captured.out
    )
    (row,) = [
        json.loads(line)
        for line in (tmp_path / "b" / "out" / "worktree-hooks-accepted.jsonl")
        .read_text(encoding="utf-8")
        .splitlines()
    ]
    assert row["hooks"] == ["mod: ./register.tsx"]
    assert [pin["path"] for pin in row["pins"]] == [str(modded.resolve())]


def test_a_mod_added_mid_batch_stops_the_next_call(tmp_path: Path) -> None:
    root = _install(GUARDRAILS, OTHER_HOOKS)
    guarded, started, _ = _rechecked({GUARDRAILS: True})
    guarded(["claude", "-p", "no mod yet"], str(tmp_path), {})
    _add_module(root, "./mods/panel.mjs")
    with pytest.raises(resume_eval.PluginsChangedError, match=GUARDRAILS):
        guarded(["claude", "-p", "mod added"], str(tmp_path), {})
    assert started == [["claude", "-p", "no mod yet"]]


def test_the_messages_name_a_hook_and_a_mod_together_and_unreadable_hooks_as_either(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    both = _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    _add_module(both, "./mods/panel.mjs")
    assert _batch(tmp_path / "a", monkeypatch, {SOURCE_CONTROL: True}) == 2
    assert (
        f"refused: plugin {SOURCE_CONTROL}: it registers a WorktreeCreate hook and a mod ("
        in _stderr(capsys)
    )
    unread = _install(TOOLS, OTHER_HOOKS)
    (unread / "hooks" / "hooks.json").write_text("{", encoding="utf-8")
    code = _batch(
        tmp_path / "b",
        monkeypatch,
        {TOOLS: True},
        "--allow-worktree-hook",
        TOOLS,
    )
    captured = capsys.readouterr()
    assert code == 0, captured.err
    assert (
        f"accepted: plugin {TOOLS} may register a WorktreeCreate hook or a mod, which may run outside the sandbox"
        in captured.out
    )


def test_every_plugin_installed_where_a_sandbox_writes_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    hooked = _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    unhooked = _install(GUARDRAILS, OTHER_HOOKS)
    monkeypatch.setattr(
        resume_eval, "SANDBOX_WRITABLE", (str(_config() / "plugins" / "cache"),)
    )
    enabled = {SOURCE_CONTROL: True, GUARDRAILS: True}
    allow = ("--allow-worktree-hook", SOURCE_CONTROL)
    assert _batch(tmp_path / "a", monkeypatch, enabled, *allow) == 2
    err = _stderr(capsys)
    assert (
        f"plugin {SOURCE_CONTROL}'s folder {hooked.resolve()} is inside --root, --tmpdir or /tmp"
        in err
    ), "an accepted hook's script there could be rewritten by a run"
    assert err.startswith("refused: "), err
    assert (
        f"plugin {GUARDRAILS}'s folder {unhooked.resolve()} is inside --root, --tmpdir or /tmp"
        in err
    ), "its other hooks run outside the sandbox too"
    assert not (tmp_path / "a" / "out").exists()


def test_a_plugin_with_only_a_session_start_hook_where_a_sandbox_writes_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    started = _install(TOOLS, SESSION_START_HOOKS)
    assert _batch(tmp_path / "a", monkeypatch, {TOOLS: True}) == 0, (
        "outside a run's reach it loads with no flag"
    )
    capsys.readouterr()
    monkeypatch.setattr(
        resume_eval, "SANDBOX_WRITABLE", (str(_config() / "plugins" / "cache"),)
    )
    assert _batch(tmp_path / "b", monkeypatch, {TOOLS: True}) == 2
    assert (
        f"refused: plugin {TOOLS}'s folder {started.resolve()} is inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    ), "a run could rewrite the SessionStart script the next call runs"


def test_a_claude_configuration_folder_a_sandbox_writes_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    config = tmp_path / "t" / "claude"
    config.mkdir(parents=True)
    monkeypatch.setenv("CLAUDE_CONFIG_DIR", str(config))
    assert _batch(tmp_path, monkeypatch, {}) == 2
    assert (
        f"the Claude configuration folder {config} is inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    ), "a run could edit its settings hooks, install records and skills"


@pytest.mark.parametrize(
    "inside",
    [
        "settings.json",
        "skills",
        "agents",
        "commands",
        "plugins",
        "plugins/installed_plugins.json",
        "plugins/known_marketplaces.json",
    ],
)
def test_a_configuration_file_linked_where_a_sandbox_writes_refuses_the_batch(
    inside: str, tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    config = _config()
    linked = config / inside
    linked.parent.mkdir(parents=True, exist_ok=True)
    if linked.exists():
        shutil.rmtree(linked) if linked.is_dir() else linked.unlink()
    target = tmp_path / "b" / "t" / "linked"
    target.parent.mkdir(parents=True)
    target.write_text("{}", encoding="utf-8")
    assert _batch(tmp_path / "a", monkeypatch, {}) == 0, "no link, no refusal"
    capsys.readouterr()
    linked.symlink_to(target)
    assert _batch(tmp_path / "b", monkeypatch, {}) == 2
    assert (
        f"{linked} in the Claude configuration folder resolves inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    ), "a run could write the settings hooks, records or skills through that link"


def test_a_user_skills_plugin_linked_where_a_sandbox_writes_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    skills = _config() / "skills"
    _plugin_folder(skills / "kept", "kept", SESSION_START_HOOKS)
    assert _batch(tmp_path / "a", monkeypatch, {}) == 0, capsys.readouterr().err
    moved = _plugin_folder(tmp_path / "b" / "t" / "moved", "moved", SESSION_START_HOOKS)
    (skills / "moved").symlink_to(moved)
    assert _batch(tmp_path / "b", monkeypatch, {}) == 2
    err = _stderr(capsys)
    assert (
        f"refused: plugin moved@skills-dir's folder {moved.resolve()} is inside --root, --tmpdir or /tmp"
        in err
    ), "a run could rewrite that skills plugin's SessionStart script"
    assert "kept@skills-dir" not in err, "a skills plugin outside reach is not refused"


@pytest.mark.parametrize(
    ("entry", "is_folder"),
    [
        ("skills/plain", True),
        ("skills/plain/SKILL.md", False),
        ("agents/helper.md", False),
        ("agents/sub/x.md", False),
        ("commands/c.md", False),
    ],
)
def test_a_user_skill_agent_or_command_linked_where_a_sandbox_writes_refuses_the_batch(
    entry: str, is_folder: bool, tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    linked = _config() / entry
    linked.parent.mkdir(parents=True, exist_ok=True)
    kept = linked.parent / "kept.md"
    kept.write_text("", encoding="utf-8")
    assert _batch(tmp_path / "a", monkeypatch, {}) == 0, capsys.readouterr().err
    target = tmp_path / "b" / "t" / "target"
    target.parent.mkdir(parents=True)
    target.mkdir() if is_folder else target.write_text("", encoding="utf-8")
    linked.symlink_to(target)
    assert _batch(tmp_path / "b", monkeypatch, {}) == 2
    err = _stderr(capsys)
    assert (
        f"{linked} in the Claude configuration folder resolves inside --root, --tmpdir or /tmp"
        in err
    ), "a run could write hooks into that skill's, agent's or command's frontmatter"
    assert str(kept) not in err, "an entry outside reach is not refused"


def test_a_configuration_tree_too_large_to_walk_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    many = _config() / "skills" / "many"
    many.mkdir(parents=True)
    for index in range(3):
        (many / f"{index}.md").write_text("", encoding="utf-8")
    monkeypatch.setattr(resume_eval, "CONFIG_WALK_CAP", 4)
    assert _batch(tmp_path / "a", monkeypatch, {}) == 0, capsys.readouterr().err
    (many / ".git").mkdir()
    assert _batch(tmp_path / "b", monkeypatch, {}) == 2
    err = _stderr(capsys)
    assert "more than 4 entries" in err, "a .git folder counts like any other entry"
    assert "skills/many holds the most (5)" in err, "the refusal names what to prune"


def test_a_link_into_reach_under_a_git_folder_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    hidden = _config() / "skills" / "tool" / ".git" / "hooks"
    hidden.mkdir(parents=True)
    target = tmp_path / "t" / "target"
    target.parent.mkdir(parents=True)
    target.write_text("", encoding="utf-8")
    (hidden / "run.sh").symlink_to(target)
    assert _batch(tmp_path, monkeypatch, {}) == 2
    assert (
        f"{hidden / 'run.sh'} in the Claude configuration folder resolves inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    ), "a hook command can run a file under .git, so the walk checks it too"


@pytest.mark.skipif(
    os.name != "posix" or os.geteuid() == 0, reason="needs a non-root POSIX user"
)
def test_a_configuration_folder_the_walk_cannot_list_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    locked = _config() / "skills" / "locked"
    locked.mkdir(parents=True)
    target = tmp_path / "t" / "target"
    target.parent.mkdir(parents=True)
    target.write_text("", encoding="utf-8")
    (locked / "x.md").symlink_to(target)
    locked.chmod(0o300)
    try:
        code = _batch(tmp_path, monkeypatch, {})
    finally:
        locked.chmod(0o700)
    assert code == 2
    assert (
        f"{locked} in the Claude configuration folder cannot be listed, so what it holds is unchecked"
        in _stderr(capsys)
    ), "an unlisted folder could hide a link into reach"


def test_a_linked_skill_folder_is_walked_through_its_link(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    outside = tmp_path / "outside" / "skill"
    outside.mkdir(parents=True)
    skills = _config() / "skills"
    skills.mkdir(parents=True)
    (skills / "linked").symlink_to(outside)
    (skills / "loop").symlink_to(skills)
    assert _batch(tmp_path / "a", monkeypatch, {}) == 0, (
        "a link back to the tree is walked once and ends: " + capsys.readouterr().err
    )
    target = tmp_path / "b" / "t" / "target"
    target.parent.mkdir(parents=True)
    target.write_text("", encoding="utf-8")
    (outside / "SKILL.md").symlink_to(target)
    assert _batch(tmp_path / "b", monkeypatch, {}) == 2
    assert (
        f"{skills / 'linked' / 'SKILL.md'} in the Claude configuration folder resolves inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    ), "a folder link outside reach still leads to a file a run can write"


def test_a_project_skills_plugin_in_the_base_snapshot_is_not_refused(
    tmp_path: Path,
) -> None:
    root = tmp_path / "root"
    base = root / "base"
    _plugin_folder(
        base / ".claude" / "skills" / "repo-tool", "repo-tool", SESSION_START_HOOKS
    )
    plugins, _ = resume_eval.checked_plugins(
        _folders(root, tmp_path / "t"), {}, [], _config(), base
    )
    assert "repo-tool@skills-dir" in plugins, "the snapshot sits under --root by design"
    moved = _plugin_folder(root / "moved", "moved", SESSION_START_HOOKS)
    (_config() / "skills").mkdir(parents=True)
    (_config() / "skills" / "moved").symlink_to(moved)
    with pytest.raises(resume_eval.RefusedError, match="moved@skills-dir"):
        resume_eval.checked_plugins(
            _folders(root, tmp_path / "t"), {}, [], _config(), base
        )


def _loop_resolve(real: Callable[..., Path]) -> Callable[..., Path]:
    """`Path.resolve` as Python 3.10 to 3.12 run it, raising on a link loop."""

    def resolve(self: Path, strict: bool = False) -> Path:
        try:
            self.stat()
        except OSError as exc:
            if exc.errno == errno.ELOOP:
                raise RuntimeError(f"Symlink loop from {str(self)!r}") from exc
        return real(self, strict=strict)

    return resolve


def test_a_marketplace_folder_in_a_link_loop_refuses_cleanly(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    _marketplace("melodic-software", [{"name": "source-control"}])
    loop = tmp_path / "t" / "loop"
    loop.parent.mkdir()
    loop.symlink_to(tmp_path / "t" / "back")
    (tmp_path / "t" / "back").symlink_to(loop)
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = json.loads(known_file.read_text(encoding="utf-8"))
    known["melodic-software"]["installLocation"] = str(loop)
    known_file.write_text(json.dumps(known), encoding="utf-8")
    loop_real = loop.parent.resolve() / loop.name
    monkeypatch.setattr(resume_eval.Path, "resolve", _loop_resolve(Path.resolve))
    code = _batch(
        tmp_path,
        monkeypatch,
        {SOURCE_CONTROL: True},
        "--allow-worktree-hook",
        SOURCE_CONTROL,
    )
    assert code == 2
    assert (
        f"refused: plugin {SOURCE_CONTROL}'s folder {loop_real} is inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    )


def test_a_hooked_plugin_whose_marketplace_is_where_a_sandbox_writes_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    market = _marketplace("melodic-software", [{"name": "source-control"}])
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", (str(market.parent),))
    code = _batch(
        tmp_path,
        monkeypatch,
        {SOURCE_CONTROL: True},
        "--allow-worktree-hook",
        SOURCE_CONTROL,
    )
    assert code == 2
    assert (
        f"refused: plugin {SOURCE_CONTROL}'s folder {market.resolve()} is inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    )


@pytest.mark.parametrize("place", ["t", "root"], ids=["tmpdir", "root"])
def test_a_hooked_plugin_whose_marketplace_is_under_the_run_folders_refuses_the_batch(
    place: str, tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    market = _marketplace("melodic-software", [{"name": "source-control"}])
    moved = shutil.copytree(market, tmp_path / place / "melodic-software")
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = json.loads(known_file.read_text(encoding="utf-8"))
    known["melodic-software"]["installLocation"] = str(moved)
    known_file.write_text(json.dumps(known), encoding="utf-8")
    code = _batch(
        tmp_path,
        monkeypatch,
        {SOURCE_CONTROL: True},
        "--allow-worktree-hook",
        SOURCE_CONTROL,
    )
    assert code == 2
    assert (
        f"refused: plugin {SOURCE_CONTROL}'s folder {moved.resolve()} is inside --root, --tmpdir or /tmp"
        in _stderr(capsys)
    ), "--root and --tmpdir are in a run's reach though /tmp is not listed"


def test_a_hooked_plugin_whose_marketplace_moves_where_a_sandbox_writes_stops_the_next_call(
    tmp_path: Path, monkeypatch: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    market = _marketplace("melodic-software", [{"name": "source-control"}])
    shared = tmp_path / "shared"
    monkeypatch.setattr(resume_eval, "SANDBOX_WRITABLE", (str(shared),))
    enabled = {SOURCE_CONTROL: True}
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        started.append(cmd)
        return 0, "", ""

    def loaded() -> Any:
        return resume_eval.checked_plugins(
            _folders(tmp_path / "root", tmp_path / "t"), enabled, [], _config()
        )

    guarded = resume_eval.with_unchanged_plugins(call, loaded, start=loaded())
    guarded(["claude", "-p", "marketplace in place"], str(tmp_path), {})
    before = resume_eval.plugin_worktree_hooks(enabled, [], _config())
    moved = shutil.copytree(market, shared / "melodic-software")
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = json.loads(known_file.read_text(encoding="utf-8"))
    known["melodic-software"]["installLocation"] = str(moved)
    known_file.write_text(json.dumps(known), encoding="utf-8")
    assert resume_eval.plugin_worktree_hooks(enabled, [], _config()) == before, (
        "the move keeps every hook and pin, so only the folder check sees it"
    )
    with pytest.raises(
        resume_eval.RefusedError, match="is inside --root, --tmpdir or /tmp"
    ):
        guarded(["claude", "-p", "marketplace moved"], str(tmp_path), {})
    assert started == [["claude", "-p", "marketplace in place"]]


def test_an_allow_flag_naming_another_plugin_still_refuses(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    _install(TOOLS, WORKTREE_HOOKS)
    code = _batch(
        tmp_path,
        monkeypatch,
        {SOURCE_CONTROL: True, TOOLS: True},
        "--allow-worktree-hook",
        TOOLS,
    )
    err = _stderr(capsys)
    assert code == 2
    assert f"plugin {SOURCE_CONTROL}: it registers" in err
    assert f"plugin {TOOLS}: it registers" not in err


def test_a_disabled_plugin_with_a_worktree_hook_does_not_refuse(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS, scope="user")
    _install(TOOLS, WORKTREE_HOOKS)
    _install(
        "off-by-default@example", WORKTREE_HOOKS, scope="user", defaultEnabled=False
    )
    code = _batch(tmp_path / "a", monkeypatch, {SOURCE_CONTROL: False, TOOLS: True})
    err = _stderr(capsys)
    assert code == 2 and f"plugin {TOOLS}: it registers" in err
    assert SOURCE_CONTROL not in err and "off-by-default" not in err
    assert _batch(tmp_path / "b", monkeypatch, {TOOLS: True}) == 2
    assert f"plugin {SOURCE_CONTROL}: it registers" in _stderr(capsys)


def test_the_run_settings_override_the_users_and_managed_settings_override_both(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    (_config() / "settings.json").write_text(
        json.dumps({"enabledPlugins": {SOURCE_CONTROL: True}}), encoding="utf-8"
    )
    assert _batch(tmp_path / "a", monkeypatch, {SOURCE_CONTROL: False}) == 0
    assert _batch(tmp_path / "b", monkeypatch, {}) == 2
    assert f"plugin {SOURCE_CONTROL}: it registers" in _stderr(capsys)
    managed = tmp_path / "managed"
    (managed / "managed-settings.d").mkdir(parents=True)
    (managed / "managed-settings.d" / "10-plugins.json").write_text(
        json.dumps({"enabledPlugins": {SOURCE_CONTROL: True}}), encoding="utf-8"
    )
    monkeypatch.setattr(resume_eval, "MANAGED_SETTINGS_DIRS", (managed,))
    assert _batch(tmp_path / "c", monkeypatch, {SOURCE_CONTROL: False}) == 2
    assert f"plugin {SOURCE_CONTROL}: it registers" in _stderr(capsys)


def test_an_allow_flag_for_a_plugin_without_a_worktree_hook_is_an_error(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(GUARDRAILS, OTHER_HOOKS)
    for index, (name, why) in enumerate(
        (
            ("nowhere@example", "this batch loads no plugin of that name"),
            (GUARDRAILS, "it registers neither a WorktreeCreate hook nor a mod"),
        )
    ):
        code = _batch(
            tmp_path / str(index),
            monkeypatch,
            {GUARDRAILS: True},
            "--allow-worktree-hook",
            name,
        )
        assert code == 2
        assert _stderr(capsys) == f"refused: --allow-worktree-hook {name}: {why}\n"


def test_a_plugin_found_only_through_its_marketplace_or_not_at_all(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    market = _marketplace(
        "example",
        [
            {"name": "worktree-tools", "source": "./plugins/worktree-tools"},
            {"name": "bare-name", "source": "bare-name"},
            {
                "name": "entry-hooks",
                "source": "./plugins/entry-hooks",
                "hooks": json.loads(WORKTREE_HOOKS.read_text(encoding="utf-8"))[
                    "hooks"
                ],
            },
            {
                "name": "entry-off",
                "source": "./plugins/entry-off",
                "defaultEnabled": False,
            },
        ],
        pluginRoot="./nested",
    )
    _plugin_folder(
        market / "plugins" / "worktree-tools", "worktree-tools", WORKTREE_HOOKS
    )
    _plugin_folder(market / "nested" / "bare-name", "bare-name", WORKTREE_HOOKS)
    _plugin_folder(market / "plugins" / "entry-hooks", "entry-hooks", OTHER_HOOKS)
    off = _install("entry-off@example", WORKTREE_HOOKS, scope="user")
    enabled = {
        TOOLS: True,
        "bare-name@example": True,
        "entry-hooks@example": True,
        "missing@elsewhere": True,
        "cc-plugin-verbs@builtin": True,
    }
    code = _batch(tmp_path, monkeypatch, enabled)
    err = _stderr(capsys)
    assert code == 2
    for name in (TOOLS, "bare-name@example", "entry-hooks@example"):
        assert f"plugin {name}: it registers" in err
    assert (
        "plugin missing@elsewhere: its hooks cannot be read (ValueError: no install record"
        in err
    )
    assert "builtin" not in err and "entry-off" not in err
    assert off.is_dir()


def test_a_plugin_whose_folder_or_hooks_path_is_bad_cannot_be_read(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    gone = _install(TOOLS, OTHER_HOOKS)
    for each in (
        gone / ".claude-plugin" / "plugin.json",
        gone / "hooks" / "hooks.json",
    ):
        each.unlink()
    for each in (gone / ".claude-plugin", gone / "hooks", gone):
        each.rmdir()
    _install("escapes@example", OTHER_HOOKS, hooks="./../outside.json")
    code = _batch(tmp_path, monkeypatch, {TOOLS: True, "escapes@example": True})
    err = _stderr(capsys)
    assert code == 2
    assert (
        f"plugin {TOOLS}: its hooks cannot be read (ValueError: {gone} is not a folder)"
        in err
    )
    assert (
        "plugin escapes@example: its hooks cannot be read (ValueError: hooks path"
        in err
    )


def test_unreadable_install_records_refuse_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    (_config() / "plugins").mkdir()
    (_config() / "plugins" / "installed_plugins.json").write_text(
        json.dumps({"version": 2, "plugins": {TOOLS: None}}), encoding="utf-8"
    )
    assert _batch(tmp_path, monkeypatch, {}) == 2
    assert "refused: cannot read the installed plugins" in _stderr(capsys)


def test_a_skills_folder_plugin_with_a_worktree_hook_refuses_the_batch(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _plugin_folder(_config() / "skills" / "user-tool", "user-tool", WORKTREE_HOOKS)
    _plugin_folder(
        _config() / "skills" / "quiet-tool",
        "quiet-tool",
        WORKTREE_HOOKS,
        defaultEnabled=False,
    )
    _plugin_folder(
        tmp_path / "base" / ".claude" / "skills" / "repo-tool",
        "repo-tool",
        WORKTREE_HOOKS,
    )
    code = _batch(tmp_path, monkeypatch, {})
    err = _stderr(capsys)
    assert code == 2
    assert "plugin user-tool@skills-dir: it registers" in err
    assert "plugin repo-tool@skills-dir: it registers" in err
    assert "quiet-tool" not in err


@pytest.mark.parametrize(
    "variable",
    [
        "CLAUDE_CODE_PLUGIN_DIRS",
        "CLAUDE_CODE_PLUGIN_CACHE_DIR",
        "CLAUDE_CODE_PLUGIN_SEED_DIR",
    ],
)
@pytest.mark.parametrize("empty", [False, True], ids=["a-folder", "empty"])
def test_plugin_folders_named_in_the_environment_refuse_the_batch_first(
    variable: str, empty: bool, tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    built: list[Path] = []
    monkeypatch.setenv(variable, "" if empty else str(tmp_path / "plugins"))
    assert _batch(tmp_path, monkeypatch, {}, spy=BatchSpy(built=built)) == 2
    assert f"refused: {variable} is set" in _stderr(capsys)
    assert built == [], "refused before the base snapshot is built"


def test_an_unset_plugin_folder_variable_builds_the_base(
    tmp_path: Path, monkeypatch: Any
) -> None:
    built: list[Path] = []
    for variable in resume_eval.PLUGIN_FOLDER_VARIABLES:
        monkeypatch.delenv(variable, raising=False)
    assert _batch(tmp_path, monkeypatch, {}, spy=BatchSpy(built=built)) == 0
    assert built == [tmp_path / "base"], "an unset variable lets the batch build"


def test_child_env_drops_the_plugin_folder_variables() -> None:
    parent = {"PATH": "/usr/bin", "KEPT": "1"}
    parent |= dict.fromkeys(resume_eval.PLUGIN_FOLDER_VARIABLES, "/plugins")
    env = resume_eval.child_env(
        parent,
        tmpdir="/e/t",
        stub_bin="",
        gh_config="/e/gh",
        profiles="/e/profiles",
    )
    assert env["KEPT"] == "1", "other variables pass through"
    assert [name for name in resume_eval.PLUGIN_FOLDER_VARIABLES if name in env] == []


def _tools_hooks() -> Path:
    return (
        (_config() / "plugins" / "cache" / "example" / "worktree-tools" / "1.0.0")
        / "hooks"
        / "hooks.json"
    )


def test_a_claude_call_stops_once_the_loaded_plugins_change(tmp_path: Path) -> None:
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        started.append(cmd)
        return 0, "", ""

    def loaded() -> Any:
        return resume_eval.plugin_worktree_hooks({TOOLS: True}, [], _config())

    _install(TOOLS, OTHER_HOOKS)
    guarded = resume_eval.with_unchanged_plugins(call, loaded, start=loaded())
    guarded(["/opt/claude", "-p", "go"], str(tmp_path), {})
    _tools_hooks().write_bytes(WORKTREE_HOOKS.read_bytes())
    guarded(["/usr/bin/git", "status"], str(tmp_path), {})
    guarded(["/opt/claude", "auth", "status"], str(tmp_path), {})
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["/opt/claude", "-p", "again"], str(tmp_path), {})
    assert started == [
        ["/opt/claude", "-p", "go"],
        ["/usr/bin/git", "status"],
        ["/opt/claude", "auth", "status"],
    ]


def test_the_recheck_compares_with_what_the_batch_checked(tmp_path: Path) -> None:
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        started.append(cmd)
        return 0, "", ""

    def unreadable() -> Any:
        raise ValueError("bad records")

    guarded = resume_eval.with_unchanged_plugins(call, unreadable, start=({}, {}))
    with pytest.raises(resume_eval.PluginsChangedError, match="bad records"):
        guarded(["claude", "-p", "go"], str(tmp_path), {})
    _install(TOOLS, OTHER_HOOKS)
    guarded = resume_eval.with_unchanged_plugins(
        call,
        lambda: resume_eval.plugin_worktree_hooks({TOOLS: True}, [], _config()),
        start=({}, {}),
    )
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "go"], str(tmp_path), {})
    assert started == [], "a refused recheck must stop the claude call before it runs"


def _move_install(key: str, version: str) -> None:
    """Point `key`'s install record at a copy of its folder under `version`, as an update
    that keeps every hook command would."""
    records_file = _config() / "plugins" / "installed_plugins.json"
    records = json.loads(records_file.read_text(encoding="utf-8"))
    (record,) = records["plugins"][key]
    moved = Path(record["installPath"]).parent / version
    shutil.copytree(record["installPath"], moved)
    record.update(installPath=str(moved), version=version)
    records_file.write_text(json.dumps(records), encoding="utf-8")


def _edit_record(key: str, **fields: Any) -> None:
    records_file = _config() / "plugins" / "installed_plugins.json"
    records = json.loads(records_file.read_text(encoding="utf-8"))
    records["plugins"][key][0].update(fields)
    records_file.write_text(json.dumps(records), encoding="utf-8")


def _rechecked(enabled: dict[str, bool]) -> tuple[Any, list[list[str]], Any]:
    """A recheck started on the plugins `enabled` loads now, the calls it let through, and
    the hooks and pins it started with."""
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        started.append(cmd)
        return 0, "", ""

    def loaded() -> Any:
        return resume_eval.plugin_worktree_hooks(enabled, [], _config())

    start = loaded()
    return resume_eval.with_unchanged_plugins(call, loaded, start=start), started, start


def test_a_hooked_plugin_whose_install_moves_mid_batch_stops_the_next_call(
    tmp_path: Path,
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    _install(GUARDRAILS, OTHER_HOOKS)
    enabled = {SOURCE_CONTROL: True, GUARDRAILS: True}
    guarded, started, start = _rechecked(enabled)
    _move_install(GUARDRAILS, "2.0.0")
    guarded(["claude", "-p", "unhooked plugin moved"], str(tmp_path), {})
    _move_install(SOURCE_CONTROL, "2.0.0")
    now = resume_eval.plugin_worktree_hooks(enabled, [], _config())
    assert now[0] == start[0], "the update keeps every hook command"
    with pytest.raises(resume_eval.PluginsChangedError, match=SOURCE_CONTROL):
        guarded(["claude", "-p", "hooked plugin moved"], str(tmp_path), {})
    assert started == [["claude", "-p", "unhooked plugin moved"]]


def _same_hooks(enabled: dict[str, bool], start: Any) -> None:
    now = resume_eval.plugin_worktree_hooks(enabled, [], _config())
    assert now[0] == start[0], "the change keeps every hook command or read error"


def test_a_same_version_reinstall_of_a_hooked_plugin_stops_the_next_call(
    tmp_path: Path,
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    guarded, started, start = _rechecked({SOURCE_CONTROL: True})
    _edit_record(SOURCE_CONTROL, gitCommitSha="0" * 40)
    _same_hooks({SOURCE_CONTROL: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=SOURCE_CONTROL):
        guarded(["claude", "-p", "reinstalled"], str(tmp_path), {})
    assert started == []


def test_a_plugin_with_unreadable_hooks_that_moves_stops_the_next_call(
    tmp_path: Path,
) -> None:
    root = _install(TOOLS, OTHER_HOOKS)
    (root / "hooks" / "hooks.json").write_text("", encoding="utf-8")
    guarded, started, start = _rechecked({TOOLS: True})
    assert isinstance(start[0][TOOLS], str), "the plugin's hooks cannot be read"
    _move_install(TOOLS, "2.0.0")
    now = resume_eval.plugin_worktree_hooks({TOOLS: True}, [], _config())
    assert now[0] == start[0], "the read error names no path, so it stays the same"
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "moved"], str(tmp_path), {})
    assert started == []


def test_a_hooked_marketplace_source_plugin_updated_in_place_stops_the_next_call(
    tmp_path: Path,
) -> None:
    market = _marketplace(
        "example",
        [
            {
                "name": "worktree-tools",
                "source": "./plugins/worktree-tools",
                "version": "1.0.0",
            }
        ],
    )
    root = market / "plugins" / "worktree-tools"
    _plugin_folder(root, "worktree-tools", WORKTREE_HOOKS, version="1.0.0")
    guarded, started, start = _rechecked({TOOLS: True})
    (root / ".claude-plugin" / "plugin.json").write_text(
        json.dumps({"name": "worktree-tools", "version": "1.1.0"}), encoding="utf-8"
    )
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "manifest bumped"], str(tmp_path), {})
    assert started == []
    guarded, started, start = _rechecked({TOOLS: True})
    catalog = market / ".claude-plugin" / "marketplace.json"
    doc = json.loads(catalog.read_text(encoding="utf-8"))
    doc["plugins"][0]["version"] = "1.1.0"
    catalog.write_text(json.dumps(doc), encoding="utf-8")
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "entry bumped"], str(tmp_path), {})
    assert started == []
    guarded, started, start = _rechecked({TOOLS: True})
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = json.loads(known_file.read_text(encoding="utf-8"))
    known["example"]["lastUpdated"] = "2026-12-17T00:00:00.000Z"
    known_file.write_text(json.dumps(known), encoding="utf-8")
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "marketplace updated"], str(tmp_path), {})
    assert started == []
    guarded, started, start = _rechecked({TOOLS: True})
    doc = json.loads(catalog.read_text(encoding="utf-8"))
    doc["plugins"][0]["description"] = "edited without a version bump"
    catalog.write_text(json.dumps(doc), encoding="utf-8")
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "catalog edited"], str(tmp_path), {})
    assert started == []


def test_a_plugin_whose_only_catalog_cannot_be_read_stops_once_it_changes(
    tmp_path: Path,
) -> None:
    market = _marketplace("example", [])
    catalog = market / ".claude-plugin" / "marketplace.json"
    catalog.write_bytes(b"\xef\xbb\xbf" + b'{"plugins": []}')
    guarded, started, start = _rechecked({TOOLS: True})
    assert "BOM" in start[0][TOOLS], "the catalog cannot be read"
    catalog.write_bytes(
        b"\xef\xbb\xbf"
        + json.dumps(
            {"plugins": [{"name": "worktree-tools", "source": "./w"}]}
        ).encode()
    )
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "catalog edited"], str(tmp_path), {})
    assert started == []


def test_an_unreadable_hooks_file_the_marketplace_entry_declares_is_hashed(
    tmp_path: Path,
) -> None:
    market = _marketplace(
        "example",
        [
            {
                "name": "worktree-tools",
                "source": "./plugins/worktree-tools",
                "hooks": "./extra.json",
            }
        ],
    )
    root = _plugin_folder(
        market / "plugins" / "worktree-tools", "worktree-tools", OTHER_HOOKS
    )
    extra = root / "extra.json"
    extra.write_bytes(b"\xef\xbb\xbf" + b'{"hooks": {}}')
    guarded, started, start = _rechecked({TOOLS: True})
    assert "BOM" in start[0][TOOLS], "the entry's hooks file cannot be read"
    extra.write_bytes(b"\xef\xbb\xbf" + WORKTREE_HOOKS.read_bytes())
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "entry hooks file edited"], str(tmp_path), {})
    assert started == []


def test_a_hooks_value_that_is_neither_a_path_nor_a_map_cannot_be_read() -> None:
    _install(TOOLS, OTHER_HOOKS, hooks=[5])
    _install("nulls@example", OTHER_HOOKS, hooks=[None])
    _install(GUARDRAILS, OTHER_HOOKS, hooks=["./hooks/hooks.json"])
    hooks, _ = resume_eval.plugin_worktree_hooks(
        {TOOLS: True, "nulls@example": True, GUARDRAILS: True}, [], _config()
    )
    assert hooks[GUARDRAILS] == [], "a path in a list is read"
    assert str(hooks[TOOLS]).startswith("ValueError"), "a number is not a hooks value"
    assert str(hooks["nulls@example"]).startswith("ValueError"), "null is not one"


def test_a_default_hooks_link_to_a_missing_file_outside_cannot_be_read(
    tmp_path: Path,
) -> None:
    dangling = _install(TOOLS, OTHER_HOOKS)
    (dangling / "hooks" / "hooks.json").unlink()
    (dangling / "hooks" / "hooks.json").symlink_to(tmp_path / "written-later.json")
    absent = _install(GUARDRAILS, OTHER_HOOKS)
    (absent / "hooks" / "hooks.json").unlink()
    (absent / "hooks" / "hooks.json").symlink_to(absent / "hooks" / "later.json")
    hooks, _ = resume_eval.plugin_worktree_hooks(
        {TOOLS: True, GUARDRAILS: True}, [], _config()
    )
    assert hooks[GUARDRAILS] == [], "a link to a missing file inside is no hooks"
    assert str(hooks[TOOLS]).startswith("ValueError"), "a link out is not followed"
    assert "escapes" in hooks[TOOLS]


def test_a_malformed_marketplace_record_refuses_only_its_plugin() -> None:
    _marketplace("example", [])
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = json.loads(known_file.read_text(encoding="utf-8"))
    known["example"]["installLocation"] = 5
    known_file.write_text(json.dumps(known), encoding="utf-8")
    _install(GUARDRAILS, OTHER_HOOKS)
    hooks, pins = resume_eval.plugin_worktree_hooks(
        {TOOLS: True, GUARDRAILS: True}, [], _config()
    )
    assert hooks[GUARDRAILS] == [], "another plugin is still read"
    assert str(hooks[TOOLS]).startswith("TypeError"), "the location is not a path"
    assert pins[TOOLS] == [
        {"marketplace_updated": known["example"]["lastUpdated"], "catalog_sha256": None}
    ]
    problems, _ = resume_eval.worktree_hook_problems(hooks, [])
    assert [p for p in problems if TOOLS in p], "the refusal names the plugin"


def test_a_marketplace_record_that_is_not_an_object_refuses_only_its_plugin() -> None:
    _marketplace("example", [])
    known_file = _config() / "plugins" / "known_marketplaces.json"
    known = json.loads(known_file.read_text(encoding="utf-8"))
    known["example"] = "junk"
    known_file.write_text(json.dumps(known), encoding="utf-8")
    _install(GUARDRAILS, OTHER_HOOKS)
    hooks, pins = resume_eval.plugin_worktree_hooks(
        {TOOLS: True, GUARDRAILS: True}, [], _config()
    )
    assert hooks[GUARDRAILS] == [], "another plugin is still read"
    assert str(hooks[TOOLS]).startswith("AttributeError"), "the record is not an object"
    assert pins[TOOLS] == [{"marketplace_updated": None, "catalog_sha256": None}]


def test_an_installed_unreadable_plugin_stops_once_its_marketplace_entry_changes(
    tmp_path: Path,
) -> None:
    root = _install(TOOLS, OTHER_HOOKS)
    (root / "hooks" / "hooks.json").write_bytes(b"\xef\xbb\xbf" + b'{"hooks": {}}')
    market = _marketplace("example", [{"name": "worktree-tools", "source": "./w"}])
    guarded, started, start = _rechecked({TOOLS: True})
    assert "BOM" in start[0][TOOLS], "the plugin's hooks cannot be read"
    guarded(["claude", "-p", "nothing changed"], str(tmp_path), {})
    assert started == [["claude", "-p", "nothing changed"]], (
        "an unchanged plugin passes"
    )
    catalog = market / ".claude-plugin" / "marketplace.json"
    doc = json.loads(catalog.read_text(encoding="utf-8"))
    doc["plugins"][0]["hooks"] = json.loads(WORKTREE_HOOKS.read_text(encoding="utf-8"))[
        "hooks"
    ]
    catalog.write_text(json.dumps(doc), encoding="utf-8")
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "entry gained a hook"], str(tmp_path), {})
    assert started == [["claude", "-p", "nothing changed"]]


def test_a_default_hooks_file_linked_outside_the_plugin_cannot_be_read(
    tmp_path: Path,
) -> None:
    linked = _install(TOOLS, OTHER_HOOKS)
    outside = tmp_path / "outside-hooks.json"
    outside.write_bytes(WORKTREE_HOOKS.read_bytes())
    (linked / "hooks" / "hooks.json").unlink()
    (linked / "hooks" / "hooks.json").symlink_to(outside)
    inside = _install(GUARDRAILS, OTHER_HOOKS)
    (inside / "hooks" / "other.json").write_bytes(OTHER_HOOKS.read_bytes())
    (inside / "hooks" / "hooks.json").unlink()
    (inside / "hooks" / "hooks.json").symlink_to(inside / "hooks" / "other.json")
    hooks, _ = resume_eval.plugin_worktree_hooks(
        {TOOLS: True, GUARDRAILS: True}, [], _config()
    )
    assert hooks[GUARDRAILS] == [], "a link that stays inside the plugin is read"
    assert isinstance(hooks[TOOLS], str), "a link out of the plugin is not followed"
    assert "escapes" in hooks[TOOLS]


def test_a_declared_hooks_file_that_is_missing_cannot_be_read() -> None:
    declared = _install(TOOLS, OTHER_HOOKS, hooks="./hooks/hooks.json")
    (declared / "hooks" / "hooks.json").unlink()
    undeclared = _install(GUARDRAILS, OTHER_HOOKS)
    (undeclared / "hooks" / "hooks.json").unlink()
    hooks, _ = resume_eval.plugin_worktree_hooks(
        {TOOLS: True, GUARDRAILS: True}, [], _config()
    )
    assert hooks[GUARDRAILS] == [], "no hooks file and none declared: no hooks"
    assert str(hooks[TOOLS]).startswith("FileNotFoundError"), (
        "a declared file is missing"
    )


def test_a_readable_copy_beside_an_unreadable_one_of_the_same_name_is_hashed(
    tmp_path: Path,
) -> None:
    broken = _plugin_folder(
        tmp_path / "a" / "session-flow", "session-flow", OTHER_HOOKS
    )
    (broken / "hooks" / "hooks.json").write_bytes(b"\xef\xbb\xbf" + b'{"hooks": {}}')
    readable = _plugin_folder(
        tmp_path / "b" / "session-flow", "session-flow", OTHER_HOOKS
    )
    copies = [str(broken), str(readable)]
    started: list[list[str]] = []

    def call(cmd: list[str], cwd: str, env: dict[str, str]) -> tuple[int, str, str]:
        _ = (cwd, env)
        started.append(cmd)
        return 0, "", ""

    def loaded() -> Any:
        return resume_eval.plugin_worktree_hooks({}, copies, _config())

    start = loaded()
    assert "BOM" in start[0]["session-flow@inline"], "one copy cannot be read"
    guarded = resume_eval.with_unchanged_plugins(call, loaded, start=start)
    (readable / "hooks" / "hooks.json").write_bytes(WORKTREE_HOOKS.read_bytes())
    assert loaded()[0] == start[0], "the key still reports the same read error"
    with pytest.raises(resume_eval.PluginsChangedError, match="session-flow@inline"):
        guarded(["claude", "-p", "readable copy edited"], str(tmp_path), {})
    assert started == []


def test_an_installed_plugin_whose_marketplace_cannot_be_read_still_moves_visibly(
    tmp_path: Path,
) -> None:
    _install(TOOLS, WORKTREE_HOOKS)
    market = _marketplace("example", [])
    (market / ".claude-plugin" / "marketplace.json").write_text("", encoding="utf-8")
    guarded, started, start = _rechecked({TOOLS: True})
    assert isinstance(start[0][TOOLS], str), "the marketplace catalog cannot be read"
    _move_install(TOOLS, "2.0.0")
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "moved"], str(tmp_path), {})
    assert started == []


def test_each_install_of_a_plugin_is_pinned_by_its_manifest_version() -> None:
    first = _install(TOOLS, OTHER_HOOKS, version="1.0.0")
    (first / "hooks" / "hooks.json").write_text("", encoding="utf-8")
    second = first.parent / "2.0.0"
    _plugin_folder(second, "worktree-tools", OTHER_HOOKS, version="2.0.0")
    records_file = _config() / "plugins" / "installed_plugins.json"
    records = json.loads(records_file.read_text(encoding="utf-8"))
    (record,) = records["plugins"][TOOLS]
    records["plugins"][TOOLS].append({**record, "installPath": str(second)})
    records_file.write_text(json.dumps(records), encoding="utf-8")
    hooks, pins = resume_eval.plugin_worktree_hooks({TOOLS: True}, [], _config())
    assert str(hooks[TOOLS]).startswith("JSONDecodeError"), (
        "the first install's hooks file is empty"
    )
    assert [pin["manifest_version"] for pin in pins[TOOLS]] == ["1.0.0", "2.0.0"]


def test_an_unreadable_plugin_edited_in_place_stops_the_next_call(
    tmp_path: Path,
) -> None:
    root = _install(TOOLS, OTHER_HOOKS)
    hooks_file = root / "hooks" / "hooks.json"
    hooks_file.write_bytes(b"\xef\xbb\xbf" + b'{"hooks": {}}')
    guarded, started, start = _rechecked({TOOLS: True})
    assert "BOM" in start[0][TOOLS], "the hooks file cannot be read"
    hooks_file.write_bytes(b"\xef\xbb\xbf" + WORKTREE_HOOKS.read_bytes())
    _same_hooks({TOOLS: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=TOOLS):
        guarded(["claude", "-p", "hooks file edited"], str(tmp_path), {})
    assert started == []
    escapes = _install("escapes@example", OTHER_HOOKS, hooks="./../outside.json")
    (escapes.parent / "outside.json").write_text('{"hooks": {}}', encoding="utf-8")
    guarded, started, start = _rechecked({"escapes@example": True})
    (pin,) = start[1]["escapes@example"]
    assert pin["hooks_sha256"]["./../outside.json"] is None, "outside the folder"
    manifest = escapes / ".claude-plugin" / "plugin.json"
    doc = json.loads(manifest.read_text(encoding="utf-8"))
    doc["hooks"] = ["./../outside.json", {"WorktreeCreate": []}]
    manifest.write_text(json.dumps(doc), encoding="utf-8")
    _same_hooks({"escapes@example": True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match="escapes@example"):
        guarded(["claude", "-p", "manifest edited"], str(tmp_path), {})
    assert started == []
    folder = _plugin_folder(
        _config() / "skills" / "user-tool", "user-tool", OTHER_HOOKS
    )
    (folder / "hooks" / "hooks.json").write_bytes(b"\xef\xbb\xbf" + b'{"hooks": {}}')
    guarded, started, start = _rechecked({})
    assert "BOM" in start[0]["user-tool@skills-dir"], "the hooks file cannot be read"
    (folder / "hooks" / "hooks.json").write_bytes(
        b"\xef\xbb\xbf" + WORKTREE_HOOKS.read_bytes()
    )
    _same_hooks({}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match="user-tool@skills-dir"):
        guarded(["claude", "-p", "folder plugin edited"], str(tmp_path), {})
    assert started == []


def test_a_hooked_plugin_whose_linked_install_is_retargeted_stops_the_next_call(
    tmp_path: Path,
) -> None:
    root = _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    link = root.parent / "current"
    link.symlink_to(root)
    _edit_record(SOURCE_CONTROL, installPath=str(link))
    guarded, started, start = _rechecked({SOURCE_CONTROL: True})
    shutil.copytree(root, root.parent / "other")
    link.unlink()
    link.symlink_to(root.parent / "other")
    _same_hooks({SOURCE_CONTROL: True}, start)
    with pytest.raises(resume_eval.PluginsChangedError, match=SOURCE_CONTROL):
        guarded(["claude", "-p", "relinked"], str(tmp_path), {})
    assert started == []


def test_a_skills_folder_plugin_is_pinned_by_its_folder_and_manifest_version() -> None:
    root = _plugin_folder(
        _config() / "skills" / "user-tool", "user-tool", WORKTREE_HOOKS, version="2.3.0"
    )
    _, pins = resume_eval.plugin_worktree_hooks({}, [], _config())
    assert pins["user-tool@skills-dir"] == [
        {
            "path": str(root.resolve()),
            "version": None,
            "commit": None,
            "manifest_version": "2.3.0",
        }
    ]


def test_a_batch_whose_plugins_change_mid_run_stops_refused(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(TOOLS, OTHER_HOOKS)

    def run_once(spec: resume_eval.RunSpec) -> Any:
        return spec.cfg.call(["claude", "-p", "go"], str(tmp_path), {})

    def changing_jobs(_jobs: Any, runner: Any, *_args: Any, **_kwargs: Any) -> int:
        _tools_hooks().write_bytes(WORKTREE_HOOKS.read_bytes())
        runner(None, None, None, None, None)
        return 0

    monkeypatch.setattr(resume_eval, "run_once", run_once)

    code = _batch(
        tmp_path, monkeypatch, {TOOLS: True}, spy=BatchSpy(jobs=changing_jobs)
    )
    assert code == 2
    assert "refused: the plugins a run loads changed since the batch started" in (
        _stderr(capsys)
    )


def test_a_batch_whose_plugins_change_after_the_check_stops_refused(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(TOOLS, OTHER_HOOKS)
    calls: list[list[str]] = []

    def run_once(spec: resume_eval.RunSpec) -> Any:
        result = spec.cfg.call(["claude", "-p", "go"], str(tmp_path), {})
        calls.append(["claude", "-p", "go"])
        return result

    def one_call(_jobs: Any, runner: Any, *_args: Any, **_kwargs: Any) -> int:
        runner(None, None, None, None, None)
        return 0

    monkeypatch.setattr(resume_eval, "run_once", run_once)
    assert (
        _batch(tmp_path / "a", monkeypatch, {TOOLS: True}, spy=BatchSpy(jobs=one_call))
        == 0
    ), _stderr(capsys)
    assert calls == [["claude", "-p", "go"]]
    checked = resume_eval.worktree_hook_problems

    def check_then_change(*args: Any) -> Any:
        result = checked(*args)
        _tools_hooks().write_bytes(WORKTREE_HOOKS.read_bytes())
        return result

    monkeypatch.setattr(resume_eval, "worktree_hook_problems", check_then_change)
    assert (
        _batch(tmp_path / "b", monkeypatch, {TOOLS: True}, spy=BatchSpy(jobs=one_call))
        == 2
    )
    err = _stderr(capsys)
    assert (
        f"refused: the plugins a run loads changed since the batch started: {TOOLS}"
        in err
    )
    assert calls == [["claude", "-p", "go"]], "the refused call must not have run"


def test_a_hidden_managed_drop_in_enables_nothing(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    managed = tmp_path / "managed"
    (managed / "managed-settings.d").mkdir(parents=True)
    monkeypatch.setattr(resume_eval, "MANAGED_SETTINGS_DIRS", (managed,))
    enables = json.dumps({"enabledPlugins": {SOURCE_CONTROL: True}})
    hidden = managed / "managed-settings.d" / ".10-plugins.json"
    hidden.write_text(enables, encoding="utf-8")
    assert _batch(tmp_path / "a", monkeypatch, {SOURCE_CONTROL: False}) == 0, _stderr(
        capsys
    )
    hidden.rename(managed / "managed-settings.d" / "10-plugins.json")
    assert _batch(tmp_path / "b", monkeypatch, {SOURCE_CONTROL: False}) == 2
    assert f"plugin {SOURCE_CONTROL}: it registers" in _stderr(capsys)


def test_a_skills_folder_plugin_enabled_by_name_or_a_managed_false_is_read(
    tmp_path: Path, monkeypatch: Any, capsys: Any
) -> None:
    _plugin_folder(
        _config() / "skills" / "user-tool",
        "user-tool",
        WORKTREE_HOOKS,
        defaultEnabled=False,
    )
    assert _batch(tmp_path / "off", monkeypatch, {}) == 0, _stderr(capsys)
    assert _batch(tmp_path / "a", monkeypatch, {"user-tool@skills-dir": True}) == 2
    assert "plugin user-tool@skills-dir: it registers" in _stderr(capsys)
    (_config() / "skills" / "user-tool" / "hooks" / "hooks.json").write_bytes(
        OTHER_HOOKS.read_bytes()
    )
    _install(SOURCE_CONTROL, WORKTREE_HOOKS)
    managed = tmp_path / "managed"
    managed.mkdir()
    (managed / "managed-settings.json").write_text(
        json.dumps({"enabledPlugins": {SOURCE_CONTROL: False}}), encoding="utf-8"
    )
    monkeypatch.setattr(resume_eval, "MANAGED_SETTINGS_DIRS", (managed,))
    enabled = {SOURCE_CONTROL: True, "user-tool@skills-dir": True}
    assert _batch(tmp_path / "b", monkeypatch, enabled) == 2
    err = _stderr(capsys)
    assert f"plugin {SOURCE_CONTROL}: it registers" in err
    assert "user-tool" not in err, "a skills-folder plugin without the hook passes"
