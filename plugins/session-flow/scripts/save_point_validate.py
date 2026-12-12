from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path

from handoff_chain import HANDOFF_NAME_RE, HOP_FILE_SHAPES, NEWEST_SHAPE, SHAPES
from save_point_chain import (
    _open_handoff,
    _readable,
    _resolve_transcript,
    _starts_afresh,
    legacy_chain,
)
from save_point_doc import (
    CheckKind,
    Doc,
    Findings,
    _cells,
    _fm_int,
    _norm_resolved,
    _parse_prior_rows,
    _posix,
    _trim_blank,
    _UnparsableShape,
    parse_doc,
)
from save_point_rails import _check_rails_block
from save_point_schema import (
    DATE_RE,
    FILL_MARK,
    FIRST_HOP_PRIOR,
    MAX_READABLE_LINES,
    PREVIOUS_GONE,
    RESCAN_PREFIX,
    SECRET_SHAPES,
    SECTIONS_17,
    THIS_SESSION_RE,
    UNVERIFIED_SETTLE_FROM,
    UUID_RE,
)
from save_point_validate_checks import (
    UnverifiedContext,
    _check_cumulative,
    _check_headings,
    _check_original_goal,
    _check_unverified,
    _downgrading_fail,
    _goal_block,
    _shrunk_copy,
)
from save_point_validate_shape3 import Shape3Context, _validate_shape3


@dataclass(frozen=True)
class ValidateOptions:
    hop_text: str | None = None
    standing: str | None = None
    index: str | None = None


def _pred_failed(
    doc: Doc,
    pred: Doc,
    previous: str | None,
    projects_root: Path | None,
    f: Findings,
) -> bool:
    findings, _ = validate_doc(pred, projects_root, False, shallow=True)
    culprit = _downgrading_fail(findings, _fm_int(doc, "checks") or 0)
    if culprit is not None:
        f.warn(
            f"predecessor {previous!r} failed validation ({culprit.text}); predecessor-derived checks downgraded to WARN"
        )
    return culprit is not None


def _check_shape2_chain(
    doc: Doc,
    f: Findings,
    previous: str | None,
    pred: Doc | None,
    projects_root: Path | None,
) -> tuple[int, bool]:
    pred_soft = False
    if not doc.chain:
        f.fail("frontmatter: chain is missing or empty")
    else:
        if doc.chain[-1] != doc.basename:
            f.fail(
                f"frontmatter: chain[-1] must be this file's basename {doc.basename!r} (got {doc.chain[-1]!r})"
            )
        if previous is not None:
            if len(doc.chain) < 2 or doc.chain[-2] != previous:
                f.fail(
                    f"frontmatter: chain[-2] must equal previous_handoff {previous!r}"
                )
        elif len(doc.chain) != 1:
            f.fail(
                "frontmatter: a first hop (no previous_handoff) carries a one-entry chain"
            )
    hop = max(len(doc.chain), 1)
    if pred is not None:
        if pred.shape not in (None, 1):
            pred_soft = _pred_failed(doc, pred, previous, projects_root, f)
            expected_chain = pred.chain + [doc.basename]
            if doc.chain != expected_chain:
                f.carry(pred_soft)(
                    f"frontmatter: chain must be the predecessor's chain plus this file ({expected_chain})"
                )
        else:
            walked = legacy_chain(pred) + [doc.basename]
            if doc.chain not in (walked, [previous, doc.basename]):
                f.fail(
                    f"frontmatter: a shape-1 predecessor gives chain {walked} (its previous_handoff walk plus this file)"
                )
    return hop, pred_soft


