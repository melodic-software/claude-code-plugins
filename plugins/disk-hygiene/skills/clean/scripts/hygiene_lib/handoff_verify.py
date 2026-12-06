"""Read-only manual-handoff revalidation and emptied-container verification."""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    GIT_METADATA_NAME,
    HANDOFF_REMOVAL_RECYCLE,
    HANDOFF_REMOVAL_UNLINK,
    TIER_RANK,
    HygieneError,
)
from hygiene_lib.handles import handle_state_contest_reason
from hygiene_lib.plan_preview import (
    resolve_snapshot_target,
    snapshot_truncated_paths,
)
from hygiene_lib.platform_fs import IO_AND_SUBPROCESS_ERRORS
from hygiene_lib.policy_rules import snapshot_protected_exact_names
from hygiene_lib.protection import (
    _casefold_names,
    _CasefoldedNames,
    consumer_protection_matches,
    protection_matches_field,
    snapshot_protection_globs,
)
from hygiene_lib.rollup import (
    entry_map,
    overlaps_truncated,
    subtree_names,
)
from hygiene_lib.vcs_evidence import (
    evidence_adjusted_protections,
    failed_vcs_evidence,
)

_HANDOFF_VERIFY_NOTE = (
    "Read-only revalidation for the manual handoff lane; this "
    "subcommand has no deletion capability. A clear verdict is valid "
    "only at emission time — in a multi-path run the earliest checks "
    "age while later paths are still probed, so verify one path per "
    "deletion (verify one, delete that one, then the next) and "
    "re-verify after any delay. The multi-path form is for reporting. "
    "emptied_containers names the inventoried directories the approved "
    "removals leave empty, deepest first, with the same categorical "
    "checks applied; they are not in the approved list, so removing one "
    "needs its own approval, and each is removable only after every "
    "path beneath it is gone. clear/not_clear count the approved paths "
    "only; not_clear includes gone paths, which do not by themselves "
    "make the command exit non-zero."
)


def emptied_container_order(
    settled: Iterable[str], entries: dict[str, dict[str, Any]]
) -> list[str]:
    removed: set[str] = set()
    for relative in settled:
        removed |= subtree_names(relative, entries)
    children: dict[str, set[str]] = {}
    for name in entries:
        parent = name.rsplit("/", 1)[0] if "/" in name else ""
        if parent:
            children.setdefault(parent, set()).add(name)
    emptied: set[str] = set()
    ordered: list[str] = []
    for name in sorted(children, key=removal_sort_key, reverse=True):
        entry = entries.get(name)
        if entry is None or entry.get("kind") != "directory" or name in removed:
            continue
        if "not-walked" in (entry.get("size_qualifiers") or []):
            continue
        if all(child in removed or child in emptied for child in children[name]):
            emptied.add(name)
            ordered.append(name)
    return ordered


def lstat_failure_verdict(relative: str, exc: OSError) -> dict[str, Any]:
    if isinstance(exc, FileNotFoundError):
        return {"path": relative, "verdict": "gone", "reasons": ["no-longer-present"]}
    reason = (
        "needs-elevation"
        if isinstance(exc, PermissionError)
        else "filesystem-state-unverified"
    )
    return {"path": relative, "verdict": "contested", "reasons": [reason]}


@dataclass(frozen=True)
class _VerifyContext:
    target: Path
    entries: dict[str, dict[str, Any]]
    exact_names: _CasefoldedNames
    known_mounts: set[Path]
    known_system_roots: tuple[Path, ...]
    globs: list[dict[str, str]]
    truncated_paths: set[str]


def _probe_container_live_state(
    target: Path,
    path: Path,
    expected_paths: set[str],
    drifted: set[str],
    contested: set[str],
) -> None:
    current_paths: set[str] | None = None
    try:
        found_paths = engine.current_descendants(target, path)
    except PermissionError:
        contested.add("needs-elevation")
    except (OSError, HygieneError):
        contested.add("filesystem-state-unverified")
    else:
        current_paths = found_paths
        if found_paths - expected_paths:
            drifted.add("changed-since-scan")
    try:
        vcs = engine.tracked_blocker(path, target)
    except IO_AND_SUBPROCESS_ERRORS:
        vcs = "vcs-state-unverified"
    if vcs:
        contested.add(vcs)
    handle_paths = current_paths if current_paths is not None else expected_paths
    try:
        state, detail = engine.candidate_handle_state(target, path, handle_paths)
    except IO_AND_SUBPROCESS_ERRORS:
        state, detail = "unverified", "handle-probe-failed"
    handle_reason = handle_state_contest_reason(state, detail)
    if handle_reason is not None:
        contested.add(handle_reason)


