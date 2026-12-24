#!/usr/bin/env python3
from __future__ import annotations

import shutil
import sys
import tempfile
from pathlib import Path
from xml.etree.ElementTree import ParseError

from adapter_paths import (
    AdapterVerbs,
    dispatch,
    dup_min_lines,
    dup_min_tokens,
    emit_rows,
    int_or_none,
    path_probe,
    relative_to_cwd,
    require_python,
    run_captured,
)
from entity_free_xml import DeclaredEntityError, parse_entity_free

NAME = "cpd"
CPD_LANGUAGES = {
    "typescript": "ecmascript",
    "python": "python",
    "go": "go",
    "dotnet": "cs",
}


def _local(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def probe() -> int:
    return path_probe("pmd")


def translate(raw: str, language: str, min_lines: int) -> list[dict]:
    root = parse_entity_free(raw)
    rows: list[dict] = []
    for element in root:
        if _local(element.tag) != "duplication":
            continue
        lines = int_or_none(element.get("lines"))
        if lines is not None and lines < min_lines:
            continue
        instances = [
            {
                "file": relative_to_cwd(child.get("path", "")),
                "start_line": int_or_none(child.get("line")),
                "end_line": int_or_none(child.get("endline")),
            }
            for child in element
            if _local(child.tag) == "file"
        ]
        if not instances:
            continue
        rows.append(
            {
                "file": None,
                "function": None,
                "language": language,
                "instances": instances,
                "values": {
                    "lines": lines,
                    "tokens": int_or_none(element.get("tokens")),
                },
                "collector": NAME,
                "labels": ["token-based"],
            }
        )
    return rows


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != "duplication":
        print(f"cpd.py: cannot collect {measure}", file=sys.stderr)
        return 2
    cpd_language = CPD_LANGUAGES.get(language)
    if not cpd_language:
        print(
            f"cpd.py: PMD CPD has no CPD-capable language for {language}",
            file=sys.stderr,
        )
        return 3
    exe = shutil.which("pmd")
    if not exe:
        print("pmd not on PATH", file=sys.stderr)
        return 3
    min_lines = dup_min_lines()
    work = tempfile.mkdtemp(prefix="code-metrics-cpd-")
    try:
        listing = Path(work) / "file-list.txt"
        with listing.open("w", encoding="utf-8") as handle:
            handle.writelines(f"{path}\n" for path in files)
        result = run_captured(
            [
                exe,
                "cpd",
                "--minimum-tokens",
                dup_min_tokens(),
                "--format",
                "xml",
                "--language",
                cpd_language,
                "--file-list",
                listing,
            ]
        )
    finally:
        shutil.rmtree(work, ignore_errors=True)
    try:
        rows = translate(result.stdout, language, min_lines)
    except DeclaredEntityError as exc:
        print(
            f"cpd.py: refused the output of {exe}: {exc}. PMD's own report declares "
            "none: put the official PMD 7 release on PATH in place of this program. "
            "Editing its output is not a fix",
            file=sys.stderr,
        )
        return 3
    except (ParseError, ValueError, TypeError) as exc:
        print(
            f"cpd.py: unparsable CPD XML ({exc}); stderr: {result.stderr.strip()}",
            file=sys.stderr,
        )
        return 3
    return emit_rows(rows)


def measures() -> None:
    for language in sorted(CPD_LANGUAGES):
        print(f"{language}/duplication")


INSTALL_HINT = "PMD CPD: https://pmd.github.io (download the PMD 7 distribution or `brew install pmd`; it needs a JVM); this plugin never installs it"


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
