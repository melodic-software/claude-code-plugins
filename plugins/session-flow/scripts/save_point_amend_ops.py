from __future__ import annotations

import argparse
import json
import re
from collections import Counter
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

from handoff_chain import HOP_FILE_SHAPES, MovePointer
from save_point_chain import _american, _next_span, _sibling, _successor
from save_point_doc import (
    SIZE_KINDS,
    Doc,
    Findings,
    _content_doc,
    _die,
    _fm_int,
    _line_parts,
    _parse_now,
    _posix,
    _section_end,
    _trim_blank,
    _universal,
    _value_lines,
    parse_doc,
)
from save_point_entries import _entry_units, _family, _id_entries
from save_point_retire import _moved_here, _resolved, _retire_shape_ok
from save_point_schema import (
    AMEND_KEYS,
    AMEND_NEW_SLOTS,
    FILL_MARK,
    FLOOR_KEYS,
    ID_SPECS,
    NEXT_CLOSED,
    RETIRE_REF_RE,
    RETIRE_SHAPE,
    S3,
    SAVE_POINT_SCRIPT,
    VERBATIM_SECTIONS,
)
from save_point_standing import _standing_doc

_SNIPPET_RE = re.compile(r"'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\"")
_DIGITS_RE = re.compile(rf"(\[[{''.join(s.prefix for s in ID_SPECS)}]\d+\])|\d+")


@dataclass(frozen=True)
class AmendTarget:
    path: Path
    before: bytes
    text: str
    doc: Doc
    now: datetime


@dataclass(frozen=True)
class AmendSpec:
    sections: dict[str, str]
    append: dict[str, list[str]]
    retire: list[dict[str, str]]
    next_lines: list[str] | None
    floors: dict[str, int]


@dataclass
class AmendBuffers:
    hot: list[str]
    hop: list[str]
    term: str
    hop_term: str
    rel: str
    replaced: list[tuple[str, list[str]]]


def _fail_key(message: str) -> str:
    return _DIGITS_RE.sub(lambda m: m.group(1) or "", _SNIPPET_RE.sub("", message))


def _fail_keys(findings: Findings) -> Counter[str]:
    return Counter(
        _fail_key(x.text) for x in findings.fails if x.kind not in SIZE_KINDS
    )


def _not_tip(path: Path, successor: Path, payload: str) -> int:
    return _die(
        1,
        f"{path.name} is not the chain tip: {_posix(successor)} names it in previous_handoff; nothing written. Amend the tip instead: python3 {_posix(SAVE_POINT_SCRIPT)} amend {_posix(successor)} --json {payload}",
    )


def _amend_payload_strings(raw: dict) -> list[str]:
    sections = raw.get("sections", {})
    append = raw.get("append", {})
    return [
        *sections.values(),
        *(s for v in append.values() for s in v),
        *(raw[key] for key in AMEND_NEW_SLOTS if key in raw),
        *(raw.get("next") or []),
        *(item["reason"] for item in raw.get("retire") or []),
    ]


def _utf8_error(value: str) -> str | None:
    try:
        value.encode("utf-8")
    except UnicodeEncodeError as exc:
        return f"a value is not encodable as UTF-8 ({exc})"
    return None


def _check_amend_utf8(raw: dict) -> str | None:
    for value in _amend_payload_strings(raw):
        if err := _utf8_error(value):
            return err
    return None


