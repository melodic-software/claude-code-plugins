"""Entry metadata, size accounting, child rollups, and scan stdout payloads."""

from __future__ import annotations

import os
import stat
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Any

import ranking_signals

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    FILE_ATTRIBUTE_SPARSE_FILE,
    QUIET_ROOT_CHILDREN_SCAN_NOTE,
    QUIET_SCAN_NOTE,
    ST_BLOCKS_BYTES,
    HygieneError,
)
from hygiene_lib.platform_fs import windows_escaping_path


@dataclass(frozen=True)
class ScanPayloadInputs:
    target: Path
    output_path: Path
    snapshot: dict[str, Any]
    policy: dict[str, Any]
    advisory: dict[str, Any] | None
    note: str
    extra: dict[str, Any] | None = None


def build_scan_complete_payload(inputs: ScanPayloadInputs) -> dict[str, Any]:
    entries = inputs.snapshot["entries"]
    hinted = sum(1 for entry in entries if entry.get("hints"))
    ranking = inputs.snapshot.get("review_ranking") or {}
    payload: dict[str, Any] = {
        "status": "scan-complete",
        "target": str(inputs.target),
        **(inputs.extra or {}),
        "snapshot": str(inputs.output_path),
        "entries": len(entries),
        "hinted_entries": hinted,
        "unhinted_entries": len(entries) - hinted,
        "ranked_entries": ranking.get("ranked_entries", 0),
        "unranked_entries": ranking.get("unranked_entries", len(entries)),
        "entries_by_signal": ranking.get(
            "entries_by_signal", dict.fromkeys(ranking_signals.SIGNALS, 0)
        ),
        "empty_directory_count": inputs.snapshot["empty_directory_count"],
        "empty_file_count": inputs.snapshot["empty_file_count"],
        "target_logical_bytes": inputs.snapshot["target_logical_bytes"],
        "target_reclaimable_local_bytes": inputs.snapshot[
            "target_reclaimable_local_bytes"
        ],
        "truncated_paths": inputs.snapshot["truncated_paths"],
        "truncation_reasons": inputs.snapshot["truncation_reasons"],
        "totals_are_lower_bounds": inputs.snapshot["totals_are_lower_bounds"],
        "stdlib_shadowing": inputs.snapshot.get("stdlib_shadowing", []),
        "children_rollup": inputs.snapshot["children_rollup"],
        "errors": inputs.snapshot["errors"],
        "policy_sources": inputs.policy["policy_sources"],
        "policy_warnings": inputs.policy.get("policy_warnings", []),
        "elevation": inputs.policy["elevation"],
        "os_autoclean": inputs.advisory,
        "note": inputs.note,
    }
    if inputs.snapshot.get("catalog_unreadable"):
        payload["catalog_unreadable"] = True
    if inputs.snapshot.get("inventory_mode") == "sizes-only":
        payload["inventory_mode"] = "sizes-only"
        payload["rollup_precision"] = inputs.snapshot.get("rollup_precision")
    return payload


def scan_complete_payload(
    target: Path,
    output_path: Path,
    snapshot: dict[str, Any],
    policy: dict[str, Any],
    *rest: Any,
    **kwargs: Any,
) -> dict[str, Any]:
    """The ``scan-complete`` stdout payload both scan lanes emit."""
    advisory = rest[0] if len(rest) > 0 else kwargs.pop("advisory")
    note = rest[1] if len(rest) > 1 else kwargs.pop("note")
    extra = rest[2] if len(rest) > 2 else kwargs.pop("extra", None)
    if len(rest) > 3 or kwargs:
        raise TypeError("scan_complete_payload() received unexpected arguments")
    return build_scan_complete_payload(
        ScanPayloadInputs(
            target=target,
            output_path=output_path,
            snapshot=snapshot,
            policy=policy,
            advisory=advisory,
            note=note,
            extra=extra,
        )
    )


def scan_stdout_payload(payload: dict[str, Any], quiet: bool) -> dict[str, Any]:
    """Shape a ``scan-complete`` payload for stdout at the requested verbosity."""
    if not quiet:
        return payload
    trimmed = {key: value for key, value in payload.items() if key != "children_rollup"}
    if isinstance(trimmed.get("truncated_paths"), list):
        trimmed["truncated_paths"] = len(trimmed["truncated_paths"])
    if isinstance(trimmed.get("truncation_reasons"), dict):
        tally = Counter(trimmed["truncation_reasons"].values())
        trimmed["truncation_reasons"] = dict(sorted(tally.items()))
    trimmed["note"] = (
        QUIET_ROOT_CHILDREN_SCAN_NOTE
        if payload.get("root_children_mode")
        else QUIET_SCAN_NOTE
    )
    return trimmed


def allocated_size_from_stat(info: os.stat_result) -> int | None:
    blocks = getattr(info, "st_blocks", None)
    if blocks is None:
        return None
    return int(blocks) * ST_BLOCKS_BYTES


