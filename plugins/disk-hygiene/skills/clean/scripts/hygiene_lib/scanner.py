"""Read-only tree walker for bounded disk-hygiene snapshots."""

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
    _casefold_names,
    _CasefoldedNames,
    consumer_protection_matches,
    protection_matches_field,
)
from hygiene_lib.rollup import (
    accumulate_child_rollup,
    child_rollup_name,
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
from hygiene_lib.root_children import root_child_key, root_child_names_case_sensitive
from hygiene_lib.stdlib_shadowing import annotate_stdlib_shadowing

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
    parents_of_unread: set[str] = field(default_factory=set)
    errors: list[dict[str, str]] = field(default_factory=list)
    truncated: list[str] = field(default_factory=list)
    unwalked_reasons: dict[str, str] = field(default_factory=dict)
    node_cache: dict[tuple[Path, bool | None], tuple[str, ...]] = field(
        default_factory=dict
    )


def _raise_entry_cap_error(state: _ScanWalkState, relative: str) -> None:
    cap = engine.MAX_SNAPSHOT_ENTRIES
    by_child = Counter(child_rollup_name(entry["path"]) for entry in state.entries)
    in_progress = child_rollup_name(relative)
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


@dataclass(frozen=True)
class _ScannedEntry:
    path: Path
    relative: str
    kind: str
    data: dict[str, Any]
    protections: list[str]
    consumer_matches: list[dict[str, str]]
    descendants: int


def _record_scanned_entry(state: _ScanWalkState, item: _ScannedEntry) -> None:
    if not state.sizes_only and len(state.entries) >= engine.MAX_SNAPSHOT_ENTRIES:
        _raise_entry_cap_error(state, item.relative)
    state.inventoried += 1
    if "not-walked" in item.data["size_qualifiers"]:
        state.not_walked_paths.add(item.relative)
    if state.sizes_only:
        record = {"path": item.relative, **item.data}
        accumulate_child_rollup(state.child_totals, record)
        state.reclaimable_total += entry_reclaimable_local_bytes(record) or 0
        if item.kind == "file" and item.data["logical_size"] == 0:
            state.empty_files += 1
        is_empty_dir = (
            item.descendants == 0
            and item.relative not in state.parents_of_unread
            and item.kind == "directory"
            and entry_is_empty_directory(record, parents_with_children=set())
        )
        if is_empty_dir:
            state.empty_directory_total += 1
            state.empty_directory_sample.append(item.relative)
            if len(state.empty_directory_sample) >= 2 * MAX_EMPTY_DIRECTORY_PATHS:
                state.empty_directory_sample[:] = sorted(state.empty_directory_sample)[
                    :MAX_EMPTY_DIRECTORY_PATHS
                ]
    else:
        state.entries.append(
            {
                "path": item.relative,
                **item.data,
                "hints": _matching_validated_hints(
                    item.relative, item.path.name, state.hints, item.kind
                ),
                "protected_reasons": sorted(set(item.protections)),
                **protection_matches_field(item.consumer_matches),
            }
        )
    if state.inventoried % SCAN_PROGRESS_INTERVAL == 0:
        print(f"scanned {state.inventoried} entries...", file=sys.stderr)


def _scan_directory_child(
    state: _ScanWalkState,
    path: Path,
    relative: str,
    depth: int,
    protections: list[str],
) -> tuple[dict[str, Any], int, int]:
    info = path.lstat()
    subtotal: int | None = 0
    descendants = 0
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
    data = metadata(path, "directory", subtotal, walked=subtotal is not None, info=info)
    return data, (subtotal or 0), descendants


def _stat_child(
    state: _ScanWalkState,
    child: os.DirEntry[str],
    relative: str,
    depth: int,
    protections: list[str],
) -> tuple[str, dict[str, Any], int, int]:
    path = Path(child.path)
    if engine.is_linkish(path):
        return "link", metadata(path, "link"), 0, 0
    if child.is_dir(follow_symlinks=False):
        data, added, descendants = _scan_directory_child(
            state, path, relative, depth, protections
        )
        return "directory", data, added, descendants
    if child.is_file(follow_symlinks=False):
        data = metadata(path, "file")
        return "file", data, entry_logical_file_bytes(data), 0
    return "other", metadata(path, "other"), 0, 0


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
        child_key = root_child_key(child.name, state.root_children_sensitive)
        is_unselected_root_child = (
            state.allowed_root_children is not None
            and depth == 1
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
        try:
            kind, data, added, descendants = _stat_child(
                state, child, relative, depth, protections
            )
        except OSError as exc:
            state.errors.append({"path": relative, "error": str(exc)})
            state.unwalked_reasons[relative] = "scan-error"
            state.parents_of_unread.add(directory.relative_to(state.target).as_posix())
            continue
        finally:
            state.node_cache.pop((path, None), None)
        total += added
        _record_scanned_entry(
            state,
            _ScannedEntry(
                path=path,
                relative=relative,
                kind=kind,
                data=data,
                protections=protections,
                consumer_matches=consumer_matches,
                descendants=descendants,
            ),
        )
    return total


def _assemble_scan_rollup(
    state: _ScanWalkState,
    error_paths: set[str],
    unknown_paths: set[str],
) -> tuple[int, int, list[str], int, list[dict[str, Any]]]:
    if state.sizes_only:
        return (
            state.reclaimable_total,
            state.empty_directory_total,
            sorted(state.empty_directory_sample)[:MAX_EMPTY_DIRECTORY_PATHS],
            state.empty_files,
            child_rollup_rows(
                state.child_totals, unknown_paths, state.unwalked_reasons
            ),
        )
    all_empty_directories = empty_directory_paths(
        state.entries, error_paths=error_paths | state.parents_of_unread
    )
    return (
        reclaimable_local_bytes(state.entries),
        len(all_empty_directories),
        all_empty_directories[:MAX_EMPTY_DIRECTORY_PATHS],
        empty_file_count(state.entries),
        children_rollup(
            state.entries,
            unknown_paths=unknown_paths,
            unwalked_reasons=state.unwalked_reasons,
        ),
    )


def _allowed_root_children(
    root_children: list[str] | None, sensitive: bool
) -> set[str] | None:
    if root_children is None:
        return None
    return {root_child_key(name, sensitive) for name in root_children}


def scan_tree(
    target: Path,
    policy: dict[str, Any],
    max_depth: int | None = None,
    **options: Any,
) -> dict[str, Any]:
    root_children: list[str] | None = options.pop("root_children", None)
    sizes_only = bool(options.pop("sizes_only", False))
    in_flight_refs: list[dict[str, str]] | None = options.pop("in_flight_refs", None)
    if options:
        unexpected = ", ".join(sorted(options))
        raise TypeError(f"scan_tree() got unexpected keyword arguments: {unexpected}")
    repositories, repo_errors = engine.discover_enclosing_git(target)
    hints = list(policy["hints"])
    for hint in hints:
        validate_hint(hint)
    known_system_roots = tuple(root.absolute() for root in engine.system_roots())
    known_mounts, mount_error = engine.linux_mount_points()
    root_children_sensitive = root_child_names_case_sensitive()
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
        allowed_root_children=_allowed_root_children(
            root_children, root_children_sensitive
        ),
        repositories=repositories,
    )
    if mount_error:
        state.errors.append({"path": ".", "error": mount_error})

    total_size = _visit_directory(state, target)
    if total_size is None:
        total_size = 0
        state.truncated.append(".")
    repositories = sorted(set(state.repositories))
    error_paths = {item["path"] for item in state.errors}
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
    (
        reclaimable,
        empty_directories_total,
        empty_directories,
        empty_files_total,
        rollup_rows,
    ) = _assemble_scan_rollup(state, error_paths, unknown_paths)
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
