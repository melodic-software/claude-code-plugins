"""Gated handoff-apply lane: Recycle Bin on Windows, fd-relative unlink on Linux."""

from __future__ import annotations

import os
import shutil
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    GIT_METADATA_NAME,
    HANDOFF_REMOVAL_RECYCLE,
    HANDOFF_REMOVAL_UNLINK,
    HygieneError,
)
from hygiene_lib.handles import candidate_handle_skips
from hygiene_lib.handoff_verify import (
    handoff_tier_refusals,
    removal_entries,
)
from hygiene_lib.plan_preview import same_removal_identity
from hygiene_lib.platform_fs import IO_AND_SUBPROCESS_ERRORS
from hygiene_lib.policy_rules import snapshot_protected_exact_names
from hygiene_lib.protection import (
    _casefold_names,
    consumer_protection_matches,
    snapshot_protection_globs,
)
from hygiene_lib.removal import protected_skip, removal_failure_skip
from hygiene_lib.rollup import (
    entry_is_empty_directory,
    entry_logical_file_bytes,
    entry_map,
    entry_reclaimable_local_bytes,
    subtree_names,
)
from hygiene_lib.vcs_evidence import evidence_adjusted_protections


@dataclass(frozen=True)
class HandoffReportInputs:
    target: Path
    tier: str
    removal: str
    verdicts: list[dict[str, Any]]
    removed: list[dict[str, Any]]
    skipped: list[dict[str, str]]
    permanent_delete_used: bool = False
    free_space_delta: int | None = 0


def build_handoff_apply_report(inputs: HandoffReportInputs) -> dict[str, Any]:
    """A handoff-apply report: ``blocked`` when nothing was removed."""
    status = (
        "completed"
        if not inputs.skipped
        else "completed-with-skips"
        if inputs.removed
        else "blocked"
    )
    return {
        "status": status,
        "tier": inputs.tier,
        "target": str(inputs.target),
        "removal": inputs.removal,
        "verdicts": inputs.verdicts,
        "accept_unpublished": [
            acknowledgement
            for verdict in inputs.verdicts
            for acknowledgement in verdict.get("vcs_evidence", {}).get(
                "accept_unpublished", []
            )
        ],
        "removed": inputs.removed,
        "skipped": inputs.skipped,
        "paths_removed": len(inputs.removed),
        "empty_directories_removed": sum(
            1 for item in inputs.removed if item["empty_directory"]
        ),
        "logical_bytes_removed": sum(item["logical_bytes"] for item in inputs.removed),
        "reclaimable_local_bytes_removed": sum(
            item["reclaimable_local_bytes"] for item in inputs.removed
        ),
        "permanent_delete_used": inputs.permanent_delete_used,
        "observed_free_space_delta_bytes": inputs.free_space_delta,
    }


def handoff_apply_report(
    target: Path,
    tier: str,
    removal: str,
    verdicts: list[dict[str, Any]],
    removed: list[dict[str, Any]],
    skipped: list[dict[str, str]],
    *,
    permanent_delete_used: bool = False,
    free_space_delta: int | None = 0,
) -> dict[str, Any]:
    return build_handoff_apply_report(
        HandoffReportInputs(
            target=target,
            tier=tier,
            removal=removal,
            verdicts=verdicts,
            removed=removed,
            skipped=skipped,
            permanent_delete_used=permanent_delete_used,
            free_space_delta=free_space_delta,
        )
    )


@dataclass(frozen=True)
class _HandoffPathContext:
    snapshot: dict[str, Any]
    entries: dict[str, dict[str, Any]]
    target: Path
    relative: str
    verdict: dict[str, Any]


