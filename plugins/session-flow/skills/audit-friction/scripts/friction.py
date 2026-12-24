#!/usr/bin/env python3
"""Deterministic steps of /session-flow:audit-friction, over the audit-sessions store.

    friction.py mine --data-dir D [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--days N] [--by-start] [--project TEXT]
                     [--session ID ...] [--source DIR ...] [--save-baseline] [--out FILE] [--format json|md]
                     [--retention-days N] [--excerpt-chars N] [--excerpt-words N] [--lock-name NAME]
    friction.py cause --friction FILE [--merge FILE] [--out FILE] [--format json|md]
    friction.py estimate --inventory FILE [--probes N] [--format json|md]
    friction.py diff --current FILE (--baseline FILE | --data-dir D) [--format json|md]

`mine` filters stored session records (default: the last 7 days, every project) and aggregates their
`friction` blocks into one file: counts per event key and side, a class hint per key, command shapes,
secondary performance signals and the events themselves. `--source DIR` first collects DIR (a
`projects` directory laid out like `~/.claude/projects`, or the configuration directory holding
one) into the one audit-sessions store as the local source `dir-<hash of its path>`; the retention
and excerpt options pass through to that collect, whose retention prunes only that source. `mine` also lists the projects roots (each stored
source's, from its records' provenance, then each `--source`), and its `header`
(`transcript_sources.store_header`): each gap the store's last collections left, with its retry
command, and each source the `--sources-file` lists that has gone past half its
`cleanupPeriodDays` without a collection free of gaps, so a source the store does not hold is named
there.
`cause` maps each denial and approved prompt to the permission rules that could match it, read from
`permission-merge.sh` output. `estimate` sizes each verification mode from a claim inventory, with token and wall-clock ranges.
`diff` compares a run with a baseline, per session and per active hour.

Reads the store only, never a transcript. Prints one JSON envelope (or markdown with --format md) on
stdout; exit 0 pass, 1 warning, 2 error. Stdlib only; Python 3.10+.

Markdown is published output: it passes through the publish redactor (`publish.publisher` over
`--sources-file` and `--redact-identifiers`), and when that fails closed nothing is printed and the
exit is 2.
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import math
import re
import sys
from collections import Counter, defaultdict
from collections.abc import Callable
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, NamedTuple

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))

import census  # type: ignore[import-not-found]  # false-positive: the path is set above
import collect  # type: ignore[import-not-found]  # false-positive: the path is set above
import publish  # type: ignore[import-not-found]  # false-positive: the path is set above
import transcript_run  # type: ignore[import-not-found]  # false-positive: the path is set above
import transcript_sources  # type: ignore[import-not-found]  # false-positive: the path is set above

MINE_SCHEMA = "audit-friction.mine/v1"
CAUSE_SCHEMA = "audit-friction.cause/v1"
ESTIMATE_SCHEMA = "audit-friction.estimate/v1"
DIFF_SCHEMA = "audit-friction.diff/v1"
EVENT_LIMIT = 2000
TOP = 25
BATCH = 12
CHALLENGE_BATCH = 3
WAVE = 8
AGENT_TOKENS = (100_000, 125_000)
FIXED_TOKENS = 320_000
STEP_MINUTES = (12, 18)
PROBE_TOKENS = (6_000, 9_000)
PROBE_MINUTES = (3, 5)
CLASS_HINTS = (
    ("denied/", "D"),
    ("prompt-approved", "D"),
    ("agent-ask/approve", "C"),
    ("approve-reply", "C"),
    ("handoff/", "B"),
    ("user-command", "B"),
    ("interrupt", "A"),
    ("correction", "A"),
)
RULE_LINE = re.compile(
    r"^effective (allow|ask|deny) scopes=(\S+) precedence_basis=\S+ (.+)$"
)
RULE_SPEC = re.compile(r"^([\w*.-]+)(?:\((.*)\))?$", re.S)
SHAPE_FLAGS_MISS = frozenset(
    {"cd-prefix", "env-prefix", "compound", "substitution", "heredoc", "multiline"}
)
PROMPT_REASON_HINTS = (
    ("hook", "hook-ask"),
    ("safetyCheck", "safety-check"),
    ("workingDir", "outside-working-dirs"),
    ("classifier", "classifier-ask"),
    ("rule", "ask-rule"),
)


class SelectionWindow(NamedTuple):
    since: float
    until: float
    project: str | None = None
    sessions: frozenset[str] | set[str] = frozenset()
    by_start: bool = False


def unpublished(_text: str) -> str:
    raise RuntimeError("markdown reached output without the publish redactor")


class Envelope(NamedTuple):
    schema: str
    status: str
    summary: str
    data: dict


class OutputTarget(NamedTuple):
    fmt: str = "json"
    md: str = ""
    md_out: Callable[[str], str] = unpublished


def emit(
    envelope: Envelope,
    code: int,
    target: OutputTarget | None = None,
) -> int:
    out = target or OutputTarget()
    if out.fmt == "md":
        print(out.md_out(out.md or envelope.summary))
    else:
        print(
            json.dumps(
                {
                    "schema": envelope.schema,
                    "status": envelope.status,
                    "summary": envelope.summary,
                    "data": envelope.data,
                },
                indent=2,
            )
        )
    return code


def _cell(value: object) -> str:
    return str(value).replace("|", "\\|")


def class_hint(key: str) -> str | None:
    return next((cls for prefix, cls in CLASS_HINTS if key.startswith(prefix)), None)


def baselines_dir(data_dir: Path) -> Path:
    return data_dir / "audit-friction" / "baselines"


def _day(value: str) -> datetime:
    return datetime.strptime(value, "%Y-%m-%d").replace(tzinfo=timezone.utc)


def collect_source(
    data_dir: Path,
    entry: transcript_sources.SourceEntry,
    since: str,
    args: argparse.Namespace,
) -> dict:
    """Collect one `--source` directory, and only it; a gap's `retry_argv` reaches it again through `--config-dir`."""
    argv = [
        "--data-dir",
        str(data_dir),
        "--config-dir",
        entry.config_dir,
        "--source",
        entry.name,
        "--since",
        since,
    ]
    for flag in ("retention_days", "excerpt_chars", "excerpt_words", "lock_name"):
        if getattr(args, flag) is not None:
            argv += ["--" + flag.replace("_", "-"), str(getattr(args, flag))]
    status, summary, data, _code = collect.collect_command(collect.collect_args(argv))
    return {"status": status, "summary": summary, "gaps": data.get("gaps", [])}


