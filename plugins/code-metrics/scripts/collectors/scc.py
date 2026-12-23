#!/usr/bin/env python3
"""Adapter for `scc` (boyter/scc), used for comment-aware line counting only.

Adapter contract (design/contracts.md section 3): `probe`, `measures`,
`collect <language> <measure> <file>...`, `install_hint`.

scc's `Complexity` figure is a per-file substring count and is never surfaced
by this plugin (Brief: "scc is not a cyclomatic collector"). Only the line
counts are read: Lines, Code, Comment, Blank, per file, from
`scc --by-file --format json`, whose top level is a list of per-language
objects each carrying `Files[]` with a `Location` (the capture in
fixtures/tool-output/scc.json is the reference shape; reference/collectors.md
holds the versions probed).
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

from adapter_paths import (
    AdapterVerbs,
    argv_path,
    dispatch,
    normalize,
    path_probe,
    require_python,
)

NAME = "scc"


def probe() -> int:
    return path_probe(NAME)


# CreateProcess caps a command line at 32,767 characters.
# https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessa
ARGV_BUDGET = 24000


def _chunks(files: list[str]) -> list[list[str]]:
    budget = ARGV_BUDGET
    override = os.environ.get("CODE_METRICS_ARGV_BUDGET", "")
    if override.isdigit() and int(override) > 0:
        budget = int(override)
    chunks: list[list[str]] = []
    current: list[str] = []
    used = 0
    for path in files:
        cost = len(argv_path(path)) + 1
        if current and used + cost > budget:
            chunks.append(current)
            current, used = [], 0
        current.append(path)
        used += cost
    if current:
        chunks.append(current)
    return chunks


def _count_lines(path: str) -> dict[str, int | None]:
    """The bundled counter's figures for a file scc produced no row for.

    scc lists only the files whose language it recognizes, so a lockfile or
    an extensionless text file in the catch-all language comes back with no
    `Files[]` entry; dropping it would report the language as measured with the
    file missing. Its total and blank lines are counted here, comment-agnostic
    like the bundled counter, and the row says so through its label."""
    total = blank = 0
    with Path(path).open("rb") as handle:
        for raw in handle:
            total += 1
            if not raw.strip():
                blank += 1
    return {
        "lines_total": total,
        "lines_blank": blank,
        "lines_comment": None,
        "lines_code": None,
        "lines_non_blank": total - blank,
    }


def _row(
    language: str, path: str, values: dict[str, int | None], labels: list[str]
) -> dict:
    return {
        "file": path.replace("\\", "/"),
        "function": None,
        "language": language,
        "values": values,
        "collector": NAME,
        "labels": labels,
    }


def translate(raw: str, language: str, wanted: list[str]) -> list[dict]:
    """Rows for `wanted`, in scc's output order, from one scc document."""
    wanted_norm = {normalize(p): p for p in wanted}
    rows: list[dict] = []
    for group in json.loads(raw):
        for entry in group.get("Files", []):
            location = normalize(entry.get("Location", ""))
            if location not in wanted_norm:
                continue
            lines = int(entry.get("Lines", 0))
            blank = int(entry.get("Blank", 0))
            rows.append(
                _row(
                    language,
                    wanted_norm[location],
                    {
                        "lines_total": lines,
                        "lines_blank": blank,
                        "lines_comment": int(entry.get("Comment", 0)),
                        "lines_code": int(entry.get("Code", 0)),
                        "lines_non_blank": lines - blank,
                    },
                    [],
                )
            )
    return rows


def fill_missing(rows: list[dict], language: str, wanted: list[str]) -> list[dict]:
    """Append a comment-agnostic row for every requested file scc omitted, so
    the language never reads as measured while a file in it was not."""
    seen = {normalize(row["file"]) for row in rows}
    filled = list(rows)
    for path in wanted:
        key = normalize(path)
        if key in seen:
            continue
        seen.add(key)
        filled.append(_row(language, path, _count_lines(path), ["comment-agnostic"]))
    return filled


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != "file_lines":
        print(f"{NAME}.py: cannot collect {measure}", file=sys.stderr)
        return 2
    exe = shutil.which(NAME)
    if not exe:
        print(f"{NAME} not on PATH", file=sys.stderr)
        return 3
    rows: list[dict] = []
    for chunk in _chunks(files):
        result = subprocess.run(  # noqa: S603 - the user's PATH tool; argv_path keeps file names from being options
            [exe, "--by-file", "--format", "json", *map(argv_path, chunk)],
            capture_output=True,
            text=True,
            check=False,
        )
        try:
            rows.extend(translate(result.stdout, language, chunk))
        except (ValueError, TypeError) as exc:
            print(
                f"{NAME}.py: unparsable {NAME} output ({exc}); stderr: {result.stderr.strip()}",
                file=sys.stderr,
            )
            return 3
    try:
        rows = fill_missing(rows, language, files)
    except OSError as exc:
        print(f"{NAME}.py: {exc}", file=sys.stderr)
        return 3
    for row in rows:
        print(json.dumps(row))
    return 0


def measures() -> None:
    print("*/file_lines")


INSTALL_HINT = "scc: https://github.com/boyter/scc (go install github.com/boyter/scc/v4@latest, brew install scc, or a release binary)"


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
