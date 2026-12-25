from __future__ import annotations

import datetime
import json
import re
import sys
from pathlib import Path
from typing import NamedTuple, TypedDict

sys.path.insert(0, str(Path(__file__).resolve().parent))

from suppression_lex import COMMENT_MARKERS

SURFACE = "code-metrics:audit-suppressions"
NO_REASON = "code-metrics/audit-suppressions/rule-no-reason"
NO_RULE_ID = "code-metrics/audit-suppressions/rule-no-rule-id"
TIER = "IMPORTANT"
UNNAMED = {marker.tool for marker in COMMENT_MARKERS if marker.rule_list is None}
UNNAMED.add("gitleaks")
DASHED_SLOT = "after ` -- ` at the end of the directive"
TEXT_SLOT = "as text after the directive on the same line"
COMMENT_SLOT = "in a comment after the directive on the same line"
LINE_ABOVE = "in a comment on the line directly above"
ABOVE_SLOT = f"{LINE_ABOVE}, because the tool reads the whole comment as the directive"
SLOTS = {
    "biome": "after `: ` at the end of the directive",
    "csharp": "in the `Justification` argument of the attribute",
    "eslint": DASHED_SLOT,
    "gosec": DASHED_SLOT,
    "markdownlint": "in a second `<!-- -->` comment on the same line",
    "powershell": "in a `Justification` argument on the attribute",
    "rubocop": DASHED_SLOT,
    "stylua": ABOVE_SLOT,
    "typos": ABOVE_SLOT,
    "yamllint": ABOVE_SLOT,
}
FORM_SLOTS = {
    "csharp": (
        re.compile(r"\A\s*#\s*pragma\s+warning\s+disable\b"),
        "in a `//` comment after the pragma on the same line",
    ),
    "mypy": (re.compile(r"#\s*mypy\s*:"), ABOVE_SLOT),
    "markdownlint": (
        re.compile(r"markdownlint-configure-file", re.IGNORECASE),
        LINE_ABOVE,
    ),
}
RULELESS_FORMS = (
    (
        re.compile(r"mypy\s*:\s*ignore-errors"),
        ' (use `# mypy: disable-error-code="<code>"`; `ignore-errors` takes no rule id)',
    ),
    (
        re.compile(r"pylint\s*:\s*skip-file"),
        " (use `# pylint: disable=<rule>`; `skip-file` takes no rule id)",
    ),
)


class Suppression(TypedDict):
    file: str
    line: int
    tool: str
    rules: list[str]
    wildcards: list[str]
    justified: bool
    reason: str | None


class Scope(TypedDict):
    mode: str
    base: str | None
    files: int


class Document(TypedDict):
    scope: Scope
    suppressions: list[Suppression]
    unread: list[str]


class Row(NamedTuple):
    file: str
    line: int
    rule: str
    finding: str
    action: str


_YAML_IMPLICIT_BOOL = frozenset(
    {"true", "false", "yes", "no", "on", "off", "null", "~"}
)
_YAML_IMPLICIT_PATTERNS = (
    re.compile(r"\A[+-]?[0-9]+\Z"),
    re.compile(r"\A[+-]?[0-9]*\.[0-9]+([eE][+-]?[0-9]+)?\Z"),
    re.compile(r"\A[0-9]{4}-[0-9]{2}-[0-9]{2}"),
    re.compile(r"\A0[xXoObB][0-9a-fA-F_]+\Z"),
)
_YAML_QUOTE_PATTERN = re.compile(r"\A[-?:,\[\]{}#&*!|>%@`\"']|: | #|\A\Z|[ \t]\Z")


def _yaml_scalar(value: str) -> str:
    if (
        value.lower() in _YAML_IMPLICIT_BOOL
        or any(pat.search(value) for pat in _YAML_IMPLICIT_PATTERNS)
        or _YAML_QUOTE_PATTERN.search(value)
    ):
        escaped = value.replace("\\", "\\\\").replace('"', '\\"')
        return f'"{escaped}"'
    return value


