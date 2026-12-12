"""Structural validation for deletion plans and manual-handoff approved path lists."""

from __future__ import annotations

from pathlib import Path, PurePosixPath
from typing import Any

import engine_grammar

from hygiene_lib.constants import (
    INLINE_PLAN_NOTE,
    SCHEMA_VERSION,
    TIERS,
    HygieneError,
)
from hygiene_lib.rollup import overlaps_accepted_path
from hygiene_lib.state_io import model_output_path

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


def _validate_candidate_fields(
    candidate: dict[str, Any],
    tier: str,
    entries: dict[str, dict[str, Any]],
    seen: list[PurePosixPath],
) -> None:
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


def _validate_candidate_evidence(candidate: dict[str, Any], relative: str) -> None:
    for field, needs in _CANDIDATE_TEXT_FIELDS:
        value = candidate[field]
        if not isinstance(value, str) or not value.strip():
            raise HygieneError(f"candidate needs {needs}: {relative}")
    evidence_valid = (
        isinstance(candidate["evidence"], list)
        and bool(candidate["evidence"])
        and all(
            isinstance(value, str) and value.strip() for value in candidate["evidence"]
        )
    )
    if not evidence_valid:
        raise HygieneError(f"candidate needs at least one evidence item: {relative}")
    owner = candidate["owner"]
    if not isinstance(owner, str) or not owner:
        raise HygieneError(f"candidate owner must be named or unmanaged: {relative}")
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
        _validate_candidate_fields(candidate, tier, entries, seen)
        _validate_candidate_evidence(candidate, candidate["path"])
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