def stored_roots(records: list[dict], skip: set[str]) -> list[dict]:
    """Each stored source's projects root, from its records' provenance."""
    roots: dict[str, str] = {}
    for record in records:
        origin = record.get("provenance")
        if not isinstance(origin, dict):
            continue
        name, config = origin.get("source"), origin.get("config_dir")
        if isinstance(name, str) and isinstance(config, str) and name not in skip:
            roots.setdefault(name, str(Path(config) / "projects"))
    return [
        {"root": root, "via": f"source {name}"} for name, root in sorted(roots.items())
    ]


def selected(record: dict[str, Any], window: SelectionWindow) -> bool:
    if window.sessions and record.get("session_id") not in window.sessions:
        return False
    raw_block: Any = record.get("time")
    block: dict[str, Any] = raw_block if isinstance(raw_block, dict) else {}
    start, end = census.epoch(block.get("start")), census.epoch(block.get("end"))
    if (
        end is None
        or end < window.since
        or (start is not None and start >= window.until)
    ):
        return False
    if window.by_start and (start is None or start < window.since):
        return False
    if window.project:
        haystack = " ".join(
            str(record.get(k) or "") for k in ("repo_identity", "cwd")
        ).lower()
        return window.project.lower() in haystack
    return True


def priority(side: str, tally: Counter, hours: float) -> float:
    """Events per active hour times sessions touched, doubled once for subagent-side keys and keys
    at least half from automated sessions: friction there stalls autonomous work."""
    if not hours:
        return 0
    doubled = side == "sub" or tally["automated_count"] * 2 >= tally["count"]
    return round(tally["count"] / hours * tally["sessions"] * (2 if doubled else 1), 3)


