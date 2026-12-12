"""Per-merge judging, lane rerun discovery, and workflow run listing helpers."""

from __future__ import annotations

import importlib
import sys
from dataclasses import KW_ONLY, dataclass, field
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import (
    CANARY_PATH,
    CANARY_WORKFLOW,
    DISPATCH_DEADLINE,
    FLAKE,
    FULL_RUN_WORKFLOW,
    GREEN,
    HOLD_RECOVERY_UNRECORDED,
    HOLD_UNLISTED_RECORD,
    LANE_DISPATCH_ACTOR,
    LANE_DISPATCH_ARTIFACT,
    PENDING,
    RED,
    RERUN,
    SETTLED,
    SIGNAL_CANARY,
    SIGNAL_DISPATCH,
    SIGNAL_READ_BACK,
    SIGNAL_SCHEDULE,
    AutoMerge,
)
from babysit_postmerge_context import _Context
from babysit_postmerge_models import (
    Failure,
    MergeState,
    PostMergeReadError,
    Rerun,
    Run,
    UnlistedRecordHoldError,
    _RunSearchCappedError,
    _Tally,
    _time,
)


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _recovered(ctx: _Context, run: Run) -> bool:
    """Whether a red full run charged to no merge stopped counting: a full run
    `_Context.superseded` accepts passed after it on a newer commit of the
    branch. A pass on the same commit, or a spent compare budget, leaves it
    counting."""
    newer = ctx.superseded(run)
    return newer is not None and newer.head_sha != run.head_sha


@dataclass(frozen=True)
class _JudgeRequest:
    merge: AutoMerge
    ctx: _Context
    _: KW_ONLY
    full_runs: list[tuple[str, Run]]
    canary_runs: list[Run] | None
    pinned: str | None
    now: datetime
    tally: _Tally
    pin_required: bool


@dataclass
class _JudgeWork:
    merged_at: datetime
    deadline: datetime
    commit: str
    fulls: list[tuple[str, Run]]
    canaries: list[Run]
    own: list[Run]
    pending: list[str] = field(default_factory=list)
    failures: list[Failure] = field(default_factory=list)
    verified_at: datetime | None = None
    final: bool = True

    def in_window(self, run: Run) -> bool:
        return self.verified_at is None or run.created_at <= self.verified_at


def _judge_pin(req: _JudgeRequest, work: _JudgeWork) -> None:
    if req.pin_required and req.pinned is None:
        if req.now > work.deadline:
            work.failures.append(
                Failure(
                    SIGNAL_READ_BACK,
                    req.merge,
                    None,
                    "no unedited pin comment by the agent identity",
                )
            )
        else:
            work.pending.append("read-back-unrecorded")
    elif req.pinned is not None and req.pinned != req.merge.head_ref_oid:
        work.failures.append(
            Failure(
                SIGNAL_READ_BACK,
                req.merge,
                None,
                f"headRefOid {req.merge.head_ref_oid} is not the pinned {req.pinned}",
            )
        )


def _judge_full_runs(req: _JudgeRequest, work: _JudgeWork) -> None:
    ctx = req.ctx
    pm = _pm()
    for signal, run in work.fulls:
        if not work.in_window(run):
            continue
        state, detail = ctx.outcome(run, attributable=True)
        if state in (RED, SETTLED) or (state == FLAKE and not ctx.flake_final(run)):
            work.final = False
        if state == RED:
            new = ctx.regressions(signal, run, work.merged_at)
            if new:
                work.failures.append(
                    Failure(
                        signal,
                        req.merge,
                        ctx.sighting(run),
                        f"{detail}; newly failing: {', '.join(sorted(new))}",
                        tuple(sorted(new)),
                    )
                )
            elif not pm._recovered(ctx, run):
                req.tally.unattributed[ctx.sighting(run)] = None
        elif state == RERUN:
            req.tally.reruns[run.id] = Rerun(
                run.id,
                run.url,
                signal,
                lane=signal == SIGNAL_DISPATCH and ctx.lane_dispatched(run),
            )
            work.pending.append(f"attribution-pending:{run.id}")
        elif state == FLAKE:
            req.tally.flakes[run.url] = None
        elif state == PENDING:
            work.pending.append(f"{signal}-run-in-progress:{run.id}")


def _judge_canaries(req: _JudgeRequest, work: _JudgeWork) -> None:
    ctx = req.ctx
    for run in work.canaries:
        if not work.in_window(run):
            continue
        state, detail = ctx.outcome(run, attributable=False)
        if state == RED:
            work.failures.append(
                Failure(SIGNAL_CANARY, req.merge, ctx.sighting(run), detail)
            )
        elif state == PENDING:
            work.final = False
            req.tally.outstanding.append(run.created_at)


