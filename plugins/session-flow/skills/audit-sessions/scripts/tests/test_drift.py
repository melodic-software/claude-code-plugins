# test-scope: plugins/session-flow/.claude-plugin/plugin.json
"""Drift guard tests: census.py's aggregate and classifier, and the `census`/`drift` subcommands.

Classifier cases build store records in memory; the CLI cases read the synthetic store
`drift/store/` (records `drift-s1.json`, `drift-s2.json`, `drift-s3.json`, `drift-s4.json`, census
and unknown blocks only), and the collector case ingests the hand-written
`drift/usage/proj-u/usage-0001.jsonl`: msg_M's second record carries usage merged from a cumulative
message_delta (input and cache counts up), msg_D dips on input and recovers on its last record, and
msg_R's last record is below its first on input tokens. The denial-kind and subagent-file cases
collect transcripts they write under `tmp_path`. The observer canary cases collect
`drift/observer-0001.jsonl`, three transcript lines copied from the observer harness fixtures
`hooks/observer-harness.hook-timing.ts` and `hooks/observer-harness.transcript.ts` (a hook_success
attachment, a Stop hook summary and a credential_org attachment), as is and with the watched key
removed. The bundled
`reference/canaries.json` is checked for shape.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any, cast

from conftest import FIXTURES, collect_cli, envelope, run_cli

import census
import pytest

DRIFT_STORE = FIXTURES / "drift" / "store"
OBSERVER_FIXTURE = FIXTURES / "drift" / "observer-0001.jsonl"
TOKENS = {
    "key": "usage_key:input_tokens",
    "record_type": "assistant",
    "feeds": ["tokens.main"],
}
REGRESS = {
    "key": "invariant:usage_regress",
    "record_type": "assistant",
    "expect": "absent",
    "feeds": ["tokens.main"],
}
OBSERVER_CANARIES = {
    "key_path:attachment:attachment.durationMs": "attachment_type:hook_success",
    "key_path:system:hookInfos[].command": "system_subtype:stop_hook_summary",
    "key_path:attachment:attachment.organizationUuid": "attachment_type:credential_org",
}


def rec(session_id: str, buckets: dict, unknown: dict | None = None) -> dict:
    return {
        "schema": "session-record/v2",
        "session_id": session_id,
        "census": buckets,
        "unknown": {"record_types": unknown or {}, "system_subtypes": {}},
    }


def drift(records, canaries=(), *, min_count=20, versions=2, session_floor=1):
    return census.drift(
        records,
        list(canaries),
        min_count=min_count,
        versions=versions,
        session_floor=session_floor,
    )


def classes(result: dict, cls: str) -> list[str]:
    return [c["key"] for c in result["changes"] if c["class"] == cls]


def test_aggregate_sums_records_sessions_and_keys():
    records = [
        rec("a", {"1.0.1|*": {"record_type:user": 3, "key_path:user:x": 2}}),
        rec("b", {"1.0.1|*": {"record_type:user": 4, "record_type:system": 1}}),
    ]
    agg = census.aggregate(records)
    assert agg["1.0.1|*"] == {
        "records": 8,
        "sessions": 2,
        "keys": {"record_type:user": 7, "key_path:user:x": 2, "record_type:system": 1},
    }


def test_aggregate_filters_by_version_and_model():
    records = [
        rec(
            "a",
            {
                "1.0.1|*": {"record_type:user": 1},
                "1.0.1|m": {"record_type:assistant": 1},
                "1.0.2|m": {"record_type:assistant": 2},
            },
        )
    ]
    assert set(census.aggregate(records, version="1.0.1")) == {"1.0.1|*", "1.0.1|m"}
    assert set(census.aggregate(records, model="m")) == {"1.0.1|m", "1.0.2|m"}


def test_new_needs_min_count_in_newest_and_absence_before():
    base = {"record_type:user": 30}
    records = [
        rec("a", {"1.0.1|*": dict(base)}),
        rec(
            "b",
            {"1.0.2|*": {**base, "key_path:user:loud": 25, "key_path:user:quiet": 5}},
        ),
    ]
    result = drift(records)
    assert classes(result, "new") == ["key_path:user:loud"]
    assert result["window"]["newest_version"] == "1.0.2"


def test_new_is_not_reported_for_a_model_never_seen_before():
    records = [
        rec("a", {"1.0.1|*": {"record_type:user": 30}}),
        rec(
            "b",
            {
                "1.0.2|*": {"record_type:user": 30},
                "1.0.2|fresh-model": {"record_type:assistant": 30},
            },
        ),
    ]
    assert classes(drift(records), "new") == []


def test_vanished_needs_min_count_in_the_baseline():
    records = [
        rec(
            "a",
            {
                "1.0.1|*": {
                    "record_type:user": 30,
                    "key_path:user:big": 25,
                    "key_path:user:rare": 5,
                }
            },
        ),
        rec("b", {"1.0.2|*": {"record_type:user": 30}}),
        rec("c", {"1.0.3|*": {"record_type:user": 30}}),
    ]
    result = drift(records)
    assert classes(result, "vanished") == ["key_path:user:big"]
    change = next(c for c in result["changes"] if c["class"] == "vanished")
    assert change["last_seen_version"] == "1.0.1"
    assert result["window"]["baseline_versions"] == ["1.0.1"]


def test_vanished_needs_absence_in_every_recent_qualifying_version():
    records = [
        rec("a", {"1.0.1|*": {"record_type:user": 30, "key_path:user:k": 30}}),
        rec("b", {"1.0.2|*": {"record_type:user": 30, "key_path:user:k": 1}}),
        rec("c", {"1.0.3|*": {"record_type:user": 30}}),
    ]
    assert classes(drift(records), "vanished") == []


def test_vanish_window_skips_versions_below_min_count():
    records = [
        rec("a", {"1.0.1|*": {"record_type:user": 30, "key_path:user:k": 30}}),
        rec("b", {"1.0.2|*": {"record_type:user": 30}}),
        rec("c", {"1.0.3|*": {"record_type:user": 5}}),
        rec("d", {"1.0.4|*": {"record_type:user": 30}}),
    ]
    result = drift(records)
    assert classes(result, "vanished") == ["key_path:user:k"]
    assert result["window"]["newest_version"] == "1.0.4"
    assert result["window"]["baseline_versions"] == ["1.0.1"]


def test_key_still_seen_in_a_thin_recent_version_has_not_vanished():
    records = [
        rec("a", {"1.0.1|*": {"record_type:user": 30, "key_path:user:k": 30}}),
        rec("b", {"1.0.2|*": {"record_type:user": 30}}),
        rec("c", {"1.0.3|*": {"record_type:user": 5, "key_path:user:k": 5}}),
        rec("d", {"1.0.4|*": {"record_type:user": 30}}),
    ]
    assert classes(drift(records), "vanished") == []


@pytest.mark.parametrize(
    ("later_m_versions", "vanished"),
    [((), []), (("1.0.5", "1.0.6"), ["key_path:assistant:k"])],
    ids=["one-m-version-without-k", "three-m-versions-without-k"],
)
def test_vanish_window_counts_only_versions_where_the_model_has_min_count_records(
    later_m_versions, vanished
):
    records = [
        rec(
            "a", {"1.0.1|m": {"record_type:assistant": 30, "key_path:assistant:k": 30}}
        ),
        rec("b", {"1.0.2|*": {"record_type:user": 30}}),
        rec("c", {"1.0.3|*": {"record_type:user": 30}}),
        rec("d", {"1.0.4|m": {"record_type:assistant": 30}}),
        *(rec(v, {f"{v}|m": {"record_type:assistant": 30}}) for v in later_m_versions),
    ]
    assert classes(drift(records, versions=3), "vanished") == vanished


def test_unknown_version_bucket_is_outside_every_window():
    records = [
        rec("u", {"unknown|*": {"record_type:user": 500, "key_path:user:ghost": 500}}),
        rec("a", {"1.0.1|*": {"record_type:user": 30}}),
        rec("b", {"1.0.2|*": {"record_type:user": 30}}),
        rec("c", {"1.0.3|*": {"record_type:user": 30}}),
    ]
    result = drift(records)
    assert result["window"]["newest_version"] == "1.0.3"
    assert result["window"]["baseline_versions"] == ["1.0.1"]
    assert result["changes"] == []


def test_canary_lost_when_newest_version_has_its_record_type_but_not_the_key():
    records = [
        rec(
            "a",
            {"1.0.1|m": {"record_type:assistant": 30, "usage_key:input_tokens": 30}},
        ),
        rec("b", {"1.0.2|m": {"record_type:assistant": 30}}),
    ]
    result = drift(records, [TOKENS])
    assert classes(result, "canary-lost") == ["usage_key:input_tokens"]
    assert result["degraded_metrics"] == ["tokens.main"]
    assert result["counts"]["canary-lost"] == 1


@pytest.mark.parametrize(
    ("assistant_records", "session_floor"),
    [(10, 1), (30, 2)],
    ids=["below-min-count", "below-session-floor"],
)
def test_canary_holds_when_the_newest_version_is_too_thin(
    assistant_records, session_floor
):
    records = [
        rec(
            "a",
            {"1.0.1|m": {"record_type:assistant": 30, "usage_key:input_tokens": 30}},
        ),
        rec(
            "b",
            {
                "1.0.2|*": {"record_type:user": 30},
                "1.0.2|m": {"record_type:assistant": assistant_records},
            },
        ),
    ]
    result = drift(records, [TOKENS], session_floor=session_floor)
    assert classes(result, "canary-lost") == []
    assert result["degraded_metrics"] == []


def test_session_floor_counts_only_sessions_holding_the_population():
    hooks = {
        "key": "key_path:system:hookInfos[].durationMs",
        "record_type": "system",
        "population": "system_subtype:stop_hook_summary",
        "feeds": ["hooks.stop_ms"],
    }
    records = [
        rec(
            "a",
            {
                "1.0.2|*": {
                    "record_type:system": 25,
                    "system_subtype:stop_hook_summary": 25,
                }
            },
        ),
        rec("b", {"1.0.2|*": {"record_type:user": 30}}),
        rec("c", {"1.0.2|*": {"record_type:user": 30}}),
    ]
    assert drift(records, [hooks], session_floor=3)["degraded_metrics"] == []


def test_malformed_store_values_are_ignored():
    records = [
        rec("a", {"1.0.2|*": {"record_type:user": 30, "key_path:user:flag": True}}),
        {
            "schema": "session-record/v2",
            "session_id": "b",
            "census": ["not", "a", "map"],
            "unknown": {"record_types": ["mode"]},
        },
    ]
    result = drift(records)
    assert census.aggregate(records)["1.0.2|*"]["keys"] == {"record_type:user": 30}
    assert result["counts"]["unknown-record-type"] == 0


def test_canary_population_narrows_to_its_subtype():
    hooks = {
        "key": "key_path:system:hookInfos[].durationMs",
        "record_type": "system",
        "population": "system_subtype:stop_hook_summary",
        "feeds": ["hooks.stop_ms"],
    }
    without_hooks = [rec("a", {"1.0.2|*": {"record_type:system": 30}})]
    assert drift(without_hooks, [hooks])["degraded_metrics"] == []
    lost = [
        rec(
            "a",
            {
                "1.0.2|*": {
                    "record_type:system": 30,
                    "system_subtype:stop_hook_summary": 25,
                }
            },
        )
    ]
    assert drift(lost, [hooks])["degraded_metrics"] == ["hooks.stop_ms"]


@pytest.mark.parametrize(("regressions", "lost"), [(0, False), (2, False), (20, True)])
def test_invariant_canary_lost_when_last_records_regress_at_min_count(
    regressions, lost
):
    records = [
        rec(
            "a",
            {
                "1.0.2|m": {
                    "record_type:assistant": 30,
                    "invariant:usage_regress": regressions,
                }
            },
        )
    ]
    result = drift(records, [REGRESS])
    assert classes(result, "canary-lost") == (
        ["invariant:usage_regress"] if lost else []
    )
    assert result["degraded_metrics"] == (["tokens.main"] if lost else [])


def test_bundled_token_canary_checks_regression_not_disagreement():
    keys = {
        c["key"]: c for c in census.load_canaries(census.BUNDLED_CANARIES)["canaries"]
    }
    assert "invariant:usage_split" not in keys
    assert keys["invariant:usage_regress"]["expect"] == "absent"
    assert {"tokens.main", "tokens.sub"} <= set(
        keys["invariant:usage_regress"]["feeds"]
    )


@pytest.mark.parametrize(
    ("invariant", "population", "metric"),
    [
        ("invariant:active_over_wall", "record_type:assistant", "time.active_s"),
        (
            "invariant:stop_wait_over_sum",
            "system_subtype:stop_hook_summary",
            "hooks.stop_ms",
        ),
    ],
)
def test_bundled_time_invariant_canaries_fire_on_a_violating_record(
    invariant, population, metric
):
    canaries = [
        c
        for c in census.load_canaries(census.BUNDLED_CANARIES)["canaries"]
        if c["key"] == invariant
    ]
    assert canaries
    held = [
        rec(
            "a",
            {
                "1.0.2|*": {
                    "record_type:assistant": 30,
                    "record_type:system": 30,
                    population: 30,
                }
            },
        )
    ]
    violating = [
        rec(
            "a",
            {
                "1.0.2|*": {
                    "record_type:assistant": 30,
                    "record_type:system": 30,
                    population: 30,
                    invariant: 1,
                }
            },
        )
    ]
    assert classes(drift(held, canaries, min_count=1), "canary-lost") == []
    result = drift(violating, canaries, min_count=1)
    assert classes(result, "canary-lost") == [invariant]
    assert metric in result["degraded_metrics"]


def test_no_canary_feeds_active_time_from_the_turn_duration_record():
    canaries = census.load_canaries(census.BUNDLED_CANARIES)["canaries"]
    assert not [
        c
        for c in canaries
        if "time.active_s" in c["feeds"] and "turn_duration" in json.dumps(c)
    ]


def test_unknown_record_types_surface_with_counts():
    records = [
        rec("a", {"1.0.1|*": {"record_type:mode": 3}}, unknown={"mode": 3}),
        rec(
            "b",
            {"1.0.2|*": {"record_type:mode": 2, "record_type:relocated": 1}},
            unknown={"mode": 2, "relocated": 1},
        ),
    ]
    result = drift(records)
    rows = {
        c["key"]: c for c in result["changes"] if c["class"] == "unknown-record-type"
    }
    assert {k: v["count"] for k, v in rows.items()} == {"mode": 5, "relocated": 1}
    assert rows["mode"]["last_seen_version"] == "1.0.2"
    assert result["counts"]["unknown-record-type"] == 2


def test_collector_counts_only_a_last_record_below_an_earlier_one(
    data_dir, copy_fixture
):
    root = copy_fixture("drift/usage")
    collected = collect_cli(data_dir, root)
    assert collected.returncode == 0, collected.stderr
    (stored,) = census.store_dir(data_dir).glob("local/p-*/usage-0001.json")
    record = json.loads(stored.read_text(encoding="utf-8"))
    assert record["census"]["2.0.9|model-s"]["invariant:usage_regress"] == 1
    tokens = record["tokens"]["main"]
    assert (tokens["input"], tokens["cache_read"], tokens["cache_creation"]) == (
        8 + 5 + 4,
        1500 * 3,
        350,
    )


def write_transcript(path: Path, version: str, records: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    lines = (
        json.dumps(
            {
                "sessionId": path.stem,
                "version": version,
                "timestamp": f"2026-09-30T10:00:{i:02d}Z",
                **r,
            }
        )
        for i, r in enumerate(records)
    )
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def denied(n: int, kind: str) -> dict:
    return {
        "type": "user",
        "uuid": f"u-{n}",
        "toolDenialKind": kind,
        "message": {"role": "user", "content": "denied"},
    }


def agent_call(tool: str) -> dict:
    block = {
        "type": "tool_use",
        "id": "toolu_A1",
        "name": tool,
        "input": {"prompt": "look"},
    }
    return {
        "type": "assistant",
        "uuid": "a-1",
        "message": {
            "id": "msg_A",
            "role": "assistant",
            "model": "model-s",
            "content": [block],
        },
    }


def agent_result(is_error: bool) -> dict:
    block = {
        "type": "tool_result",
        "tool_use_id": "toolu_A1",
        "content": "done",
        "is_error": is_error,
    }
    return {
        "type": "user",
        "uuid": "u-r",
        "message": {"role": "user", "content": [block]},
    }


def collect(data_dir: Path, root: Path) -> dict[str, dict[str, Any]]:
    collected = collect_cli(data_dir, root)
    assert collected.returncode == 0, collected.stderr
    store = cast(Path, census.store_dir(data_dir))
    return {
        path.stem: json.loads(path.read_text(encoding="utf-8"))
        for path in store.glob("local/p-*/*.json")
    }


def strip_path(node: Any, parts: list[str]) -> None:
    head, *rest = parts
    if not isinstance(node, dict):
        return
    mapping = cast(dict[str, Any], node)
    name = head.removesuffix("[]")
    if not rest:
        mapping.pop(name, None)
        return
    child: Any = mapping.get(name)
    items = (
        cast(list[Any], child)
        if head.endswith("[]") and isinstance(child, list)
        else [child]
    )
    for item in items:
        strip_path(item, rest)


def collect_observer_fixture(
    root: Path, data_dir: Path, strip: str = ""
) -> dict[str, Any]:
    lines: list[Any] = [
        json.loads(line)
        for line in OBSERVER_FIXTURE.read_text(encoding="utf-8").splitlines()
    ]
    for line in lines if strip else []:
        strip_path(line, strip.split("."))
    write_transcript(root / "proj-o" / "observer-0001.jsonl", "2.1.332", lines)
    (record,) = collect(data_dir, root).values()
    return record


@pytest.mark.parametrize(("key", "population"), OBSERVER_CANARIES.items())
def test_bundled_observer_canary_reports_its_key_lost_from_collected_transcripts(
    tmp_path: Path, data_dir: Path, key: str, population: str
) -> None:
    bundled = cast(
        list[dict[str, Any]],
        census.load_canaries(census.BUNDLED_CANARIES)["canaries"],
    )
    canaries = [c for c in bundled if c["key"] == key]
    assert [(c.get("population"), c["feeds"]) for c in canaries] == [(population, [])]
    lost_data = tmp_path / "data-lost"
    lost_data.mkdir()
    held = collect_observer_fixture(tmp_path / "held" / "projects", data_dir)
    lost = collect_observer_fixture(
        tmp_path / "lost" / "projects", lost_data, key.split(":", 2)[2]
    )
    for record, count in ((held, 1), (lost, 0)):
        row: dict[str, int] = record["census"]["2.1.332|*"]
        assert (row.get(key, 0), row[population]) == (count, 1)
    held_result = cast(dict[str, Any], drift([held], canaries, min_count=1))
    lost_result = cast(dict[str, Any], drift([lost], canaries, min_count=1))
    assert classes(held_result, "canary-lost") == []
    assert classes(lost_result, "canary-lost") == [key]
    assert lost_result["degraded_metrics"] == []


def test_drift_cli_reports_a_denial_kind_first_seen_in_the_newest_version(
    tmp_path, data_dir, canaries_file
):
    root = tmp_path / "projects"
    write_transcript(root / "proj-d" / "deny-0001.jsonl", "1.0.1", [denied(1, "rule")])
    write_transcript(
        root / "proj-d" / "deny-0002.jsonl",
        "1.0.2",
        [denied(1, "rule"), denied(2, "fresh")],
    )
    collect(data_dir, root)
    result = run_cli(
        "collect.py",
        "drift",
        "--data-dir",
        str(data_dir),
        "--min-count",
        "1",
        "--versions",
        "1",
        "--session-floor",
        "1",
        "--canaries",
        str(canaries_file),
    )
    assert result.returncode == 1, result.stdout + result.stderr
    new = [
        c
        for c in envelope(result)["data"]["changes"]
        if c["class"] == "new" and c["key"].startswith("denial_kind:")
    ]
    assert [(c["key"], c["first_seen_version"]) for c in new] == [
        ("denial_kind:fresh", "1.0.2")
    ]


@pytest.mark.parametrize("tool", ["Agent", "Task"])
def test_collector_counts_a_returned_agent_call_without_a_subagent_file(
    tmp_path, data_dir, tool
):
    root = tmp_path / "projects"
    write_transcript(
        root / "proj-g" / "gap-0001.jsonl",
        "2.0.9",
        [agent_call(tool), agent_result(False)],
    )
    write_transcript(
        root / "proj-g" / "kept-0001.jsonl",
        "2.0.9",
        [agent_call(tool), agent_result(False)],
    )
    write_transcript(
        root / "proj-g" / "kept-0001" / "subagents" / "agent-a1.jsonl",
        "2.0.9",
        [denied(1, "rule")],
    )
    write_transcript(
        root / "proj-g" / "failed-0001.jsonl",
        "2.0.9",
        [agent_call(tool), agent_result(True)],
    )
    write_transcript(root / "proj-g" / "open-0001.jsonl", "2.0.9", [agent_call(tool)])
    write_transcript(root / "proj-g" / "solo-0001.jsonl", "2.0.9", [denied(1, "rule")])
    records = collect(data_dir, root)
    missing = {
        s: sum(
            row.get("invariant:subagent_files_missing", 0)
            for row in r["census"].values()
        )
        for s, r in records.items()
    }
    assert missing == {
        "gap-0001": 1,
        "kept-0001": 0,
        "failed-0001": 0,
        "open-0001": 0,
        "solo-0001": 0,
    }
    assert (
        records["gap-0001"]["census"]["2.0.9|model-s"][
            "invariant:subagent_files_missing"
        ]
        == 1
    )


def test_bundled_subagent_gap_canary_degrades_the_subagent_count():
    canaries = [
        c
        for c in census.load_canaries(census.BUNDLED_CANARIES)["canaries"]
        if c["key"] == "invariant:subagent_files_missing"
    ]
    assert [c["expect"] for c in canaries] == ["absent"]
    held = [
        rec(
            "a",
            {
                "1.0.2|m": {
                    "record_type:assistant": 30,
                    "invariant:subagent_files_missing": 2,
                }
            },
        )
    ]
    gaps = [
        rec(
            "a",
            {
                "1.0.2|m": {
                    "record_type:assistant": 30,
                    "invariant:subagent_files_missing": 20,
                }
            },
        )
    ]
    assert drift(held, canaries)["degraded_metrics"] == []
    assert drift(gaps, canaries)["degraded_metrics"] == ["subagents.count"]


@pytest.fixture
def canaries_file(tmp_path: Path) -> Path:
    path = tmp_path / "canaries.json"
    path.write_text(
        json.dumps({"schema": "audit-sessions.canaries/v1", "canaries": [TOKENS]}),
        encoding="utf-8",
    )
    return path


def test_drift_cli_reports_each_class_and_exits_1(canaries_file):
    result = run_cli(
        "collect.py",
        "drift",
        "--data-dir",
        str(DRIFT_STORE),
        "--min-count",
        "20",
        "--versions",
        "2",
        "--session-floor",
        "2",
        "--canaries",
        str(canaries_file),
    )
    assert result.returncode == 1, result.stderr
    env = envelope(result)
    assert env["schema"] == "audit-sessions.drift/v1"
    assert env["status"] == "warning"
    data = env["data"]
    assert data["counts"] == {
        "new": 1,
        "vanished": 1,
        "canary-lost": 1,
        "unknown-record-type": 1,
    }
    assert data["degraded_metrics"] == ["tokens.main"]
    assert data["window"] == {
        "newest_version": "2.0.3",
        "baseline_versions": ["2.0.1"],
        "min_count": 20,
        "versions_n": 2,
    }


def test_drift_cli_passes_when_nothing_moved(tmp_path, canaries_file):
    sessions = tmp_path / "audit-sessions" / "store" / "v2" / "local" / "p-0000000000aa"
    sessions.mkdir(parents=True)
    for name in ("drift-s1.json", "drift-s2.json"):
        source = (
            DRIFT_STORE
            / "audit-sessions"
            / "store"
            / "v2"
            / "local"
            / "p-0000000000aa"
            / name
        )
        (sessions / name).write_text(
            source.read_text(encoding="utf-8"), encoding="utf-8"
        )
    result = run_cli(
        "collect.py",
        "drift",
        "--data-dir",
        str(tmp_path),
        "--canaries",
        str(canaries_file),
    )
    assert result.returncode == 0, result.stdout
    assert envelope(result)["data"]["changes"] == []


def test_census_cli_filters():
    result = run_cli(
        "collect.py",
        "census",
        "--data-dir",
        str(DRIFT_STORE),
        "--version",
        "2.0.3",
        "--model",
        "*",
    )
    assert result.returncode == 0, result.stderr
    env = envelope(result)
    assert env["schema"] == "audit-sessions.census/v1"
    assert list(env["data"]["census"]) == ["2.0.3|*"]
    assert env["data"]["census"]["2.0.3|*"]["sessions"] == 2


@pytest.mark.parametrize("make_store", [False, True], ids=["no-data-dir", "no-store"])
def test_cli_missing_store_exits_2(tmp_path, make_store):
    data = tmp_path / "data"
    if make_store:
        data.mkdir()
    for command in ("census", "drift"):
        result = run_cli("collect.py", command, "--data-dir", str(data))
        assert result.returncode == 2
        assert envelope(result)["status"] == "error"


@pytest.mark.parametrize(
    "canaries",
    [
        {"key": "usage_key:input_tokens", "feeds": ["tokens.main"]},
        "not-a-list",
        [{"key": "x", "record_type": "user", "feeds": "tokens.main"}],
    ],
    ids=["no-record-type", "not-a-list", "feeds-not-a-list"],
)
def test_drift_cli_malformed_canaries_exit_2(tmp_path, canaries):
    path = tmp_path / "canaries.json"
    entries = canaries if isinstance(canaries, (str, list)) else [canaries]
    path.write_text(
        json.dumps({"schema": "audit-sessions.canaries/v1", "canaries": entries}),
        encoding="utf-8",
    )
    result = run_cli(
        "collect.py", "drift", "--data-dir", str(DRIFT_STORE), "--canaries", str(path)
    )
    assert result.returncode == 2, result.stdout + result.stderr
    assert envelope(result)["schema"] == "audit-sessions.drift/v1"


@pytest.mark.parametrize("command", ["census", "drift"])
def test_bad_arguments_use_the_subcommand_schema(command):
    result = run_cli("collect.py", command, "--data-dir", str(DRIFT_STORE), "--bogus")
    assert result.returncode == 2
    assert envelope(result)["schema"] == f"audit-sessions.{command}/v1"


def test_bundled_canaries_are_well_formed():
    bundled = census.load_canaries(census.BUNDLED_CANARIES)
    assert bundled["schema"] == "audit-sessions.canaries/v1"
    for field in ("validated_against", "verified", "recheck"):
        assert bundled[field]
    for canary in bundled["canaries"]:
        assert canary["key"].split(":", 1)[0] in census.SECTIONS
        assert canary["feeds"] or canary["key"] in OBSERVER_CANARIES
        assert canary.get("expect", "present") in ("present", "absent")


def test_bundled_canaries_watch_the_entrypoint_that_sets_the_sweep_population():
    bundled = census.load_canaries(census.BUNDLED_CANARIES)["canaries"]
    (canary,) = [c for c in bundled if c["key"] == "key_path:user:entrypoint"]
    assert canary["record_type"] == "user"
    assert {"tokens.main", "tokens.sub", "time.active_s", "human.turns"} <= set(
        canary["feeds"]
    )
