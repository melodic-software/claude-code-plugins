"""Shared label, clock, parsing, checkout, and JSON emit primitives for babysit_merge."""

from __future__ import annotations

import importlib
import json
import re
import sys
import time
from collections.abc import Iterable
from datetime import UTC, datetime
from pathlib import Path
from types import ModuleType
from typing import Any, cast

from babysit_classify import normalize_login_set
from babysit_merge_constants import (
    HOLD_LABELS_SECTION,
    HOLD_ROLES_SECTION,
    HOLD_STATES_SECTION,
    HUMAN_GATED_SECTION,
    MERGE_HOLD_LABELS,
    UNARMED_STATUS_CONTEXT,
    ReviewSettleConfig,
)


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def human_gated_label(repo: str) -> str:
    """The tracker's human-gated role label for `repo` (`needs-human` unless
    the tracker binding maps it): the label the verifier escalation adds
    and an autonomous merge holds on. Shared across a run's gate processes.
    A failed read other than a 404 raises `PostMergeReadError` and is never
    shared."""
    bm = _bm()
    cached = bm.run_cache.get(HUMAN_GATED_SECTION, repo, bm.run_cache.MAX_AGE)
    if isinstance(cached, str) and cached:
        return cached
    owner, name = repo.split("/", 1)
    label = bm.postmerge._role_label(owner, name, strict=True)
    bm.run_cache.put(HUMAN_GATED_SECTION, repo, label)
    return label


def hold_role_labels(repo: str) -> tuple[str, ...]:
    """The issue hold role names for `repo`, as the tracker seam holds them:
    the human-gated and owner-decision role labels the tracker binding maps
    (`human_gated_label` and its owner-decision twin), each with its role's
    default name. Shared across a run's gate processes like
    `human_gated_label`; a failed read other than a 404 raises
    `PostMergeReadError` and is never shared."""
    bm = _bm()
    cached = bm.run_cache.get(HOLD_ROLES_SECTION, repo, bm.run_cache.MAX_AGE)
    if isinstance(cached, list):
        entries = cast(list[object], cached)
        names = tuple(x for x in entries if isinstance(x, str) and x)
        if names and len(names) == len(entries):
            return names
    owner, name = repo.split("/", 1)
    labels = bm.postmerge._hold_roles(owner, name, human_gated_label(repo))
    bm.run_cache.put(HOLD_ROLES_SECTION, repo, list(labels))
    return labels


def hold_states(repo: str) -> tuple[str, ...]:
    """The tracker binding's `config.hold_states` for `repo`, or () when it
    lists none (`postmerge._hold_states`). Shared across a run's gate
    processes like `human_gated_label`, an empty list too; a failed read
    other than a 404 raises `PostMergeReadError` and is never shared. Each
    answer notes when it was read (`run_cache.note`)."""
    bm = _bm()
    dated = bm.run_cache.get_dated(HOLD_STATES_SECTION, repo, bm.run_cache.MAX_AGE)
    if dated is not None and isinstance(dated[0], list):
        entries = cast(list[object], dated[0])
        states = tuple(x for x in entries if isinstance(x, str) and x)
        if len(states) == len(entries):
            bm.run_cache.note(dated[1])
            return states
    at = bm.run_cache.now()
    owner, name = repo.split("/", 1)
    states = bm.postmerge._hold_states(owner, name)
    bm.run_cache.put(HOLD_STATES_SECTION, repo, list(states), at)
    bm.run_cache.note(at)
    return states


def hold_labels(repo: str) -> tuple[str, ...]:
    """The merge-hold labels for `repo`: `MERGE_HOLD_LABELS` and the tracker
    binding's `config.merge_hold_labels` (`merge_policy.merge_hold_labels`).
    Shared across a run's gate processes like `human_gated_label`; a failed
    read other than a 404 raises `PostMergeReadError` and is never shared."""
    bm = _bm()
    cached = bm.run_cache.get(HOLD_LABELS_SECTION, repo, bm.run_cache.MAX_AGE)
    if isinstance(cached, list):
        return bm.merge_policy.merge_hold_labels(cached)
    owner, name = repo.split("/", 1)
    labels = bm.postmerge._merge_hold_labels(owner, name)
    bm.run_cache.put(HOLD_LABELS_SECTION, repo, list(labels))
    return labels


