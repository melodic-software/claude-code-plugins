"""Idle tick refusals, shared post-merge answer I/O, and unreadable recompute reuse."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Mapping
from datetime import UTC, datetime, timedelta
from types import ModuleType
from typing import Any

import babysit_merge_policy as policy
from babysit_postmerge_constants import (
    DISPATCH_DEADLINE,
    FULL_RUN_ALLOWANCE,
    IDLE_HEADROOM,
    QUARANTINE_MARKER,
    UNREADABLE_KEY,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    _login_key,
    _split_repo,
    _stamp,
    _time,
)
from babysit_util import is_json_object, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _quarantine_touched(repo: str, since: datetime) -> bool:
    owner, name = _split_repo(repo)
    issues = json_array(
        _pm()._read(
            [
                "api",
                f"repos/{owner}/{name}/issues?state=all&since={_stamp(since)}&per_page=100",
            ],
            "issues changed since the report",
        )
    )
    return len(issues) >= 100 or any(
        "pull_request" not in issue
        and QUARANTINE_MARKER in str(issue.get("body") or "")
        for issue in map(json_object, issues)
    )


def idle_refusal(
    repo: str,
    shared: policy.SharedPostMerge,
    branch: str,
    *,
    confirm_wait_minutes: int,
    now: datetime | None = None,
) -> str | None:
    """Why a post-merge report an earlier tick kept, which
    `policy.settle_shared` already keeps (the same merges, floor and
    demotion), may not stand for this tick's check, or None. It covers the
    rest of what `check` reads that can move with no new lane merge:

    - the report: passing (exit 0 or 5), with no hold, no full run or
      re-run to start, no red run charged to no merge, no quarantine excuse
      (`quarantines`, `excusesExpireAt`), no `lane-rerun-unreadable` warning,
      and its pins recorded;
    - its age: `IDLE_HEADROOM` short of `SHARED_MAX_AGE`, from the
      `computedAt` of the check that made it, never re-stamped;
    - an unverified merge past `DISPATCH_DEADLINE`;
    - verifying runs: none completed since `computedAt` (less
      `SINCE_CLOCK_MARGIN`), other than one the check read finished at the
      same `updated_at` (`judgedRuns`), among those created since the earliest unverified
      merge, the earliest canary still running in a merge's window
      (`outstandingSince`), or the confirm lookback
      (`red-main.confirm-wait-minutes` plus `2 * FULL_RUN_ALLOWANCE`);
    - quarantine issues: none carrying the marker changed since;
    - pins: each recorded one reads the same again, so an edited, new or
      deleted pin refuses.

    Any read that fails refuses (`unreadable`). The parts in reading order:
    `idle_report_refusal` (no read), `idle_runs_refusal` (two),
    `idle_marks_refusal` (quarantine issues and pins)."""
    pm = _pm()
    return (
        pm.idle_report_refusal(shared, now=now)
        or pm.idle_runs_refusal(
            repo, shared, branch, confirm_wait_minutes=confirm_wait_minutes
        )
        or pm.idle_marks_refusal(repo, shared)
    )


def idle_report_refusal(
    shared: policy.SharedPostMerge, *, now: datetime | None = None
) -> str | None:
    """`idle_refusal`'s parts that read nothing: the report itself, its age
    and an unverified merge past `DISPATCH_DEADLINE`."""
    pm = _pm()
    report = shared.gate.report
    now = now or pm.datetime.now(UTC)
    warnings = json_array(report.get("warnings"))
    unsettled = (
        (
            report.get("ok") is not True or report.get("readable") is not True,
            "not-passing",
        ),
        (report.get("hold") is not None, "hold"),
        (report.get("needsDispatch") is not False, "needs-dispatch"),
        (bool(json_array(report.get("reruns"))), "reruns"),
        (bool(json_array(report.get("unattributed"))), "unattributed"),
        (bool(json_array(report.get("quarantines"))), "quarantines"),
        (report.get("excusesExpireAt", "") is not None, "excused"),
        (
            # Kept to refuse reports persisted before `_lane_reruns` was retired.
            any(str(w).startswith("lane-rerun-unreadable") for w in warnings),
            "lane-reruns-unread",
        ),
        (not is_json_object(report.get("pins")), "pins-unrecorded"),
        ("outstandingSince" not in report, "outstanding-unrecorded"),
        (
            now + IDLE_HEADROOM - shared.computed_at > pm.policy.SHARED_MAX_AGE,
            "stale-soon",
        ),
    )
    refusal = next((text for refused, text in unsettled if refused), None)
    if refusal:
        return refusal
    try:
        pending = pm._pending_merges(report)
        if pending and now > (
            min(_time(m.get("mergedAt")) for m in pending) + DISPATCH_DEADLINE
        ):
            return "dispatch-deadline"
    except (PostMergeReadError, ValueError) as exc:
        return f"unreadable: {exc}"
    return None


def idle_runs_refusal(
    repo: str,
    shared: policy.SharedPostMerge,
    branch: str,
    *,
    confirm_wait_minutes: int,
) -> str | None:
    """`idle_refusal`'s verifying runs, in two one-page listings
    (`_verifying_runs_unchanged`), for a report `idle_report_refusal` passed."""
    pm = _pm()
    report = shared.gate.report
    try:
        created = shared.computed_at - (
            timedelta(minutes=confirm_wait_minutes) + 2 * FULL_RUN_ALLOWANCE
        )
        pending = pm._pending_merges(report)
        if pending:
            created = min(created, *(_time(m.get("mergedAt")) for m in pending))
        if report["outstandingSince"] is not None:
            created = min(created, _time(report["outstandingSince"]))
        since = shared.computed_at - pm.policy.SINCE_CLOCK_MARGIN
        if not pm._verifying_runs_unchanged(
            repo,
            branch,
            created=created,
            since=since,
            judged=pm._judged_runs(report),
        ):
            return "runs-changed"
    except (PostMergeReadError, ValueError, KeyError) as exc:
        return f"unreadable: {exc}"
    return None


def idle_marks_refusal(repo: str, shared: policy.SharedPostMerge) -> str | None:
    """`idle_refusal`'s quarantine issues (one listing) and pins
    (`read_pins`), for a report `idle_report_refusal` passed."""
    pm = _pm()
    report = shared.gate.report
    try:
        if pm._quarantine_touched(
            repo, shared.computed_at - pm.policy.SINCE_CLOCK_MARGIN
        ):
            return "quarantine-changed"
        recorded = report["pins"]
        pins = pm.read_pins(repo, (int(n) for n in recorded), shared.identity)
        if {str(n): sha for n, sha in pins.items()} != recorded:
            return "pins-changed"
    except (PostMergeReadError, ValueError, KeyError, TypeError) as exc:
        return f"unreadable: {exc}"
    return None


def read_shared(path: str) -> policy.SharedPostMerge | None:
    """The run's shared answer from this script's own report at `path`, or
    None when it is missing, malformed, unreadable as a verdict, or has no
    `shared` binding (a `--since` or `--branch` run)."""
    pm = _pm()
    pol = pm.policy
    try:
        payload = pm._read_json_object(path)
        shared = json_object(payload.get("shared"))
        record = json_object(shared.get("demotion"))
        times = [record.get("newestCreated"), record.get("clearedAt")]
        newest, cleared = (None if t is None else pol._time(t) for t in times)
        records = json_array(record.get("records"))
        selves = json_array(shared.get("selfLogins"))
        fields = (
            shared.get("mainSha"),
            shared.get("configSha"),
            shared.get("identity"),
            record.get("reason"),
        )
        if not (
            payload.get("readable") is True
            and all(isinstance(r, int) for r in records)
            and all(isinstance(s, str) for s in selves)
            and isinstance(record.get("active"), bool)
            and isinstance(shared.get("laneMergesOnly"), bool)
            and pol.SHA_RE.fullmatch(str(fields[0]))
            and pol.SHA_RE.fullmatch(str(fields[1]))
            and isinstance(fields[2], str)
            and fields[2]
            and (fields[3] is None or isinstance(fields[3], str))
        ):
            return None
        demotion = pol.Demotion(
            record["active"], fields[3], tuple(records), newest, cleared
        )
        report = _report_fields(payload)
        return pol.SharedPostMerge(
            main_sha=fields[0],
            config_sha=fields[1],
            identity=fields[2],
            self_logins=frozenset(selves),
            lane_merges_only=shared["laneMergesOnly"],
            computed_at=pol._time(shared.get("computedAt")),
            demotion=demotion,
            floor=pol._time(payload.get("since")),
            gate=pm.gate_from_report(report),
            policy_floor=(
                pol._time(shared["policyFloor"]) if shared.get("policyFloor") else None
            ),
        )
    except (OSError, ValueError, pol.PolicyReadError):
        return None


def write_shared(path: str, shared: policy.SharedPostMerge) -> bool:
    """Replace the report at `path` with `shared` in this script's schema, so
    the next candidate's `read_shared` reuses a gate's recompute. A temp file
    in the same directory, then `os.replace`: a reader sees the old file or
    the new one, never part of one. The pr-merge job runs its candidates one
    after another, so there is no concurrent writer. Best effort: a failure is
    logged, the old file stays, and the caller's verdict stands."""
    pm = _pm()
    payload = {
        **shared.gate.report,
        "since": shared.floor.isoformat(),
        "shared": {
            "mainSha": shared.main_sha,
            "configSha": shared.config_sha,
            "demotion": pm._demotion_report(shared.demotion),
            "identity": shared.identity,
            "policyFloor": (
                shared.policy_floor.isoformat() if shared.policy_floor else None
            ),
            "selfLogins": sorted(shared.self_logins),
            "laneMergesOnly": shared.lane_merges_only,
            "computedAt": shared.computed_at.isoformat(),
        },
    }
    return pm._replace_json(path, payload)


