"""Workflow-agent transcripts (`<session>/subagents/workflows/wf_*/agent-*.jsonl`) in a session record.

Records are synthetic, written from the transcript shapes `transcript_reader` documents: a Workflow
agent has no meta file and its records carry no timestamps.
"""

from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path

from conftest import SCRIPTS

import redact
import session_record
import transcript_reader

FRICTION_CLI = SCRIPTS.parents[1] / "audit-friction" / "scripts" / "friction.py"
HOOK_TEXT = (
    "Error: PreToolUse:Bash hook error: [guard]: BLOCKED: file write. Use the Write tool.\n\n"
    "This hook comes from the guardrails@m plugin."
)


def write_jsonl(path: Path, records: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        "".join(json.dumps(r) + "\n" for r in records), encoding="utf-8", newline="\n"
    )


def assistant(
    message_id: str, output_tokens: int, *tool_uses: dict, ts: str | None = None
) -> dict:
    record = {
        "type": "assistant",
        "message": {
            "id": message_id,
            "model": "claude-sonnet-5-5",
            "content": list(tool_uses),
            "usage": {"input_tokens": 10, "output_tokens": output_tokens},
        },
    }
    if ts is not None:
        record["timestamp"] = ts
    return record


def bash_call(use_id: str, command: str) -> dict:
    return {
        "type": "tool_use",
        "id": use_id,
        "name": "Bash",
        "input": {"command": command},
    }


def tool_result(
    use_id: str,
    text: str,
    *,
    decision: dict,
    error: bool = False,
    kind: str | None = None,
) -> dict:
    record = {
        "type": "user",
        "toolUseResult": text,
        "permissionDecision": decision,
        "message": {
            "role": "user",
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": use_id,
                    "is_error": error,
                    "content": text,
                }
            ],
        },
    }
    if kind is not None:
        record["toolDenialKind"] = kind
    return record


def session(tmp_path: Path, *, workflow: bool = True) -> Path:
    main = tmp_path / "projects" / "-work-repo" / "sess-wf.jsonl"
    write_jsonl(
        main,
        [
            {
                "type": "user",
                "timestamp": "2026-11-20T10:00:00Z",
                "message": {"role": "user", "content": "build the widget module"},
            },
            assistant("m-main", 3, ts="2026-11-20T10:00:05Z"),
        ],
    )
    sub = main.with_suffix("") / "subagents" / "agent-s1.jsonl"
    write_jsonl(
        sub,
        [
            assistant(
                "m-sub",
                5,
                bash_call("toolu_sub", "rm -r build"),
                ts="2026-11-20T10:00:06Z",
            ),
            tool_result(
                "toolu_sub",
                "User rejected tool use",
                error=True,
                decision={},
                kind="user-rejected",
            ),
        ],
    )
    sub.with_suffix(".meta.json").write_text(
        json.dumps({"agentType": "Explore"}), encoding="utf-8"
    )
    if workflow:
        write_jsonl(
            main.with_suffix("") / "subagents" / "workflows" / "wf_x" / "agent-1.jsonl",
            [
                assistant(
                    "m-wf",
                    7,
                    bash_call("toolu_ok", "make test"),
                    bash_call("toolu_hook", "cat > a.txt"),
                ),
                tool_result(
                    "toolu_ok",
                    "ok",
                    decision={"decision": "accept", "source": "user_temporary"},
                ),
                tool_result(
                    "toolu_hook",
                    HOOK_TEXT,
                    error=True,
                    decision={
                        "decision": "reject",
                        "source": "hook",
                        "reasonType": "hook",
                    },
                ),
            ],
        )
    return main


def build(main: Path) -> dict:
    subagents = list(transcript_reader.iter_subagents(main))
    workflow_agents = list(transcript_reader.iter_workflow_agents(main))
    fp = session_record.fingerprint(
        main, [s.path for s in subagents], [w.path for w in workflow_agents]
    )
    return session_record.build_record(
        main,
        subagents,
        fp,
        workflow_agents=workflow_agents,
        version="test",
        digest="d",
        redactor=redact.load_redactor(),
        identity=session_record.RepoIdentity(on_warn=lambda _m: None),
        excerpt_chars=240,
        excerpt_words=60,
    )


def test_workflow_agent_tokens_count_on_the_sub_side(tmp_path):
    record = build(session(tmp_path))
    assert record["tokens"]["sub"]["output"] == 5 + 7, (
        "the subagent's and the workflow agent's output tokens"
    )
    assert record["tokens"]["main"]["output"] == 3
    assert record["tools"]["by_name"] == {"Bash": 3}
    assert record["parse"]["files"] == 3


