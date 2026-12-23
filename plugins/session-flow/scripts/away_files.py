"""The files-written scan behind the away report's Files written block.

`scan_files` walks the watched folders for files modified during the absence, skipping dot
entries, the run's own roots and every git repository or worktree, within the time budget the caller passes.
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import contextlib
import os
import time
from pathlib import Path
from typing import NamedTuple


class FileScan(NamedTuple):
    files: list[str]
    complete: bool


def _lexists(path: Path) -> bool:
    return path.is_symlink() or path.exists()


def _pruned(dirpath: str, name: str, prune: set[str]) -> bool:
    path = Path(dirpath) / name
    return name.startswith(".") or str(path) in prune or _lexists(path / ".git")


def scan_files(
    watched: list[str], since: float, prune: set[str], budget: float
) -> FileScan:
    deadline = time.monotonic() + budget
    found = []
    for folder in watched:
        top = Path(folder).resolve()
        if not top.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(top):
            if time.monotonic() > deadline:
                return FileScan(found, False)
            dirnames[:] = sorted(d for d in dirnames if not _pruned(dirpath, d, prune))
            for name in sorted(filenames):
                if name.startswith("."):
                    continue
                path = Path(dirpath) / name
                with contextlib.suppress(OSError):
                    if path.lstat().st_mtime >= since and path.is_file():
                        found.append(str(path))
    return FileScan(found, True)