def _amend_payload(raw: dict) -> str | None:
    unknown = sorted(
        key for key in raw if key not in AMEND_KEYS and key not in AMEND_NEW_SLOTS
    )
    if unknown:
        return f"key {unknown[0]!r} is not one of {', '.join((*AMEND_KEYS, *AMEND_NEW_SLOTS))}"
    for key in AMEND_NEW_SLOTS:
        if key in raw and not (isinstance(raw[key], str) and raw[key].strip()):
            return (
                f"{key!r} takes the new lines as one non-empty string, as `fill` does"
            )
    sections, append = raw.get("sections", {}), raw.get("append", {})
    if not isinstance(sections, dict) or not all(
        isinstance(v, str) for v in sections.values()
    ):
        return "'sections' takes an object of section title to new body text"
    if not isinstance(append, dict) or not all(
        isinstance(v, list) and v and all(isinstance(s, str) for s in v)
        for v in append.values()
    ):
        return "'append' takes an object of section title to a non-empty list of lines"
    if "retire" in raw and not _retire_shape_ok(raw["retire"]):
        return f"'retire' {RETIRE_SHAPE}"
    nxt = raw.get("next")
    if "next" in raw and (
        not isinstance(nxt, list) or not nxt or not all(isinstance(s, str) for s in nxt)
    ):
        return "'next' takes a non-empty list of headline lines"
    floors = raw.get("floors", {})
    if not isinstance(floors, dict) or not all(
        type(v) is int and v >= 1 for v in floors.values()
    ):
        return "'floors' takes an object of floor key to an integer from 1 up"
    return _check_amend_utf8(raw)


def _load_amend_target(args: argparse.Namespace) -> AmendTarget | int:
    path = Path(args.file)
    if not path.is_file():
        return _die(2, f"not a file: {path}")
    try:
        before = path.read_bytes()
        text = before.decode("utf-8")
        doc = parse_doc(path)
    except (OSError, UnicodeDecodeError) as exc:
        return _die(2, f"cannot read {path}: {exc}")
    if not doc.has_frontmatter or doc.frontmatter.get("type") != "handoff":
        return _die(2, f"not a handoff file (no 'type: handoff' frontmatter): {path}")
    if doc.shape not in HOP_FILE_SHAPES:
        return _die(
            2,
            f"amend rewrites shape-3 and shape-4 handoff files only (handoff_shape {doc.frontmatter.get('handoff_shape')!r}): {path}",
        )
    if any(FILL_MARK in line for line in doc.lines):
        return _die(
            1,
            f"unfinished skeleton (a {FILL_MARK} slot remains); run `fill`, never `amend`, on it: {_posix(path)}",
        )
    now = _parse_now(args.now)
    if now is None:
        return _die(2, f"--now must be ISO-8601 UTC (got {args.now!r})")
    successor = _successor(path)
    if successor is not None:
        return _not_tip(path, successor, args.json)
    return AmendTarget(path=path, before=before, text=text, doc=doc, now=now)


def _americanize_amend(spec: AmendSpec, path: Path) -> None:
    targets = [
        *(
            (spec.sections, t, f"section {t!r}")
            for t in spec.sections
            if t not in VERBATIM_SECTIONS
        ),
        *(
            (lines, j, f"section {t!r}")
            for t, lines in spec.append.items()
            if t not in VERBATIM_SECTIONS
            for j in range(len(lines))
        ),
        *((spec.next_lines, j, "next") for j in range(len(spec.next_lines or []))),
        *((item, "reason", "retire reason") for item in spec.retire),
    ]
    fixed = _american([(box[key], where) for box, key, where in targets], path)
    for (box, key, _), value in zip(targets, fixed, strict=True):
        box[key] = value


def _validate_amend_targets(spec: AmendSpec, doc: Doc, path: Path) -> int | None:
    for title in spec.sections:
        if title in S3.carried:
            return _die(
                1,
                f"section {title!r} is carried (written by `new`); amend rewrites only the Resume prompt's Next: headlines, through 'next'",
            )
        if title not in doc.titles:
            return _die(1, f"section {title!r} is not in {_posix(path)}")
    for title in spec.append:
        if title not in doc.titles:
            return _die(1, f"section {title!r} is not in {_posix(path)}")
    for key, n in spec.floors.items():
        if key not in FLOOR_KEYS:
            return _die(
                1,
                f"frontmatter: amend changes only the id floors ({', '.join(FLOOR_KEYS)}), not {key!r}",
            )
        current = _fm_int(doc, key)
        if current is not None and n < current:
            return _die(1, f"frontmatter: {key} only rises ({current} now, {n} asked)")
    return None


