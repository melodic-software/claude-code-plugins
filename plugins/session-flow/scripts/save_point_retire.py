from __future__ import annotations

import re
from dataclasses import replace
from pathlib import Path

import handoff_fit
from handoff_chain import (
    RETIRED_PREFIX,
    SHAPES,
    MovePointer,
    fitted,
    id_of,
    moved_heading,
)
from save_point_doc import (
    Doc,
    _content_doc,
    _doc_from_lines,
    _fm_int,
    _line_parts,
    _section_end,
    parse_entries,
)
from save_point_entries import _amendment_spans, _family
from save_point_schema import (
    AMENDED_HEADING,
    CORE_NEVER_MOVES,
    FRONTMATTER_KEYS_3,
    HOT_FILE_MAX_BYTES,
    READ_CAP_BYTES,
    RETIRE_HEADINGS,
    RETIRE_REF_RE,
    RETIRE_SHAPES,
    S3,
    TRAIL_TAG_RE,
)


def _section_bytes(doc: Doc, titles: tuple[str, ...]) -> int:
    return sum(
        len(line.encode("utf-8")) + 1
        for name, start, end in doc.sections
        if name in titles
        for line in doc.lines[start:end]
    )


def _cap_state(doc: Doc) -> tuple[int, int]:
    size = len(doc.path.read_bytes()) if doc.size is None else doc.size
    return size, _section_bytes(doc, SHAPES.get(doc.shape, S3).binding)


def _size_parts(doc: Doc) -> tuple[int, int, int, int]:
    size, core = _cap_state(doc)
    fence = sum(
        len(line.encode("utf-8")) + 1
        for line in doc.lines[: doc.body_start]
        if line.strip() == "---" or line.split(":", 1)[0] in FRONTMATTER_KEYS_3
    )
    carried = fence + _section_bytes(doc, S3.carried)
    return size, core, carried, size - core - carried


def _size_text(core: int, carried: int, written: int) -> str:
    return f"core {core} bytes, carried {carried} bytes (frontmatter, {', '.join(S3.carried)}), written non-core {written} bytes"


def _size_finding_4(doc: Doc, rel: str) -> tuple[str, str] | None:
    size, core, carried, written = _size_parts(doc)
    spec = SHAPES[doc.shape]
    cap = spec.cap_bytes or HOT_FILE_MAX_BYTES
    if core + carried > cap:
        name, held = max(
            ((title, _section_bytes(doc, (title,))) for title in spec.binding),
            key=lambda pair: pair[1],
        )
        over = core + carried - cap
        if over <= held:
            cut_hint = f"shrink {name} by at least {over} bytes"
        else:
            cut_hint = (
                f"shrink {name} ({held} bytes) and other binding sections by at least "
                f"{over} bytes total ({name} alone cannot clear the cap)"
            )
        return (
            "OVER-CAP",
            f"OVER-CAP: {name} holds {held} bytes, and the binding and carried sections alone are over the {cap}-byte handoff-file cap ({_size_text(core, carried, written)}); remedy: {cut_hint} (retire what no longer binds through the 'retire' list, and leave settled history in {rel} with a pointer from Review before you continue)",
        )
    if size > cap:
        return (
            "FAIL",
            f"size: {size} bytes is over the {cap}-byte handoff-file cap; move {', '.join(spec.movable)} content into {rel} with a pointer ({_size_text(core, carried, written)})",
        )
    return None


def _size_finding(doc: Doc, rel: str) -> tuple[str, str] | None:
    if fitted(doc.shape):
        return _size_finding_4(doc, rel)
    size, core, carried, written = _size_parts(doc)
    parts = _size_text(core, carried, written)
    if size > READ_CAP_BYTES:
        fix = (
            f"move written non-core content into {rel}"
            if core + carried <= READ_CAP_BYTES
            else "the core and carried sections alone are over it, so no edit the writer may make passes"
        )
        return (
            "FAIL",
            f"size: {size} bytes is over the {READ_CAP_BYTES}-byte Read page cap, so the resume prompt's default Read returns only the first page, with a PARTIAL view notice; {fix} ({parts})",
        )
    if size <= HOT_FILE_MAX_BYTES:
        return None
    if core > HOT_FILE_MAX_BYTES:
        return (
            "UNVALIDATED",
            f"the core sections alone are over the {HOT_FILE_MAX_BYTES}-byte handoff-file cap ({parts}); {CORE_NEVER_MOVES}, so this file stands unvalidated",
        )
    if core + carried > HOT_FILE_MAX_BYTES:
        return (
            "UNVALIDATED",
            f"the core plus carried content is over the {HOT_FILE_MAX_BYTES}-byte handoff-file cap ({parts}); the carried sections are written by `new` and {CORE_NEVER_MOVES}, so this file stands unvalidated; do not cut written sections for it",
        )
    return (
        "FAIL",
        f"size: {size} bytes is over the {HOT_FILE_MAX_BYTES}-byte handoff-file cap; move written non-core content into {rel} before validating ({parts}); {CORE_NEVER_MOVES}",
    )


