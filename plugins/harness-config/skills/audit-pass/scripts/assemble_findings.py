import json
import os
import sys
from pathlib import Path
from typing import Any, cast

partial = Path(os.environ["AP_PARTIAL"])
epoch = int(os.environ["AP_EPOCH"])
meta_path = os.environ.get("AP_META") or ""
out_dir = Path(os.environ["AP_OUT"])

OWNERSHIP = "audit-pass/report/v1"
SCHEMA_VERSION = "audit-pass/findings/1"

meta: dict[str, Any] = {}
if meta_path:
    with Path(meta_path).open(encoding="utf-8") as fh:
        meta = json.load(fh)

rows: list[dict[str, Any]] = []
with partial.open(encoding="utf-8") as fh:
    for lineno, line in enumerate(fh, 1):
        line = line.strip()
        if not line:
            continue
        try:
            rows.append(json.loads(line))
        except Exception as exc:
            sys.stderr.write(
                f"assemble.sh: {partial} line {lineno} is not well-formed JSON: {exc}\n"
            )
            sys.exit(2)


def attempt_key(row: dict[str, Any]) -> tuple[Any, Any]:
    att: Any = row.get("attempt") or {}
    if isinstance(att, dict):
        by_name = cast("dict[str, Any]", att)
        return (by_name.get("lane"), by_name.get("ordinal"))
    if isinstance(att, list):
        by_place = cast("list[Any]", att)
        if len(by_place) == 2:
            return (by_place[0], by_place[1])
    return (row.get("lane"), None)


terminated: dict[Any, tuple[int, dict[str, Any]]] = {}
for row in rows:
    if row.get("record") != "terminator":
        continue
    lane, ordinal = attempt_key(row)
    if lane is None:
        continue
    ordinal = ordinal if isinstance(ordinal, int) else 0
    prev = terminated.get(lane)
    if prev is None or ordinal > prev[0]:
        terminated[lane] = (ordinal, row)

superseded = [r for r in rows if r.get("record") == "supersession"]

sections: dict[str, list[Any]] = {
    "inventory": [],
    "mechanical": [],
    "behavioral": [],
    "suppressed": [],
    "notes": [],
    "delegated": [],
    "skipped": [],
    "verification": [],
}

TIER_SECTION = {
    "derived": "mechanical",
    "judged": "behavioral",
    "delegated": "delegated",
    "note": "notes",
}

lanes: list[dict[str, Any]] = []
for lane, (ordinal, term) in sorted(terminated.items()):
    state = term.get("state", "complete")
    verification = term.get("verification", "skipped")
    lanes.append(
        {
            "lane": lane,
            "attempt": ordinal,
            "state": state,
            "complete": state not in ("open", "skipped"),
            "verification": verification,
        }
    )
    sections["verification"].append({"lane": lane, "mode": verification})
    for key in ("skipped", "suppressed", "inventory"):
        sections[key].extend(term.get(key) or [])

for row in rows:
    kind = row.get("record")
    if kind not in ("finding", "note"):
        continue
    lane, ordinal = attempt_key(row)
    winner = terminated.get(lane)
    if winner is None:
        continue
    if (ordinal if isinstance(ordinal, int) else 0) != winner[0]:
        continue
    tier = "note" if kind == "note" else row.get("tier", "judged")
    sections[TIER_SECTION.get(tier, "behavioral")].append(row)


def _as_dict(value: object) -> dict[str, Any] | None:
    if isinstance(value, dict):
        return cast("dict[str, Any]", value)
    return None


def _row_lane(row: dict[str, Any]) -> str:
    lane, _ = attempt_key(row)
    return str(lane or row.get("lane") or "unknown")


def _row_finding_id(row: dict[str, Any]) -> str:
    return str(row.get("finding_id/v1") or row.get("finding_id") or "")


