# test-scope: plugins/session-flow/.claude-plugin/plugin.json plugins/session-flow/skills/audit-friction/scripts/friction.py

from __future__ import annotations

import importlib.util
import json
import os
import sys
from pathlib import Path
from typing import Any
from unittest import mock

SCRIPTS = Path(__file__).resolve().parents[1]
COLLECT = SCRIPTS.parents[2] / "scripts" / "collect.py"
sys.path.insert(0, str(COLLECT.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_friction import data_of, friction  # noqa: E402


def load_friction_module() -> Any:
    spec = importlib.util.spec_from_file_location("friction", SCRIPTS / "friction.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def test_cause_hint_classifies_prompt_approved_reason_codes() -> None:
    friction_module = load_friction_module()
    cases: list[tuple[str | None, list[str], list[dict[str, Any]], str]] = [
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
    ]
    for reason_code, flags, matched, expected in cases:
        event: dict[str, Any] = {"kind": "prompt-approved", "flags": flags}
        assert (
            friction_module.cause_hint(event, matched, reason_code=reason_code)
            == expected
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


def test_a_time_without_an_offset_is_read_as_utc(tmp_path: Path) -> None:
    folder = tmp_path / "audit-sessions" / "store" / "v2" / "local" / "p-demo"
    folder.mkdir(parents=True)
    for sid, at in (("before", "2026-09-07T22:00:00"), ("on", "2026-09-08T22:00:00")):
        record = {
            "schema": "session-record/v2",
            "session_id": sid,
            "time": {"start": at, "end": at},
        }
        (folder / f"{sid}.json").write_text(json.dumps(record), encoding="utf-8")
    args = ("mine", "--data-dir", str(tmp_path), "--since", "2026-09-08")
    with mock.patch.dict(os.environ, {"TZ": "Etc/GMT+5"}):
        kept = [
            data_of(friction(*args, "--until", "2026-09-08", "--session", sid))
            for sid in ("before", "on")
        ]
    assert [data["sessions"] for data in kept] == [0, 1]
