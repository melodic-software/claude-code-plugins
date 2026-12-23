#!/usr/bin/env python3
"""Measure per-file lint violations for Ruff, Biome, and Pyright ratchets.

Prints ``<path> violations=<n>`` lines to stdout and exits 0 whenever the tool
ran cleanly, or exits 2 if the tool crashed or failed to parse its config.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import posixpath
import shutil
import signal
import subprocess
import sys
import tempfile
import venv
from collections import Counter
from collections.abc import Callable
from pathlib import Path
from types import FrameType
from typing import NamedTuple, NoReturn, cast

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
RATCHET_COUNTER_NAMES = {
    "ruff": "ruff-violations",
    "biome": "biome-violations",
}
RATCHET_LINTER_EXTENSIONS = {
    "ruff": frozenset({".py"}),
    "biome": frozenset({".js", ".mjs", ".cjs", ".ts", ".tsx", ".jsx"}),
}


class Diagnostic(NamedTuple):
    path: str
    line: int | None
    code: str
    message: str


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
        return subprocess.run(  # noqa: S603  # runs pinned repo linter/tool commands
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


def _extract_int(mapping: object, key: str) -> int | None:
    if not isinstance(mapping, dict):
        return None
    value = cast(dict[str, object], mapping).get(key)
    if isinstance(value, int) and not isinstance(value, bool):
        return value
    return None


def collect_ruff_diagnostics(
    root: Path,
    targets: list[str] | None = None,
) -> list[Diagnostic]:
    run_ruff = root / "scripts" / "run-ruff.sh"
    if not run_ruff.is_file():
        fail(f"missing pinned Ruff wrapper at {run_ruff}")
    cmd = [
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
    ]
    if targets is None:
        cmd.append(".")
    else:
        cmd.extend(["--force-exclude", "--", *targets])
    result = run_tool(cmd, root)
    if result.returncode not in (0, 1):
        fail(f"ruff exited {result.returncode}: {result.stderr.strip()}")
    items = parse_json(result.stdout or "[]", "ruff")
    if not isinstance(items, list):
        fail("ruff JSON output is not a list")
    diagnostics: list[Diagnostic] = []
    for raw_item in cast(list[object], items):
        if not isinstance(raw_item, dict):
            fail("ruff diagnostic entry is not an object")
        item = cast(dict[str, object], raw_item)
        filename = item.get("filename")
        if not isinstance(filename, str) or not filename:
            fail("ruff diagnostic entry missing filename")
        code = str(item.get("code") or item.get("name") or "ruff")
        message = str(item.get("message") or "")
        line = _extract_int(item.get("location"), "row")
        diagnostics.append(Diagnostic(rel_posix(filename, root), line, code, message))
    return diagnostics


def measure_ruff(root: Path) -> Counter[str]:
    return Counter(diag.path for diag in collect_ruff_diagnostics(root))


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
        ver = subprocess.run(  # noqa: S603  # probes resolved biome binary version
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


def collect_biome_diagnostics(
    root: Path,
    targets: list[str] | None = None,
) -> list[Diagnostic]:
    biome_bin = resolve_biome(root)
    only_flags = [f"--only={rule}" for rule in BIOME_BASELINED_RULES]
    cmd = [
        biome_bin,
        "lint",
        "--reporter=json",
        "--max-diagnostics=none",
        *only_flags,
    ]
    if targets is not None:
        cmd.extend(["--no-errors-on-unmatched", *targets])
    result = run_tool(cmd, root)
    if result.returncode not in (0, 1):
        fail(f"biome exited {result.returncode}: {result.stderr.strip()}")
    payload = parse_json(result.stdout, "biome")
    if not isinstance(payload, dict):
        fail("biome JSON output is not an object")
    payload_map = cast(dict[str, object], payload)
    raw_diags = payload_map.get("diagnostics")
    if not isinstance(raw_diags, list):
        fail("biome JSON output missing diagnostics list")
    diagnostics: list[Diagnostic] = []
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
        start = (
            cast(dict[str, object], location).get("start")
            if isinstance(location, dict)
            else None
        )
        line = _extract_int(start, "line")
        code = category.removeprefix("lint/") or "biome"
        message = str(diag.get("message") or diag.get("description") or "")
        diagnostics.append(Diagnostic(rel_posix(raw_path, root), line, code, message))
    return diagnostics


def measure_biome(root: Path) -> Counter[str]:
    return Counter(diag.path for diag in collect_biome_diagnostics(root))


def resolve_pyright() -> tuple[list[str], dict[str, str]]:
    found = shutil.which("pyright")
    if found:
        version_run = subprocess.run(  # noqa: S603  # probes resolved pyright binary version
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
        venv.create(venv_dir, with_pip=False, symlinks=os.name != "nt")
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
COLLECTORS: dict[str, Callable[[Path, list[str] | None], list[Diagnostic]]] = {
    "ruff": collect_ruff_diagnostics,
    "biome": collect_biome_diagnostics,
}


def filter_target_files(
    root: Path,
    raw_paths: list[str],
    extensions: frozenset[str],
) -> list[str]:
    matched: set[str] = set()
    for raw in raw_paths:
        if not raw:
            continue
        rel = rel_posix(raw, root)
        if (
            not rel
            or rel in (".", "..")
            or rel.startswith("../")
            or posixpath.isabs(rel)
        ):
            continue
        if Path(rel).suffix.lower() not in extensions:
            continue
        if (root / rel).is_file():
            matched.add(rel)
    return sorted(matched)


def _parse_ceilings_map(raw_ceilings: object, label: str) -> dict[str, int | float]:
    if not isinstance(raw_ceilings, dict):
        fail(f"{label} ceilings is not an object")
    ceilings: dict[str, int | float] = {}
    for file_path, value in cast(dict[object, object], raw_ceilings).items():
        if (
            not isinstance(file_path, str)
            or not isinstance(value, (int, float))
            or isinstance(value, bool)
            or not math.isfinite(value)
            or value < 0
        ):
            fail(f"{label} ceiling for {file_path!r} is invalid")
        ceilings[file_path] = value
    return ceilings


def load_ceilings(
    ratchet_path: Path, counter_name: str, *, allow_missing: bool = False
) -> dict[str, int | float]:
    try:
        raw = ratchet_path.read_text(encoding="utf-8")
    except OSError as error:
        fail(f"cannot read ratchet file {ratchet_path}: {error}")
    payload = parse_json(raw, str(ratchet_path))
    if not isinstance(payload, dict):
        fail(f"{ratchet_path} is not a JSON object")
    raw_counters = cast(dict[str, object], payload).get("counters")
    if not isinstance(raw_counters, list):
        fail(f"{ratchet_path} missing counters list")
    for raw_counter in cast(list[object], raw_counters):
        if not isinstance(raw_counter, dict):
            continue
        counter = cast(dict[str, object], raw_counter)
        if counter.get("name") == counter_name:
            return _parse_ceilings_map(
                counter.get("ceilings"), f"{ratchet_path} ({counter_name})"
            )
    if allow_missing:
        return {}
    fail(f"{ratchet_path} missing counter {counter_name!r}")


def _format_diagnostic(diag: Diagnostic) -> str:
    loc = f"{diag.path}:{diag.line}" if diag.line is not None else diag.path
    if diag.message:
        return f"  {loc} {diag.code}: {diag.message}"
    return f"  {loc} {diag.code}"


def check_ratchet(
    linter: str,
    root: Path,
    ratchet_path: Path,
    raw_paths: list[str],
    *,
    allow_missing_counter: bool = False,
) -> int:
    if linter not in RATCHET_COUNTER_NAMES:
        supported = ", ".join(sorted(RATCHET_COUNTER_NAMES))
        fail(f"--check-ratchet is only supported for {supported}")
    targets = filter_target_files(root, raw_paths, RATCHET_LINTER_EXTENSIONS[linter])
    if not targets:
        return 0
    resolved_ratchet = (
        ratchet_path if ratchet_path.is_absolute() else root / ratchet_path
    )
    counter_name = RATCHET_COUNTER_NAMES[linter]
    ceilings = load_ceilings(
        resolved_ratchet, counter_name, allow_missing=allow_missing_counter
    )
    diagnostics = COLLECTORS[linter](root, targets)
    target_set = set(targets)
    by_file: dict[str, list[Diagnostic]] = {}
    for diag in diagnostics:
        if diag.path in target_set:
            by_file.setdefault(diag.path, []).append(diag)
    failed = False
    for path in targets:
        file_diags = by_file.get(path, [])
        actual = len(file_diags)
        ceiling = ceilings.get(path, 0)
        if actual > ceiling:
            failed = True
            print(
                f"ABOVE  {counter_name}: {path} violations={actual} > ceiling {ceiling}",
                file=sys.stderr,
            )
            for diag in file_diags:
                print(_format_diagnostic(diag), file=sys.stderr)
    return 1 if failed else 0


def _read_null_paths() -> list[str]:
    raw = sys.stdin.buffer.read()
    return [
        entry.decode("utf-8", errors="surrogateescape")
        for entry in raw.split(b"\0")
        if entry
    ]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("linter", choices=sorted(MEASURERS))
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--check-ratchet", type=Path, default=None)
    parser.add_argument("--files", nargs="*", default=[])
    parser.add_argument("--files-from-null", action="store_true")
    parser.add_argument("--allow-missing-counter", action="store_true")
    args = parser.parse_args(argv)
    linter = cast(str, args.linter)
    root = cast(Path, args.root).resolve()
    ratchet_path = cast(Path | None, args.check_ratchet)
    file_args = cast(list[str], args.files)
    from_null = cast(bool, args.files_from_null)
    allow_missing = cast(bool, args.allow_missing_counter)
    if ratchet_path is not None:
        raw_paths = list(file_args)
        if from_null:
            raw_paths.extend(_read_null_paths())
        return check_ratchet(
            linter,
            root,
            ratchet_path,
            raw_paths,
            allow_missing_counter=allow_missing,
        )
    if file_args or from_null:
        fail("--files and --files-from-null require --check-ratchet")
    counts = MEASURERS[linter](root)
    for path in sorted(counts):
        if counts[path] > 0:
            print(f"{path} violations={counts[path]}")
    return 0


def exit_on_signal(signum: int, _frame: FrameType | None) -> NoReturn:
    """Unwind, so that a run lib/ratchet.py stops at its timeout still removes its
    temporary Python environment. The default action of SIGTERM skips that."""
    raise SystemExit(128 + signum)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, exit_on_signal)
    raise SystemExit(main())
