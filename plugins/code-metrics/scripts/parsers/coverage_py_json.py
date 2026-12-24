#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from parser_paths import by_start_line, run_cli
from parser_paths import norm as _norm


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


def parse(path: str) -> dict[str, dict[str, Any]]:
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
                key=by_start_line,
            )
        files[_norm(name)] = section
    return files


if __name__ == "__main__":
    run_cli("coverage_py_json.py", parse, ValueError)