def verify_emptied_container(ctx: _VerifyContext, relative: str) -> dict[str, Any]:
    path = ctx.target.joinpath(*PurePosixPath(relative).parts)
    drifted: set[str] = set()
    contested: set[str] = set()
    try:
        info = path.lstat()
    except OSError as exc:
        return lstat_failure_verdict(relative, exc)
    if not engine.same_object_identity(info, ctx.entries[relative]):
        drifted.add("changed-since-scan")
    contested.update(
        engine.hard_protection(path, ctx.target, ctx.exact_names, ctx.known_mounts)
    )
    consumer_matches = consumer_protection_matches(path, ctx.target, ctx.globs)
    if consumer_matches:
        contested.add("consumer-protected-path")
    expected_paths = subtree_names(relative, ctx.entries)
    if overlaps_truncated(relative, ctx.truncated_paths):
        contested.add("truncated-not-inventoried")
    else:
        _probe_container_live_state(
            ctx.target, path, expected_paths, drifted, contested
        )
    verdict = "drifted" if drifted else "contested" if contested else "clear"
    return {
        "path": relative,
        "verdict": verdict,
        "reasons": sorted(drifted) + sorted(contested),
        **protection_matches_field(consumer_matches),
    }


def _evaluate_candidate_evidence(
    ctx: _VerifyContext,
    path: Path,
    current_paths: set[str],
    candidate_evidence: dict[str, dict[str, Any]],
    approved_and_eligible: tuple[list[str], bool],
) -> dict[str, Any] | None:
    if not candidate_evidence:
        return None
    approved, evidence_inventory_eligible = approved_and_eligible
    if not evidence_inventory_eligible:
        return failed_vcs_evidence("vcs-evidence-non-git-truncation")
    try:
        return engine.verify_vcs_checkout_evidence(
            ctx.target, path, current_paths, candidate_evidence, approved
        )
    except (*IO_AND_SUBPROCESS_ERRORS, HygieneError) as exc:
        return failed_vcs_evidence("vcs-evidence-state-unverified", error=str(exc))


def _check_expected_handoff_entry(
    ctx: _VerifyContext,
    name: str,
    relative: str,
    evidence_state: tuple[bool, bool, list[Path]],
    accumulators: tuple[
        set[str],
        set[str],
        list[dict[str, str]],
        dict[tuple[Path, bool | None], tuple[str, ...]],
    ],
) -> None:
    has_evidence, evidence_verified, repository_paths = evidence_state
    drifted, contested, consumer_matches, node_cache = accumulators
    entry = ctx.entries[name]
    current = ctx.target.joinpath(*PurePosixPath(name).parts)
    try:
        info = current.lstat()
    except FileNotFoundError:
        drifted.add("changed-since-scan")
    except PermissionError:
        contested.add("needs-elevation")
    except OSError:
        contested.add("filesystem-state-unverified")
    else:
        metadata_entry = any(
            current == repo / GIT_METADATA_NAME for repo in repository_paths
        )
        use_object_identity = (
            has_evidence and metadata_entry and entry.get("kind") == "directory"
        )
        identity_matches = (
            engine.same_object_identity(info, entry)
            if use_object_identity
            else engine.same_stat_identity(info, entry)
        )
        if not identity_matches:
            drifted.add("changed-since-scan")
    if name != relative:
        current_protections = engine.hard_protection(
            current,
            ctx.target,
            ctx.exact_names,
            ctx.known_mounts,
            known_system_roots=ctx.known_system_roots,
            node_cache=node_cache,
        )
        if evidence_verified:
            current_protections = evidence_adjusted_protections(
                current_protections,
                current,
                ctx.target,
                repository_paths,
                ctx.exact_names,
            )
        contested.update(current_protections)
    matches = consumer_protection_matches(current, ctx.target, ctx.globs)
    if matches:
        contested.add("consumer-protected-path")
        consumer_matches.extend(matches)


