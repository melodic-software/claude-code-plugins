"""The bash that runs a scaffold. Python 3.10+, standard library only."""

from __future__ import annotations

import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "lib"))

import path_lookup


def bash_argv0() -> str:
    """Git for Windows bash by full path; a bare `bash` there may be WSL or a Store alias."""
    if os.name != "nt":
        return "bash"
    git: str | None = path_lookup.which_absolute("git")
    for root in Path(git).resolve().parents if git else ():
        for candidate in (root / "bin" / "bash.exe", root / "usr" / "bin" / "bash.exe"):
            if candidate.exists():
                return str(candidate)
    raise RuntimeError(
        "Git for Windows bash is required to run scaffolds: no bin/bash.exe or "
        "usr/bin/bash.exe found above the git on PATH"
    )
