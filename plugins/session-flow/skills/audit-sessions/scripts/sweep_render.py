"""Markdown rendering helpers for audit-sessions sweep reports, ticket rollups, and PR listings."""

from __future__ import annotations

import re
from collections.abc import Callable, Mapping, Sequence
from typing import Any, cast

MAX_LISTED = 5


def markdown_code(text: str) -> str:
    """One CommonMark code span whose contents cannot close it early."""
    flat = " ".join(text.split())
    longest = max(map(len, re.findall("`+", flat)), default=0)
    fence = "`" * (longest + 1)
    if longest:
        return f"{fence} {flat} {fence}"
    return f"{fence}{flat}{fence}"


def drift_key_lines(changes: object, classes: Sequence[str]) -> list[str]:
    """One markdown bullet per drift change, class then key path."""
    if not isinstance(changes, list):
        return []
    order = {cls: index for index, cls in enumerate(classes)}
    rows: list[tuple[int, str, str, str, str]] = []
    for raw_change in cast(list[object], changes):
        if not isinstance(raw_change, dict):
            continue
        change = cast(dict[str, Any], raw_change)
        key = change.get("key")
        cls = change.get("class")
        if (
            not isinstance(key, str)
            or not key
            or not isinstance(cls, str)
            or cls not in order
        ):
            continue
        model = change.get("model")
        suffix = ""
        if isinstance(model, str) and model and model != "*":
            suffix = f" ({markdown_code(model)})"
        rows.append((order[cls], key, str(model or ""), cls, suffix))
    rows.sort()
    return [f"- {cls}: {markdown_code(key)}{suffix}" for _, key, _, cls, suffix in rows]


def fmt_value(value: object) -> str:
    if value is None:
        return "n/a"
    if isinstance(value, float):
        return f"{value:.2f}" if abs(value) < 10 else f"{value:,.0f}"
    return f"{value:,}" if isinstance(value, int) else str(value)


def evidence_key(e: Mapping[str, Any]) -> tuple[Any, Any, Any, Any]:
    return (
        e.get("repo", ""),
        e.get("number", 0),
        e.get("path", ""),
        e.get("session_id", ""),
    )


def evidence_md(e: Mapping[str, Any]) -> str:
    if "session_id" in e:
        return str(e["session_id"])
    sessions = ", ".join(str(s) for s in e["sessions"])
    return f"{markdown_code(str(e['repo']))}#{e['number']} {markdown_code(str(e['path']))} ({e['edits']} edits: {sessions})"


def evidence_list_md(evidence: Sequence[Mapping[str, Any]]) -> str:
    text = ", ".join(evidence_md(e) for e in evidence[:MAX_LISTED])
    more = len(evidence) - MAX_LISTED
    if more > 0:
        text += f", and {more} more (the JSON report lists all {len(evidence)})"
    return text


def judged_md(judged: Mapping[str, Any]) -> list[str]:
    """The judged section; each excerpt and reason sits in one code span."""
    counts = judged["counts"]
    lines = [
        "",
        f"## {judged['title']}",
        "",
        str(judged["note"]),
        "",
        f"Candidates: {counts['candidates']}; judged a correction: {counts['correction']}; judged not a correction:"
        f" {counts['not-correction']}; without a verdict: {counts['unjudged']}; verdicts matching no candidate:"
        f" {counts['unmatched']}.",
    ]
    if judged["findings"]:
        lines.append("")
        lines += [
            f"- {markdown_code(f['turn_id'])}: {markdown_code(f['excerpt'])} (reason: {markdown_code(f['reason'])})"
            for f in judged["findings"]
        ]
    return lines


def _sessions_line(window: Mapping[str, Any]) -> str:
    span = f"{window['since'] or 'start'} to {window['until'] or 'now'}"
    versions = ", ".join(window["cc_versions"]) or "none"
    sessions = f"Sessions: {window['sessions']} ({span}); Claude Code {versions}"
    if window.get("automated_set_aside"):
        n = window["automated_set_aside"]
        sessions += f"; {n} automated session{'s' * (n != 1)} set aside"
    if window.get("unclassified"):
        n = window["unclassified"]
        sessions += f"; {n} session{'s' * (n != 1)} without an entrypoint kept"
    if window.get("sessions_not_found"):
        sessions += "; named but not in the store: " + ", ".join(
            markdown_code(s) for s in window["sessions_not_found"]
        )
    return sessions


def _metrics_section(
    data: Mapping[str, Any], statistic: Mapping[str, str]
) -> list[str]:
    lines = [
        "## Metrics",
        "",
        "| Metric | Value | Statistic | Store p90 | Threshold | Unit | n |",
        "|---|---|---|---|---|---|---|",
    ]
    for metric, row in data["metrics"].items():
        if row.get("not_applicable"):
            value = "not applicable"
        else:
            value = (
                "unavailable (canary lost)"
                if row.get("degraded")
                else fmt_value(row["value"])
            )
        store_p90 = fmt_value(row.get("p90")) + (
            " (stale baseline)" if row.get("baseline_stale") else ""
        )
        lines.append(
            f"| `{metric}` | {value} | {statistic.get(metric, 'median')} | {store_p90} | {fmt_value(row.get('threshold'))} | "
            f"{row['unit']} | {row['n']} |"
        )
    stale = [
        metric for metric, row in data["metrics"].items() if row.get("baseline_stale")
    ]
    if stale:
        lines += [
            "",
            f"Stale baseline: this store's p90 exceeds {fmt_value(data['stale_p90_factor'])} times the shipped threshold for "
            + ", ".join(f"`{m}`" for m in stale)
            + ". The thresholds are a reference machine's baseline (`reference/sweep-rules.json`), so a finding on"
            " these metrics may flag normal use here. Advisory: it does not change the exit code.",
        ]
    return lines


