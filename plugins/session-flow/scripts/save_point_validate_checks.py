from __future__ import annotations

from dataclasses import dataclass

from handoff_chain import (
    BULLET_RE,
    HANDOFF_NAME_RE,
    HOP_FILE_SHAPES,
    MovePointer,
    follow,
    hop_file_path,
    section_spans,
)
from save_point_chain import _next_span, _successor
from save_point_doc import (
    CONTENT_KINDS,
    CheckKind,
    Doc,
    Entry,
    Finding,
    Findings,
    _ends_opening_ask,
    _fm_int,
    parse_doc,
    parse_entries,
)
from save_point_schema import (
    ARCHIVE_TYPE,
    CARRY_SETTLE_RE,
    CONTENT_ONLY_DOWNGRADE_FROM,
    CUMULATIVE,
    NEXT_CLOSED,
    OPEN_QUESTIONS_TITLES,
    OPENING_ASK_CAP,
    PROMOTED_MIN_QUOTE,
    PROMOTED_PREFIX,
    SETTLE_RE,
    TAG_RE,
    UNVERIFIED_PRED_RE,
    UNVERIFIED_RE,
)


@dataclass(frozen=True)
class UnverifiedContext:
    carried: tuple[str, ...]
    pred: Doc | None
    unread: bool = False
    hop_text: str | None = None


def _extract_goal_lines(body: list[str]) -> list[str]:
    goal_lines: list[str] = []
    skip = False
    for line in body:
        if skip:
            if _ends_opening_ask(line):
                skip = False
            else:
                continue
        if line.startswith(("Opening ask:", "**Next action serves it by:**")):
            skip = True
            continue
        if line.startswith(("**Amended:**", "**Goal")):
            continue
        if line.strip():
            goal_lines.append(line.strip())
    return goal_lines


def _opening_ask_line_count(body: list[str], ask_idx: int) -> int:
    block = 0
    for line in body[ask_idx + 1 :]:
        if _ends_opening_ask(line):
            break
        if line.strip():
            block += 1
    inline = body[ask_idx][len("Opening ask:") :].strip()
    if inline and not inline.startswith("see "):
        block += 1
    return block


def _check_original_goal(doc: Doc, f: Findings, hop: int) -> None:
    body = doc.section("Original goal")
    if body is None:
        return
    ask_idx = next(
        (i for i, line in enumerate(body) if line.startswith("Opening ask:")), None
    )
    if ask_idx is None:
        f.fail("Original goal: 'Opening ask:' line missing")
    goal_lines = _extract_goal_lines(body)
    first = goal_lines[0].lstrip("> ").strip() if goal_lines else ""
    if (
        not first
        or first.startswith("None.")
        or first.lower() in {"tbd", "todo", "n/a"}
    ):
        f.fail(
            "Original goal: the goal quote is empty or 'None.'; work with no statable goal is a defect to raise with the user, not a box to tick"
        )
    if ask_idx is not None and hop == 1:
        block = _opening_ask_line_count(body, ask_idx)
        if block > OPENING_ASK_CAP:
            f.warn(
                f"Original goal: 'Opening ask:' runs {block} lines (cap {OPENING_ASK_CAP}); the transcript is the full source"
            )


def _check_cumulative_tags(
    title: str, entries: list[Entry], hop: int, f: Findings
) -> None:
    seen: set[str] = set()
    for entry in entries:
        if entry.exempt:
            continue
        key = entry.normalized.casefold()
        if key in seen:
            f.warn(
                f"{title}: duplicate of an earlier entry (keep the oldest tag, "
                f"drop this copy): {entry.text[:60]!r}"
            )
        seen.add(key)
        tag = entry.tag
        if tag is None:
            f.fail(
                f"{title}: entry without an [hN] provenance tag: {entry.text[:60]!r}"
            )
        elif not 1 <= tag <= hop:
            f.fail(f"{title}: tag [h{tag}] out of range 1..{hop}: {entry.text[:60]!r}")


def _check_cumulative_carry(
    title: str,
    entries: list[Entry],
    pred_body: list[str],
    report,
) -> None:
    have = {entry.normalized for entry in entries}
    pointers = []
    for entry in entries:
        head, _, rest = entry.normalized.partition(": ")
        ref = head[len(PROMOTED_PREFIX) :].strip()
        if head.startswith(PROMOTED_PREFIX) and ref and rest:
            pointers.append((entry.tag, rest))
    for entry in parse_entries(pred_body):
        if entry.exempt or entry.normalized in have:
            continue
        match = next(
            (
                i
                for i, (tag, rest) in enumerate(pointers)
                if tag == entry.tag
                and len(rest) >= min(PROMOTED_MIN_QUOTE, len(entry.normalized))
                and entry.normalized.startswith(rest)
            ),
            None,
        )
        if match is not None:
            pointers.pop(match)
        else:
            report(
                f"{title}: predecessor entry dropped (keep it in place or under "
                f"'Superseded:', never delete): {entry.text[:60]!r}"
            )


def _check_cumulative(
    doc: Doc, f: Findings, hop: int, pred: Doc | None, pred_soft: bool
) -> None:
    for title in CUMULATIVE:
        body = doc.section(title)
        if body is None:
            continue
        entries = parse_entries(body)
        _check_cumulative_tags(title, entries, hop, f)
        if pred is None:
            continue
        pred_body = pred.section(title)
        if pred_body is not None:
            _check_cumulative_carry(title, entries, pred_body, f.carry(pred_soft))


def _goal_block(doc: Doc) -> list[str]:
    body = doc.section("Original goal") or []
    out: list[str] = []
    for line in body:
        if line.startswith(("**Amended:**", "Opening ask:")):
            break
        if line.strip():
            out.append(line.rstrip())
    return out


