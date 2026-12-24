#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import re
import shutil
import sys
import tempfile
from pathlib import Path

from adapter_paths import (
    DUP_MIN_LINES,
    AdapterVerbs,
    dispatch,
    dup_min_tokens,
    emit_rows,
    no_tool,
    print_version,
    relative_to_cwd,
    report_partial,
    repository_tool,
    require_python,
    run_captured,
)

NAME = "jscpd"
REPORT_BASENAME = "jscpd-report.json"
PATHS_CONFIG_BASENAME = "code-metrics-jscpd-paths.json"
DEFAULT_MAX_SIZE = "1mb"
NO_LINE_CAP = 2_147_483_647
NO_SIZE_CAP = 1 << 40
_SIZE_UNITS = {"": 1, "b": 1, "kb": 1024, "mb": 1024**2, "gb": 1024**3}
_SIZE_RE = re.compile(r"^(\d+(?:\.\d+)?)\s*([kmg]?b)?$")


def _resolve() -> str | None:
    return shutil.which(NAME) or repository_tool(NAME)


def probe() -> int:
    exe = _resolve()
    if not exe:
        print(no_tool(NAME), file=sys.stderr)
        return 1
    return print_version(exe, NAME)


def parse_size(text: str) -> int | None:
    text = (text or "").strip().lower()
    if not text:
        return None
    match = _SIZE_RE.match(text)
    if not match:
        raise ValueError(f"not a size: {text!r} (expected e.g. 1mb, 100kb, 2048)")
    value = int(float(match.group(1)) * _SIZE_UNITS[match.group(2) or ""])
    return value if value > 0 else None


def parse_lines(text: str) -> int | None:
    text = (text or "").strip()
    if not text:
        return None
    try:
        value = int(text)
    except ValueError as exc:
        raise ValueError(f"not a line count: {text!r}") from exc
    return value if value > 0 else None


def count_lines(path: str) -> int:
    lines = 0
    last = b"\n"
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 16), b""):
            lines += chunk.count(b"\n")
            last = chunk[-1:]
    if last != b"\n":
        lines += 1
    return lines


def prefilter(
    files: list[str], size_cap: int | None, line_cap: int | None
) -> tuple[list[str], list[tuple[str, int, int | None]]]:
    kept: list[str] = []
    skipped: list[tuple[str, int, int | None]] = []
    for path in files:
        try:
            size = Path(path).stat().st_size
        except OSError:
            kept.append(path)
            continue
        if size_cap is not None and size > size_cap:
            skipped.append((path, size, None))
            continue
        if line_cap is not None:
            try:
                lines = count_lines(path)
            except OSError:
                kept.append(path)
                continue
            if lines > line_cap:
                skipped.append((path, size, lines))
                continue
        kept.append(path)
    return kept, skipped


def split_invalid_names(files: list[str]) -> tuple[list[str], list[str]]:
    usable: list[str] = []
    invalid: list[str] = []
    for path in files:
        try:
            path.encode("utf-8")
        except UnicodeEncodeError:
            raw = path.encode("utf-8", "surrogateescape")
            invalid.append(raw.decode("utf-8", "backslashreplace"))
            continue
        usable.append(path)
    return usable, invalid


def report_skips(
    skipped: list[tuple[str, int, int | None]],
    invalid: list[str],
    total: int,
    size_text: str,
    lines_text: str,
) -> None:
    parts: list[str] = []
    if skipped:
        path, size, lines = max(skipped, key=lambda entry: entry[1])
        if lines is None:
            try:
                lines = count_lines(path)
            except OSError:
                lines = 0
        parts.append(
            f"{len(skipped)} of {total} files skipped by duplication.max_size "
            f"{size_text or 'none'} / max_lines {lines_text or 'none'}; "
            f"largest: {relative_to_cwd(path)} ({size} bytes, {lines} lines)"
        )
    if invalid:
        parts.append(
            f"{len(invalid)} of {total} files skipped, name is not valid UTF-8: "
            + ", ".join(invalid)
        )
    if not parts:
        return
    report_partial(NAME, "; ".join(parts))