def _row_sites(row: dict[str, Any]) -> list[tuple[str, str]]:
    ident = _as_dict(row.get("identity"))
    if ident is None:
        return []
    raw_sites = ident.get("sites")
    if not isinstance(raw_sites, list):
        return []
    out: list[tuple[str, str]] = []
    for item in cast("list[object]", raw_sites):
        site = _as_dict(item)
        if site is None:
            continue
        surface = str(site.get("surface") or "")
        anchor = str(site.get("anchor/v1") or site.get("anchor") or "")
        if surface:
            out.append((surface, anchor))
    return out


def _find_overlaps_and_groups(
    all_findings: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, set[str]]]:
    by_site: dict[tuple[str, str], list[tuple[str, str]]] = {}
    by_group: dict[str, list[tuple[str, str]]] = {}
    readable_lanes_by_surface: dict[str, set[str]] = {}
    for row in all_findings:
        lane = _row_lane(row)
        fid = _row_finding_id(row)
        for surface, anchor in _row_sites(row):
            by_site.setdefault((surface, anchor), []).append((lane, fid))
            readable_lanes_by_surface.setdefault(surface, set()).add(lane)
        group = row.get("group")
        if isinstance(group, str) and group.strip():
            by_group.setdefault(group.strip(), []).append((lane, fid))

    overlaps = [
        {
            "surface": surface,
            "anchor": anchor,
            "lanes": distinct_lanes,
            "finding_ids": sorted({fid for _, fid in entries if fid}),
        }
        for (surface, anchor), entries in sorted(by_site.items())
        if len(distinct_lanes := sorted({lane for lane, _ in entries})) > 1
    ]
    split_groups = [
        {
            "group": grp,
            "lanes": distinct_lanes,
            "finding_ids": sorted({fid for _, fid in entries if fid}),
        }
        for grp, entries in sorted(by_group.items())
        if len(distinct_lanes := sorted({lane for lane, _ in entries})) > 1
    ]
    return overlaps, split_groups, readable_lanes_by_surface


_NON_APPLIED_SUPPRESSION_MARKERS = (
    "not applied",
    "personal-only",
    "malformed",
    "stale",
    "old closed",
    "refused",
)


def _is_enacted_suppression(item: Any) -> bool:
    srow = _as_dict(item)
    if srow is None:
        return isinstance(item, str) and bool(item.strip())
    if srow.get("applied") is False:
        return False
    for field in ("disposition", "status", "state"):
        raw = srow.get(field)
        if isinstance(raw, str):
            lowered = raw.lower()
            if any(marker in lowered for marker in _NON_APPLIED_SUPPRESSION_MARKERS):
                return False
    return True


def _find_suppression_contradictions(
    all_findings: list[dict[str, Any]],
    suppressed_rows: list[Any],
) -> list[dict[str, Any]]:
    suppressed_ids: set[str] = set()
    for item in suppressed_rows:
        if not _is_enacted_suppression(item):
            continue
        srow = _as_dict(item)
        if srow is not None:
            sid = str(srow.get("finding_id/v1") or srow.get("finding_id") or "")
            if sid:
                suppressed_ids.add(sid)
        elif isinstance(item, str) and item.strip():
            suppressed_ids.add(item.strip())
    return [
        {"finding_id": fid, "lane": _row_lane(row)}
        for row in all_findings
        if (fid := _row_finding_id(row)) and fid in suppressed_ids
    ]


def _surface_name(item: object) -> str:
    row = _as_dict(item)
    if row is not None:
        item = row.get("surface") or row.get("path")
    return item if isinstance(item, str) and item.strip() else ""


def _read_surfaces(term: dict[str, Any]) -> set[str] | None:
    surfaces: set[str] = set()
    supplied = False
    for key in ("read", "scanned", "checked"):
        entries = term.get(key)
        if isinstance(entries, list):
            supplied = True
            surfaces.update(
                _surface_name(entry) for entry in cast("list[object]", entries)
            )
    return surfaces if supplied and "" not in surfaces else None


_SCOPE_EXCLUSION_MARKERS = (
    "class 2 exclusion",
    "exclusion",
    "excluded",
    "out of scope",
    "not applicable",
    "n/a",
    "ignored",
    "symlink",
    "binary",
    "cluster copy",
    "duplicate copy",
    "generated",
    "vendored",
    "vendor",
    "skipped lane",
    "partial scope",
)

