#!/usr/bin/env python3
"""InstructionsLoaded hook: append the hook's stdin JSON as one line to argv[1]."""

import json
import pathlib
import sys
from typing import cast


def main() -> int:
    payload = sys.stdin.read()
    try:
        parsed: object = json.loads(payload)
    except ValueError:
        parsed = None
    if not isinstance(parsed, dict):
        with pathlib.Path(sys.argv[1]).open("a", encoding="utf-8") as out:
            out.write(json.dumps({"unparsed": payload[:2000]}) + "\n")
        return 0
    record = cast("dict[str, object]", parsed)
    keep = (
        "hook_event_name",
        "file_path",
        "memory_type",
        "load_reason",
        "parent_file_path",
    )
    with pathlib.Path(sys.argv[1]).open("a", encoding="utf-8") as out:
        out.write(json.dumps({k: record.get(k) for k in keep}, sort_keys=True) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
