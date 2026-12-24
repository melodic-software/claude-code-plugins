#!/usr/bin/env python3
from __future__ import annotations

import functools
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import TYPE_CHECKING, Any

from adapter_paths import (
    AdapterVerbs,
    dispatch,
    path_probe,
    report_partial,
    require_python,
    run_captured,
)

NAME = "mypy-report"
TOOL = "mypy"
MEASURE = "type_coverage"
LANGUAGE = "python"
FATAL_EXIT = 2
PY_EXTENSIONS = (".pyi", ".py")
MISSING_STUB_CODES = ("[import-untyped]", "[import-not-found]")
DUPLICATE_MODULE = re.compile(
    r'^(?P<path>.+?): error: Duplicate module named "(?P<name>[^"]+)"'
    r' \(also at "(?P<kept>[^"]+)"\)',
    re.MULTILINE,
)
SOURCE_FOUND_TWICE = re.compile(
    r"^(?P<path>.+?): error: Source file found twice under different module names: "
    r'"(?P<name>[^"]+)" and "(?P<other>[^"]+)"',
    re.MULTILINE,
)


def probe() -> int:
    return path_probe(TOOL)


if TYPE_CHECKING:
    Counts = tuple[int, int, float | None]


def _counts(fields: list[str]) -> Counts:
    anys, exprs = int(fields[1]), int(fields[2])
    return anys, exprs, float(fields[3].rstrip("%")) if exprs else None


def parse_table(table: str) -> tuple[dict[str, Counts], Counts]:
    modules: dict[str, Counts] = {}
    total: Counts | None = None
    for line in table.splitlines():
        fields = line.split()
        if len(fields) != 4 or fields[0] == "Name" or not fields[1].isdigit():
            continue
        if fields[0] == "Total":
            total = _counts(fields)
        else:
            modules[fields[0]] = _counts(fields)
    if total is None:
        raise ValueError("the any-exprs report has no Total row")
    return modules, total


def parse_total(table: str) -> Counts:
    return parse_table(table)[1]


def _has_init(directory: Path) -> bool:
    return any((directory / ("__init__" + ext)).is_file() for ext in PY_EXTENSIONS)


def _join(prefix: str, name: str) -> str:
    return f"{prefix}.{name}" if prefix else name


@functools.cache
def _crawl_dir(path: str, base: str) -> str | None:
    directory = Path(path)
    if directory == Path(base):
        return ""
    parent, name = str(directory.parent), directory.name
    if not name or parent == path:
        return None
    if name.endswith("-stubs"):
        name = name[:-6]
    if _has_init(directory):
        return _join(_crawl_dir(parent, base) or "", name)
    if not name.isidentifier():
        return None
    prefix = _crawl_dir(parent, base)
    return None if prefix is None else _join(prefix, name)


def _cwd_base() -> str:
    return str(Path.cwd().absolute())


def module_name(path: str, base: str) -> str:
    resolved = Path(path).absolute()
    parent, filename = resolved.parent, resolved.name
    stem = filename
    for ext in PY_EXTENSIONS:
        if filename.endswith(ext):
            stem = filename[: -len(ext)]
            break
    prefix = _crawl_dir(str(parent), str(Path(base).absolute())) or ""
    return prefix if stem == "__init__" else _join(prefix, stem)


def error_note(stdout: str) -> str:
    lines = [line for line in stdout.splitlines() if ": error:" in line]
    stubs = [line for line in lines if line.rstrip().endswith(MISSING_STUB_CODES)]
    return (
        f"mypy reported {len(lines)} error{'s' if len(lines) != 1 else ''} "
        f"({len(stubs)} missing stub{'s' if len(stubs) != 1 else ''})"
    )


def _row(language: str, file: str | None, counts: Counts, labels: list[str]) -> dict:
    anys, exprs, coverage = counts
    return {
        "file": file,
        "function": None,
        "language": language,
        "values": {
            "any_expressions": anys,
            "expressions_total": exprs,
            "type_coverage_pct": coverage,
        },
        "collector": NAME,
        "labels": labels,
    }


def _summed(rows: list[Counts]) -> Counts:
    anys = sum(r[0] for r in rows)
    exprs = sum(r[1] for r in rows)
    return anys, exprs, float(f"{(exprs - anys) / exprs * 100:.2f}") if exprs else None


def _run_mypy_with_retries(
    exe: str,
    report_dir: str,
    scope: list[str],
    held_out: list[tuple[str, str]],
) -> tuple[subprocess.CompletedProcess[str], list[str], str]:
    naming_note = ""
    explicit_bases = True
    result = _run_mypy(exe, report_dir, scope, explicit_bases)
    if result.returncode == FATAL_EXIT and _rejects_explicit_bases(result.stderr):
        explicit_bases = False
        result = _run_mypy(exe, report_dir, scope, explicit_bases)
        naming_note = (
            "namespace packages are off in the mypy config, so modules are "
            "named from __init__.py packages rather than their paths"
        )
    while result.returncode == FATAL_EXIT and scope:
        refused = _refused_duplicate(result.stdout, scope)
        if refused is None:
            break
        scope = [path for path in scope if path != refused[0]]
        held_out.append(refused)
        if not scope:
            break
        result = _run_mypy(exe, report_dir, scope, explicit_bases)
    return result, scope, naming_note