def _judge_missing_dispatch(req: _JudgeRequest, work: _JudgeWork) -> None:
    ctx = req.ctx
    if any(r.created_at <= work.deadline for r in work.own) or req.now <= work.deadline:
        return
    listed = {r.id for signal, r in req.full_runs if signal == SIGNAL_DISPATCH}
    missing = [
        run
        for run_id, run in ctx.dispatch_runs_through(
            work.commit, work.merged_at, work.deadline
        ).items()
        if run_id not in listed
        and run.created_at <= work.deadline
        and run.actor in (LANE_DISPATCH_ACTOR, ctx.identity)
        and not ctx.replaced(run)
    ]
    if missing:
        raise PostMergeReadError(
            f"#{req.merge.number}: the dispatch listing lacked a run at {work.commit[:12]}"
        )
    unlisted = [
        run
        for signal, run in work.fulls
        if signal == SIGNAL_DISPATCH
        and run.created_at <= work.deadline
        and ctx.lane_unlisted(run)
    ]
    if unlisted:
        _raise_unlisted_hold(req, work, unlisted[0])
        return
    work.failures.append(
        Failure(
            SIGNAL_DISPATCH,
            req.merge,
            None,
            "no dispatch run by the agent identity within 6 h",
        )
    )


def _raise_unlisted_hold(req: _JudgeRequest, work: _JudgeWork, first: Run) -> None:
    ctx = req.ctx
    late = [r for r in work.own if ctx.lane_dispatched(r)]
    if not all(ctx.outcome(r, attributable=True)[0] == PENDING for r in late):
        return
    bot_late = [
        r
        for signal, r in work.fulls
        if signal == SIGNAL_DISPATCH
        and r.actor == LANE_DISPATCH_ACTOR
        and r.created_at > work.deadline
    ]
    message = (
        f"#{req.merge.number}: the record listing of run {first.id} read empty twice"
    )
    if bot_late and not late:
        raise UnlistedRecordHoldError(
            f"{message}, and recovery run {bot_late[0].id} has no record either",
            hold=HOLD_RECOVERY_UNRECORDED,
        )
    raise UnlistedRecordHoldError(
        message, hold=HOLD_UNLISTED_RECORD, dispatch=not bot_late
    )


def _judge(*args: Any, **kwargs: Any) -> MergeState:
    req = _JudgeRequest(*args, **kwargs)
    merge, ctx = req.merge, req.ctx
    if not merge.merge_commit or not merge.merged_at:
        raise PostMergeReadError(f"#{merge.number}: merge commit unknown")
    merged_at = _time(merge.merged_at)
    deadline = merged_at + DISPATCH_DEADLINE
    commit = merge.merge_commit

    def relevant(run: Run) -> bool:
        return run.created_at >= merged_at and ctx.contains(commit, run.head_sha)

    fulls = [(signal, run) for signal, run in req.full_runs if relevant(run)]
    canaries = [run for run in req.canary_runs or () if relevant(run)]
    own = [
        run
        for signal, run in fulls
        if signal == SIGNAL_DISPATCH
        and (run.actor == ctx.identity or ctx.lane_dispatched(run))
    ]
    work = _JudgeWork(
        merged_at=merged_at,
        deadline=deadline,
        commit=commit,
        fulls=fulls,
        canaries=canaries,
        own=own,
    )

    def passes(run: Run) -> bool:
        state = ctx.outcome(run, attributable=True)[0]
        return state in (GREEN, FLAKE) or (
            state == RED and not ctx.regressions(SIGNAL_DISPATCH, run, merged_at)
        )

    green_dispatch = [r for r in own if passes(r)]
    green_canary = [
        r for r in canaries if ctx.outcome(r, attributable=False)[0] == GREEN
    ]
    _judge_pin(req, work)
    if green_dispatch and (green_canary or req.canary_runs is None):
        work.verified_at = max(
            min(r.created_at for r in runs)
            for runs in (green_dispatch, green_canary)
            if runs
        )
    if not green_dispatch:
        work.pending.append("dispatch-run-pending")
    if not green_canary and req.canary_runs is not None:
        work.pending.append("canary-run-pending")
    _judge_full_runs(req, work)
    _judge_canaries(req, work)
    _judge_missing_dispatch(req, work)
    req.tally.failures.extend(work.failures)
    verified = work.verified_at is not None and not work.failures and not work.pending
    unlisted_behind = any(
        f"{LANE_DISPATCH_ARTIFACT}{run.id}" in ctx.lane_empty
        for signal, run in fulls
        if signal == SIGNAL_DISPATCH
    )
    return MergeState(
        merge,
        verified,
        tuple(work.pending),
        dispatch_covered=bool(own),
        settleable=verified
        and work.final
        and merge.by_identity
        and not unlisted_behind,
    )