def _check_shape2_pred_rows(rows: list[str], previous: str, pred: Doc, report) -> None:
    pred_rows = _parse_prior_rows(pred.section("Prior sessions"))
    if rows[: len(pred_rows)] != pred_rows:
        report(
            "Prior sessions: the predecessor's rows must be copied verbatim as a prefix"
        )
    if len(rows) != len(pred_rows) + 1:
        report(
            f"Prior sessions: this file adds exactly one row (predecessor had {len(pred_rows)}, this file has {len(rows)})"
        )
    elif rows:
        cells = _cells(rows[-1])
        if len(cells) == 5 and (
            cells[1].lower() != pred.frontmatter.get("session_id", "").lower()
            or cells[4] != previous
        ):
            report(
                f"Prior sessions: the added row must describe the predecessor ({pred.frontmatter.get('session_id')} · {previous})"
            )


def _check_shape2_prior_rows(
    doc: Doc, f: Findings, previous: str | None, pred: Doc | None, pred_soft: bool
) -> None:
    prior = doc.section("Prior sessions")
    if prior is None:
        return
    rows = _parse_prior_rows(prior)
    if previous is None:
        if "\n".join(_trim_blank(prior)).strip() != FIRST_HOP_PRIOR:
            f.fail(f"Prior sessions: a first hop reads exactly {FIRST_HOP_PRIOR!r}")
        return
    bad = [row for row in rows if len(_cells(row)) != 5]
    if bad:
        f.fail(
            f"Prior sessions: every row carries 5 cells (date · session id · transcript · did/left · file): {bad[0][:60]!r}"
        )
    if pred is None:
        if not rows:
            f.fail("Prior sessions: at least one row required after hop 1")
        return
    _check_shape2_pred_rows(rows, previous, pred, f.carry(pred_soft))


def _validate_shape2(
    doc: Doc,
    f: Findings,
    previous: str | None,
    pred: Doc | None,
    projects_root: Path | None,
) -> None:
    hop, pred_soft = _check_shape2_chain(doc, f, previous, pred, projects_root)
    _check_headings(doc, f, SECTIONS_17)
    _check_original_goal(doc, f, hop)
    _check_cumulative(doc, f, hop, pred, pred_soft)
    _check_shape2_prior_rows(doc, f, previous, pred, pred_soft)
    if pred is not None and pred.section("Original goal") is not None:
        pred_goal = _goal_block(pred)
        own_goal = _goal_block(doc)
        if pred_goal and pred_goal != own_goal[: len(pred_goal)]:
            f.warn(
                "Original goal: the goal quote differs from the predecessor's (copied off disk, never restated; amendments are appended with the prior goal kept above)"
            )
    if len(doc.lines) > MAX_READABLE_LINES:
        f.warn(
            f"size: {len(doc.lines)} lines exceeds {MAX_READABLE_LINES}; a single Read may truncate it (cumulative sections are carried verbatim, so trim by moving resolved entries under Superseded or promoting them to a committed doc)",
            CheckKind.SIZE,
        )


def _check_frontmatter_common(doc: Doc, f: Findings) -> str:
    fm = doc.frontmatter
    for key in ("type", "date", "topic", "session_id", "transcript"):
        if not fm.get(key):
            f.fail(f"frontmatter: required key {key!r} missing")
    if fm.get("type") and fm["type"] != "handoff":
        f.fail(f"frontmatter: type must be 'handoff' (got {fm['type']!r})")
    if fm.get("date") and not DATE_RE.match(fm["date"]):
        f.fail(
            f"frontmatter: date must be ISO-8601 UTC 'YYYY-MM-DDTHH:MM:SSZ' (got {fm['date']!r})"
        )
    session_id = fm.get("session_id", "")
    if session_id and not UUID_RE.match(session_id):
        f.fail(
            f"frontmatter: session_id {session_id!r} is not a UUID (bridge ids and 'unknown' are refused)"
        )
    return session_id


def _check_gone_predecessor(
    doc: Doc, previous: str, gone: str, pred_path: Path, f: Findings
) -> None:
    if _readable(pred_path) and not _starts_afresh(doc, previous):
        f.fail(
            f"frontmatter: previous_status says predecessor {previous!r} was {gone}, but it is beside this file and readable, and this file does not start a fresh chain the way `new` does at a broken link; drop previous_status so the checks against the predecessor run"
        )
    else:
        f.warn(
            f"frontmatter: predecessor {previous!r} was {gone} when this file was written (previous_status), so the checks against it are skipped; the chain is broken at that link"
        )


