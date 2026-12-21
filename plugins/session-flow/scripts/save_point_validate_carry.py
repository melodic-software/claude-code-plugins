from __future__ import annotations

import re
from collections import Counter
from collections.abc import Callable
from dataclasses import dataclass

from handoff_chain import (
    HOP_FILE_SHAPES,
    SHAPES,
    entry_text,
    follow,
    id_of,
    read_chain,
    retired_in,
    retired_listings,
    section_of,
)
from save_point_chain import _chain_hop_paths, _sibling
from save_point_doc import (
    CheckKind,
    Doc,
    Findings,
    _cells,
    _fm_int,
    _parse_prior_rows,
    _section_lines,
    _squash,
    _trim_blank,
    parse_entries,
)
from save_point_entries import (
    _carries,
    _entry_units,
    _folds,
    _id_entries,
    _id_specs,
    _retire_reasons,
    _retired_ids,
)
from save_point_schema import (
    ASK_POINTER,
    CODIFIED_RE,
    CUMULATIVE,
    FIRST_HOP_PRIOR,
    FOLD_PREFIX,
    NEW_HOME_RE,
    POINTED_HEADINGS,
    PRIOR_ROWS_KEPT,
    REWRITE_MARK,
    REWRITE_MARK_RE,
    RULES,
    S3,
)
from save_point_standing import (
    _index_lines,
    _index_pointer,
    _is_pointer,
    _read_index,
    _verbatim_ask,
    index_rel,
)
from save_point_validate_checks import _goal_block


@dataclass(frozen=True)
class ArchiveCheckContext:
    pred: Doc | None
    start: int
    rel: str
    archived: str | None
    report: Callable[[str], None]
    first_split: bool = False
    index: str | None = None


def _fold_pointed(doc: Doc) -> bool:
    title = "Direction changes"
    body = follow(doc.section(title) or [], title, doc.path.parent) or []
    return any(line.startswith(FOLD_PREFIX) for line in body)


def _check_section_retirements(
    doc: Doc, title: str, heading: str, ctx: ArchiveCheckContext
) -> None:
    if ctx.pred is None:
        raise ValueError("predecessor required for retirement check")
    hop = _fm_int(doc, "hop") or 0
    folded = _fold_pointed(doc)
    pred_units, pred_plain = _entry_units(ctx.pred, title)
    own_units, own_plain = _entry_units(doc, title)
    remaining = iter(own_plain)
    for line in pred_plain:
        if not any(line == own for own in remaining):
            ctx.report(
                f"{title}: the predecessor's goal lines (quote, intent, vision, opening ask) stay byte for byte and in order; missing or changed: {line[:60]!r}"
            )
            break
    listed = retired_listings(ctx.archived or "", heading)
    reasoned = Counter(lines for lines, reason in listed if reason)
    unreasoned = {lines for lines, reason in listed if reason == ""}
    cursor = 0
    for unit in pred_units:
        at = next(
            (i for i in range(cursor, len(own_units)) if own_units[i] == unit),
            None,
        )
        if at is not None:
            cursor = at + 1
        elif reasoned[unit]:
            reasoned[unit] -= 1
        elif unit in own_units:
            ctx.report(
                f"{title}: predecessor entry moved out of order (carried entries keep their order): {unit[0][:60]!r}"
            )
        elif title == "Direction changes" and _folds(unit[0], hop):
            if not folded:
                ctx.report(
                    f"{title}: predecessor line folded out without the '{FOLD_PREFIX.strip()}' pointer line `new` writes; keep that line: {unit[0][:60]!r}"
                )
        elif unit in unreasoned:
            ctx.report(
                f"{title}: predecessor entry listed under '## {heading}' in {ctx.rel} with an empty 'Retired:' reason: {unit[0][:60]!r}"
            )
        else:
            ctx.report(
                f"{title}: predecessor entry left this file without a retirement; keep it here, or retire it through the 'retire' list of fill or amend, which lists it in {ctx.rel} under '## {heading}' with its reason: {unit[0][:60]!r}"
            )