def merge_hold_label(
    labels: Iterable[Any],
    *,
    human_gated: str | None,
    holds: Iterable[str] = MERGE_HOLD_LABELS,
) -> str | None:
    """The first of `holds` (`hold_labels`) among `labels`, matched
    case-insensitively. An autonomous merge passes the resolved `human_gated`
    label, which holds it too, as does that role's default name, as the
    tracker seam holds both: autonomous sessions must not resolve what
    carries either. An attended merge, the person that label asks for,
    passes None."""
    names = {str(name).casefold() for name in labels}
    gated: tuple[str, ...] = (
        (human_gated, str(_bm().merge_policy.DEFAULT_HUMAN_GATED_LABEL))
        if human_gated
        else ()
    )
    holds = (*holds, *gated)
    return next((label for label in holds if label.casefold() in names), None)


def is_unarmed_status(check: dict[str, Any]) -> bool:
    return (
        check.get("type") == "StatusContext"
        and check.get("name") == UNARMED_STATUS_CONTEXT
    )


def is_ai_review_check(check_name: str, names: tuple[str, ...]) -> bool:
    full = " / ".join(part.strip() for part in check_name.split("/"))
    segment = full.rsplit(" / ", 1)[-1]
    return any(full == n if " / " in n else segment == n for n in names)


def _now() -> datetime:
    return _bm().datetime.now(UTC)


def _pr_number(ref: Any) -> int | None:
    match = re.fullmatch(r"[^#\s]+#(\d+)", ref) if isinstance(ref, str) else None
    return int(match.group(1)) if match else None


def _poll_sleep(seconds: float) -> None:
    time.sleep(seconds)


def _poll_clock() -> float:
    return time.monotonic()


def parse_github_timestamp(raw: str) -> datetime | None:
    """Parse a GitHub ISO-8601 timestamp, tolerating the `Z` zone suffix."""
    text = raw.strip()
    if not text:
        return None
    try:
        parsed = _bm().datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        return None
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=UTC)


def _checkout() -> Path:
    bm = _bm()
    try:
        proc = bm.run_command(
            ["git", "rev-parse", "--show-toplevel"],
            allowed_executables=("git",),
            check=False,
        )
    except (RuntimeError, ValueError, OSError):
        return Path.cwd()
    top = proc.stdout.strip()
    return Path(top) if proc.returncode == 0 and top else Path.cwd()


def _graphql_write(query: str, node_id: str) -> bool:
    proc = _bm().gh_capture(
        ["api", "graphql", "-f", f"query={query}", "-f", f"id={node_id}"]
    )
    return proc.returncode == 0


def update_error(proc: Any) -> dict[str, Any]:
    """The status and message of a refused `update-branch` call: whether the
    lane token may write a merge that brings in base workflow changes is
    learned from these."""
    message = ""
    try:
        body = json.loads(proc.stdout or "")
        if isinstance(body, dict) and isinstance(body.get("message"), str):
            message = body["message"]
    except ValueError:
        pass
    return {
        "status": _bm().gh_http_status(proc.stderr or ""),
        "message": (message or (proc.stderr or "").strip())[:500],
    }


def _emit(result: dict[str, Any], code: int) -> int:
    """Print the gate's JSON report on stdout and return its exit code."""
    print(json.dumps(result, indent=2))
    return code


def _refuse_merge(result: dict[str, Any], reason: str) -> int:
    """Report the merge as not attempted, held on `reason` (exit 10)."""
    result["ready"] = False
    result["blockers"].append(reason)
    result["merge"] = {"attempted": False, "reason": reason}
    return _emit(result, 10)


def build_settle(logins: Iterable[str], minutes: str) -> ReviewSettleConfig | None:
    """The review-settle hold, or None when it would be inert.

    Inert means no reviewer logins, or a window that is not a finite number
    converting to at least one second.
    """
    reviewer_logins = normalize_login_set(logins)
    try:
        settle_minutes = float(minutes)
    except ValueError:
        settle_minutes = float("nan")
    settle_seconds = (
        round(settle_minutes * 60) if 0 < settle_minutes < float("inf") else 0
    )
    if not reviewer_logins or settle_seconds < 1:
        return None
    return ReviewSettleConfig(
        reviewer_logins=reviewer_logins,
        settle_seconds=settle_seconds,
    )


__all__ = [
    "_checkout",
    "_emit",
    "_graphql_write",
    "_now",
    "_poll_clock",
    "_poll_sleep",
    "_pr_number",
    "_refuse_merge",
    "build_settle",
    "hold_labels",
    "hold_role_labels",
    "hold_states",
    "human_gated_label",
    "is_ai_review_check",
    "is_unarmed_status",
    "merge_hold_label",
    "parse_github_timestamp",
    "update_error",
]
