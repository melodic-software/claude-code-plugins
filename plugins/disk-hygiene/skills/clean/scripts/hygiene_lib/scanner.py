"""Read-only tree walker and home-root stdlib-shadowing annotations."""

from __future__ import annotations

import datetime as dt
import os
import secrets
import sys
from collections import Counter
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import hint_conditions
import ranking_signals

from hygiene_lib._runtime import engine
from hygiene_lib.advisory import directory_has_child
from hygiene_lib.constants import (
    ENGINE_ID,
    MAX_EMPTY_DIRECTORY_PATHS,
    SCAN_PROGRESS_INTERVAL,
    SCHEMA_VERSION,
    VCS_NAMES,
    HygieneError,
)
from hygiene_lib.policy_rules import (
    _matching_validated_hints,
    apply_in_flight_refs,
    apply_rules,
    validate_hint,
)
from hygiene_lib.protection import (
    _CasefoldedNames,
    _casefold_names,
    consumer_protection_matches,
    protection_matches_field,
)
from hygiene_lib.rollup import (
    accumulate_child_rollup,
    child_rollup_rows,
    children_rollup,
    empty_directory_paths,
    empty_file_count,
    entry_is_empty_directory,
    entry_logical_file_bytes,
    entry_reclaimable_local_bytes,
    metadata,
    reclaimable_local_bytes,
)
from hygiene_lib.root_children import root_child_names_case_sensitive

_TOP_OVERFLOW_CHILDREN_DISPLAYED = 5


@dataclass
class _ScanWalkState:
    target: Path
    policy: dict[str, Any]
    max_depth: int | None
    sizes_only: bool
    exact_names: _CasefoldedNames
    hints: list[dict[str, Any]]
    known_system_roots: tuple[Path, ...]
    known_mounts: set[Path]
    root_children_sensitive: bool
    allowed_root_children: set[str] | None
    repositories: list[Path]
    entries: list[dict[str, Any]] = field(default_factory=list)
    child_totals: dict[str, dict[str, Any]] = field(default_factory=dict)
    empty_directory_total: int = 0
    empty_directory_sample: list[str] = field(default_factory=list)
    inventoried: int = 0
    reclaimable_total: int = 0
    empty_files: int = 0
    not_walked_paths: set[str] = field(default_factory=set)
    errors: list[dict[str, str]] = field(default_factory=list)
    truncated: list[str] = field(default_factory=list)
    unwalked_reasons: dict[str, str] = field(default_factory=dict)
    node_cache: dict[tuple[Path, bool | None], tuple[str, ...]] = field(
        default_factory=dict
    )


def _raise_entry_cap_error(state: _ScanWalkState, relative: str) -> None:
    cap = engine.MAX_SNAPSHOT_ENTRIES
    by_child = Counter(entry["path"].split("/", 1)[0] for entry in state.entries)
    in_progress = relative.split("/", 1)[0]
    largest = ", ".join(
        f"{name} ({count}{', walk in progress' if name == in_progress else ''})"
        for name, count in by_child.most_common(_TOP_OVERFLOW_CHILDREN_DISPLAYED)
    )
    raise HygieneError(
        f"snapshot exceeds {cap} entries; "
        f"largest top-level children by entries so far: {largest}. "
        "The child still being walked is a lower bound; children not yet "
        "reached are not counted. Size candidates with --sizes-only (no "
        "entry cap), then rerun with --root-children --root-child <name> "
        "on bounded children or with --max-depth"
    )


def _record_scanned_entry(
    state: _ScanWalkState,
    path: Path,
    relative: str,
    kind: str,
    data: dict[str, Any],
    protections: list[str],
    consumer_matches: list[dict[str, str]],
    descendants: int,
) -> None:
    if not state.sizes_only and len(state.entries) >= engine.MAX_SNAPSHOT_ENTRIES:
        _raise_entry_cap_error(state, relative)
    state.inventoried += 1
    if "not-walked" in data["size_qualifiers"]:
        state.not_walked_paths.add(relative)
    if state.sizes_only:
        record = {"path": relative, **data}
        accumulate_child_rollup(state.child_totals, record)
        state.reclaimable_total += entry_reclaimable_local_bytes(record) or 0
        if kind == "file" and data["logical_size"] == 0:
            state.empty_files += 1
        is_empty_dir = (
            descendants == 0
            and kind == "directory"
            and entry_is_empty_directory(record, parents_with_children=set())
        )
        if is_empty_dir:
            state.empty_directory_total += 1
            state.empty_directory_sample.append(relative)
            if len(state.empty_directory_sample) >= 2 * MAX_EMPTY_DIRECTORY_PATHS:
                state.empty_directory_sample[:] = sorted(state.empty_directory_sample)[
                    :MAX_EMPTY_DIRECTORY_PATHS
                ]
    else:
        state.entries.append(
            {
                "path": relative,
                **data,
                "hints": _matching_validated_hints(
                    relative, path.name, state.hints, kind
                ),
                "protected_reasons": sorted(set(protections)),
                **protection_matches_field(consumer_matches),
            }
        )
    if state.inventoried % SCAN_PROGRESS_INTERVAL == 0:
        print(f"scanned {state.inventoried} entries...", file=sys.stderr)