def _check_codified_and_backrefs(
    doc: Doc, f: Findings, ctx: ArchiveCheckContext
) -> None:
    if ctx.pred is None:
        raise ValueError("predecessor required for backref check")
    text = ctx.archived or ""
    rules = {rid for rid, _, _ in _id_entries(doc, RULES) if rid is not None}
    for reason in _retire_reasons(text):
        m = CODIFIED_RE.search(reason)
        if m and int(m.group(1)) not in rules:
            f.fail(
                f"archive: a retirement in {ctx.rel} reads 'codified in [R{m.group(1)}]', but [R{m.group(1)}] is not in this file",
                CheckKind.POINTER,
            )
    retired_rules = {
        rid: reason
        for rid, reason in _retired_ids(text, RULES).items()
        if not NEW_HOME_RE.search(reason)
    }
    if not retired_rules:
        return
    pointed: set[int] = set()
    for _, path in _chain_hop_paths(ctx.pred, ctx.start):
        try:
            earlier = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        for reason in _retire_reasons(earlier):
            pointed.update(int(n) for n in re.findall(r"\[R(\d+)\]", reason))
    for rid in sorted(pointed & set(retired_rules)):
        f.warn(
            f"archive: [R{rid}] is retired in {ctx.rel}, but an earlier retired entry points at it; name the rule's new home in its reason (another [R<n>], 'promoted to <file>', or a path)"
        )


def _check_retired_entries(doc: Doc, f: Findings, ctx: ArchiveCheckContext) -> None:
    if ctx.pred is None:
        raise ValueError("predecessor required for retired entries check")
    if _fold_pointed(ctx.pred) and not _fold_pointed(doc):
        ctx.report(
            f"Direction changes: the predecessor's '{FOLD_PREFIX.strip()}' pointer line is missing; keep the line `new` wrote, so the folded lines stay reachable"
        )
    for title, heading in S3.retired_entry_sections.items():
        _check_section_retirements(doc, title, heading, ctx)
    _check_codified_and_backrefs(doc, f, ctx)


def _check_id_reuse(
    doc: Doc, f: Findings, pred: Doc | None, archived: str | None
) -> None:
    retired = read_chain(pred.path, strict=True).retired_ids() if pred else {}
    for prefix, ids in retired_in(archived or "", SHAPES.get(doc.shape, S3)).items():
        for n, text in ids.items():
            retired.setdefault(prefix, {}).setdefault(n, text)
    for spec in _id_specs(doc.shape):
        spent = retired.get(spec.prefix, {})
        for n, entry, title in _id_entries(doc, spec):
            was = spent.get(n) if n is not None else None
            if was is not None and entry_text(spec.prefix, entry.lines)[1] != was:
                f.fail(
                    f"{title}: [{spec.prefix}{n}] was retired earlier in this chain for a different entry ({was[:60]!r}), so this entry reuses a spent id (id_reuse); give it the next unused id, {spec.floor_key} in the frontmatter",
                    CheckKind.ID_REUSE,
                )


