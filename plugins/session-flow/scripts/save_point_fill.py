from __future__ import annotations

import argparse
import contextlib
import json
import sys
from dataclasses import dataclass
from pathlib import Path

import handoff_fit
from handoff_chain import (
    HOP_FILE_SHAPES,
    SHAPES,
    WRITABLE_SHAPES,
    fitted,
    hop_file_path,
    standing_rel,
    standing_rels,
)
from save_point_chain import _american, _forked, _write_atomic
from save_point_doc import (
    Doc,
    _die,
    _doc_from_lines,
    _fm_int,
    _line_parts,
    _posix,
    _text_lines,
    _UnparsableShape,
    parse_doc,
)
from save_point_emit import cmd_emit
from save_point_retire import _apply_retire, _retire_shape_ok
from save_point_schema import (
    FILL_MARK,
    FILL_SLOT_RE,
    HOT_FILE_MAX_BYTES,
    NEXT_CLOSED,
    READ_CAP_BYTES,
    RETIRE_SHAPE,
    VERBATIM_SLOTS,
)
from save_point_standing import (
    _index_split,
    _page_standing,
    _split_standing,
    _standing_header,
)
from save_point_validate import _print_verdict, validate_doc


@dataclass(frozen=True)
class FillTarget:
    path: Path
    text: str
    doc: Doc
    shape: int


def _load_fill_target(raw_path: str) -> FillTarget | int:
    path = Path(raw_path)
    if not path.is_file():
        return _die(2, f"not a file: {path}")
    try:
        text = path.read_bytes().decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _die(2, f"cannot read {path}: {exc}")
    doc = _doc_from_lines(path, _text_lines(text))
    if not doc.has_frontmatter or doc.frontmatter.get("type") != "handoff":
        return _die(2, f"not a handoff file (no 'type: handoff' frontmatter): {path}")
    shape = doc.shape
    unsupported = f"fill only writes shape-2, shape-3 and shape-4 skeletons: {path}"
    if isinstance(shape, _UnparsableShape):
        return _die(
            2,
            f"handoff_shape {doc.frontmatter.get('handoff_shape')!r} is not an integer; {unsupported}",
        )
    if shape is None or shape == 1:
        return _die(
            2,
            f"shape 1 handoff ({'no handoff_shape key' if shape is None else 'handoff_shape 1'}), never rewritten; {unsupported}",
        )
    if shape < 1:
        return _die(
            2,
            f"handoff_shape {shape} is not a shape: shapes are integers from 1 up; {unsupported}",
        )
    if shape not in WRITABLE_SHAPES:
        return _die(
            3,
            f"handoff_shape {shape} is not a shape fill writes ({', '.join(map(str, WRITABLE_SHAPES))}): read it, do not rewrite it: {path}",
        )
    return FillTarget(path=path, text=text, doc=doc, shape=shape)


def _validate_slot_strings(
    values: dict[str, object], slots_path: Path
) -> dict[str, str] | int:
    clean: dict[str, str] = {}
    for key, value in values.items():
        if not isinstance(value, str):
            return _die(
                2,
                f"slots value for {key!r} must be a string, not a {type(value).__name__}",
            )
        try:
            value.encode("utf-8")
        except UnicodeEncodeError as exc:
            return _die(
                2,
                f"slots value for {key!r} is not encodable as UTF-8 ({exc}); rewrite it in {_posix(slots_path)}",
            )
        clean[key] = value
    for key, value in clean.items():
        if FILL_MARK in value:
            return _die(
                1,
                f"slots value for {key!r} carries the literal {FILL_MARK!r}; rewrite the value without it",
            )
    return clean


def _load_fill_slots(
    raw_slots: str, target: FillTarget
) -> tuple[dict[str, str], list[dict[str, str]] | None] | int:
    slots_path = Path(raw_slots)
    try:
        raw = slots_path.read_bytes().decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _die(2, f"cannot read slots file {slots_path}: {exc}")
    try:
        values = json.loads(raw)
    except ValueError as exc:
        return _die(2, f"slots file is not valid JSON ({exc}): {_posix(slots_path)}")
    if not isinstance(values, dict):
        return _die(
            2,
            f"slots file must hold a JSON object keyed by slot name, not a {type(values).__name__}: {_posix(slots_path)}",
        )
    retire = values.pop("retire", None)
    if retire is not None:
        if target.shape not in HOP_FILE_SHAPES:
            return _die(
                2,
                f"slots key 'retire' applies to shape-3 and shape-4 files only: {target.path}",
            )
        if not _retire_shape_ok(retire):
            return _die(2, f"slots key 'retire' {RETIRE_SHAPE}")
    checked = _validate_slot_strings(values, slots_path)
    if isinstance(checked, int):
        return checked
    return checked, retire