def _resolve_predecessor(
    doc: Doc, shallow: bool, f: Findings
) -> tuple[str | None, str | None, Doc | None]:
    fm = doc.frontmatter
    previous = fm.get("previous_handoff")
    gone = fm.get("previous_status")
    if gone is not None and (previous is None or gone not in PREVIOUS_GONE):
        f.fail(
            f"frontmatter: previous_status is {' or '.join(PREVIOUS_GONE)} beside a previous_handoff (got {gone!r})"
        )
        gone = None
    if previous is None:
        return None, gone, None
    if not HANDOFF_NAME_RE.match(previous):
        f.fail(
            f"frontmatter: previous_handoff must be a bare filename matching <TS>-handoff-<topic>.md (got {previous!r})"
        )
        return previous, gone, None
    pred_path = doc.path.parent / previous
    here = _norm_resolved(doc.path.parent)
    if _norm_resolved(pred_path.resolve().parent) != here:
        f.fail(
            f"frontmatter: previous_handoff {previous!r} resolves outside this file's directory ({here}); a predecessor lives beside its successor"
        )
        return previous, gone, None
    if gone is not None:
        _check_gone_predecessor(doc, previous, gone, pred_path, f)
        return previous, gone, None
    if not pred_path.is_file():
        copy = _shrunk_copy(doc, previous)
        if copy is None:
            f.fail(
                f"frontmatter: previous_handoff {previous!r} not found beside this file"
            )
        else:
            f.warn(
                f"frontmatter: predecessor {previous!r} was removed from this finished chain; its copy is in this hop's file {copy}, so the checks against it are skipped"
            )
        return previous, gone, None
    if shallow:
        return previous, gone, None
    try:
        return previous, gone, parse_doc(pred_path)
    except (OSError, UnicodeDecodeError) as exc:
        f.fail(f"predecessor {previous!r} unreadable: {exc}")
        return previous, gone, None


def _check_this_session(doc: Doc, f: Findings) -> None:
    this = doc.section("This session")
    if this is None:
        return
    content = [line for line in this if line.strip()]
    rescan = content[1:]
    if (
        not content
        or len(rescan) > 1
        or any(not line.strip().startswith(RESCAN_PREFIX) for line in rescan)
    ):
        f.fail(
            f"This session: one line 'did: … · left: …', optionally followed by one '{RESCAN_PREFIX}…' line, required (found {len(content)})"
        )
        return
    line = content[0].strip()
    if "|" in line:
        f.fail(
            "This session: '|' is not allowed (the line becomes a table cell downstream)"
        )
    if not THIS_SESSION_RE.match(line):
        f.fail(f"This session: line must read 'did: … · left: …' (got {line[:60]!r})")


def _check_transcript_field(
    doc: Doc,
    session_id: str,
    projects_root: Path | None,
    strict_transcript: bool,
    f: Findings,
) -> None:
    transcript = doc.frontmatter.get("transcript", "")
    if not transcript:
        return
    if transcript.startswith("unresolved ("):
        located = ""
        if projects_root is not None and session_id and UUID_RE.match(session_id):
            found = _resolve_transcript(session_id, projects_root)
            if not found.startswith("unresolved ("):
                located = f"; present now at {found} (the file still says unresolved)"
        if strict_transcript:
            f.fail(
                f"transcript: {transcript}{located} (--strict-transcript)",
                CheckKind.TRANSCRIPT,
            )
        else:
            f.warn(f"transcript: {transcript}{located}", CheckKind.TRANSCRIPT)
    elif not Path(transcript).is_file():
        f.fail(
            f"transcript: stated path does not exist: {transcript}",
            CheckKind.TRANSCRIPT,
        )


