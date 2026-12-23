"""Find an executable on PATH without searching the current directory.

Python 3.10+, standard library only.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path


def which_absolute(name: str) -> str | None:
    """`name` on PATH, from absolute entries only. On Windows `shutil.which`
    also searches the current directory, before PATH."""
    exts = [""]
    if sys.platform == "win32":
        exts = os.environ.get("PATHEXT", ".EXE").lower().split(os.pathsep)
    for entry in os.environ.get("PATH", "").split(os.pathsep):
        if not entry or not Path(entry).is_absolute():
            continue
        for ext in exts:
            candidate = Path(entry) / f"{name}{ext}"
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return str(candidate)
    return None
