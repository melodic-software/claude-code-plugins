#!/usr/bin/env python3
from __future__ import annotations

import csv
import io
import shutil
import sys

from adapter_paths import (
    AdapterVerbs,
    argv_path,
    dispatch,
    emit_parsed,
    normalize,
    path_probe,
    require_python,
    run_captured,
)

NAME = "shellmetrics"
LANGUAGE = "bash"
MEASURE = "cyclomatic"
PSEUDO = ("<begin>", "<main>", "<end>")


def probe() -> int:
    return path_probe(NAME)


def translate(raw: str, language: str, wanted: list[str]) -> list[dict]:
    wanted_norm = {normalize(p): p for p in wanted}
    rows: list[dict] = []
    parsed = 0
    for record in csv.reader(io.StringIO(raw)):
        if len(record) < 5 or record[0].startswith("#") or record[0] == "file":
            continue
        try:
            start, complexity = int(record[2]), int(record[4])
        except ValueError:
            continue
        parsed += 1
        if record[1] in PSEUDO:
            continue
        path = wanted_norm.get(normalize(record[0].split("|", 1)[0]))
        if path is None:
            continue
        rows.append(
            {
                "file": path.replace("\\", "/"),
                "function": record[1],
                "start_line": start,
                "end_line": None,
                "language": language,
                "values": {MEASURE: complexity},
                "collector": NAME,
                "labels": ["start-line-only"],
            }
        )
    if not parsed:
        raise ValueError("no CSV record in the shellmetrics column order")
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    if language != LANGUAGE or measure != MEASURE:
        print(f"{NAME}.py: cannot collect {language}/{measure}", file=sys.stderr)
        return 2
    exe = shutil.which(NAME)
    if not exe:
        print(f"{NAME} not on PATH", file=sys.stderr)
        return 3
    result = run_captured([exe, "--csv", *map(argv_path, files)])
    return emit_parsed(
        NAME,
        NAME,
        result,
        lambda raw: translate(raw, language, files),
        (ValueError,),
    )


def measures() -> None:
    print(f"{LANGUAGE}/{MEASURE}")


INSTALL_HINT = "shellmetrics: https://github.com/shellspec/shellmetrics (one POSIX shell script; place it on PATH)"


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