def metadata(
    path: Path,
    kind: str,
    logical_size: int | None = 0,
    *,
    walked: bool = True,
    info: os.stat_result | None = None,
) -> dict[str, Any]:
    """Per-entry facts for the snapshot, including what qualifies its byte count."""
    if info is None:
        info = path.lstat()
    attributes = int(getattr(info, "st_file_attributes", 0))
    nlink = int(info.st_nlink)
    allocated = allocated_size_from_stat(info)
    if kind == "directory":
        recorded_logical: int | None = logical_size if walked else None
    else:
        recorded_logical = info.st_size
    qualifiers: list[str] = []
    if not walked:
        qualifiers.append("not-walked")
    if engine.is_cloud_placeholder_stat(info):
        qualifiers.append("cloud-placeholder")
    if kind == "file" and engine.is_virtual_disk_name(path.name):
        qualifiers.append("virtual-disk")
    if kind == "file" and nlink > 1:
        qualifiers.append("hardlinked")
    is_sparse_file = kind == "file" and (
        bool(attributes & FILE_ATTRIBUTE_SPARSE_FILE)
        or (allocated is not None and allocated < info.st_size)
    )
    if is_sparse_file:
        qualifiers.append("sparse")
    return {
        "kind": kind,
        "stat_size": info.st_size,
        "logical_size": recorded_logical,
        "allocated_size": allocated,
        "nlink": nlink,
        "mtime_ns": info.st_mtime_ns,
        "atime_ns": info.st_atime_ns,
        "ctime_ns": info.st_ctime_ns,
        "device": info.st_dev,
        "inode": info.st_ino,
        "mode": stat.S_IFMT(info.st_mode),
        "file_attributes": attributes,
        "size_qualifiers": sorted(qualifiers),
    }


def entry_logical_file_bytes(entry: dict[str, Any]) -> int:
    if entry.get("kind") == "directory":
        return 0
    size = entry.get("logical_size")
    return int(size) if isinstance(size, int) else 0


def entry_reclaimable_local_bytes(entry: dict[str, Any]) -> int | None:
    """Bytes deleting this one name is expected to return locally, if known."""
    if entry.get("kind") != "file" or entry.get("size_qualifiers"):
        return None
    size = entry.get("logical_size")
    return size if isinstance(size, int) else None


def reclaimable_local_bytes(entries: list[dict[str, Any]]) -> int:
    return sum(
        value
        for entry in entries
        if (value := entry_reclaimable_local_bytes(entry)) is not None
    )


def entry_is_empty_directory(
    entry: dict[str, Any],
    inventory: dict[str, dict[str, Any]]
    | list[dict[str, Any]]
    | set[str]
    | None = None,
    *,
    parents_with_children: set[str] | None = None,
    unknown_paths: set[str] | None = None,
) -> bool:
    if entry.get("kind") != "directory":
        return False
    qualifiers = entry.get("size_qualifiers") or []
    if "not-walked" in qualifiers:
        return False
    if entry.get("logical_size") != 0:
        return False
    relative = entry.get("path")
    if not isinstance(relative, str) or not relative:
        return False
    if unknown_paths and relative in unknown_paths:
        return False
    if parents_with_children is not None:
        return relative not in parents_with_children
    if inventory is None:
        paths: Iterable[str] = ()
    elif isinstance(inventory, (dict, set)):
        paths = inventory
    else:
        paths = (
            item["path"]
            for item in inventory
            if isinstance(item, dict) and isinstance(item.get("path"), str)
        )
    prefix = relative + "/"
    return not any(path.startswith(prefix) for path in paths)


def child_rollup_name(relative: str) -> str:
    return relative.split("/", 1)[0]


def child_rollup_bytes(entry: dict[str, Any]) -> int:
    if entry.get("kind") == "directory":
        size = entry.get("logical_size")
        return int(size) if isinstance(size, int) else 0
    if entry.get("kind") == "file":
        return entry_logical_file_bytes(entry)
    return 0


def empty_child_rollup_bucket() -> dict[str, Any]:
    return {
        "self": None,
        "descendants": 0,
        "newest": None,
        "qualifiers": set(),
        "reclaimable": 0,
    }


def children_rollup(
    entries: list[dict[str, Any]],
    *,
    unknown_paths: Iterable[str] = (),
    unwalked_reasons: dict[str, str] | None = None,
) -> list[dict[str, Any]]:
    """One row per immediate child of the target: bytes, count, newest mtime, coverage."""
    totals: dict[str, dict[str, Any]] = {}
    for entry in entries:
        accumulate_child_rollup(totals, entry)
    return child_rollup_rows(totals, unknown_paths, unwalked_reasons)


