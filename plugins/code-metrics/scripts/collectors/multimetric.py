#!/usr/bin/env python3
from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

from adapter_paths import (
    AdapterVerbs,
    argv_path,
    dispatch,
    emit_parsed,
    match_path,
    normalize,
    path_probe,
    require_python,
    run_captured,
)

NAME = "multimetric"
HALSTEAD_LANGUAGES = ("typescript", "python", "bash", "go")
CYCLOMATIC_LANGUAGES = ("bash",)


def probe() -> int:
    return path_probe(
        NAME,
        fallback=lambda exe: (
            installed_version(exe)
            or "version unavailable (multimetric has no version flag)"
        ),
    )


def installed_version(exe: str) -> str | None:
    try:
        with Path(exe).open("rb") as handle:
            first = handle.readline().decode("utf-8", "replace").strip()
    except OSError:
        return None
    if not first.startswith("#!") or "python" not in first:
        return None
    interpreter = first[2:].split()
    if interpreter and Path(interpreter[0]).name == "env":
        interpreter = interpreter[1:]
    if not interpreter:
        return None
    try:
        out = subprocess.run(  # noqa: S603  # false-positive: no shell, the program is the interpreter of the user's PATH tool, and its cwd keeps -c from importing the repository's modules
            [
                *interpreter,
                "-c",
                "import importlib.metadata as m; print(m.version('multimetric'))",
            ],
            capture_output=True,
            text=True,
            check=False,
            timeout=30,
            cwd=Path(exe).resolve().parent,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    value = out.stdout.strip()
    return value if out.returncode == 0 and value else None


def translate(raw: str, language: str, measure: str, wanted: list[str]) -> list[dict]:
    wanted_norm = {normalize(p): p for p in wanted}
    document = json.loads(raw)
    if not isinstance(document, dict) or not isinstance(document.get("files"), dict):
        raise ValueError("multimetric did not print a document with a `files` object")
    rows: list[dict] = []
    for location, metrics in document["files"].items():
        path = match_path(location, wanted_norm)
        if path is None or not isinstance(metrics, dict):
            continue
        if measure == "halstead":
            values: dict = {
                "halstead_difficulty": metrics.get("halstead_difficulty"),
                "halstead_volume": metrics.get("halstead_volume"),
                "halstead_effort": metrics.get("halstead_effort"),
            }
            labels = ["file-level"]
        else:
            values = {"cyclomatic": metrics.get("cyclomatic_complexity")}
            labels = ["multimetric-approximation"]
        rows.append(
            {
                "file": path.replace("\\", "/"),
                "function": None,
                "start_line": None,
                "end_line": None,
                "language": language,
                "values": values,
                "collector": NAME,
                "labels": labels,
            }
        )
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    served = (measure == "halstead" and language in HALSTEAD_LANGUAGES) or (
        measure == "cyclomatic" and language in CYCLOMATIC_LANGUAGES
    )
    if not served:
        print(f"{NAME}.py: cannot collect {language}/{measure}", file=sys.stderr)
        return 2
    exe = shutil.which(NAME)
    if not exe:
        print(f"{NAME} not on PATH", file=sys.stderr)
        return 3
    result = run_captured([exe, *map(argv_path, files)])
    return emit_parsed(
        NAME,
        NAME,
        result,
        lambda raw: translate(raw, language, measure, files),
        (ValueError, TypeError),
    )


def measures() -> None:
    for language in HALSTEAD_LANGUAGES:
        print(f"{language}/halstead")
    for language in CYCLOMATIC_LANGUAGES:
        print(f"{language}/cyclomatic")


INSTALL_HINT = "multimetric: https://github.com/priv-kweihmann/multimetric (pip install multimetric)"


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