def _check_carry_spec(doc: Doc, spec, arch: str, ctx: ArchiveCheckContext) -> None:
    if ctx.pred is None or ctx.archived is None:
        raise ValueError("predecessor and archive required for carry spec check")
    hop = _fm_int(doc, "hop")
    own = {n: e for n, e, _ in _id_entries(doc, spec) if n is not None}
    retired = _retired_ids(ctx.archived, spec)
    marked = _carries(ctx.pred, spec)
    for n, entry, title in _id_entries(ctx.pred, spec):
        if n is None:
            continue
        ref = f"[{spec.prefix}{n}]"
        prior = _squash(entry.text)
        if n in own:
            if _squash(own[n].text) == prior:
                continue
            if prior not in arch:
                ctx.report(
                    f"{title}: changed entry {ref} has no prior text in {ctx.rel}; an entry rewritten in place keeps its predecessor text there"
                )
            elif marked and not any(
                int(m.group(1)) == hop for m in REWRITE_MARK_RE.finditer(own[n].text)
            ):
                ctx.report(
                    f"{title}: carried entry {ref} changed without a retire or a rewrite mark; keep the text `new` copied, end a rewrite with '{REWRITE_MARK} h{hop}: <why>' (the prior text stays in {ctx.rel}), or retire it through the 'retire' list"
                )
        elif prior not in arch:
            ctx.report(
                f"{title}: predecessor entry {ref} is in neither this file nor {ctx.rel}"
            )
        elif not retired.get(n) or _squash(
            id_of(spec.prefix, entry.text)[1]
        ).startswith(_squash(retired[n])):
            ctx.report(
                f"{title}: predecessor entry {ref} left this file without a retirement; keep it here, or retire it through the 'retire' list of fill or amend as {{'ref': '{ref}', 'reason': ...}}, which lists it in {ctx.rel} under '## {spec.retired_heading}'. An entry never leaves to meet the size cap"
            )


def _check_carry_legacy(doc: Doc, f: Findings, ctx: ArchiveCheckContext) -> None:
    if ctx.pred is None:
        raise ValueError("predecessor required for legacy carry check")
    if ctx.first_split:
        lines = _section_lines(doc, "Original goal")
        pointer = next((line for line in lines if line.startswith(ASK_POINTER)), None)
        if pointer is not None:
            target = pointer[len(ASK_POINTER) :].split(" ", 1)[0]
            root = _sibling(doc.path.parent, target)
            if root is not None and _verbatim_ask(root):
                f.fail(
                    f"Original goal: '{ASK_POINTER}{target}' must be replaced by that file's verbatim Opening ask on the first shape-3 hop"
                )
    if ctx.pred.section("Original goal") is not None:
        pred_goal = _goal_block(ctx.pred)
        if pred_goal and pred_goal != _goal_block(doc)[: len(pred_goal)]:
            f.warn(
                "Original goal: the goal quote differs from the predecessor's (copied off disk, never restated)"
            )
    if ctx.archived is None:
        return
    arch = _squash(ctx.archived)
    hot = _squash("\n".join(doc.lines))
    for title in CUMULATIVE:
        for entry in parse_entries(ctx.pred.section(title) or []):
            text = _squash(entry.text)
            if not entry.exempt and text not in arch and text not in hot:
                ctx.report(
                    f"{title}: predecessor entry is in neither this file nor {ctx.rel}: {entry.text[:60]!r}"
                )


def _check_carry_3(doc: Doc, f: Findings, ctx: ArchiveCheckContext) -> None:
    if ctx.pred is None:
        raise ValueError("predecessor required for shape-3 carry check")
    if ctx.pred.shape in HOP_FILE_SHAPES:
        _check_retired_entries(doc, f, ctx)
        if ctx.archived is None:
            return
        arch = _squash(ctx.archived)
        for spec in _id_specs(doc.shape):
            _check_carry_spec(doc, spec, arch, ctx)
        return
    _check_carry_legacy(doc, f, ctx)


def _retire_pointers(doc: Doc) -> list[str]:
    return [
        line
        for line in doc.section("Review before you continue") or []
        if _is_pointer(line)
    ]