def _report_fields(payload: Mapping[str, Any]) -> dict[str, Any]:
    return {
        k: v for k, v in payload.items() if k not in ("since", "shared", UNREADABLE_KEY)
    }


def _unreadable(report: Mapping[str, Any]) -> bool:
    return (
        report.get("ok") is not True
        and report.get("readable") is False
        and str(report.get("reason") or "").startswith("unreadable")
    )


def _unreadable_at(
    path: str,
    head: str,
    floor: datetime,
    identity: str,
    lane_merges_only: bool,
) -> dict[str, Any] | None:
    pm = _pm()
    pol = pm.policy
    try:
        payload = pm._read_json_object(path)
    except (OSError, ValueError):
        return None
    shared = json_object(payload.get("shared"))
    job = {
        "mainSha": shared.get("mainSha"),
        "since": shared.get("policyFloor") or payload.get("since"),
        "identity": shared.get("identity"),
        "laneMergesOnly": shared.get("laneMergesOnly"),
        "computedAt": shared.get("computedAt"),
        "report": _report_fields(payload),
    }
    now = pm.datetime.now(UTC)
    for record in (json_object(payload.get(UNREADABLE_KEY)), job):
        report = json_object(record.get("report"))
        try:
            age = now - pol._time(record.get("computedAt"))
            if (
                record.get("mainSha") == head
                and pol._time(record.get("since")) == floor
                and _login_key(record.get("identity")) == _login_key(identity)
                and record.get("laneMergesOnly") is lane_merges_only
                and timedelta(0) <= age <= pol.SHARED_MAX_AGE
                and _unreadable(report)
            ):
                return report
        except pol.PolicyReadError:
            continue
    return None


