import json
import os
import re
from pathlib import Path
from typing import Any, cast

findings_path = Path(os.environ["AP_FINDINGS"])
report_path = Path(os.environ["AP_REPORT"])

with findings_path.open(encoding="utf-8") as fh:
    doc: dict[str, Any] = json.load(fh)

sections: dict[str, Any] = doc.get("sections", {})
lanes: list[dict[str, Any]] = doc.get("lanes", [])
run: dict[str, Any] = doc.get("run", {}) or {}
gate: dict[str, Any] = doc.get("gate", {}) or {}
comparability: dict[str, Any] = doc.get("comparability", {}) or {}

TIERS = [("mechanical", "derived tier"), ("behavioral", "judged tier")]
ORDER = ["notes", "suppressed", "delegated", "skipped", "verification", "inventory"]
SEVERITY_ORDER = ["blocker", "error", "warning", "warn", "info", "unspecified"]


def one_line(value: object) -> str:
    return " ".join("".join(c if c.isprintable() else " " for c in str(value)).split())


def code(value: object) -> str:
    return "`{}`".format(one_line(value).replace("`", "'"))


def cell(value: object) -> str:
    return re.sub(r"(?<!\\)\\*\|", r"\\|", code(value))


def word(value: object) -> str:
    return re.sub(r"([\\*_~\[\]<>&])", r"\\\1", code(value)[1:-1])


BLOCK_START_RE = re.compile(
    r"#{1,6}(?:\s|$)|[-+*](?:\s|$)|([-*_])(?:\s*\1)+\s*$|[>|]|```|~~~"
)


def text(value: object) -> str:
    line = re.sub(r"(?<!\\)\\*([\[<])", r"\\\1", one_line(value))
    line = re.sub(r"^(\d{1,9})([.)])(?=\s|$)", r"\1\\\2", line)
    return "\\" + line if BLOCK_START_RE.match(line) else line


def collapse_dotdot(absolute: Path) -> Path:
    collapsed = Path(absolute.anchor)
    for part in absolute.relative_to(absolute.anchor).parts:
        collapsed = collapsed.parent if part == ".." else collapsed / part
    return collapsed


def lane_of(row: dict[str, Any]) -> Any:
    given = row.get("attempt")
    attempt = cast("dict[str, Any]", given) if isinstance(given, dict) else {}
    return row.get("lane") or attempt.get("lane") or "unknown"


out: list[str] = []
out.append("<!-- {} -->".format(doc.get("ownership", "audit-pass/report/v1")))
out.append("")
out.append("# audit-pass report")
out.append("")

out.append("## Header")
out.append("")
out.append("| | |")
out.append("|---|---|")
out.append("| Run | {} |".format(cell(run.get("id", "unknown"))))
out.append("| Target | {} |".format(cell(doc.get("target", "unknown"))))
out.append(
    f"| Report directory | {cell(collapse_dotdot(report_path.absolute()).parent)} |"
)
out.append(
    "| HEAD at scan baseline | {} |".format(cell(run.get("headBaseline", "unknown")))
)
out.append(
    "| HEAD at audit endpoint | {} |".format(cell(run.get("headEndpoint", "unknown")))
)
out.append("| Harness | {} |".format(cell(run.get("harness", "unknown"))))
out.append("| Arguments | {} |".format(cell(run.get("arguments", "none"))))
lane_names = ", ".join(cell(lane["lane"]) for lane in lanes) or "none"
scope_prefix = "partial-scope: " if doc.get("partialScope") else ""
out.append(f"| Lane set | {scope_prefix}{lane_names} |")
out.append("")

out.append("## Verdict")
out.append("")
out.append("- Determinism gate: **{}**".format(word(gate.get("verdict", "unknown"))))
if gate.get("reason"):
    out.append("  - {}".format(text(gate["reason"])))
out.append(
    "- Comparability: **{}**".format(word(comparability.get("verdict", "unknown")))
)
if comparability.get("movedInput"):
    out.append("  - input that moved: {}".format(code(comparability["movedInput"])))
