"""Ledger initialization and advisory session ownership for the planning surface."""

from __future__ import annotations

import contextlib
import os
import platform
import re
import secrets
import sys
import time
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from round_ledger import edit_ledger  # noqa: E402
from round_store import ledger_lock, plugin_version, read_input  # noqa: E402

OWNER_HEADING = "## Owner session"
OWNER_LINE = re.compile(r"^- ([^\s|=]+) \| ([^\s|=]+) \| (\S+)\s*$")
TEMPLATE = HERE.parent / "skills" / "interview" / "templates" / "checklist.md"


def ledger_skeleton(owner: str) -> str:
    """The sections every ledger starts with, from the checklist template: its version line,
    the owner line, the Steps block, and the Constraint ledger and register headings."""
    text: str = cast(str, read_input(TEMPLATE, "checklist template"))
    steps = re.search(r"^## Steps\n.*?(?=^## )", text, re.M | re.S)
    if not steps:
        sys.exit(f"{TEMPLATE}: no ## Steps section")
    return (
        "# Interview ledger\n\n"
        f"Planning version: {plugin_version() or 'unknown'}\n\n"
        f"{OWNER_HEADING}\n\n{owner}\n\n"
        f"{steps.group(0).rstrip()}\n\n"
        "## Constraint ledger\n\n## Open-question register\n"
    )


def owner_of(text: str) -> re.Match[str] | None:
    """The ledger's owner line, or None when it has no Owner session section."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.strip().lower() == OWNER_HEADING.lower():
            for nxt in lines[i + 1 :]:
                if nxt.startswith("## "):
                    return None
                m = OWNER_LINE.match(nxt.strip())
                if m:
                    return m
    return None


def with_owner(text: str, owner: str) -> str:
    """`text` with its owner line set to `owner`, adding the section after the version line,
    else after the `# ` title, else at the top."""
    lines = text.splitlines(keepends=True)
    eol = "\r\n" if "\r\n" in text else "\n"
    for i, line in enumerate(lines):
        if line.strip().lower() == OWNER_HEADING.lower():
            for j in range(i + 1, len(lines)):
                if lines[j].startswith("## "):
                    break
                if OWNER_LINE.match(lines[j].strip()):
                    lines[j] = owner + eol
                    return "".join(lines)
            lines.insert(i + 1, eol + owner + eol)
            return "".join(lines)
    after = [
        next((i + 1 for i, x in enumerate(lines) if x.startswith(p)), None)
        for p in ("Planning version:", "# ")
    ]
    at = next((i for i in after if i is not None), 0)
    section = [OWNER_HEADING + eol, eol, owner + eol]
    lines[at:at] = [eol, *section] if at else [*section, eol]
    return "".join(lines)


def create_whole(path: Path, text: str) -> bool:
    """Create `path` holding `text`, or return False when it exists. The text is written to a
    sibling temp file and hard-linked into place, so no reader ever sees the file partly written;
    a filesystem without hard links gets an exclusive create instead."""
    tmp = path.with_name(f".{path.name}.{secrets.token_hex(4)}.tmp")
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with tmp.open("w", encoding="utf-8", newline="") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.link(tmp, path)
    except FileExistsError:
        return False
    except OSError:
        return create_exclusive(path, text)
    else:
        return True
    finally:
        with contextlib.suppress(FileNotFoundError):
            tmp.unlink()


def create_exclusive(path: Path, text: str) -> bool:
    """Create `path` holding `text` under the ledger lock, so a racing claim never reads it half
    written; a failed write removes the file."""
    with ledger_lock(path):
        try:
            fd = os.open(
                path, os.O_CREAT | os.O_EXCL | os.O_WRONLY | getattr(os, "O_BINARY", 0)
            )
        except FileExistsError:
            return False
        try:
            with os.fdopen(fd, "wb") as f:
                f.write(text.encode("utf-8"))
                f.flush()
                os.fsync(f.fileno())
        except BaseException:
            path.unlink(missing_ok=True)
            raise
        return True


def cmd_init(_d: Path | None, a: Any) -> None:
    if not re.fullmatch(r"[^\s|=]+", a.session):
        print(
            "refused: --session must be one token with no spaces, | or =",
            file=sys.stderr,
        )
        sys.exit(2)
    path = Path(a.ledger)
    host = re.sub(r"[^A-Za-z0-9._-]", "-", platform.node()) or "unknown-host"
    started = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    owner = f"- {host} | {a.session} | {started}"
    try:
        skeleton = ledger_skeleton(owner)
        while not create_whole(path, skeleton):
            with ledger_lock(path):
                if path.is_symlink() or path.exists():
                    claim_existing(path, a, host, owner)
                    return
        print(f"created {path}; owner {host} | {a.session}")
    except (OSError, SystemExit) as e:
        if isinstance(e, SystemExit) and not isinstance(e.code, str):
            raise
        print(
            e.code if isinstance(e, SystemExit) else f"init failed: {e}",
            file=sys.stderr,
        )
        sys.exit(2)


def claim_existing(path: Path, a: Any, host: str, owner: str) -> None:
    if path.is_symlink():
        sys.exit(f"refused: {path} is a symlink; init claims only a regular file")
    text: str = cast(str, read_input(path, "ledger", newline=""))
    m = owner_of(text)
    if m and m.group(2) == a.session:
        print(f"owned by this session ({m.group(1)} | {m.group(2)})")
        return
    if m and not a.takeover:
        age = int((time.time() - path.stat().st_mtime) // 60)
        same = "yes" if m.group(1) == host else "no"
        print(
            f"owner={m.group(1)}|{m.group(2)}|{m.group(3)} same-host={same} age-min={age}"
        )
        sys.exit(1)
    a.qid = "owner session"

    def claim(t: str, _where: str) -> str:
        current = owner_of(t)
        if not a.takeover and current and current.group(2) != a.session:
            same = "yes" if current.group(1) == host else "no"
            print(
                f"owner={current.group(1)}|{current.group(2)}|{current.group(3)} same-host={same} "
                f"age-min={int((time.time() - path.stat().st_mtime) // 60)}"
            )
            sys.exit(1)
        return with_owner(t, owner)

    edit_ledger(a, claim)
    if m:
        print(f"previous owner {m.group(1)} | {m.group(2)} | {m.group(3)}")
