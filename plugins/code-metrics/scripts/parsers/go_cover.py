#!/usr/bin/env python3
from __future__ import annotations

import re
from pathlib import Path
from typing import Any

from parser_paths import norm as _norm
from parser_paths import run_cli

BLOCK = re.compile(
    r"^(?P<file>.+):(?P<start>\d+)\.(?P<start_col>\d+),"
    r"(?P<end>\d+)\.(?P<end_col>\d+) (?P<statements>\d+) (?P<count>\d+)$"
)


def _statements(per_file: dict[tuple[int, int, int, int], list[int]]) -> dict:
    return {
        "total": sum(weight for weight, _ in per_file.values()),
        "hit": sum(weight for weight, count in per_file.values() if count > 0),
        "blocks": {
            f"{key[0]}.{key[1]},{key[2]}.{key[3]}": {
                "statements": weight,
                "count": count,
            }
            for key, (weight, count) in sorted(per_file.items())
        },
    }


def parse(path: str) -> dict[str, dict[str, Any]]:
    blocks: dict[str, dict[tuple[int, int, int, int], list[int]]] = {}
    seen_mode = False
    with Path(path).open(encoding="utf-8", errors="replace") as handle:
        for raw in handle:
            line = raw.strip()
            if not line:
                continue
            if not seen_mode and line.startswith("mode:"):
                seen_mode = True
                continue
            match = BLOCK.match(line)
            if not match:
                continue
            key = tuple(map(int, match.group("start", "start_col", "end", "end_col")))
            statements = int(match.group("statements"))
            count = int(match.group("count"))
            per_file = blocks.setdefault(_norm(match.group("file")), {})
            record = per_file.setdefault(key, [statements, count])
            record[0] = max(record[0], statements)
            record[1] = max(record[1], count)
    if not seen_mode:
        raise ValueError("not a Go cover profile (no `mode:` header)")
    return {
        name: {"lines": {}, "functions": None, "statements": _statements(per_file)}
        for name, per_file in blocks.items()
    }


if __name__ == "__main__":
    run_cli("go_cover.py", parse, ValueError)
