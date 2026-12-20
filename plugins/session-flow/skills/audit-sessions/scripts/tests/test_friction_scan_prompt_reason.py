# test-scope: plugins/session-flow/.claude-plugin/plugin.json

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, cast

import friction_scan
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_friction_scan import call  # noqa: E402


@pytest.mark.parametrize(
    ("decision", "kinds"),
    [
        ({"decision": "accept", "source": "user_temporary"}, ["prompt-approved"]),
        ({"decision": "accept", "source": "user_permanent", "reasonType": "rule"}, []),
        ({"decision": "accept", "source": "user_temporary", "reasonType": "rule"}, []),
    ],
)
def test_an_allow_rule_match_is_not_an_approved_prompt(
    decision: dict[str, str], kinds: list[str]
):
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("sub", "a")
    scan.add(
        {
            "type": "assistant",
            "message": {
                "content": [
                    {
                        "type": "tool_use",
                        "id": "t1",
                        "name": "WebFetch",
                        "input": {"url": "https://example.com/docs"},
                    }
                ]
            },
        }
    )
    scan.add(
        {
            "type": "user",
            "permissionDecision": decision,
            "message": {
                "content": [
                    {"type": "tool_result", "tool_use_id": "t1", "content": "ok"}
                ]
            },
        }
    )
    assert [event["kind"] for event in scan.events] == kinds


def _scan_prompt_records(
    records: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], dict[tuple[str, str], int]]:
    scan: Any = cast(Any, friction_scan).FrictionScan("/w/repo")
    scan.start_file("main", None)
    for rec in records:
        scan.add(rec)
    return cast(list[dict[str, Any]], scan.events), cast(
        dict[tuple[str, str], int], scan.counts
    )


def test_prompt_approved_carries_reason_code_and_asking_hook_name() -> None:
    events, counts = _scan_prompt_records(
        [
            call("t1", "Bash", command="cd /w/repo && git push origin feat"),
            {
                "type": "attachment",
                "attachment": {
                    "type": "hook_success",
                    "hookName": "PreToolUse:Bash",
                    "hookEvent": "PreToolUse",
                    "command": "bash silent-check.sh",
                    "toolUseID": "t1",
                    "stdout": "",
                },
            },
            {
                "type": "attachment",
                "attachment": {
                    "type": "hook_success",
                    "hookName": "PreToolUse:Bash",
                    "hookEvent": "PreToolUse",
                    "command": "bash guard.sh",
                    "toolUseID": "t1",
                    "stdout": json.dumps(
                        {
                            "hookSpecificOutput": {
                                "hookEventName": "PreToolUse",
                                "permissionDecision": "ask",
                                "permissionDecisionReason": "Confirm push",
                            }
                        }
                    ),
                },
            },
            {
                "type": "user",
                "timestamp": "2026-11-01T10:00:05Z",
                "permissionDecision": {
                    "decision": "accept",
                    "source": "user_temporary",
                    "reasonCode": "hook:PreToolUse",
                },
                "message": {
                    "content": [
                        {"type": "tool_result", "tool_use_id": "t1", "content": "ok"}
                    ]
                },
            },
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert event["reason_code"] == "hook:PreToolUse"
    assert event["hook"] == "bash guard.sh"
    assert ("main", "prompt-approved/bash guard.sh") in counts


def test_prompt_approved_without_reason_code_omits_reason_code_and_hook() -> None:
    events, counts = _scan_prompt_records(
        [
            call("t1", "Bash", command="npm test"),
            {
                "type": "user",
                "timestamp": "2026-11-01T10:00:05Z",
                "permissionDecision": {
                    "decision": "accept",
                    "source": "user_temporary",
                },
                "message": {
                    "content": [
                        {"type": "tool_result", "tool_use_id": "t1", "content": "ok"}
                    ]
                },
            },
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert "reason_code" not in event
    assert "hook" not in event
    assert ("main", "prompt-approved") in counts
