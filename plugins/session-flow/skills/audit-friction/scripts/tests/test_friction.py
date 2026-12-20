# test-scope: plugins/session-flow/.claude-plugin/plugin.json plugins/session-flow/skills/audit-friction/scripts/tests/fixtures/*

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import pytest

SCRIPTS = Path(__file__).resolve().parents[1]
COLLECT = SCRIPTS.parents[2] / "scripts" / "collect.py"
FIXTURES = Path(__file__).resolve().parent / "fixtures" / "friction"
sys.path.insert(0, str(COLLECT.parent))

import session_record  # noqa: E402  (beside collect.py)
import transcript_sources  # noqa: E402  (beside collect.py)

WINDOW = ("--since", "2026-09-01", "--until", "2026-09-30")
HOOK_KEY = (
    "denied/hook/shellguard/BLOCKED: file write through the shell. Use the Write tool."
)
LOCK = ("--lock-name", f"claude-transcript-run.t-{uuid.uuid4().hex[:16]}")


def locked(args: tuple[str, ...]) -> tuple[str, ...]:
    """`args` with `LOCK` after a `collect` or `mine` subcommand, the two that read transcripts."""
    return (
        (args[0], *LOCK, *args[1:]) if args[:1] in (("collect",), ("mine",)) else args
    )