def aggregate(records: list[dict]) -> dict:
    counts: dict[tuple[str, str], Counter] = defaultdict(Counter)
    shapes: Counter = Counter()
    flags: Counter = Counter()
    perf: Counter = Counter()
    next_tools: dict[tuple[str, str], dict[str, dict[str, int]]] = defaultdict(dict)
    events, dropped, duplicates, active_s, turns = [], 0, 0, 0, 0
    classes = Counter()
    for record in records:
        session_class = census.session_class(record)
        classes[session_class] += 1
        automated = session_class == "automated"
        friction = record.get("friction")
        active_s += (record.get("time") or {}).get("active_s") or 0
        turns += (record.get("human") or {}).get("turns") or 0
        rate_limit: dict[str, Any] = record.get("rate_limit") or {}
        perf["usage_limit_notices"] += rate_limit.get("usage_limit_notices") or 0
        rate_limit_types: dict[str, int] = rate_limit.get("types") or {}
        perf["rate_limit_stops"] += sum(rate_limit_types.values())
        stop_hooks = record.get("stop_hooks") or {}
        perf["stop_hook_wait_ms"] += stop_hooks.get("wait_ms_total") or 0
        perf["stop_hook_ms"] += stop_hooks.get("ms_total") or 0
        if not isinstance(friction, dict):
            continue
        for side, keys in (friction.get("counts") or {}).items():
            for key, n in keys.items():
                counts[(side, key)]["count"] += n
                counts[(side, key)]["sessions"] += 1
                counts[(side, key)]["automated_count"] += n if automated else 0
        for name, value in (friction.get("perf") or {}).items():
            if name == "max_tool_wait_s":
                perf[name] = max(perf[name], value)
            else:
                perf[name] += value
        dropped += friction.get("events_dropped") or 0
        duplicates += friction.get("duplicates_dropped") or 0
        for event in friction.get("events") or []:
            if event.get("kind") in ("denied", "prompt-approved") and event.get(
                "shape"
            ):
                shapes[
                    (
                        event["kind"],
                        event.get("cause"),
                        event.get("tool"),
                        event["shape"],
                    )
                ] += 1
                flags.update(event.get("flags") or [])
            if "next_tool" in event and event.get("key"):
                tally = next_tools[(event.get("side"), event["key"])].setdefault(
                    event["next_tool"] or "none",
                    {"count": 0, "ok": 0, "failed": 0, "unknown": 0},
                )
                tally["count"] += 1
                tally[
                    "ok"
                    if event.get("next_ok") is True
                    else "failed"
                    if event.get("next_ok") is False
                    else "unknown"
                ] += 1
            if len(events) < EVENT_LIMIT:
                events.append({"session_id": record.get("session_id"), **event})
            else:
                dropped += 1
    hours = active_s / 3600
    rows: list[dict[str, Any]] = [
        {
            "key": key,
            "side": side,
            "count": c["count"],
            "sessions": c["sessions"],
            "per_session": round(c["count"] / len(records), 3),
            "per_active_hour": round(c["count"] / hours, 3) if hours else None,
            "automated_count": c["automated_count"],
            "priority": priority(side, c, hours),
            "class_hint": class_hint(key),
            **(
                {"next_tool": next_tools[(side, key)]}
                if (side, key) in next_tools
                else {}
            ),
        }
        for (side, key), c in counts.items()
    ]
    rows.sort(key=lambda r: (-r["count"], r["side"], r["key"]))
    return {
        "sessions": len(records),
        "session_classes": dict(classes),
        "active_hours": round(hours, 2),
        "typed_turns": turns,
        "rows": rows,
        "class_totals": dict(
            sum(
                (Counter({r["class_hint"] or "-": r["count"]}) for r in rows), Counter()
            )
        ),
        "shapes": [
            {"kind": k, "cause": c, "tool": t, "shape": s, "count": n}
            for (k, c, t, s), n in shapes.most_common(TOP * 2)
        ],
        "shape_flags": dict(flags),
        "perf": dict(perf),
        "events": events,
        "events_dropped": dropped,
        "duplicates_dropped": duplicates,
    }


