from __future__ import annotations

import stat
from collections.abc import Callable, Iterable
from pathlib import Path
from typing import Any

import policy_cascade

from hygiene_lib import platform_fs, policy_rules
from hygiene_lib.constants import (
    FILE_ATTRIBUTE_REPARSE_POINT,
    SHELL_FOLDER_NAMES,
    VCS_NAMES,
)

glob_matches = policy_cascade.glob_matches
protection_glob_pattern = policy_cascade.protection_glob_pattern
protection_glob_entry = policy_cascade.protection_glob_entry
merge_protection_matches = policy_cascade.merge_protection_matches


def protection_matches_field(matches: list[dict[str, str]]) -> dict[str, Any]:
    return policy_cascade.protection_matches_field(matches)


def protection_glob_is_absolute(pattern: str) -> bool:
    return policy_cascade.protection_glob_is_absolute(pattern)


def consumer_protection_matches(
    path: Path, target: Path, globs: list[dict[str, str]]
) -> list[dict[str, str]]:
    return policy_cascade.consumer_protection_matches(path, target, globs)


_LINK_REASON = "symlink-junction-or-reparse-point"


class _CasefoldedNames(frozenset):
    pass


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
            for pattern in policy_rules.baseline_protected_name_globs()
        )
    )


def has_placed_protected_name(
    path: Path, exact_names: Iterable[str], target: Path
) -> bool:
    name = path.name.casefold()
    if any(
        name == known.name.casefold() and platform_fs.same_directory(path, known)
        for known in platform_fs.known_shell_folder_paths()
    ):
        return True
    if not has_protected_name(path, exact_names):
        return False
    if path.name.casefold() not in SHELL_FOLDER_NAMES:
        return True
    return platform_fs.same_directory(
        path.parent, target
    ) or platform_fs.same_directory(path.parent, platform_fs.user_home())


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
    if path == candidate or not platform_fs.is_within(path, candidate):
        return False
    if platform_fs.os_key() == "windows":
        return False
    try:
        info = path.lstat()
        if not stat.S_ISLNK(info.st_mode) or (
            platform_fs.file_attributes_from_stat(info) & FILE_ATTRIBUTE_REPARSE_POINT
        ):
            return False
        resolved = path.resolve(strict=True)
        root = candidate.resolve(strict=True)
    except (OSError, RuntimeError):
        return False
    return platform_fs.is_within(resolved, root)


def _link_admission(
    candidate: Path | None, admitted_links: frozenset[Path] | None
) -> Callable[[Path], bool] | None:
    if admitted_links is not None:
        return admitted_links.__contains__
    if candidate is None:
        return None
    return lambda current: is_unlinkable_inner_link(current, candidate)


def node_protection(
    current: Path,
    target: Path,
    folded_names: _CasefoldedNames,
    known_linux_mounts: set[Path] | None,
    path_is_target: bool,
) -> tuple[str, ...]:
    reasons: list[str] = []
    linkish, cloud_placeholder = platform_fs.link_and_cloud_state(current)
    if linkish:
        reasons.append(_LINK_REASON)
    if cloud_placeholder and (current != target or path_is_target):
        reasons.append("cloud-placeholder")
    mounted, mount_error = platform_fs.mount_state(current, known_linux_mounts)
    if mount_error:
        reasons.append("mount-state-unverified")
    elif mounted:
        if current != target:
            reasons.append("nested-mount-point")
        elif not platform_fs.is_volume_root(target):
            reasons.append("target-is-mount-point")
    if current != target:
        if has_placed_protected_name(current, folded_names, target):
            reasons.append("baseline-protected-name")
        if current.name.casefold() in VCS_NAMES:
            reasons.append("vcs-metadata")
    return tuple(reasons)


_node_protection = node_protection


def _virtual_disk_reasons(path: Path) -> list[str]:
    if not policy_rules.is_virtual_disk_name(path.name) or path.is_dir():
        return []
    reasons = ["virtual-disk"]
    try:
        mounts = platform_fs.virtual_disk_attachment(path)
    except platform_fs.VIRTUAL_DISK_PROBE_ERRORS:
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
    while platform_fs.is_within(current, target):
        key = (current, path == target if current == target else None)
        node = None if node_cache is None else node_cache.get(key)
        if node is None:
            node = node_protection(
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
        if (
            admitted_link is not None
            and _LINK_REASON in node
            and admitted_link(current)
        ):
            reasons.extend(r for r in node if r != _LINK_REASON)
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
    if platform_fs.is_volume_root(path) and platform_fs.is_os_managed_target(path):
        reasons.append("os-managed-root")
    reasons.extend(_virtual_disk_reasons(path))
    reasons.extend(
        _ancestor_node_reasons(
            _ancestor_nodes(path, target, folded_names, known_linux_mounts, node_cache),
            _link_admission(candidate, admitted_links),
        )
    )
    roots = (
        known_system_roots
        if known_system_roots is not None
        else platform_fs.system_roots()
    )
    path_abs = path.absolute()
    if any(platform_fs.is_within(path_abs, root.absolute()) for root in roots):
        reasons.append("os-managed-root")
    return sorted(set(reasons))