props: dict[str, Any] = gate.get("properties") or {}
if props:
    out.extend(f"- {code(name)}: **{word(props[name])}**" for name in sorted(props))
else:
    out.append("- P1-P6: **not evaluated**, no verdict supplied")
out.append("")

counts = {name: len(sections.get(name, []) or []) for name in sections}

by_severity: dict[str, int] = {}
for tier_key, _label in TIERS:
    tier_rows: list[dict[str, Any]] = sections.get(tier_key) or []
    for row in tier_rows:
        name = word(row.get("severity") or "unspecified")
        by_severity[name] = by_severity.get(name, 0) + 1
ranked = [s for s in SEVERITY_ORDER if s in by_severity]
ranked += sorted(s for s in by_severity if s not in SEVERITY_ORDER)
severity_part = ", ".join(f"{by_severity[s]} {s}" for s in ranked) or "none"

headline = (
    f"{counts.get('mechanical', 0)} derived, {counts.get('behavioral', 0)} judged "
    f"(by severity: {severity_part}), {counts.get('notes', 0)} notes, "
    f"{counts.get('suppressed', 0)} suppressed, {counts.get('skipped', 0)} skipped, "
    f"across {len(lanes)} lanes"
)
out.append("## Headline")
out.append("")
out.append(headline)
out.append("")


def render_finding(row: dict[str, Any]) -> list[str]:
    ident: dict[str, Any] = row.get("identity") or {}
    sites: list[dict[str, Any]] = ident.get("sites") or []
    where = ", ".join(
        "{} @ {}".format(
            code(s.get("surface")), code(s.get("anchor/v1", s.get("anchor")))
        )
        for s in sites
    )
    bits = [
        "- **{}** {}".format(
            word(row.get("severity") or "unspecified"),
            code(ident.get("check", "unknown")),
        ),
        "  - claim: {}".format(code(ident.get("claim", "unknown"))),
        "  - site: %s" % (where or "none"),
        "  - id: {}".format(
            code(row.get("finding_id/v1", row.get("finding_id", "unknown")))
        ),
    ]
    if row.get("group"):
        bits.append("  - group: {}".format(code(row["group"])))
    if one_line(row.get("prose") or ""):
        bits.append("  - {}".format(text(row["prose"])))
    elif row.get("detail"):
        bits.append("  - {}".format(code(row["detail"])))
    return bits


for key, label in TIERS:
    out.append(f"## Findings, {label}")
    out.append("")
    findings: list[dict[str, Any]] = sections.get(key) or []
    if not findings:
        out.append("none")
    else:
        by_lane: dict[str, list[dict[str, Any]]] = {}
        for row in findings:
            by_lane.setdefault(word(lane_of(row)), []).append(row)
        for lane in sorted(by_lane):
            out.append(f"### {lane}")
            out.append("")
            for row in by_lane[lane]:
                out.extend(render_finding(row))
            out.append("")
    out.append("")


def render_rows(rows: list[Any]) -> None:
    if not rows:
        out.append("none")
    else:
        for row in rows:
            if isinstance(row, dict):
                fields = sorted(cast("dict[str, Any]", row).items())
                out.append("- " + ", ".join(f"{code(k)}: {code(v)}" for k, v in fields))
            else:
                out.append(f"- {text(row)}")
    out.append("")


for key in ORDER:
    out.extend([f"## {key.capitalize()}", ""])
    render_rows(sections.get(key) or [])

checks: dict[str, Any] = doc.get("crossLaneChecks") or {}
out.extend(["## Cross-lane checks", ""])
out.append(
    "- `unreadableCheckStatus`: "
    + code(checks.get("unreadableCheckStatus", "not-evaluated"))
)
out.append("")
for key in (
    "overlaps",
    "suppressionContradictions",
    "unreadableMismatches",
    "unreadableUnchecked",
    "splitGroups",
):
    out.extend([f"### {key}", ""])
    render_rows(checks.get(key) or [])

with report_path.open("w", encoding="utf-8") as fh:
    fh.write("\n".join(out).rstrip("\n") + "\n")

print(headline)
