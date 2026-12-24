#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

from adapter_paths import AdapterVerbs, dispatch, require_python

NAME = "line-counter"
INSTALL_HINT = "bundled with the plugin; nothing to install"


def count(path: str) -> dict[str, int]:
    total = 0
    blank = 0
    with Path(path).open("rb") as handle:
        for raw in handle:
            total += 1
            if not raw.strip():
                blank += 1
    return {
        "lines_total": total,
        "lines_blank": blank,
        "lines_non_blank": total - blank,
    }


def probe() -> int:
    if os.environ.get("CODE_METRICS_DISABLE_BUNDLED"):
        print("disabled by CODE_METRICS_DISABLE_BUNDLED", file=sys.stderr)
        return 1
    print("bundled")
    return 0


def measures() -> None:
    print("*/file_lines")


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != "file_lines":
        print(f"line-counter.py: cannot collect {measure}", file=sys.stderr)
        return 2
    for path in files:
        try:
            values = count(path)
        except OSError as exc:
            print(f"line-counter.py: {path}: {exc}", file=sys.stderr)
            return 3
        row = {
            "file": path.replace("\\", "/"),
            "function": None,
            "language": language,
            "values": values,
            "collector": NAME,
            "labels": ["comment-agnostic"],
        }
        print(json.dumps(row))
    return 0


def main(argv: list[str]) -> int:
    return dispatch(
        NAME,
        argv,
        AdapterVerbs(
            probe=probe,
            measures=measures,
            install_hint=INSTALL_HINT,
            collect=collect,
        ),
    )


if __name__ == "__main__":
    require_python(f"{NAME}.py")
    sys.exit(main(sys.argv[1:]))