def _visit_directory(
    state: _ScanWalkState, directory: Path, depth: int = 1
) -> int | None:
    total = 0
    try:
        with os.scandir(directory) as iterator:
            children = sorted(iterator, key=lambda entry: entry.name.casefold())
    except OSError as exc:
        state.errors.append(
            {"path": directory.relative_to(state.target).as_posix(), "error": str(exc)}
        )
        return None
    for child in children:
        path = Path(child.path)
        child_key = (
            child.name if state.root_children_sensitive else child.name.casefold()
        )
        is_unselected_root_child = (
            state.allowed_root_children is not None
            and depth == 1
            and directory == state.target
            and child_key not in state.allowed_root_children
        )
        if is_unselected_root_child:
            state.unwalked_reasons[child.name] = "root-child-unselected"
            continue
        relative = path.relative_to(state.target).as_posix()
        protections = engine.hard_protection(
            path,
            state.target,
            state.exact_names,
            state.known_mounts,
            known_system_roots=state.known_system_roots,
            node_cache=state.node_cache,
        )
        if path.name.casefold() in VCS_NAMES:
            state.repositories.append(path.parent.resolve())
        consumer_matches = consumer_protection_matches(
            path, state.target, state.policy["additional_protected_path_globs"]
        )
        if consumer_matches:
            protections.append("consumer-protected-path")
        descendants = 0
        try:
            if engine.is_linkish(path):
                kind = "link"
                data = metadata(path, kind)
            elif child.is_dir(follow_symlinks=False):
                kind = "directory"
                info = path.lstat()
                subtotal: int | None = 0
                cut: str | None = None
                if not state.sizes_only and path.name.casefold() in VCS_NAMES:
                    cut = "vcs-boundary"
                elif not state.sizes_only and protections:
                    cut = "protected"
                elif state.max_depth is not None and depth >= state.max_depth:
                    if directory_has_child(path):
                        cut = "depth-cut"
                else:
                    before = state.inventoried
                    subtotal = _visit_directory(state, path, depth + 1)
                    descendants = state.inventoried - before
                    if subtotal is None:
                        state.unwalked_reasons[relative] = "scan-error"
                if cut is not None:
                    subtotal = None
                    state.truncated.append(relative)
                    state.unwalked_reasons[relative] = cut
                data = metadata(
                    path, kind, subtotal, walked=subtotal is not None, info=info
                )
                if subtotal is not None:
                    total += subtotal
            elif child.is_file(follow_symlinks=False):
                kind = "file"
                data = metadata(path, kind)
                total += entry_logical_file_bytes(data)
            else:
                kind = "other"
                data = metadata(path, kind)
        except OSError as exc:
            state.errors.append({"path": relative, "error": str(exc)})
            state.unwalked_reasons[relative] = "scan-error"
            continue
        _record_scanned_entry(
            state,
            path,
            relative,
            kind,
            data,
            protections,
            consumer_matches,
            descendants,
        )
    return total


