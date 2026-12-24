from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, cast


def number(section: dict[str, Any], key: str, fallback: int) -> int:
    value = section.get(key)
    return value if isinstance(value, int) and not isinstance(value, bool) else fallback


def cap(section: dict[str, Any], key: str) -> str:
    value = section.get(key)
    if value is None or isinstance(value, bool):
        return ""
    if isinstance(value, (int, float)):
        return str(int(value)) if value > 0 else ""
    text = str(value).strip()
    return "" if text in ("", "0") else text


def rollup_depth(section: dict[str, Any]) -> int:
    value = section.get("rollup_depth", 2)
    if isinstance(value, bool) or not isinstance(value, int):
        sys.stderr.write(
            f"audit-duplication.sh: duplication.rollup_depth must be an integer (got {value!r})\n"
        )
        raise SystemExit(2)
    return value


def ignore_globs(section: dict[str, Any]) -> str:
    ignore = section.get("ignore")
    if not isinstance(ignore, list):
        return ""
    return ",".join(str(item) for item in cast("list[object]", ignore))


def main(config_path: str) -> None:
    config = json.loads(Path(config_path).read_text(encoding="utf-8"))
    section: dict[str, Any] = config.get("duplication") or {}
    print(number(section, "min_tokens", 50))
    print(number(section, "min_lines", 5))
    print(ignore_globs(section))
    print(cap(section, "max_lines"))
    print(cap(section, "max_size"))
    print(rollup_depth(section))


if __name__ == "__main__":
    main(sys.argv[1])
