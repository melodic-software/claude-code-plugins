from __future__ import annotations

import argparse
import os
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

from handoff_chain import fitted, hop_file_path, standing_rels
from save_point_amend_ops import (
    AmendBuffers,
    AmendSpec,
    AmendTarget,
    _apply_next_and_floors,
    _apply_section_appends,
    _apply_section_rewrites,
    _check_no_unretired_drops,
    _fail_key,
    _fail_keys,
    _load_amend_spec,
    _load_amend_target,
    _not_tip,
)
from save_point_chain import _forked, _successor, _unstage, _write_atomic
from save_point_doc import (
    Doc,
    _die,
    _doc_from_lines,
    _fm_int,
    _line_parts,
    _posix,
    _text_lines,
    _universal,
)
from save_point_emit import cmd_emit
from save_point_retire import _apply_retire, _resolved
from save_point_schema import AMENDED_HEADING
from save_point_standing import (
    _index_split,
    _join_standing,
    _page_standing,
    _split_standing,
    _standing_header,
)
from save_point_validate import ValidateOptions, _print_verdict, validate_doc


@dataclass(frozen=True)
class StandingState:
    key: str | None
    path: Path | None
    before: bytes | None
    text: str | None


@dataclass(frozen=True)
class AmendOutcome:
    own: Path
    hop_before: bytes
    hop_text: str
    new_hot: str
    new_hop: str
    standing: StandingState
    new_standing: str | None
    index_path: Path | None
    index_prior: bytes | None
    new_index: str | None
    index_changed: bool


def _load_standing_for_amend(
    target: AmendTarget, hot: list[str], term: str
) -> tuple[list[str], StandingState] | int:
    doc = target.doc
    standing_key = doc.frontmatter.get("standing_rules") if fitted(doc.shape) else None
    if not standing_key:
        return hot, StandingState(None, None, None, None)
    if standing_key not in standing_rels(doc.frontmatter.get("chain_root", "")):
        return _die(
            1,
            f"standing_rules {standing_key!r} is not this chain's standing-rules file; nothing written",
        )
    if (code := _forked(target.path, doc)) is not None:
        return code
    standing_path = target.path.parent / standing_key
    try:
        standing_before = standing_path.read_bytes()
        standing_text = standing_before.decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _die(
            1,
            f"cannot read the standing-rules file {standing_key} ({exc}); nothing written",
        )
    joined = _join_standing(hot, standing_text, term)
    if joined is None:
        return _die(
            1,
            f"the standing-rules file {standing_key} lacks a section this file points at; nothing written",
        )
    return joined, StandingState(
        standing_key, standing_path, standing_before, standing_text
    )


def _apply_amend_edits(
    target: AmendTarget,
    spec: AmendSpec,
    buf: AmendBuffers,
    hop_text: str,
) -> int | None:
    if spec.retire:
        refs = [(item["ref"], item["reason"].strip()) for item in spec.retire]
        moved = _apply_retire(buf.hot, buf.hop, refs, buf.rel)
        if isinstance(moved, str):
            return _die(1, f"{moved}; nothing written")
        buf.hot, buf.hop = moved
    retired_doc = _resolved(buf.hot, buf.hop, buf.rel)
    if (code := _apply_section_rewrites(buf, spec.sections)) is not None:
        return code
    if (code := _apply_section_appends(buf, spec.append)) is not None:
        return code
    if (code := _apply_next_and_floors(buf, spec, target.path)) is not None:
        return code
    return _check_no_unretired_drops(
        buf, spec.sections, target.doc, retired_doc, hop_text
    )


def _stage_and_commit_amend(
    target: AmendTarget, outcome: AmendOutcome, json_arg: str
) -> int | None:
    originals: dict[Path, bytes | None] = {
        outcome.own: outcome.hop_before,
        target.path: target.before,
    }
    changed: list[tuple[Path, str, str | None]] = [
        (outcome.own, outcome.new_hop, outcome.hop_text)
    ]
    if outcome.standing.path is not None and outcome.new_standing is not None:
        originals[outcome.standing.path] = outcome.standing.before
        changed.append(
            (outcome.standing.path, outcome.new_standing, outcome.standing.text)
        )
    if (
        outcome.index_path is not None
        and outcome.index_changed
        and outcome.new_index is not None
    ):
        originals[outcome.index_path] = outcome.index_prior
        changed.append((outcome.index_path, outcome.new_index, None))
    changed.append((target.path, outcome.new_hot, target.text))
    writes = [
        (dest, payload.encode("utf-8"))
        for dest, payload, original in changed
        if payload != original
    ]
    staged: list[tuple[Path, str]] = []
    try:
        for dest, payload in writes:
            handle, tmp = tempfile.mkstemp(
                dir=dest.parent, prefix=".amend-", suffix=".tmp"
            )
            staged.append((dest, tmp))
            with os.fdopen(handle, "wb") as stream:
                stream.write(payload)
    except OSError as exc:
        _unstage(staged)
        return _die(2, f"cannot stage a write ({exc}); nothing written")
    successor = _successor(target.path)
    if successor is not None:
        _unstage(staged)
        return _not_tip(target.path, successor, json_arg)
    for index, (dest, tmp) in enumerate(staged):
        exc = _replace_staged(tmp, dest)
        if exc is not None:
            for written, _ in staged[:index]:
                original = originals[written]
                if original is not None:
                    _write_atomic(written, original)
                else:
                    written.unlink(missing_ok=True)
            _unstage(staged[index:])
            return _die(2, f"cannot write {dest} ({exc}); nothing written")
    return None