def run(
    script: Path, *args: str, config: Path | None = None
) -> subprocess.CompletedProcess[str]:
    env = dict(os.environ)
    if config is not None:
        env["CLAUDE_CONFIG_DIR"] = str(config)
    return subprocess.run(
        [sys.executable, str(script), *locked(args)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=120,
        env=env,
    )


def friction(*args: str) -> subprocess.CompletedProcess[str]:
    return run(SCRIPTS / "friction.py", *args)


STUB_MACHINE = (
    "import getpass, runpy, socket, sys; socket.gethostname = lambda: 'host-q'; getpass.getuser = lambda: 'user-q'; "
    "sys.argv = sys.argv[1:]; runpy.run_path(sys.argv[0], run_name='__main__')"
)


def friction_published(tmp_path: Path, *args: str) -> subprocess.CompletedProcess[str]:
    """friction.py with this machine named host-q and user-q, and one source, host-a, whose config dir is tmp_path."""
    sources = tmp_path / "sources.json"
    sources.write_text(
        json.dumps(
            {
                "schema": "transcript-sources/v1",
                "sources": [
                    {
                        "name": "host-a-wsl",
                        "host": "host-a",
                        "platform": "wsl",
                        "config_dir": str(tmp_path),
                    },
                    {
                        "name": "host-b-wsl",
                        "host": "host-b",
                        "platform": "wsl",
                        "config_dir": "/srv/user-b/.claude",
                        "via": ["ssh", "host-b"],
                    },
                ],
            }
        ),
        encoding="utf-8",
    )
    return subprocess.run(
        [
            sys.executable,
            "-c",
            STUB_MACHINE,
            str(SCRIPTS / "friction.py"),
            *locked(args),
            "--sources-file",
            str(sources),
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=120,
    )


def data_of(result: subprocess.CompletedProcess[str]) -> dict[str, Any]:
    return json.loads(result.stdout)["data"]


def copy_projects(dest: Path, tmp_path: Path, *projects: str) -> Path:
    for name in projects:
        shutil.copytree(FIXTURES / name, dest / name)
        cwd = tmp_path / "work" / {"proj-f": "alpha", "proj-g": "beta"}[name]
        cwd.mkdir(parents=True, exist_ok=True)
        for path in (dest / name).rglob("*.jsonl"):
            path.write_text(
                path.read_text(encoding="utf-8").replace("__CWD__", cwd.as_posix()),
                encoding="utf-8",
                newline="\n",
            )
    return dest


@pytest.fixture
def store(tmp_path: Path) -> Path:
    root = copy_projects(tmp_path / "projects", tmp_path, "proj-f", "proj-g")
    data_dir = tmp_path / "data"
    done = run(COLLECT, "collect", "--data-dir", str(data_dir), config=root.parent)
    assert done.returncode == 0, done.stdout + done.stderr
    return data_dir


def stored(data_dir: Path, session: str) -> dict:
    path = next(
        (data_dir / "audit-sessions" / "store" / "v2").glob(f"*/p-*/{session}.json")
    )
    return json.loads(path.read_text(encoding="utf-8"))


def test_collect_writes_the_friction_block(store):
    block = stored(store, "sess-f1")["friction"]
    assert block["counts"] == {
        "main": {
            "denied/classifier/Git Destructive": 1,
            HOOK_KEY: 1,
            "prompt-approved": 1,
            "agent-ask/approve": 1,
            "handoff/other": 1,
            "user-command": 1,
            "correction": 1,
            "interrupt": 1,
        },
        "sub": {"denied/rule/rule": 1, "denied/classifier/Self-Modification": 1},
    }
    assert block["perf"] == {
        "tool_waits_gt5m": 1,
        "polling_calls": 1,
        "ci_wait_calls": 1,
        "merge_conflicts": 0,
        "max_tool_wait_s": 400,
    }
    assert block["events_dropped"] == 0
    first = block["events"][0]
    assert (
        first["kind"],
        first["cause"],
        first["tool"],
        first["shape"],
        first["flags"],
        first["no_prompt_host"],
    ) == (
        "denied",
        "classifier",
        "Bash",
        "git push",
        ["cd-prefix"],
        False,
    )
    sub = [e for e in block["events"] if e["side"] == "sub"]
    assert [(e["agent"], e["cause"]) for e in sub] == [
        ("general-purpose", "rule"),
        ("general-purpose", "classifier"),
    ]
    assert "claude-config" in sub[1]["flags"]


def test_headless_result_denials_count_once_per_call(store):
    block = stored(store, "sess-f2")["friction"]
    assert block["counts"] == {"main": {"denied/rule/rule": 2}, "sub": {}}
    assert {e["source"] for e in block["events"]} == {"config", "result"}
    assert all(e["no_prompt_host"] for e in block["events"])


def test_mine_scopes_to_the_window_and_hints_classes(store):
    result = friction("mine", "--data-dir", str(store), *WINDOW)
    assert result.returncode == 0, result.stdout + result.stderr
    data = data_of(result)
    assert data["sessions"] == 2
    assert data["session_classes"] == {"interactive": 1, "automated": 1}
    assert data["active_hours"] == 0.25
    rows = {(r["side"], r["key"]): r for r in data["rows"]}
    assert (
        rows[("main", "denied/rule/rule")]["count"],
        rows[("main", "denied/rule/rule")]["sessions"],
    ) == (2, 1)
    assert rows[("main", "prompt-approved")]["per_active_hour"] == 4.0
    assert data["class_totals"] == {"D": 7, "C": 1, "B": 2, "A": 2}
    assert len(data["events"]) == 12


def test_mine_tallies_the_next_tool_after_a_hook_block(store):
    data = data_of(friction("mine", "--data-dir", str(store), *WINDOW))
    rows = {(r["side"], r["key"]): r for r in data["rows"]}
    tally = rows[("main", HOOK_KEY)]["next_tool"]
    assert sum(t["count"] for t in tally.values()) == 1
    assert all(
        t["ok"] + t["failed"] + t["unknown"] == t["count"] for t in tally.values()
    )
    assert "next_tool" not in rows[("main", "denied/rule/rule")]
    markdown = friction(
        "mine", "--data-dir", str(store), *WINDOW, "--format", "md"
    ).stdout
    assert "Next tool after a hook-block denial" in markdown


def test_aggregate_groups_next_tools_per_key_and_side():
    import importlib.util

    spec = importlib.util.spec_from_file_location(
        "friction_under_test", SCRIPTS / "friction.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    def event(side: str, next_tool: str | None, next_ok: bool | None) -> dict:
        return {
            "kind": "denied",
            "side": side,
            "cause": "hook",
            "key": "denied/hook/g/BLOCKED",
            "next_tool": next_tool,
            "next_ok": next_ok,
        }

    record = {
        "session_id": "s",
        "friction": {
            "counts": {
                "main": {"denied/hook/g/BLOCKED": 3},
                "sub": {"denied/hook/g/BLOCKED": 1},
            },
            "events": [
                event("main", "Write", True),
                event("main", "Bash", False),
                event("main", None, None),
                event("sub", "Edit", True),
            ],
        },
    }
    rows = {(r["side"], r["key"]): r for r in module.aggregate([record])["rows"]}
    assert rows[("main", "denied/hook/g/BLOCKED")]["next_tool"] == {
        "Write": {"count": 1, "ok": 1, "failed": 0, "unknown": 0},
        "Bash": {"count": 1, "ok": 0, "failed": 1, "unknown": 0},
        "none": {"count": 1, "ok": 0, "failed": 0, "unknown": 1},
    }
    assert list(rows[("sub", "denied/hook/g/BLOCKED")]["next_tool"]) == ["Edit"]


def load_friction_module() -> Any:
    import importlib.util

    spec = importlib.util.spec_from_file_location(
        "friction_under_test", SCRIPTS / "friction.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def priority_record(
    session_id: str, entrypoint: str, active_s: int, counts: dict
) -> dict:
    return {
        "session_id": session_id,
        "entrypoints": [entrypoint],
        "time": {"active_s": active_s},
        "friction": {"counts": counts},
    }


def test_priority_doubles_subagent_and_automated_majority_keys_once():
    module = load_friction_module()
    records = [
        priority_record(
            "s-1",
            "cli",
            3600,
            {"main": {"p": 1, "a": 1}, "sub": {"s": 3, "b": 1}},
        ),
        priority_record(
            "s-2", "cli", 3600, {"main": {"p": 3, "a": 1, "m": 3}, "sub": {"b": 1}}
        ),
        priority_record(
            "s-3", "sdk-cli", 0, {"main": {"a": 2, "m": 1}, "sub": {"b": 2}}
        ),
    ]
    rows = {(r["side"], r["key"]): r for r in module.aggregate(records)["rows"]}
    got = {k: (r["automated_count"], r["priority"]) for k, r in rows.items()}
    assert got[("main", "p")] == (0, 4.0), (
        "main/p: 4 events over 2 active hours in 2 interactive sessions, 2/h x 2, not doubled"
    )
    assert got[("sub", "s")] == (0, 3.0), (
        "sub/s: 3 events, 1 session, 1.5/h x 1, doubled for the subagent side"
    )
    assert got[("main", "a")] == (2, 12.0), (
        "main/a: 4 events, 2 automated (half), 2/h x 3 sessions, doubled"
    )
    assert got[("main", "m")] == (1, 4.0), (
        "main/m: 4 events, 1 automated (under half), 2/h x 2 sessions, not doubled"
    )
    assert got[("sub", "b")] == (2, 12.0), (
        "sub/b: subagent side and half automated, 2/h x 3 sessions, doubled once not twice"
    )


def test_priority_is_zero_without_active_hours():
    module = load_friction_module()
    (row,) = module.aggregate(
        [priority_record("s-1", "sdk-cli", 0, {"sub": {"x": 5}})]
    )["rows"]
    assert (row["per_active_hour"], row["priority"]) == (None, 0), (
        "no active time gives no rate and a zero priority"
    )


def test_mine_project_and_session_filters(store):
    by_project = data_of(
        friction(
            "mine",
            "--data-dir",
            str(store),
            "--since",
            "2026-07-01",
            "--project",
            "beta",
        )
    )
    assert by_project["sessions"] == 1
    assert [(r["key"], r["count"]) for r in by_project["rows"]] == [
        ("prompt-approved", 1)
    ]
    by_session = data_of(
        friction("mine", "--data-dir", str(store), *WINDOW, "--session", "sess-f2")
    )
    assert by_session["sessions"] == 1


def test_mine_reports_the_stop_hook_wait_beside_the_parallel_sum(store):
    args = (
        "mine",
        "--data-dir",
        str(store),
        "--since",
        "2026-07-01",
        "--project",
        "beta",
    )
    perf = data_of(friction(*args))["perf"]
    assert (perf["stop_hook_wait_ms"], perf["stop_hook_ms"]) == (500, 650)
    markdown = friction(*args, "--format", "md").stdout
    assert "Stop-hook wait: 500 ms" in markdown
    assert "parallel hook time, every hook's duration summed: 650 ms" in markdown
    assert markdown.index("Stop-hook wait") < markdown.index("Perf: ")


def test_mine_without_a_store_is_an_error(tmp_path):
    result = friction("mine", "--data-dir", str(tmp_path / "empty"))
    assert result.returncode == 2
    assert json.loads(result.stdout)["status"] == "error"


def test_source_dirs_collect_into_the_one_store_as_their_own_source(tmp_path):
    machine = copy_projects(tmp_path / "machine" / "projects", tmp_path, "proj-g")
    extra = copy_projects(tmp_path / "extra" / "projects", tmp_path, "proj-f")
    data_dir = tmp_path / "data"
    assert (
        run(
            COLLECT, "collect", "--data-dir", str(data_dir), config=machine.parent
        ).returncode
        == 0
    )
    data = data_of(
        friction(
            "mine",
            "--data-dir",
            str(data_dir),
            "--since",
            "2026-07-01",
            "--source",
            str(extra),
        )
    )
    assert data["sessions"] == 3
    assert data["sources"][0]["status"] == "pass"
    store = data_dir / "audit-sessions" / "store" / "v2"
    assert len(list((store / "local").glob("p-*/*.json"))) == 1
    assert len(list((store / data["sources"][0]["name"]).glob("p-*/*.json"))) == 2


def test_source_collect_uses_the_given_excerpt_limits(tmp_path):
    machine = copy_projects(tmp_path / "machine" / "projects", tmp_path, "proj-g")
    extra = copy_projects(tmp_path / "extra" / "projects", tmp_path, "proj-f")
    data_dir = tmp_path / "data"
    assert (
        run(
            COLLECT, "collect", "--data-dir", str(data_dir), config=machine.parent
        ).returncode
        == 0
    )
    data = data_of(
        friction(
            "mine",
            "--data-dir",
            str(data_dir),
            "--since",
            "2026-07-01",
            "--source",
            str(extra),
            "--excerpt-chars",
            "0",
            "--excerpt-words",
            "5",
        )
    )
    assert data["sources"][0]["status"] == "pass"
    assert stored(data_dir, "sess-f1")["excerpt_limits"] == {"chars": 0, "words": 5}


def test_source_without_a_projects_directory_is_an_error(store, tmp_path):
    empty = tmp_path / "empty"
    empty.mkdir()
    result = friction("mine", "--data-dir", str(store), "--source", str(empty))
    assert (result.returncode, json.loads(result.stdout)["status"]) == (2, "error")


def test_header_gaps_and_stale(store, tmp_path):
    """An older collection left host-b-wsl a gap and read host-a-wsl 20 days ago: both reach the header, which names the latest record."""
    finished = (datetime.now(timezone.utc) - timedelta(days=20)).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )
    retry = [
        "python3",
        "/srv/plugin/scripts/collect.py",
        "collect",
        "--data-dir",
        "/srv/data",
        "--source",
        "host-b-wsl",
    ]
    diagnostics = (
        store
        / "audit-sessions"
        / "store"
        / "v2"
        / transcript_sources.DIAGNOSTICS_DIR
        / "zz-seeded.json"
    )
    diagnostics.write_text(
        json.dumps(
            {
                "schema": "transcript-run.diagnostics/v1",
                "kind": "ingest",
                "started_at": finished,
                "finished_at": finished,
                "sources": [
                    {"name": "host-a-wsl", "gaps": 0, "cleanup_period_days": 30},
                    {"name": "host-b-wsl", "gaps": 1, "cleanup_period_days": 30},
                ],
                "gaps": [
                    {
                        "source": "host-b-wsl",
                        "kind": "unreachable",
                        "detail": "ssh exited 255",
                        "holder_pid": None,
                        "retry_argv": retry,
                    }
                ],
            }
        ),
        encoding="utf-8",
    )
    sources = tmp_path / "sources.json"
    sources.write_text(
        json.dumps(
            {
                "schema": "transcript-sources/v1",
                "sources": [
                    {
                        "name": "host-a-wsl",
                        "host": "host-a",
                        "platform": "wsl",
                        "config_dir": "/srv/user-a/.claude",
                    },
                    {
                        "name": "host-b-wsl",
                        "host": "host-b",
                        "platform": "wsl",
                        "config_dir": "/srv/user-b/.claude",
                        "via": ["ssh", "host-b"],
                    },
                ],
            }
        ),
        encoding="utf-8",
    )
    collected = next(
        path for path in diagnostics.parent.glob("*.json") if path != diagnostics
    )
    data = data_of(
        friction(
            "mine", "--data-dir", str(store), *WINDOW, "--sources-file", str(sources)
        )
    )
    assert data["header"] == [
        "Gap: host-b-wsl unreachable: ssh exited 255. Retry: " + " ".join(retry),
        f"Stale: host-a-wsl was last collected without a gap at {finished}, past half its cleanupPeriodDays of 30.",
        "Stale: host-b-wsl has no collection without a gap in the retained diagnostics.",
        f"Diagnostics: {collected}",
    ]
    markdown = friction_published(
        tmp_path, "mine", "--data-dir", str(store), *WINDOW, "--format", "md"
    ).stdout
    assert "- Stale: " in markdown


def test_mine_after_a_clean_collect_has_no_header(store):
    data = data_of(friction("mine", "--data-dir", str(store), *WINDOW))
    assert (data["header"], data["warnings"]) == ([], [])
    assert len(data["projects_roots"]) == 1


def test_mine_source_config_dir_reports_projects_subdir(store, tmp_path):
    cfg = tmp_path / "extra-claude"
    (cfg / "projects" / "demo").mkdir(parents=True)
    data = data_of(
        friction(
            "mine",
            "--data-dir",
            str(store),
            "--source",
            str(cfg),
            *WINDOW,
        )
    )
    assert {"root": str(cfg / "projects"), "via": "--source"} in data["projects_roots"]


def test_wsl_automount_root_reads_wsl_conf(tmp_path):
    conf = tmp_path / "wsl.conf"
    conf.write_text('[automount]\nroot = "/win/"\n', encoding="utf-8")
    assert session_record.wsl_automount_root(str(conf)) == "/win/"
    conf.write_text("[network]\nhostname = box\n", encoding="utf-8")
    assert session_record.wsl_automount_root(str(conf)) == "/mnt/"
    conf.write_text("root = /win/\n", encoding="utf-8")
    assert session_record.wsl_automount_root(str(conf)) == "/mnt/"
    assert session_record.wsl_automount_root(str(tmp_path / "missing.conf")) == "/mnt/"


MERGE = """CAVEAT: synthetic
effective allow scopes=user precedence_basis=uncontested Bash(gh run watch *)
effective ask scopes=project precedence_basis=uncontested Bash(rm -rf *)
effective deny scopes=user precedence_basis=evaluation-order Bash(git branch -D *)
inert allow scopes=user outranked_by=deny Bash(git branch -D *)
"""


def test_cause_maps_events_to_rules(store, tmp_path):
    mined = tmp_path / "friction.json"
    assert (
        friction(
            "mine", "--data-dir", str(store), *WINDOW, "--out", str(mined)
        ).returncode
        == 0
    )
    merge = tmp_path / "merge.txt"
    merge.write_text(MERGE, encoding="utf-8")
    result = friction("cause", "--friction", str(mined), "--merge", str(merge))
    assert result.returncode == 0, result.stdout
    data = data_of(result)
    assert data["rules_read"] == 3
    hints = {(g["shape"], g["hint"]) for g in data["groups"]}
    assert hints == {
        ("git push", "classifier"),
        ("cat", "hook"),
        ("npm test", "no-allow-rule"),
        ("git branch", "deny-rule"),
        ("Edit .json", "classifier"),
        ("rm", "ask-without-prompt-host"),
        ("git push", "rule-unmatched"),
    }
    deny = next(g for g in data["groups"] if g["hint"] == "deny-rule")
    assert deny["rules"] == [
        {"kind": "deny", "rule": "Bash(git branch -D *)", "scopes": "user"}
    ]


def test_cause_hint_names_an_observer_flag_not_an_unmatched_rule():
    friction_module = load_friction_module()
    assert (
        friction_module.cause_hint({"kind": "denied", "cause": "observer"}, [])
        == "observer"
    )


def test_cause_hint_names_a_cancelled_call_a_person_interruption():
    friction_module = load_friction_module()
    assert (
        friction_module.cause_hint({"kind": "denied", "cause": "cancelled"}, [])
        == "person-interrupted"
    )


@pytest.mark.parametrize(
    ("reason_code", "flags", "matched", "expected"),
    [
        ("hook:PreToolUse", ["cd-prefix"], [], "hook-ask"),
        ("hook:PermissionRequest", [], [{"kind": "allow"}], "hook-ask"),
        ("safetyCheck", ["compound"], [], "safety-check"),
        ("workingDir", [], [], "outside-working-dirs"),
        ("classifier:ask", [], [], "classifier-ask"),
        ("rule:ask", [], [], "ask-rule"),
        (None, ["cd-prefix"], [], "shape-defeats-prefix-rules"),
        (None, [], [], "no-allow-rule"),
        (None, [], [{"kind": "allow"}], "allow-rule-now-matches"),
        (None, [], [{"kind": "ask"}], "ask-rule"),
    ],
)
def test_cause_hint_classifies_prompt_approved_reason_codes(
    reason_code: str | None,
    flags: list[str],
    matched: list[dict[str, Any]],
    expected: str,
) -> None:
    friction_module = load_friction_module()
    event: dict[str, Any] = {"kind": "prompt-approved", "flags": flags}
    assert (
        friction_module.cause_hint(event, matched, reason_code=reason_code) == expected
    )


def test_cause_groups_hook_ask_prompts_by_asking_hook_name(tmp_path: Path) -> None:
    mined = tmp_path / "friction.json"
    mined.write_text(
        json.dumps(
            {
                "schema": "audit-friction.mine/v1",
                "data": {
                    "events": [
                        {
                            "session_id": "s1",
                            "side": "main",
                            "kind": "prompt-approved",
                            "tool": "Bash",
                            "shape": "git push",
                            "flags": ["cd-prefix"],
                            "reason_code": "hook:PreToolUse",
                            "hook": "guardrails",
                        },
                        {
                            "session_id": "s2",
                            "side": "main",
                            "kind": "prompt-approved",
                            "tool": "Bash",
                            "shape": "git push",
                            "flags": ["cd-prefix"],
                            "reason_code": "hook:PreToolUse",
                            "hook": "disk-hygiene",
                        },
                        {
                            "session_id": "s3",
                            "side": "main",
                            "kind": "prompt-approved",
                            "tool": "Bash",
                            "shape": "git push",
                            "flags": ["cd-prefix"],
                        },
                    ]
                },
            }
        ),
        encoding="utf-8",
    )
    result = friction("cause", "--friction", str(mined))
    assert result.returncode == 1, result.stdout + result.stderr
    groups: list[dict[str, Any]] = data_of(result)["groups"]
    got = {(g["hint"], g["reason_or_hook"], g["count"]) for g in groups}
    assert got == {
        ("hook-ask", "guardrails", 1),
        ("hook-ask", "disk-hygiene", 1),
        ("shape-defeats-prefix-rules", None, 1),
    }


def test_aggregate_sums_rate_limit_stops_beside_usage_limit_notices() -> None:
    module = load_friction_module()
    records: list[dict[str, Any]] = [
        {
            "session_id": "s1",
            "rate_limit": {
                "types": {"five_hour": 2, "seven_day": 1},
                "usage_limit_notices": 1,
            },
        },
        {"session_id": "s2"},
    ]
    perf: dict[str, int] = module.aggregate(records)["perf"]
    assert perf["rate_limit_stops"] == 3
    assert perf["usage_limit_notices"] == 1


def test_mine_by_start_partitions_adjacent_windows_without_double_counting(
    tmp_path: Path,
) -> None:
    data_dir = tmp_path / "data"
    proj_dir = data_dir / "audit-sessions" / "store" / "v2" / "local" / "p-demo"
    proj_dir.mkdir(parents=True)
    for sid, start, end in (
        ("s-span", "2026-09-07T23:00:00Z", "2026-09-08T01:00:00Z"),
        ("s-boundary", "2026-09-08T00:00:00Z", "2026-09-08T00:30:00Z"),
        ("s-nostart", None, "2026-09-08T02:00:00Z"),
    ):
        (proj_dir / f"{sid}.json").write_text(
            json.dumps(
                {
                    "schema": "session-record/v2",
                    "session_id": sid,
                    "time": {"start": start, "end": end, "active_s": 600},
                    "friction": {
                        "counts": {"main": {"prompt-approved": 1}},
                        "events": [
                            {
                                "kind": "prompt-approved",
                                "side": "main",
                                "tool": "Bash",
                                "shape": "npm test",
                                "flags": [],
                            }
                        ],
                    },
                }
            ),
            encoding="utf-8",
        )
    w1_default = data_of(
        friction(
            "mine",
            "--data-dir",
            str(data_dir),
            "--since",
            "2026-09-01",
            "--until",
            "2026-09-07",
        )
    )
    w2_default = data_of(
        friction(
            "mine",
            "--data-dir",
            str(data_dir),
            "--since",
            "2026-09-08",
            "--until",
            "2026-09-14",
        )
    )
    assert (w1_default["sessions"], w2_default["sessions"]) == (2, 3)

    w1_by_start = data_of(
        friction(
            "mine",
            "--data-dir",
            str(data_dir),
            "--since",
            "2026-09-01",
            "--until",
            "2026-09-07",
            "--by-start",
        )
    )
    w2_by_start = data_of(
        friction(
            "mine",
            "--data-dir",
            str(data_dir),
            "--since",
            "2026-09-08",
            "--until",
            "2026-09-14",
            "--by-start",
        )
    )
    assert (w1_by_start["sessions"], w2_by_start["sessions"]) == (1, 1)
    assert [e["session_id"] for e in w1_by_start["events"]] == ["s-span"]
    assert [e["session_id"] for e in w2_by_start["events"]] == ["s-boundary"]


def test_cause_without_merge_input_warns(store, tmp_path):
    mined = tmp_path / "friction.json"
    friction("mine", "--data-dir", str(store), *WINDOW, "--out", str(mined))
    result = friction("cause", "--friction", str(mined))
    assert result.returncode == 1
    assert data_of(result)["rules_read"] == 0


def test_estimate_sizes_each_mode(tmp_path):
    claims = (
        [{"id": f"c{i}", "type": "fact", "consequential": True} for i in range(9)]
        + [
            {"id": f"r{i}", "type": "recommendation", "consequential": True}
            for i in range(4)
        ]
        + [
            {"id": f"n{i}", "type": "specific", "consequential": False}
            for i in range(10)
        ]
        + [
            {"id": f"m{i}", "type": "recommendation", "consequential": False}
            for i in range(2)
        ]
    )
    inventory = tmp_path / "inventory.json"
    inventory.write_text(json.dumps({"claims": claims}), encoding="utf-8")
    data = data_of(friction("estimate", "--inventory", str(inventory), "--probes", "3"))
    assert (data["claims"], data["consequential"]) == (25, 13)
    assert data["modes"]["probes"] == {
        "claims_checked": 0,
        "verifier_agents": 0,
        "waves": 0,
        "probe_cases": 3,
        "tokens": [18_000, 27_000],
        "minutes": [9, 15],
    }
    assert data["modes"]["consequential"] == {
        "claims_checked": 13,
        "verifier_agents": 4,
        "waves": 1,
        "probe_cases": 3,
        "tokens": [738_000, 847_000],
        "minutes": [36, 54],
    }
    assert data["modes"]["full"] == {
        "claims_checked": 25,
        "verifier_agents": 5,
        "waves": 1,
        "probe_cases": 3,
        "tokens": [838_000, 972_000],
        "minutes": [36, 54],
    }
    md = friction(
        "estimate", "--inventory", str(inventory), "--probes", "3", "--format", "md"
    ).stdout
    assert "| consequential | 13 | 4 | 1 | 3 | 0.74M-0.85M | 36-54 min |" in md


def test_estimate_ranges_hold_the_measured_run(tmp_path):
    claims = [{"id": f"c{i}", "type": "fact"} for i in range(32 * 12 - 16 * 3)]
    claims += [{"id": f"r{i}", "type": "recommendation"} for i in range(16 * 3)]
    inventory = tmp_path / "inventory.json"
    inventory.write_text(json.dumps({"claims": claims}), encoding="utf-8")
    full = data_of(friction("estimate", "--inventory", str(inventory)))["modes"]["full"]
    assert (full["verifier_agents"], full["waves"]) == (48, 6)
    assert full["tokens"][0] <= 5_530_000 <= full["tokens"][1]
    assert full["minutes"][0] <= 119 <= full["minutes"][1]
    probes = data_of(
        friction("estimate", "--inventory", str(inventory), "--probes", "17")
    )["modes"]["probes"]
    assert probes["tokens"][0] <= 120_000 <= probes["tokens"][1]
    assert probes["minutes"][0] <= 64 <= probes["minutes"][1]


def payload(rows: list[tuple[str, str, float]], sessions: int, since: str) -> dict:
    return {
        "schema": "audit-friction.mine/v1",
        "data": {
            "window": {"since": since, "until": since},
            "sessions": sessions,
            "rows": [
                {"side": s, "key": k, "count": 1, "per_session": r} for s, k, r in rows
            ],
        },
    }


def test_diff_reports_fewer_gone_new_and_same(tmp_path):
    baseline, current = tmp_path / "before.json", tmp_path / "after.json"
    baseline.write_text(
        json.dumps(
            payload(
                [
                    ("main", "prompt-approved", 2.0),
                    ("main", "denied/classifier/X", 1.0),
                    ("sub", "handoff/other", 0.5),
                ],
                4,
                "2026-09-01",
            )
        ),
        encoding="utf-8",
    )
    current.write_text(
        json.dumps(
            payload(
                [
                    ("main", "prompt-approved", 0.5),
                    ("sub", "handoff/other", 0.5),
                    ("main", "agent-ask/approve", 1.0),
                ],
                2,
                "2026-09-20",
            )
        ),
        encoding="utf-8",
    )
    result = friction("diff", "--baseline", str(baseline), "--current", str(current))
    assert result.returncode == 1
    data = data_of(result)
    verdicts = {(r["side"], r["key"]): (r["verdict"], r["delta"]) for r in data["rows"]}
    assert verdicts == {
        ("main", "prompt-approved"): ("fewer", -1.5),
        ("main", "denied/classifier/X"): ("gone", -1.0),
        ("sub", "handoff/other"): ("same", 0.0),
        ("main", "agent-ask/approve"): ("new", 1.0),
    }
    assert data["worse"] == 1


def test_diff_finds_the_newest_saved_baseline(store, tmp_path):
    assert (
        friction(
            "mine", "--data-dir", str(store), *WINDOW, "--save-baseline"
        ).returncode
        == 0
    )
    current = tmp_path / "now.json"
    assert (
        friction(
            "mine", "--data-dir", str(store), *WINDOW, "--out", str(current)
        ).returncode
        == 0
    )
    result = friction("diff", "--data-dir", str(store), "--current", str(current))
    assert result.returncode == 0, result.stdout
    data = data_of(result)
    assert Path(data["baseline"]).parent == store / "audit-friction" / "baselines"
    assert {r["verdict"] for r in data["rows"]} == {"same"}


@pytest.mark.skipif(
    sys.platform == "win32" or os.geteuid() == 0,
    reason="needs POSIX permissions that bind",
)
def test_a_source_dir_gap_retry_recollects_it(store, tmp_path):
    extra = copy_projects(tmp_path / "extra" / "projects", tmp_path, "proj-f")
    extra.chmod(0)
    try:
        result = friction(
            "mine",
            "--data-dir",
            str(store),
            "--since",
            "2026-07-01",
            "--source",
            str(extra),
        )
    finally:
        extra.chmod(0o755)
    (gap,) = data_of(result)["sources"][0]["gaps"]
    assert gap["kind"] == "unreadable"
    retry = gap["retry_argv"]
    assert retry[0] == "python3" and "--config-dir" in retry, retry
    again = subprocess.run(
        [sys.executable, *retry[1:]],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=120,
    )
    assert again.returncode == 0, again.stdout + again.stderr
    data = json.loads(again.stdout)["data"]
    assert (data["ingested"], data["gaps"]) == (2, []), (
        "the retry reads exactly the --source directory"
    )
    assert (
        len(
            list(
                (store / "audit-sessions" / "store" / "v2" / gap["source"]).glob(
                    "p-*/*.json"
                )
            )
        )
        == 2
    )


def test_source_retention_prunes_only_that_source(store, tmp_path):
    extra = copy_projects(tmp_path / "extra" / "projects", tmp_path, "proj-f")
    sessions = data_of(
        friction(
            "mine",
            "--data-dir",
            str(store),
            "--since",
            "2026-07-01",
            "--source",
            str(extra),
        )
    )["sessions"]
    assert sessions == 5
    data = data_of(
        friction(
            "mine",
            "--data-dir",
            str(store),
            "--since",
            "2026-07-01",
            "--source",
            str(extra),
            "--retention-days",
            "1",
        )
    )
    v2 = store / "audit-sessions" / "store" / "v2"
    assert len(list((v2 / "local").glob("p-*/*.json"))) == 3, (
        "the machine store's records outlive a --source run's retention"
    )
    assert list((v2 / data["sources"][0]["name"]).glob("p-*/*.json")) == []


HOME_B = "/" + "home/user-b"


def test_cause_md_publishes_no_host_home_path_or_email(store, tmp_path):
    out = tmp_path / "friction.json"
    assert friction(
        "mine", "--data-dir", str(store), *WINDOW, "--out", str(out)
    ).returncode in (0, 1)
    payload = json.loads(out.read_text(encoding="utf-8"))
    event = next(e for e in payload["data"]["events"] if e.get("cause") == "classifier")
    event["reason"] = f"ssh host-b read {HOME_B}/notes for ops-b" + "@" + "example.org"
    out.write_text(json.dumps(payload), encoding="utf-8")
    sources = tmp_path / "sources.json"
    sources.write_text(
        json.dumps(
            {
                "schema": "transcript-sources/v1",
                "sources": [
                    {
                        "name": "host-a-wsl",
                        "host": "host-a",
                        "platform": "wsl",
                        "config_dir": str(tmp_path / "cfg-a"),
                    },
                    {
                        "name": "host-b-wsl",
                        "host": "host-b",
                        "platform": "wsl",
                        "config_dir": "/srv/user-b/.claude",
                        "via": ["ssh", "host-b"],
                    },
                ],
            }
        ),
        encoding="utf-8",
    )
    md = friction(
        "cause",
        "--friction",
        str(out),
        "--format",
        "md",
        "--sources-file",
        str(sources),
    )
    assert md.returncode == 1, md.stdout + md.stderr
    assert "ssh <host-2> read ~/notes for <email>" in md.stdout
    for value in ("host-b", HOME_B, "example.org"):
        assert value not in md.stdout


def test_estimate_md_prints_nothing_when_the_sources_file_is_missing(tmp_path):
    inventory = tmp_path / "inventory.json"
    inventory.write_text(
        json.dumps({"claims": [{"id": "c0", "type": "fact", "consequential": True}]}),
        encoding="utf-8",
    )
    published = friction_published(
        tmp_path, "estimate", "--inventory", str(inventory), "--format", "md"
    )
    assert published.returncode == 0, published.stdout + published.stderr
    assert "| consequential | 1 | 1 | 1 | 0 |" in published.stdout
    missing = friction(
        "estimate",
        "--inventory",
        str(inventory),
        "--format",
        "md",
        "--sources-file",
        str(tmp_path / "absent.json"),
    )
    assert missing.returncode == 2
    assert (
        json.loads(missing.stdout)["summary"]
        == "nothing published: the sources file was not found"
    )
    assert "| consequential" not in missing.stdout


def test_diff_md_names_a_host_key_by_its_placeholder(store, tmp_path):
    baseline, current = tmp_path / "base.json", tmp_path / "now.json"
    for path in (baseline, current):
        assert friction(
            "mine", "--data-dir", str(store), *WINDOW, "--out", str(path)
        ).returncode in (0, 1)
    payload = json.loads(current.read_text(encoding="utf-8"))
    payload["data"]["rows"][0]["key"] = "denied/hook/blocked ssh to host-b"
    current.write_text(json.dumps(payload), encoding="utf-8")
    md = friction_published(
        tmp_path,
        "diff",
        "--current",
        str(current),
        "--baseline",
        str(baseline),
        "--format",
        "md",
    )
    assert md.returncode == 1, md.stdout + md.stderr
    assert "| denied/hook/blocked ssh to <host-2> |" in md.stdout
    assert "host-b" not in md.stdout


def test_mine_warns_once_on_stderr_for_a_missing_sources_file(store, tmp_path):
    done = friction(
        "mine",
        "--data-dir",
        str(store),
        *WINDOW,
        "--sources-file",
        str(tmp_path / "absent.json"),
    )
    assert (done.returncode, done.stderr.count("not found")) == (0, 1), done.stderr
