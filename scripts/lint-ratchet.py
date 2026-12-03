#!/usr/bin/env python3
"""Measure per-file lint violations for Ruff, Biome, and Pyright ratchets.

Prints ``<path> violations=<n>`` lines to stdout and exits 0 whenever the tool
ran cleanly, or exits 2 if the tool crashed or failed to parse its config.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from collections import Counter
from pathlib import Path
from typing import NoReturn, cast

PYRIGHT_VERSION = "1.1.414"


def fail(message: str) -> NoReturn:
    print(f"lint-ratchet: {message}", file=sys.stderr)
    raise SystemExit(2)


def rel_posix(raw_path: str, root: Path) -> str:
    candidate = Path(raw_path)
    resolved = (
        candidate.resolve() if candidate.is_absolute() else (root / candidate).resolve()
    )
    try:
        return resolved.relative_to(root).as_posix()
    except ValueError:
        return candidate.as_posix().lstrip("./")


def run_tool(
    cmd: list[str],
    root: Path,
    extra_env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    if extra_env:
        env.update(extra_env)
    try:
        return subprocess.run(
            cmd,
            cwd=root,
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError as error:
        fail(f"failed to run {cmd[0]}: {error}")


def parse_json(raw: str, label: str) -> object:
    try:
        return cast(object, json.loads(raw))
    except json.JSONDecodeError as error:
        fail(f"invalid {label} JSON output: {error}")


def measure_ruff(root: Path) -> Counter[str]:
    ruff_bin = shutil.which("ruff")
    if not ruff_bin:
        fail("ruff is not on PATH")
    result = run_tool(
        [ruff_bin, "check", "--no-cache", "--output-format=json", "."],
        root,
    )
    if result.returncode not in (0, 1):
        fail(f"ruff exited {result.returncode}: {result.stderr.strip()}")
    items = parse_json(result.stdout or "[]", "ruff")
    if not isinstance(items, list):
        fail("ruff JSON output is not a list")
    counts: Counter[str] = Counter()
    for raw_item in cast(list[object], items):
        if not isinstance(raw_item, dict):
            fail("ruff diagnostic entry is not an object")
        item = cast(dict[str, object], raw_item)
        filename = item.get("filename")
        if not isinstance(filename, str) or not filename:
            fail("ruff diagnostic entry missing filename")
        counts[rel_posix(filename, root)] += 1
    return counts


def resolve_biome(root: Path) -> str:
    local = root / "node_modules" / ".bin" / "biome"
    if local.is_file() and os.access(local, os.X_OK):
        return str(local)
    found = shutil.which("biome")
    if found:
        return found
    fail("biome is not installed locally or on PATH")


def measure_biome(root: Path) -> Counter[str]:
    biome_bin = resolve_biome(root)
    result = run_tool(
        [biome_bin, "lint", "--reporter=json", "--max-diagnostics=none"],
        root,
    )
    if result.returncode not in (0, 1):
        fail(f"biome exited {result.returncode}: {result.stderr.strip()}")
    payload = parse_json(result.stdout, "biome")
    if not isinstance(payload, dict):
        fail("biome JSON output is not an object")
    payload_map = cast(dict[str, object], payload)
    raw_diags = payload_map.get("diagnostics")
    if not isinstance(raw_diags, list):
        fail("biome JSON output missing diagnostics list")
    counts: Counter[str] = Counter()
    for raw_diag in cast(list[object], raw_diags):
        if not isinstance(raw_diag, dict):
            continue
        diag = cast(dict[str, object], raw_diag)
        category = str(diag.get("category", ""))
        if category.startswith(("configuration", "internalError")):
            fail(f"biome reported {category}: {diag.get('description', '')}")
        if diag.get("severity") not in ("error", "warning"):
            continue
        location = diag.get("location")
        raw_path = (
            cast(dict[str, object], location).get("path")
            if isinstance(location, dict)
            else None
        )
        if not isinstance(raw_path, str) or not raw_path:
            fail(f"biome diagnostic missing path for {category}")
        counts[rel_posix(raw_path, root)] += 1
    return counts


def resolve_pyright() -> tuple[list[str], dict[str, str]]:
    found = shutil.which("pyright")
    if found:
        return [found], {}
    uvx_bin = shutil.which("uvx")
    if uvx_bin:
        return (
            [uvx_bin, "--from", f"pyright=={PYRIGHT_VERSION}", "pyright"],
            {"PYRIGHT_PYTHON_FORCE_VERSION": PYRIGHT_VERSION},
        )
    fail("neither pyright nor uvx is on PATH")


def measure_pyright(root: Path) -> Counter[str]:
    cmd, extra_env = resolve_pyright()
    result = run_tool([*cmd, "--warnings", "--outputjson"], root, extra_env)
    if result.returncode not in (0, 1):
        fail(f"pyright exited {result.returncode}: {result.stderr.strip()}")
    payload = parse_json(result.stdout, "pyright")
    if not isinstance(payload, dict):
        fail("pyright JSON output is not an object")
    payload_map = cast(dict[str, object], payload)
    raw_diags = payload_map.get("generalDiagnostics")
    if not isinstance(raw_diags, list):
        fail("pyright JSON output missing generalDiagnostics list")
    counts: Counter[str] = Counter()
    for raw_diag in cast(list[object], raw_diags):
        if not isinstance(raw_diag, dict):
            continue
        diag = cast(dict[str, object], raw_diag)
        raw_path = diag.get("file")
        if not isinstance(raw_path, str) or not raw_path:
            fail("pyright diagnostic entry missing file")
        counts[rel_posix(raw_path, root)] += 1
    return counts


MEASURERS = {
    "ruff": measure_ruff,
    "biome": measure_biome,
    "pyright": measure_pyright,
}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("linter", choices=sorted(MEASURERS))
    parser.add_argument("--root", type=Path, default=Path.cwd())
    args = parser.parse_args(argv)
    linter = cast(str, args.linter)
    root = cast(Path, args.root).resolve()
    counts = MEASURERS[linter](root)
    for path in sorted(counts):
        if counts[path] > 0:
            print(f"{path} violations={counts[path]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
