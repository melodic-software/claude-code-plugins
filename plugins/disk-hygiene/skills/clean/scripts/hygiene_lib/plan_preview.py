"""Plan validation, filesystem identity verification, target resolution, and preview."""

from __future__ import annotations

import os
import stat
from pathlib import Path, PurePosixPath
from typing import Any

import engine_grammar

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    ENGINE_ID,
    GIT_METADATA_NAME,
    INLINE_PLAN_NOTE,
    PLATFORM_BLOCKER,
    SCHEMA_VERSION,
    TIER_RANK,
    TIERS,
    HygieneError,
)
from hygiene_lib.platform_fs import has_linkish_component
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
    entry_reclaimable_local_bytes,
    overlaps_accepted_path,
    overlaps_truncated,
    subtree_names,
)
from hygiene_lib.root_children import root_child_names_case_sensitive
from hygiene_lib.state_io import approval_token, model_output_path

_REQUIRED_CANDIDATE_FIELDS = {
    "path",
    "tier",
    "provenance",
    "reason",
    "evidence",
    "why_not_work_product",
    "risk",
    "owner",
}
_CANDIDATE_TEXT_FIELDS = (
    ("provenance", "provenance"),
    ("reason", "a reason"),
    ("why_not_work_product", "work-product analysis"),
    ("risk", "a risk assessment"),
)


def validate_plan(
    plan: dict[str, Any], entries: dict[str, dict[str, Any]]
) -> list[dict[str, Any]]:
    if plan.get("version") != SCHEMA_VERSION:
        raise HygieneError("plan version must be 1")
    tier = plan.get("tier")
    if tier not in TIERS:
        raise HygieneError("plan tier must be high, medium, or low")
    candidates = plan.get("candidates")
    if not isinstance(candidates, list) or not candidates:
        raise HygieneError("plan candidates must be a non-empty array")
    normalized: list[dict[str, Any]] = []
    seen: list[PurePosixPath] = []
    for candidate in candidates:
        if not isinstance(candidate, dict):
            raise HygieneError("each candidate must be an object")
        if not _REQUIRED_CANDIDATE_FIELDS.issubset(candidate):
            missing = ", ".join(sorted(_REQUIRED_CANDIDATE_FIELDS - set(candidate)))
            raise HygieneError(f"candidate is missing: {missing}")
        if candidate["tier"] != tier:
            raise HygieneError("one plan may contain exactly one confidence tier")
        relative = candidate["path"]
        if not isinstance(relative, str) or not relative or relative in {".", "/"}:
            raise HygieneError("candidate path must be a non-root relative path")
        pure = PurePosixPath(relative)
        if pure.is_absolute() or ".." in pure.parts or relative not in entries:
            raise HygieneError(
                f"candidate path is outside or absent from snapshot: {relative}"
            )
        if overlaps_accepted_path(pure, seen):
            raise HygieneError(f"candidate paths overlap: {relative}")
        seen.append(pure)
        for field, needs in _CANDIDATE_TEXT_FIELDS:
            value = candidate[field]
            if not isinstance(value, str) or not value.strip():
                raise HygieneError(f"candidate needs {needs}: {relative}")
        evidence_valid = (
            isinstance(candidate["evidence"], list)
            and bool(candidate["evidence"])
            and all(
                isinstance(value, str) and value.strip()
                for value in candidate["evidence"]
            )
        )
        if not evidence_valid:
            raise HygieneError(
                f"candidate needs at least one evidence item: {relative}"
            )
        owner = candidate["owner"]
        if not isinstance(owner, str) or not owner:
            raise HygieneError(
                f"candidate owner must be named or unmanaged: {relative}"
            )
        if owner != "unmanaged":
            native = candidate.get("native_gc_evidence")
            native_valid = (
                isinstance(native, dict)
                and native.get("result") == "eligible"
                and isinstance(native.get("command"), str)
                and bool(native["command"].strip())
            )
            if not native_valid:
                raise HygieneError(
                    f"managed candidate lacks native-GC eligibility evidence: {relative}"
                )
        normalized.append(candidate)
    return normalized