def _probe_handoff_vcs_and_handles(
    target: Path,
    path: Path,
    expected_paths: set[str],
    evidence_verified: bool,
    contested: set[str],
) -> None:
    try:
        vcs = engine.tracked_blocker(path, target)
    except IO_AND_SUBPROCESS_ERRORS:
        vcs = "vcs-state-unverified"
    if vcs and not (evidence_verified and vcs == "vcs-tracked-content"):
        contested.add(vcs)
    try:
        state, detail = engine.candidate_handle_state(target, path, expected_paths)
    except IO_AND_SUBPROCESS_ERRORS:
        state, detail = "unverified", "handle-probe-failed"
    handle_reason = handle_state_contest_reason(state, detail)
    if handle_reason is not None:
        contested.add(handle_reason)


def _current_handoff_paths(
    target: Path,
    path: Path,
    expected_paths: set[str],
    opaque_git: bool,
    contested: set[str],
) -> set[str]:
    try:
        return engine.current_descendants(target, path, opaque_git_metadata=opaque_git)
    except PermissionError:
        contested.add("needs-elevation")
    except (OSError, HygieneError):
        contested.add("filesystem-state-unverified")
    return expected_paths


def _verify_single_handoff_path(
    ctx: _VerifyContext,
    relative: str,
    approved: list[str],
    vcs_evidence: dict[str, dict[str, Any]] | None,
    node_cache: dict[tuple[Path, bool | None], tuple[str, ...]],
) -> dict[str, Any]:
    path = ctx.target.joinpath(*PurePosixPath(relative).parts)
    try:
        path.lstat()
    except OSError as exc:
        return lstat_failure_verdict(relative, exc)
    drifted: set[str] = set()
    contested: set[str] = set()
    consumer_matches: list[dict[str, str]] = []
    candidate_pure = PurePosixPath(relative)
    candidate_evidence = {
        repository: config
        for repository, config in (vcs_evidence or {}).items()
        if (
            (repository_pure := PurePosixPath(repository)) == candidate_pure
            or candidate_pure in repository_pure.parents
        )
    }
    candidate_protections = engine.hard_protection(
        path,
        ctx.target,
        ctx.exact_names,
        ctx.known_mounts,
        known_system_roots=ctx.known_system_roots,
        node_cache=node_cache,
    )
    truncated = overlaps_truncated(relative, ctx.truncated_paths)
    overlapping_truncations = {
        name
        for name in ctx.truncated_paths
        if name == relative
        or name.startswith(relative + "/")
        or relative.startswith(name + "/")
    }
    configured_git_truncations = {
        (PurePosixPath(repository) / GIT_METADATA_NAME).as_posix()
        for repository in candidate_evidence
    }
    evidence_inventory_eligible = bool(candidate_evidence) and not (
        overlapping_truncations - configured_git_truncations
    )
    expected_paths = subtree_names(relative, ctx.entries)
    if truncated and not evidence_inventory_eligible:
        contested.add("truncated-not-inventoried")
        current_paths = expected_paths
    else:
        current_paths = _current_handoff_paths(
            ctx.target, path, expected_paths, bool(candidate_evidence), contested
        )
    evidence_result = _evaluate_candidate_evidence(
        ctx,
        path,
        current_paths,
        candidate_evidence,
        (approved, evidence_inventory_eligible),
    )
    if evidence_result is not None:
        contested.update(evidence_result["blockers"])
    evidence_verified = (
        evidence_result is not None and evidence_result["status"] == "verified"
    )
    repository_paths = [
        ctx.target.joinpath(*PurePosixPath(value).parts)
        for value in (evidence_result or {}).get("repositories", [])
    ]
    if evidence_verified:
        candidate_protections = evidence_adjusted_protections(
            candidate_protections, path, ctx.target, repository_paths, ctx.exact_names
        )
        git_metadata_truncations = {
            (repo / GIT_METADATA_NAME).relative_to(ctx.target).as_posix()
            for repo in repository_paths
        }
        truncated = bool(overlapping_truncations - git_metadata_truncations)
    if truncated:
        contested.add("truncated-not-inventoried")
    contested.update(candidate_protections)
    if current_paths != expected_paths:
        drifted.add("changed-since-scan")
    for name in expected_paths:
        _check_expected_handoff_entry(
            ctx,
            name,
            relative,
            (bool(candidate_evidence), evidence_verified, repository_paths),
            (drifted, contested, consumer_matches, node_cache),
        )
    if not truncated or evidence_inventory_eligible:
        _probe_handoff_vcs_and_handles(
            ctx.target, path, expected_paths, evidence_verified, contested
        )
    verdict = "drifted" if drifted else "contested" if contested else "clear"
    item: dict[str, Any] = {
        "path": relative,
        "verdict": verdict,
        "reasons": sorted(drifted) + sorted(contested),
        **protection_matches_field(consumer_matches),
    }
    if evidence_result is not None:
        item["vcs_evidence"] = evidence_result
    return item


