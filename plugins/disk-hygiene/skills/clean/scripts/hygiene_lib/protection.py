"""Protected-name matching, protection globs, and hard-protection checks."""

from __future__ import annotations

import stat
from collections.abc import Callable, Iterable
from pathlib import Path
from typing import Any

import policy_cascade

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    FILE_ATTRIBUTE_REPARSE_POINT,
    SHELL_FOLDER_NAMES,
    VCS_NAMES,
    HygieneError,
)
from hygiene_lib.platform_fs import (
    VIRTUAL_DISK_PROBE_ERRORS,
    _same_directory,
    is_within,
)

glob_matches = policy_cascade.glob_matches
protection_glob_pattern = policy_cascade.protection_glob_pattern
protection_glob_entry = policy_cascade.protection_glob_entry
merge_protection_matches = policy_cascade.merge_protection_matches
protection_matches_field = policy_cascade.protection_matches_field
protection_glob_is_absolute = policy_cascade.protection_glob_is_absolute
consumer_protection_matches = policy_cascade.consumer_protection_matches


def _validate_protection_glob_entry(entry: Any) -> None:
    try:
        policy_cascade._validate_protection_glob_entry(entry)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


class _CasefoldedNames(frozenset):
    """Marker frozenset whose elements are already casefolded."""


def _casefold_names(exact_names: Iterable[str]) -> _CasefoldedNames:
    if isinstance(exact_names, _CasefoldedNames):
        return exact_names
    return _CasefoldedNames(value.casefold() for value in exact_names)


def has_protected_name(path: Path, exact_names: Iterable[str]) -> bool:
    name = path.name.casefold()
    folded = _casefold_names(exact_names)
    return (
        name in folded
        or name.startswith("ntuser.dat")
        or any(
            glob_matches(name, pattern)
            for pattern in engine.baseline_protected_name_globs()
        )
    )


def has_placed_protected_name(
    path: Path, exact_names: Iterable[str], target: Path
) -> bool:
    """``has_protected_name``, with shell-folder names protected only where one can live."""
    name = path.name.casefold()
    if any(
        name == known.name.casefold() and _same_directory(path, known)
        for known in engine.known_shell_folder_paths()
    ):
        return True
    if not has_protected_name(path, exact_names):
        return False
    if path.name.casefold() not in SHELL_FOLDER_NAMES:
        return True
    return _same_directory(path.parent, target) or _same_directory(
        path.parent, engine.user_home()
    )


def has_protected_path_component(path: Path, exact_names: Iterable[str]) -> bool:
    folded = _casefold_names(exact_names)
    return any(
        has_protected_name(candidate, folded)
        for candidate in (path, *path.parents)
        if candidate.parent != candidate
    )


def snapshot_protection_globs(snapshot: dict[str, Any]) -> list[dict[str, str]]:
    entries = (
        protection_glob_entry(entry)
        for entry in snapshot.get("policy", {}).get(
            "additional_protected_path_globs", []
        )
    )
    return [entry for entry in entries if entry is not None]


def is_unlinkable_inner_link(path: Path, candidate: Path) -> bool:
    """Whether ``path`` is a POSIX symlink below ``candidate`` that resolves inside it.

    Such a link is removed by unlinking it, never by following it. Windows
    junctions, mount points and other reparse points never qualify, nor does a
    dangling link or one whose target resolves outside ``candidate``.
    """
    if path == candidate or not is_within(path, candidate):
        return False
    if engine.os_key() == "windows":
        return False
    try:
        info = path.lstat()
        if not stat.S_ISLNK(info.st_mode) or (
            getattr(info, "st_file_attributes", 0) & FILE_ATTRIBUTE_REPARSE_POINT
        ):
            return False
        resolved = path.resolve(strict=True)
        root = candidate.resolve(strict=True)
    except (OSError, RuntimeError):
        return False
    return is_within(resolved, root)


def _link_admission(
    candidate: Path | None, admitted_links: frozenset[Path] | None
) -> Callable[[Path], bool] | None:
    if admitted_links is not None:
        return admitted_links.__contains__
    if candidate is None:
        return None
    return lambda current: engine.is_unlinkable_inner_link(current, candidate)


