"""CLI handler for the ``scan`` subcommand and its root-children lane."""

from __future__ import annotations

import argparse
import sys
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.advisory import top_level_entry_count
from hygiene_lib.constants import (
    MOUNT_POINT_CHILDREN_NOTE,
    MOUNT_POINT_TARGET_HINT,
    PROTECTED_TARGET_HINT,
    HygieneError,
)
from hygiene_lib.platform_fs import has_linkish_component
from hygiene_lib.policy_rules import load_in_flight_refs, load_policy
from hygiene_lib.protection import has_protected_path_component
from hygiene_lib.rollup import scan_complete_payload, scan_stdout_payload
from hygiene_lib.root_children import (
    enumerate_root_children,
    normalize_root_child_selection,
    root_children_skipped_reason_counts,
    withheld_home_container_note,
)
from hygiene_lib.scanner import scan_tree
from hygiene_lib.state_io import (
    annotate_investigated_catalog,
    emit,
    model_output_path,
    write_json,
)

_EXIT_INVALID_OR_BLOCKED = 2
_SIZES_ONLY_SCAN_NOTE = (
    "Sizes-only walk: no per-entry inventory was "
    "written; children_rollup and rollup_precision "
    "carry exact subtree totals when the walk was "
    "complete. Use a normal scan when you need hints, "
    "protected_reasons, or handoff paths."
)
_FULL_SCAN_NOTE = (
    "Safe tidiness is the primary objective; "
    "reclaimable bytes are a secondary signal. "
    "empty_directory_count names walked empty "
    "directories (logical_size 0, not truncated) so "
    "zero-byte residue stays visible. "
    "empty_file_count names inventoried zero-byte "
    "files the same way. "
    "unhinted_entries is entries minus "
    "hinted_entries. Every inventoried entry no hint "
    "judged is left to positional review, so hint "
    "coverage reads as a rate, not a bare count. "
    "Hints are discovery signals, never cleanup "
    "verdicts. ranked_entries counts entries a "
    "review signal reached (discovery hint, "
    "sibling-mtime cluster, size collision); each "
    "entry's review_rank names its signals, and an "
    "unranked entry has a null position. The rank "
    "orders review only and never changes "
    "eligibility. children_rollup carries one row per "
    "immediate child; its logical_bytes, entry_count "
    "and newest_mtime_ns are exact where walked is "
    "true and null where it is false, never 0. "
    "target_reclaimable_local_bytes excludes every "
    "entry whose size_qualifiers is non-empty "
    "(cloud-placeholder, hardlinked, sparse, "
    "virtual-disk, not-walked). Both totals count "
    "walked subtrees only: when "
    "totals_are_lower_bounds is true, some subtree "
    "was not walked, so read them as lower bounds; "
    "truncation_reasons maps each unwalked path to "
    "its cause (vcs-boundary, protected, depth-cut, "
    "scan-error, root-child-unselected)."
)
_ROOT_CHILDREN_SCAN_NOTE_PREFIX = (
    "Root-children mode inventoried only the "
    "selected immediate children; the scan "
    "target itself and every skipped "
    "OS-owned/hidden/system/reparse or unselected "
    "sibling were never walked, so children_rollup "
    "covers the selected children only. unhinted_entries is "
    "entries minus hinted_entries: every "
    "inventoried entry no hint judged, left to "
    "positional review. Hints are discovery "
    "signals, never cleanup verdicts. "
    "ranked_entries counts entries a review signal "
    "reached; review_rank orders review only."
)


@dataclass(frozen=True)
class _RootChildrenScanContext:
    target: Path
    policy: dict[str, Any]
    known_mounts: set[Path]
    advisory: dict[str, Any] | None
    output_path: Path
    in_flight_refs: list[dict[str, str]]


def load_cli_policy(args: argparse.Namespace) -> dict[str, Any]:
    policy = load_policy(
        Path(args.policy).expanduser().absolute() if args.policy else None,
        Path(args.project_dir).expanduser().absolute() if args.project_dir else None,
        args.user_policy,
    )
    for warning in policy["policy_warnings"]:
        print(f"warning: {warning}", file=sys.stderr)
    return policy