def render_mine(data: dict) -> str:
    window = data["window"]
    lines = [
        f"# Friction: {window['since']} to {window['until']}",
        "",
        f"{data['sessions']} sessions ({', '.join(f'{v} {k}' for k, v in data['session_classes'].items()) or 'none'}), "
        f"{data['active_hours']} active hours, {data['typed_turns']} typed turns, "
        f"{data['duplicates_dropped']} duplicate result records dropped.",
        "",
        "Projects roots: "
        + "; ".join(f"{r['root']} ({r['via']})" for r in data["projects_roots"])
        + ".",
    ]
    lines[2:2] = transcript_sources.report_header_md(data["header"])
    lines += [f"\nWarning: {w}" for w in data["warnings"]]
    lines += [
        "",
        "| Class | Side | Key | Count | Sessions | Per active hour | Priority |",
        "|---|---|---|---|---|---|---|",
    ]
    for row in data["rows"][:TOP]:
        lines.append(
            f"| {row['class_hint'] or '-'} | {row['side']} | {_cell(row['key'])} | {row['count']} | {row['sessions']} | "
            f"{row['per_active_hour'] if row['per_active_hour'] is not None else '-'} | {row.get('priority', '-')} |"
        )
    if len(data["rows"]) > TOP:
        lines.append(f"\n{len(data['rows']) - TOP} more keys in the JSON output.")
    followed = [r for r in data["rows"] if r.get("next_tool")]
    if followed:
        lines += [
            "",
            "Next tool after a hook-block denial (ok/failed/unknown):",
            "",
            "| Side | Key | Next tool | Count | Ok | Failed | Unknown |",
            "|---|---|---|---|---|---|---|",
        ]
        for row in followed[:TOP]:
            key = _cell(row["key"])
            for tool, t in sorted(
                row["next_tool"].items(), key=lambda kv: (-kv[1]["count"], kv[0])
            ):
                lines.append(
                    f"| {row['side']} | {key} | {_cell(tool)} | {t['count']} | {t['ok']} | {t['failed']} | {t['unknown']} |"
                )
    lines += [
        "",
        "Shape flags: "
        + (
            ", ".join(f"{k} {v}" for k, v in sorted(data["shape_flags"].items()))
            or "none"
        ),
    ]
    perf = dict(data["perf"])
    wait, summed = perf.pop("stop_hook_wait_ms", 0), perf.pop("stop_hook_ms", 0)
    lines += [
        "",
        f"Stop-hook wait: {wait} ms, the slowest hook per stop summed over stops "
        f"(parallel hook time, every hook's duration summed: {summed} ms).",
    ]
    lines += [
        "",
        "Perf: " + (", ".join(f"{k} {v}" for k, v in sorted(perf.items())) or "none"),
    ]
    return "\n".join(lines)


def cmd_mine(args: argparse.Namespace, md_out: Callable[[str], str]) -> int:
    data_dir = Path(args.data_dir)
    now = datetime.now(timezone.utc)
    try:
        since = (
            _day(args.since)
            if args.since
            else (now - timedelta(days=args.days)).replace(
                hour=0, minute=0, second=0, microsecond=0
            )
        )
        until = (
            _day(args.until) + timedelta(days=1)
            if args.until
            else now + timedelta(seconds=1)
        )
    except ValueError:
        return emit(
            Envelope(MINE_SCHEMA, "error", "--since and --until take YYYY-MM-DD", {}), 2
        )
    sources, warnings = [], []
    for source in args.source or []:
        entry = collect.dir_source(source) if Path(source).is_dir() else None
        if entry is None:
            return emit(
                Envelope(
                    MINE_SCHEMA,
                    "error",
                    f"--source holds no projects directory: {source}",
                    {"source": source},
                ),
                2,
            )
        outcome = collect_source(data_dir, entry, since.strftime("%Y-%m-%d"), args)
        sources.append(
            {
                "source": source,
                "projects_root": str(Path(entry.config_dir) / "projects"),
                "name": entry.name,
                **outcome,
            }
        )
        if outcome["status"] != "pass":
            warnings.append(f"source {source}: {outcome['summary']}")
    try:
        records, skipped = census.load_records(data_dir)
    except FileNotFoundError as exc:
        return emit(
            Envelope(MINE_SCHEMA, "error", str(exc), {"data_dir": str(data_dir)}), 2
        )
    roots = stored_roots(records, {s["name"] for s in sources})
    roots += [
        {"root": s["projects_root"], "via": "--source"}
        for s in sources
        if s["status"] != "error"
    ]
    wanted: set[str] = set(args.session or ())
    window_filter = SelectionWindow(
        since.timestamp(),
        until.timestamp(),
        args.project,
        wanted,
        bool(args.by_start),
    )
    chosen = [r for r in records if selected(r, window_filter)]
    unmined = sum(1 for r in chosen if not isinstance(r.get("friction"), dict))
    data: dict[str, Any] = {
        "window": {
            "since": since.strftime("%Y-%m-%d"),
            "until": (until - timedelta(seconds=1)).strftime("%Y-%m-%d"),
            "by_start": bool(args.by_start),
            "project": args.project,
            "sessions_filter": sorted(wanted),
        },
        "sources": sources,
        "projects_roots": roots,
        "header": transcript_sources.store_header(
            census.store_dir(data_dir), args.sources
        ),
        "skipped_records": skipped,
        "records_without_friction": unmined,
        **aggregate(chosen),
    }
    if unmined:
        warnings.append(
            f"{unmined} records predate friction mining; run collect.py collect to refresh them"
        )
    data["warnings"] = warnings
    payload = {
        "schema": MINE_SCHEMA,
        "generated_at": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "data": data,
    }
    written = []
    if args.out:
        census.write_atomic(Path(args.out), payload)
        written.append(args.out)
    if args.save_baseline:
        path = baselines_dir(data_dir) / f"{now.strftime('%Y%m%dT%H%M%S%fZ')}.json"
        census.write_atomic(path, payload)
        written.append(str(path))
    data["written"] = written
    summary = f"{sum(r['count'] for r in data['rows'])} friction events over {data['sessions']} sessions"
    status, code = ("warning", 1) if warnings else ("pass", 0)
    return emit(
        Envelope(MINE_SCHEMA, status, summary, data),
        code,
        OutputTarget(args.format, render_mine(data), md_out),
    )


