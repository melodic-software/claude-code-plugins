# test-scope: plugins/session-flow/.claude-plugin/plugin.json plugins/session-flow/skills/audit-sessions/scripts/tests/fixtures/**
"""Redaction, excerpt-cap, retention, entrypoint, and timing tests split from test_collect.py."""

from __future__ import annotations

import json
import os
import shutil
import time
from pathlib import Path
from typing import Any

import conftest as _conftest
import test_collect as _parent

_c: Any = _conftest
FIXTURES: Any = _c.FIXTURES
PLUGIN_SCRIPTS: Any = _c.PLUGIN_SCRIPTS
config_env: Any = _c.config_env
envelope: Any = _c.envelope
_p: Any = _parent
append_record: Any = _p.append_record
collect: Any = _p.collect
records: Any = _p.records
reply: Any = _p.reply
turn: Any = _p.turn
write_records: Any = _p.write_records
write_session: Any = _p.write_session


def test_session_and_since_filters(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    data = envelope(collect(data_dir, root, "--session", "sess-b1"))["data"]
    assert (data["scanned"], data["ingested"]) == (1, 1)
    stamp = time.mktime((2020, 1, 1, 0, 0, 0, 0, 0, 0))
    os.utime(root / "proj-a" / "sess-a2.jsonl", (stamp, stamp))
    data = envelope(collect(data_dir, root, "--since", "2025-01-01"))["data"]
    assert data["scanned"] == 2
    assert set(records(data_dir)) == {"sess-a1", "sess-b1"}


def test_clear_after_the_first_turn_does_not_start_the_session(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    append_record(
        root / "proj-a" / "sess-a2.jsonl",
        {
            "type": "user",
            "uuid": "b-u9",
            "timestamp": "2026-09-21T09:05:00Z",
            "message": {
                "role": "user",
                "content": "<command-name>/clear</command-name>",
            },
        },
    )
    assert collect(data_dir, root).returncode == 0
    context = records(data_dir)["sess-a2"]["context"]
    assert (context["clear_commands"], context["started_with_clear"]) == (1, False)


def test_excerpts_are_redacted_then_capped(data_dir: Any, tmp_path: Any) -> None:
    root = tmp_path / "projects"
    email = "".join(("dev.person", "@", "example", ".com"))
    home = "/".join(("", "home", "someone", "repo"))
    key = "".join(("AKIA", "IOSFODNN7", "EXAMPLE"))
    write_session(
        root,
        "sess-r",
        [f"mail {email} now", f"open {home}/a.py", f"use {key} here", "x" * 50],
    )

    assert collect(data_dir, root, "--excerpt-chars", "20").returncode == 0
    excerpts = [t["excerpt"] for t in records(data_dir)["sess-r"]["human"]["flagged"]]
    assert excerpts[0] == "mail <email> now"
    assert excerpts[1] == "open ~/repo/a.py"
    assert excerpts[2].startswith("use <redacted:")
    assert key not in excerpts[2]
    assert excerpts[3] == "x" * 20


def test_excerpt_chars_zero_stores_no_text_and_word_limit_bounds_flags(
    data_dir: Any, tmp_path: Any
) -> None:
    root = tmp_path / "projects"
    write_session(root, "sess-w", ["two words", "three short words"])
    assert (
        collect(
            data_dir, root, "--excerpt-chars", "0", "--excerpt-words", "2"
        ).returncode
        == 0
    )
    flagged = records(data_dir)["sess-w"]["human"]["flagged"]
    assert [(t["words"], t["excerpt"]) for t in flagged] == [(2, None)]


def test_excerpt_chars_zero_stores_no_title_or_agent_name(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    assert collect(data_dir, root, "--excerpt-chars", "0").returncode == 0
    link_keys = records(data_dir)["sess-a1"]["link_keys"]
    assert (link_keys["custom_title"], link_keys["agent_name"]) == (None, None)


def current_types() -> list[dict[str, Any]]:
    lines = (
        (FIXTURES / "reader" / "current-types.jsonl")
        .read_text(encoding="utf-8")
        .splitlines()
    )
    return [json.loads(line) for line in lines if line.strip()]


def test_ignored_record_types_change_no_metric(
    data_dir: Any, multi: Any, tmp_path: Any
) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    before = records(data_dir)["sess-a1"]
    path = root / "proj-a" / "sess-a1.jsonl"
    leak = {
        "cwd": "/leak",
        "version": "9.9.9",
        "gitBranch": "leak-branch",
        "entrypoint": "sdk-cli",
        "timestamp": "2026-12-31T23:59:59Z",
        "message": {"id": "msg_leak", "usage": {"output_tokens": 99}},
    }
    ignored = [r for r in current_types() if r["type"] != "ai-title"]
    for record in ignored:
        append_record(path, {**leak, **record})

    data_after = tmp_path / "data-after"
    data_after.mkdir()
    assert collect(data_after, root).returncode == 0
    after = records(data_after)["sess-a1"]

    assert after["unknown"] == before["unknown"]
    assert after["parse"]["records"] == before["parse"]["records"] + len(ignored)
    assert after["parse"]["unknown"] == before["parse"]["unknown"]
    unchanged = set(before) - {"fingerprint", "parse", "census", "ingested_at"}
    assert {k: after[k] for k in unchanged} == {k: before[k] for k in unchanged}


def test_ai_title_is_a_redacted_link_key(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    email = "".join(("dev.person", "@", "example", ".com"))
    append_record(
        root / "proj-a" / "sess-a1.jsonl",
        {"type": "ai-title", "aiTitle": f"Ask {email}", "sessionId": "sess-a1"},
    )
    assert collect(data_dir, root).returncode == 0
    rec = records(data_dir)
    assert rec["sess-a1"]["link_keys"]["ai_title"] == "Ask <email>"
    assert rec["sess-a2"]["link_keys"]["ai_title"] is None
    assert rec["sess-a1"]["unknown"]["record_types"] == {"future-thing": 1}

    assert collect(data_dir, root, "--excerpt-chars", "0").returncode == 0
    assert records(data_dir)["sess-a1"]["link_keys"]["ai_title"] is None


def test_overlong_typed_turn_is_skipped_unredacted_and_counted(
    data_dir: Any, tmp_path: Any
) -> None:
    root = tmp_path / "projects"
    write_session(root, "sess-long", ["a-" * 100_000, "short reply"])
    started = time.monotonic()
    result = collect(data_dir, root)
    assert time.monotonic() - started < 5
    assert result.returncode == 0, result.stdout + result.stderr
    rec = records(data_dir)["sess-long"]
    assert [t["excerpt"] for t in rec["human"]["flagged"]] == [None, "short reply"]
    assert rec["redaction"]["skipped_too_long"] == 1
    assert envelope(result)["data"]["redaction"]["skipped_too_long"] == 1


def test_overlong_title_agent_name_and_edit_path_are_skipped(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    path = root / "proj-a" / "sess-a2.jsonl"
    append_record(path, {"type": "custom-title", "customTitle": "t" * 5000})
    append_record(path, {"type": "agent-name", "agentName": "n" * 5000})
    append_record(
        path,
        {
            "type": "assistant",
            "uuid": "b-a9",
            "timestamp": "2026-09-21T09:03:00Z",
            "message": {
                "id": "msg_z",
                "model": "claude-sonnet-5-5",
                "content": [
                    {
                        "type": "tool_use",
                        "id": "toolu_z",
                        "name": "Write",
                        "input": {"file_path": "/elsewhere/" + "p" * 5000},
                    }
                ],
            },
        },
    )
    assert collect(data_dir, root).returncode == 0
    rec = records(data_dir)["sess-a2"]
    assert (rec["link_keys"]["custom_title"], rec["link_keys"]["agent_name"]) == (
        None,
        None,
    )
    assert rec["edits"]["by_relpath"] == {"<too-long>": 1}
    assert rec["redaction"]["skipped_too_long"] == 3


def test_transcript_strings_are_redacted_before_they_are_stored(
    data_dir: Any, tmp_path: Any
) -> None:
    root = tmp_path / "projects"
    email = "".join(("dev.person", "@", "example", ".com"))
    home = "/".join(("", "home", "someone"))
    base = {
        "sessionId": "sess-s",
        "version": "2.1.287",
        "cwd": f"{home}/gone-repo",
        "gitBranch": f"feat/{email}",
    }
    lines = [
        {
            **base,
            "type": "user",
            "uuid": "u1",
            "timestamp": "2026-09-25T10:00:00Z",
            "message": {
                "role": "user",
                "content": f"<command-name>/run:{email}</command-name>",
            },
        },
        {
            **base,
            "type": "assistant",
            "uuid": "a1",
            "timestamp": "2026-09-25T10:00:10Z",
            "error": f"failed in {home}/x",
            "message": {
                "id": "m1",
                "model": "claude-opus-5-5",
                "content": [
                    {
                        "type": "tool_use",
                        "id": "toolu_s",
                        "name": "Skill",
                        "input": {"skill": f"ask {email}"},
                    }
                ],
            },
        },
        {
            "type": "pr-link",
            "sessionId": "sess-s",
            "prNumber": 7,
            "prRepository": f"{home}/fork",
        },
        {
            "type": "attachment",
            "sessionId": "sess-s",
            "attachment": f"pasted note from {email}",
        },
    ]
    project = root / "proj-s"
    project.mkdir(parents=True)
    (project / "sess-s.jsonl").write_text(
        "".join(json.dumps(r) + "\n" for r in lines), encoding="utf-8", newline="\n"
    )

    assert collect(data_dir, root).returncode == 0
    rec = records(data_dir)["sess-s"]
    assert rec["cwd"] == "~/gone-repo"
    assert rec["repo_identity"] is None
    assert rec["branches"] == ["feat/<email>"]
    assert rec["prs"] == [{"repo": "~/fork", "number": 7}]
    assert rec["commands"] == {
        "slash": {"run:<email>": 1},
        "skills_model_invoked": {"ask <email>": 1},
    }
    assert rec["errors"] == {"failed in ~/x": 1}
    assert rec["census"]["unknown|*"]["attachment_type:<other>"] == 1
    stored = json.dumps(rec)
    assert email not in stored
    assert home not in stored


def test_subagent_branch_and_pr_link_are_stored_apart_from_the_main_session(
    data_dir: Any, tmp_path: Any
) -> None:
    root = tmp_path / "projects"
    base = {"sessionId": "sess-o", "version": "2.1.287", "cwd": "/w/repo"}
    main = [
        {
            **base,
            "type": "user",
            "uuid": "u1",
            "timestamp": "2026-09-25T10:00:00Z",
            "gitBranch": "main",
            "message": {"role": "user", "content": "dispatch the worker"},
        },
    ]
    sub = [
        {
            **base,
            "type": "assistant",
            "isSidechain": True,
            "uuid": "s1",
            "timestamp": "2026-09-25T10:01:00Z",
            "gitBranch": "feat/worker",
            "message": {
                "id": "m1",
                "model": "claude-opus-5-5",
                "content": [{"type": "text", "text": "ok"}],
            },
        },
        {
            "type": "pr-link",
            "sessionId": "sess-o",
            "prNumber": 9,
            "prRepository": "o/r",
        },
    ]
    subagents = root / "proj-o" / "sess-o" / "subagents"
    subagents.mkdir(parents=True)
    (root / "proj-o" / "sess-o.jsonl").write_text(
        "".join(json.dumps(r) + "\n" for r in main), encoding="utf-8", newline="\n"
    )
    (subagents / "agent-w1.jsonl").write_text(
        "".join(json.dumps(r) + "\n" for r in sub), encoding="utf-8", newline="\n"
    )

    assert collect(data_dir, root).returncode in (0, 1)
    rec = records(data_dir)["sess-o"]
    assert (rec["branches"], rec["prs"]) == (["main"], [])
    assert (rec["branches_sub"], rec["prs_sub"]) == (
        ["feat/worker"],
        [{"repo": "o/r", "number": 9}],
    )


def test_retention_prunes_old_records_and_never_reingests_them(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    assert (
        envelope(collect(data_dir, root, "--retention-days", "0"))["data"][
            "store_records"
        ]
        == 3
    )
    data = envelope(collect(data_dir, root, "--retention-days", "1"))["data"]
    assert (data["ingested"], data["pruned"], data["store_records"]) == (0, 3, 0)
    data = envelope(collect(data_dir, root, "--retention-days", "1"))["data"]
    assert (
        data["ingested"],
        data["skipped_expired"],
        data["pruned"],
        data["store_records"],
    ) == (0, 3, 0, 0)


def test_files_older_than_retention_are_not_parsed(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    stamp = time.mktime((2020, 1, 1, 0, 0, 0, 0, 0, 0))
    for path in root.rglob("*.jsonl"):
        os.utime(path, (stamp, stamp))
    data = envelope(collect(data_dir, root, "--retention-days", "30"))["data"]
    assert (data["scanned"], data["skipped_expired"], data["ingested"]) == (3, 3, 0)


def test_removed_cwd_gives_null_identity_and_one_warning(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    source = (root / "proj-b" / "sess-b1.jsonl").read_text(encoding="utf-8")
    source = source.replace("sess-b1", "sess-b2").replace("removed", "removed-too")
    (root / "proj-b" / "sess-b2.jsonl").write_text(
        source, encoding="utf-8", newline="\n"
    )
    result = collect(data_dir, root)
    assert result.returncode == 0
    stored = records(data_dir)
    assert (stored["sess-b1"]["repo_identity"], stored["sess-b2"]["worktree"]) == (
        None,
        None,
    )
    assert stored["sess-a1"]["repo_identity"] is not None
    assert result.stderr.count("warning:") == 1


def test_titles_and_paths_outside_cwd_are_redacted(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    email = "".join(("dev.person", "@", "example", ".com"))
    outside = "/".join(("", "home", "someone", "notes.md"))
    path = root / "proj-a" / "sess-a2.jsonl"
    append_record(path, {"type": "custom-title", "customTitle": f"ask {email}"})
    append_record(
        path,
        {
            "type": "assistant",
            "uuid": "b-a9",
            "timestamp": "2026-09-21T09:03:00Z",
            "message": {
                "id": "msg_z",
                "model": "claude-sonnet-5-5",
                "content": [
                    {
                        "type": "tool_use",
                        "id": "toolu_z",
                        "name": "Write",
                        "input": {"file_path": outside},
                    }
                ],
            },
        },
    )
    assert collect(data_dir, root).returncode == 0
    rec = records(data_dir)["sess-a2"]
    assert rec["link_keys"]["custom_title"] == "ask <email>"
    assert rec["edits"]["by_relpath"] == {"~/notes.md": 1}


def test_records_carry_every_entrypoint_or_an_explicit_unknown(
    data_dir: Any, tmp_path: Any
) -> None:
    project = tmp_path / "projects" / "proj-e"
    write_records(
        project,
        "e-cli",
        [
            turn(0, "hi", promptSource="typed", entrypoint="cli"),
            reply(1, entrypoint="cli"),
        ],
    )
    write_records(
        project, "e-sdk", [turn(0, "probe", promptSource="sdk", entrypoint="sdk-cli")]
    )
    write_records(
        project,
        "e-mixed",
        [turn(0, "go", entrypoint="sdk-cli"), reply(1, entrypoint="claude-desktop")],
    )
    write_records(project, "e-none", [turn(0, "hi", promptSource="typed")])
    write_records(project, "e-odd", [turn(0, "hi", entrypoint="free text, not a name")])
    assert collect(data_dir, tmp_path / "projects").returncode == 0
    stored = {sid: rec["entrypoints"] for sid, rec in records(data_dir).items()}
    assert stored == {
        "e-cli": ["cli"],
        "e-sdk": ["sdk-cli"],
        "e-mixed": ["claude-desktop", "sdk-cli"],
        "e-none": ["unknown"],
        "e-odd": ["<other>"],
    }


def test_desktop_prompt_after_a_reminder_is_a_typed_turn_without_it(
    data_dir: Any, tmp_path: Any
) -> None:
    reminder = "<system-reminder>\nToday's date is 2026-10-04.\n</system-reminder>\n"
    desktop = {
        "origin": {"kind": "human"},
        "promptSource": "sdk",
        "entrypoint": "claude-desktop",
    }
    write_records(
        tmp_path / "projects" / "proj-d",
        "d-1",
        [
            turn(0, "start the refactor", **desktop),
            reply(1),
            turn(1, reminder + "retry, keep using sonnet", **desktop),
        ],
    )
    assert collect(data_dir, tmp_path / "projects").returncode == 0
    human = records(data_dir)["d-1"]["human"]
    assert human["turns"] == 2
    assert [(t["words"], t["excerpt"]) for t in human["flagged"]] == [
        (4, "retry, keep using sonnet")
    ]


def test_orphaned_transcript_is_not_a_second_session(
    data_dir: Any, tmp_path: Any
) -> None:
    project = tmp_path / "projects" / "proj-o"
    write_records(project, "gold-0009", [turn(0, "current", promptSource="typed")])
    write_records(
        project,
        "gold-0009.orphaned-1759500000000-ab12",
        [turn(0, "set aside", promptSource="typed")],
    )
    result = collect(data_dir, tmp_path / "projects")
    assert result.returncode == 0, result.stdout + result.stderr
    data = envelope(result)["data"]
    assert (
        data["scanned"],
        data["ingested"],
        data["skipped_orphaned"],
        data["store_records"],
    ) == (1, 1, 1, 1)
    assert set(records(data_dir)) == {"gold-0009"}


def _stamp(seconds: int) -> str:
    return f"2026-09-20T{10 + seconds // 3600:02d}:{seconds % 3600 // 60:02d}:{seconds % 60:02d}Z"


def _line(kind: str, seconds: int, **fields: Any) -> dict[str, Any]:
    return {
        "type": kind,
        "sessionId": "s1",
        "version": "2.1.287",
        "uuid": f"u{seconds}-{kind}",
        "timestamp": _stamp(seconds),
        **fields,
    }


def _typed(seconds: int) -> dict[str, Any]:
    return _line(
        "user", seconds, promptSource="typed", message={"role": "user", "content": "go"}
    )


def _reply(seconds: int) -> dict[str, Any]:
    message = {
        "id": f"m{seconds}",
        "role": "assistant",
        "model": "m",
        "content": [{"type": "text", "text": "ok"}],
        "usage": {"output_tokens": 1},
    }
    return _line("assistant", seconds, message=message)


def _stop(seconds: int, durations: list[int]) -> dict[str, Any]:
    infos = [{"command": f"h{i}", "durationMs": d} for i, d in enumerate(durations)]
    return _line(
        "system",
        seconds,
        subtype="stop_hook_summary",
        hookInfos=infos,
        preventedContinuation=False,
        hookErrors=[],
    )


def _collect_one(
    data_dir: Path, tmp_path: Path, lines: list[dict[str, Any]]
) -> dict[str, Any]:
    root = tmp_path / "projects"
    (root / "proj").mkdir(parents=True)
    (root / "proj" / "s1.jsonl").write_text(
        "\n".join(json.dumps(x) for x in lines) + "\n", encoding="utf-8"
    )
    result = collect(data_dir, root)
    assert result.returncode == 0, result.stdout + result.stderr
    return records(data_dir)["s1"]


def test_stop_wait_is_the_slowest_hook_and_an_empty_hook_list_is_zero(
    data_dir: Any, tmp_path: Any
) -> None:
    rec = _collect_one(
        data_dir, tmp_path, [_typed(0), _reply(5), _stop(6, [100, 50]), _stop(9, [])]
    )
    stop = rec["stop_hooks"]
    assert (stop["runs"], stop["ms_total"], stop["wait_ms_total"]) == (2, 150, 100)
    assert stop["wait_ms_p90"] == 100
    assert "invariant:stop_wait_over_sum" not in json.dumps(rec["census"])


def test_active_time_is_bounded_by_wall_clock_despite_an_oversized_turn_duration(
    data_dir: Any, tmp_path: Any
) -> None:
    turn = _line("system", 3180, subtype="turn_duration", durationMs=239_599_036)
    rec = _collect_one(data_dir, tmp_path, [_typed(0), _reply(60), turn])
    block = rec["time"]
    assert block["wall_clock_s"] == 3180 and block["active_s"] == 239_599
    assert block["active_gap_s"] == 60 + 300 <= block["wall_clock_s"]
    assert "invariant:active_over_wall" not in json.dumps(rec["census"])


def test_active_time_is_nonzero_without_a_turn_duration_record(
    data_dir: Any, tmp_path: Any
) -> None:
    rec = _collect_one(
        data_dir, tmp_path, [_typed(0), _reply(20), _typed(50), _reply(80)]
    )
    assert rec["time"]["turn_durations"] == 0 and rec["time"]["active_s"] == 0
    assert rec["time"]["active_gap_s"] == 80


def test_second_run_skips_every_unchanged_session(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    before = records(data_dir)
    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"], data["store_records"]) == (
        0,
        3,
        3,
    )
    assert records(data_dir) == before


def test_grown_and_shrunk_files_are_reparsed(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    append_record(
        root / "proj-a" / "sess-a2.jsonl",
        {
            "type": "user",
            "uuid": "b-u3",
            "timestamp": "2026-09-21T09:02:00Z",
            "promptSource": "typed",
            "message": {"role": "user", "content": "one more thing"},
        },
    )
    shrunk = root / "proj-b" / "sess-b1.jsonl"
    shrunk.write_text(
        shrunk.read_text(encoding="utf-8").splitlines(keepends=True)[0],
        encoding="utf-8",
        newline="\n",
    )

    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (2, 1)
    stored = records(data_dir)
    assert stored["sess-a2"]["human"]["turns"] == 3
    assert stored["sess-b1"]["tokens"]["main"]["unique_messages"] == 0


def test_force_reingests_unchanged_sessions(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    assert envelope(collect(data_dir, root, "--force"))["data"]["ingested"] == 3


def test_excerpt_chars_zero_later_reingests_and_drops_stored_text(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    assert records(data_dir)["sess-a1"]["link_keys"]["custom_title"] == "widget work"
    data = envelope(collect(data_dir, root, "--excerpt-chars", "0"))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (3, 0)
    rec = records(data_dir)["sess-a1"]
    assert (rec["link_keys"]["custom_title"], rec["link_keys"]["agent_name"]) == (
        None,
        None,
    )
    assert [t["excerpt"] for t in rec["human"]["flagged"]] == [None, None]


def test_changed_excerpt_words_reingests(data_dir: Any, multi: Any) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    data = envelope(collect(data_dir, root, "--excerpt-words", "3"))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (3, 0)
    assert [t["words"] for t in records(data_dir)["sess-a1"]["human"]["flagged"]] == [3]


def test_new_transcript_is_ingested_and_the_rest_skipped(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    shutil.copy(root / "proj-b" / "sess-b1.jsonl", root / "proj-b" / "sess-b2.jsonl")
    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"], data["store_records"]) == (
        1,
        3,
        4,
    )


def test_skipping_run_leaves_the_store_a_forced_run_would_write(
    data_dir: Any, multi: Any
) -> None:
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    assert envelope(collect(data_dir, root))["data"]["skipped_unchanged"] == 3
    skipped = records(data_dir)
    assert envelope(collect(data_dir, root, "--force"))["data"]["ingested"] == 3
    forced = records(data_dir)
    for rec in (*skipped.values(), *forced.values()):
        rec.pop("ingested_at")
    assert skipped == forced
