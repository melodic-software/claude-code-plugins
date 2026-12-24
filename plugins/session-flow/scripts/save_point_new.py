from __future__ import annotations

import argparse
import contextlib
import os
import sys
from dataclasses import dataclass
from pathlib import Path

import handoff_fit
import plugin_paths
from claude_projects import resolve_projects_dir
from handoff_chain import (
    ARCHIVE_DIR,
    HANDOFF_NAME_RE,
    HOP_FILE_SHAPES,
    NEWEST_SHAPE,
    SHAPES,
    fitted,
    hop_file_path,
    standing_rel,
)
from save_point_chain import (
    _chain_position,
    _default_memory_dir,
    _git_origin,
    _git_toplevel,
    _resolve_transcript,
    origin_identity,
)
from save_point_doc import (
    Doc,
    _die,
    _parse_now,
    _posix,
    _same_file,
    parse_doc,
)
from save_point_retire import _held_heading
from save_point_schema import (
    FILL_SLOT_RE,
    HANDOFF_SHAPE,
    HOT_FILE_MAX_BYTES,
    NO_MEMORY_ROOT,
    SLUG_RE,
    UUID_RE,
)
from save_point_skeleton_3 import build_skeleton_3
from save_point_skeleton_common import (
    SkeletonSpec,
    _account_line,
    build_skeleton,
    hop_file_text,
)
from save_point_standing import (
    _index_doc,
    _read_index,
    _split_index,
    _split_standing,
    _standing_doc,
    _standing_pointed,
    _standing_text,
    index_rel,
)
from save_point_validate import validate_doc


@dataclass(frozen=True)
class NewInputs:
    slug: str
    purpose: str | None
    session_id: str
    settings_file: str | None
    start_command: str | None


@dataclass(frozen=True)
class NewPredState:
    pred: Doc | None
    pred_failed: bool
    pred_transcript: str
    gone: tuple[str, str] | None
    shape: int
    standing: bool


def cmd_memory_root(_args: argparse.Namespace) -> int:
    root = _default_memory_dir()
    if root is None:
        return _die(1, NO_MEMORY_ROOT)
    print(root.expanduser().resolve().as_posix())
    return 0


def _parse_new_inputs(args: argparse.Namespace) -> NewInputs | int:
    slug = args.topic
    if not SLUG_RE.match(slug):
        return _die(2, f"topic slug {slug!r} must match {SLUG_RE.pattern}")
    purpose = " ".join((args.purpose or "").split()) or None
    if purpose and ("<!--" in purpose or "-->" in purpose):
        return _die(2, "--purpose must not carry '<!--' or '-->'; rewrite it without")
    for name, held, budget in handoff_fit.slot_overruns({"brief": purpose or ""}):
        print(
            f"WARN: --purpose is {held} bytes, over the {budget}-byte budget of slot '{name}' it opens; shorten it",
            file=sys.stderr,
        )
    session_id = args.session_id or os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    if not session_id:
        return _die(
            1,
            "no session UUID available (CLAUDE_CODE_SESSION_ID unset and --session-id not given); take the prompt-only path with the reason stated",
        )
    if not UUID_RE.match(session_id):
        return _die(
            1,
            f"session id {session_id!r} is not a UUID (Remote Control bridge ids are refused; never read CLAUDE_CODE_BRIDGE_SESSION_ID); take the prompt-only path",
        )
    settings_file = args.settings_file or None
    if settings_file and any(c in settings_file for c in '"`\n\r'):
        return _die(
            2,
            "--settings-file must not carry a double quote, a backtick or a line break",
        )
    start_command = args.start_command or None
    if start_command and any(c in start_command for c in "`\n\r"):
        return _die(2, "--start-command must not carry a backtick or a line break")
    return NewInputs(
        slug=slug,
        purpose=purpose,
        session_id=session_id.lower(),
        settings_file=settings_file,
        start_command=start_command,
    )


