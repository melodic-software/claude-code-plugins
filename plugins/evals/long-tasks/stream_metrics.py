"""Per-run metrics from a `claude -p --output-format stream-json --verbose` stream.

Input is the harness's stamped stream: one dict per stream line, {"t": seconds
since the run started, "msg": the parsed stream object}. Field names follow the
Agent SDK message types (https://code.claude.com/docs/en/agent-sdk/typescript.md):
`system/init`, `result` (with `modelUsage`), `system/task_started`,
`system/task_updated`, `system/task_notification`, and `rate_limit_event`.

Lead-agent wait (the README defines it):

- foreground wait: a lead Agent call whose subagent is not backgrounded; it
  lasts from the lead's `tool_use` to the matching `tool_result`.
- background wait: a lead `result` sent while a depth-1 background subagent is
  still open; it lasts until the lead's next turn starts.

`modelUsage` and `total_cost_usd` are cumulative, so they come from the last
result; `num_turns` and `duration_ms` are per turn, so they are summed (both
observed on Claude Code 2.1.347).
"""

from __future__ import annotations

import importlib.util
from dataclasses import dataclass, field
from pathlib import Path
from types import ModuleType
from typing import Any, cast

Json = dict[str, Any]


def _model_id() -> ModuleType:
    scripts = Path(__file__).resolve().parents[1] / "skills/plugin-eval/scripts"
    spec = importlib.util.spec_from_file_location("model_id", scripts / "model_id.py")
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load model_id.py from {scripts}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


MODEL_ID = _model_id()

AGENT_TOOLS = ("Agent", "Task")
USAGE_FIELDS = (
    ("input_tokens", "inputTokens"),
    ("output_tokens", "outputTokens"),
    ("cache_read_input_tokens", "cacheReadInputTokens"),
    ("cache_creation_input_tokens", "cacheCreationInputTokens"),
)
TASK_ENDED = ("completed", "failed", "killed")


def _obj(value: object) -> Json:
    return cast(Json, value) if isinstance(value, dict) else {}


def _list(value: object) -> list[Any]:
    return cast(list[Any], value) if isinstance(value, list) else []


def _num(value: object) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    return float(value)


def _kind(msg: Json) -> str:
    subtype = msg.get("subtype")
    return "{}/{}".format(msg.get("type"), subtype) if subtype else str(msg.get("type"))


def _blocks(msg: Json) -> list[Json]:
    return [_obj(b) for b in _list(_obj(msg.get("message")).get("content"))]


def _is_lead(msg: Json) -> bool:
    return msg.get("parent_tool_use_id") is None


def _is_agent_task(msg: Json) -> bool:
    return (
        msg.get("task_type") == "local_agent"
        and msg.get("spawn_depth", 1) == 1
        and not msg.get("parent_task_id")
    )


def _origin_kind(msg: Json) -> object:
    return _obj(msg.get("origin")).get("kind")


def _names(values: object) -> list[str]:
    names: list[str] = []
    for value in _list(values):
        entry = _obj(value)
        names.append(str(entry.get("name", "")) if entry else str(value))
    return sorted(names)


def summarize_init(msg: Json | None) -> Json:
    if not msg:
        return {}
    return {
        "model": msg.get("model"),
        "claude_code_version": msg.get("claude_code_version"),
        "permission_mode": msg.get("permissionMode"),
        "tools": sorted(str(t) for t in _list(msg.get("tools"))),
        "plugins": _names(msg.get("plugins")),
        "plugin_errors": _list(msg.get("plugin_errors")),
        "skills": sorted(str(s) for s in _list(msg.get("skills"))),
        "agents": sorted(str(a) for a in _list(msg.get("agents"))),
        "mcp_servers": _names(msg.get("mcp_servers")),
    }


def _utilization(info: Json) -> dict[str, float]:
    """{window: fraction used}. The CLI nests windows under unifiedWindows; the SDK
    type documents a top-level utilization, read under rateLimitType."""
    windows = _obj(info.get("unifiedWindows"))
    if windows:
        found: dict[str, float] = {}
        for name, window in windows.items():
            value = _num(_obj(window).get("utilization"))
            if value is not None:
                found[name] = value
        return found
    value = _num(info.get("utilization"))
    if value is None:
        return {}
    return {str(info.get("rateLimitType") or "limit"): value}


def _turn_sum(results: list[Json], key: str) -> float | None:
    """Sum a per-turn result field; -p sends one result per lead turn."""
    values = [v for v in (_num(r.get(key)) for r in results) if v is not None]
    if not values:
        return None
    total = sum(values)
    return int(total) if total.is_integer() else total


