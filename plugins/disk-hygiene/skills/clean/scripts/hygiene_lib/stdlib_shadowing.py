"""Home-root Python stdlib-shadowing detection and bytecode-cache annotation."""

from __future__ import annotations

import os
import sys
from collections.abc import Callable
from pathlib import Path
from typing import Any

from hygiene_lib._runtime import engine


def bytecode_module_names(directory: Path) -> list[str] | None:
    try:
        with os.scandir(directory) as iterator:
            names = [entry.name for entry in iterator]
    except OSError:
        return None
    return sorted({name.split(".", 1)[0] for name in names if name.endswith(".pyc")})


def _home_root_children(
    entries: list[dict[str, Any]], target: Path, fold: Callable[[str], str]
) -> dict[str, dict[str, Any]] | None:
    home = engine.user_home()
    if home is None:
        return None
    try:
        home_relative = home.resolve().relative_to(target.resolve()).as_posix()
    except (OSError, ValueError):
        return None
    prefix = "" if home_relative == "." else f"{home_relative}/"
    folded_prefix = fold(prefix)
    children: dict[str, dict[str, Any]] = {}
    for entry in entries:
        path = entry["path"]
        if fold(path).startswith(folded_prefix) and "/" not in path[len(prefix) :]:
            children[path[len(prefix) :]] = entry
    return children


def _annotate_bytecode_cache(
    children: dict[str, dict[str, Any]],
    shadows: dict[str, dict[str, Any]],
    target: Path,
    fold: Callable[[str], str],
) -> tuple[dict[str, Any] | None, set[str]]:
    cache = children.get("__pycache__")
    compiled: list[str] | None = None
    folded_children = {fold(name): entry for name, entry in children.items()}
    if cache is not None and cache.get("kind") == "directory":
        compiled = bytecode_module_names(target / cache["path"])
        if compiled is not None:
            cache["bytecode_sources"] = [
                {
                    "module": module,
                    "source": folded_children.get(fold(f"{module}.py"), {}).get("path"),
                    "shadows_stdlib": fold(module) in shadows,
                }
                for module in compiled
            ]
    return cache, {fold(module) for module in compiled or []}


def annotate_stdlib_shadowing(
    entries: list[dict[str, Any]], target: Path
) -> list[dict[str, Any]]:
    """Flag user-home-root ``*.py`` files whose stem is a stdlib module name."""
    fold = str.casefold if sys.platform == "win32" else str
    children = _home_root_children(entries, target, fold)
    if children is None:
        return []
    # The default sys.meta_path tries the built-in finder before the import-path finder.
    # https://docs.python.org/3/reference/import.html#the-meta-path
    stdlib = sys.stdlib_module_names - set(sys.builtin_module_names)
    shadows: dict[str, dict[str, Any]] = {}
    for name, entry in children.items():
        stem, dot, suffix = name.rpartition(".")
        stem = fold(stem)
        is_shadow = (
            entry.get("kind") in ("file", "link")
            and bool(dot)
            and fold(suffix) == "py"
            and stem in stdlib
        )
        if is_shadow:
            shadows[stem] = entry
    cache, folded_compiled = _annotate_bytecode_cache(children, shadows, target, fold)
    findings = []
    for module, entry in sorted(shadows.items()):
        has_bytecode = module in folded_compiled
        entry["advisories"] = [
            {
                "id": "stdlib-module-shadow",
                "module": module,
                "reason": (
                    f"Shadows the standard-library module '{module}' for Python "
                    "started from the home directory with -c, -m, or the REPL. "
                    "Rename or move the file; deleting its bytecode cache does "
                    "not help, because the next import rebuilds it."
                ),
            }
        ]
        findings.append(
            {
                "path": entry["path"],
                "module": module,
                "bytecode_cache": cache["path"] if has_bytecode and cache else None,
            }
        )
    return findings