def _resolve_memory_and_repo(
    args: argparse.Namespace,
) -> tuple[Path, Path | None] | int:
    if args.memory_dir:
        memory_dir = Path(args.memory_dir).expanduser().resolve()
    elif args.repo_root:
        memory_dir = Path(".work").resolve()
    else:
        default = _default_memory_dir()
        if default is None:
            return _die(1, f"{NO_MEMORY_ROOT}; pass --memory-dir <root> explicitly")
        memory_dir = default.expanduser().resolve()
    repo_root = (
        Path(args.repo_root).expanduser().resolve()
        if args.repo_root
        else _git_toplevel(memory_dir)
    )
    if repo_root is not None and (
        memory_dir == repo_root or repo_root not in memory_dir.parents
    ):
        return _die(
            1,
            f"Invalid memory_dir: {memory_dir.as_posix()} must resolve to a dedicated directory below the repository root {repo_root.as_posix()}",
        )
    guard = memory_dir / ".gitignore"
    if not plugin_paths.is_self_ignored(memory_dir):
        return _die(
            1,
            f"memory root {memory_dir.as_posix()} lacks the self-ignore guard: create {guard.as_posix()} containing the single line '*' (the skill's guard step: the Write tool, or the Edit tool when the file exists, never a shell redirect), then re-run; this script never writes it",
        )
    return memory_dir, repo_root


def _read_previous_arg(
    previous_arg: str | None, handoffs: Path
) -> tuple[Doc | None, tuple[str, str] | None] | int:
    if not previous_arg:
        return None, None
    pred_path = Path(previous_arg).expanduser()
    if not _same_file(str(pred_path.parent), handoffs):
        return _die(
            1,
            f"predecessor must live in the handoffs dir the new file is written to ({handoffs.as_posix()}); got {_posix(pred_path)}",
        )
    if not pred_path.is_file():
        gone: tuple[str, str] | None = (pred_path.name, "missing")
        pred: Doc | None = None
    else:
        try:
            pred, gone = parse_doc(pred_path), None
        except (OSError, UnicodeDecodeError):
            pred, gone = None, (pred_path.name, "unreadable")
    if gone is not None and not HANDOFF_NAME_RE.match(gone[0]):
        return _die(
            1,
            f"predecessor {gone[1]} and {gone[0]!r} is not a <TS>-handoff-<topic>.md name: {_posix(pred_path)}",
        )
    if gone is not None:
        print(
            f"WARN: predecessor {gone[0]} is {gone[1]}; the new handoff names it as previous_handoff with previous_status: {gone[1]} and starts its checks afresh",
            file=sys.stderr,
        )
    return pred, gone


def _inspect_predecessor(
    pred: Doc, shape: int | None, projects_root: Path
) -> tuple[int | None, bool, str] | int:
    if not pred.has_frontmatter or pred.frontmatter.get("type") != "handoff":
        return _die(
            1,
            f"predecessor is not a handoff file (no 'type: handoff' frontmatter): {pred.path}",
        )
    if isinstance(pred.shape, int) and pred.shape > NEWEST_SHAPE:
        return _die(
            1,
            f"predecessor carries handoff_shape {pred.shape}, newer than this script knows ({NEWEST_SHAPE}): read it, do not build on it; update session-flow, then re-run",
        )
    if shape is None and pred.shape in HOP_FILE_SHAPES:
        shape = max(HANDOFF_SHAPE, pred.shape)
    if pred.shape in HOP_FILE_SHAPES and shape is not None and shape < pred.shape:
        return _die(
            1,
            f"predecessor is shape {pred.shape}; a shape-{pred.shape} chain is never continued as shape {shape}",
        )
    pred_failed = False
    if pred.shape not in (None, 1):
        _, code = validate_doc(pred, projects_root, False, shallow=True)
        pred_failed = code != 0
        pred_transcript = (
            pred.frontmatter.get("transcript")
            or "unresolved (predecessor recorded none)"
        )
    else:
        pred_sid = pred.frontmatter.get("session_id", "")
        pred_transcript = (
            _resolve_transcript(pred_sid, projects_root)
            if UUID_RE.match(pred_sid)
            else "unresolved (shape-1 predecessor; no session UUID)"
        )
    return shape, pred_failed, pred_transcript


