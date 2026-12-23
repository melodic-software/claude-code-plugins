"""Descriptor-anchored removal primitives and the gated apply-plan lane."""

from __future__ import annotations

import os
import shutil
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    MAX_PURGE_DEPTH,
    HygieneError,
)
from hygiene_lib.handles import candidate_handle_skips
from hygiene_lib.handoff_verify import removal_entries, tracked_blocker_or_unverified
from hygiene_lib.plan_preview import same_identity, same_open_object
from hygiene_lib.plan_validation import validate_plan
from hygiene_lib.platform_fs import IO_AND_SUBPROCESS_ERRORS, is_within
from hygiene_lib.policy_rules import snapshot_protected_exact_names
from hygiene_lib.protection import (
    _casefold_names,
    _CasefoldedNames,
    consumer_protection_matches,
    protection_matches_field,
    snapshot_protection_globs,
)
from hygiene_lib.rollup import (
    entry_is_empty_directory,
    entry_logical_file_bytes,
    entry_map,
    entry_reclaimable_local_bytes,
    inventory_parent_paths,
)


def open_anchored_target(target: Path, snapshot: dict[str, Any]) -> int:
    """Open the target root no-follow; refuse one replaced since the snapshot."""
    target_fd = os.open(target, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    if not engine.same_object_identity(
        os.fstat(target_fd), snapshot["target_identity"]
    ):
        os.close(target_fd)
        raise HygieneError("anchored target was replaced since the snapshot")
    return target_fd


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


def _verify_anchored_parent(
    parent_fd: int,
    relative: str,
    target: Path,
    resolved_parents: dict[str, Path] | None,
) -> None:
    parent_parts = PurePosixPath(relative).parts[:-1]
    cache = {} if resolved_parents is None else resolved_parents
    key = "/".join(parent_parts)
    if key not in cache:
        cache[key] = target.joinpath(*parent_parts).resolve(strict=True)
    actual_parent = Path(f"/proc/self/fd/{parent_fd}").readlink()
    if actual_parent != cache[key]:
        raise HygieneError("anchored parent is no longer at its expected path")


def _verify_directory_identity(
    first: os.stat_result, second: os.stat_result, entry: dict[str, Any]
) -> None:
    if not engine.same_object_identity(second, entry) or not same_open_object(
        first, second
    ):
        raise HygieneError("anchored directory changed since the snapshot")


def _ensure_directory_empty(directory_fd: int) -> None:
    with os.scandir(directory_fd) as iterator:
        if next(iterator, None) is not None:
            raise HygieneError("anchored directory is not empty")


def anchored_remove(
    target_fd: int,
    relative: str,
    entries: dict[str, dict[str, Any]],
    target: Path,
    **options: Any,
) -> None:
    entry = entries[relative]
    purge_protected: Callable[[Path], bool] | None = options.get("purge_protected")
    resolved_parents: dict[str, Path] | None = options.get("resolved_parents")
    parent_fd, name = open_anchored_parent(target_fd, relative, entries)
    try:
        current = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
        _verify_anchored_parent(parent_fd, relative, target, resolved_parents)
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
                _verify_directory_identity(current, opened, entry)
                if purge_protected is not None:
                    purge_directory_contents(
                        directory_fd,
                        opened.st_dev,
                        target.joinpath(*PurePosixPath(relative).parts),
                        purge_protected,
                    )
                _ensure_directory_empty(directory_fd)
                named = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
                _verify_directory_identity(opened, named, entry)
                os.rmdir(name, dir_fd=parent_fd)
            finally:
                os.close(directory_fd)
        elif entry["kind"] in {"file", "link"}:
            if not engine.same_stat_identity(current, entry):
                raise HygieneError("anchored entry changed since the snapshot")
            os.unlink(name, dir_fd=parent_fd)
        else:
            raise HygieneError("only files, symlinks and directories are removable")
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


def removed_item(
    entry: dict[str, Any], parents_with_children: set[str]
) -> dict[str, Any]:
    return {
        "path": entry["path"],
        "empty_directory": entry_is_empty_directory(
            entry, parents_with_children=parents_with_children
        ),
        "logical_bytes": entry_logical_file_bytes(entry),
        "reclaimable_local_bytes": entry_reclaimable_local_bytes(entry) or 0,
    }


def removal_totals(removed: list[dict[str, Any]]) -> dict[str, int]:
    return {
        "paths_removed": len(removed),
        "empty_directories_removed": sum(
            1 for item in removed if item["empty_directory"]
        ),
        "logical_bytes_removed": sum(item["logical_bytes"] for item in removed),
        "reclaimable_local_bytes_removed": sum(
            item["reclaimable_local_bytes"] for item in removed
        ),
    }


def apply_nothing_removed_report(
    plan: dict[str, Any], target: Path, skipped: list[dict[str, Any]]
) -> dict[str, Any]:
    return _apply_summary_report(plan, target, [], skipped, 0)


@dataclass(frozen=True)
class _ApplyContext:
    target: Path
    entries: dict[str, dict[str, Any]]
    globs: list[dict[str, str]]
    exact_names: _CasefoldedNames
    known_mounts: set[Path]
    known_system_roots: tuple[Path, ...]


@dataclass(frozen=True)
class _ApplyLoopState:
    admitted_links: frozenset[Path]
    fresh_mounts: set[Path]
    fresh_mount_error: str | None
    handle_skips: dict[str, dict[str, str]]


def _apply_preflight_report(
    snapshot: dict[str, Any],
    plan: dict[str, Any],
    target: Path,
    candidates: list[dict[str, Any]],
    fresh_preview: dict[str, Any] | None,
) -> dict[str, Any] | None:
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
    return None


def _open_apply_context(
    snapshot: dict[str, Any], target: Path, entries: dict[str, dict[str, Any]]
) -> tuple[int, _ApplyContext]:
    target_fd = open_anchored_target(target, snapshot)
    known_mounts, mount_error = engine.linux_mount_points()
    if mount_error:
        os.close(target_fd)
        raise HygieneError(mount_error)
    ctx = _ApplyContext(
        target=target,
        entries=entries,
        globs=snapshot_protection_globs(snapshot),
        exact_names=_casefold_names(snapshot_protected_exact_names(snapshot)),
        known_mounts=known_mounts,
        known_system_roots=tuple(root.absolute() for root in engine.system_roots()),
    )
    return target_fd, ctx


def _apply_candidate_blockers(
    ctx: _ApplyContext, candidate: dict[str, Any]
) -> list[str]:
    candidate_path = ctx.target.joinpath(*PurePosixPath(candidate["path"]).parts)
    blockers = engine.hard_protection(
        candidate_path,
        ctx.target,
        ctx.exact_names,
        ctx.known_mounts,
        known_system_roots=ctx.known_system_roots,
    )
    if candidate["owner"] != "unmanaged":
        blockers.append("native-managed-report-only")
    vcs = tracked_blocker_or_unverified(candidate_path, ctx.target)
    if vcs:
        blockers.append(vcs)
    return sorted(set(blockers))


def _admitted_links(
    ctx: _ApplyContext, relative: str, selected: list[str]
) -> frozenset[Path]:
    """Inner links to unlink, fixed before removal can leave a target dangling."""
    root = ctx.target.joinpath(*PurePosixPath(relative).parts)
    paths = (ctx.target.joinpath(*PurePosixPath(name).parts) for name in selected)
    return frozenset(
        path for path in paths if engine.is_unlinkable_inner_link(path, root)
    )


def _apply_entry_skip(
    ctx: _ApplyContext, relative: str, state: _ApplyLoopState
) -> dict[str, Any] | None:
    entry = ctx.entries[relative]
    path = ctx.target.joinpath(*PurePosixPath(relative).parts)
    if not same_identity(path, entry) or (
        engine.is_linkish(path) and path not in state.admitted_links
    ):
        return {"path": relative, "outcome": "changed-or-link"}
    if state.fresh_mount_error:
        return protected_skip(relative, "mount-state-unverified")
    fresh_protections = engine.hard_protection(
        path,
        ctx.target,
        ctx.exact_names,
        state.fresh_mounts,
        known_system_roots=ctx.known_system_roots,
        admitted_links=state.admitted_links,
    )
    consumer_matches = consumer_protection_matches(path, ctx.target, ctx.globs)
    if consumer_matches:
        fresh_protections.append("consumer-protected-path")
    if fresh_protections:
        return protected_skip(
            relative,
            ", ".join(sorted(set(fresh_protections))),
            consumer_matches,
        )
    return state.handle_skips.get(relative)


def _apply_summary_report(
    plan: dict[str, Any],
    target: Path,
    removed: list[dict[str, Any]],
    skipped: list[dict[str, Any]],
    free_delta: int,
) -> dict[str, Any]:
    return {
        "status": "completed-with-skips" if skipped else "completed",
        "tier": plan["tier"],
        "target": str(target),
        "removed": removed,
        "skipped": skipped,
        **removal_totals(removed),
        "observed_free_space_delta_bytes": free_delta,
    }


def probe_handle_skips(
    target: Path, relative: str, selected: list[str]
) -> dict[str, dict[str, str]]:
    try:
        return candidate_handle_skips(target, relative, selected)
    except IO_AND_SUBPROCESS_ERRORS:
        return {
            name: {
                "path": name,
                "outcome": "handle-state-unverified",
                "detail": "handle-probe-failed",
            }
            for name in selected
        }


def apply_plan(
    snapshot: dict[str, Any],
    plan: dict[str, Any],
    fresh_preview: dict[str, Any] | None = None,
) -> dict[str, Any]:
    target = Path(snapshot["target"]).absolute()
    entries = entry_map(snapshot)
    candidates = validate_plan(plan, entries)
    preflight = _apply_preflight_report(
        snapshot, plan, target, candidates, fresh_preview
    )
    if preflight is not None:
        return preflight
    before = shutil.disk_usage(target).free
    removed: list[dict[str, Any]] = []
    skipped: list[dict[str, Any]] = []
    target_fd, ctx = _open_apply_context(snapshot, target, entries)
    try:
        for candidate in candidates:
            candidate_blockers = _apply_candidate_blockers(ctx, candidate)
            selected = removal_entries(candidate["path"], entries)
            if candidate_blockers:
                skipped.append(
                    protected_skip(candidate["path"], ", ".join(candidate_blockers))
                )
                continue
            fresh_mounts, fresh_mount_error = engine.linux_mount_points()
            handle_skips = (
                {}
                if fresh_mount_error
                else probe_handle_skips(target, candidate["path"], selected)
            )
            loop_state = _ApplyLoopState(
                _admitted_links(ctx, candidate["path"], selected),
                fresh_mounts,
                fresh_mount_error,
                handle_skips,
            )
            parents_with_children = inventory_parent_paths(selected)
            resolved_parents: dict[str, Path] = {}
            for relative in selected:
                skip = _apply_entry_skip(ctx, relative, loop_state)
                if skip is not None:
                    skipped.append(skip)
                    continue
                try:
                    engine.anchored_remove(
                        target_fd,
                        relative,
                        entries,
                        target,
                        resolved_parents=resolved_parents,
                    )
                except (HygieneError, OSError) as exc:
                    skipped.append(removal_failure_skip(relative, exc))
                    continue
                removed.append(removed_item(entries[relative], parents_with_children))
    finally:
        os.close(target_fd)
    after = shutil.disk_usage(target).free
    return _apply_summary_report(plan, target, removed, skipped, after - before)
