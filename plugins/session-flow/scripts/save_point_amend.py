from __future__ import annotations

import argparse
import contextlib
import sys
from dataclasses import dataclass
from pathlib import Path

import plugin_paths
from handoff_chain import fitted, standing_rels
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
from save_point_chain import _forked, _roll_back, _successor
from save_point_doc import (
    Doc,
    _die,
    _doc_from_lines,
    _posix,
    _text_lines,
    _universal,
    end_last_line,
    line_term,
    own_hop_path,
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
    new_hot: str
    new_hop: str
    new_standing: str | None
    new_index: str | None
    writes: list[tuple[Path, bytes, bytes | None]]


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
    staged: list[tuple[Path, Path]] = []
    try:
        for dest, payload, _ in outcome.writes:
            staged.append((dest, plugin_paths.stage_write(dest, payload)))
    except OSError as exc:
        _unstage(staged)
        return _die(2, f"cannot stage a write ({exc}); nothing written")
    successor = _successor(target.path)
    if successor is not None:
        _unstage(staged)
        return _not_tip(target.path, successor, json_arg)
    for index, (dest, tmp) in enumerate(staged):
        exc = plugin_paths.replace_staged(tmp, dest)
        if exc is not None:
            _unstage(staged[index + 1 :])
            result = _roll_back(
                [(written, before) for written, _, before in outcome.writes[:index]]
            )
            return _die(2, f"cannot write {dest} ({exc}); {result}")
    return None


def _unstage(staged: list[tuple[Path, Path]]) -> None:
    for _, tmp in staged:
        with contextlib.suppress(OSError):
            tmp.unlink()


def _finalize_amend_outcome(
    target: AmendTarget,
    buf: AmendBuffers,
    standing: StandingState,
    own: tuple[Path, bytes],
) -> AmendOutcome | int:
    if buf.replaced:
        end_last_line(buf.hop, buf.hop_term)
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
    new_hot, new_hop = "".join(buf.hot), "".join(buf.hop)
    texts: list[tuple[Path | None, str | None, bytes | None]] = [
        (own[0], new_hop, own[1]),
        (standing.path, new_standing, standing.before),
        (index_path, new_index, index_prior),
        (target.path, new_hot, target.before),
    ]
    writes = [
        (dest, payload, before)
        for dest, text, before in texts
        if dest is not None
        and text is not None
        and (payload := text.encode("utf-8")) != before
    ]
    if not writes:
        return _die(1, f"nothing to amend: {_posix(target.path)} would not change")
    return AmendOutcome(
        new_hot=new_hot,
        new_hop=new_hop,
        new_standing=new_standing,
        new_index=new_index,
        writes=writes,
    )


def _validate_amend_outcome(
    target: AmendTarget, outcome: AmendOutcome
) -> tuple[Doc, object, int] | int:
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
    introduced = _fail_keys(findings)
    if introduced:
        introduced -= _fail_keys(validate_doc(target.doc, None, False)[0])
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
    own = own_hop_path(target.doc)
    rel = own.relative_to(target.path.parent).as_posix()
    try:
        hop_before = own.read_bytes()
        hop_text = hop_before.decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return _die(1, f"cannot read this hop's file {rel} ({exc}); nothing written")
    hot = target.text.splitlines(keepends=True)
    hop = hop_text.splitlines(keepends=True)
    term = line_term(hot)
    loaded_standing = _load_standing_for_amend(target, hot, term)
    if isinstance(loaded_standing, int):
        return loaded_standing
    hot, standing = loaded_standing
    buf = AmendBuffers(
        hot=hot, hop=hop, term=term, hop_term=line_term(hop), rel=rel, replaced=[]
    )
    if (code := _apply_amend_edits(target, spec, buf, hop_text)) is not None:
        return code
    outcome = _finalize_amend_outcome(target, buf, standing, (own, hop_before))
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