def _scan_slots(lines: list[str], path: Path) -> tuple[dict[str, int], set[str]] | int:
    slot_line: dict[str, int] = {}
    optional: set[str] = set()
    for index, line in enumerate(lines):
        content, _ = _line_parts(line)
        for match in FILL_SLOT_RE.finditer(content):
            name = match.group(1)
            if name in slot_line:
                return _die(
                    1,
                    f"slot {name!r} occurs twice in {_posix(path)}; one value cannot resolve a duplicated name, so fix the file first",
                )
            slot_line[name] = index
            if match.group(2).startswith("optional:"):
                optional.add(name)
    if not slot_line:
        return _die(
            1,
            f"no {FILL_MARK} slot in {_posix(path)}; a filled file is validated, never filled again; fold a later change in with `save_point.py amend {_posix(path)} --json <path>`",
        )
    return slot_line, optional


def _check_slot_presence(
    lines: list[str],
    slot_line: dict[str, int],
    optional: set[str],
    values: dict[str, str],
    paths: tuple[Path, Path],
) -> int | tuple[int]:
    path, slots_path = paths
    unknown = sorted(key for key in values if key not in slot_line)
    if unknown:
        return _die(
            1,
            f"key {unknown[0]!r} names no slot in {_posix(path)}; take the slot names from the skeleton `new` wrote, never from a remembered template",
        )
    if "open-questions" in slot_line and not values.get("open-questions", "").strip():
        values["open-questions"] = "None."
    absent = sorted(
        name for name in slot_line if name not in values and name not in optional
    )
    if absent:
        return _die(
            1,
            f"required slot {absent[0]!r} is absent from {_posix(slots_path)}; key it with its value and re-run",
        )
    closing = -1
    if values.get("next") == NEXT_CLOSED:
        index = slot_line["next"]
        above = _line_parts(lines[index - 1])[0] if index else ""
        if not index or above != "Next:":
            return _die(
                1,
                f"a {NEXT_CLOSED!r} value rewrites the line above the `next` slot, which must be exactly 'Next:' (got {above!r}); fix the file or pass headline lines instead",
            )
        closing = index
    return (closing,)


def _americanize_fill(
    values: dict[str, str], retire: list[dict[str, str]] | None, path: Path
) -> None:
    keys = [key for key in values if key not in VERBATIM_SLOTS]
    fixed = _american(
        [(values[key], f"slot {key!r}") for key in keys]
        + [(item["reason"], "retire reason") for item in retire or []],
        path,
    )
    values.update(zip(keys, fixed[: len(keys)], strict=True))
    for item, value in zip(retire or [], fixed[len(keys) :], strict=True):
        item["reason"] = value


def _check_budget_marker(
    values: dict[str, str], shape: int, marker: Path
) -> int | None:
    overruns = handoff_fit.slot_overruns(values) if shape in HOP_FILE_SHAPES else []
    refused = handoff_fit.refused_slots(marker)
    fresh = [item for item in overruns if item[0] not in refused]
    if not fresh:
        return None
    recorded = sorted(refused | {name for name, _, _ in fresh})
    try:
        marker.write_text(json.dumps(recorded) + "\n", encoding="utf-8")
    except OSError as exc:
        return _die(2, f"cannot record the attempt in {marker} ({exc})")
    return _die(1, handoff_fit.refusal_text(fresh, marker))


def _substitute_slots(
    lines: list[str],
    values: dict[str, str],
    optional: set[str],
    closing: int,
) -> list[str]:
    """Replace all slot markers in `lines`, splitting values on `\\n` only."""
    out: list[str] = []
    for index, line in enumerate(lines):
        content, terminator = _line_parts(line)
        if index == closing:
            continue
        if closing > 0 and index == closing - 1:
            out.append(NEXT_CLOSED + terminator)
            continue
        matches = list(FILL_SLOT_RE.finditer(content))
        if not matches:
            out.append(line)
            continue
        if all(m.group(1) in optional and m.group(1) not in values for m in matches):
            continue
        rebuilt = ""
        cursor = 0
        for match in matches:
            rebuilt += content[cursor : match.start()]
            rebuilt += values.get(match.group(1), "").replace("\r\n", "\n")
            cursor = match.end()
        rebuilt += content[cursor:]
        parts = rebuilt.split("\n")
        inner = terminator or "\n"
        for position, part in enumerate(parts):
            out.append(part + (inner if position < len(parts) - 1 else terminator))
    return out


def _prepare_standing_writes(
    out: list[str],
    target: FillTarget,
    standing_key: str,
    term: str,
    writes: list[tuple[Path, str, bytes | None]],
) -> tuple[list[str], str] | int:
    out, standing = _split_standing(
        out, standing_key, term, _standing_header(target.doc)
    )
    standing_path = target.path.parent / standing_key
    try:
        prior: bytes | None = standing_path.read_bytes()
    except FileNotFoundError:
        prior = None
        try:
            standing_path.parent.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            return _die(
                1,
                f"cannot create the standing-rules folder {standing_path.parent} ({exc}); nothing written",
            )
    except OSError as exc:
        return _die(
            1,
            f"cannot read the standing-rules file {standing_key} ({exc}); nothing written",
        )
    writes.append((standing_path, standing, prior))
    indexed = _index_split(out, target.path.parent, target.doc, term)
    if isinstance(indexed, int):
        return indexed
    out, index_path, index_text, index_prior = indexed
    if index_text is not None and index_text.encode() != index_prior:
        writes.append((index_path, index_text, index_prior))
    return out, standing


