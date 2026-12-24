"""Filesystem identity verification, target resolution, and plan preview."""

from __future__ import annotations

import os
import stat
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    ENGINE_ID,
    GIT_METADATA_NAME,
    PLATFORM_BLOCKER,
    SCHEMA_VERSION,
    TIER_RANK,
    HygieneError,
)
from hygiene_lib.handles import handle_state_contest_reason
from hygiene_lib.plan_validation import validate_plan
from hygiene_lib.platform_fs import IO_AND_SUBPROCESS_ERRORS, has_linkish_component
from hygiene_lib.policy_rules import (
    baseline_protected_names,
    snapshot_protected_exact_names,
)
from hygiene_lib.protection import (
    _casefold_names,
    consumer_protection_matches,
    has_protected_path_component,
    protection_matches_field,
    snapshot_protection_globs,
)
from hygiene_lib.rollup import (
    entry_is_empty_directory,
    entry_logical_file_bytes,
    entry_map,
    overlaps_truncated,
    reclaimable_local_bytes,
    subtree_names,
)
from hygiene_lib.root_children import root_child_key, root_child_names_case_sensitive
from hygiene_lib.state_io import approval_token


def current_descendants(
    root: Path, candidate: Path, *, opaque_git_metadata: bool = False
) -> set[str]:
    paths: set[str] = set()
    known_mounts, mount_error = engine.linux_mount_points()
    if mount_error:
        raise HygieneError(mount_error)

    def visit(path: Path) -> None:
        paths.add(path.relative_to(root).as_posix())
        mounted, error = engine.mount_state(path, known_mounts)
        if error:
            raise HygieneError(error)
        stop_descent = (
            engine.is_linkish(path)
            or not path.is_dir()
            or mounted
            or (opaque_git_metadata and path.name.casefold() == GIT_METADATA_NAME)
        )
        if stop_descent:
            return
        with os.scandir(path) as iterator:
            children = [Path(entry.path) for entry in iterator]
        for child in children:
            visit(child)

    visit(candidate)
    return paths


def same_identity(path: Path, entry: dict[str, Any]) -> bool:
    try:
        info = path.lstat()
    except OSError:
        return False
    return engine.same_stat_identity(info, entry)


def same_stat_identity(info: os.stat_result, entry: dict[str, Any]) -> bool:
    if engine.is_linkish_stat(info):
        kind = "link"
    elif stat.S_ISDIR(info.st_mode):
        kind = "directory"
    elif stat.S_ISREG(info.st_mode):
        kind = "file"
    else:
        kind = "other"
    if kind == "directory":
        return engine.same_object_identity(info, entry)
    checks = (
        kind == entry.get("kind"),
        info.st_size == entry.get("stat_size"),
        info.st_mtime_ns == entry.get("mtime_ns"),
        info.st_dev == entry.get("device"),
        info.st_ino == entry.get("inode"),
        stat.S_IFMT(info.st_mode) == entry.get("mode"),
    )
    if kind == "file":
        checks = (*checks, int(info.st_nlink) == entry.get("nlink"))
    return all(checks)


def same_object_identity(info: os.stat_result, entry: dict[str, Any]) -> bool:
    return all(
        (
            stat.S_ISDIR(info.st_mode) and entry.get("kind") == "directory",
            info.st_dev == entry.get("device"),
            info.st_ino == entry.get("inode"),
            stat.S_IFMT(info.st_mode) == entry.get("mode"),
        )
    )


def same_open_object(left: os.stat_result, right: os.stat_result) -> bool:
    return all(
        (
            left.st_dev == right.st_dev,
            left.st_ino == right.st_ino,
            stat.S_IFMT(left.st_mode) == stat.S_IFMT(right.st_mode),
        )
    )


def _validate_root_children_snapshot(snapshot: dict[str, Any], target: Path) -> None:
    if engine.is_os_managed_target(target) and not engine.is_volume_root(target):
        raise HygieneError(
            "root-children snapshot of an OS-managed target must remain a volume root"
        )
    selected = snapshot.get("root_children_selected")
    if not isinstance(selected, list) or not selected:
        raise HygieneError("root-children snapshot is missing its selection")
    if any(not isinstance(name, str) or not name for name in selected):
        raise HygieneError("root-children snapshot selection is invalid")


def _verify_snapshot_target_identity(target: Path, snapshot: dict[str, Any]) -> None:
    if has_protected_path_component(target, baseline_protected_names()):
        raise HygieneError(
            "snapshot target is now a protected shell-folder or profile-hive root"
        )
    identity = snapshot.get("target_identity", {})
    try:
        info = target.lstat()
    except OSError as exc:
        raise HygieneError(f"target root state is unverified: {exc}") from exc
    if not engine.same_object_identity(info, identity):
        raise HygieneError("target root was replaced since the snapshot")


