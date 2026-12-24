#!/usr/bin/env python3
from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

from parser_paths import norm as _norm
from parser_paths import require_python

FORMAT = "coverage_py_json"


def _lines(region: dict[str, Any]) -> dict[int, int]:
    out: dict[int, int] = {}
    for line in region.get("missing_lines") or []:
        if isinstance(line, int):
            out[line] = 0
    for line in region.get("executed_lines") or []:
        if isinstance(line, int):
            out[line] = 1
    return out


def _function(name: str, region: dict[str, Any]) -> dict[str, Any]:
    lines = _lines(region)
    return {
        "name": name,
        "start_line": min(lines) if lines else None,
        "end_line": max(lines) if lines else None,
        "hit": int(any(lines.values())) if lines else None,
        "lines": lines or None,
    }


def parse(path: str) -> dict[str, dict]:
    with Path(path).open(encoding="utf-8") as handle:
        document = json.load(handle)
    if not isinstance(document, dict) or not isinstance(document.get("files"), dict):
        raise ValueError("not a coverage.py JSON report (no `files` mapping)")
    files: dict[str, dict] = {}
    for name, entry in document["files"].items():
        if not isinstance(entry, dict):
            continue
        section: dict[str, Any] = {"lines": _lines(entry), "functions": None}
        regions = entry.get("functions")
        if isinstance(regions, dict):
            section["functions"] = sorted(
                (
                    _function(function_name, region)
                    for function_name, region in regions.items()
                    if isinstance(region, dict)
                ),
                key=lambda f: (f["start_line"] is None, f["start_line"] or 0),
            )
        files[_norm(name)] = section
    return files


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: coverage_py_json.py <artifact>", file=sys.stderr)
        return 2
    print(json.dumps(parse(argv[0]), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    require_python("coverage_py_json.py")
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, ValueError) as exc:
        print(f"coverage_py_json.py: {exc}", file=sys.stderr)
        sys.exit(2)
