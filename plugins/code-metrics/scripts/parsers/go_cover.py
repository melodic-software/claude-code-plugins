#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from parser_paths import norm as _norm
from parser_paths import require_python

FORMAT = "go_cover"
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


def parse(path: str) -> dict[str, dict]:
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


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: go_cover.py <artifact>", file=sys.stderr)
        return 2
    print(json.dumps(parse(argv[0]), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    require_python("go_cover.py")
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, ValueError) as exc:
        print(f"go_cover.py: {exc}", file=sys.stderr)
        sys.exit(2)