def handoff_verify(
    snapshot: dict[str, Any],
    approved: list[str],
    vcs_evidence: dict[str, dict[str, Any]] | None = None,
) -> dict[str, Any]:
    target, known_mounts = resolve_snapshot_target(snapshot)
    ctx = _VerifyContext(
        target=target,
        entries=entry_map(snapshot),
        exact_names=_casefold_names(snapshot_protected_exact_names(snapshot)),
        known_mounts=known_mounts,
        known_system_roots=tuple(root.absolute() for root in engine.system_roots()),
        globs=snapshot_protection_globs(snapshot),
        truncated_paths=snapshot_truncated_paths(snapshot),
    )
    verdicts: list[dict[str, Any]] = []
    containers: list[dict[str, Any]] = []
    for _ in range(2):
        node_cache: dict[tuple[Path, bool | None], tuple[str, ...]] = {}
        verdicts = [
            _verify_single_handoff_path(
                ctx, relative, approved, vcs_evidence, node_cache
            )
            for relative in approved
        ]
        settled = [
            item["path"] for item in verdicts if item["verdict"] in {"clear", "gone"}
        ]
        containers = [
            engine.verify_emptied_container(ctx, relative)
            for relative in emptied_container_order(settled, ctx.entries)
        ]
        if not containers:
            break
    clear = sum(1 for item in verdicts if item["verdict"] == "clear")
    return {
        "status": "handoff-verify-complete",
        "target": str(ctx.target),
        "verdicts": verdicts,
        "clear": clear,
        "not_clear": len(verdicts) - clear,
        "emptied_containers": containers,
        "removable_emptied_containers": sum(
            1 for item in containers if item["verdict"] == "clear"
        ),
        "note": _HANDOFF_VERIFY_NOTE,
    }


def handoff_verify_blocks(result: dict[str, Any]) -> bool:
    return any(item["verdict"] not in {"clear", "gone"} for item in result["verdicts"])


def removal_sort_key(relative: str) -> tuple[int, str]:
    """Bottom-up ordering key: deeper paths sort later."""
    return (len(PurePosixPath(relative).parts), relative)


def removal_entries(relative: str, entries: dict[str, dict[str, Any]]) -> list[str]:
    return sorted(subtree_names(relative, entries), key=removal_sort_key, reverse=True)


def handoff_removal() -> tuple[str, list[str]]:
    """How this host removes a handoff-apply path, and what blocks that."""
    if engine.os_key() == "windows":
        return HANDOFF_REMOVAL_RECYCLE, []
    return HANDOFF_REMOVAL_UNLINK, engine.execution_blockers()


def handoff_tier_refusals(
    entries: dict[str, dict[str, Any]], approved: list[str], tier: str
) -> list[str]:
    """Each approved path ``tier`` cannot cover, with why; empty when all can."""
    refusals = []
    for relative in approved:
        hints = entries[relative].get("hints")
        ceilings = [
            hint.get("confidence_ceiling") if isinstance(hint, dict) else None
            for hint in (hints if isinstance(hints, list) else [])
        ]
        if not ceilings:
            refusals.append(f"{relative}: no hint")
        else:
            valid_ceilings = [
                ceiling
                for ceiling in ceilings
                if isinstance(ceiling, str) and ceiling in TIER_RANK
            ]
            if len(valid_ceilings) != len(ceilings):
                refusals.append(f"{relative}: unreadable hint confidence_ceiling")
            else:
                lowest = min(valid_ceilings, key=TIER_RANK.__getitem__)
                if TIER_RANK[tier] > TIER_RANK[lowest]:
                    refusals.append(
                        f"{relative}: {tier} ranks above its lowest hint "
                        f"confidence_ceiling, {lowest}"
                    )
    return refusals
