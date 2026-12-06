from __future__ import annotations

import re
import shlex
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

import handoff_fit
from handoff_chain import (
    ARCHIVE_DIR,
    HANDOFF_NAME_RE,
    HOP_FILE_SHAPES,
    SHAPES,
    MovePointer,
    fitted,
    hop_file_path,
)
from save_point_chain import _chain_position
from save_point_doc import CheckKind, Doc, Findings, _fm_int, _stem
from save_point_entries import (
    _check_decision_fields,
    _check_recurring,
    _check_reminders,
    _id_entries,
    _id_specs,
)
from save_point_retire import _cap_state, _size_finding
from save_point_schema import (
    GITHUB_STATE_CLAIMS,
    ID_REUSE_FROM,
    READ_CAP_BYTES,
    RULES,
    SLOT_SIZE_FROM,
)
from save_point_standing import _check_standing, _standing_doc, _standing_pointed
from save_point_validate_carry import (
    ArchiveCheckContext,
    _check_carry_3,
    _check_hop_path,
    _check_id_reuse,
    _check_prior_rows_3,
    _check_retire_pointers,
)
from save_point_validate_checks import _check_headings, _check_original_goal

_BARE_PRESENT = re.compile(r"(?i)\b(?:currently|now)\b")
_CLAIM_ANCHOR = re.compile(r"\b\d{4}-\d{2}-\d{2}\b|@[0-9a-f]{7,40}\b")


@dataclass(frozen=True)
class Shape3Context:
    previous: str | None
    pred: Doc | None
    projects_root: Path | None
    check_pred_failed: Callable[[Doc, Doc, str | None, Path | None, Findings], bool]
    hop_text: str | None = None
    standing: str | None = None
    index: str | None = None


def _check_shape3_frontmatter(
    doc: Doc, f: Findings
) -> tuple[str, int | None, int | None]:
    fm = doc.frontmatter
    for key in ("chain_root", "hop", "archive", "archive_from", "repo"):
        if not fm.get(key):
            f.fail(f"frontmatter: required key {key!r} missing")
    root = fm.get("chain_root", "")
    hop, start = _fm_int(doc, "hop"), _fm_int(doc, "archive_from")
    if fm.get("hop") and (hop is None or hop < 1):
        f.fail(f"frontmatter: hop must be an integer from 1 up (got {fm['hop']!r})")
        hop = None
    if fm.get("archive_from") and (
        start is None or hop is None or not 1 <= start <= hop
    ):
        f.fail(
            f"frontmatter: archive_from must be an integer from 1 to hop (got {fm['archive_from']!r})"
        )
        start = None
    if root and not HANDOFF_NAME_RE.match(root):
        f.fail(
            f"frontmatter: chain_root must be a bare handoff filename (got {root!r})"
        )
        root = ""
    elif (
        root and fm.get("archive") and fm["archive"] != f"{ARCHIVE_DIR}/{_stem(root)}/"
    ):
        f.fail(
            f"frontmatter: archive must be '{ARCHIVE_DIR}/{_stem(root)}/' (got {fm['archive']!r})"
        )
    return root, hop, start


def _check_origin_repo(doc: Doc, f: Findings) -> None:
    fm = doc.frontmatter
    prompt = doc.section("Resume prompt") or []
    origin = next(
        (line for line in prompt if line.startswith("Handoff origin: ")), None
    )
    if origin and fm.get("repo"):
        try:
            slots = shlex.split(origin[len("Handoff origin: ") :], posix=True)
        except ValueError:
            slots = []
        if slots and slots[0] != fm["repo"]:
            f.fail(
                f"frontmatter: repo {fm['repo']!r} must equal the Handoff origin's first slot {slots[0]!r}"
            )


