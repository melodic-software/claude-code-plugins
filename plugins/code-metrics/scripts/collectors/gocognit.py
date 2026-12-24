#!/usr/bin/env python3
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
    normalize,
    path_probe,
    require_python,
    run_captured,
    version_in,
)

NAME = "gocognit"
LANGUAGE = "go"
MEASURE = "cognitive"


def probe() -> int:
    return path_probe(
        NAME,
        ("-version", "--version"),
        lambda exe: (
            module_version(exe) or "version unavailable (gocognit has no version flag)"
        ),
    )


def module_version(exe: str) -> str | None:
    go = shutil.which("go")
    if not go:
        return None
    try:
        out = subprocess.run(  # noqa: S603  # false-positive: no shell, the program is go and version only reads the file
            [go, "version", "-m", exe],
            capture_output=True,
            text=True,
            check=False,
            timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    for line in out.stdout.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[0] == "mod" and "gocognit" in parts[1]:
            found = version_in(parts[2])
            if found is not None:
                return found
    return None


def translate(raw: str, language: str, wanted: list[str]) -> list[dict]:
    wanted_norm = {normalize(p): p for p in wanted}
    document = json.loads(raw)
    if not isinstance(document, list):
        raise ValueError("gocognit -json did not print an array")
    rows: list[dict] = []
    for entry in document:
        if not isinstance(entry, dict):
            continue
        position = entry.get("Pos") or {}
        path = wanted_norm.get(normalize(position.get("Filename", "")))
        if path is None:
            continue
        rows.append(
            {
                "file": path.replace("\\", "/"),
                "function": entry.get("FuncName"),
                "start_line": position.get("Line"),
                "end_line": None,
                "language": language,
                "values": {MEASURE: entry.get("Complexity")},
                "collector": NAME,
                "labels": ["start-line-only"],
            }
        )
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    if language != LANGUAGE or measure != MEASURE:
        print(f"{NAME}.py: cannot collect {language}/{measure}", file=sys.stderr)
        return 2
    exe = shutil.which(NAME)
    if not exe:
        print(f"{NAME} not on PATH", file=sys.stderr)
        return 3
    result = run_captured([exe, "-json", "-over", "0", *map(argv_path, files)])
    return emit_parsed(
        NAME,
        NAME,
        result,
        lambda raw: translate(raw, language, files),
        (ValueError, TypeError, AttributeError),
    )


def measures() -> None:
    print(f"{LANGUAGE}/{MEASURE}")


INSTALL_HINT = "gocognit: https://github.com/uudashr/gocognit (go install github.com/uudashr/gocognit/cmd/gocognit@latest)"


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