def _handle_mount_point_listing(
    args: argparse.Namespace,
    ctx: _RootChildrenScanContext,
    admitted: list[dict[str, Any]],
    skipped: list[dict[str, Any]],
) -> int:
    listing = {
        "status": "root-children-selection-required",
        "target": str(ctx.target),
        "mount_point_target": True,
        "admitted_children": admitted,
        "skipped_children": skipped,
        "root_children_skipped": root_children_skipped_reason_counts(skipped),
        "os_autoclean": ctx.advisory,
        "note": MOUNT_POINT_CHILDREN_NOTE,
    }
    if not args.quiet:
        return emit(listing, 0)
    write_json(ctx.output_path, listing)
    kinds = Counter(str(item.get("kind", "unknown")) for item in admitted)
    summary = {
        key: value
        for key, value in listing.items()
        if key not in {"admitted_children", "skipped_children"}
    }
    return emit(
        {
            **summary,
            "admitted_kinds": dict(sorted(kinds.items())),
            "listing_path": str(ctx.output_path),
        },
        0,
    )


def _handle_root_children_scan(
    args: argparse.Namespace,
    ctx: _RootChildrenScanContext,
) -> int:
    os_managed = engine.is_os_managed_target(ctx.target)
    volume_root = engine.is_volume_root(ctx.target)
    mounted, _ = engine.mount_state(ctx.target, ctx.known_mounts)
    mount_point_target = mounted and not volume_root
    admitted, skipped = enumerate_root_children(
        ctx.target,
        ctx.policy,
        ctx.known_mounts,
        strict_volume_root=volume_root or mount_point_target,
    )
    if mount_point_target:
        return _handle_mount_point_listing(args, ctx, admitted, skipped)
    selected_root_children = list(args.root_child or [])
    if not selected_root_children:
        home_note = withheld_home_container_note(skipped)
        if os_managed:
            selection_note = (
                "OS-managed volume roots are never walked as a "
                "whole. Re-run with --root-children and one or "
                "more explicit --root-child NAME flags naming "
                "admitted immediate children; a general "
                "'clean everything' is not selection." + home_note
            )
        else:
            selection_note = (
                "Re-run with --root-children and one or more "
                "explicit --root-child NAME flags naming admitted "
                "immediate children of this target; a general "
                "'clean everything' is not selection. Selected "
                "children are inventoried into one snapshot "
                "without walking the rest of the target." + home_note
            )
        return emit(
            {
                "status": "root-children-selection-required",
                "target": str(ctx.target),
                "admitted_children": admitted,
                "skipped_children": skipped,
                "root_children_skipped": root_children_skipped_reason_counts(skipped),
                "os_autoclean": ctx.advisory,
                "note": selection_note,
            },
            0,
        )
    resolved_children = normalize_root_child_selection(
        selected_root_children, admitted, skipped=skipped
    )
    child_large_reasons: list[str] = []
    for child_name in resolved_children:
        child_path = ctx.target / child_name
        child_large_reasons.extend(
            f"{child_name}:{reason}" for reason in engine.large_scan_reasons(child_path)
        )
    needs_large_confirmation = (
        bool(child_large_reasons)
        and args.max_depth is None
        and not args.confirmed_large_scan
    )
    if needs_large_confirmation:
        return emit(
            {
                "status": "large-target-confirmation-required",
                "target": str(ctx.target),
                "root_children_selected": resolved_children,
                "large_target_reasons": sorted(set(child_large_reasons)),
                "os_autoclean": ctx.advisory,
                "note": (
                    "A selected root child is a known-large scan "
                    "root; re-run with --max-depth N (preferred) or, "
                    "only after the human confirms a full walk, "
                    "--confirmed-large-scan."
                ),
            },
            0,
        )
    try:
        snapshot = scan_tree(
            ctx.target,
            ctx.policy,
            args.max_depth,
            root_children=resolved_children,
            sizes_only=bool(args.sizes_only),
            in_flight_refs=ctx.in_flight_refs,
        )
    except HygieneError as exc:
        return emit(
            {
                "status": "invalid-or-blocked",
                "error": str(exc),
                "os_autoclean": ctx.advisory,
            },
            _EXIT_INVALID_OR_BLOCKED,
        )
    snapshot["root_children_skipped"] = skipped
    annotate_investigated_catalog(snapshot)
    write_json(ctx.output_path, snapshot)
    skipped_counts = root_children_skipped_reason_counts(skipped)
    home_note = withheld_home_container_note(skipped)
    payload = scan_stdout_payload(
        scan_complete_payload(
            ctx.target,
            ctx.output_path,
            snapshot,
            ctx.policy,
            ctx.advisory,
            _ROOT_CHILDREN_SCAN_NOTE_PREFIX + home_note,
            {
                "root_children_mode": True,
                "root_children_selected": resolved_children,
                "root_children_skipped": skipped_counts,
            },
        ),
        args.quiet,
    )
    if home_note and home_note.strip() not in payload["note"]:
        payload["note"] = str(payload["note"]) + home_note
    return emit(payload)


