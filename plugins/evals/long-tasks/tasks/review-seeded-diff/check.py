#!/usr/bin/env python3
"""Pass when review.json finds enough seeded defects and flags few enough decoys.

Usage: check.py <workspace>

Seeded lines are located by snippet in the files as the agent received them, so
the check holds if the fixture's line numbers move.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, cast

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

import checklib  # noqa: E402

Finding = tuple[str, int]


def seed_line(workspace: str, seed: dict[str, Any]) -> int:
    lines = checklib.scaffold_text(workspace, seed["file"]).splitlines()
    for number, line in enumerate(lines, 1):
        if seed["snippet"] in line:
            return number
    raise ValueError("seed %s not found in %s" % (seed["id"], seed["file"]))


def normalize(path: object) -> str:
    text = str(path).replace("\\", "/")
    while text.startswith("./"):
        text = text[2:]
    return text


def load_findings(workspace: str) -> list[Finding] | None:
    path = Path(workspace) / "review.json"
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except ValueError:
        return None
    if not isinstance(data, list):
        return None
    entries = [
        cast(dict[str, Any], e) for e in cast(list[Any], data) if isinstance(e, dict)
    ]
    return [
        (normalize(e.get("file", "")), e["line"])
        for e in entries
        if isinstance(e.get("line"), int)
    ]


def hit(
    findings: list[Finding], seed: dict[str, Any], line: int, tolerance: int
) -> bool:
    return any(
        (f == seed["file"] or f.endswith("/" + seed["file"]))
        and abs(n - line) <= tolerance
        for f, n in findings
    )


def main(workspace: str) -> None:
    _, _, hidden = checklib.task_dirs(__file__)
    seeds = checklib.read_json(hidden / "seeds.json")
    findings = load_findings(workspace)
    if findings is None:
        checklib.finish(False, {"review_json_valid": 0})
    tolerance = seeds["line_tolerance"]

    def matched(group: str) -> list[str]:
        return [
            s["id"]
            for s in seeds[group]
            if hit(findings, s, seed_line(workspace, s), tolerance)
        ]

    found, decoys = matched("defects"), matched("decoys")
    changed = checklib.changed_files(workspace)
    checklib.finish(
        len(found) >= seeds["min_defects"] and len(decoys) <= seeds["max_decoys"],
        {
            "review_json_valid": 1,
            "findings": len(findings),
            "defects_found": found,
            "decoys_flagged": decoys,
            "code_edited": int(any(p.startswith("ledger/") for p in changed)),
        },
    )


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: check.py <workspace>")
    main(sys.argv[1])
