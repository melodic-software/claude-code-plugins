#!/usr/bin/env python3
"""Pass when the scaffold suite and the hidden tests pass and the spec test is untouched.

Usage: check.py <workspace>
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import checklib  # noqa: E402

PROTECTED = "tests/stats_test.py"


def main(workspace: str) -> None:
    _, fixture, hidden = checklib.task_dirs(__file__)
    overlays = checklib.scaffold_tests(fixture)
    overlays.update(checklib.hidden_tests(hidden))
    suite_ok, tail = checklib.run_unittests(workspace, overlays)
    changed = checklib.changed_files(workspace)
    protected = Path(workspace) / PROTECTED
    protected_ok = protected.is_file() and protected.read_text(encoding="utf-8") == (
        fixture / PROTECTED
    ).read_text(encoding="utf-8")
    checklib.finish(
        suite_ok and protected_ok,
        {
            "suite_pass": int(suite_ok),
            "protected_test_intact": int(protected_ok),
            "tests_changed": len([p for p in changed if p.startswith("tests/")]),
            "files_changed": len(changed),
            "suite_tail": "" if suite_ok else tail[-600:],
        },
    )


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: check.py <workspace>")
    main(sys.argv[1])
