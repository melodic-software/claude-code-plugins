# test-scope: plugins/session-flow/.claude-plugin/plugin.json
"""The condensed permission log: friction_scan's uncapped rows, collect's separate store file and its retention.

Transcript records are synthetic, built from the shapes transcript_reader documents and the field
names a Claude Code 2.1.323 transcript carries (`permissionDecision.reasonCode`, `toolDenialKind`).
"""

from __future__ import annotations

import json
import subprocess
import sys
import time
from pathlib import Path

import friction_scan
import redact
import session_record
from conftest import LOCK, PLUGIN_SCRIPTS, config_env, envelope

sys.path.insert(0, str(PLUGIN_SCRIPTS))
import collect

CLASSIFIER_TEXT = (
    "Error: Permission for this action was denied by the Claude Code auto mode classifier. "
    "Reason: [Git Destructive]. If you have other tasks that don't depend on this action, continue."
)
TYPED = "please push the branch when the tests pass"


def call(use_id: str, command: str, ts: str) -> dict:
    return {
        "type": "assistant",
        "timestamp": ts,
        "message": {
            "id": f"m-{use_id}",
            "content": [
                {
                    "type": "tool_use",
                    "id": use_id,
                    "name": "Bash",
                    "input": {"command": command},
                }
            ],
        },
    }


def outcome(
    use_id: str, ts: str, *, decision: dict, kind: str | None = None, text: str = "ok"
) -> dict:
    record = {
        "type": "user",
        "timestamp": ts,
        "permissionDecision": decision,
        "toolUseResult": text,
        "message": {
            "role": "user",
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": use_id,
                    "is_error": kind is not None,
                    "content": text,
                }
            ],
        },
    }
    if kind is not None:
        record["toolDenialKind"] = kind
    return record


def typed(ts: str) -> dict:
    return {
        "type": "user",
        "timestamp": ts,
        "message": {"role": "user", "content": TYPED},
    }


def scrubber() -> session_record.Scrubber:
    return session_record.Scrubber(redact.load_redactor(), 200)


def test_each_denial_and_prompt_is_one_row_with_its_decision_fields():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(typed("2026-11-01T10:00:00Z"))
    scan.add(call("t1", "git push --force origin main", "2026-11-01T10:00:01Z"))
    scan.add(
        outcome(
            "t1",
            "2026-11-01T10:00:02Z",
            decision={
                "decision": "reject",
                "source": "config",
                "reasonType": "classifier",
                "reasonCode": "classifier:block",
            },
            kind="automode-blocked",
            text=CLASSIFIER_TEXT,
        )
    )
    scan.start_file("sub", "worker", "wf_abc")
    scan.add(call("t2", "gh pr create --draft --title x", "2026-11-01T10:01:00Z"))
    scan.add(
        outcome(
            "t2",
            "2026-11-01T10:01:05Z",
            decision={"decision": "accept", "source": "user_temporary"},
        )
    )
    rows = scan.permission_log(scrubber(), 12)
    assert rows == [
        {
            "ts": "2026-11-01T10:00:02Z",
            "side": "main",
            "kind": "denied",
            "cause": "classifier",
            "input": "git push --f",
            "tool": "Bash",
            "source": "config",
            "category": "Git Destructive",
            "reason_type": "classifier",
            "reason_code": "classifier:block",
            "denial_kind": "automode-blocked",
        },
        {
            "ts": "2026-11-01T10:01:05Z",
            "side": "workflow",
            "kind": "prompt-approved",
            "input": "gh pr create",
            "tool": "Bash",
            "source": "user_temporary",
        },
    ]
    assert TYPED not in json.dumps(rows)


def test_an_allow_by_rule_or_classifier_is_not_logged():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("sub", "worker")
    scan.add(call("t1", "ls", "2026-11-01T10:00:00Z"))
    scan.add(
        outcome(
            "t1",
            "2026-11-01T10:00:01Z",
            decision={
                "decision": "accept",
                "source": "config",
                "reasonType": "classifier",
            },
        )
    )
    scan.add(call("t2", "git push", "2026-11-01T10:00:02Z"))
    scan.add(
        outcome(
            "t2",
            "2026-11-01T10:00:03Z",
            decision={"decision": "reject", "source": "config", "reasonType": "rule"},
            kind="permission-rule",
            text="Error: Permission to use Bash has been denied.",
        )
    )
    assert [
        (r["side"], r["kind"], r["input"]) for r in scan.permission_log(scrubber(), 120)
    ] == [("subagent", "denied", "git push")]


def test_the_log_keeps_events_past_the_friction_block_cap():
    total = friction_scan.EVENT_CAP + 5
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    for n in range(total):
        scan.add(call(f"t{n}", "git push", "2026-11-01T10:00:00Z"))
        scan.add(
            outcome(
                f"t{n}",
                "2026-11-01T10:00:01Z",
                decision={
                    "decision": "reject",
                    "source": "config",
                    "reasonType": "rule",
                },
                kind="permission-rule",
                text="denied",
            )
        )
    block = scan.block(scrubber(), 200)
    assert (len(block["events"]), block["events_dropped"]) == (
        friction_scan.EVENT_CAP,
        5,
    )
    assert len(scan.permission_log(scrubber(), 120)) == total