def validate_handoff_paths(
    payload: dict[str, Any], entries: dict[str, dict[str, Any]]
) -> list[str]:
    """Structurally validate a manual-handoff approved-path list."""
    if payload.get("version") != SCHEMA_VERSION:
        raise HygieneError("paths file version must be 1")
    paths = payload.get("paths")
    if not isinstance(paths, list) or not paths:
        raise HygieneError("paths must be a non-empty array")
    normalized: list[str] = []
    seen: list[PurePosixPath] = []
    for relative in paths:
        if not isinstance(relative, str) or not relative or relative in {".", "/"}:
            raise HygieneError("approved path must be a non-root relative path")
        pure = PurePosixPath(relative)
        if pure.is_absolute() or ".." in pure.parts or relative not in entries:
            raise HygieneError(
                f"approved path is outside or absent from snapshot: {relative}"
            )
        if overlaps_accepted_path(pure, seen):
            raise HygieneError(f"approved paths overlap: {relative}")
        seen.append(pure)
        normalized.append(relative)
    return normalized


def inline_plan(
    snapshot_path: str,
    tier: str | None,
    paths: list[str],
    entries: dict[str, dict[str, Any]],
) -> tuple[dict[str, Any], Path]:
    if tier is None or not paths:
        raise HygieneError("preview needs --tier and --path together, without --plan")
    approved = validate_handoff_paths(
        {"version": SCHEMA_VERSION, "paths": paths}, entries
    )
    candidates = [
        {
            "path": relative,
            "tier": tier,
            "provenance": INLINE_PLAN_NOTE,
            "reason": INLINE_PLAN_NOTE,
            "evidence": [INLINE_PLAN_NOTE],
            "why_not_work_product": INLINE_PLAN_NOTE,
            "risk": INLINE_PLAN_NOTE,
            "owner": "unmanaged",
        }
        for relative in approved
    ]
    plan = {"version": SCHEMA_VERSION, "tier": tier, "candidates": candidates}
    return plan, model_output_path(engine_grammar.inline_plan_path(snapshot_path, tier))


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


def same_removal_identity(path: Path, entry: dict[str, Any]) -> bool:
    return same_identity(path, entry)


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
        if engine.is_os_managed_target(target) and not engine.is_volume_root(target):
            raise HygieneError(
                "root-children snapshot of an OS-managed target must remain a volume root"
            )
        selected = snapshot.get("root_children_selected")
        if not isinstance(selected, list) or not selected:
            raise HygieneError("root-children snapshot is missing its selection")
        if any(not isinstance(name, str) or not name for name in selected):
            raise HygieneError("root-children snapshot selection is invalid")
    if target_mounted and not engine.is_volume_root(target):
        raise HygieneError("snapshot target is a mount point")
    if has_protected_path_component(target, baseline_protected_names()):
        raise HygieneError(
            "snapshot target is now a protected shell-folder or profile-hive root"
        )
    identity = snapshot.get("target_identity", {})
    try:
        info = target.lstat()
    except OSError as exc:
        raise HygieneError(f"target root state is unverified: {exc}")
    if not engine.same_object_identity(info, identity):
        raise HygieneError("target root was replaced since the snapshot")
    return target, known_mounts


def snapshot_truncated_paths(snapshot: dict[str, Any]) -> set[str]:
    return {
        value for value in snapshot.get("truncated_paths", []) if isinstance(value, str)
    }


