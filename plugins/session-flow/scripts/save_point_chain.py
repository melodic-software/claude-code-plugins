from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from collections.abc import Iterator
from pathlib import Path
from typing import NamedTuple

import dialect
import plugin_paths
from handoff_chain import (
    HANDOFF_NAME_RE,
    HOP_FILE_SHAPES,
    NEWEST_SHAPE,
    fm_value,
    hop_file_path,
    read_link,
)
from save_point_doc import (
    Doc,
    _die,
    _fm_int,
    _norm_resolved,
    _posix,
    parse_doc,
)
from save_point_schema import NEXT_CLOSED, RAIL_RE, SCRIPTS_DIR


def legacy_chain(pred: Doc, limit: int = 1000) -> list[str]:
    walked = [pred.basename]
    cursor = pred
    here = _norm_resolved(pred.path.parent)
    while len(walked) < limit:
        previous = cursor.frontmatter.get("previous_handoff")
        if not previous or not HANDOFF_NAME_RE.match(previous) or previous in walked:
            break
        path = pred.path.parent / previous
        if not path.is_file() or _norm_resolved(path.resolve().parent) != here:
            break
        try:
            cursor = parse_doc(path)
        except (OSError, UnicodeDecodeError):
            break
        if cursor.shape in (None, 1):
            walked.append(cursor.basename)
            continue
        if cursor.chain and cursor.chain[-1] == cursor.basename:
            ancestors = [name for name in cursor.chain if name not in walked]
            return [*ancestors, *reversed(walked)]
        walked.append(cursor.basename)
        break
    return list(reversed(walked))


def _resolve_transcript(session_id: str, projects_root: Path) -> str:
    matches = sorted(projects_root.glob(f"*/{session_id}.jsonl"))
    for match in matches:
        if match.is_file():
            match.stat()
            return match.resolve().as_posix()
    return (
        f"unresolved (session {session_id}, projects-root {projects_root.as_posix()})"
    )


def _readable(path: Path) -> bool:
    try:
        parse_doc(path)
    except (OSError, UnicodeDecodeError):
        return False
    return True


def _starts_afresh(doc: Doc, previous: str) -> bool:
    return (
        doc.shape in HOP_FILE_SHAPES
        and doc.frontmatter.get("chain_root") == doc.basename
        and _fm_int(doc, "hop") == 1
        and _fm_int(doc, "archive_from") == 1
        and previous != doc.basename
    )


def _chain_position(pred: Doc | None, name: str) -> tuple[str, int, int]:
    if pred is None:
        return name, 1, 1
    if pred.shape in HOP_FILE_SHAPES:
        hop = (_fm_int(pred, "hop") or 0) + 1
        start = _fm_int(pred, "archive_from") or hop
        return pred.frontmatter.get("chain_root") or pred.basename, hop, start
    walked = (
        legacy_chain(pred)
        if pred.shape in (None, 1)
        else (pred.chain or [pred.basename])
    )
    hop = len(walked) + 1
    return walked[0], hop, hop


def _sibling(directory: Path, name: str) -> Doc | None:
    if not HANDOFF_NAME_RE.match(name):
        return None
    path = directory / name
    if not path.is_file() or _norm_resolved(path.resolve().parent) != _norm_resolved(
        directory
    ):
        return None
    try:
        return parse_doc(path)
    except (OSError, UnicodeDecodeError):
        return None


def _chain_hop_paths(pred: Doc, start: int) -> Iterator[tuple[Doc, Path]]:
    cursor: Doc | None = pred
    seen: set[str] = set()
    while (
        cursor is not None
        and cursor.shape in HOP_FILE_SHAPES
        and cursor.basename not in seen
    ):
        seen.add(cursor.basename)
        hop = _fm_int(cursor, "hop")
        root = cursor.frontmatter.get("chain_root", "")
        if hop is None or hop < start or not HANDOFF_NAME_RE.match(root):
            break
        yield (
            cursor,
            hop_file_path(
                cursor.path.parent, root, hop, cursor.frontmatter.get("session_id", "")
            ),
        )
        previous = cursor.frontmatter.get("previous_handoff")
        cursor = _sibling(cursor.path.parent, previous) if previous else None


def _previous_of(path: Path) -> str | None:
    try:
        with path.open(encoding="utf-8", errors="replace") as fh:
            if fh.readline().strip() != "---":
                return None
            for line in fh:
                if line.strip() == "---":
                    return None
                if line.startswith("previous_handoff:"):
                    return fm_value(line.split(":", 1)[1])
    except OSError:
        return None
    return None


def _successor(path: Path) -> Path | None:
    for candidate in sorted(path.parent.glob("*.md")):
        if (
            candidate.name != path.name
            and HANDOFF_NAME_RE.match(candidate.name)
            and _previous_of(candidate) == path.name
        ):
            return candidate
    return None


def _fork_sibling(path: Path, doc: Doc) -> Path | None:
    previous = doc.frontmatter.get("previous_handoff")
    if not previous:
        return None
    session_id = doc.frontmatter.get("session_id", "").lower()
    for candidate in sorted(path.parent.glob("*.md")):
        if (
            candidate.name in (path.name, previous)
            or not HANDOFF_NAME_RE.match(candidate.name)
            or _previous_of(candidate) != previous
        ):
            continue
        try:
            other = parse_doc(candidate).frontmatter.get("session_id", "").lower()
        except (OSError, UnicodeDecodeError):
            other = ""
        if other != session_id:
            return candidate
    return None


