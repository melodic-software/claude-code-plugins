"""Descriptor-anchored removal primitives and the gated apply-plan lane."""

from __future__ import annotations

import os
import shutil
from collections.abc import Callable, Iterable
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    MAX_PURGE_DEPTH,
    HygieneError,
)
from hygiene_lib.handles import candidate_handle_skips
from hygiene_lib.handoff_verify import removal_entries
from hygiene_lib.plan_preview import (
    same_open_object,
    same_removal_identity,
    validate_plan,
)
from hygiene_lib.platform_fs import is_within
from hygiene_lib.policy_rules import snapshot_protected_exact_names
from hygiene_lib.protection import (
    _casefold_names,
    consumer_protection_matches,
    protection_matches_field,
    snapshot_protection_globs,
)
from hygiene_lib.rollup import (
    entry_is_empty_directory,
    entry_logical_file_bytes,
    entry_map,
    entry_reclaimable_local_bytes,
)


def open_anchored_parent(
    target_fd: int, relative: str, entries: dict[str, dict[str, Any]]
) -> tuple[int, str]:
    parts = PurePosixPath(relative).parts
    parent_fd = os.dup(target_fd)
    walked: list[str] = []
    try:
        for part in parts[:-1]:
            walked.append(part)
            next_fd = os.open(
                part,
                os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                dir_fd=parent_fd,
            )
            os.close(parent_fd)
            parent_fd = next_fd
            expected = entries.get(PurePosixPath(*walked).as_posix())
            if expected is None or not engine.same_object_identity(
                os.fstat(parent_fd), expected
            ):
                raise HygieneError("anchored parent changed since the snapshot")
        return parent_fd, parts[-1]
    except BaseException:
        os.close(parent_fd)
        raise


def purge_directory_contents(
    directory_fd: int,
    device: int,
    directory: Path,
    protected: Callable[[Path], bool],
    depth: int = 0,
) -> None:
    """Empty an open directory fd-relative: no link is followed, no device crossed."""
    if depth > MAX_PURGE_DEPTH:
        raise HygieneError("directory contents nest too deeply to purge")
    with os.scandir(directory_fd) as iterator:
        children = [
            (child.name, child.is_dir(follow_symlinks=False)) for child in iterator
        ]
    for name, is_directory in children:
        if protected(directory / name):
            raise HygieneError("directory contents gained a protected path")
        if not is_directory:
            os.unlink(name, dir_fd=directory_fd)
            continue
        child_fd = os.open(
            name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=directory_fd
        )
        try:
            if os.fstat(child_fd).st_dev != device:
                raise HygieneError("directory contents cross a device boundary")
            purge_directory_contents(
                child_fd, device, directory / name, protected, depth + 1
            )
        finally:
            os.close(child_fd)
        os.rmdir(name, dir_fd=directory_fd)


def opaque_contents_blocker(
    path: Path, target: Path, globs: list[dict[str, str]], mounts: set[Path]
) -> str | None:
    """The reason a directory's uninventoried contents may not be purged, or None."""
    if any(is_within(mount, path) for mount in mounts):
        return "nested-mount-point"

    def unreadable(error: OSError) -> None:
        raise error

    try:
        for root, directories, files in os.walk(path, onerror=unreadable):
            for name in (*directories, *files):
                if consumer_protection_matches(Path(root, name), target, globs):
                    return "consumer-protected-path"
    except PermissionError:
        return "needs-elevation"
    except OSError:
        return "filesystem-state-unverified"
    return None