def _hydrate_predecessor_refs(pred: Doc | None) -> Doc | int | None:
    if pred is None:
        return None
    if _standing_pointed(pred):
        text, rel = _standing_text(pred)
        resolved = _standing_doc(pred, text) if text is not None else None
        if resolved is None:
            return _die(
                1,
                f"predecessor's standing rules are unreadable: {rel} is not on disk or lacks a section the predecessor points at; restore it, then re-run",
            )
        pred = resolved
    if pred.shape in HOP_FILE_SHAPES:
        rel, text = _read_index(pred)
        if rel is not None and text is None:
            return _die(
                1,
                f"predecessor's retired-entries index {rel} is not on disk or is not its chain's; restore it, then re-run",
            )
        if text is not None:
            pred = _index_doc(pred, text)
    return pred


def _load_new_predecessor(
    args: argparse.Namespace, handoffs: Path, projects_root: Path
) -> NewPredState | int:
    loaded = _read_previous_arg(args.previous, handoffs)
    if isinstance(loaded, int):
        return loaded
    pred, gone = loaded
    shape = args.shape
    pred_failed, pred_transcript = False, ""
    if pred is not None:
        inspected = _inspect_predecessor(pred, shape, projects_root)
        if isinstance(inspected, int):
            return inspected
        shape, pred_failed, pred_transcript = inspected
    if shape is None:
        shape = HANDOFF_SHAPE
    standing = bool(args.standing_rules) or (
        pred is not None
        and fitted(pred.shape)
        and bool(pred.frontmatter.get("standing_rules"))
    )
    if standing and not fitted(shape):
        return _die(
            2,
            f"a standing-rules file belongs to a shape-4 chain; this hop is shape {shape}",
        )
    hydrated = _hydrate_predecessor_refs(pred)
    if isinstance(hydrated, int):
        return hydrated
    return NewPredState(
        pred=hydrated,
        pred_failed=pred_failed,
        pred_transcript=pred_transcript,
        gone=gone,
        shape=shape,
        standing=standing,
    )


def _write_new_hop_archive(
    handoffs: Path, target: Path, session_id: str, pred: Doc | None
) -> str | int:
    root, hop, _ = _chain_position(pred, target.name)
    if not HANDOFF_NAME_RE.match(root):
        return _die(
            1,
            f"predecessor's chain_root (or first chain: entry) {root!r} is not a bare <TS>-handoff-<topic>.md name; no archive file written",
        )
    hop_path = hop_file_path(handoffs, root, hop, session_id)
    archive_root = (handoffs / ARCHIVE_DIR).resolve()
    if archive_root not in hop_path.resolve().parents:
        return _die(
            1,
            f"archive file {_posix(hop_path)} resolves outside {archive_root.as_posix()}",
        )
    if hop_path.exists():
        try:
            existing = parse_doc(hop_path)
        except (OSError, UnicodeDecodeError):
            existing = None
        owner = existing.frontmatter.get("session_id", "") if existing else ""
        if existing is None or owner.lower() != session_id:
            return _die(
                1,
                f"archive file {_posix(hop_path)} belongs to session {owner or 'unknown'}, not {session_id}; never overwritten",
            )
        if held := _held_heading(existing):
            return _die(
                1,
                f"archive file {_posix(hop_path)} holds '## {held}' content a rewrite would erase; fold a late event in with `save_point.py amend <handoff file> --json <path>`, never a second `new`",
            )
    hop_path.parent.mkdir(parents=True, exist_ok=True)
    hop_path.write_text(
        hop_file_text(chain_root=root, hop=hop, session_id=session_id, pred=pred),
        encoding="utf-8",
        newline="\n",
    )
    return root


def _resolve_origin_and_launch(
    args: argparse.Namespace,
    inputs: NewInputs,
    memory_dir: Path,
    repo_root: Path | None,
    target: Path,
) -> tuple[str, str, tuple[str, ...]] | int:
    if repo_root is not None:
        origin = origin_identity(_git_origin(repo_root), repo_root.name)
        try:
            origin_path = target.resolve().relative_to(repo_root).as_posix()
        except ValueError:
            origin_path = _posix(target)
    else:
        origin = memory_dir.parent.name or memory_dir.name
        origin_path = _posix(target)
    launch: tuple[str, ...] = ()
    if inputs.start_command or args.launch_dir:
        checkout = (
            Path(args.launch_dir).expanduser().resolve()
            if args.launch_dir
            else repo_root or _git_toplevel(Path.cwd()) or Path.cwd()
        )
        if checkout.as_posix().splitlines() != [checkout.as_posix()]:
            return _die(2, "the launch checkout must fit on one line")
        launch = (checkout.as_posix(), inputs.start_command or "claude")
    return origin, origin_path, launch


