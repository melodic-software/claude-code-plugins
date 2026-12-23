"""Default floor derivation, gate report adapters, and verifying-runs unchanged probes."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable, Collection, Mapping
from datetime import UTC, datetime
from functools import partial
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_merge_policy as policy
from babysit_postmerge_constants import (
    CANARY_WORKFLOW,
    DISPATCH_DEADLINE,
    FULL_RUN_WORKFLOW,
    VERIFYING_WORKFLOWS,
    IsHuman,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    PostMergeVerdict,
    _split_repo,
    _stamp,
    _time,
)
from babysit_util import is_json_object, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def default_floor(
    repo: str, identity: str, self_logins: Collection[str]
) -> tuple[datetime, dict[str, Any]]:
    pol = _pm().policy
    _, head = pol._default_branch_head(repo)
    config = pol.newest_config_commit(repo, head)
    demotion = pol.read_demotion(
        repo,
        agent_identity=identity,
        self_logins=self_logins,
    )
    floor = pol.merged_since_floor(repo, head, demotion)
    return floor, {
        "mainSha": head,
        "configSha": config,
        "demotion": _demotion_report(demotion),
    }


def _demotion_report(demotion: policy.Demotion) -> dict[str, Any]:
    newest, cleared = (
        t.isoformat() if t else None
        for t in (demotion.newest_created, demotion.cleared_at)
    )
    return {
        "active": demotion.active,
        "reason": demotion.reason,
        "records": list(demotion.records),
        "newestCreated": newest,
        "clearedAt": cleared,
    }


def gate_from_report(report: dict[str, Any]) -> policy.PostMergeGate:
    """The merge gate's view of a verdict's `report()`: a refusal unless ok,
    and the merges it verified. One derivation for a fresh verdict and a
    shared one, so both decide alike."""
    pol = _pm().policy
    ok = report.get("ok") is True
    refusal = None
    if not ok:
        refusal = report.get("reason") or "failure:" + ",".join(
            f"{f.get('signal')}#{f.get('number')}"
            for f in map(json_object, json_array(report.get("failures")))
        )
    verified = frozenset(
        m.get("number")
        for m in map(json_object, json_array(report.get("autoMerges")))
        if ok and m.get("verified") is True
    )
    try:
        floor = pol._time(report["since"]) if report.get("since") else None
    except pol.PolicyReadError:
        floor = None
    return pol.PostMergeGate(
        refusal,
        report,
        lambda merge: getattr(merge, "number", None) in verified,
        floor,
    )


def live_check(
    repo: str, identity: str, self_logins: Collection[str], **options: Any
) -> PostMergeVerdict:
    """`check` with the live human test, pin and settled readers and
    `merge.pin-hold` read for `identity`; `options` are its other arguments."""
    pm = _pm()
    reader = pm.pin_reader(repo, identity)
    return pm.check(
        repo,
        agent_identity=identity,
        is_human=pm._default_is_human(repo, identity, self_logins),
        pinned_sha=reader,
        settled=reader.settled,
        pin_hold=partial(pm.policy.pin_holds, repo),
        **options,
    )


def gate_reader(
    repo: str, self_logins: Collection[str], *, lane_merges_only: bool
) -> Callable[[datetime, str], policy.PostMergeGate]:
    """The merge gate's `post_merge(floor, identity)`: this check from
    `floor`, as `gate_from_report` reads it; the gate's `floor` is the one
    the check used."""

    def post_merge(floor: datetime, identity: str) -> policy.PostMergeGate:
        pm = _pm()
        verdict = live_check(
            repo,
            identity,
            self_logins,
            merged_since=floor,
            lane_merges_only=lane_merges_only,
        )
        return pm.gate_from_report({**verdict.report(), "since": floor.isoformat()})

    return post_merge


def _verifying_runs_unchanged(
    repo: str,
    branch: str,
    *,
    created: datetime,
    since: datetime,
    judged: Mapping[int, datetime] | None = None,
) -> bool:
    """Whether no full or canary run on `branch` created at or after
    `created` completed, or was re-run, at or after `since`, from one listing
    per verifying workflow: every workflow's runs on a busy branch fill more
    than one page in an hour or two. A run started since and still running
    changes nothing yet. A completed run `judged` holds at the `updated_at`
    it reads now (`_judged_runs`) is one the check already read finished, so
    it counts for nothing; a re-run moves its `updated_at`. A repository with
    no canary (`_canary_absent`) has no canary runs to move. A listing that is
    not whole raises `PostMergeReadError`."""
    pm = _pm()

    def moved(run: dict[str, Any]) -> bool:
        if run.get("path") not in VERIFYING_WORKFLOWS:
            return False
        if run.get("status") != "completed":
            return False
        updated = _time(run.get("updated_at"))
        if updated < since:
            return False
        run_id = run.get("id")
        return not (
            judged is not None
            and isinstance(run_id, int)
            and judged.get(run_id) == updated
        )

    owner, name = _split_repo(repo)
    floor = quote(f">={_stamp(created)}", safe="")
    for workflow in (FULL_RUN_WORKFLOW, CANARY_WORKFLOW):
        try:
            payload = json_object(
                pm._read(
                    [
                        "api",
                        f"repos/{owner}/{name}/actions/workflows/{workflow}/runs"
                        f"?branch={quote(branch, safe='')}&created={floor}&per_page=100",
                    ],
                    f"{workflow} runs",
                )
            )
        except PostMergeReadError as exc:
            if workflow != CANARY_WORKFLOW or not pm._canary_absent(owner, name, exc):
                raise
            continue
        runs = json_array(payload.get("workflow_runs"))
        if payload.get("total_count") != len(runs):
            raise PostMergeReadError(f"{workflow} runs: the listing is not whole")
        if any(moved(run) for run in map(json_object, runs)):
            return False
    return True


def _judged_runs(report: Mapping[str, Any]) -> dict[int, datetime] | None:
    """The report's `judgedRuns` by run id, or None when it has none or one
    that does not parse: such a report counts every run completed since as
    moved."""
    record = report.get("judgedRuns")
    if not is_json_object(record):
        return None
    try:
        return {int(n): _time(at) for n, at in record.items()}
    except (ValueError, PostMergeReadError):
        return None


def _pending_merges(report: Mapping[str, Any]) -> list[dict[str, Any]]:
    return [
        m
        for m in map(json_object, json_array(report.get("autoMerges")))
        if m.get("verified") is not True
    ]


def pending_runs_unchanged(
    repo: str,
    shared: policy.SharedPostMerge,
    branch: str,
    *,
    now: datetime | None = None,
) -> bool:
    """Whether `check` would judge `shared`'s merges as it did: no full or
    canary run on `branch` created since the earliest of them, verified or
    not (`_judge` reads a verified merge's runs from its `mergedAt`, and a
    re-run keeps its creation time), completed or was re-run since
    `computed_at` (less `policy.SINCE_CLOCK_MARGIN`), other than one the
    check read finished (`judgedRuns`; `_verifying_runs_unchanged`), no
    unverified merge has passed
    `DISPATCH_DEADLINE`, after which a missing dispatch or pin is a
    failure, and no quarantine that excused a failing suite has expired
    (`excusesExpireAt`; an answer without the field is False). Those are
    `_judge`'s time-based excuses. The listing reaches back to the earliest
    canary still running in a verified merge's window too
    (`outstandingSince`; an answer without the field is False), which can
    still turn red and fail it. A listing that cannot be read or is not
    whole, or an entry without a merge time, is False."""
    pm = _pm()
    report = shared.gate.report
    pending = _pending_merges(report)
    if not pending or not {"excusesExpireAt", "outstandingSince"} <= report.keys():
        return False
    now = now or pm.datetime.now(UTC)
    try:
        earliest = min(_time(m.get("mergedAt")) for m in pending)
        excuse = report["excusesExpireAt"]
        if now > earliest + DISPATCH_DEADLINE or (
            excuse is not None and now >= _time(excuse)
        ):
            return False
        created = min(
            _time(m.get("mergedAt"))
            for m in map(json_object, json_array(report.get("autoMerges")))
        )
        outstanding = report["outstandingSince"]
        return pm._verifying_runs_unchanged(
            repo,
            branch,
            created=created
            if outstanding is None
            else min(created, _time(outstanding)),
            since=shared.computed_at - pm.policy.SINCE_CLOCK_MARGIN,
            judged=_judged_runs(report),
        )
    except PostMergeReadError:
        return False


def _default_is_human(
    repo: str, identity: str, self_logins: Collection[str]
) -> IsHuman:
    """The merge policy's human test. A null actor, the identity, a self login,
    an automation login, or a login with no write permission is non-human. A
    permission read that fails raises `PostMergeReadError`, so the verdict is
    unreadable rather than a human enqueue misjudged as an auto-merge. A
    permission another process of the run read within `run_cache.MAX_AGE`
    (`policy.permission_reader`'s section) is reused, and each one read here
    is saved for them; a 404 or a failure never is."""
    pm = _pm()
    cache: dict[str, str | None] = {}

    def permission(login: str) -> str | None:
        if login not in cache:
            owner, name = _split_repo(repo)
            key = f"{owner}/{name}|{login.casefold()}"
            shared = pm.run_cache.get_dated("permission", key, pm.run_cache.MAX_AGE)
            if shared is not None and isinstance(shared[0], str):
                pm.run_cache.note(shared[1])
                cache[login] = shared[0]
                return cache[login]
            at = pm.run_cache.now()
            endpoint = (
                f"repos/{owner}/{name}/collaborators/{quote(login, safe='')}/permission"
            )
            label = f"permission of {login}"
            try:
                proc = pm.gh_capture(["api", endpoint])
            except (RuntimeError, ValueError, OSError) as exc:
                raise PostMergeReadError(f"{label}: {exc}") from exc
            if proc.returncode != 0:
                if pm.gh_http_status(proc.stderr or "") != 404:
                    raise PostMergeReadError(
                        f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
                    )
                cache[login] = None
            else:
                try:
                    value = json_object(json.loads(proc.stdout)).get("permission")
                except ValueError as exc:
                    raise PostMergeReadError(f"{label}: {exc}") from exc
                if not isinstance(value, str):
                    raise PostMergeReadError(f"{label}: no permission in the response")
                cache[login] = value
                pm.run_cache.put("permission", key, value, at)
        return cache[login]

    return lambda actor: pm.policy.is_human(
        actor,
        repo=repo,
        agent_identity=identity,
        self_logins=self_logins,
        permission=permission,
    )


__all__ = [
    "_default_is_human",
    "_demotion_report",
    "_judged_runs",
    "_pending_merges",
    "_verifying_runs_unchanged",
    "default_floor",
    "gate_from_report",
    "gate_reader",
    "live_check",
    "pending_runs_unchanged",
]