def _cell(value: object) -> str:
    text = str(value).replace("\r", " ").replace("\n", " ")
    if "|" not in text:
        return text
    out: list[str] = []
    run = 0
    for ch in text:
        if ch == "|" and run % 2 == 0:
            out.append("\\")
        out.append(ch)
        run = run + 1 if ch == "\\" else 0
    return "".join(out)


def _wildcards(found: Suppression) -> str:
    names = ", ".join(f"`{name}`" for name in found["wildcards"])
    return f"the wildcard{'s' if len(found['wildcards']) > 1 else ''} {names}"


def _subject(found: Suppression) -> str:
    tool = found["tool"]
    if found["rules"] or found["wildcards"]:
        named = found["rules"] + ([_wildcards(found)] if found["wildcards"] else [])
        return f"{tool} suppression of {', '.join(named)}"
    if tool == "typescript":
        return "typescript directive (it cannot name an error code)"
    if tool in UNNAMED:
        return f"{tool} directive (it cannot name a rule)"
    return f"{tool} suppression naming no rule id"


def _source_line(path: Path, line: int) -> str:
    try:
        with path.open(encoding="utf-8", errors="replace") as handle:
            return next((text for n, text in enumerate(handle, 1) if n == line), "")
    except OSError:
        return ""


def _slot(found: Suppression, source: str) -> str:
    tool = found["tool"]
    if tool in FORM_SLOTS:
        form, slot = FORM_SLOTS[tool]
        if form.search(source):
            return slot
    return SLOTS.get(tool, TEXT_SLOT if tool in UNNAMED else COMMENT_SLOT)


def _ruleless_form(source: str) -> str:
    return next((note for form, note in RULELESS_FORMS if form.search(source)), "")


def _rule_id_step(found: Suppression, source: str) -> str:
    if found["wildcards"]:
        return f"replace {_wildcards(found)} with the rule ids you mean to silence and "
    if found["rules"]:
        return ""
    return f"name the rule id it silences in the directive{_ruleless_form(source)} and "


def _reason_action(found: Suppression, source: str) -> str:
    if found["tool"] == "typescript":
        return (
            "Decide whether the silenced error is a false positive. If it is, write the reason "
            f"{TEXT_SLOT}; if it is not, fix the code and delete the directive."
        )
    slot = _slot(found, source)
    if found["tool"] in UNNAMED:
        return (
            "Decide whether switching this check off is justified. If it is, write the reason "
            f"{slot}; if it is not, fix the code and delete the directive."
        )
    return (
        "Decide whether the silenced check is a false positive. If it is, "
        f"{_rule_id_step(found, source)}write the reason {slot}; if it is not, fix the code and delete the suppression."
    )


def _rule_id_action(found: Suppression, source: str) -> str:
    if found["wildcards"]:
        return (
            f"Replace {_wildcards(found)} with the rule ids the stated reason is about: a wildcard "
            "also silences rules that the reason does not cover. If the reason covers no single "
            "rule, fix the code and delete the suppression."
        )
    return (
        "The directive silences every rule the tool checks on its span. Name the rule id the "
        f"stated reason is about in the directive{_ruleless_form(source)}; if the reason covers no "
        "single rule, fix the code and delete the suppression."
    )


def _row(found: Suppression, source: str) -> Row:
    file, line = found["file"], found["line"]
    if not found["reason"]:
        finding = f"{NO_REASON}: {_subject(found)}, no reason on the line"
        return Row(file, line, NO_REASON, finding, _reason_action(found, source))
    finding = f'{NO_RULE_ID}: {_subject(found)}, reason "{found["reason"]}"'
    return Row(file, line, NO_RULE_ID, finding, _rule_id_action(found, source))


def _is_inside_root(file: str) -> bool:
    path = Path(file)
    return not path.is_absolute() and path.parts[:1] != ("..",)