_UNREADABLE_MARKERS = (
    "unreadable",
    "cannot read",
    "can't read",
    "could not read",
    "failed to read",
    "read error",
    "read failed",
    "inaccessible",
    "permission denied",
    "eacces",
    "eperm",
    "access denied",
    "blocked",
    "not found",
    "enoent",
    "missing",
    "io error",
    "i/o error",
    "decode error",
    "encoding error",
)


def _is_unreadable_skip(reason: str) -> bool:
    lowered = reason.strip().lower()
    if not lowered:
        return True
    if any(marker in lowered for marker in _UNREADABLE_MARKERS):
        return True
    return not any(marker in lowered for marker in _SCOPE_EXCLUSION_MARKERS)


def _check_unreadable(
    readable_lanes_by_surface: dict[str, set[str]],
    winners: dict[Any, tuple[int, dict[str, Any]]],
) -> dict[str, Any]:
    unreadable: list[tuple[str, str, str]] = []
    missing_read_lists: set[str] = set()
    for lane_id, (_, term) in sorted(winners.items()):
        lane = str(lane_id)
        skipped: set[str] = set()
        skipped_items: list[object] = term.get("skipped") or []
        for item in skipped_items:
            surface = _surface_name(item)
            if not surface:
                continue
            skipped.add(surface)
            reason = str((_as_dict(item) or {}).get("reason") or "")
            if _is_unreadable_skip(reason):
                unreadable.append((lane, surface, reason))

        surfaces = _read_surfaces(term)
        if surfaces is not None:
            for surface in surfaces - skipped:
                readable_lanes_by_surface.setdefault(surface, set()).add(lane)
        elif term.get("state") not in ("open", "skipped"):
            missing_read_lists.add(lane)

    mismatches: list[dict[str, Any]] = []
    unchecked: set[str] = set()
    for lane, surface, reason in unreadable:
        other_lanes = sorted(readable_lanes_by_surface.get(surface, set()) - {lane})
        if other_lanes:
            mismatches.append(
                {
                    "surface": surface,
                    "lane": lane,
                    "readable_in": other_lanes,
                    "reason": reason,
                }
            )
        elif missing_read_lists - {lane}:
            unchecked.add(surface)
    return {
        "unreadableMismatches": mismatches,
        "unreadableUnchecked": sorted(unchecked),
        "unreadableCheckStatus": "not-evaluated" if unchecked else "evaluated",
    }


def compute_cross_lane_checks(
    all_findings: list[dict[str, Any]],
    suppressed_rows: list[Any],
    winners: dict[Any, tuple[int, dict[str, Any]]],
) -> dict[str, Any]:
    overlaps, split_groups, readable_lanes = _find_overlaps_and_groups(all_findings)
    return {
        "overlaps": overlaps,
        "suppressionContradictions": _find_suppression_contradictions(
            all_findings, suppressed_rows
        ),
        **_check_unreadable(readable_lanes, winners),
        "splitGroups": split_groups,
    }


cross_lane_checks = compute_cross_lane_checks(
    sections["mechanical"] + sections["behavioral"] + sections["delegated"],
    sections["suppressed"],
    terminated,
)

doc = {
    "ownership": OWNERSHIP,
    "schemaVersion": SCHEMA_VERSION,
    "run": meta.get("run", {}),
    "target": meta.get("target", "unknown"),
    "epoch": epoch,
    "partialScope": bool(meta.get("partialScope", False)),
    "lanes": lanes,
    "superseded": superseded,
    "gate": meta.get("gate", {"verdict": "unknown"}),
    "comparability": meta.get("comparability", {"verdict": "unknown"}),
    "catalogs": meta.get("catalogs", []),
    "crossLaneChecks": cross_lane_checks,
    "sections": sections,
}

findings_path = out_dir / "findings.json"
with findings_path.open("w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2, sort_keys=True)
    fh.write("\n")

print(findings_path)