def _replace_staged(tmp: str, dest: Path) -> OSError | None:
    try:
        Path(tmp).replace(dest)
    except OSError as exc:
        return exc
    return None


def _finalize_amend_outcome(
    target: AmendTarget,
    buf: AmendBuffers,
    standing: StandingState,
    hop_info: tuple[Path, bytes, str],
) -> AmendOutcome | int:
    own, hop_before, hop_text = hop_info
    if buf.replaced:
        if buf.hop and not _line_parts(buf.hop[-1])[1]:
            buf.hop[-1] += buf.hop_term
        stamp = target.now.strftime("%Y-%m-%dT%H:%M:%SZ")
        for title, old in buf.replaced:
            buf.hop += [
                buf.hop_term,
                f"## {AMENDED_HEADING} {stamp} {title}{buf.hop_term}",
                buf.hop_term,
                *(line + buf.hop_term for line in old),
            ]
    new_standing = standing.text
    index_path: Path | None = None
    index_prior: bytes | None = None
    new_index: str | None = None
    if standing.key:
        buf.hot, new_standing = _split_standing(
            buf.hot, standing.key, buf.term, _standing_header(target.doc)
        )
        indexed = _index_split(buf.hot, target.path.parent, target.doc, buf.term)
        if isinstance(indexed, int):
            return indexed
        buf.hot, index_path, new_index, index_prior = indexed
        buf.hot = _page_standing(buf.hot, len(new_standing.encode("utf-8")))
    index_changed = new_index is not None and new_index.encode() != index_prior
    new_hot, new_hop = "".join(buf.hot), "".join(buf.hop)
    if (
        new_hot == target.text
        and new_hop == hop_text
        and new_standing == standing.text
        and not index_changed
    ):
        return _die(1, f"nothing to amend: {_posix(target.path)} would not change")
    return AmendOutcome(
        own=own,
        hop_before=hop_before,
        hop_text=hop_text,
        new_hot=new_hot,
        new_hop=new_hop,
        standing=standing,
        new_standing=new_standing,
        index_path=index_path,
        index_prior=index_prior,
        new_index=new_index,
        index_changed=index_changed,
    )


def _validate_amend_outcome(
    target: AmendTarget, outcome: AmendOutcome
) -> tuple[Doc, object, int] | int:
    old_findings, _ = validate_doc(target.doc, None, False)
    built = _doc_from_lines(target.path, _text_lines(outcome.new_hot))
    built.size = len(outcome.new_hot.encode("utf-8"))
    findings, code = validate_doc(
        built,
        None,
        False,
        options=ValidateOptions(
            hop_text=_universal(outcome.new_hop),
            standing=(
                _universal(outcome.new_standing)
                if outcome.new_standing is not None
                else None
            ),
            index=outcome.new_index,
        ),
    )
    introduced = _fail_keys(findings) - _fail_keys(old_findings)
    if introduced:
        for x in findings.fails:
            if _fail_key(x.text) in introduced:
                print(f"FAIL: {x.text}", file=sys.stderr)
        return _die(
            1,
            f"the amend adds a FAIL the file did not have; nothing written: {_posix(target.path)}",
        )
    return built, findings, code


def cmd_amend(args: argparse.Namespace) -> int:
    """Fold a late event into a filled shape-3/4/5 handoff file and its archive."""
    target = _load_amend_target(args)
    if isinstance(target, int):
        return target
    spec = _load_amend_spec(args.json, target.doc, target.path)
    if isinstance(spec, int):
        return spec
    fm = target.doc.frontmatter
    own = hop_file_path(
        target.path.parent,
        fm.get("chain_root", ""),
        _fm_int(target.doc, "hop") or 0,
        fm.get("session_id", ""),
    )
    rel = own.relative_to(target.path.parent).as_posix()
    try:
        hop_before = own.read_bytes()
        hop_text = hop_before.decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _die(1, f"cannot read this hop's file {rel} ({exc}); nothing written")
    hot = target.text.splitlines(keepends=True)
    hop = hop_text.splitlines(keepends=True)
    term = (_line_parts(hot[0])[1] if hot else "") or "\n"
    loaded_standing = _load_standing_for_amend(target, hot, term)
    if isinstance(loaded_standing, int):
        return loaded_standing
    hot, standing = loaded_standing
    hop_term = (_line_parts(hop[0])[1] if hop else "") or "\n"
    buf = AmendBuffers(
        hot=hot, hop=hop, term=term, hop_term=hop_term, rel=rel, replaced=[]
    )
    if (code := _apply_amend_edits(target, spec, buf, hop_text)) is not None:
        return code
    outcome = _finalize_amend_outcome(
        target, buf, standing, (own, hop_before, hop_text)
    )
    if isinstance(outcome, int):
        return outcome
    validated = _validate_amend_outcome(target, outcome)
    if isinstance(validated, int):
        return validated
    built, findings, code = validated
    if (commit_rc := _stage_and_commit_amend(target, outcome, args.json)) is not None:
        return commit_rc
    _print_verdict(built, findings, code)
    sys.stdout.flush()
    cmd_emit(
        argparse.Namespace(
            file=str(target.path), format=getattr(args, "format", "rails"), notice=False
        )
    )
    return 0