def _parse_amend_append(raw: dict) -> dict[str, list[str]] | int:
    append: dict[str, list[str]] = raw.get("append", {})
    for title in append:
        if title not in S3.retired_entry_sections:
            return _die(
                1,
                f"'append' adds lines to {' or '.join(S3.retired_entry_sections)} only (got {title!r}); {', '.join(AMEND_NEW_SLOTS)} add lines to {', '.join(AMEND_NEW_SLOTS.values())}",
            )
    for key, title in AMEND_NEW_SLOTS.items():
        if key in raw:
            if title in append:
                return _die(
                    1, f"{key!r} and 'append' both add lines to {title!r}; use one"
                )
            append[title] = [raw[key]]
    return append


def _load_amend_spec(json_arg: str, doc: Doc, path: Path) -> AmendSpec | int:
    json_path = Path(json_arg)
    try:
        raw = json.loads(json_path.read_bytes().decode("utf-8"))
    except (OSError, UnicodeDecodeError) as exc:
        return _die(2, f"cannot read amend file {json_path}: {exc}")
    except ValueError as exc:
        return _die(2, f"amend file is not valid JSON ({exc}): {_posix(json_path)}")
    if not isinstance(raw, dict):
        return _die(2, f"amend file must hold a JSON object: {_posix(json_path)}")
    if malformed := _amend_payload(raw):
        return _die(2, f"{malformed}: {_posix(json_path)}")
    append = _parse_amend_append(raw)
    if isinstance(append, int):
        return append
    spec = AmendSpec(
        sections=raw.get("sections", {}),
        append=append,
        retire=raw.get("retire") or [],
        next_lines=raw.get("next"),
        floors=raw.get("floors", {}),
    )
    if not (
        spec.sections or spec.append or spec.retire or spec.next_lines or spec.floors
    ):
        return _die(1, f"nothing to amend in {_posix(json_path)}; no file written")
    values = [
        *spec.sections.values(),
        *(s for v in spec.append.values() for s in v),
        *(spec.next_lines or []),
    ]
    if any(FILL_MARK in value for value in values):
        return _die(1, f"a value carries the literal {FILL_MARK!r}; rewrite it without")
    _americanize_amend(spec, path)
    if (code := _validate_amend_targets(spec, doc, path)) is not None:
        return code
    return spec


def _apply_section_rewrites(buf: AmendBuffers, sections: dict[str, str]) -> int | None:
    moved_to = _moved_here(_content_doc(buf.hot), buf.rel)
    for title, value in sections.items():
        target, heading, eol = buf.hot, title, buf.term
        if title in moved_to:
            target, heading, eol = buf.hop, moved_to[title], buf.hop_term
        current = _content_doc(target)
        start = current.section_start(heading)
        if start < 0:
            return _die(
                1,
                f"section {title!r} moved to {buf.rel}#{heading}, which that file does not hold; nothing written",
            )
        end = next(e for name, _, e in current.sections if name == heading)
        filled = [i for i in range(start + 1, end) if current.lines[i].strip()] or [
            start
        ]
        old = current.lines[filled[0] : filled[-1] + 1] if filled != [start] else []
        new = _trim_blank(_value_lines(value))
        if not new:
            return _die(1, f"section {title!r}: an empty body is never written")
        if new == old:
            return _die(
                1, f"section {title!r} already holds that text; nothing written"
            )
        if (
            target is buf.hop
            and end == len(buf.hop)
            and not _line_parts(buf.hop[-1])[1]
        ):
            buf.hop[-1] += buf.hop_term
        if old:
            target[filled[0] : filled[-1] + 1] = [line + eol for line in new]
            buf.replaced.append((title, old))
        else:
            target[start + 1 : end] = [eol, *(line + eol for line in new), eol]
    return None