def preview(snapshot: dict[str, Any], plan: dict[str, Any]) -> dict[str, Any]:
    target, known_mounts = resolve_snapshot_target(snapshot)
    entries = entry_map(snapshot)
    candidates = validate_plan(plan, entries)
    truncated_paths = snapshot_truncated_paths(snapshot)
    exact_names = _casefold_names(snapshot_protected_exact_names(snapshot))
    known_system_roots = tuple(root.absolute() for root in engine.system_roots())
    globs = snapshot_protection_globs(snapshot)
    root_children_sensitive = root_child_names_case_sensitive(snapshot.get("platform"))

    def root_child_key(name: str) -> str:
        return name if root_children_sensitive else name.casefold()

    selected_root_children = {
        root_child_key(name)
        for name in snapshot.get("root_children_selected", [])
        if isinstance(name, str)
    }

    results = []
    blocked = False
    for candidate in candidates:
        relative = candidate["path"]
        path = target.joinpath(*PurePosixPath(relative).parts)
        blockers = engine.hard_protection(
            path,
            target,
            exact_names,
            known_mounts,
            known_system_roots=known_system_roots,
        )
        blockers.extend(engine.execution_blockers())
        if candidate["owner"] != "unmanaged":
            blockers.append("native-managed-report-only")
        if overlaps_truncated(relative, truncated_paths):
            blockers.append("truncated-not-inventoried")
        if snapshot.get("root_children_mode"):
            parts = PurePosixPath(relative).parts
            if not parts or root_child_key(parts[0]) not in selected_root_children:
                blockers.append("outside-root-children-selection")
        expected_paths = subtree_names(relative, entries)
        if "truncated-not-inventoried" in blockers:
            current_paths = expected_paths
        else:
            try:
                current_paths = engine.current_descendants(target, path)
            except PermissionError:
                current_paths = set()
                blockers.append("needs-elevation")
            except (OSError, HygieneError):
                current_paths = set()
                blockers.append("filesystem-state-unverified")
        if current_paths != expected_paths:
            blockers.append("changed-since-scan")
        consumer_matches: list[dict[str, str]] = []
        for name in expected_paths:
            entry = entries[name]
            current = target.joinpath(*PurePosixPath(name).parts)
            if not same_identity(current, entry):
                blockers.append("changed-since-scan")
            if name != relative:
                blockers.extend(
                    engine.hard_protection(
                        current,
                        target,
                        exact_names,
                        known_mounts,
                        known_system_roots=known_system_roots,
                    )
                )
            matches = consumer_protection_matches(current, target, globs)
            if matches:
                blockers.append("consumer-protected-path")
                consumer_matches.extend(matches)
        if "truncated-not-inventoried" in blockers:
            state, detail = "unverified", "truncated-not-inventoried"
        else:
            vcs = engine.tracked_blocker(path, target)
            if vcs:
                blockers.append(vcs)
            state, detail = engine.candidate_handle_state(target, path, expected_paths)
            if state != "clear":
                blockers.append(
                    {"open": "live-handle", "needs_elevation": "needs-elevation"}.get(
                        state, "handle-state-unverified"
                    )
                )
        blockers = sorted(set(blockers))
        candidate_entry = entries[relative]
        logical_bytes = sum(
            entry_logical_file_bytes(entries[name]) for name in expected_paths
        )
        reclaimable_bytes = sum(
            value
            for name in expected_paths
            if (value := entry_reclaimable_local_bytes(entries[name])) is not None
        )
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
                and TIER_RANK[plan["tier"]] <= TIER_RANK[ceiling]
                and set(blockers) <= {PLATFORM_BLOCKER},
            }
        if isinstance(candidate_entry.get("in_flight_reason"), str):
            rule_fields["in_flight_reason"] = candidate_entry["in_flight_reason"]
        results.append(
            {
                "path": relative,
                "tier": plan["tier"],
                **rule_fields,
                "provenance": candidate["provenance"],
                "reason": candidate["reason"],
                "why_not_work_product": candidate["why_not_work_product"],
                "risk": candidate["risk"],
                "empty_directory": entry_is_empty_directory(candidate_entry, entries),
                "logical_bytes": logical_bytes,
                "reclaimable_local_bytes": reclaimable_bytes,
                "handle_state": state,
                "handle_detail": detail,
                "blockers": blockers,
                **protection_matches_field(consumer_matches),
            }
        )
        blocked = blocked or bool(blockers)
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