def handoff_apply(
    snapshot: dict[str, Any],
    approved: list[str],
    tier: str,
    vcs_evidence: dict[str, dict[str, Any]] | None,
) -> dict[str, Any]:
    """Re-verify each approved path of one tier; remove the ones that are ``clear``."""
    target = Path(snapshot["target"]).absolute()
    entries = entry_map(snapshot)
    refusals = handoff_tier_refusals(entries, approved, tier)
    if refusals:
        raise HygieneError(
            f"--tier {tier} is refused for the whole batch, so nothing was "
            "removed: " + "; ".join(refusals)
        )
    removal, blockers = engine.handoff_removal()
    if removal == HANDOFF_REMOVAL_RECYCLE:
        blockers = blockers + sorted(
            {
                refusal
                for relative in approved
                if (
                    refusal := engine.recycle_bin_refusal(
                        target.joinpath(*PurePosixPath(relative).parts)
                    )
                )
            }
        )
    if blockers:
        detail = ", ".join(blockers)
        return build_handoff_apply_report(
            HandoffReportInputs(
                target=target,
                tier=tier,
                removal=removal,
                verdicts=[],
                removed=[],
                skipped=[protected_skip(relative, detail) for relative in approved],
            )
        )
    before = shutil.disk_usage(target).free
    verdicts: list[dict[str, Any]] = []
    removed: list[dict[str, Any]] = []
    skipped: list[dict[str, str]] = []
    permanent = False
    target_fd = (
        os.open(target, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        if removal == HANDOFF_REMOVAL_UNLINK
        else None
    )

    def stop(index: int, reason: str) -> None:
        skipped.extend(
            protected_skip(name, f"batch stopped: {reason}")
            for name in approved[index:]
        )

    try:
        if target_fd is not None and not engine.same_object_identity(
            os.fstat(target_fd), snapshot["target_identity"]
        ):
            raise HygieneError("anchored target was replaced since the snapshot")
        for index, relative in enumerate(approved):
            try:
                result = engine.handoff_verify(snapshot, [relative], vcs_evidence)
                verdict = result["verdicts"][0]
                verdicts.append(verdict)
                if verdict["verdict"] != "clear":
                    reasons = ", ".join(verdict["reasons"])
                    skipped.append(
                        protected_skip(relative, f"{verdict['verdict']}: {reasons}")
                    )
                    continue
                path_ctx = _HandoffPathContext(
                    snapshot=snapshot,
                    entries=entries,
                    target=target,
                    relative=relative,
                    verdict=verdict,
                )
                if target_fd is None:
                    path_removed, path_skipped, path_permanent = recycle_handoff_path(
                        path_ctx
                    )
                else:
                    path_removed, path_skipped = unlink_handoff_path(
                        path_ctx, target_fd
                    )
                    path_permanent = bool(path_removed)
            except (HygieneError, *IO_AND_SUBPROCESS_ERRORS) as exc:
                stop(index, str(exc))
                break
            removed += path_removed
            skipped += path_skipped
            permanent = permanent or path_permanent
            if target_fd is None and path_permanent:
                stop(index + 1, f"the shell removed {relative} without recycling it")
                break
    finally:
        if target_fd is not None:
            os.close(target_fd)
    try:
        free_space_delta: int | None = shutil.disk_usage(target).free - before
    except OSError:
        free_space_delta = None
    return build_handoff_apply_report(
        HandoffReportInputs(
            target=target,
            tier=tier,
            removal=removal,
            verdicts=verdicts,
            removed=removed,
            skipped=skipped,
            permanent_delete_used=permanent,
            free_space_delta=free_space_delta,
        )
    )


def recycle_handoff_path(
    ctx: _HandoffPathContext,
) -> tuple[list[dict[str, Any]], list[dict[str, str]], bool]:
    """Recycle one approved path whose verdict is ``clear``, whole, on Windows."""
    evidence = ctx.verdict.get("vcs_evidence", {})
    if evidence.get("status") == "verified":
        globs = snapshot_protection_globs(ctx.snapshot)
        for repository in evidence.get("repositories", []):
            metadata_dir = ctx.target.joinpath(*PurePosixPath(repository).parts)
            blocker = engine.opaque_contents_blocker(
                metadata_dir / GIT_METADATA_NAME, ctx.target, globs, set()
            )
            if blocker:
                return [], [protected_skip(ctx.relative, blocker)], False
    recycled = engine.windows_recycle(
        ctx.target.joinpath(*PurePosixPath(ctx.relative).parts)
    )
    if recycled["outcome"] not in {"recycled", "removed"}:
        outcome = (
            "recycle-refused" if recycled["outcome"] == "refused" else "delete-failed"
        )
        skip = {"path": ctx.relative, "outcome": outcome, "detail": recycled["detail"]}
        return [], [skip], recycled["permanent"]
    names = subtree_names(ctx.relative, ctx.entries)
    in_bin = recycled["outcome"] == "recycled"
    reclaimable = (entry_reclaimable_local_bytes(ctx.entries[name]) for name in names)
    item = {
        "path": ctx.relative,
        "empty_directory": entry_is_empty_directory(
            ctx.entries[ctx.relative], ctx.entries
        ),
        "logical_bytes": sum(
            entry_logical_file_bytes(ctx.entries[name]) for name in names
        ),
        "reclaimable_local_bytes": 0 if in_bin else sum(v for v in reclaimable if v),
        "recycled": in_bin,
    }
    return [item], [], recycled["permanent"]


def unlink_handoff_path(
    ctx: _HandoffPathContext,
    target_fd: int,
) -> tuple[list[dict[str, Any]], list[dict[str, str]]]:
    """Delete one approved path whose verdict is ``clear``, fd-relative, on Linux."""
    evidence = ctx.verdict.get("vcs_evidence", {})
    tracked_waived = evidence.get("status") == "verified"
    repository_paths = [
        ctx.target.joinpath(*PurePosixPath(value).parts)
        for value in evidence.get("repositories", [])
        if tracked_waived
    ]
    git_metadata = {repository / GIT_METADATA_NAME for repository in repository_paths}
    exact_names = _casefold_names(snapshot_protected_exact_names(ctx.snapshot))
    known_system_roots = tuple(root.absolute() for root in engine.system_roots())
    globs = snapshot_protection_globs(ctx.snapshot)

    def consumer_protected(path: Path) -> bool:
        return bool(consumer_protection_matches(path, ctx.target, globs))

    def path_blockers(path: Path, mounts: set[Path], tracked: bool) -> list[str]:
        reasons = evidence_adjusted_protections(
            engine.hard_protection(
                path,
                ctx.target,
                exact_names,
                mounts,
                known_system_roots=known_system_roots,
            ),
            path,
            ctx.target,
            repository_paths,
            exact_names,
        )
        if consumer_protected(path):
            reasons.append("consumer-protected-path")
        if tracked and path not in git_metadata:
            try:
                vcs = engine.tracked_blocker(path, ctx.target)
            except IO_AND_SUBPROCESS_ERRORS:
                vcs = "vcs-state-unverified"
            if vcs and not (tracked_waived and vcs == "vcs-tracked-content"):
                reasons.append(vcs)
        return sorted(set(reasons))

    known_mounts, mount_error = engine.linux_mount_points()
    if mount_error:
        return [], [protected_skip(ctx.relative, "mount-state-unverified")]
    candidate_blockers = path_blockers(
        ctx.target.joinpath(*PurePosixPath(ctx.relative).parts),
        known_mounts,
        tracked=True,
    )
    candidate_blockers += [
        blocker
        for metadata_dir in sorted(git_metadata)
        if (
            blocker := engine.opaque_contents_blocker(
                metadata_dir, ctx.target, globs, known_mounts
            )
        )
    ]
    if candidate_blockers:
        return [], [protected_skip(ctx.relative, ", ".join(candidate_blockers))]
    removed: list[dict[str, Any]] = []
    skipped: list[dict[str, str]] = []
    selected = removal_entries(ctx.relative, ctx.entries)
    fresh_mounts, fresh_mount_error = engine.linux_mount_points()
    handle_skips = (
        {}
        if fresh_mount_error
        else candidate_handle_skips(ctx.target, ctx.relative, selected)
    )
    resolved_parents: dict[str, Path] = {}
    for name in selected:
        entry = ctx.entries[name]
        path = ctx.target.joinpath(*PurePosixPath(name).parts)
        if not same_removal_identity(path, entry) or engine.is_linkish(path):
            skipped.append({"path": name, "outcome": "changed-or-link"})
            continue
        if fresh_mount_error:
            skipped.append(protected_skip(name, "mount-state-unverified"))
            continue
        purge = entry["kind"] == "directory" and path in git_metadata
        fresh_blockers = path_blockers(path, fresh_mounts, tracked=False)
        if purge and not fresh_blockers:
            contents_blocker = engine.opaque_contents_blocker(
                path, ctx.target, globs, fresh_mounts
            )
            fresh_blockers = [contents_blocker] if contents_blocker else []
        if fresh_blockers:
            skipped.append(protected_skip(name, ", ".join(fresh_blockers)))
            continue
        if name in handle_skips:
            skipped.append(handle_skips[name])
            continue
        try:
            engine.anchored_remove(
                target_fd,
                name,
                entry,
                ctx.entries,
                ctx.target,
                purge_protected=consumer_protected if purge else None,
                resolved_parents=resolved_parents,
            )
        except (HygieneError, OSError) as exc:
            skipped.append(removal_failure_skip(name, exc))
            continue
        removed.append(
            {
                "path": name,
                "empty_directory": entry_is_empty_directory(entry, ctx.entries),
                "logical_bytes": entry_logical_file_bytes(entry),
                "reclaimable_local_bytes": entry_reclaimable_local_bytes(entry) or 0,
                **({"contents_purged": True} if purge else {}),
            }
        )
    return removed, skipped