def accumulate_child_rollup(
    totals: dict[str, dict[str, Any]], entry: dict[str, Any]
) -> None:
    relative = entry.get("path")
    if not isinstance(relative, str) or not relative or relative == ".":
        return
    name = child_rollup_name(relative)
    bucket = totals.setdefault(name, empty_child_rollup_bucket())
    if relative == name:
        bucket["self"] = {
            "kind": entry.get("kind"),
            "logical_size": entry.get("logical_size"),
        }
    else:
        bucket["descendants"] += 1
    mtime = entry.get("mtime_ns")
    if isinstance(mtime, int):
        newest = bucket["newest"]
        bucket["newest"] = mtime if newest is None else max(newest, mtime)
    bucket["qualifiers"].update(entry.get("size_qualifiers") or ())
    local = entry_reclaimable_local_bytes(entry)
    if local is not None:
        bucket["reclaimable"] += local


def child_rollup_rows(
    totals: dict[str, dict[str, Any]],
    unknown_paths: Iterable[str] = (),
    unwalked_reasons: dict[str, str] | None = None,
) -> list[dict[str, Any]]:
    """The per-child rows ``children_rollup`` documents, from accumulated totals."""
    reasons = unwalked_reasons or {}
    gaps: dict[str, set[str]] = {}
    for path in unknown_paths:
        if not isinstance(path, str) or not path or path == ".":
            continue
        name = child_rollup_name(path)
        gaps.setdefault(name, set()).add(
            reasons.get(path, "not-walked") if path == name else "descendant-not-walked"
        )
    rows: list[dict[str, Any]] = []
    for name in sorted(set(totals) | set(gaps)):
        bucket = totals.get(name) or empty_child_rollup_bucket()
        child = bucket["self"]
        causes = set(gaps.get(name, ()))
        if child is None:
            causes.add("scan-error")
        walked = not causes
        rows.append(
            {
                "name": name,
                "kind": child.get("kind") if child is not None else None,
                "walked": walked,
                "logical_bytes": child_rollup_bytes(child)
                if walked and child is not None
                else None,
                "reclaimable_local_bytes": bucket["reclaimable"] if walked else None,
                "size_qualifiers": sorted(bucket["qualifiers"]) if walked else None,
                "entry_count": bucket["descendants"] if walked else None,
                "newest_mtime_ns": bucket["newest"] if walked else None,
                "unwalked_reasons": sorted(causes),
            }
        )
    return rows


def inventory_parent_paths(paths: Iterable[str]) -> set[str]:
    parents: set[str] = set()
    for path in paths:
        if not isinstance(path, str):
            continue
        parent = path.rpartition("/")[0]
        while parent and parent not in parents:
            parents.add(parent)
            parent = parent.rpartition("/")[0]
    return parents


def empty_directory_paths(
    entries: list[dict[str, Any]],
    *,
    error_paths: Iterable[str] | None = None,
) -> list[str]:
    by_path = {
        entry["path"]: entry
        for entry in entries
        if isinstance(entry, dict) and isinstance(entry.get("path"), str)
    }
    parents_with_children = inventory_parent_paths(by_path)
    unknown = {path for path in (error_paths or ()) if isinstance(path, str) and path}
    return sorted(
        entry["path"]
        for entry in by_path.values()
        if entry_is_empty_directory(
            entry,
            parents_with_children=parents_with_children,
            unknown_paths=unknown,
        )
    )


def empty_directory_count(
    entries: list[dict[str, Any]],
    *,
    error_paths: Iterable[str] | None = None,
) -> int:
    return len(empty_directory_paths(entries, error_paths=error_paths))


def empty_file_count(entries: list[dict[str, Any]]) -> int:
    return sum(
        1
        for entry in entries
        if isinstance(entry, dict)
        and entry.get("kind") == "file"
        and entry.get("logical_size") == 0
    )


def entry_map(snapshot: dict[str, Any]) -> dict[str, dict[str, Any]]:
    entries = snapshot.get("entries")
    if not isinstance(entries, list):
        raise HygieneError("snapshot entries must be an array")
    result: dict[str, dict[str, Any]] = {}
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("path"), str):
            raise HygieneError("every snapshot entry must be an object with a path")
        if windows_escaping_path(entry["path"]):
            raise HygieneError(
                f"snapshot entry path can leave the target: {entry['path']}"
            )
        if entry["path"] in result:
            raise HygieneError(f"duplicate snapshot entry: {entry['path']}")
        result[entry["path"]] = entry
    return result


def subtree_names(relative: str, names: Iterable[str]) -> set[str]:
    return {
        name for name in names if name == relative or name.startswith(relative + "/")
    }


def overlaps_accepted_path(
    candidate: PurePosixPath, accepted: list[PurePosixPath]
) -> bool:
    return any(
        candidate == prior or candidate in prior.parents or prior in candidate.parents
        for prior in accepted
    )


def overlaps_truncated(relative: str, truncated_paths: set[str]) -> bool:
    return any(
        name == relative
        or name.startswith(relative + "/")
        or relative.startswith(name + "/")
        for name in truncated_paths
    )