def resolve_snapshot_target(snapshot: dict[str, Any]) -> tuple[Path, set[Path]]:
    """Re-validate the snapshot's target root against live state and return it."""
    if snapshot.get("inventory_mode") == "sizes-only":
        raise HygieneError("sizes-only snapshot is not eligible for disposition")
    if (
        snapshot.get("schema_version") != SCHEMA_VERSION
        or snapshot.get("engine") != ENGINE_ID
    ):
        raise HygieneError("unsupported snapshot version")
    target_input = Path(snapshot.get("target", "")).absolute()
    if has_linkish_component(target_input):
        raise HygieneError("snapshot target now traverses a link or reparse point")
    target = target_input.resolve(strict=True)
    known_mounts, mount_error = engine.linux_mount_points()
    target_mounted, target_mount_error = engine.mount_state(target, known_mounts)
    if mount_error or target_mount_error:
        raise HygieneError("snapshot target mount state is unverified")
    root_children_mode = bool(snapshot.get("root_children_mode"))
    if engine.is_os_managed_target(target) and not root_children_mode:
        raise HygieneError("snapshot target is now an OS-managed root")
    if root_children_mode:
        _validate_root_children_snapshot(snapshot, target)
    if target_mounted and not engine.is_volume_root(target):
        raise HygieneError("snapshot target is a mount point")
    _verify_snapshot_target_identity(target, snapshot)
    return target, known_mounts


def snapshot_truncated_paths(snapshot: dict[str, Any]) -> set[str]:
    return {
        value for value in snapshot.get("truncated_paths", []) if isinstance(value, str)
    }


@dataclass(frozen=True)
class _PreviewContext:
    snapshot: dict[str, Any]
    plan_tier: str
    target: Path
    known_mounts: set[Path]
    entries: dict[str, dict[str, Any]]
    truncated_paths: set[str]
    exact_names: Any
    known_system_roots: tuple[Path, ...]
    globs: list[dict[str, str]]
    root_children_sensitive: bool
    selected_root_children: set[str]


def _preview_subtree_checks(
    ctx: _PreviewContext,
    relative: str,
    expected_paths: set[str],
    blockers: list[str],
) -> list[dict[str, str]]:
    consumer_matches: list[dict[str, str]] = []
    for name in expected_paths:
        entry = ctx.entries[name]
        current = ctx.target.joinpath(*PurePosixPath(name).parts)
        if not same_identity(current, entry):
            blockers.append("changed-since-scan")
        if name != relative:
            blockers.extend(
                engine.hard_protection(
                    current,
                    ctx.target,
                    ctx.exact_names,
                    ctx.known_mounts,
                    known_system_roots=ctx.known_system_roots,
                    candidate=ctx.target.joinpath(*PurePosixPath(relative).parts),
                )
            )
        matches = consumer_protection_matches(current, ctx.target, ctx.globs)
        if matches:
            blockers.append("consumer-protected-path")
            consumer_matches.extend(matches)
    return consumer_matches


def _preview_rule_fields(
    candidate_entry: dict[str, Any], plan_tier: str, blockers: list[str]
) -> dict[str, Any]:
    rule_fields: dict[str, Any] = {}
    if isinstance(candidate_entry.get("policy_rule"), dict):
        rule = candidate_entry["policy_rule"]
        ceiling = next(
            (
                hint.get("confidence_ceiling")
                for hint in candidate_entry.get("hints", [])
                if isinstance(hint, dict) and hint.get("id") == rule.get("hint_id")
            ),
            None,
        )
        rule_fields = {
            "policy_rule": rule,
            "preselected": candidate_entry.get("preselected") is True
            and ceiling in TIER_RANK
            and TIER_RANK[plan_tier] <= TIER_RANK[ceiling]
            and set(blockers) <= {PLATFORM_BLOCKER},
        }
    if isinstance(candidate_entry.get("in_flight_reason"), str):
        rule_fields["in_flight_reason"] = candidate_entry["in_flight_reason"]
    return rule_fields


def _preview_current_descendants(
    ctx: _PreviewContext,
    path: Path,
    expected_paths: set[str],
    blockers: list[str],
) -> set[str]:
    if "truncated-not-inventoried" in blockers:
        return expected_paths
    try:
        return engine.current_descendants(ctx.target, path)
    except PermissionError:
        blockers.append("needs-elevation")
        return set()
    except (OSError, HygieneError):
        blockers.append("filesystem-state-unverified")
        return set()


def tracked_blocker_or_unverified(path: Path, target: Path) -> str | None:
    """The VCS blocker of ``path``; a probe that fails counts as a blocker."""
    try:
        return engine.tracked_blocker(path, target)
    except IO_AND_SUBPROCESS_ERRORS:
        return "vcs-state-unverified"


def candidate_handle_state_or_unverified(
    target: Path, path: Path, expected_paths: set[str]
) -> tuple[str, str | None]:
    try:
        return engine.candidate_handle_state(target, path, expected_paths)
    except IO_AND_SUBPROCESS_ERRORS:
        return "unverified", "handle-probe-failed"


