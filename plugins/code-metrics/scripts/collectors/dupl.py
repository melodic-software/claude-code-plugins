#!/usr/bin/env python3
from __future__ import annotations

import re
import shutil
import sys

from adapter_paths import (
    UNKNOWN_VERSION,
    AdapterVerbs,
    argv_path,
    dispatch,
    dup_min_lines,
    dup_min_tokens,
    emit_rows,
    int_or_none,
    relative_to_cwd,
    require_python,
    run_captured,
)

NAME = "dupl"
LANGUAGE = "go"
GROUP_RE = re.compile(r"^found\s+\d+\s+clones:")
INSTANCE_RE = re.compile(r"^\s+(?P<file>.+):(?P<start>\d+),(?P<end>\d+)\s*$")


def probe() -> int:
    if not shutil.which(NAME):
        print("dupl not on PATH", file=sys.stderr)
        return 1
    print(UNKNOWN_VERSION)
    return 0


def _row(instances: list[dict], language: str) -> dict:
    start, end = instances[0]["start_line"], instances[0]["end_line"]
    lines = end - start + 1 if start is not None and end is not None else None
    return {
        "file": None,
        "function": None,
        "language": language,
        "instances": instances,
        "values": {"lines": lines, "tokens": None},
        "collector": NAME,
        "labels": ["suffix-tree", "no token count reported"],
    }


def translate(raw: str, language: str, min_lines: int) -> list[dict]:
    rows: list[dict] = []
    instances: list[dict] = []

    def close() -> None:
        if len(instances) < 2:
            return
        row = _row(instances, language)
        lines = row["values"]["lines"]
        if lines is None or lines >= min_lines:
            rows.append(row)

    for line in raw.splitlines():
        if GROUP_RE.match(line):
            close()
            instances = []
            continue
        match = INSTANCE_RE.match(line)
        if match:
            instances.append(
                {
                    "file": relative_to_cwd(match.group("file")),
                    "start_line": int_or_none(match.group("start")),
                    "end_line": int_or_none(match.group("end")),
                }
            )
    close()
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != "duplication":
        print(f"dupl.py: cannot collect {measure}", file=sys.stderr)
        return 2
    if language != LANGUAGE:
        print(
            f"dupl.py: dupl parses Go only, not the {language} language",
            file=sys.stderr,
        )
        return 3
    exe = shutil.which(NAME)
    if not exe:
        print("dupl not on PATH", file=sys.stderr)
        return 3
    min_lines = dup_min_lines()
    result = run_captured(
        [
            exe,
            "-t",
            dup_min_tokens(),
            *map(argv_path, files),
        ]
    )
    rows = translate(result.stdout, language, min_lines)
    if not rows and "clone" not in result.stdout:
        print(
            f"dupl.py: no parseable clone report; stderr: {result.stderr.strip()}",
            file=sys.stderr,
        )
        return 3
    return emit_rows(rows)


def measures() -> None:
    print(f"{LANGUAGE}/duplication")


INSTALL_HINT = "dupl: https://github.com/mibk/dupl (go install github.com/mibk/dupl@latest); this plugin never installs it"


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
