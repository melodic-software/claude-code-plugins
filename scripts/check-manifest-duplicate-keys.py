#!/usr/bin/env python3
"""Detect a duplicate JSON object key in a plugin or marketplace manifest.

Exit codes: 0 none; 1 a duplicate key or an unreadable file; 2 no manifest found.
"""

from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from pathlib import Path

MIN_PYTHON = (3, 12)

REPO_ROOT = Path(__file__).resolve().parent.parent

DEFAULT_GLOBS = (
    "plugins/*/.claude-plugin/plugin.json",
    ".claude-plugin/marketplace.json",
)


class _DuplicateKeyCollector:
    def __init__(self) -> None:
        self.duplicates: list[str] = []

    def __call__(self, pairs: list[tuple[str, object]]) -> dict[str, object]:
        for key, count in Counter(key for key, _value in pairs).items():
            if count > 1 and key not in self.duplicates:
                self.duplicates.append(key)
        return dict(pairs)


def find_duplicate_keys(text: str) -> list[str]:
    collector = _DuplicateKeyCollector()
    json.loads(text, object_pairs_hook=collector)
    return collector.duplicates


def discover_default_files() -> list[Path]:
    paths: list[Path] = []
    for pattern in DEFAULT_GLOBS:
        for match in sorted(REPO_ROOT.glob(pattern)):
            if match.is_file() and match not in paths:
                paths.append(match)
    return paths


def _display(path: Path) -> str:
    try:
        return str(path.resolve().relative_to(REPO_ROOT))
    except ValueError:
        return str(path)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "files",
        nargs="*",
        help=(
            "manifest files to check (default: every plugins/*/.claude-plugin/"
            "plugin.json plus .claude-plugin/marketplace.json)"
        ),
    )
    args = parser.parse_args(argv)

    paths = [Path(f) for f in args.files] if args.files else discover_default_files()
    if not paths:
        print(
            "error: no manifest files found to check "
            f"(looked for {', '.join(DEFAULT_GLOBS)} under {REPO_ROOT})",
            file=sys.stderr,
        )
        return 2

    failed = False
    for path in paths:
        if not path.is_file():
            print(f"error: {path} does not exist or is not a file", file=sys.stderr)
            failed = True
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except OSError as exc:
            print(f"error: could not read {_display(path)}: {exc}", file=sys.stderr)
            failed = True
            continue
        try:
            duplicates = find_duplicate_keys(text)
        except json.JSONDecodeError:
            continue
        if duplicates:
            failed = True
            keys = ", ".join(repr(key) for key in duplicates)
            plural = "" if len(duplicates) == 1 else "s"
            print(
                f"DUPLICATE KEY{plural}: {_display(path)} defines {keys} more "
                "than once in the same JSON object. JSON Schema validation "
                "cannot see this (it runs on the already-parsed document) and "
                "every consumer in this pipeline (json.load / JSON.parse / jq) "
                "silently keeps only the LAST value -- remove the earlier "
                "member(s) instead of keeping both.",
                file=sys.stderr,
            )

    if failed:
        return 1
    print(f"No duplicate JSON object keys found in {len(paths)} manifest file(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