def _summarize_mypy_report(
    language: str,
    scope: list[str],
    modules: dict[str, Counts],
    total: Counts,
) -> tuple[Counts, list[dict[str, Any]], list[str]]:
    matched = match_modules(modules, scope)
    notes: list[str] = []
    by_path = {path: name for name, path in matched.items()}
    file_rows = [
        _row(language, p, modules[by_path[p]], []) for p in scope if p in by_path
    ]
    if file_rows:
        language_counts = _summed([modules[name] for name in matched])
        left_out = len(modules) - len(matched)
        if left_out:
            notes.append(
                f"{left_out} listed module(s) matched no scope file and are not "
                "counted in the language row"
            )
    else:
        language_counts = total
        if modules:
            notes.append(
                f"none of the {len(modules)} listed module(s) matched a scope "
                "file; the language row is mypy's own Total and no file rows are emitted"
            )
    unlisted = len(scope) - len(matched)
    if unlisted and modules:
        notes.append(f"{unlisted} scope file(s) mypy did not list")
    return language_counts, file_rows, notes


def collect(language: str, measure: str, files: list[str]) -> int:
    if measure != MEASURE:
        print(f"{NAME}.py: cannot collect {measure}", file=sys.stderr)
        return 2
    exe = shutil.which(TOOL)
    if not exe:
        print(f"{TOOL} not on PATH", file=sys.stderr)
        return 3
    report_dir = tempfile.mkdtemp(prefix="code-metrics-mypy-")
    scope, held_out = split_collisions(files)
    try:
        result, scope, naming_note = _run_mypy_with_retries(
            exe, report_dir, scope, held_out
        )
        if result.returncode == FATAL_EXIT:
            said = " ".join(
                part.strip().replace("\n", " ")
                for part in (result.stdout, result.stderr)
                if part.strip()
            )
            print(
                f"mypy could not analyze these files (exit {FATAL_EXIT}): {said}",
                file=sys.stderr,
            )
            return 4
        report = Path(report_dir) / "any-exprs.txt"
        try:
            with report.open(encoding="utf-8") as handle:
                table = handle.read()
        except OSError:
            print(
                f"{NAME}.py: mypy wrote no any-exprs report (exit {result.returncode}); "
                f"stderr: {result.stderr.strip()}",
                file=sys.stderr,
            )
            return 3
    finally:
        shutil.rmtree(report_dir, ignore_errors=True)
    try:
        modules, total = parse_table(table)
    except ValueError as exc:
        print(f"{NAME}.py: unparsable report ({exc})", file=sys.stderr)
        return 3
    notes: list[str] = [naming_note] if naming_note else []
    if result.returncode != 0:
        notes.append(error_note(result.stdout))
    labels = [
        "language-total",
        *(["partial"] if held_out else []),
        *(["mypy-reported-errors"] if result.returncode else []),
    ]
    language_counts, file_rows, summary_notes = _summarize_mypy_report(
        language, scope, modules, total
    )
    notes.extend(summary_notes)
    for row in [_row(language, None, language_counts, labels), *file_rows]:
        print(json.dumps(row))
    if held_out:
        report_partial(
            NAME, "; ".join([collision_reason(held_out, len(files)), *notes])
        )
    if notes:
        print("; ".join(notes), file=sys.stderr)
    return 0


def split_collisions(files: list[str]) -> tuple[list[str], list[tuple[str, str]]]:
    base = _cwd_base()
    first: dict[str, str] = {}
    scope: list[str] = []
    held_out: list[tuple[str, str]] = []
    for path in files:
        name = module_name(path, base)
        kept = first.setdefault(name, path)
        if kept != path and Path(kept).absolute() != Path(path).absolute():
            held_out.append((path, name))
        else:
            scope.append(path)
    return scope, held_out


def _match_scope_path(reported: str, scope: list[str]) -> str | None:
    if reported in scope:
        return reported
    norm = Path(reported).as_posix()
    for path in scope:
        if Path(path).as_posix() == norm:
            return path
    return None


def _refused_duplicate(stdout: str, scope: list[str]) -> tuple[str, str] | None:
    for regex in (DUPLICATE_MODULE, SOURCE_FOUND_TWICE):
        match = regex.search(stdout)
        if match is None:
            continue
        matched = _match_scope_path(match.group("path"), scope)
        if matched is not None:
            return matched, match.group("name")
    return None


def collision_reason(held_out: list[tuple[str, str]], total: int) -> str:
    named = ", ".join(f'{path} (as "{name}")' for path, name in held_out)
    return (
        f"{len(held_out)} of {total} scope file(s) not measured: mypy derives the "
        f"same module name as an earlier scope file for {named}"
    )


def _run_mypy(
    exe: str, report_dir: str, files: list[str], explicit_bases: bool
) -> subprocess.CompletedProcess[str]:
    return run_captured(
        [
            exe,
            "--any-exprs-report",
            report_dir,
            "--no-error-summary",
            "--show-error-codes",
            "--no-pretty",
            *(["--explicit-package-bases"] if explicit_bases else []),
            "--cache-dir",
            os.devnull,
        ],
        files,
    )


def _rejects_explicit_bases(stderr: str) -> bool:
    return "--explicit-package-bases" in stderr and "--namespace-packages" in stderr


def match_modules(modules: dict[str, Counts], files: list[str]) -> dict[str, str]:
    base = _cwd_base()
    derived = [(module_name(path, base), path) for path in files]
    matched: dict[str, str] = {}
    for name, path in derived:
        if name in modules and name not in matched:
            matched[name] = path
    taken = set(matched.values())
    for listed in modules:
        if listed in matched:
            continue
        candidates = [
            path
            for name, path in derived
            if path not in taken and name.endswith("." + listed)
        ]
        if len(candidates) == 1:
            matched[listed] = candidates[0]
            taken.add(candidates[0])
    return matched


def measures() -> None:
    print(f"{LANGUAGE}/{MEASURE}")


INSTALL_HINT = "mypy: https://mypy.readthedocs.io (pip install mypy, pipx install mypy, or uv tool install mypy)"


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