def _check_secrets_and_slots(doc: Doc, f: Findings) -> None:
    for i, line in enumerate(doc.lines, 1):
        if FILL_MARK in line:
            f.fail(f"line {i}: leftover {FILL_MARK} slot; fill it or delete it")
            break
    for i, line in enumerate(doc.lines, 1):
        for pattern, marker in SECRET_SHAPES:
            if pattern.search(line):
                f.warn(
                    f"line {i}: secret-shaped string ({marker}); redact to a shape marker or rule it benign"
                )
                break


def validate_doc(
    doc: Doc,
    projects_root: Path | None,
    strict_transcript: bool,
    shallow: bool = False,
    options: ValidateOptions | None = None,
) -> tuple[Findings, int]:
    opts = options or ValidateOptions()
    f = Findings()
    shape = doc.shape
    if isinstance(shape, _UnparsableShape):
        f.fail(
            f"handoff_shape {doc.frontmatter.get('handoff_shape')!r} is not an integer"
        )
        return f, 1
    if shape is None or shape == 1:
        f.warn(
            "shape 1 file (no handoff_shape key): shape checks skipped, rails still emitted by the caller, file never rewritten"
        )
        return f, 0
    if shape < 1:
        f.fail(f"handoff_shape {shape} is not a shape: shapes are integers from 1 up")
        return f, 1
    if shape > NEWEST_SHAPE:
        f.fail(
            f"handoff_shape {shape} is newer than this validator knows ({NEWEST_SHAPE}): read it, do not rewrite it; update session-flow to validate it"
        )
        return f, 3

    session_id = _check_frontmatter_common(doc, f)
    previous, gone, pred = _resolve_predecessor(doc, shallow, f)
    content = doc
    if shape in HOP_FILE_SHAPES:
        content = _validate_shape3(
            doc,
            f,
            Shape3Context(
                previous=previous,
                pred=pred,
                projects_root=projects_root,
                check_pred_failed=_pred_failed,
                hop_text=opts.hop_text,
                standing=opts.standing,
                index=opts.index,
            ),
        )
    else:
        _validate_shape2(doc, f, previous, pred, projects_root)
    if (_fm_int(doc, "checks") or 0) >= UNVERIFIED_SETTLE_FROM:
        unread = shallow and previous is not None and gone is None
        _check_unverified(
            content,
            f,
            UnverifiedContext(
                carried=SHAPES[shape].carried,
                pred=pred,
                unread=unread,
                hop_text=opts.hop_text,
            ),
        )
    _check_this_session(doc, f)
    if session_id:
        _check_rails_block(doc, f, session_id)
    _check_transcript_field(doc, session_id, projects_root, strict_transcript, f)
    _check_secrets_and_slots(doc, f)
    return f, 1 if f.failed else 0


def _is_deliverable(findings: Findings, code: int) -> bool:
    if code == 3:
        return False
    if code == 0:
        return True
    return bool(findings.fails) and all(
        x.kind == CheckKind.OVER_CAP_BINDING for x in findings.fails
    )


def _print_verdict(doc: Doc, findings: Findings, code: int) -> None:
    for x in findings.items:
        print(f"{x.level}: {x.text}")
    if code == 3:
        label = "UNSUPPORTED-SHAPE"
    elif code != 0:
        label = "FAIL"
    elif findings.unvalidated:
        label = "UNVALIDATED"
    else:
        label = "WARN" if findings.items else "PASS"
    count = f" ({len(findings.items)})" if findings.items else ""
    delivery = "deliverable" if _is_deliverable(findings, code) else "not deliverable"
    print(f"validate: {label}{count} {_posix(doc.path)} ({delivery})")


def cmd_validate(args: argparse.Namespace) -> int:
    doc, code = _open_handoff(args.file)
    if doc is None:
        return code
    projects_root = (
        Path(args.projects_root).expanduser() if args.projects_root else None
    )
    findings, code = validate_doc(doc, projects_root, args.strict_transcript)
    _print_verdict(doc, findings, code)
    return code
