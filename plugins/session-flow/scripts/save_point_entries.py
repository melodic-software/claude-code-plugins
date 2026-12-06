from __future__ import annotations

import re
from datetime import datetime, timezone

from handoff_chain import (
    BULLET_RE,
    HOP_FILE_SHAPES,
    SHAPES,
    IdSpec,
    follow,
    id_of,
    retired_listings,
)
from save_point_chain import _next_span
from save_point_doc import (
    Doc,
    Entry,
    Findings,
    _fm_int,
    _parse_now,
    parse_entries,
)
from save_point_schema import (
    AMENDMENT_RE,
    DECISION_FIELDS,
    DECISION_TAG_RE,
    DIRECTION_HOPS_KEPT,
    FOLD_PREFIX,
    HANDOFF_TS_RE,
    ID_SPECS,
    LOOP_COUNT_RE,
    NEXT_CLOSED,
    POINTED_HEADINGS,
    RECURRING_RE,
    REDACTED_MARK,
    REMINDER_RE,
    REMINDER_SHAPE,
    REMINDERS,
    RESTORE_MANUAL,
    REWRITE_MARK,
    RULES,
    S3,
    SINCE_RE,
    TRAIL_TAG_RE,
)


def _id_entries(doc: Doc, spec: IdSpec) -> list[tuple[int | None, Entry, str]]:
    return [
        (id_of(spec.prefix, entry.text)[0], entry, title)
        for title in spec.sections
        for entry in parse_entries(doc.section(title) or [])
        if not entry.exempt
    ]


def _retired_ids(archived: str, spec: IdSpec) -> dict[int, str]:
    found: dict[int, str] = {}
    for lines, reason in retired_listings(archived, spec.retired_heading):
        n, rest = id_of(spec.prefix, BULLET_RE.sub("", lines[0].strip(), count=1))
        if n is not None:
            found[n] = rest.strip() if reason is None else reason
    return found


def _next_id(pred: Doc | None, spec: IdSpec) -> int:
    if pred is None:
        return 1
    floor, ids = None, []
    if pred.shape in HOP_FILE_SHAPES:
        floor = _fm_int(pred, spec.floor_key)
        ids = [n for n, _, _ in _id_entries(pred, spec) if n is not None]
    if floor is None and spec != RULES:
        text = "\n".join(pred.lines)
        ids += [int(n) for n in re.findall(rf"\b{spec.prefix}(\d+)\b", text)]
    return max(floor or 1, max(ids, default=0) + 1)


def _amendment_spans(
    lines: list[str],
) -> tuple[list[tuple[int, int]], list[str]]:
    spans: list[list[int]] = []
    plain: list[str] = []
    inside = False
    for i, line in enumerate(lines):
        if AMENDMENT_RE.match(line):
            spans.append([i, i + 1])
            inside = True
        elif inside and line.strip() and not line.startswith(("**", "Opening ask:")):
            spans[-1][1] = i + 1
        else:
            inside = False
            if line.strip():
                plain.append(line)
    return [(a, b) for a, b in spans], plain


def _entry_units(doc: Doc, title: str) -> tuple[list[tuple[str, ...]], list[str]]:
    lines = follow(doc.section(title) or [], title, doc.path.parent) or []
    if title == "Original goal":
        spans, plain = _amendment_spans(lines)
        return [tuple(lines[a:b]) for a, b in spans], plain
    return [
        (line,) for line in lines if line.strip() and not line.startswith(FOLD_PREFIX)
    ], []


def _folds(line: str, hop: int) -> bool:
    m = TRAIL_TAG_RE.match(line)
    newest = int(re.findall(r"\d+", m.group(1))[-1]) if m else None
    return newest is not None and hop - newest >= DIRECTION_HOPS_KEPT


def _id_specs(shape: int | None) -> tuple[IdSpec, ...]:
    """The id families a file of `shape` holds; shape 3's for a shape with none."""
    spec = SHAPES.get(shape) if isinstance(shape, int) else None
    return spec.id_specs if spec is not None and spec.id_specs else S3.id_specs


def _family(prefix: str) -> IdSpec:
    return next(spec for spec in ID_SPECS if spec.prefix == prefix)


def _converted_commands(pred: Doc | None, hop: int, date: str) -> list[str]:
    """Convert shape-4 Pending commands to `user · when now` shape-5 reminders."""
    if pred is None or REMINDERS in _id_specs(pred.shape):
        return []
    held = [
        entry.text
        for entry in parse_entries(pred.section("Pending commands") or [])
        if not entry.exempt
    ]
    return [
        f"- [M{n}] user · when now · {text} · added h{hop} {date[:10]}"
        for n, text in enumerate(held, start=1)
    ]