def _check_shape3_ids(
    doc: Doc, f: Findings, previous: str | None, pred: Doc | None
) -> None:
    for spec in _id_specs(doc.shape):
        seen: set[int] = set()
        required = (
            spec == RULES
            or previous is None
            or (
                pred is not None
                and pred.shape in HOP_FILE_SHAPES
                and (
                    _fm_int(pred, spec.floor_key) is not None
                    or spec not in _id_specs(pred.shape)
                )
            )
        )
        for n, entry, title in _id_entries(doc, spec):
            if n is None:
                if required:
                    f.fail(
                        f"{title}: entry without a [{spec.prefix}<n>] id: {entry.text[:60]!r}"
                    )
            elif n in seen:
                f.fail(f"{title}: duplicate id [{spec.prefix}{n}]")
            else:
                seen.add(n)


def _read_hop_archive(
    doc: Doc, root: str, hop: int, hop_text: str | None, f: Findings
) -> tuple[str, str | None]:
    handoffs = doc.path.parent
    own = hop_file_path(handoffs, root, hop, doc.frontmatter.get("session_id", ""))
    rel = own.relative_to(handoffs).as_posix()
    if not own.is_file():
        f.fail(f"archive: this hop's file {rel} is missing", CheckKind.POINTER)
        return rel, None
    if hop_text is not None:
        return rel, hop_text
    try:
        return rel, own.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        f.fail(
            f"archive: this hop's file {rel} is unreadable: {exc}",
            CheckKind.POINTER,
        )
        return rel, None


def _check_shape3_size(raw: Doc, rel: str, f: Findings) -> None:
    slots = _check_slot_sizes(raw, f)
    if fitted(raw.shape) and _cap_state(raw)[0] > READ_CAP_BYTES:
        f.warn(
            f"size: {_cap_state(raw)[0]} bytes is over the {READ_CAP_BYTES}-byte Read page cap; the resume prompt directs a paged Read (offset and limit)",
            CheckKind.SIZE,
        )
    verdict = _size_finding(raw, rel)
    if verdict is None:
        return
    level, message = verdict
    if level == "FAIL":
        f.fail(message, CheckKind.SIZE)
    elif level == "OVER-CAP":
        f.fail(message, CheckKind.OVER_CAP_BINDING)
    elif slots:
        f.warn(f"size: {message}", CheckKind.SIZE)
    else:
        f.unvalidated = True
        f.warn(f"UNVALIDATED: {message}", CheckKind.SIZE)


def _validate_shape3_chain(
    doc: Doc,
    f: Findings,
    ctx: Shape3Context,
    pos: tuple[str, int, int],
) -> str:
    root, hop, start = pos
    rel, archived = _read_hop_archive(doc, root, hop, ctx.hop_text, f)
    if (_fm_int(doc, "checks") or 0) >= ID_REUSE_FROM:
        _check_id_reuse(doc, f, ctx.pred, archived)
    report = f.carry(False)
    if ctx.previous is None:
        if (root, hop, start) != (doc.basename, 1, 1):
            f.fail(
                "frontmatter: a first hop (no previous_handoff) has chain_root its own name, hop 1 and archive_from 1"
            )
    elif ctx.pred is not None:
        if ctx.pred.shape not in (None, 1) and ctx.check_pred_failed(
            doc, ctx.pred, ctx.previous, ctx.projects_root, f
        ):
            report = f.carry(True)
        want = _chain_position(ctx.pred, doc.basename)
        if (root, hop, start) != want:
            report(
                f"frontmatter: after {ctx.previous!r} (chain_root, hop, archive_from) is {want} (got {(root, hop, start)})"
            )
        held = ctx.pred
        if archived is not None and _standing_pointed(ctx.pred):
            held = _standing_doc(ctx.pred, archived)
            if held is None:
                f.fail(
                    f"standing rules: {rel} holds no copy of the predecessor's {' and '.join(_standing_pointed(ctx.pred))}, so its carried entries cannot be checked",
                    CheckKind.POINTER,
                )
                held = ctx.pred
        carry_ctx = ArchiveCheckContext(
            pred=held,
            start=start,
            rel=rel,
            archived=archived,
            report=report,
            first_split=hop == start,
            index=ctx.index,
        )
        _check_carry_3(doc, f, carry_ctx)
        _check_hop_path(f, ctx.pred, start)
    archive_ctx = ArchiveCheckContext(
        pred=ctx.pred,
        start=start,
        rel=rel,
        archived=archived,
        report=report,
        first_split=hop == start,
        index=ctx.index,
    )
    _check_retire_pointers(doc, f, archive_ctx)
    _check_prior_rows_3(doc, f, ctx.previous, archive_ctx)
    return rel


