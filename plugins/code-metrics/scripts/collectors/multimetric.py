#!/usr/bin/env python3
"""Adapter for `multimetric` (priv-kweihmann/multimetric), the Halstead rung.

Adapter contract (design/contracts.md section 3): `probe`, `measures`,
`collect <language> <measure> <file>...`, `install_hint`.

`multimetric <files>` prints one JSON document whose `files` object is keyed
by absolute path (probed 2026-09-05 against multimetric 2.4.4; the capture in
fixtures/tool-output/multimetric.json is the reference shape, with the
machine-specific prefix of its keys replaced by a portable one). Keys are
mapped back to the paths the dispatcher passed by path-segment suffix.

The numbers are per file, not per function, so every row carries
`function: null`, `start_line: null`, `end_line: null` and the label
`file-level` (design T12: multimetric has no per-function granularity, and it
is the only cross-language Halstead route the tooling corpus found).

It also serves `bash/cyclomatic` as the fallback below `shellmetrics`, with
the label `multimetric-approximation`: its count under-reports against a
per-function parser (its Python cyclomatic read 1 where radon read 3 for the
same function), so the figure is never used where `lizard` or `radon`
resolves.

multimetric understands no version flag, so `probe` asks the interpreter
named in the launcher's shebang for the installed distribution version, and
prints `version unavailable (multimetric has no version flag)` when that
fails too; either way it exits 0, because the tool itself resolved.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

from adapter_paths import (
    AdapterVerbs,
    dispatch,
    match_path,
    normalize,
    require_python,
    version_in,
    version_output,
)

NAME = "multimetric"
HALSTEAD_LANGUAGES = ("typescript", "python", "bash", "go")
CYCLOMATIC_LANGUAGES = ("bash",)


def probe() -> int:
    exe = shutil.which(NAME)
    if not exe:
        print(f"{NAME} not on PATH", file=sys.stderr)
        return 1
    output = version_output(exe, NAME)
    if output is None:
        return 1
    print(
        version_in(output)
        or installed_version(exe)
        or "version unavailable (multimetric has no version flag)"
    )
    return 0


def installed_version(exe: str) -> str | None:
    """The distribution version, asked of the interpreter the launcher runs.

    multimetric prints its usage for `--version`, so the number has to come
    from the package metadata, and only the interpreter named in the
    launcher's shebang line sees the environment the tool was installed into;
    asking this script's own interpreter would report whatever copy happens to
    be importable here, which need not be the one on PATH.
    """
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
        out = subprocess.run(  # noqa: S603 - interpreter from resolved tool shebang
            [
                *interpreter,
                "-c",
                "import importlib.metadata as m; print(m.version('multimetric'))",
            ],
            capture_output=True,
            text=True,
            check=False,
            timeout=30,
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
    result = subprocess.run(  # noqa: S603 - resolved multimetric binary argv
        [exe, *files], capture_output=True, text=True, check=False
    )
    try:
        rows = translate(result.stdout, language, measure, files)
    except (ValueError, TypeError) as exc:
        print(
            f"{NAME}.py: no parseable {NAME} output ({exc}); "
            f"stderr: {result.stderr.strip()}",
            file=sys.stderr,
        )
        return 3
    for row in rows:
        print(json.dumps(row))
    return 0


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