def _usage(result: Json | None) -> tuple[dict[str, int], int, float, dict[str, Json]]:
    totals = {name: 0 for name, _ in USAGE_FIELDS}
    thinking = 0
    cost = 0.0
    per_model: dict[str, Json] = {}
    for model, raw in _obj((result or {}).get("modelUsage")).items():
        usage = _obj(raw)
        row: Json = {name: int(usage.get(key) or 0) for name, key in USAGE_FIELDS}
        row["thinking_tokens"] = int(usage.get("thinkingTokens") or 0)
        row["cost_usd_list"] = float(usage.get("costUSD") or 0.0)
        per_model[model] = row
        for name, _ in USAGE_FIELDS:
            totals[name] += row[name]
        thinking += row["thinking_tokens"]
        cost += row["cost_usd_list"]
    return totals, thinking, round(cost, 6), per_model


def _lead_agent_calls(events: list[Json]) -> dict[str, tuple[float, Json]]:
    calls: dict[str, tuple[float, Json]] = {}
    for event in events:
        msg = _obj(event["msg"])
        if msg.get("type") != "assistant" or not _is_lead(msg):
            continue
        for block in _blocks(msg):
            if block.get("type") == "tool_use" and block.get("name") in AGENT_TOOLS:
                calls[str(block.get("id"))] = (
                    float(event["t"]),
                    _obj(block.get("input")),
                )
    return calls


def _lead_results(
    events: list[Json], wanted: dict[str, tuple[float, Json]]
) -> dict[str, float]:
    arrived: dict[str, float] = {}
    for event in events:
        msg = _obj(event["msg"])
        if msg.get("type") != "user" or not _is_lead(msg):
            continue
        for block in _blocks(msg):
            tool_id = str(block.get("tool_use_id"))
            if block.get("type") == "tool_result" and tool_id in wanted:
                arrived.setdefault(tool_id, float(event["t"]))
    return arrived


def _foreground_waits(
    events: list[Json], started_by_tool: dict[str, Json]
) -> list[tuple[int, bool]]:
    """[(ms, closed)] per stretch the lead is blocked on foreground Agent calls; calls that
    overlap (a parallel fan-out) are one wait of their combined span, not one per call."""
    calls = _lead_agent_calls(events)
    results = _lead_results(events, calls)
    end = float(events[-1]["t"]) if events else 0.0
    spans: list[tuple[float, float, bool]] = []
    for tool_id, (start, tool_input) in calls.items():
        started = started_by_tool.get(tool_id)
        source = (
            started.get("is_backgrounded")
            if started is not None
            else tool_input.get("run_in_background")
        )
        if not source:
            spans.append((start, results.get(tool_id, end), tool_id in results))
    merged: list[tuple[float, float, bool]] = []
    for start, stop, closed in sorted(spans):
        if merged and start <= merged[-1][1]:
            begin, until, done = merged[-1]
            merged[-1] = (begin, max(until, stop), done and closed)
        else:
            merged.append((start, stop, closed))
    return [(round((stop - start) * 1000), closed) for start, stop, closed in merged]


@dataclass
class _BackgroundTracker:
    agent_tasks: set[str] = field(default_factory=lambda: set[str]())
    open_tasks: set[str] = field(default_factory=lambda: set[str]())

    def update(self, kind: str, msg: Json) -> None:
        task_id = str(msg.get("task_id"))
        if kind == "system/task_started" and _is_agent_task(msg):
            self.agent_tasks.add(task_id)
            if msg.get("is_backgrounded"):
                self.open_tasks.add(task_id)
        elif kind == "system/task_updated" and task_id in self.agent_tasks:
            patch = _obj(msg.get("patch"))
            if patch.get("status") in TASK_ENDED:
                self.open_tasks.discard(task_id)
            elif patch.get("is_backgrounded"):
                self.open_tasks.add(task_id)
        elif kind == "system/task_notification":
            self.open_tasks.discard(task_id)


def _starts_turn(msg: Json, kind: str, inits: int, result_seen: bool) -> bool:
    """A new lead turn: a later init (how -p opens a follow-up turn), a task-notification
    message to the lead, or lead output after a result."""
    if kind == "system/init":
        return inits > 0
    if not _is_lead(msg):
        return False
    if msg.get("type") == "user":
        return _origin_kind(msg) == "task-notification"
    return msg.get("type") == "assistant" and result_seen


def _background_waits(events: list[Json]) -> list[tuple[int, bool]]:
    """[(ms, closed)]: the lead's turn ended while a depth-1 background subagent was open,
    lasting until the lead's next turn starts. A turn ends at the lead's last assistant
    message; -p can emit that turn's result only after the follow-up turn."""
    tracker = _BackgroundTracker()
    waits: list[tuple[int, bool]] = []
    turn_end: float | None = None
    open_at_end = False
    result_seen = False
    inits = 0
    for event in events:
        msg = _obj(event["msg"])
        t = float(event["t"])
        kind = _kind(msg)
        tracker.update(kind, msg)
        if _starts_turn(msg, kind, inits, result_seen) and turn_end is not None:
            if open_at_end:
                waits.append((round((t - turn_end) * 1000), True))
            turn_end, open_at_end, result_seen = None, False, False
        if kind == "system/init":
            inits += 1
        if _is_lead(msg) and msg.get("type") == "assistant":
            turn_end, open_at_end = t, bool(tracker.open_tasks)
        elif msg.get("type") == "result":
            result_seen = True
    if turn_end is not None and open_at_end and tracker.open_tasks:
        waits.append((round((float(events[-1]["t"]) - turn_end) * 1000), False))
    return waits


