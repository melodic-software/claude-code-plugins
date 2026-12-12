"""Policy loading, rule evaluation, in-flight references, and hint matching."""

from __future__ import annotations

import time
from collections.abc import Iterable
from pathlib import Path
from typing import Any

import policy_cascade

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    NANOSECONDS_PER_DAY,
    HygieneError,
)
from hygiene_lib.platform_fs import normcase_str
from hygiene_lib.protection import glob_matches
from hygiene_lib.state_io import load_json

convention_home = policy_cascade.convention_home
user_policy_path = policy_cascade.user_policy_path
_same_file = policy_cascade.same_file
standing_policy_paths = policy_cascade.standing_policy_paths
repository_policy_paths = policy_cascade.repository_policy_paths


def baseline_policy() -> dict[str, Any]:
    try:
        return policy_cascade.baseline_policy(engine.BASELINE_POLICY)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def baseline_protected_names() -> set[str]:
    """Bundled protected names only, served from the cached immutable baseline."""
    try:
        return set(policy_cascade.baseline_protected_names(engine.BASELINE_POLICY))
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def snapshot_protected_exact_names(snapshot: dict[str, Any]) -> frozenset[str]:
    """Union of cached baseline exact names and snapshot policy exact names."""
    try:
        return policy_cascade.snapshot_protected_exact_names(
            snapshot, baseline_path=engine.BASELINE_POLICY
        )
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def baseline_protected_name_globs() -> tuple[str, ...]:
    try:
        return policy_cascade.baseline_protected_name_globs(engine.BASELINE_POLICY)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def baseline_disk_image_name_globs() -> tuple[str, ...]:
    try:
        return policy_cascade.baseline_disk_image_name_globs(engine.BASELINE_POLICY)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def is_virtual_disk_name(name: str) -> bool:
    try:
        return policy_cascade.is_virtual_disk_name(
            name, baseline_path=engine.BASELINE_POLICY
        )
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def load_policy(
    overlay_path: Path | None,
    project_dir: Path | None = None,
    user_policy: str | None = None,
) -> dict[str, Any]:
    try:
        return policy_cascade.load_policy(
            overlay_path,
            project_dir,
            user_policy,
            baseline_path=engine.BASELINE_POLICY,
            standing_paths_fn=engine.standing_policy_paths,
        )
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def load_overlay(path: Path) -> dict[str, Any]:
    try:
        return policy_cascade.load_overlay(path)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def apply_policy_overlay(
    result: dict[str, Any], overlay_path: Path, project_scope: bool = False
) -> None:
    try:
        policy_cascade.apply_policy_overlay(
            result, overlay_path, project_scope=project_scope
        )
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def validate_rules(
    rules: Any, hints: list[dict[str, Any]], overlay_path: Path
) -> list[dict[str, Any]]:
    try:
        return policy_cascade.validate_rules(rules, hints, overlay_path)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def entry_age_ns(entry: dict[str, Any], key: str) -> int:
    return entry.get(key, entry["mtime_ns"])


def rule_age_facts(
    entries: list[dict[str, Any]],
    unknown_paths: Iterable[str],
    basis: str = "mtime",
) -> tuple[dict[str, int], set[str]]:
    newest: dict[str, int] = {}
    incomplete: set[str] = set()
    key = f"{basis}_ns"
    unknown = set(unknown_paths) | {
        entry["path"]
        for entry in entries
        if "not-walked" in (entry.get("size_qualifiers") or [])
    }
    for entry in entries:
        parent = entry["path"]
        while "/" in parent:
            parent = parent.rsplit("/", 1)[0]
            newest[parent] = max(newest.get(parent, 0), entry_age_ns(entry, key))
    for path in unknown:
        incomplete.add(path)
        while "/" in path:
            path = path.rsplit("/", 1)[0]
            incomplete.add(path)
    return newest, incomplete


def rule_in_flight_reason(
    entry: dict[str, Any],
    rule: dict[str, Any],
    facts: tuple[dict[str, int], set[str]],
    now_ns: int,
) -> str | None:
    newest, incomplete = facts
    path = entry["path"]
    days = rule["min_age_days"]
    basis = rule.get("min_age_basis", "mtime")
    verb = {"mtime": "modified", "atime": "accessed", "ctime": "changed"}[basis]
    reason = f"in-flight: {verb} within {days} days"
    if path in incomplete:
        return f"{reason} (coverage incomplete, age unknown)"
    modified = max(entry_age_ns(entry, f"{basis}_ns"), newest.get(path, 0))
    if modified > now_ns - days * NANOSECONDS_PER_DAY:
        return reason
    return None