def anchored_remove(
    target_fd: int,
    relative: str,
    entry: dict[str, Any],
    entries: dict[str, dict[str, Any]],
    target: Path,
    *,
    purge_protected: Callable[[Path], bool] | None = None,
    resolved_parents: dict[str, Path] | None = None,
) -> None:
    parent_fd, name = open_anchored_parent(target_fd, relative, entries)
    try:
        current = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
        parent_parts = PurePosixPath(relative).parts[:-1]
        cache = {} if resolved_parents is None else resolved_parents
        key = "/".join(parent_parts)
        if key not in cache:
            cache[key] = target.joinpath(*parent_parts).resolve(strict=True)
        expected_parent = cache[key]
        actual_parent = Path(os.readlink(f"/proc/self/fd/{parent_fd}"))
        if actual_parent != expected_parent:
            raise HygieneError("anchored parent is no longer at its expected path")
        if entry["kind"] == "directory":
            if not engine.same_object_identity(current, entry):
                raise HygieneError("anchored directory changed since the snapshot")
            directory_fd = os.open(
                name,
                os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                dir_fd=parent_fd,
            )
            try:
                opened = os.fstat(directory_fd)
                if not engine.same_object_identity(
                    opened, entry
                ) or not same_open_object(current, opened):
                    raise HygieneError("anchored directory changed since the snapshot")
                if purge_protected is not None:
                    purge_directory_contents(
                        directory_fd,
                        opened.st_dev,
                        target.joinpath(*PurePosixPath(relative).parts),
                        purge_protected,
                    )
                with os.scandir(directory_fd) as iterator:
                    if next(iterator, None) is not None:
                        raise HygieneError("anchored directory is not empty")
                named = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
                if not engine.same_object_identity(
                    named, entry
                ) or not same_open_object(opened, named):
                    raise HygieneError("anchored directory changed since the snapshot")
                os.rmdir(name, dir_fd=parent_fd)
            finally:
                os.close(directory_fd)
        elif entry["kind"] == "file":
            if not engine.same_stat_identity(current, entry):
                raise HygieneError("anchored entry changed since the snapshot")
            os.unlink(name, dir_fd=parent_fd)
        else:
            raise HygieneError("only regular files and directories are removable")
    finally:
        os.close(parent_fd)


def protected_skip(
    path: str, detail: str, matches: Iterable[dict[str, str]] = ()
) -> dict[str, Any]:
    return {
        "path": path,
        "outcome": "protected",
        "detail": detail,
        **protection_matches_field(matches),
    }


def removal_failure_skip(relative: str, exc: HygieneError | OSError) -> dict[str, str]:
    if isinstance(exc, HygieneError):
        outcome = "changed-or-link"
    elif isinstance(exc, PermissionError):
        outcome = "needs-elevation"
    else:
        outcome = "delete-failed"
    return {"path": relative, "outcome": outcome, "detail": str(exc)}


def apply_nothing_removed_report(
    plan: dict[str, Any], target: Path, skipped: list[dict[str, Any]]
) -> dict[str, Any]:
    return {
        "status": "completed-with-skips",
        "tier": plan["tier"],
        "target": str(target),
        "removed": [],
        "skipped": skipped,
        "paths_removed": 0,
        "empty_directories_removed": 0,
        "logical_bytes_removed": 0,
        "reclaimable_local_bytes_removed": 0,
        "observed_free_space_delta_bytes": 0,
    }


