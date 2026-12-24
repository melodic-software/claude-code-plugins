#!/usr/bin/env python3
"""Adapter for `radon` (rubik/radon), the Python language's native collector.

Adapter contract (design/contracts.md section 3): `probe`, `measures`,
`collect <language> <measure> <file>...`, `install_hint`.

Two subcommands are read (probed 2026-09-05 against radon 6.0.1; the captures
in fixtures/tool-output/radon-cc.json and radon-hal.json are the reference
shapes):

  radon cc -j <files>   {file: [{type, rank, name, lineno, endline,
                        complexity, closures: [...]}]}. Closures are emitted
                        as rows of their own, so a nested function carries its
                        own range for the CRAP join. Serves `cyclomatic` and
                        `function_lines`.
  radon hal -j <files>  {file: {total: {...}, functions: {name: {...}}}}. The
                        per-function block carries no line numbers, so those
                        rows have `start_line` and `end_line` of `null` and
                        the label `no-line-range` (design T7, T12).

Recheck when a radon release newer than 6.0.1 changes the `cc -j` or `hal -j`
JSON shapes, or when a refreshed capture differs from the fixtures.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys

from adapter_paths import (
    AdapterVerbs,
    argv_path,
    dispatch,
    emit_parsed,
    function_line_values,
    non_blank,
    normalize,
    path_probe,
    require_python,
    source_lines,
)

NAME = "radon"
LANGUAGE = "python"
MEASURES = ("cyclomatic", "halstead", "function_lines")


def probe() -> int:
    return path_probe(NAME)


def _flatten(entries: list) -> list[dict]:
    out: list[dict] = []
    for entry in entries:
        if not isinstance(entry, dict) or "lineno" not in entry:
            continue
        out.append(entry)
        out.extend(_flatten(entry.get("closures") or []))
        out.extend(_flatten(entry.get("methods") or []))
    return out


def _document(raw: str, subcommand: str) -> dict:
    document = json.loads(raw)
    if not isinstance(document, dict):
        raise ValueError(f"radon {subcommand} -j did not print an object")
    return document


def _row(
    path: str,
    function: str | None,
    values: dict,
    *,
    span: tuple[int | None, int | None] = (None, None),
    labels: list[str] | None = None,
) -> dict:
    start, end = span
    return {
        "file": path.replace("\\", "/"),
        "function": function,
        "start_line": start,
        "end_line": end,
        "language": LANGUAGE,
        "values": values,
        "collector": NAME,
        "labels": labels or [],
    }


def translate_cc(raw: str, measure: str, wanted: list[str]) -> list[dict]:
    wanted_norm = {normalize(p): p for p in wanted}
    rows: list[dict] = []
    for location, entries in _document(raw, "cc").items():
        path = wanted_norm.get(normalize(location))
        if path is None or not isinstance(entries, list):
            continue
        lines = [] if measure == "cyclomatic" else source_lines(path)
        total = non_blank(lines)
        for entry in _flatten(entries):
            start, end = int(entry["lineno"]), int(entry["endline"])
            if measure == "cyclomatic":
                values: dict = {"cyclomatic": int(entry["complexity"])}
            else:
                values = function_line_values(lines, total, start, end)
            rows.append(_row(path, entry.get("name"), values, span=(start, end)))
    return rows


def translate_hal(raw: str, wanted: list[str]) -> list[dict]:
    wanted_norm = {normalize(p): p for p in wanted}
    rows: list[dict] = []
    for location, block in _document(raw, "hal").items():
        path = wanted_norm.get(normalize(location))
        if path is None or not isinstance(block, dict):
            continue
        functions = block.get("functions")
        if not isinstance(functions, dict):
            continue
        for function, metrics in functions.items():
            if not isinstance(metrics, dict):
                continue
            values = {
                "halstead_difficulty": metrics.get("difficulty"),
                "halstead_volume": metrics.get("volume"),
                "halstead_effort": metrics.get("effort"),
            }
            rows.append(_row(path, function, values, labels=["no-line-range"]))
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    if language != LANGUAGE or measure not in MEASURES:
        print(f"{NAME}.py: cannot collect {language}/{measure}", file=sys.stderr)
        return 2
    exe = shutil.which(NAME)
    if not exe:
        print(f"{NAME} not on PATH", file=sys.stderr)
        return 3
    subcommand = "hal" if measure == "halstead" else "cc"
    result = subprocess.run(  # noqa: S603 - the user's PATH tool; argv_path keeps file names from being options
        [exe, subcommand, "-j", *map(argv_path, files)],
        capture_output=True,
        text=True,
        check=False,
    )
    return emit_parsed(
        NAME,
        f"{NAME} {subcommand}",
        result,
        lambda raw: (
            translate_hal(raw, files)
            if measure == "halstead"
            else translate_cc(raw, measure, files)
        ),
        (ValueError, TypeError, KeyError),
    )


def measures() -> None:
    for measure in MEASURES:
        print(f"{LANGUAGE}/{measure}")


INSTALL_HINT = "radon: https://github.com/rubik/radon (pip install radon)"


def main(argv: list[str]) -> int:
    return dispatch(
        NAME,
        argv,
        AdapterVerbs(
            probe=probe,
            measures=measures,
            install_hint=INSTALL_HINT,
            collect=collect,
            collect_min=3,
        ),
    )


if __name__ == "__main__":
    require_python(f"{NAME}.py")
    sys.exit(main(sys.argv[1:]))
