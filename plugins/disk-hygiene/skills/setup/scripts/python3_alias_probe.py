#!/usr/bin/env python3
"""Detect whether ``python3`` on ``PATH`` is a Windows Store App-Execution-Alias stub.

``python3`` is the first rung of the interpreter ladder every disk-hygiene guard
surface walks through ``hooks/run-python-hook.sh``. On stock Windows,
``%LOCALAPPDATA%\\Microsoft\\WindowsApps\\python3.exe`` is an *App Execution Alias*
— a zero-length reparse-point stub that opens the Microsoft Store (or exits without
running anything) instead of launching an interpreter. The launcher skips the
stub and falls through to ``python``, then ``py -3``, so a stub alone is not a
launch failure. It is still reported, because the aliases ship as a pair and
``py`` exists only where real Python is installed, so a stubbed ``python3``
usually means the whole ladder resolves nothing, and a hook that fails to launch
blocks nothing: the guard emits neither exit code 2 nor a ``deny`` permission
decision — the only two ways a PreToolUse hook blocks a tool call — and Claude
Code lets the destructive Bash/PowerShell command proceed UNGUARDED. A naive
``python3 --version`` probe does not surface this cleanly:
it pops the Store or hangs. This probe therefore *inspects* the resolution instead
of executing it.

It classifies what the name ``python3`` resolves to — deliberately ``python3`` and
not ``python``/``py``, because that is the rung the launcher tries first. The
portable, testable stub signal is: the resolved path has a ``WindowsApps`` path
component AND the file is zero length. A real interpreter — including the Microsoft
Store's genuine Python, which lives under a versioned
``WindowsApps\\PythonSoftwareFoundation.Python.3.x_...\\`` subdirectory — has a
non-zero size and is reported ``ok``. On Windows the stubs additionally carry the
``FILE_ATTRIBUTE_REPARSE_POINT`` attribute (tag ``IO_REPARSE_TAG_APPEXECLINK``);
that is reported as corroborating evidence but is not the cross-platform verdict.

Report-only: exit code is always 0 and the single-line JSON on stdout is the whole
contract. ``--path`` overrides resolution to inspect a specific file (used by the
test suite and available when the caller has already resolved ``python3``).
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path
from typing import NamedTuple

_NAME = "python3"
_WINDOWSAPPS_COMPONENT = "windowsapps"
_FILE_ATTRIBUTE_REPARSE_POINT = 0x400


def _under_windowsapps(path: Path) -> bool:
    return any(part.lower() == _WINDOWSAPPS_COMPONENT for part in path.parts)


def _is_reparse_point(st: object) -> bool | None:
    attributes = getattr(st, "st_file_attributes", None)
    if attributes is None:
        return None
    return bool(attributes & _FILE_ATTRIBUTE_REPARSE_POINT)


class _ProbeReport(NamedTuple):
    verdict: str
    resolved_path: Path | None
    size: int | None
    windowsapps: bool
    reparse_point: bool | None
    detail: str


def _report(spec: _ProbeReport) -> dict[str, object]:
    return {
        "verdict": spec.verdict,
        "name": _NAME,
        "resolved_path": str(spec.resolved_path)
        if spec.resolved_path is not None
        else None,
        "size": spec.size,
        "windowsapps": spec.windowsapps,
        "reparse_point": spec.reparse_point,
        "detail": spec.detail,
    }


def classify(path: Path | None) -> dict[str, object]:
    if path is None:
        return _report(
            _ProbeReport(
                verdict="not-found",
                resolved_path=None,
                size=None,
                windowsapps=False,
                reparse_point=None,
                detail=(
                    f"{_NAME} does not resolve on PATH. This is a distinct prerequisite gap "
                    "from the Store alias stub; install Python and ensure a real interpreter "
                    "answers to the name the guard launches."
                ),
            )
        )

    windowsapps = _under_windowsapps(path)
    try:
        st = path.stat()
    except OSError as exc:
        if windowsapps:
            detail = (
                f"{_NAME} resolves under WindowsApps ({path}) but its size could not "
                f"be read ({exc}); this is consistent with a broken App Execution "
                "Alias stub. Verify manually and disable the alias if it is not a real "
                "interpreter."
            )
        else:
            detail = (
                f"{_NAME} resolves to {path} but its size could not be read ({exc}); "
                "assuming nothing. Verify the interpreter manually."
            )
        return _report(
            _ProbeReport(
                verdict="indeterminate",
                resolved_path=path,
                size=None,
                windowsapps=windowsapps,
                reparse_point=None,
                detail=detail,
            )
        )

    size = st.st_size
    reparse_point = _is_reparse_point(st)

    if windowsapps and size == 0:
        return _report(
            _ProbeReport(
                verdict="store-alias-stub",
                resolved_path=path,
                size=size,
                windowsapps=True,
                reparse_point=reparse_point,
                detail=(
                    f"{_NAME} resolves to a zero-length WindowsApps App Execution Alias stub "
                    f"({path}). It opens the Microsoft Store instead of running an interpreter, so the "
                    "guard's launcher skips this rung and falls through to `python`, then `py -3`. "
                    "This verdict describes the first rung only — it is not the setup verdict: only "
                    "where the whole ladder is exhausted can the guard not run, and there the launcher "
                    "denies `hygiene.py` commands. Where a later rung "
                    "resolves a supported interpreter the install is healthy, and the residual is that "
                    "a bare `python3` typed by hand still opens the Store. To clear that: disable the "
                    "`python3` App execution alias (Settings > Apps > Advanced app settings > App "
                    "execution aliases) or install real Python ahead of WindowsApps on PATH."
                ),
            )
        )

    return _report(
        _ProbeReport(
            verdict="ok",
            resolved_path=path,
            size=size,
            windowsapps=windowsapps,
            reparse_point=reparse_point,
            detail=(
                f"{_NAME} resolves to a real {size}-byte executable ({path}); it is not the "
                "WindowsApps alias stub."
            ),
        )
    )


def resolve() -> Path | None:
    found = shutil.which(_NAME)
    return Path(found) if found else None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--path",
        help=f"inspect this specific path instead of resolving {_NAME} on PATH",
    )
    args = parser.parse_args(argv)
    path = Path(args.path) if args.path else resolve()
    print(json.dumps(classify(path)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
