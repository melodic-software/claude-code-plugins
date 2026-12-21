"""Citation linking, show, and measures commands for saved interview round files."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path
from typing import Any, cast
from urllib.parse import quote

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import exporters as _exporters  # noqa: E402
from round_render import (  # noqa: E402
    FenceState,
    eol_of,
    fence_step,
    read_round,
    render_round,
    write_raw,
)
from round_store import read_input  # noqa: E402

exporters: Any = _exporters

LINK_FORMS = ("plain", "vscode", "file")
CITATION = re.compile(
    r"\((?P<path>[^()\s`]*[A-Za-z][^()\s`]*):"
    r"(?P<lines>(?P<first>[0-9]+)(?:-[0-9]+)?(?:, [0-9]+(?:-[0-9]+)?)*)\)"
    r"(?P<alts> \(or: [^()]*\))?$"
)
ROUND_FILE = re.compile(r"^round-([1-9][0-9]*)\.md$")
LOOKUP = re.compile(
    r"(?<![\w/.])/[a-z0-9-]+:[a-z0-9-]+\b|\blook(?:ups?|ed up)\b", re.IGNORECASE
)


def repo_top(folder: Path) -> Path | None:
    """The repository top `git rev-parse --show-toplevel` names for `folder`, else None."""
    git = shutil.which("git") or "git"
    try:
        r = subprocess.run(  # noqa: S603
            [git, "-C", str(folder), "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    top = r.stdout.strip()
    return Path(top) if r.returncode == 0 and top else None


def link_path(path: str, lines: str, target: str) -> str:
    return f"[{Path(path).name}:{lines}]({target})"


def plain_link(path: str, lines: str, _first: str, _abs_path: str) -> str:
    return f"{Path(path).name}:{lines}"


def vscode_link(path: str, lines: str, first: str, abs_path: str) -> str:
    distro = os.environ.get("WSL_DISTRO_NAME")
    where = f"vscode-remote/wsl+{quote(distro)}" if distro else "file"
    return link_path(path, lines, f"vscode://{where}/{abs_path}:{first}")


def file_link(path: str, lines: str, _first: str, abs_path: str) -> str:
    return link_path(path, lines, f"file:///{abs_path}")


LINK_FORMATTERS: dict[str, Callable[[str, str, str, str], str]] = {
    "plain": plain_link,
    "vscode": vscode_link,
    "file": file_link,
}


def link_citations(text: str, form: str, round_file: str | Path) -> str:
    """`text` with each citation label `(path:line)` that ends a line, or comes just before a
    lightning answer line's closing `(or: ...)`, outside fences, printed
    in `form`: a relative path resolves against the round file's repository top, else its
    folder."""
    fmt = LINK_FORMATTERS[form]
    base: Path | None = None
    out: list[str] = []
    fence: FenceState = None
    for line in text.splitlines(keepends=True):
        bare = line.rstrip("\r\n")
        fence, fenced = fence_step(fence, bare)
        m = None if fenced else CITATION.search(bare)
        path = m.group("path") if m else None
        if m is None or not path or "://" in path or not ("." in path or "/" in path):
            out.append(line)
            continue
        abs_path = ""
        if form != "plain":
            if base is None:
                folder = Path(round_file).resolve().parent
                base = repo_top(folder) or folder
            abs_path = quote((base / path).resolve().as_posix().lstrip("/"), safe="/:")
        label = fmt(path, m.group("lines"), m.group("first"), abs_path)
        out.append(f"{bare[: m.start()]}({label}){m.group('alts') or ''}{eol_of(line)}")
    return "".join(out)


def cmd_show(_d: Path | None, a: Any) -> None:
    text = render_round(read_round(a.round_file), a.level, a.round_file)
    write_raw(link_citations(text, a.links, a.round_file))


def shown_rounds(rounds_dir: str | Path) -> dict[int, Path]:
    try:
        entries = list(Path(rounds_dir).iterdir())
    except OSError as e:
        sys.exit(f"refused: cannot read --rounds-dir {rounds_dir}: {e}")
    return {
        int(m.group(1)): entry
        for entry in entries
        if (m := ROUND_FILE.match(entry.name))
    }


def cmd_measures(_d: Path | None, a: Any) -> None:
    text = read_input(a.ledger, "ledger")
    exporters.check_ledger(text, a.ledger)
    counts = sorted(
        len(render_round(read_round(path), a.level, path).splitlines())
        for path in shown_rounds(a.rounds_dir).values()
    )
    mid = len(counts) // 2
    if not counts:
        median = "0"
    elif len(counts) % 2:
        median = str(counts[mid])
    else:
        total = counts[mid - 1] + counts[mid]
        median = str(total // 2) if total % 2 == 0 else f"{total / 2:.1f}"
    reopened: list[tuple[Any, Any, Any, str]] = cast(
        list[tuple[Any, Any, Any, str]], exporters.reopened_entries(text)
    )
    facts = [fact for _, _, _, fact in reopened]
    after = sum(bool(LOOKUP.search(f)) for f in facts)
    print(
        f"rounds={len(counts)} median_lines={median} reopened={len(facts)} "
        f"after_lookup={after}"
    )