def _locate_id_ref(doc: Doc, prefix: str, number: int) -> tuple[str, int, int] | None:
    spec = _family(prefix)
    for title in spec.sections:
        base = doc.section_start(title) + 1
        for entry in parse_entries(doc.section(title) or []):
            if not entry.exempt and id_of(spec.prefix, entry.text)[0] == number:
                at = base + entry.first_index
                return spec.retired_heading, at, at + len(entry.lines)
    return None


def _locate_tag_ref(
    doc: Doc, tag: str, tag_ord: str | None
) -> tuple[str, int, int] | str | None:
    title = "Direction changes"
    hits = [
        i
        for i, line in enumerate(doc.section(title) or [])
        if (t := TRAIL_TAG_RE.match(line)) and t.group(1) == tag
    ]
    if tag_ord:
        k = int(tag_ord)
        hits = hits[k - 1 : k] if k else []
    elif len(hits) > 1:
        return f"{len(hits)} lines carry [{tag}]; add '#<ordinal>'"
    if not hits:
        return None
    at = doc.section_start(title) + 1 + hits[0]
    return S3.retired_entry_sections[title], at, at + 1


def _locate_amendment_ref(doc: Doc, ordinal: int) -> tuple[str, int, int] | None:
    title = "Original goal"
    spans, _ = _amendment_spans(doc.section(title) or [])
    if not 1 <= ordinal <= len(spans):
        return None
    base = doc.section_start(title) + 1
    return (
        S3.retired_entry_sections[title],
        base + spans[ordinal - 1][0],
        base + spans[ordinal - 1][1],
    )


def _locate_ref(
    doc: Doc, m: re.Match[str], moved: dict[str, str] | None = None
) -> tuple[str, int, int] | str | None:
    if moved is not None:
        doc = _aliased(doc, moved)
    if m["prefix"]:
        return _locate_id_ref(doc, m["prefix"], int(m["n"]))
    if m["tag"]:
        return _locate_tag_ref(doc, m["tag"], m["tag_ord"])
    return _locate_amendment_ref(doc, int(m["ord"]))


def _aliased(doc: Doc, moved: dict[str, str]) -> Doc:
    names = {heading: title for title, heading in moved.items()}
    return replace(
        doc,
        sections=[
            (names[name], start, end)
            for name, start, end in doc.sections
            if name in names
        ],
    )


def _moved_here(hot: Doc, rel: str) -> dict[str, str]:
    found: dict[str, str] = {}
    for title, start, end in hot.sections:
        held = [line for line in hot.lines[start + 1 : end] if line.strip()]
        pointer = MovePointer.parse(held[0]) if len(held) == 1 else None
        if pointer is not None and pointer.moves(title) and pointer.file == rel:
            found[title] = pointer.heading
    return found


def _resolved(hot: list[str], hop: list[str], rel: str) -> Doc:
    doc = _content_doc(hot)
    moved = _moved_here(doc, rel)
    if not moved:
        return doc
    hop_doc = _content_doc(hop)
    lines = list(doc.lines)
    for title, start, end in sorted(doc.sections, key=lambda s: -s[1]):
        if title in moved:
            lines[start + 1 : end] = hop_doc.section(moved[title]) or []
    return _doc_from_lines(Path(), lines)


def _resolve_retire_target(
    hot_doc: Doc,
    hop_doc: Doc,
    moved: dict[str, str],
    m: re.Match[str],
) -> tuple[Doc, tuple[str, int, int] | str | None, bool]:
    found = _locate_ref(hot_doc, m)
    if found is not None:
        return hot_doc, found, False
    if moved:
        moved_hit = _locate_ref(hop_doc, m, moved)
        if isinstance(moved_hit, tuple):
            return hop_doc, moved_hit, True
        if isinstance(moved_hit, str):
            return hop_doc, moved_hit, False
    return hop_doc, _locate_ref(hop_doc, m), False