def _check_retire_pointers(doc: Doc, f: Findings, ctx: ArchiveCheckContext) -> None:
    """Verify retire pointers in Review before you continue and its index."""
    review = doc.section("Review before you continue") or []
    reach = list(review)
    held = _index_pointer(doc)
    if held is not None:
        want = index_rel(doc.frontmatter.get("chain_root", ""))
        if held != want:
            f.fail(
                f"Review before you continue: the retired-entries index is {want} (got {held!r})",
                CheckKind.POINTER,
            )
        elif (
            text := ctx.index if ctx.index is not None else _read_index(doc)[1]
        ) is None:
            f.fail(
                f"Review before you continue: the retired-entries index {held} is not on disk",
                CheckKind.POINTER,
            )
        else:
            reach += _index_lines(text)
    name = ctx.rel.rsplit("/", 1)[-1]
    for heading in POINTED_HEADINGS:
        listed = retired_listings(ctx.archived or "", heading)
        if listed and not any(name in line and heading in line for line in reach):
            f.fail(
                f"Review before you continue: {ctx.rel} retires entries under '## {heading}'; add a line naming {name} and '{heading}'",
                CheckKind.POINTER,
            )
    if ctx.pred is None or ctx.pred.shape not in HOP_FILE_SHAPES:
        return
    carried = _retire_pointers(ctx.pred)
    indexed = held is not None or _index_pointer(ctx.pred) is not None
    if indexed:
        copy = section_of(ctx.archived or "", "Review before you continue") or []
        carried = list(dict.fromkeys([*carried, *filter(_is_pointer, copy)]))
    for line in carried:
        if line not in reach:
            ctx.report(
                f"Review before you continue: the predecessor's retire pointer is missing; carry it verbatim: {line[:60]!r}"
            )


def _check_hop_path(f: Findings, pred: Doc, start: int) -> None:
    for cursor, path in _chain_hop_paths(pred, start):
        if not path.is_file():
            missing = path.relative_to(cursor.path.parent).as_posix()
            f.fail(
                f"archive: file {missing} of predecessor {cursor.basename!r} is missing; remedy: write or restore {missing}, or record it as lost",
                CheckKind.POINTER,
            )


def _check_prior_rows_against_pred(
    rows: list[str], previous: str, ctx: ArchiveCheckContext
) -> None:
    if ctx.pred is None:
        raise ValueError("predecessor required for prior rows check")
    pred_rows = _parse_prior_rows(ctx.pred.section("Prior sessions"))
    if rows[:-1] != pred_rows[max(0, len(pred_rows) - (PRIOR_ROWS_KEPT - 1)) :]:
        ctx.report(
            f"Prior sessions: the predecessor's last {PRIOR_ROWS_KEPT - 1} rows come first, verbatim, then one row for the predecessor"
        )
    cells = _cells(rows[-1])
    if len(cells) == 5 and (
        cells[1].lower() != ctx.pred.frontmatter.get("session_id", "").lower()
        or cells[4] != previous
    ):
        ctx.report(
            f"Prior sessions: the last row must describe the predecessor ({ctx.pred.frontmatter.get('session_id')} · {previous})"
        )
    if ctx.archived is None:
        return
    for row in pred_rows:
        if row not in rows and row not in ctx.archived:
            ctx.report(
                f"Prior sessions: predecessor row {row[:60]!r} is in neither this file nor {ctx.rel}"
            )


def _check_prior_rows_3(
    doc: Doc, f: Findings, previous: str | None, ctx: ArchiveCheckContext
) -> None:
    body = doc.section("Prior sessions")
    if body is None:
        return
    rows = _parse_prior_rows(body)
    if previous is None:
        if "\n".join(_trim_blank(body)).strip() != FIRST_HOP_PRIOR:
            f.fail(f"Prior sessions: a first hop reads exactly {FIRST_HOP_PRIOR!r}")
        return
    bad = [row for row in rows if len(_cells(row)) != 5]
    if bad:
        f.fail(
            f"Prior sessions: every row carries 5 cells (date · session id · transcript · did/left · file): {bad[0][:60]!r}"
        )
    if not 1 <= len(rows) <= PRIOR_ROWS_KEPT:
        f.fail(
            f"Prior sessions: 1 to {PRIOR_ROWS_KEPT} rows after hop 1, the last describing the predecessor (found {len(rows)})"
        )
    if ctx.pred is not None and rows:
        _check_prior_rows_against_pred(rows, previous, ctx)