def _validate_scan_target(
    args: argparse.Namespace,
) -> tuple[Path, set[Path], int | None]:
    target_input = Path(args.target).expanduser().absolute()
    if not target_input.is_dir() or has_linkish_component(target_input):
        raise HygieneError(
            "target must be an existing directory with no link or reparse-point component"
        )
    target = target_input.resolve(strict=True)
    known_mounts, mount_error = engine.linux_mount_points()
    mounted, target_mount_error = engine.mount_state(target, known_mounts)
    if mount_error or target_mount_error:
        raise HygieneError("target mount state is unverified")
    root_children_mode = bool(args.root_children)
    selected_root_children = list(args.root_child or [])
    if selected_root_children and not root_children_mode:
        raise HygieneError("--root-child requires --root-children")
    os_managed = engine.is_os_managed_target(target)
    volume_root = engine.is_volume_root(target)
    if os_managed and not root_children_mode:
        raise HygieneError("OS-managed roots are not valid audit targets")
    if os_managed and not volume_root:
        raise HygieneError(
            "--root-children on an OS-managed target requires a volume-root target"
        )
    mount_point_target = mounted and not volume_root
    if mount_point_target and not root_children_mode:
        return (
            target,
            known_mounts,
            emit(
                {
                    "status": "invalid-or-blocked",
                    "error": "mount points are not valid audit targets",
                    "hint": MOUNT_POINT_TARGET_HINT,
                },
                _EXIT_INVALID_OR_BLOCKED,
            ),
        )
    if mount_point_target and selected_root_children:
        raise HygieneError(
            "a mount-point target lists its immediate children only; "
            "scan an admitted child directory as its own target"
        )
    return target, known_mounts, None


def handle_scan_command(args: argparse.Namespace) -> int:
    target, known_mounts, early_exit = _validate_scan_target(args)
    if early_exit is not None:
        return early_exit
    policy = load_cli_policy(args)
    if has_protected_path_component(target, set(policy["protected_exact_names"])):
        return emit(
            {
                "status": "invalid-or-blocked",
                "error": "protected shell-folder and profile-hive roots are not valid audit targets",
                "hint": PROTECTED_TARGET_HINT,
            },
            _EXIT_INVALID_OR_BLOCKED,
        )
    if args.max_depth is not None and args.max_depth < 1:
        raise HygieneError("--max-depth must be a positive integer")
    in_flight_refs = (
        load_in_flight_refs(Path(args.in_flight_refs).expanduser().absolute())
        if args.in_flight_refs
        else []
    )
    output_path = model_output_path(args.output)
    advisory = engine.os_autoclean_advisory(target, policy)
    if bool(args.root_children):
        return _handle_root_children_scan(
            args,
            _RootChildrenScanContext(
                target=target,
                policy=policy,
                known_mounts=known_mounts,
                advisory=advisory,
                output_path=output_path,
                in_flight_refs=in_flight_refs,
            ),
        )
    sizes_only = bool(args.sizes_only)
    large_reasons = engine.large_scan_reasons(target)
    needs_large_confirmation = (
        bool(large_reasons) and args.max_depth is None and not args.confirmed_large_scan
    )
    if needs_large_confirmation:
        immediate_entries, probe_error = top_level_entry_count(target)
        return emit(
            {
                "status": "large-target-confirmation-required",
                "target": str(target),
                "large_target_reasons": large_reasons,
                "immediate_entries": immediate_entries,
                "probe_error": probe_error,
                "os_autoclean": advisory,
                "note": (
                    "This is a known-large scan root; an unbounded "
                    "recursive walk is gated at the engine. Re-run with "
                    "--max-depth N for a bounded pass (start with "
                    "--max-depth 1), or, only after the human confirms a "
                    "full walk, add --confirmed-large-scan."
                ),
            },
            0,
        )
    try:
        snapshot = scan_tree(
            target,
            policy,
            args.max_depth,
            sizes_only=sizes_only,
            in_flight_refs=in_flight_refs,
        )
    except HygieneError as exc:
        return emit(
            {
                "status": "invalid-or-blocked",
                "error": str(exc),
                "os_autoclean": advisory,
            },
            _EXIT_INVALID_OR_BLOCKED,
        )
    annotate_investigated_catalog(snapshot)
    write_json(output_path, snapshot)
    return emit(
        scan_stdout_payload(
            scan_complete_payload(
                target,
                output_path,
                snapshot,
                policy,
                advisory,
                _SIZES_ONLY_SCAN_NOTE if sizes_only else _FULL_SCAN_NOTE,
            ),
            args.quiet,
        )
    )