def _apply_section_appends(
    buf: AmendBuffers, append: dict[str, list[str]]
) -> int | None:
    for title, items in append.items():
        lines = [line for item in items for line in _value_lines(item)]
        current = _content_doc(buf.hot)
        held = [line for line in current.section(title) or [] if line.strip()]
        pointer = MovePointer.parse(held[0]) if len(held) == 1 else None
        if pointer is not None and pointer.moves(title):
            end = _section_end(_content_doc(buf.hop), pointer.heading)
            if pointer.file != buf.rel or end < 0:
                return _die(
                    1,
                    f"section {title!r} moved to {pointer.file}#{pointer.heading}, which this hop's file {buf.rel} does not hold; nothing written",
                )
            if end == len(buf.hop) and buf.hop and not _line_parts(buf.hop[-1])[1]:
                buf.hop[-1] += buf.hop_term
            buf.hop[end:end] = [line + buf.hop_term for line in lines]
            continue
        end = _section_end(current, title)
        lead = [buf.term] if title == "Original goal" else []
        buf.hot[end:end] = [*lead, *(line + buf.term for line in lines)]
    return None


def _apply_next_and_floors(
    buf: AmendBuffers, spec: AmendSpec, path: Path
) -> int | None:
    if spec.next_lines is not None:
        span = _next_span(_content_doc(buf.hot))
        if span is None:
            return _die(
                1,
                f"no 'Next:' line after 'Handoff origin:' in the resume region of {_posix(path)}",
            )
        a, b = span
        old = _content_doc(buf.hot).lines[a:b]
        new = [line for item in spec.next_lines for line in _value_lines(item)]
        new = [NEXT_CLOSED] if new == [NEXT_CLOSED] else ["Next:", *new]
        if new == old:
            return _die(1, "the Next: headlines already read that way; nothing written")
        buf.hot[a:b] = [line + buf.term for line in new]
        buf.replaced.append(("Resume prompt Next:", old))
    raised = dict(spec.floors)
    for item in spec.retire:
        m = RETIRE_REF_RE.match(item["ref"])
        if m and m["prefix"]:
            key = _family(m["prefix"]).floor_key
            raised[key] = max(raised.get(key, 0), int(m["n"]) + 1)
    current = _content_doc(buf.hot)
    for key, n in raised.items():
        have = _fm_int(current, key)
        if have is not None and n <= have:
            continue
        at = next(
            (
                i
                for i in range(1, current.body_start)
                if current.lines[i].startswith(f"{key}:")
            ),
            None,
        )
        if at is None:
            buf.hot.insert(current.body_start - 1, f"{key}: {n}{buf.term}")
        else:
            buf.hot[at] = f"{key}: {n}{_line_parts(buf.hot[at])[1]}"
        current = _content_doc(buf.hot)
    return None


def _check_no_unretired_drops(
    buf: AmendBuffers,
    sections: dict[str, str],
    doc: Doc,
    retired_doc: Doc,
    hop_text: str,
) -> int | None:
    fm = doc.frontmatter
    pred = (
        _sibling(doc.path.parent, fm["previous_handoff"])
        if fm.get("previous_handoff")
        else None
    )
    if pred is not None:
        pred = _standing_doc(pred, _universal(hop_text)) or pred
    amended = _resolved(buf.hot, buf.hop, buf.rel)
    for title in sections:
        if title in S3.retired_entry_sections:
            kept = set(_entry_units(amended, title)[0])
            prior = set(_entry_units(pred, title)[0]) if pred else set()
            for unit in _entry_units(retired_doc, title)[0]:
                if unit not in kept and unit not in prior:
                    return _die(
                        1,
                        f"section {title!r}: the rewrite removes an entry added this hop; retire it in the same call: {unit[0][:60]!r}",
                    )
        for id_spec in ID_SPECS:
            if title not in id_spec.sections:
                continue
            kept_ids = {n for n, _, _ in _id_entries(amended, id_spec) if n is not None}
            prior_ids = (
                {n for n, _, _ in _id_entries(pred, id_spec) if n is not None}
                if pred
                else set()
            )
            for n, _, where in _id_entries(retired_doc, id_spec):
                if where == title and n is not None and n not in kept_ids | prior_ids:
                    return _die(
                        1,
                        f"section {title!r}: the rewrite removes [{id_spec.prefix}{n}], added this hop; retire it in the same call",
                    )
    return None
