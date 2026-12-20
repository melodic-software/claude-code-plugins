#!/usr/bin/env python3
"""Measure per-file lint violations for Ruff, Biome, and Pyright ratchets.

Prints ``<path> violations=<n>`` lines to stdout and exits 0 whenever the tool
ran cleanly, or exits 2 if the tool crashed or failed to parse its config.
"""

from __future__ import annotations

import argparse
import json
import os
import posixpath
import shutil
import subprocess
import sys
import tempfile
import venv
from collections import Counter
from pathlib import Path
from typing import NoReturn, cast

PYRIGHT_VERSION = "1.1.414"
RUFF_STRICT_SELECT = "F,E,W,I,N,B,C4,SIM,S,ASYNC,DTZ,RET,TID,PIE,PERF,LOG,G,PLE,PLW1514,FIX,ERA,C901,PLR0913"
BIOME_BASELINED_RULES = (
    "complexity/noAdjacentSpacesInRegex",
    "complexity/noCommaOperator",
    "complexity/noExcessiveCognitiveComplexity",
    "complexity/useArrowFunction",
    "complexity/useMathMinMax",
    "complexity/useOptionalChain",
    "complexity/useRegexLiterals",
    "correctness/noEmptyCharacterClassInRegex",
    "correctness/noUnusedFunctionParameters",
    "correctness/noUnusedImports",
    "correctness/noUnusedVariables",
    "nursery/noFloatingPromises",
    "nursery/useRegexpExec",
    "performance/noAccumulatingSpread",
    "performance/noDynamicNamespaceImportAccess",
    "style/useConst",
    "style/useNumberNamespace",
    "style/useSingleVarDeclarator",
    "suspicious/noAssignInExpressions",
    "suspicious/noControlCharactersInRegex",
    "suspicious/noDuplicateObjectKeys",
    "suspicious/noRedundantUseStrict",
    "suspicious/noShadowRestrictedNames",
    "suspicious/noUnnecessaryConditions",
    "suspicious/useArraySortCompare",
    "suspicious/useIterableCallbackReturn",
)
BIOME_BASELINED_CATEGORIES = frozenset(f"lint/{r}" for r in BIOME_BASELINED_RULES)
PYRIGHT_IGNORED_IMPORT_RULES = frozenset(
    {"reportMissingImports", "reportMissingModuleSource"}
)


def fail(message: str) -> NoReturn:
    print(f"lint-ratchet: {message}", file=sys.stderr)
    raise SystemExit(2)


def rel_posix(raw_path: str, root: Path) -> str:
    norm_raw = posixpath.normpath(raw_path.replace("\\", "/"))
    norm_root = posixpath.normpath(root.as_posix())
    if norm_raw == norm_root:
        return "."
    if norm_raw.startswith(f"{norm_root}/"):
        return norm_raw.removeprefix(f"{norm_root}/")
    resolved_root = posixpath.normpath(root.resolve().as_posix())
    if norm_raw.startswith(f"{resolved_root}/"):
        return norm_raw.removeprefix(f"{resolved_root}/")
    return norm_raw.removeprefix("./")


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
    run_ruff = root / "scripts" / "run-ruff.sh"
    if not run_ruff.is_file():
        fail(f"missing pinned Ruff wrapper at {run_ruff}")
    result = run_tool(
        [
            "bash",
            str(run_ruff),
            "check",
            "--no-cache",
            "--preview",
            "--config",
            "lint.explicit-preview-rules=true",
            "--select",
            RUFF_STRICT_SELECT,
            "--ignore",
            "E501",
            "--output-format=json",
            ".",
        ],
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


def pinned_biome_version(root: Path) -> str:
    lockfile = root / "package-lock.json"
    if not lockfile.is_file():
        fail(f"missing {lockfile}")
    payload = parse_json(lockfile.read_text(encoding="utf-8"), "package-lock.json")
    if not isinstance(payload, dict):
        fail("package-lock.json is not an object")
    packages = cast(dict[str, object], payload).get("packages")
    if not isinstance(packages, dict):
        fail("package-lock.json missing packages map")
    pkg = cast(dict[str, object], packages).get("node_modules/@biomejs/biome")
    if not isinstance(pkg, dict) or not isinstance(
        cast(dict[str, object], pkg).get("version"), str
    ):
        fail("package-lock.json missing node_modules/@biomejs/biome version")
    return cast(str, cast(dict[str, object], pkg)["version"])


def resolve_biome(root: Path) -> str:
    pin = pinned_biome_version(root)
    candidates: list[str] = []
    local = root / "node_modules" / ".bin" / "biome"
    if local.is_file() and os.access(local, os.X_OK):
        candidates.append(str(local))
    on_path = shutil.which("biome")
    if on_path and on_path not in candidates:
        candidates.append(on_path)
    for candidate in candidates:
        ver = subprocess.run(
            [candidate, "--version"],
            capture_output=True,
            text=True,
            check=False,
        )
        if ver.returncode == 0 and ver.stdout.strip() == f"Version: {pin}":
            return candidate
    fail(
        f"pinned biome=={pin} not found at node_modules/.bin/biome or on PATH; run npm ci --ignore-scripts"
    )


def measure_biome(root: Path) -> Counter[str]:
    biome_bin = resolve_biome(root)
    only_flags = [f"--only={rule}" for rule in BIOME_BASELINED_RULES]
    result = run_tool(
        [
            biome_bin,
            "lint",
            "--reporter=json",
            "--max-diagnostics=none",
            *only_flags,
        ],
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
        if category not in BIOME_BASELINED_CATEGORIES and diag.get("severity") not in (
            "error",
            "warning",
        ):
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
        version_run = subprocess.run(
            [found, "--version"],
            capture_output=True,
            text=True,
            check=False,
        )
        if version_run.returncode == 0 and version_run.stdout.strip().startswith(
            f"pyright {PYRIGHT_VERSION}"
        ):
            return [found], {}
    uvx_bin = shutil.which("uvx")
    if uvx_bin:
        return (
            [uvx_bin, "--from", f"pyright=={PYRIGHT_VERSION}", "pyright"],
            {"PYRIGHT_PYTHON_FORCE_VERSION": PYRIGHT_VERSION},
        )
    fail(
        f"pinned pyright=={PYRIGHT_VERSION} not available (no matching pyright on PATH, no uvx)"
    )


def venv_python_path(venv_dir: Path) -> Path:
    unix = venv_dir / "bin" / "python"
    if unix.exists():
        return unix
    return venv_dir / "Scripts" / "python.exe"


def measure_pyright(root: Path) -> Counter[str]:
    cmd, extra_env = resolve_pyright()
    with tempfile.TemporaryDirectory() as tmp_venv:
        venv_dir = Path(tmp_venv)
        venv.create(venv_dir, with_pip=False)
        py_bin = venv_python_path(venv_dir)
        result = run_tool(
            [*cmd, "--pythonpath", str(py_bin), "--warnings", "--outputjson"],
            root,
            extra_env,
        )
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
        if diag.get("rule") in PYRIGHT_IGNORED_IMPORT_RULES:
            continue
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