def _shrunk_copy(doc: Doc, previous: str) -> str | None:
    if doc.shape not in HOP_FILE_SHAPES or _successor(doc.path) is not None:
        return None
    span = _next_span(doc)
    root, hop = doc.frontmatter.get("chain_root", ""), _fm_int(doc, "hop")
    if span is None or doc.lines[span[0]] != NEXT_CLOSED:
        return None
    if not HANDOFF_NAME_RE.match(root) or hop is None:
        return None
    own = hop_file_path(
        doc.path.parent, root, hop, doc.frontmatter.get("session_id", "")
    )
    try:
        held = parse_doc(own)
    except (OSError, UnicodeDecodeError):
        return None
    fm = held.frontmatter
    if (
        fm.get("type") != ARCHIVE_TYPE
        or fm.get("moved_from") != previous
        or not held.sections
    ):
        return None
    return own.relative_to(doc.path.parent).as_posix()


def _check_headings(doc: Doc, f: Findings, expected: tuple[str, ...]) -> None:
    titles = doc.titles
    if titles != list(expected):
        for i, want in enumerate(expected):
            found = titles[i] if i < len(titles) else "<missing>"
            if found != want:
                f.fail(
                    f"headings: expected '## {want}' at position {i + 1}, found '## {found}' ({len(expected)} sections in order, '## Resume prompt' last)",
                    CheckKind.ORDER,
                )
                break
        else:
            f.fail(
                f"headings: extra section(s) after '## Resume prompt': {titles[len(expected) :]}",
                CheckKind.ORDER,
            )
    for title, start, end in doc.sections:
        if title not in expected:
            continue
        body_lines = [
            line.strip() for line in doc.lines[start + 1 : end] if line.strip()
        ]
        if not body_lines:
            if title in OPEN_QUESTIONS_TITLES:
                f.warn(
                    f"{title}: empty; write 'None.' plus a half-line reason (WARN only, does not block delivery)"
                )
            else:
                f.fail(f"{title}: empty; write 'None.' plus a reason")
        elif title in OPEN_QUESTIONS_TITLES and body_lines == ["None."]:
            f.warn(
                f"{title}: defaulted to 'None.' with no reason; add a half-line reason if none are open"
            )


def _moved_lines(
    doc: Doc, title: str, start: int, end: int, hop_text: str | None
) -> tuple[list[str], int, int, str] | None:
    held = [line for line in doc.lines[start + 1 : end] if line.strip()]
    pointer = MovePointer.parse(held[0]) if len(held) == 1 else None
    if pointer is None or not pointer.moves(title):
        return None
    base = doc.path.parent
    fm = doc.frontmatter
    own = hop_file_path(
        base,
        fm.get("chain_root", ""),
        _fm_int(doc, "hop") or 0,
        fm.get("session_id", ""),
    )
    if hop_text is not None and base / pointer.file == own:
        text = hop_text
    else:
        try:
            text = (base / pointer.file).read_text(encoding="utf-8", errors="replace")
        except OSError:
            return None
    lines = text.splitlines()
    at, stop = next(
        ((a, e) for name, a, e in section_spans(lines, 0) if name == pointer.heading),
        (None, None),
    )
    if at is None or stop is None:
        return None
    return lines, at + 1, stop, f" of {pointer.file}"


def _unverified_exempt_lines(
    body: list[str], first: int, title: str, hop: int, ctx: UnverifiedContext
) -> set[int]:
    if not any(CARRY_SETTLE_RE.match(line.strip()) for line in body):
        return set()
    held = (
        None
        if ctx.unread
        else {
            e.normalized
            for e in parse_entries(
                (
                    ctx.pred
                    and follow(
                        ctx.pred.section(title) or [], title, ctx.pred.path.parent
                    )
                )
                or []
            )
        }
    )
    exempt: set[int] = set()
    for entry in parse_entries(body):
        rest = TAG_RE.sub("", entry.text)
        if (
            entry.tag is not None
            and entry.tag < hop
            and UNVERIFIED_PRED_RE.match(rest)
            and (held is None or entry.normalized in held)
        ):
            exempt.add(first + entry.first_index)
    return exempt


def _check_unverified(doc: Doc, f: Findings, ctx: UnverifiedContext) -> None:
    hop = (_fm_int(doc, "hop") or 0) if doc.shape in HOP_FILE_SHAPES else len(doc.chain)
    for title, start, end in doc.sections:
        if title in ctx.carried:
            continue
        lines, first, place = doc.lines, start + 1, ""
        moved = _moved_lines(doc, title, start, end, ctx.hop_text)
        if moved is not None:
            lines, first, end, place = moved
        exempt = _unverified_exempt_lines(lines[first:end], first, title, hop, ctx)
        for i in range(first, end):
            line = lines[i]
            if i in exempt:
                rest = TAG_RE.sub("", BULLET_RE.sub("", line.strip(), count=1))
                line = UNVERIFIED_PRED_RE.sub("", rest)
            if any(
                not SETTLE_RE.search(line, m.end())
                for m in UNVERIFIED_RE.finditer(line)
            ):
                f.fail(
                    f"{title}: line {i + 1}{place} marks a claim UNVERIFIED without naming what settles it; end that line with '(settle: <command or URL>)': {lines[i].strip()[:60]!r}",
                    CheckKind.UNVERIFIED,
                )


def _downgrading_fail(findings: Findings, checks: int) -> Finding | None:
    return next(
        (
            x
            for x in findings.fails
            if checks < CONTENT_ONLY_DOWNGRADE_FROM or x.kind in CONTENT_KINDS
        ),
        None,
    )