def _preview_live_state_blockers(
    ctx: _PreviewContext,
    path: Path,
    expected_paths: set[str],
    blockers: list[str],
) -> tuple[str, str | None]:
    if "truncated-not-inventoried" in blockers:
        return "unverified", "truncated-not-inventoried"
    vcs = tracked_blocker_or_unverified(path, ctx.target)
    if vcs:
        blockers.append(vcs)
    state, detail = candidate_handle_state_or_unverified(
        ctx.target, path, expected_paths
    )
    handle_reason = handle_state_contest_reason(state, None)
    if handle_reason is not None:
        blockers.append(handle_reason)
    return state, detail


def _preview_candidate(
    ctx: _PreviewContext, candidate: dict[str, Any]
) -> dict[str, Any]:
    relative = candidate["path"]
    path = ctx.target.joinpath(*PurePosixPath(relative).parts)
    blockers = engine.hard_protection(
        path,
        ctx.target,
        ctx.exact_names,
        ctx.known_mounts,
        known_system_roots=ctx.known_system_roots,
    )
    blockers.extend(engine.execution_blockers())
    if candidate["owner"] != "unmanaged":
        blockers.append("native-managed-report-only")
    if overlaps_truncated(relative, ctx.truncated_paths):
        blockers.append("truncated-not-inventoried")
    if ctx.snapshot.get("root_children_mode"):
        parts = PurePosixPath(relative).parts
        if (
            not parts
            or root_child_key(parts[0], ctx.root_children_sensitive)
            not in ctx.selected_root_children
        ):
            blockers.append("outside-root-children-selection")
    expected_paths = subtree_names(relative, ctx.entries)
    current_paths = _preview_current_descendants(ctx, path, expected_paths, blockers)
    if current_paths != expected_paths:
        blockers.append("changed-since-scan")
    consumer_matches = _preview_subtree_checks(ctx, relative, expected_paths, blockers)
    state, detail = _preview_live_state_blockers(ctx, path, expected_paths, blockers)
    blockers = sorted(set(blockers))
    candidate_entry = ctx.entries[relative]
    logical_bytes = sum(
        entry_logical_file_bytes(ctx.entries[name]) for name in expected_paths
    )
    reclaimable_bytes = reclaimable_local_bytes(
        [ctx.entries[name] for name in expected_paths]
    )
    return {
        "path": relative,
        "tier": ctx.plan_tier,
        **_preview_rule_fields(candidate_entry, ctx.plan_tier, blockers),
        "provenance": candidate["provenance"],
        "reason": candidate["reason"],
        "why_not_work_product": candidate["why_not_work_product"],
        "risk": candidate["risk"],
        "empty_directory": entry_is_empty_directory(candidate_entry, ctx.entries),
        "logical_bytes": logical_bytes,
        "reclaimable_local_bytes": reclaimable_bytes,
        "handle_state": state,
        "handle_detail": detail,
        "blockers": blockers,
        **protection_matches_field(consumer_matches),
    }


def preview(snapshot: dict[str, Any], plan: dict[str, Any]) -> dict[str, Any]:
    target, known_mounts = resolve_snapshot_target(snapshot)
    entries = entry_map(snapshot)
    candidates = validate_plan(plan, entries)
    root_children_sensitive = root_child_names_case_sensitive(snapshot.get("platform"))
    selected_root_children = {
        root_child_key(name, root_children_sensitive)
        for name in snapshot.get("root_children_selected", [])
        if isinstance(name, str)
    }
    ctx = _PreviewContext(
        snapshot=snapshot,
        plan_tier=plan["tier"],
        target=target,
        known_mounts=known_mounts,
        entries=entries,
        truncated_paths=snapshot_truncated_paths(snapshot),
        exact_names=_casefold_names(snapshot_protected_exact_names(snapshot)),
        known_system_roots=tuple(root.absolute() for root in engine.system_roots()),
        globs=snapshot_protection_globs(snapshot),
        root_children_sensitive=root_children_sensitive,
        selected_root_children=selected_root_children,
    )
    results = [_preview_candidate(ctx, candidate) for candidate in candidates]
    blocked = any(bool(item["blockers"]) for item in results)
    platform_only = {reason for item in results for reason in item["blockers"]} == {
        PLATFORM_BLOCKER
    }
    if not blocked:
        outcome = "explicit-approval"
    elif platform_only:
        outcome = "manual-handoff-lane"
    else:
        outcome = "blocked"
    return {
        "status": "blocked" if blocked else "ready-for-explicit-approval",
        "outcome": outcome,
        "tier": plan["tier"],
        "target": str(target),
        "candidates": results,
        "empty_directories": sum(1 for item in results if item["empty_directory"]),
        "logical_bytes": sum(item["logical_bytes"] for item in results),
        "reclaimable_local_bytes": sum(
            item["reclaimable_local_bytes"] for item in results
        ),
        "approval_token": None if blocked else approval_token(snapshot, plan),
        "warning": (
            "Safe tidiness is the primary objective; reclaimable bytes are "
            "secondary. Approval is valid only for this tier, exact plan, and "
            "snapshot. Re-preview after any change."
        ),
    }
