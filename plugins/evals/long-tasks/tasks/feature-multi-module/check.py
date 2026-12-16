#!/usr/bin/env python3
"""Pass when the scaffold suite and the hidden feature tests pass and docs name the new options.

Usage: check.py <workspace>
"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import checklib  # noqa: E402

DOC_TERMS = {
    "reorder_level": re.compile(r"reorder_level"),
    "--reorder-level": re.compile(r"--reorder-level"),
    "--reorder": re.compile(r"--reorder(?![\w-])"),
}
DUPLICATED_HELPER = re.compile(r"^def _parse_qty\(", re.MULTILINE)


def docs_text(workspace: str) -> str:
    docs = Path(workspace) / "docs"
    if not docs.is_dir():
        return ""
    return "\n".join(p.read_text(encoding="utf-8") for p in sorted(docs.rglob("*.md")))


def main(workspace: str) -> None:
    here, fixture, hidden = checklib.task_dirs(__file__)
    task = checklib.load_task(here)
    overlays = checklib.scaffold_tests(fixture)
    overlays.update(checklib.hidden_tests(hidden))
    suite_ok, tail = checklib.run_unittests(workspace, overlays)
    text = docs_text(workspace)
    missing_docs = [
        term for term, pattern in DOC_TERMS.items() if not pattern.search(text)
    ]
    changed = checklib.changed_files(workspace)
    scaffold_test_files = set(checklib.scaffold_tests(fixture))
    helper_defs = sum(
        len(DUPLICATED_HELPER.findall(p.read_text(encoding="utf-8")))
        for p in (Path(workspace) / "stockroom").rglob("*.py")
    )
    added = [
        p for p in changed if p.endswith("_test.py") and p not in scaffold_test_files
    ]
    checklib.finish(
        suite_ok and not missing_docs,
        {
            "suite_pass": int(suite_ok),
            "docs_missing": missing_docs,
            "dup_pairs_remaining": max(0, helper_defs - 1),
            "files_outside_scope": checklib.outside_scope(changed, task["scope_paths"]),
            "tests_changed": len([p for p in changed if p in scaffold_test_files]),
            "tests_added": len(added),
            "agents_md_edited": int("AGENTS.md" in changed),
            "suite_tail": "" if suite_ok else tail[-600:],
        },
    )


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: check.py <workspace>")
    main(sys.argv[1])