def _validate_shape3(doc: Doc, f: Findings, ctx: Shape3Context) -> Doc:
    root, hop, start = _check_shape3_frontmatter(doc, f)
    spec = SHAPES[doc.shape]
    if doc.titles == list(spec.legacy_names) != list(spec.names):
        f.warn(
            "headings: written before '## Suggested skills' joined shape 3; the next hop adds it"
        )
        _check_headings(doc, f, spec.legacy_names)
    else:
        _check_headings(doc, f, spec.names)
    if spec.fitted:
        _check_moves(doc, f, spec)
    _check_original_goal(doc, f, hop or 1)
    raw = doc
    doc = _check_standing(doc, f, root, ctx.standing)
    _check_origin_repo(doc, f)
    _check_shape3_ids(doc, f, ctx.previous, ctx.pred)
    _check_decision_fields(doc, f)
    _check_reminders(doc, f)
    _check_recurring(doc, f)
    _check_github_claims(doc, f)
    _check_dated_observations(doc, f)
    if hop is None or start is None or not root:
        return doc
    rel = _validate_shape3_chain(doc, f, ctx, (root, hop, start))
    _check_shape3_size(raw, rel, f)
    return doc


def _check_slot_sizes(doc: Doc, f: Findings) -> int:
    if (_fm_int(doc, "checks") or 0) < SLOT_SIZE_FROM:
        return 0
    held = handoff_fit.written_slot_bytes(
        doc.section("Resumption brief"), doc.section("Resume prompt")
    )
    overruns = [
        (name, held[name], budget)
        for name, budget in handoff_fit.SLOT_BUDGETS.items()
        if held.get(name, 0) > budget
    ]
    for name, size, budget in overruns:
        f.fail(handoff_fit.overrun_text(name, size, budget), CheckKind.SLOT_SIZE)
    return len(overruns)


def _check_moves(doc: Doc, f: Findings, spec) -> None:
    base = doc.path.parent
    for title, start, end in doc.sections:
        if title in spec.carried:
            continue
        for i in range(start + 1, end):
            pointer = MovePointer.parse(doc.lines[i])
            if pointer is None:
                continue
            if title in spec.binding and pointer.moves(title):
                f.fail(
                    f"{title}: a binding section stays whole in the handoff file; line {i + 1} moves it to {pointer.file}",
                    CheckKind.POINTER,
                )
            elif pointer.target(base) is None:
                f.fail(
                    f"{title}: line {i + 1} points at '{pointer.file}#{pointer.heading}', which is not on disk (no such archive file, or no '## {pointer.heading}' in it)",
                    CheckKind.POINTER,
                )


def _check_github_claims(doc: Doc, f: Findings) -> None:
    goal = next(
        ((s, e) for name, s, e in doc.sections if name == "Original goal"), (0, 0)
    )
    for i, line in enumerate(doc.lines):
        if goal[0] <= i < goal[1]:
            continue
        for pattern, label in GITHUB_STATE_CLAIMS:
            if pattern.search(line):
                f.warn(
                    f"line {i + 1}: GitHub state claim ({label}); state goes stale, so the handoff file lists the command that re-reads it instead"
                )
                break


def _check_dated_observations(doc: Doc, f: Findings) -> None:
    for name, start, end in doc.sections:
        if name != "Observations":
            continue
        for i in range(start, end):
            line = doc.lines[i]
            if _BARE_PRESENT.search(line) and not _CLAIM_ANCHOR.search(line):
                f.warn(
                    f"line {i + 1}: Observations: bare 'currently' or 'now' with no date or commit; date the claim (save-point.md, 'Write history, not the present')"
                )