def _findings_section(data: Mapping[str, Any]) -> list[str]:
    lines = ["", "## Findings", ""]
    if not data["findings"]:
        lines.append("No session is over a threshold.")
        return lines
    lines += [
        "| Lens | Metric | Worst | Threshold | Over | Route | Suggested |",
        "|---|---|---|---|---|---|---|",
    ]
    for f in data["findings"]:
        lines.append(
            f"| {f['lens']} | `{f['metric']}` | {fmt_value(f['value'])} {f['unit']} | {fmt_value(f['threshold'])} | "
            f"{len(f['evidence'])} | {f['route']} | {f['suggested_skill']} |"
        )
    lines += [
        "",
        f"Sessions, or linked PRs, over each threshold, worst {MAX_LISTED} first:",
        "",
        *(
            f"- `{f['metric']}`: " + evidence_list_md(f["evidence"])
            for f in data["findings"]
        ),
    ]
    for f in data["findings"]:
        if f.get("by_kind"):
            kinds = ", ".join(
                f"{markdown_code(kind)} {n:,}" for kind, n in f["by_kind"].items()
            )
            lines += [
                "",
                f"`{f['metric']}` by kind over those sessions: {kinds}; dominant: {markdown_code(f['dominant_kind'])}.",
            ]
    return lines


def _drift_section(drift: Mapping[str, Any], classes: Sequence[str]) -> list[str]:
    counts = (
        ", ".join(f"{n} {cls}" for cls, n in drift["counts"].items() if n) or "none"
    )
    lines = ["", "## Drift", "", f"Changes since the baseline versions: {counts}."]
    named = drift_key_lines(drift.get("changes"), classes)
    if named:
        lines.append("")
        lines.extend(named)
    if drift["degraded_metrics"]:
        if named:
            lines.append("")
        lines.append(
            "Unavailable metrics: "
            + ", ".join(f"`{m}`" for m in drift["degraded_metrics"])
            + "."
        )
    return lines


def render_md(
    data: Mapping[str, Any],
    *,
    statistic: Mapping[str, str],
    classes: Sequence[str],
    header_md: Callable[[Any], list[str]],
) -> str:
    lines = [
        f"# Session audit ({data['scope']})",
        "",
        *header_md(data.get("header") or []),
        _sessions_line(data["window"]),
        "",
        *_metrics_section(data, statistic),
        *_findings_section(data),
    ]
    if "judged" in data:
        lines += judged_md(data["judged"])
    lines += _drift_section(data["drift"], classes)
    lines += ["", "## Unchecked", ""] + [
        f"- `{u['what']}`: {u['reason']}" for u in data["unchecked"]
    ]
    if data["suggestions"]:
        lines += ["", "## Suggestions", ""] + [
            f"- {s['skill']}: {s['why']}" for s in data["suggestions"]
        ]
    return "\n".join(lines) + "\n"


def hours_str(seconds: float | None) -> str:
    return "n/a" if seconds is None else f"{seconds / 3600:.1f}"


def tickets_md(
    data: Mapping[str, Any], *, header_md: Callable[[Any], list[str]]
) -> str:
    window = data["window"]
    span = f"{window['since'] or 'start'} to {window['until'] or 'now'}"
    lines = [
        f"# Ticket rollup ({data['scope']})",
        "",
        *header_md(data.get("header") or []),
        f"Sessions: {window['sessions']} ({span}); {data['unkeyed']} with no key matching {markdown_code(data['pattern'])};"
        f" {window['automated_set_aside']} automated set aside",
    ]
    if "branch_key" in data:
        lines[-1] += "; branch key: " + (
            markdown_code(data["branch_key"]) if data["branch_key"] else "none"
        )
    lines += [
        "",
        f"Span runs from the first session's start to the last one's end: a {data['span_label']}.",
        "",
    ]
    if not data["tickets"]:
        return "\n".join([*lines, "No session has a matching key."]) + "\n"
    lines += [
        "| Key | Sessions | Output tokens | Span (h) | PRs | Gaps between sessions (h) |",
        "|---|---|---|---|---|---|",
    ]
    for t in data["tickets"]:
        gaps = ", ".join(hours_str(g) for g in t["gaps_s"]) or "none"
        lines.append(
            f"| {markdown_code(t['key'])} | {len(t['sessions'])} | {fmt_value(t['output_tokens'])} | {hours_str(t['span_s'])} | {t['prs']} | {gaps} |"
        )
    return "\n".join(lines) + "\n"


def pr_md(data: Mapping[str, Any], *, header_md: Callable[[Any], list[str]]) -> str:
    window = data["window"]
    span = f"{window['since'] or 'start'} to {window['until'] or 'now'}"
    branch = markdown_code(data["branch"]) if data["branch"] else "not given"
    lines = [
        f"# Sessions on {markdown_code(data['repo'])} #{data['number']} ({data['scope']})",
        "",
        *header_md(data.get("header") or []),
        f"Sessions read: {window['sessions']} ({span}); head branch: {branch}",
        "",
    ]
    if not data["sessions"]:
        return (
            "\n".join([*lines, "No session links this PR or ran on its branch."]) + "\n"
        )
    lines += [
        "| Session | Class | Start | Matched by | Subagents | Output tokens |",
        "|---|---|---|---|---|---|",
    ]
    for s in data["sessions"]:
        lines.append(
            f"| {markdown_code(s['session_id'])} | {s['class']} | {s['start'] or 'n/a'} | {', '.join(s['matched_by'])}"
            f" | {s['subagents']} | {fmt_value(s['output_tokens'])} |"
        )
    return "\n".join(lines) + "\n"