@dataclass
class _Tally:
    init: Json | None = None
    results: list[Json] = field(default_factory=lambda: list[Json]())
    started_by_tool: dict[str, Json] = field(default_factory=lambda: dict[str, Json]())
    subagents: dict[str, int] = field(
        default_factory=lambda: {
            "started": 0,
            "foreground": 0,
            "background": 0,
            "nested": 0,
        }
    )
    subagent_tokens: int = 0
    tool_calls: int = 0
    lead_tool_calls: int = 0
    first_use: dict[str, float] = field(default_factory=lambda: dict[str, float]())
    last_use: dict[str, float] = field(default_factory=lambda: dict[str, float]())
    rate_statuses: set[str] = field(default_factory=lambda: set[str]())
    seen: set[str] = field(default_factory=lambda: set[str]())

    def task_started(self, msg: Json) -> None:
        if msg.get("task_type") != "local_agent":
            return
        self.subagents["started"] += 1
        if not _is_agent_task(msg):
            self.subagents["nested"] += 1
            return
        self.subagents[
            "background" if msg.get("is_backgrounded") else "foreground"
        ] += 1
        if msg.get("tool_use_id"):
            self.started_by_tool[str(msg["tool_use_id"])] = msg

    def rate_limit(self, msg: Json) -> None:
        info = _obj(msg.get("rate_limit_info"))
        for window, value in _utilization(info).items():
            self.first_use.setdefault(window, value)
            self.last_use[window] = value
        if info.get("status"):
            self.rate_statuses.add(str(info["status"]))

    def assistant(self, msg: Json) -> None:
        for block in _blocks(msg):
            if block.get("type") == "tool_use":
                self.tool_calls += 1
                self.lead_tool_calls += int(_is_lead(msg))

    def add(self, msg: Json) -> None:
        kind = _kind(msg)
        self.seen.add(kind)
        if kind == "system/init" and self.init is None:
            self.init = msg
        elif msg.get("type") == "result":
            self.results.append(msg)
        elif kind == "system/task_started":
            self.task_started(msg)
        elif kind == "system/task_notification" and msg.get("task_type") in (
            None,
            "local_agent",
        ):
            self.subagent_tokens += int(_obj(msg.get("usage")).get("total_tokens") or 0)
        elif msg.get("type") == "rate_limit_event":
            self.rate_limit(msg)
        elif msg.get("type") == "assistant":
            self.assistant(msg)


def summarize(events: list[Json], latency_s: float | None = None) -> Json:
    """Metrics for one run. events: [{"t": seconds, "msg": dict}] in arrival order."""
    tally = _Tally()
    for event in events:
        tally.add(_obj(event["msg"]))
    results = tally.results
    last = results[-1] if results else None
    totals, thinking, cost, per_model = _usage(last)
    fg = _foreground_waits(events, tally.started_by_tool)
    bg = _background_waits(events)
    wait_ms = sum(ms for ms, _ in fg) + sum(ms for ms, _ in bg)
    if latency_s is None:
        latency_s = float(events[-1]["t"]) if events else 0.0
    tail = last or {}
    return {
        "init": summarize_init(tally.init),
        "models": MODEL_ID.lead_models(event["msg"] for event in events),
        "result_count": len(results),
        "result_subtype": tail.get("subtype"),
        "is_error": bool(tail.get("is_error")),
        "terminal_reason": tail.get("terminal_reason"),
        "session_id": tail.get("session_id") or (tally.init or {}).get("session_id"),
        "final_text": tail.get("result"),
        "usage": totals,
        "usage_by_model": per_model,
        "thinking_tokens": thinking,
        "cost_usd_list": cost,
        "total_cost_usd": tail.get("total_cost_usd"),
        "num_turns": _turn_sum(results, "num_turns"),
        "duration_ms": _turn_sum(results, "duration_ms"),
        "duration_api_ms": tail.get("duration_api_ms"),
        "tool_calls": tally.tool_calls,
        "lead_tool_calls": tally.lead_tool_calls,
        "subagents_started": tally.subagents["started"],
        "subagents": tally.subagents,
        "subagent_tokens": tally.subagent_tokens,
        "lead_waits_fg": len(fg),
        "lead_waits_bg": len(bg),
        "lead_wait_count": len(fg) + len(bg),
        "lead_waits_open": sum(1 for _, closed in fg + bg if not closed),
        "lead_wait_ms": wait_ms,
        "lead_wait_share": round(wait_ms / (latency_s * 1000.0), 4)
        if latency_s
        else None,
        "lead_turns": len(results),
        "plan_utilization_before": tally.first_use or None,
        "plan_utilization_after": tally.last_use or None,
        "rate_limit_statuses": sorted(tally.rate_statuses),
        "events_seen": sorted(tally.seen),
    }