def reuse_unreadable(
    path: str,
    post_merge: Callable[[datetime, str], policy.PostMergeGate],
    head: Callable[[], str | None],
    *,
    lane_merges_only: bool,
) -> Callable[[datetime, str], policy.PostMergeGate]:
    """`post_merge` for one gate candidate of a run whose report is at
    `path`. A check this run already made at main's head now (`head()`),
    from the same floor, identity and lane, that came back unreadable is
    refused again with its reason and not run again: the same reads at the
    same head answer the same, and each run costs minutes of the gate's
    budget. A head that cannot be read runs the check. A check that comes
    back unreadable is recorded in the file for the next candidate."""

    def gate(floor: datetime, identity: str) -> policy.PostMergeGate:
        pm = _pm()
        sha = head()
        if not (isinstance(sha, str) and pm.policy.SHA_RE.fullmatch(sha)):
            return post_merge(floor, identity)
        known = pm._unreadable_at(path, sha, floor, identity, lane_merges_only)
        if known is not None:
            return pm.gate_from_report({**known, "unreadableReusedAt": sha})
        computed_at = pm.datetime.now(UTC)
        answer = post_merge(floor, identity)
        if _unreadable(answer.report):
            try:
                payload = pm._read_json_object(path)
            except (OSError, ValueError):
                payload = {}
            payload[UNREADABLE_KEY] = {
                "mainSha": sha,
                "since": floor.isoformat(),
                "identity": identity,
                "laneMergesOnly": lane_merges_only,
                "computedAt": computed_at.isoformat(),
                "report": dict(answer.report),
            }
            pm._replace_json(path, payload)
        return answer

    return gate


__all__ = [
    "_quarantine_touched",
    "_report_fields",
    "_unreadable",
    "_unreadable_at",
    "idle_marks_refusal",
    "idle_refusal",
    "idle_report_refusal",
    "idle_runs_refusal",
    "read_shared",
    "reuse_unreadable",
    "write_shared",
]