def _check_reminders(doc: Doc, f: Findings) -> None:
    if REMINDERS not in _id_specs(doc.shape):
        return
    open_ids: list[str] = []
    for n, entry, _ in _id_entries(doc, REMINDERS):
        if n is None:
            continue
        open_ids.append(f"[M{n}]")
        if not REMINDER_RE.match(entry.text):
            f.fail(f"Reminders: [M{n}] is not {REMINDER_SHAPE}: {entry.text[:60]!r}")
    span = _next_span(doc)
    if open_ids and span is not None and doc.lines[span[0]] == NEXT_CLOSED:
        f.warn(
            f"Reminders: this handoff is closed ({NEXT_CLOSED}) but {', '.join(open_ids)} are not retired; raise each in the closing turn, then retire it 'raised at chain close', or on an unattended run list each user or 'at close' entry under Needs you"
        )


def _recurring_entries(lines: list[str]) -> list[list[str]]:
    """Each `[loop]`, `[cron]`, `[monitor]` or `[off-thread]` entry with its body."""
    entries: list[list[str]] = []
    current: list[str] | None = None
    for line in lines:
        if RECURRING_RE.match(line):
            current = [line]
            entries.append(current)
        elif current is not None and line.startswith((" ", "\t")) and line.strip():
            current.append(line)
        else:
            current = None
    return entries


def _written_at(name: str) -> datetime | None:
    match = HANDOFF_TS_RE.match(name)
    if match is None:
        return None
    return datetime.strptime(match.group(1), "%Y%m%dT%H%M%SZ").replace(
        tzinfo=timezone.utc
    )


def _check_recurring(doc: Doc, f: Findings) -> None:
    previous_at = _written_at(doc.frontmatter.get("previous_handoff") or "")
    for entry in _recurring_entries(doc.section("Environment to re-establish") or []):
        head = entry[0]
        text = "\n".join(entry)
        if REDACTED_MARK in text and RESTORE_MANUAL not in text:
            f.fail(
                f"Environment to re-establish: {head[:60]!r} lost text to redaction and must end with '· {RESTORE_MANUAL} (held a secret; re-create from <source>)', so the resumed session never re-arms it"
            )
        if head.startswith(("- [loop] ", "- [cron] ")):
            count = LOOP_COUNT_RE.search(head)
            if count is None or int(count.group(1)) != len(entry) - 1:
                f.warn(
                    f"Environment to re-establish: {head[:60]!r} needs 'prompt (<L> lines):' with the prompt on exactly the next <L> indented lines"
                )
        since = SINCE_RE.search(head)
        started = _parse_now(since.group(1)) if since else None
        if previous_at and started and started < previous_at:
            f.warn(
                f"Environment to re-establish: {head[:60]!r} runs since before the previous handoff was written, so it was carried across more than one hop; the resumed session shows it and re-arms it only after the user confirms"
            )


def _carries(pred: Doc | None, spec: IdSpec) -> bool:
    if spec == RULES or pred is None or pred.shape not in HOP_FILE_SHAPES:
        return False
    entries = _id_entries(pred, spec)
    return (
        _fm_int(pred, spec.floor_key) is not None
        and bool(entries)
        and all(n is not None for n, _, _ in entries)
    )


def _retire_reasons(archived: str) -> list[str]:
    return [
        reason
        for heading in POINTED_HEADINGS
        for _, reason in retired_listings(archived, heading)
        if reason
    ]


def _check_decision_fields(doc: Doc, f: Findings) -> None:
    spec = S3.id_spec("D")
    for n, entry, title in _id_entries(doc, spec):
        rest = id_of(spec.prefix, entry.text)[1]
        tag = DECISION_TAG_RE.match(rest)
        if not tag:
            continue
        fields = rest.split(f" {REWRITE_MARK} h")[0]
        labels = "|".join(DECISION_FIELDS)
        missing = [
            name
            for name in DECISION_FIELDS
            if not re.search(rf"\b{name}:\s*(?!(?:{labels}):)[^;\s]", fields)
        ]
        if missing:
            ref = f"D{n}" if n is not None else repr(entry.text[:60])
            f.fail(
                f"{title}: [{tag.group(1)}] decision lacks "
                f"{', '.join(name + ':' for name in missing)}; "
                f"add buys:/surface:/cost: to {ref}"
            )