def _forked(path: Path, doc: Doc) -> int | None:
    sibling = _fork_sibling(path, doc)
    if sibling is None:
        return None
    return _die(
        1,
        f"{sibling.name} also follows {doc.frontmatter.get('previous_handoff')}: a role chain keeps one standing-rules file, so it continues from one tip only; nothing written",
    )


def _next_span(doc: Doc) -> tuple[int, int] | None:
    start = doc.section_start("Resume prompt")
    if start < 0:
        return None
    body = doc.section("Resume prompt") or []
    origin = next(
        (i for i, line in enumerate(body) if line.startswith("Handoff origin: ")), None
    )
    if origin is None or origin + 1 >= len(body):
        return None
    at = origin + 1
    if body[at] not in ("Next:", NEXT_CLOSED):
        return None
    end = at + 1
    while end < len(body) and not RAIL_RE.match(body[end].strip()):
        end += 1
    return start + 1 + at, start + 1 + end


class HandoffChainMeta(NamedTuple):
    chain_root: str
    closed: bool
    names: frozenset[str]
    shape: int | None


def handoff_chain_meta(path: Path) -> HandoffChainMeta:
    """Public chain-membership and closure summary for one handoff document."""
    try:
        doc = parse_doc(path)
    except (OSError, UnicodeDecodeError):
        return HandoffChainMeta("", False, frozenset(), None)
    root = doc.frontmatter.get("chain_root") or (doc.chain[0] if doc.chain else "")
    span = _next_span(doc)
    closed = span is not None and doc.lines[span[0]] == NEXT_CLOSED
    names = {root, doc.frontmatter.get("previous_handoff", ""), *doc.chain}
    shape = doc.shape if isinstance(doc.shape, int) else None
    return HandoffChainMeta(root, closed, frozenset(n for n in names if n), shape)


def _open_handoff(file: str) -> tuple[Doc | None, int]:
    path = Path(file)
    if not path.is_file():
        return None, _die(2, f"not a file: {path}")
    try:
        doc = parse_doc(path)
    except (OSError, UnicodeDecodeError) as exc:
        return None, _die(2, f"cannot read {path}: {exc}")
    if not doc.has_frontmatter or doc.frontmatter.get("type") != "handoff":
        return None, _die(
            2, f"not a handoff file (no 'type: handoff' frontmatter): {path}"
        )
    return doc, 0


def _readable_link(file: str):
    path = Path(file)
    if not path.is_file():
        return None, _die(2, f"not a file: {path}")
    link = read_link(path)
    if link.status == "unreadable":
        return None, _die(2, f"cannot read {path}")
    if link.status == "unsupported_shape":
        return None, _die(
            3,
            f"handoff_shape {link.shape} is newer than this script knows ({NEWEST_SHAPE}): read the file itself, or update session-flow: {_posix(path)}",
        )
    return link, 0


def _american(items: list[tuple[str, str]], path: Path) -> list[str]:
    """Each `(value, where)` value in American spelling, through one `typos` run."""
    fixed = []
    for (_, where), (value, applied) in zip(
        items,
        dialect.americanize_all([value for value, _ in items], path.parent),
        strict=True,
    ):
        for typo, correction in applied:
            print(
                f"NOTE: {where}: {typo!r} written as {correction!r} (American spelling)",
                file=sys.stderr,
            )
        fixed.append(value)
    return fixed


def _roll_back(written: list[tuple[Path, bytes | None]]) -> str:
    """Give each file its earlier bytes back, or remove it when it had none; how that went, in words."""
    failed: list[str] = []
    for path, original in written:
        exc: OSError | None = None
        if original is not None:
            exc = plugin_paths.write_error(path, original)
        else:
            try:
                path.unlink(missing_ok=True)
            except OSError as refused:
                exc = refused
        if exc is not None:
            failed.append(f"{path} ({exc})")
    if not failed:
        return "nothing written"
    return f"could not restore {', '.join(failed)}; new content left there"


def _git_stdout(directory: Path, *args: str) -> str | None:
    git_bin = shutil.which("git") or "git"
    try:
        result = subprocess.run(  # noqa: S603 -- runs resolved git with fixed args
            [git_bin, "-C", str(directory), *args],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return None
    if result.returncode != 0:
        return None
    return result.stdout.strip() or None


def _git_toplevel(start: Path) -> Path | None:
    return plugin_paths.git_toplevel(start)


def _default_memory_dir() -> Path | None:
    return plugin_paths.default_memory_dir(Path.cwd(), os.environ, SCRIPTS_DIR.parent)


def _git_origin(repo_root: Path) -> str | None:
    return _git_stdout(repo_root, "remote", "get-url", "origin")


def origin_identity(remote_url: str | None, fallback: str) -> str:
    """The remote URL with credential userinfo stripped; fallback when unknown."""
    if not remote_url:
        return fallback
    m = re.match(r"^([A-Za-z][A-Za-z0-9+.-]*)://([^/]*)(/.*)?$", remote_url)
    if not m:
        return fallback
    scheme, authority, rest = m.group(1), m.group(2), m.group(3) or ""
    if authority.count("@") > 1:
        return fallback
    if "@" in authority:
        userinfo, host = authority.rsplit("@", 1)
        if not (scheme in ("ssh", "git+ssh", "ssh+git") and userinfo == "git"):
            authority = host
    return f"{scheme}://{authority}{rest}"
