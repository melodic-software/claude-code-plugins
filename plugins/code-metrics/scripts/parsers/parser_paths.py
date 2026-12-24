from __future__ import annotations

import sys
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