def load_payload(path: str) -> dict[str, Any]:
    raw: Any = json.loads(Path(path).read_text(encoding="utf-8"))
    payload: dict[str, Any] = raw if isinstance(raw, dict) else {}
    if payload.get("schema") != MINE_SCHEMA:
        raise ValueError(f"{path}: not an {MINE_SCHEMA} file")
    raw_data: Any = payload.get("data")
    data: dict[str, Any] = raw_data if isinstance(raw_data, dict) else {}
    if not data:
        raise ValueError(f"{path}: holds no `data` object, or an empty one")
    return data


def parse_rules(text: str) -> list[dict]:
    rules = []
    for line in text.splitlines():
        match = RULE_LINE.match(line.strip())
        if not match:
            continue
        rule = match.group(3).strip()
        spec = RULE_SPEC.match(rule)
        if spec:
            rules.append(
                {
                    "kind": match.group(1),
                    "scopes": match.group(2),
                    "rule": rule,
                    "tool": spec.group(1),
                    "spec": spec.group(2),
                }
            )
    return rules


def rule_matches(rule: dict, tool: str | None, text: str | None) -> bool:
    """Whether a rule could match a call: tool name (a trailing `*` or `__*` wildcard allowed), then the
    specifier against the call's stored text, `:*` as a prefix and `*` as any run of characters."""
    if not tool or not fnmatch.fnmatchcase(tool, rule["tool"]):
        return False
    spec = rule["spec"]
    if spec is None or spec in ("", "*"):
        return True
    if text is None:
        return False
    if spec.endswith(":*"):
        return text.startswith(spec[:-2])
    return fnmatch.fnmatchcase(text, spec)


def _prompt_cause_hint(
    flags: set[str], kinds: set[str], reason_code: str | None
) -> str:
    if isinstance(reason_code, str) and reason_code:
        for prefix, hint in PROMPT_REASON_HINTS:
            if reason_code.startswith(prefix):
                return hint
    if "ask" in kinds:
        return "ask-rule"
    if "allow" in kinds:
        return "allow-rule-now-matches"
    return "shape-defeats-prefix-rules" if flags & SHAPE_FLAGS_MISS else "no-allow-rule"