def apply_plan(
    snapshot: dict[str, Any],
    plan: dict[str, Any],
    fresh_preview: dict[str, Any] | None = None,
) -> dict[str, Any]:
    target = Path(snapshot["target"]).absolute()
    entries = entry_map(snapshot)
    candidates = validate_plan(plan, entries)
    platform_blockers = engine.execution_blockers()
    if platform_blockers:
        detail = ", ".join(platform_blockers)
        return apply_nothing_removed_report(
            plan,
            target,
            [protected_skip(item["path"], detail) for item in candidates],
        )
    checked = fresh_preview or engine.preview(snapshot, plan)
    if checked["status"] != "ready-for-explicit-approval":
        by_path = {item["path"]: item for item in checked["candidates"]}
        return apply_nothing_removed_report(
            plan,
            target,
            [
                protected_skip(
                    item["path"],
                    ", ".join(by_path[item["path"]]["blockers"]),
                    by_path[item["path"]].get("protection_matches", []),
                )
                for item in candidates
            ],
        )
    before = shutil.disk_usage(target).free
    removed: list[dict[str, Any]] = []
    skipped: list[dict[str, Any]] = []
    logical_removed = 0
    reclaimable_removed = 0
    target_fd = os.open(target, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    if not engine.same_object_identity(
        os.fstat(target_fd), snapshot["target_identity"]
    ):
        os.close(target_fd)
        raise HygieneError("anchored target was replaced since the snapshot")
    known_mounts, mount_error = engine.linux_mount_points()
    if mount_error:
        os.close(target_fd)
        raise HygieneError(mount_error)
    globs = snapshot_protection_globs(snapshot)
    exact_names = _casefold_names(snapshot_protected_exact_names(snapshot))
    known_system_roots = tuple(root.absolute() for root in engine.system_roots())
    for candidate in candidates:
        candidate_path = target.joinpath(*PurePosixPath(candidate["path"]).parts)
        candidate_blockers = engine.hard_protection(
            candidate_path,
            target,
            exact_names,
            known_mounts,
            known_system_roots=known_system_roots,
        )
        selected = removal_entries(candidate["path"], entries)
        if candidate["owner"] != "unmanaged":
            candidate_blockers.append("native-managed-report-only")
        vcs = engine.tracked_blocker(candidate_path, target)
        if vcs:
            candidate_blockers.append(vcs)
        if candidate_blockers:
            skipped.append(
                protected_skip(
                    candidate["path"], ", ".join(sorted(set(candidate_blockers)))
                )
            )
            continue
        fresh_mounts, fresh_mount_error = engine.linux_mount_points()
        handle_skips = (
            {}
            if fresh_mount_error
            else candidate_handle_skips(target, candidate["path"], selected)
        )
        resolved_parents: dict[str, Path] = {}
        for relative in selected:
            entry = entries[relative]
            path = target.joinpath(*PurePosixPath(relative).parts)
            if not same_removal_identity(path, entry) or engine.is_linkish(path):
                skipped.append({"path": relative, "outcome": "changed-or-link"})
                continue
            if fresh_mount_error:
                skipped.append(protected_skip(relative, "mount-state-unverified"))
                continue
            fresh_protections = engine.hard_protection(
                path,
                target,
                exact_names,
                fresh_mounts,
                known_system_roots=known_system_roots,
            )
            consumer_matches = consumer_protection_matches(path, target, globs)
            if consumer_matches:
                fresh_protections.append("consumer-protected-path")
            if fresh_protections:
                skipped.append(
                    protected_skip(
                        relative,
                        ", ".join(sorted(set(fresh_protections))),
                        consumer_matches,
                    )
                )
                continue
            if relative in handle_skips:
                skipped.append(handle_skips[relative])
                continue
            try:
                engine.anchored_remove(
                    target_fd,
                    relative,
                    entry,
                    entries,
                    target,
                    resolved_parents=resolved_parents,
                )
            except (HygieneError, OSError) as exc:
                skipped.append(removal_failure_skip(relative, exc))
                continue
            logical = entry_logical_file_bytes(entry)
            reclaimable = entry_reclaimable_local_bytes(entry) or 0
            logical_removed += logical
            reclaimable_removed += reclaimable
            removed.append(
                {
                    "path": relative,
                    "empty_directory": entry_is_empty_directory(entry, entries),
                    "logical_bytes": logical,
                    "reclaimable_local_bytes": reclaimable,
                }
            )
    os.close(target_fd)
    after = shutil.disk_usage(target).free
    return {
        "status": "completed-with-skips" if skipped else "completed",
        "tier": plan["tier"],
        "target": str(target),
        "removed": removed,
        "skipped": skipped,
        "paths_removed": len(removed),
        "empty_directories_removed": sum(
            1 for item in removed if item["empty_directory"]
        ),
        "logical_bytes_removed": logical_removed,
        "reclaimable_local_bytes_removed": reclaimable_removed,
        "observed_free_space_delta_bytes": after - before,
    }