def test_workflow_agent_friction_events_carry_side_sub_and_the_workflow_name(tmp_path):
    events = build(session(tmp_path))["friction"]["events"]
    assert [(e["kind"], e["side"], e.get("workflow")) for e in events] == [
        ("denied", "sub", None),
        ("prompt-approved", "sub", "wf_x"),
        ("denied", "sub", "wf_x"),
    ]
    assert "workflow" not in events[0], "a subagent's event carries no workflow field"
    assert (events[0]["cause"], events[2]["cause"]) == ("user-rejected", "hook")


def test_workflow_agent_friction_reaches_the_mined_rows(tmp_path):
    spec = importlib.util.spec_from_file_location("audit_friction_cli", FRICTION_CLI)
    friction = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(friction)
    rows = friction.aggregate([build(session(tmp_path))])["rows"]
    assert {(r["side"], r["key"]) for r in rows} == {
        ("sub", "denied/user-rejected"),
        ("sub", "prompt-approved"),
        ("sub", "denied/hook/guardrails/BLOCKED: file write. Use the Write tool."),
    }


def test_a_workflow_agent_file_changes_the_fingerprint(tmp_path):
    main = session(tmp_path, workflow=False)
    subs = [s.path for s in transcript_reader.iter_subagents(main)]
    before = session_record.fingerprint(main, subs, [])
    assert (before["wf_count"], before["wf_size"], before["wf_mtime_ns"]) == (0, 0, 0)
    agent = main.with_suffix("") / "subagents" / "workflows" / "wf_y" / "agent-2.jsonl"
    write_jsonl(agent, [assistant("m-y", 1)])
    added = session_record.fingerprint(
        main, subs, [w.path for w in transcript_reader.iter_workflow_agents(main)]
    )
    assert added["wf_count"] == 1 and added != before
    with agent.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(assistant("m-y2", 1)) + "\n")
    os.utime(agent, ns=(added["wf_mtime_ns"] + 10**9, added["wf_mtime_ns"] + 10**9))
    changed = session_record.fingerprint(
        main, subs, [w.path for w in transcript_reader.iter_workflow_agents(main)]
    )
    assert (
        changed["wf_size"] > added["wf_size"]
        and changed["wf_mtime_ns"] > added["wf_mtime_ns"]
    )


def test_workflow_agents_add_no_dispatch_row_and_leave_the_subagent_count(tmp_path):
    subagents = build(session(tmp_path))["subagents"]
    assert subagents["count"] == 1
    assert subagents["workflow_agents"] == 1
    assert subagents["by_type"] == {"Explore": 1}
    assert [row["agent_type"] for row in subagents["dispatches"]] == ["Explore"]


def agent_call_returned(message_id: str, use_id: str) -> list[dict]:
    return [
        assistant(
            message_id,
            1,
            {"type": "tool_use", "id": use_id, "name": "Agent", "input": {}},
        ),
        {
            "type": "user",
            "message": {
                "role": "user",
                "content": [
                    {"type": "tool_result", "tool_use_id": use_id, "content": "done"}
                ],
            },
        },
    ]


def files_missing(record: dict) -> int:
    return sum(
        c.get("invariant:subagent_files_missing", 0) for c in record["census"].values()
    )


def test_workflow_agents_do_not_hide_a_missing_subagent_file(tmp_path):
    main = tmp_path / "projects" / "-work-repo" / "sess-gap.jsonl"
    write_jsonl(main, agent_call_returned("m-1", "toolu_a"))
    write_jsonl(
        main.with_suffix("") / "subagents" / "workflows" / "wf_z" / "agent-1.jsonl",
        [assistant("m-z", 1)],
    )
    assert files_missing(build(main)) == 1, (
        "a workflow agent is not the subagent file a returned Agent call writes"
    )


def test_a_workflow_agents_own_agent_call_is_not_a_missing_subagent_file(tmp_path):
    main = tmp_path / "projects" / "-work-repo" / "sess-nogap.jsonl"
    write_jsonl(main, [assistant("m-1", 1)])
    write_jsonl(
        main.with_suffix("") / "subagents" / "workflows" / "wf_z" / "agent-1.jsonl",
        agent_call_returned("m-z", "toolu_z"),
    )
    assert files_missing(build(main)) == 0


def test_a_session_without_workflow_agents_reads_as_before(tmp_path):
    record = build(session(tmp_path, workflow=False))
    assert record["subagents"]["workflow_agents"] == 0
    assert [(e["kind"], "workflow" in e) for e in record["friction"]["events"]] == [
        ("denied", False)
    ]