def _prepare_hop_and_fit(
    out: list[str],
    target: FillTarget,
    retire: list[dict[str, str]] | None,
    term: str,
    standing_key: str | None,
) -> tuple[list[str], list[tuple[Path, str, bytes | None]]] | int:
    writes: list[tuple[Path, str, bytes | None]] = []
    if not (retire or fitted(target.shape)):
        return out, writes
    doc = target.doc
    hop_number = _fm_int(doc, "hop") or 0
    own = hop_file_path(
        target.path.parent,
        doc.frontmatter.get("chain_root", ""),
        hop_number,
        doc.frontmatter.get("session_id", ""),
    )
    rel = own.relative_to(target.path.parent).as_posix()
    try:
        before = own.read_bytes()
        hop_text = before.decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _die(
            1,
            f"{'retire: ' if retire else ''}cannot read this hop's file {rel} ({exc}); nothing written",
        )
    hop_lines = hop_text.splitlines(keepends=True)
    if retire:
        refs = [(item["ref"], item["reason"].strip()) for item in retire]
        moved = _apply_retire(out, hop_lines, refs, rel)
        if isinstance(moved, str):
            return _die(1, f"{moved}; nothing written")
        out, hop_lines = moved
    if fitted(target.shape):
        standing = ""
        if standing_key:
            prepared = _prepare_standing_writes(out, target, standing_key, term, writes)
            if isinstance(prepared, int):
                return prepared
            out, standing = prepared
        out, hop_lines, _ = handoff_fit.fit(
            out,
            hop_lines,
            handoff_fit.FitOptions(
                movable=SHAPES[target.shape].movable,
                cap=SHAPES[target.shape].cap_bytes or HOT_FILE_MAX_BYTES,
                rel=rel,
                hop_number=hop_number,
                term=term,
            ),
        )
        out = handoff_fit.paged(out, READ_CAP_BYTES)
        if standing_key:
            out = _page_standing(out, len(standing.encode("utf-8")))
    writes.append((own, "".join(hop_lines), before))
    return out, writes


def _commit_fill_writes(writes: list[tuple[Path, str, bytes | None]]) -> int | None:
    done: list[tuple[Path, bytes | None]] = []
    for target, payload, before in writes:
        exc = _write_atomic(target, payload.encode("utf-8"))
        if exc is not None:
            for written, original in done:
                if original is None:
                    written.unlink(missing_ok=True)
                else:
                    _write_atomic(written, original)
            return _die(2, f"cannot write {target} ({exc}); nothing written")
        done.append((target, before))
    return None


def _resolve_fill_standing_key(target: FillTarget) -> str | None | int:
    standing_key = (
        target.doc.frontmatter.get("standing_rules") if fitted(target.shape) else None
    )
    if not standing_key:
        return None
    root = target.doc.frontmatter.get("chain_root", "")
    if standing_key not in standing_rels(root):
        return _die(
            1,
            f"standing_rules {standing_key!r} is not this chain's standing-rules file ({standing_rel(root)}); nothing written",
        )
    if (code := _forked(target.path, target.doc)) is not None:
        return code
    return standing_key


def _finish_fill(target: FillTarget, marker: Path) -> int:
    with contextlib.suppress(OSError):
        marker.unlink(missing_ok=True)
    if not fitted(target.shape):
        return 0
    written = parse_doc(target.path)
    findings, code = validate_doc(written, None, False)
    _print_verdict(written, findings, code)
    sys.stdout.flush()
    cmd_emit(argparse.Namespace(file=str(target.path), format="rails", notice=False))
    return 0


def cmd_fill(args: argparse.Namespace) -> int:
    """Replace every slot in one pass and one atomic write."""
    target = _load_fill_target(args.file)
    if isinstance(target, int):
        return target
    loaded = _load_fill_slots(args.slots, target)
    if isinstance(loaded, int):
        return loaded
    values, retire = loaded
    lines = target.text.splitlines(keepends=True)
    scanned = _scan_slots(lines, target.path)
    if isinstance(scanned, int):
        return scanned
    slot_line, optional = scanned
    checked = _check_slot_presence(
        lines, slot_line, optional, values, (target.path, Path(args.slots))
    )
    if isinstance(checked, int):
        return checked
    (closing,) = checked
    _americanize_fill(values, retire, target.path)
    marker = handoff_fit.over_budget_marker(target.path)
    if (code := _check_budget_marker(values, target.shape, marker)) is not None:
        return code
    out = _substitute_slots(lines, values, optional, closing)
    standing_key = _resolve_fill_standing_key(target)
    if isinstance(standing_key, int):
        return standing_key
    term = (_line_parts(lines[0])[1] if lines else "") or "\n"
    prepared = _prepare_hop_and_fit(out, target, retire, term, standing_key)
    if isinstance(prepared, int):
        return prepared
    out, writes = prepared
    writes.append((target.path, "".join(out), target.text.encode("utf-8")))
    if (code := _commit_fill_writes(writes)) is not None:
        return code
    return _finish_fill(target, marker)
