from __future__ import annotations

import json
import sys
from collections.abc import Callable
from typing import Any

MIN_PYTHON = (3, 10)


def require_python(script: str) -> None:
    if sys.version_info < MIN_PYTHON:
        print(
            f"{script} needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)


def norm(path: str) -> str:
    path = path.strip().replace("\\", "/")
    while path.startswith("./"):
        path = path[2:]
    return path


def to_int(text: Any) -> int | None:
    if text is None:
        return None
    try:
        return int(str(text).strip())
    except ValueError:
        return None


def by_start_line(function: dict[str, Any]) -> tuple[bool, int]:
    return function["start_line"] is None, function["start_line"] or 0


def run_cli(
    script: str,
    parse: Callable[[str], dict[str, dict[str, Any]]],
    *errors: type[Exception],
) -> None:
    require_python(script)
    if len(sys.argv) != 2:
        print(f"usage: {script} <artifact>", file=sys.stderr)
        sys.exit(2)
    try:
        print(json.dumps(parse(sys.argv[1]), indent=2, sort_keys=True))
    except (OSError, *errors) as exc:
        print(f"{script}: {exc}", file=sys.stderr)
        sys.exit(2)
