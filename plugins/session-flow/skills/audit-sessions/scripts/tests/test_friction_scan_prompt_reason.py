# test-scope: plugins/session-flow/.claude-plugin/plugin.json

from __future__ import annotations

import copy
import importlib.util
import json
import sys
from pathlib import Path
from typing import Any, cast

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_friction_scan import call  # noqa: E402

_TESTS_DIR = Path(__file__).resolve().parent
_FIXTURES = _TESTS_DIR / "fixtures"
_PLUGIN_SCRIPTS = _TESTS_DIR.parents[3] / "scripts"


def _load_friction_scan() -> Any:
    spec = importlib.util.spec_from_file_location(
        "friction_scan", _PLUGIN_SCRIPTS / "friction_scan.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _load_jsonl_record(relpath: str, index: int) -> dict[str, Any]:
    lines = (_FIXTURES / relpath).read_text(encoding="utf-8").splitlines()
    return cast(dict[str, Any], json.loads(lines[index]))


def _captured_hook_attachment(
    tool_use_id: str, command: str | None = None
) -> dict[str, Any]:
    record = copy.deepcopy(_load_jsonl_record("drift/observer-0001.jsonl", 0))
    attachment = cast(dict[str, Any], record["attachment"])
    attachment["toolUseID"] = tool_use_id
    if command is not None:
        attachment["command"] = command
    return record


def _captured_approved_hook_prompt(tool_use_id: str) -> dict[str, Any]:
    record = copy.deepcopy(_load_jsonl_record("friction/user-rejected-kinds.jsonl", 1))
    record.pop("toolDenialKind", None)
    record["toolUseResult"] = {"stdout": ""}
    decision = cast(dict[str, Any], record["permissionDecision"])
    decision["decision"] = "accept"
    decision["source"] = "user_temporary"
    message = cast(dict[str, Any], record["message"])
    content = cast(list[dict[str, Any]], message["content"])
    content[0]["tool_use_id"] = tool_use_id
    content[0]["is_error"] = False
    content[0]["content"] = ""
    return record


def test_an_allow_rule_match_is_not_an_approved_prompt() -> None:
    friction_scan = _load_friction_scan()
    cases: list[tuple[dict[str, str], list[str]]] = [
        ({"decision": "accept", "source": "user_temporary"}, ["prompt-approved"]),
        ({"decision": "accept", "source": "user_permanent", "reasonType": "rule"}, []),
        ({"decision": "accept", "source": "user_temporary", "reasonType": "rule"}, []),
    ]
    for decision, kinds in cases:
        scan: Any = friction_scan.FrictionScan("/w/repo")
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
    scan: Any = _load_friction_scan().FrictionScan("/w/repo")
    scan.start_file("main", None)
    for rec in records:
        scan.add(rec)
    return cast(list[dict[str, Any]], scan.events), cast(
        dict[tuple[str, str], int], scan.counts
    )


def test_prompt_approved_carries_reason_code_and_single_hook_from_captured_records() -> (
    None
):
    hook_rec = _captured_hook_attachment("toolu_a")
    prompt_rec = _captured_approved_hook_prompt("toolu_a")
    events, counts = _scan_prompt_records(
        [
            call("toolu_a", "Bash", command="cd /w/repo && git push origin feat"),
            hook_rec,
            prompt_rec,
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert event["reason_code"] == "hook:PreToolUse"
    assert event["hook"] == "Checking git commands..."
    assert ("main", "prompt-approved/Checking git commands...") in counts


def test_prompt_approved_omits_hook_when_multiple_pretool_hooks_ran() -> None:
    first_hook = _captured_hook_attachment(
        "toolu_b", command="Checking git commands..."
    )
    second_hook = _captured_hook_attachment("toolu_b", command="Checking worktree...")
    prompt_rec = _captured_approved_hook_prompt("toolu_b")
    events, counts = _scan_prompt_records(
        [
            call("toolu_b", "Bash", command="cd /w/repo && git push origin feat"),
            first_hook,
            second_hook,
            prompt_rec,
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert event["reason_code"] == "hook:PreToolUse"
    assert "hook" not in event
    assert ("main", "prompt-approved") in counts


def test_prompt_approved_without_reason_code_omits_reason_code_and_hook() -> None:
    prompt_rec = _captured_approved_hook_prompt("toolu_c")
    cast(dict[str, Any], prompt_rec["permissionDecision"]).pop("reasonCode", None)
    events, counts = _scan_prompt_records(
        [
            call("toolu_c", "Bash", command="npm test"),
            prompt_rec,
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert "reason_code" not in event
    assert "hook" not in event
    assert ("main", "prompt-approved") in counts