def _instance(entry: dict) -> dict:
    return {
        "file": relative_to_cwd(str(entry.get("name", ""))),
        "start_line": entry.get("start"),
        "end_line": entry.get("end"),
    }


def translate(raw: str, language: str) -> list[dict]:
    document = json.loads(raw)
    rows: list[dict] = []
    for duplicate in document.get("duplicates", []):
        instances = [
            _instance(duplicate[key])
            for key in ("firstFile", "secondFile")
            if isinstance(duplicate.get(key), dict)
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
                    "lines": duplicate.get("lines"),
                    "tokens": duplicate.get("tokens"),
                },
                "collector": NAME,
                "labels": ["token-based"],
            }
        )
    return rows


def write_paths_config(directory: str, files: list[str]) -> str:
    config = Path(directory) / PATHS_CONFIG_BASENAME
    with config.open("w", encoding="utf-8") as handle:
        json.dump({"path": [str(Path(path).resolve()) for path in files]}, handle)
    return str(config)


def _command(
    exe: str,
    output: str,
    config: str,
    size_cap: int | None,
    line_cap: int | None,
) -> list[str]:
    command = [
        exe,
        "--config",
        config,
        "--reporters",
        "json",
        "--output",
        output,
        "--min-tokens",
        dup_min_tokens(),
        "--min-lines",
        os.environ.get("CODE_METRICS_DUP_MIN_LINES") or DUP_MIN_LINES,
        "--max-size",
        str(size_cap + 1 if size_cap is not None else NO_SIZE_CAP),
        "--max-lines",
        str(line_cap + 1 if line_cap is not None else NO_LINE_CAP),
        "--absolute",
        "--silent",
    ]
    ignore = (os.environ.get("CODE_METRICS_DUP_IGNORE") or "").strip()
    if ignore:
        command += ["--ignore", ignore]
    return command


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != "duplication":
        print(f"jscpd.py: cannot collect {measure}", file=sys.stderr)
        return 2
    exe = _resolve()
    if not exe:
        print(no_tool(NAME), file=sys.stderr)
        return 3
    size_text = os.environ.get("CODE_METRICS_DUP_MAX_SIZE", DEFAULT_MAX_SIZE)
    lines_text = os.environ.get("CODE_METRICS_DUP_MAX_LINES", "")
    try:
        size_cap = parse_size(size_text)
        line_cap = parse_lines(lines_text)
    except ValueError as exc:
        print(f"jscpd.py: {exc}", file=sys.stderr)
        return 2
    usable, invalid = split_invalid_names(files)
    kept, skipped = prefilter(usable, size_cap, line_cap)
    report_skips(skipped, invalid, len(files), size_text.strip(), lines_text.strip())
    if not kept:
        return 0
    output = tempfile.mkdtemp(prefix="code-metrics-jscpd-")
    try:
        config = write_paths_config(output, kept)
        result = run_captured(_command(exe, output, config, size_cap, line_cap))
        report = Path(output) / REPORT_BASENAME
        try:
            with report.open(encoding="utf-8") as handle:
                rows = translate(handle.read(), language)
        except (OSError, ValueError, TypeError) as exc:
            print(
                f"jscpd.py: no parseable {REPORT_BASENAME} ({exc}); "
                f"jscpd exit code {result.returncode}; "
                f"stderr: {result.stderr.strip()}",
                file=sys.stderr,
            )
            return 3
    finally:
        shutil.rmtree(output, ignore_errors=True)
    return emit_rows(rows)


def measures() -> None:
    print("*/duplication")


INSTALL_HINT = "jscpd: https://github.com/kucherenko/jscpd (npm install -g jscpd); this plugin never installs it"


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