def _node_protection(
    current: Path,
    target: Path,
    folded_names: _CasefoldedNames,
    known_linux_mounts: set[Path] | None,
    path_is_target: bool,
) -> tuple[str, ...]:
    reasons: list[str] = []
    linkish, cloud_placeholder = engine.link_and_cloud_state(current)
    if linkish:
        reasons.append("symlink-junction-or-reparse-point")
    if cloud_placeholder and (current != target or path_is_target):
        reasons.append("cloud-placeholder")
    mounted, mount_error = engine.mount_state(current, known_linux_mounts)
    if mount_error:
        reasons.append("mount-state-unverified")
    elif mounted:
        if current != target:
            reasons.append("nested-mount-point")
        elif not engine.is_volume_root(target):
            reasons.append("target-is-mount-point")
    if current != target:
        if has_placed_protected_name(current, folded_names, target):
            reasons.append("baseline-protected-name")
        if current.name.casefold() in VCS_NAMES:
            reasons.append("vcs-metadata")
    return tuple(reasons)


def _virtual_disk_reasons(path: Path) -> list[str]:
    if not engine.is_virtual_disk_name(path.name) or path.is_dir():
        return []
    reasons = ["virtual-disk"]
    try:
        mounts = engine.virtual_disk_attachment(path)
    except VIRTUAL_DISK_PROBE_ERRORS:
        reasons.append("virtual-disk-attach-unverified")
    else:
        if mounts is not None:
            reasons.extend(
                [f"attached-virtual-disk:{mount}" for mount in mounts]
                or ["attached-virtual-disk"]
            )
    return reasons


def _ancestor_nodes(
    path: Path,
    target: Path,
    folded_names: _CasefoldedNames,
    known_linux_mounts: set[Path] | None,
    node_cache: dict[tuple[Path, bool | None], tuple[str, ...]] | None,
) -> list[tuple[Path, tuple[str, ...]]]:
    nodes: list[tuple[Path, tuple[str, ...]]] = []
    current = path
    while is_within(current, target):
        key = (current, path == target if current == target else None)
        node = None if node_cache is None else node_cache.get(key)
        if node is None:
            node = engine._node_protection(
                current, target, folded_names, known_linux_mounts, path == target
            )
            if node_cache is not None:
                node_cache[key] = node
        nodes.append((current, node))
        if current == target:
            break
        current = current.parent
    return nodes


def _ancestor_node_reasons(
    nodes: Iterable[tuple[Path, tuple[str, ...]]],
    admitted_link: Callable[[Path], bool] | None = None,
) -> list[str]:
    reasons: list[str] = []
    for current, node in nodes:
        if admitted_link is not None and admitted_link(current):
            reasons.extend(r for r in node if r != "symlink-junction-or-reparse-point")
        else:
            reasons.extend(node)
    return reasons


def hard_protection(
    path: Path,
    target: Path,
    exact_names: Iterable[str],
    known_linux_mounts: set[Path] | None = None,
    **options: Any,
) -> list[str]:
    """Hard protections of ``path`` and of each ancestor up to ``target``.

    With ``candidate``, a link below that candidate root which
    ``is_unlinkable_inner_link`` admits is not a protection: apply unlinks it.
    ``admitted_links`` replaces that live check with links admitted earlier,
    so apply still unlinks a link whose in-tree target it already removed.
    """
    known_system_roots = options.pop("known_system_roots", None)
    node_cache = options.pop("node_cache", None)
    candidate = options.pop("candidate", None)
    admitted_links = options.pop("admitted_links", None)
    if options:
        unexpected = ", ".join(sorted(options))
        raise TypeError(
            f"hard_protection() got unexpected keyword arguments: {unexpected}"
        )
    folded_names = _casefold_names(exact_names)
    reasons: list[str] = []
    if path == target:
        reasons.append("target-root")
    if engine.is_volume_root(path) and engine.is_os_managed_target(path):
        reasons.append("os-managed-root")
    reasons.extend(_virtual_disk_reasons(path))
    reasons.extend(
        _ancestor_node_reasons(
            _ancestor_nodes(path, target, folded_names, known_linux_mounts, node_cache),
            _link_admission(candidate, admitted_links),
        )
    )
    roots = (
        known_system_roots if known_system_roots is not None else engine.system_roots()
    )
    path_abs = path.absolute()
    if any(is_within(path_abs, root.absolute()) for root in roots):
        reasons.append("os-managed-root")
    return sorted(set(reasons))