def cause_hint(
    event: dict[str, Any],
    matched: list[dict[str, Any]],
    reason_code: str | None = None,
) -> str:
    kinds = {m["kind"] for m in matched}
    if event["kind"] == "prompt-approved":
        code = reason_code if reason_code is not None else event.get("reason_code")
        flags: set[str] = {str(flag) for flag in (event.get("flags") or ())}
        return _prompt_cause_hint(flags, kinds, code)
    cause = event.get("cause")
    if cause in ("classifier", "hook", "observer"):
        return cause
    if cause == "user-rejected":
        return "person-declined"
    if cause == "cancelled":
        return "person-interrupted"
    if "deny" in kinds:
        return "deny-rule"
    if "ask" in kinds:
        return (
            "ask-without-prompt-host"
            if bool(event.get("no_prompt_host"))
            else "ask-rule"
        )
    return "rule-unmatched"


def cmd_cause(args: argparse.Namespace, md_out: Callable[[str], str]) -> int:
    try:
        data = load_payload(args.friction)
        rules = (
            parse_rules(Path(args.merge).read_text(encoding="utf-8"))
            if args.merge
            else []
        )
    except (OSError, ValueError) as exc:
        return emit(Envelope(CAUSE_SCHEMA, "error", str(exc), {}), 2)
    groups: dict[tuple, dict] = {}
    for event in data["events"]:
        if event.get("kind") not in ("denied", "prompt-approved"):
            continue
        text = event.get("excerpt") or event.get("shape")
        matched = [r for r in rules if rule_matches(r, event.get("tool"), text)]
        flags = set(event.get("flags") or [])
        hint = cause_hint(event, matched, reason_code=event.get("reason_code"))
        reason_or_hook = (
            event.get("hook")
            if event.get("cause") == "hook" or hint == "hook-ask"
            else event.get("reason")
        )
        key = (
            event["kind"],
            event.get("cause"),
            reason_or_hook,
            event.get("tool"),
            event.get("shape"),
            hint,
        )
        group = groups.setdefault(
            key,
            {
                "kind": key[0],
                "cause": key[1],
                "reason_or_hook": key[2],
                "tool": key[3],
                "shape": key[4],
                "hint": hint,
                "count": 0,
                "sides": Counter(),
                "flags": Counter(),
                "rules": {},
                "sessions": set(),
            },
        )
        group["count"] += 1
        group["sides"][event.get("side")] += 1
        group["flags"].update(flags)
        group["sessions"].add(event.get("session_id"))
        for rule in matched:
            group["rules"][rule["rule"]] = {
                "kind": rule["kind"],
                "rule": rule["rule"],
                "scopes": rule["scopes"],
            }
    rows: list[dict[str, Any]] = sorted(
        (
            {
                **g,
                "sides": dict(g["sides"]),
                "flags": dict(g["flags"]),
                "rules": list(g["rules"].values()),
                "sessions": len(g["sessions"]),
            }
            for g in groups.values()
        ),
        key=lambda r: (-int(r["count"]), str(r["kind"]), str(r["shape"])),
    )
    out = {"rules_read": len(rules), "merge_input": bool(args.merge), "groups": rows}
    if args.out:
        census.write_atomic(Path(args.out), {"schema": CAUSE_SCHEMA, "data": out})
    md = [
        "| Count | Kind | Cause | Reason or hook | Shape | Hint | Rules |",
        "|---|---|---|---|---|---|---|",
    ]
    for row in rows[:TOP]:
        rules_text = "; ".join(f"{r['kind']} {r['rule']}" for r in row["rules"]) or "-"
        cells = [
            row["count"],
            row["kind"],
            row["cause"] or "-",
            row["reason_or_hook"] or "-",
            row["shape"] or "-",
            row["hint"],
            rules_text,
        ]
        md.append("| " + " | ".join(_cell(c) for c in cells) + " |")
    status, code = ("pass", 0) if args.merge else ("warning", 1)
    summary = f"{len(rows)} cause groups" + (
        "" if args.merge else "; no --merge input, so no rule was matched"
    )
    return emit(
        Envelope(CAUSE_SCHEMA, status, summary, out),
        code,
        OutputTarget(args.format, "\n".join(md), md_out),
    )