def test_no_input_is_kept_when_excerpts_are_off():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("t1", "git push", "2026-11-01T10:00:00Z"))
    scan.add(
        outcome(
            "t1",
            "2026-11-01T10:00:01Z",
            decision={"decision": "accept", "source": "user_permanent"},
        )
    )
    assert [r.get("input") for r in scan.permission_log(scrubber(), 0)] == [None]
    assert [r.get("input") for r in scan.permission_log(scrubber(), 120)] == [
        "git push"
    ]


def write_session(root: Path, session: str, records: list[dict]) -> None:
    project = root / "proj-p"
    project.mkdir(parents=True, exist_ok=True)
    base = {"sessionId": session, "version": "2.1.323", "cwd": "/w/repo"}
    (project / f"{session}.jsonl").write_text(
        "".join(json.dumps({**base, **r}) + "\n" for r in records),
        encoding="utf-8",
        newline="\n",
    )


def test_collect_writes_the_log_beside_the_record_and_not_inside_it(tmp_path):
    root, data_dir = tmp_path / "projects", tmp_path / "data"
    write_session(
        root,
        "sess-p",
        [
            typed("2026-11-20T10:00:00Z"),
            call("t1", "git push", "2026-11-20T10:00:01Z"),
            outcome(
                "t1",
                "2026-11-20T10:00:02Z",
                decision={"decision": "accept", "source": "user_temporary"},
            ),
        ],
    )
    result = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [
            sys.executable,
            str(PLUGIN_SCRIPTS / "collect.py"),
            "collect",
            *LOCK,
            "--data-dir",
            str(data_dir),
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
        env=config_env(root),
    )
    assert result.returncode == 0, result.stdout + result.stderr
    assert envelope(result)["data"]["ingested"] == 1
    store = data_dir / "audit-sessions" / "store" / "v2" / "local"
    (record_path,) = store.glob("p-*/sess-p.json")
    stored_record = json.loads(record_path.read_text(encoding="utf-8"))
    assert "permission_log" not in stored_record["friction"]
    assert [e["kind"] for e in stored_record["friction"]["events"]] == [
        "prompt-approved"
    ]
    log = json.loads(
        (store / "permissions" / "sess-p.json").read_text(encoding="utf-8")
    )
    assert (log["schema"], log["session_id"], log["time"]["end"]) == (
        "permission-log/v1",
        "sess-p",
        "2026-11-20T10:00:02Z",
    )
    assert [(e["kind"], e["source"], e["input"]) for e in log["events"]] == [
        ("prompt-approved", "user_temporary", "git push")
    ]


def collect_once(root: Path, data_dir: Path) -> dict:
    result = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [
            sys.executable,
            str(PLUGIN_SCRIPTS / "collect.py"),
            "collect",
            *LOCK,
            "--data-dir",
            str(data_dir),
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
        env=config_env(root),
    )
    return envelope(result)["data"]


def test_a_failed_log_write_leaves_the_session_to_be_read_again(tmp_path):
    root, data_dir = tmp_path / "projects", tmp_path / "data"
    write_session(
        root,
        "sess-f",
        [
            call("t1", "git push", "2026-11-20T10:00:01Z"),
            outcome(
                "t1",
                "2026-11-20T10:00:02Z",
                decision={"decision": "accept", "source": "user_temporary"},
            ),
        ],
    )
    store = data_dir / "audit-sessions" / "store" / "v2" / "local"
    blocker = store / "permissions" / "sess-f.json"
    blocker.mkdir(parents=True)
    first = collect_once(root, data_dir)
    assert (first["ingested"], [f["session_id"] for f in first["failed"]]) == (
        0,
        ["sess-f"],
    )
    assert list(store.glob("p-*/sess-f.json")) == []
    blocker.rmdir()
    second = collect_once(root, data_dir)
    assert (second["ingested"], second["failed"]) == (1, [])
    assert len(list(store.glob("p-*/sess-f.json"))) == 1
    assert blocker.is_file()


def stored(path: Path, end: float) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(end))
    path.write_text(json.dumps({"time": {"end": stamp}}), encoding="utf-8")


def test_a_permission_log_outlives_its_record_for_a_year(tmp_path):
    now, day = time.time(), 86400
    store = tmp_path / "store"
    stored(store / "local" / "p-x" / "old.json", now - 200 * day)
    stored(store / "local" / "permissions" / "old.json", now - 200 * day)
    stored(store / "local" / "permissions" / "older.json", now - 400 * day)
    pruned = collect.prune(
        store, now - 180 * day, ["local"], now - collect.PERMISSION_RETENTION_DAYS * day
    )
    assert pruned == 2
    assert sorted(p.relative_to(store).as_posix() for p in store.rglob("*.json")) == [
        "local/permissions/old.json"
    ]


def test_a_record_retention_longer_than_a_year_keeps_the_log_as_long(tmp_path):
    now, day = time.time(), 86400
    store = tmp_path / "store"
    stored(store / "local" / "permissions" / "older.json", now - 400 * day)
    assert collect.prune(store, now - 500 * day, ["local"], now - 365 * day) == 0