def _surfaces(
    document: Document, rows: list[Row], inside: list[Suppression]
) -> list[str]:
    scope = document["scope"]
    where = {
        "change": f"lines added since {scope['base']}",
        "all": "the whole tree",
        "paths": "the named paths",
    }[scope["mode"]]
    examined = len(document["suppressions"])
    ran = (
        f"Ran: [{SURFACE} ({where}, {scope['files']} files in scope, "
        f"{examined} suppressions examined)]."
    )
    emitted = {row.rule for row in rows}
    quiet = [rule for rule in (NO_REASON, NO_RULE_ID) if rule not in emitted]
    if quiet:
        ran += f" Returned no result: [{', '.join(quiet)}]."
    justified = [found for found in inside if found["justified"]]
    with_reason = sum(1 for found in inside if found["reason"])
    with_rule = sum(1 for found in justified if found["rules"])
    declined = (
        (NO_REASON, with_reason, "reason-on-line"),
        (NO_RULE_ID, with_rule, "rule-id-on-line"),
        (NO_RULE_ID, len(justified) - with_rule, "tool-names-no-rule"),
    )
    lines = [ran]
    lines += [
        f"Declined candidates: {rule} count={count} reason={why}"
        for rule, count, why in declined
    ]
    if outside := examined - len(inside):
        lines.append(
            f"Not examined: {outside} suppressions outside the repository root."
        )
    if unread := len(document["unread"]):
        lines.append(f"Not examined: {unread} files the scanner has no file kind for.")
    return lines


def _create_file(memory: Path, branch: str, now: datetime.datetime) -> Path:
    slug = re.sub(r"[^a-z0-9._-]", "-", branch.lower())
    target = memory / "reviews" / slug
    target.mkdir(parents=True, exist_ok=True)
    ignore = memory / ".gitignore"
    if not ignore.exists():
        ignore.write_text("*\n", encoding="utf-8")
        print(
            f"audit-suppressions.sh: created {ignore} holding * so the memory root stays out of git",
            file=sys.stderr,
        )
    stem = now.strftime("%Y%m%dT%H%M%SZ") + "-suppressions"
    attempt = 1
    while True:
        path = target / (f"{stem}.md" if attempt == 1 else f"{stem}-{attempt}.md")
        try:
            path.touch(mode=0o644, exist_ok=False)
        except FileExistsError:
            attempt += 1
        else:
            return path


def main(argv: list[str]) -> int:
    document_path, branch, root_argument, memory_dir = argv
    document: Document = json.loads(Path(document_path).read_text(encoding="utf-8"))
    if document["scope"]["files"] == 0:
        print(
            "\nNo findings file: 0 files in scope, so the run examined nothing to record."
        )
        return 0
    root = Path(root_argument).resolve()
    inside = [
        found for found in document["suppressions"] if _is_inside_root(found["file"])
    ]
    rows = [
        _row(found, _source_line(root / found["file"], found["line"]))
        for found in inside
        if not found["justified"]
    ]
    rows.sort(key=lambda row: (row.file, row.line))
    now = datetime.datetime.now(datetime.timezone.utc)
    lines = [
        "---",
        "type: review-findings",
        f"date: {now.strftime('%Y-%m-%dT%H:%M:%SZ')}",
        f"branch: {_yaml_scalar(branch)}",
        "---",
        "",
        "## Findings",
        "",
        "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |",
        "|------|------|------------|----------|------------|---------|--------|",
    ]
    lines += [
        f"| {rank} | {TIER} | high | {_cell(f'{row.file}:{row.line}')} | {SURFACE} "
        f"| {_cell(row.finding)} | {_cell(row.action)} |"
        for rank, row in enumerate(rows, 1)
    ]
    lines += ["", "## Surfaces", "", *_surfaces(document, rows, inside)]
    path = _create_file(root / memory_dir, branch, now)
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")
    print(f"\nFindings file: {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