def cmd_estimate(args: argparse.Namespace, md_out: Callable[[str], str]) -> int:
    try:
        inventory = json.loads(Path(args.inventory).read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        return emit(Envelope(ESTIMATE_SCHEMA, "error", str(exc), {}), 2)
    claims = inventory.get("claims") if isinstance(inventory, dict) else inventory
    if not isinstance(claims, list):
        return emit(
            Envelope(ESTIMATE_SCHEMA, "error", "inventory holds no `claims` list", {}),
            2,
        )
    consequential = [
        c for c in claims if isinstance(c, dict) and c.get("consequential")
    ]
    recommendations = [c for c in consequential if c.get("type") == "recommendation"]

    def mode(verify: list, challenge: list, probes: int) -> dict:
        agents = math.ceil(len(verify) / BATCH) + math.ceil(
            len(challenge) / CHALLENGE_BATCH
        )
        waves = math.ceil(agents / WAVE) if agents else 0
        steps = waves + 2 if agents else 0
        fixed = FIXED_TOKENS if agents else 0
        return {
            "claims_checked": len(verify),
            "verifier_agents": agents,
            "waves": waves,
            "probe_cases": probes,
            "tokens": [
                agents * a + fixed + probes * p
                for a, p in zip(AGENT_TOKENS, PROBE_TOKENS, strict=True)
            ],
            "minutes": [
                max(steps * s, probes * p)
                for s, p in zip(STEP_MINUTES, PROBE_MINUTES, strict=True)
            ],
        }

    all_recs = [
        c for c in claims if isinstance(c, dict) and c.get("type") == "recommendation"
    ]
    data: dict[str, Any] = {
        "claims": len(claims),
        "consequential": len(consequential),
        "modes": {
            "probes": mode([], [], args.probes),
            "consequential": mode(consequential, recommendations, args.probes),
            "full": mode(claims, all_recs, args.probes),
        },
        "batch": BATCH,
        "challenge_batch": CHALLENGE_BATCH,
        "wave": WAVE,
    }
    md = [
        "| Mode | Claims checked | Agents | Waves | Probe cases | Tokens | Wall-clock |",
        "|---|---|---|---|---|---|---|",
    ]
    for name, m in data["modes"].items():
        md.append(
            f"| {name} | {m['claims_checked']} | {m['verifier_agents']} | {m['waves']} | {m['probe_cases']} | "
            f"{m['tokens'][0] / 1e6:.2f}M-{m['tokens'][1] / 1e6:.2f}M | {m['minutes'][0]}-{m['minutes'][1]} min |"
        )
    summary = f"{len(claims)} claims, {len(consequential)} consequential"
    return emit(
        Envelope(ESTIMATE_SCHEMA, "pass", summary, data),
        0,
        OutputTarget(args.format, "\n".join(md), md_out),
    )


def cmd_diff(args: argparse.Namespace, md_out: Callable[[str], str]) -> int:
    try:
        current = load_payload(args.current)
        baseline_path = args.baseline
        if baseline_path is None:
            folder = baselines_dir(Path(args.data_dir))
            older = sorted(
                p
                for p in folder.glob("*.json")
                if p.resolve() != Path(args.current).resolve()
            )
            if not older:
                return emit(
                    Envelope(
                        DIFF_SCHEMA, "error", f"no saved baseline under {folder}", {}
                    ),
                    2,
                )
            baseline_path = str(older[-1])
        baseline = load_payload(baseline_path)
    except (OSError, ValueError) as exc:
        return emit(Envelope(DIFF_SCHEMA, "error", str(exc), {}), 2)

    def rates(data: dict[str, Any]) -> dict[tuple[str, str], dict[str, Any]]:
        return {(r["side"], r["key"]): r for r in data["rows"]}

    before, after = rates(baseline), rates(current)
    rows: list[dict[str, Any]] = []
    for side, key in sorted(set(before) | set(after)):
        b, a = before.get((side, key)), after.get((side, key))
        b_rate = b["per_session"] if b else 0.0
        a_rate = a["per_session"] if a else 0.0
        verdict = (
            "new"
            if not b
            else "gone"
            if not a
            else "fewer"
            if a_rate < b_rate
            else "more"
            if a_rate > b_rate
            else "same"
        )
        rows.append(
            {
                "side": side,
                "key": key,
                "class_hint": class_hint(key),
                "baseline_per_session": b_rate,
                "current_per_session": a_rate,
                "delta": round(a_rate - b_rate, 3),
                "verdict": verdict,
            }
        )
    rows.sort(key=lambda r: (-abs(float(r["delta"])), str(r["key"])))
    worse = [r for r in rows if r["verdict"] in ("new", "more")]
    data: dict[str, Any] = {
        "baseline": baseline_path,
        "baseline_window": baseline["window"],
        "current_window": current["window"],
        "sessions": {"baseline": baseline["sessions"], "current": current["sessions"]},
        "rows": rows,
        "worse": len(worse),
    }
    md = [
        f"Baseline {baseline['window']['since']}..{baseline['window']['until']} ({baseline['sessions']} sessions) vs "
        f"{current['window']['since']}..{current['window']['until']} ({current['sessions']} sessions), events per session.",
        "",
        "| Verdict | Class | Side | Key | Baseline | Current | Delta |",
        "|---|---|---|---|---|---|---|",
    ]
    md.extend(
        f"| {r['verdict']} | {r['class_hint'] or '-'} | {r['side']} | {_cell(r['key'])} | "
        f"{r['baseline_per_session']} | {r['current_per_session']} | {r['delta']:+} |"
        for r in rows[:TOP]
    )
    status, code = ("warning", 1) if worse else ("pass", 0)
    return emit(
        Envelope(
            DIFF_SCHEMA,
            status,
            f"{len(rows)} keys compared, {len(worse)} new or more frequent",
            data,
        ),
        code,
        OutputTarget(args.format, "\n".join(md), md_out),
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    mine = sub.add_parser("mine")
    mine.add_argument("--data-dir", required=True)
    mine.add_argument("--since")
    mine.add_argument("--until")
    mine.add_argument("--days", type=census._positive, default=7)
    mine.add_argument(
        "--by-start",
        action="store_true",
        help="keep only sessions whose start timestamp falls within the window",
    )
    mine.add_argument("--project")
    mine.add_argument("--session", nargs="+", action="extend")
    mine.add_argument("--source", nargs="+", action="extend")
    mine.add_argument("--save-baseline", action="store_true")
    mine.add_argument("--out")
    mine.add_argument("--format", choices=("json", "md"), default="json")
    for flag in ("--retention-days", "--excerpt-chars", "--excerpt-words"):
        mine.add_argument(flag, type=int)
    mine.add_argument(
        "--lock-name",
        type=transcript_run.checked_lock_name,
        help="collect.py's --lock-name for each --source collect",
    )
    mine.set_defaults(func=cmd_mine)
    cause = sub.add_parser("cause")
    cause.add_argument("--friction", required=True)
    cause.add_argument("--merge")
    cause.add_argument("--out")
    cause.add_argument("--format", choices=("json", "md"), default="json")
    cause.set_defaults(func=cmd_cause)
    estimate = sub.add_parser("estimate")
    estimate.add_argument("--inventory", required=True)
    estimate.add_argument("--probes", type=int, default=0)
    estimate.add_argument("--format", choices=("json", "md"), default="json")
    estimate.set_defaults(func=cmd_estimate)
    diff = sub.add_parser("diff")
    diff.add_argument("--current", required=True)
    group = diff.add_mutually_exclusive_group(required=True)
    group.add_argument("--baseline")
    group.add_argument("--data-dir")
    diff.add_argument("--format", choices=("json", "md"), default="json")
    diff.set_defaults(func=cmd_diff)
    for command in (mine, cause, estimate, diff):
        command.add_argument(
            "--sources-file",
            default="",
            help="the transcript_sources_file option, whose identifiers markdown redacts",
        )
        command.add_argument(
            "--redact-identifiers",
            default="",
            help="the redact_identifiers option: more names and paths markdown redacts",
        )
    try:
        args = parser.parse_args(argv)
    except SystemExit as exc:
        if exc.code == 0:
            raise
        return emit(Envelope("audit-friction/v1", "error", "bad arguments", {}), 2)
    md_out = unpublished
    args.sources = transcript_sources.load_reported(args.sources_file)
    if args.format == "md":
        try:
            md_out = publish.publisher(
                args.sources_file, args.redact_identifiers, sources=args.sources
            ).redact
        except publish.PublishError as exc:
            return emit(Envelope("audit-friction/v1", "error", str(exc), {}), 2)
    return args.func(args, md_out)


if __name__ == "__main__":
    sys.exit(main())