def scan_tree(
    target: Path,
    policy: dict[str, Any],
    max_depth: int | None = None,
    *,
    root_children: list[str] | None = None,
    sizes_only: bool = False,
    in_flight_refs: list[dict[str, str]] | None = None,
) -> dict[str, Any]:
    repositories, repo_errors = engine.discover_enclosing_git(target)
    hints = list(policy["hints"])
    for hint in hints:
        validate_hint(hint)
    known_system_roots = tuple(root.absolute() for root in engine.system_roots())
    known_mounts, mount_error = engine.linux_mount_points()
    root_children_sensitive = root_child_names_case_sensitive()
    if root_children is None:
        allowed_root_children: set[str] | None = None
    elif root_children_sensitive:
        allowed_root_children = set(root_children)
    else:
        allowed_root_children = {name.casefold() for name in root_children}
    state = _ScanWalkState(
        target=target,
        policy=policy,
        max_depth=max_depth,
        sizes_only=sizes_only,
        exact_names=_casefold_names(policy["protected_exact_names"]),
        hints=hints,
        known_system_roots=known_system_roots,
        known_mounts=known_mounts,
        root_children_sensitive=root_children_sensitive,
        allowed_root_children=allowed_root_children,
        repositories=repositories,
    )
    if mount_error:
        state.errors.append({"path": ".", "error": mount_error})

    total_size = _visit_directory(state, target)
    if total_size is None:
        total_size = 0
        state.truncated.append(".")
    repositories = sorted(set(state.repositories))
    error_paths = {
        item["path"]
        for item in state.errors
        if isinstance(item, dict) and isinstance(item.get("path"), str)
    }
    stdlib_shadowing: list[dict[str, Any]] = []
    review_ranking: dict[str, Any] | None = None
    if not sizes_only:
        engine.annotate_tracked(
            state.entries, target, repositories, state.truncated, repo_errors
        )
        hint_conditions.apply(
            state.entries,
            policy["hints"],
            target,
            engine.user_home(),
            set(state.truncated) | error_paths,
        )
        apply_rules(
            state.entries, policy.get("rules", []), set(state.truncated) | error_paths
        )
        apply_in_flight_refs(state.entries, target, in_flight_refs or [])
        stdlib_shadowing = annotate_stdlib_shadowing(state.entries, target)
        review_ranking = ranking_signals.annotate(state.entries)
    target_identity = metadata(target, "directory", total_size)
    if state.truncated:
        target_identity["size_qualifiers"] = sorted(
            set(target_identity["size_qualifiers"] + ["not-walked"])
        )
    unknown_paths = set(state.truncated) | error_paths | state.not_walked_paths
    if sizes_only:
        reclaimable = state.reclaimable_total
        empty_directories_total = state.empty_directory_total
        empty_directories = sorted(state.empty_directory_sample)[
            :MAX_EMPTY_DIRECTORY_PATHS
        ]
        empty_files_total = state.empty_files
        rollup_rows = child_rollup_rows(
            state.child_totals, unknown_paths, state.unwalked_reasons
        )
    else:
        reclaimable = reclaimable_local_bytes(state.entries)
        all_empty_directories = empty_directory_paths(
            state.entries, error_paths=error_paths
        )
        empty_directories_total = len(all_empty_directories)
        empty_directories = all_empty_directories[:MAX_EMPTY_DIRECTORY_PATHS]
        empty_files_total = empty_file_count(state.entries)
        rollup_rows = children_rollup(
            state.entries,
            unknown_paths=unknown_paths,
            unwalked_reasons=state.unwalked_reasons,
        )
    payload: dict[str, Any] = {
        "schema_version": SCHEMA_VERSION,
        "engine": ENGINE_ID,
        "session_nonce": secrets.token_hex(16),
        "created_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "platform": engine.os_key(),
        "target": str(target),
        "target_identity": target_identity,
        "target_logical_bytes": total_size,
        "target_reclaimable_local_bytes": reclaimable,
        "empty_directory_count": empty_directories_total,
        "empty_directory_paths": empty_directories,
        "empty_directory_paths_truncated": empty_directories_total
        > MAX_EMPTY_DIRECTORY_PATHS,
        "empty_file_count": empty_files_total,
        "policy": policy,
        "repositories": [str(repo) for repo in repositories],
        "repository_errors": repo_errors,
        "errors": state.errors,
        "max_depth": max_depth,
        "truncated_paths": sorted(state.truncated),
        "truncation_reasons": {
            **dict.fromkeys(sorted(state.truncated), "scan-error"),
            **dict(sorted(state.unwalked_reasons.items())),
        },
        "totals_are_lower_bounds": bool(
            state.truncated or state.unwalked_reasons or root_children is not None
        ),
        "stdlib_shadowing": stdlib_shadowing,
        "children_rollup": rollup_rows,
        "entries": sorted(state.entries, key=lambda entry: entry["path"]),
    }
    if review_ranking is not None:
        payload["review_ranking"] = review_ranking
    if sizes_only:
        payload["inventory_mode"] = "sizes-only"
        payload["rollup_precision"] = "partial" if unknown_paths else "exact"
    if root_children is not None:
        payload["root_children_mode"] = True
        payload["root_children_selected"] = list(root_children)
    return payload


def bytecode_module_names(directory: Path) -> list[str] | None:
    try:
        with os.scandir(directory) as iterator:
            names = [entry.name for entry in iterator]
    except OSError:
        return None
    return sorted({name.split(".", 1)[0] for name in names if name.endswith(".pyc")})


def annotate_stdlib_shadowing(
    entries: list[dict[str, Any]], target: Path
) -> list[dict[str, Any]]:
    """Flag user-home-root ``*.py`` files whose stem is a stdlib module name."""
    home = engine.user_home()
    if home is None:
        return []
    try:
        home_relative = home.resolve().relative_to(target.resolve()).as_posix()
    except (OSError, ValueError):
        return []
    prefix = "" if home_relative == "." else f"{home_relative}/"
    fold = str.casefold if sys.platform == "win32" else str
    folded_prefix = fold(prefix)
    children: dict[str, dict[str, Any]] = {}
    for entry in entries:
        path = entry["path"]
        if fold(path).startswith(folded_prefix) and "/" not in path[len(prefix) :]:
            children[path[len(prefix) :]] = entry
    # The default sys.meta_path tries the built-in finder before the import-path finder.
    # https://docs.python.org/3/reference/import.html#the-meta-path
    stdlib = sys.stdlib_module_names - set(sys.builtin_module_names)
    shadows: dict[str, dict[str, Any]] = {}
    for name, entry in children.items():
        stem, dot, suffix = name.rpartition(".")
        stem = fold(stem)
        if (
            entry.get("kind") in ("file", "link")
            and dot
            and fold(suffix) == "py"
            and stem in stdlib
        ):
            shadows[stem] = entry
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
    folded_compiled = {fold(module) for module in compiled or []}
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
