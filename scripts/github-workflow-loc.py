#!/usr/bin/env python3
"""Count lines across the GitHub Actions workflows and composite actions this repository owns.

    github-workflow-loc.py

Run from the repository root. Prints one line:
`workflows=<n> actions=<n> total=<n>`, which `.performance/ratchets.json` reads
to freeze `.github/workflows/` and `.github/actions/` YAML size against growth.
A file the standards sync writes is not counted: only standards can shorten it.

Exit 0 with the line printed; 2 when the tracked or synced paths cannot be listed
or no workflow YAML is in scope, because a zero-file count would pass any ceiling.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

MIN_PYTHON = (3, 11)
WORKFLOW_SUFFIXES = (".yml", ".yaml")
ACTION_FILENAMES = ("action.yml", "action.yaml")
SYNCED_PATHS_SCRIPT = Path(__file__).resolve().parent / "list-standards-synced-paths.sh"


def fail(message: str) -> int:
    """Print an error message to stderr and return exit code 2."""
    print(f"github-workflow-loc: {message}", file=sys.stderr)
    return 2


def is_workflow_path(rel: str) -> bool:
    """Return True when `rel` is a top-level file under `.github/workflows/`."""
    parts = rel.split("/")
    return (
        len(parts) == 3
        and parts[0] == ".github"
        and parts[1] == "workflows"
        and parts[2].endswith(WORKFLOW_SUFFIXES)
    )


def is_action_path(rel: str) -> bool:
    """Return True when `rel` is an `action.yml` or `action.yaml` under `.github/actions/`."""
    parts = rel.split("/")
    return (
        len(parts) >= 3
        and parts[0] == ".github"
        and parts[1] == "actions"
        and "fixtures" not in parts[2:-1]
        and parts[-1] in ACTION_FILENAMES
    )


def count_lines(path: Path) -> int:
    """Count lines in `path` using str.splitlines() semantics."""
    return len(path.read_text(encoding="utf-8", errors="replace").splitlines())


def output_of(program: str, *args: str) -> str:
    done = subprocess.run(  # noqa: S603  # fixed git ls-files and repo-owned script calls
        [shutil.which(program) or program, *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if done.returncode != 0:
        raise RuntimeError(f"{program} {' '.join(args)}: {done.stderr.strip()}")
    return done.stdout


def measure_root(root: Path) -> tuple[int, int]:
    """Return `(workflow_loc, action_loc)` across tracked files under `root`."""
    tracked = output_of(
        "git",
        "-C",
        str(root),
        "ls-files",
        "-z",
        "--",
        ".github/workflows",
        ".github/actions",
    ).split("\0")
    synced = set(output_of("bash", str(SYNCED_PATHS_SCRIPT)).splitlines())

    workflow_loc = 0
    action_loc = 0
    workflow_files = 0
    for rel in sorted(p for p in tracked if p and p not in synced):
        target = root / rel
        if not target.is_file():
            continue
        if is_workflow_path(rel):
            workflow_files += 1
            workflow_loc += count_lines(target)
        elif is_action_path(rel):
            action_loc += count_lines(target)

    if workflow_files == 0:
        raise ValueError("no workflow YAML file in scope.")
    return workflow_loc, action_loc


def main() -> int:
    """Entrypoint for the GitHub workflow/action LOC counter."""
    try:
        workflows, actions = measure_root(Path.cwd())
    except (OSError, RuntimeError, ValueError) as error:
        return fail(str(error))
    print(f"workflows={workflows} actions={actions} total={workflows + actions}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