def _lane_reruns(
    ctx: _Context, now: datetime, tally: _Tally, *, list_schedule: bool = False
) -> list[str]:
    pm = _pm()
    excused = dict(ctx.quarantines)
    try:
        start = now - ctx.lane_rerun_lookback()
        if list_schedule:
            ctx.held_full_runs.update(
                (r.id, (SIGNAL_SCHEDULE, r))
                for r in pm._runs(
                    ctx.owner,
                    ctx.name,
                    FULL_RUN_WORKFLOW,
                    "schedule",
                    ctx.branch,
                    start,
                    now,
                )
                if ctx.on_branch(r) and not ctx.replaced(r)
            )
        listing = ctx.dispatch_listing
        listed = (
            [r for r in listing[1] if r.created_at >= start]
            if listing is not None and listing[0] <= start
            else None
        )
        runs = (
            listed
            if listed is not None and all(r.status == "completed" for r in listed)
            else pm._dispatch_runs(ctx, start, now)
        )
        ctx.held_full_runs.update((r.id, (SIGNAL_DISPATCH, r)) for r in runs)
        for run in sorted(runs, key=lambda r: r.created_at, reverse=True):
            if (
                run.id not in tally.reruns
                and run.attempt == 1
                and ctx.outcome(run, attributable=True)[0] == RERUN
                and ctx.lane_dispatched(run)
                and not ctx.replaced(run)
                and ctx.on_branch(run)
                and ctx.regressions(SIGNAL_DISPATCH, run, run.created_at)
            ):
                tally.reruns[run.id] = Rerun(
                    run.id, run.url, SIGNAL_DISPATCH, lane=True
                )
    except (PostMergeReadError, pm.policy.PolicyReadError) as exc:
        return [f"lane-rerun-unreadable: {exc}"]
    finally:
        ctx.quarantines = excused
    return []


def _dispatch_runs(ctx: _Context, floor: datetime, now: datetime) -> list[Run]:
    return _pm()._runs(
        ctx.owner,
        ctx.name,
        FULL_RUN_WORKFLOW,
        "workflow_dispatch",
        ctx.branch,
        floor,
        now,
    )


def _listed_runs(
    ctx: _Context,
    floor: datetime,
    now: datetime,
    *,
    record: bool = False,
    dispatched: list[Run] | None = None,
) -> tuple[list[tuple[str, Run]], list[Run] | None]:
    pm = _pm()
    owner, name, branch = ctx.owner, ctx.name, ctx.branch
    schedule = pm._runs(owner, name, FULL_RUN_WORKFLOW, "schedule", branch, floor, now)
    if dispatched is None:
        dispatched = pm._dispatch_runs(ctx, floor, now)
    if record:
        ctx.dispatch_listing = (floor, dispatched)
    listed = [(SIGNAL_SCHEDULE, r) for r in schedule] + [
        (SIGNAL_DISPATCH, r) for r in dispatched
    ]
    full_runs = sorted(
        (
            item
            for item in listed
            if ctx.on_branch(item[1]) and not ctx.replaced(item[1])
        ),
        key=lambda item: item[1].created_at,
    )
    ctx.held_full_runs.update((r.id, (signal, r)) for signal, r in full_runs)
    canaries: list[Run] | None
    try:
        canaries = pm._runs(owner, name, CANARY_WORKFLOW, "push", branch, floor, now)
    except PostMergeReadError as exc:
        if not pm._canary_absent(owner, name, exc):
            raise
        canaries = None
    if record:
        ctx.judged_runs = {
            r.id: r.updated_at
            for r in [r for _, r in listed] + (canaries or [])
            if r.status == "completed" and r.updated_at is not None
        }
    if canaries is None:
        return full_runs, None
    canary_runs = sorted(
        (r for r in canaries if ctx.on_branch(r)),
        key=lambda r: r.created_at,
    )
    return full_runs, canary_runs


def _canary_absent(owner: str, name: str, exc: PostMergeReadError) -> bool:
    """Whether `exc`, a failed CANARY_WORKFLOW run listing, means the
    repository has no canary: the listing answered 404 and the workflow file
    is absent on the default branch. A 404 with the file present is a failed
    read, and so is a failed file read (it raises `PostMergeReadError`)."""
    pm = _pm()
    return (
        not isinstance(exc, _RunSearchCappedError)
        and pm.gh_http_status(str(exc)) == 404
        and pm._default_branch_text(owner, name, CANARY_PATH) is None
    )


__all__ = [
    "_canary_absent",
    "_dispatch_runs",
    "_judge",
    "_lane_reruns",
    "_listed_runs",
    "_recovered",
]