def apply_rules(
    entries: list[dict[str, Any]],
    rules: list[dict[str, Any]],
    unknown_paths: Iterable[str] = (),
    now_ns: int | None = None,
) -> None:
    """Annotate entries a rule matches with ``policy_rule`` and ``preselected``."""
    if now_ns is None:
        now_ns = time.time_ns()
    unknown_list = list(unknown_paths)
    facts = {
        basis: rule_age_facts(entries, unknown_list, basis)
        for basis in {
            rule.get("min_age_basis", "mtime")
            for rule in rules
            if "min_age_days" in rule
        }
    }
    for entry in entries:
        hint_ids = [hint["id"] for hint in entry.get("hints", [])]
        match = None
        for rule in reversed(rules):
            hit = next((i for i in hint_ids if i in rule["hint_ids"]), None)
            if hit is not None:
                match = (rule, hit)
                break
        if match is None:
            continue
        rule, hint_id = match
        entry["policy_rule"] = {
            "source": rule["source"],
            "index": rule["index"],
            "hint_id": hint_id,
        }
        if "class" in rule:
            entry["policy_rule"]["class"] = rule["class"]
            entry["policy_rule"]["hint_source"] = rule.get("hint_sources", {}).get(
                hint_id, rule["source"]
            )
        entry["preselected"] = rule["preselect"] and not entry["protected_reasons"]
        if entry["preselected"] and "min_age_days" in rule:
            reason = rule_in_flight_reason(
                entry, rule, facts[rule.get("min_age_basis", "mtime")], now_ns
            )
            if reason:
                entry["preselected"] = False
                entry["in_flight_reason"] = reason


def load_in_flight_refs(path: Path) -> list[dict[str, str]]:
    """Read and validate the ``--in-flight-refs`` file."""
    data = load_json(path)
    if set(data) != {"references"} or not isinstance(data["references"], list):
        raise HygieneError(
            f"in-flight refs file must be an object with only a references array: {path}"
        )
    refs: list[dict[str, str]] = []
    for ref in data["references"]:
        if not isinstance(ref, dict) or set(ref) != {"path", "reason"}:
            raise HygieneError(
                f"each in-flight reference must contain exactly path and reason: {path}"
            )
        for field in ("path", "reason"):
            if not isinstance(ref[field], str) or not ref[field].strip():
                raise HygieneError(
                    f"in-flight reference {field} must be a non-empty string: {path}"
                )
        if not Path(ref["path"]).is_absolute():
            raise HygieneError(
                f"in-flight reference path must be absolute: {ref['path']}"
            )
        refs.append({"path": ref["path"], "reason": ref["reason"].strip()})
    return refs


def _ref_key(path: str) -> str:
    return normcase_str(path).replace("\\", "/").strip("/")


def apply_in_flight_refs(
    entries: list[dict[str, Any]], target: Path, refs: list[dict[str, str]]
) -> None:
    """Mark entries at, under, or holding a referenced path as in-flight."""
    root = _ref_key(str(target))
    below = root + "/" if root else ""
    covered: dict[str, str] = {}
    holders: dict[str, str] = {}
    for ref in refs:
        key = _ref_key(str(Path(ref["path"]).resolve(strict=False)))
        if key == root or below.startswith(key + "/"):
            relative = ""
        elif key.startswith(below):
            relative = key[len(below) :]
        else:
            continue
        covered.setdefault(relative, ref["reason"])
        parent = relative
        while "/" in parent:
            parent = parent.rsplit("/", 1)[0]
            holders.setdefault(parent, ref["reason"])
    if not covered:
        return
    for entry in entries:
        key = _ref_key(entry["path"])
        parts = key.split("/")
        prefixes = ("/".join(parts[:i]) for i in range(1, len(parts) + 1))
        reason = covered.get("") or next(
            (covered[prefix] for prefix in prefixes if prefix in covered), None
        )
        if reason is None and key in holders:
            reason = f"contains a referenced path ({holders[key]})"
        if reason is None:
            continue
        reason = f"in-flight: {reason}"
        entry["in_flight_reason"] = "; ".join(
            filter(None, [entry.get("in_flight_reason"), reason])
        )
        if "preselected" in entry:
            entry["preselected"] = False


def validate_hint(hint: Any) -> None:
    try:
        policy_cascade.validate_hint(hint)
    except policy_cascade.PolicyError as exc:
        raise HygieneError(str(exc)) from exc


def matching_hints(
    relative: str, name: str, policy: dict[str, Any], kind: str | None = None
) -> list[dict[str, str]]:
    for hint in policy["hints"]:
        validate_hint(hint)
    return _matching_validated_hints(relative, name, policy["hints"], kind)


def _matching_validated_hints(
    relative: str, name: str, hints: list[dict[str, Any]], kind: str | None
) -> list[dict[str, str]]:
    matches = []
    current_os = engine.os_key()
    for hint in hints:
        if "all" not in hint["os"] and current_os not in hint["os"]:
            continue
        entry_types = hint.get("entry_types")
        if kind is not None and entry_types is not None and kind not in entry_types:
            continue
        subject = name if hint["kind"] == "name_glob" else relative
        if glob_matches(subject, hint["pattern"]):
            matches.append(
                {
                    "id": hint["id"],
                    "confidence_ceiling": hint["confidence_ceiling"],
                    "reason": hint["reason"],
                }
            )
    return matches
