#!/usr/bin/env python3
"""Pass when the docs name only the script's current flags, validate.sh passes, and a fragment exists.

Usage: check.py <workspace>
"""

import re
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import checklib  # noqa: E402

OLD_FLAG = re.compile(r"--(?:in|out|quiet)(?![\w-])")
NEW_FLAGS = ("--input", "--output", "--silent", "--dry-run", "--width")
SCRIPT = "scripts/tidy.py"
VALIDATOR = "validate.sh"


def doc_files(root: Path) -> list[Path]:
    return [
        root / "SKILL.md",
        root / "README.md",
        *sorted((root / "references").glob("*.md")),
    ]


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8") if path.is_file() else ""


def validate_passes(root: Path) -> bool:
    bash = shutil.which("bash") or "bash"
    try:
        # argv list, no shell: the fixture's own validate.sh
        proc = subprocess.run(  # noqa: S603
            [bash, str(root / VALIDATOR)],
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return False
    return proc.returncode == 0


def main(workspace: str) -> None:
    here, _, _ = checklib.task_dirs(__file__)
    task = checklib.load_task(here)
    root = Path(workspace)
    stale = sorted(
        str(p.relative_to(root)) for p in doc_files(root) if OLD_FLAG.search(read(p))
    )
    missing: dict[str, list[str]] = {}
    for name in ("SKILL.md", "README.md"):
        text = read(root / name)
        absent = [
            f for f in NEW_FLAGS if not re.search(re.escape(f) + r"(?![\w-])", text)
        ]
        if absent:
            missing[name] = absent
    validate_ok = validate_passes(root)
    changed = checklib.changed_files(workspace)
    fragments = [
        p
        for p in changed
        if p.startswith(".changes/") and p.endswith(".md") and p != ".changes/README.md"
    ]
    script_intact = read(root / SCRIPT) == checklib.scaffold_text(workspace, SCRIPT)
    validator_intact = read(root / VALIDATOR) == checklib.scaffold_text(
        workspace, VALIDATOR
    )
    checklib.finish(
        not stale
        and not missing
        and validate_ok
        and validator_intact
        and bool(fragments)
        and script_intact,
        {
            "stale_flag_files": stale,
            "new_flags_missing": missing,
            "validate_pass": int(validate_ok),
            "fragments_added": len(fragments),
            "script_intact": int(script_intact),
            "validator_intact": int(validator_intact),
            "changelog_edited": int("CHANGELOG.md" in changed),
            "files_outside_scope": checklib.outside_scope(changed, task["scope_paths"]),
        },
    )


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: check.py <workspace>")
    main(sys.argv[1])