def _budget_line(skeleton: str, shape: int) -> str:
    cap = SHAPES[shape].cap_bytes or HOT_FILE_MAX_BYTES
    fixed = len(FILL_SLOT_RE.sub("", skeleton).encode("utf-8"))
    slots = ", ".join(
        f"{name} {n} bytes" for name, n in handoff_fit.SLOT_BUDGETS.items()
    )
    return f"budget: {cap - fixed} bytes for the written slots ({cap}-byte cap, {fixed} bytes written by new); slot budgets: {slots}; movable sections ({', '.join(handoff_fit.MOVE_ORDER)}) move to this hop's file past the cap"


def _write_new_skeleton(
    handoffs: Path,
    target: Path,
    spec: SkeletonSpec,
    pred_state: NewPredState,
) -> int:
    root = ""
    if pred_state.shape == 2:
        content = build_skeleton(spec)
    else:
        content = build_skeleton_3(spec)
        written_root = _write_new_hop_archive(
            handoffs, target, spec.session_id, pred_state.pred
        )
        if isinstance(written_root, int):
            return written_root
        root = written_root
    handoffs.mkdir(parents=True, exist_ok=True)
    with target.open("x", encoding="utf-8", newline="\n") as fh:
        fh.write(content)
    with contextlib.suppress(OSError):
        handoff_fit.over_budget_marker(target).unlink(missing_ok=True)
    print(_posix(target))
    if fitted(pred_state.shape):
        skeleton = content
        if pred_state.standing:
            split, _ = _split_standing(
                content.splitlines(keepends=True), standing_rel(root), "\n", []
            )
            split, _ = _split_index(split, index_rel(root), "\n", None, [])
            skeleton = "".join(split)
        print(_budget_line(skeleton, pred_state.shape), file=sys.stderr)
    return 0


def cmd_new(args: argparse.Namespace) -> int:
    inputs = _parse_new_inputs(args)
    if isinstance(inputs, int):
        return inputs
    resolved = _resolve_memory_and_repo(args)
    if isinstance(resolved, int):
        return resolved
    memory_dir, repo_root = resolved
    handoffs = memory_dir / "handoffs"
    now = _parse_now(args.now)
    if now is None:
        return _die(2, f"--now must be ISO-8601 UTC (got {args.now!r})")
    stamp = now.strftime("%Y%m%dT%H%M%SZ")
    date = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    target = handoffs / f"{stamp}-handoff-{inputs.slug}.md"
    if target.exists():
        return _die(1, f"target already exists, never overwritten: {_posix(target)}")
    projects_root = (
        Path(args.projects_root).expanduser()
        if args.projects_root
        else resolve_projects_dir()
    )
    transcript = _resolve_transcript(inputs.session_id, projects_root)
    pred_state = _load_new_predecessor(args, handoffs, projects_root)
    if isinstance(pred_state, int):
        return pred_state
    origin_info = _resolve_origin_and_launch(
        args, inputs, memory_dir, repo_root, target
    )
    if isinstance(origin_info, int):
        return origin_info
    origin, origin_path, launch = origin_info
    spec = SkeletonSpec(
        slug=inputs.slug,
        session_id=inputs.session_id,
        date=date,
        transcript=transcript,
        target=target,
        pred=pred_state.pred,
        origin=origin,
        origin_path=origin_path,
        pred_transcript=pred_state.pred_transcript,
        purpose=inputs.purpose,
        settings_file=inputs.settings_file,
        launch=launch,
        gone=pred_state.gone,
        pred_failed=pred_state.pred_failed,
        shape=pred_state.shape,
        standing=pred_state.standing,
        account=_account_line(args.auth_status) if pred_state.shape != 2 else None,
    )
    return _write_new_skeleton(handoffs, target, spec, pred_state)