def _collect_retirements(
    hot_doc: Doc, hop_doc: Doc, refs: list[tuple[str, str]], rel: str
) -> (
    tuple[list[tuple[int, int]], list[tuple[int, int]], dict[str, list[list[str]]]]
    | str
):
    moved = _moved_here(hot_doc, rel)
    removals: list[tuple[int, int]] = []
    hop_removals: list[tuple[int, int]] = []
    listings: dict[str, list[list[str]]] = {}
    for ref, reason in refs:
        m = RETIRE_REF_RE.match(ref)
        if not m:
            return f"retire ref {ref!r} is not {RETIRE_SHAPES}; remedy: wrap ids in brackets (for example [R1], [Q1], [D1], [M1])"
        source, found, from_moved = _resolve_retire_target(hot_doc, hop_doc, moved, m)
        if isinstance(found, str):
            return f"retire ref {ref!r}: {found}"
        if found is None:
            return f"retire ref {ref!r} names nothing in this file or {rel}"
        heading, a, b = found
        entry = source.lines[a:b]
        if any(listed[:-1] == entry for listed in listings.get(heading, [])):
            return f"retire ref {ref!r} repeats an earlier ref"
        if source is hot_doc:
            removals.append((a, b))
        elif from_moved:
            hop_removals.append((a, b))
        listings.setdefault(heading, []).append([*entry, f"{RETIRED_PREFIX} {reason}"])
    return removals, hop_removals, listings


def _apply_hot_retirements(
    hot: list[str],
    removals: list[tuple[int, int]],
    headings: list[str],
    rel: str,
) -> list[str] | str:
    out = list(hot)
    for a, b in sorted(removals, reverse=True):
        del out[a:b]
        if 0 < a < len(out) and not out[a - 1].strip() and not out[a].strip():
            del out[a]
    term = (_line_parts(out[0])[1] if out else "") or "\n"
    review = "Review before you continue"
    name = rel.rsplit("/", 1)[-1]
    for heading in headings:
        doc = _content_doc(out)
        if any(name in line and heading in line for line in doc.section(review) or []):
            continue
        end = _section_end(doc, review)
        if end < 0:
            return f"no '## {review}' section to point at {rel}"
        out.insert(end, f"- Retired entries: {rel} § {heading}{term}")
    return out


def _apply_hop_retirements(
    hop: list[str],
    hop_removals: list[tuple[int, int]],
    listings: dict[str, list[list[str]]],
) -> list[str]:
    new_hop = list(hop)
    for a, b in sorted(hop_removals, reverse=True):
        del new_hop[a:b]
    term = (_line_parts(new_hop[0])[1] if new_hop else "") or "\n"
    if new_hop and not _line_parts(new_hop[-1])[1]:
        new_hop[-1] += term
    for heading, entries in listings.items():
        block: list[str] = []
        for entry in entries:
            block += [term, *(line + term for line in entry)]
        end = _section_end(_content_doc(new_hop), heading)
        if end < 0:
            new_hop += [term, f"## {heading}{term}", *block]
        else:
            new_hop[end:end] = block
    return new_hop


def _apply_retire(
    hot: list[str], hop: list[str], refs: list[tuple[str, str]], rel: str
) -> tuple[list[str], list[str]] | str:
    collected = _collect_retirements(_content_doc(hot), _content_doc(hop), refs, rel)
    if isinstance(collected, str):
        return collected
    removals, hop_removals, listings = collected
    out = _apply_hot_retirements(hot, removals, list(listings), rel)
    if isinstance(out, str):
        return out
    new_hop = _apply_hop_retirements(hop, hop_removals, listings)
    return out, new_hop


def _retire_shape_ok(retire: object) -> bool:
    return isinstance(retire, list) and all(
        isinstance(item, dict)
        and isinstance(item.get("ref"), str)
        and isinstance(item.get("reason"), str)
        and item["reason"].strip()
        and not any(c in item["reason"] for c in "\r\n")
        for item in retire
    )


def _held_heading(doc: Doc) -> str | None:
    hop = _fm_int(doc, "hop")
    moved = (
        {moved_heading(name, hop) for name in handoff_fit.MOVE_ORDER} if hop else set()
    )
    for title, start, end in doc.sections:
        if (
            title.startswith(AMENDED_HEADING)
            or title in RETIRE_HEADINGS
            or title in moved
        ) and any(line.strip() for line in doc.lines[start + 1 : end]):
            return title
    return None
