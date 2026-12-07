"""Main post-merge check entrypoint, uncovered pre-check, and default human classifier."""

from __future__ import annotations

import contextlib
import importlib
import sys
from collections.abc import Callable, Collection, Mapping
from dataclasses import KW_ONLY, dataclass, replace
from datetime import UTC, datetime
from types import ModuleType
from typing import Any
from urllib.parse import quote

from babysit_postmerge_constants import (
    FULL_RUN_WORKFLOW,
    SIGNAL_DISPATCH,
    AutoMerge,
    IsHuman,
)
from babysit_postmerge_context import _Context
from babysit_postmerge_models import (
    MergeState,
    PostMergeReadError,
    PostMergeVerdict,
    Run,
    UncoveredMergeStopError,
    UnlistedRecordHoldError,
    _login_key,
    _settled_state,
    _split_repo,
    _Tally,
    _time,
)
from babysit_util import is_json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _final_by_runs(
    ctx: _Context,
    merges: list[AutoMerge],
    *,
    pins: Mapping[int, str | None],
    pin_required: Collection[int],
    now: datetime,
) -> frozenset[int]:
    pm = _pm()
    final: set[int] = set()
    saved = dict(ctx.quarantines), ctx.excuses_expire_at
    try:
        full_runs, canary_runs = pm._listed_runs(
            ctx, min(_time(m.merged_at) for m in merges), now
        )
        for merge in merges:
            state = None
            with contextlib.suppress(PostMergeReadError, pm.policy.PolicyReadError):
                state = pm._judge(
                    merge,
                    ctx,
                    full_runs=full_runs,
                    canary_runs=canary_runs,
                    pinned=pins.get(merge.number),
                    pin_required=merge.number in pin_required,
                    now=now,
                    tally=_Tally(),
                )
            if state is None or not state.settleable:
                break
            final.add(merge.number)
    except (PostMergeReadError, pm.policy.PolicyReadError, ValueError) as exc:
        print(f"settled merges not judged from their runs: {exc}", file=sys.stderr)
    finally:
        ctx.quarantines, ctx.excuses_expire_at = saved
    return frozenset(final)


def _stop_uncovered(judged: list[AutoMerge], listed: list[Run]) -> None:
    dispatched = [r.created_at for r in listed]
    for merge in judged:
        if not merge.merge_commit or not merge.merged_at:
            continue
        merged_at = _time(merge.merged_at)
        if not any(at >= merged_at for at in dispatched):
            raise UncoveredMergeStopError(merge.number)


def newest_dispatch_lacks(repo: str, branch: str, lane_sha: str) -> bool:
    """Whether the newest dispatch run `_dispatch_runs` would list on `branch`
    lacks `lane_sha`, read in one call. A dispatch run checks out the branch
    tip when it is created, so its `head_sha` holds the commit exactly when
    the run was created after that commit landed; when it does not, no listed
    run was, and `_stop_uncovered` stops for a judged merge at `lane_sha`. No
    dispatch run at all is True too. The ancestry is read from a local
    full-history clone (`_Context._local_contains`); a `head_sha` no clone
    holds, or any git failure, is False, so the caller runs its check. Raises
    `PostMergeReadError` when the listing is unreadable or its newest row is
    not such a run."""
    pm = _pm()
    owner, name = _split_repo(repo)
    label = f"newest {FULL_RUN_WORKFLOW} workflow_dispatch run"
    page = json_object(
        pm._read(
            [
                "api",
                f"repos/{owner}/{name}/actions/workflows/{FULL_RUN_WORKFLOW}/runs"
                f"?event=workflow_dispatch&branch={quote(branch, safe='')}&per_page=1",
            ],
            label,
        )
    )
    items, total = page.get("workflow_runs"), page.get("total_count")
    if not is_json_array(items) or type(total) is not int:
        raise PostMergeReadError(f"{label}: no page")
    if not items:
        if total:
            raise PostMergeReadError(f"{label}: total_count {total}, but none returned")
        return True
    runs = [
        r
        for r in pm._run_rows(
            (json_object(i) for i in items), "workflow_dispatch", owner, name
        )
        if r.head_branch == branch
    ]
    if not runs:
        raise PostMergeReadError(f"{label}: the newest row is not a run on {branch}")
    head = max(runs, key=lambda r: r.created_at).head_sha
    ctx = pm._Context(owner, name, "", branch=branch)
    return ctx._local_contains(lane_sha, head) is False


@dataclass(frozen=True)
class _CheckRequest:
    repo: str
    _: KW_ONLY
    agent_identity: str | None
    is_human: IsHuman
    merged_since: datetime | None
    now: datetime | None = None
    pinned_sha: Callable[[AutoMerge], str | None] | None = None
    branch: str | None = None
    lane_merges_only: bool = False
    quarantine_days: int | None = None
    settled: Callable[[AutoMerge], bool] | None = None
    rejudge: Callable[[AutoMerge], bool] | None = None
    stop_uncovered: bool = False
    pin_hold: bool | Callable[[], bool] = True


@dataclass(frozen=True)
class _CheckInputs:
    owner: str
    name: str
    branch: str
    identity: str
    now: datetime
    merged_since: datetime
    merges: list[AutoMerge]
    pinned_merges: set[int]
    pins: dict[int, str | None]
    done: set[int]
    warnings: list[str]


def _validate_check_request(req: _CheckRequest) -> PostMergeVerdict | None:
    if not req.agent_identity:
        return PostMergeVerdict(False, "agent-identity-unconfigured")
    if req.merged_since is None:
        return PostMergeVerdict(False, "merged-since-unset")
    if req.merged_since.utcoffset() is None:
        return PostMergeVerdict(False, "merged-since-not-timezone-aware")
    return None


def _resolve_pins_and_settled(
    req: _CheckRequest,
    merges: list[AutoMerge],
    pinned_merges: set[int],
    optional_pins: set[int],
) -> tuple[dict[int, str | None], set[int]]:
    pin_read = pinned_merges | optional_pins
    read = set(pin_read)
    if req.settled is not None:
        read |= {m.number for m in merges if m.by_identity}
    if (prefetch := getattr(req.pinned_sha, "prefetch", None)) is not None:
        prefetch([m.number for m in merges if m.number in read])
    pins = {
        m.number: req.pinned_sha(m)
        for m in merges
        if req.pinned_sha and m.number in pin_read
    }
    done = {
        m.number
        for m in merges
        if req.settled is not None and m.by_identity and req.settled(m)
    }
    return pins, done


def _lane_prs_reader(repo: str) -> Callable[[str], str | None]:
    policy = _pm().policy
    lane_prs: dict[str, str | None] = {}

    def lane_prs_at(sha: str) -> str | None:
        if sha not in lane_prs:
            try:
                lane_prs[sha] = policy.read_config_at(repo, sha).lane_prs
            except policy.PolicyReadError:
                lane_prs[sha] = None
        return lane_prs[sha]

    return lane_prs_at


def _collect_check_inputs(req: _CheckRequest, now: datetime) -> _CheckInputs:
    pm = _pm()
    policy = pm.policy
    merged_since = req.merged_since
    assert merged_since is not None
    owner, name = _split_repo(req.repo)
    branch = req.branch or pm._default_branch(owner, name)
    merges: list[AutoMerge] = []
    pinned_merges: set[int] = set()
    optional_pins: set[int] = set()
    warnings: list[str] = []
    identity = _login_key(req.agent_identity)
    lane_prs_at = _lane_prs_reader(req.repo)
    pin_hold = req.pin_hold

    for pr in pm._merged_since(owner, name, branch, merged_since):
        derived = policy.derive_auto_merge(
            pr, req.is_human, identity, lane_merges_only=req.lane_merges_only
        )
        if isinstance(derived, str):
            warnings.append(derived)
            continue
        if derived is None:
            continue
        merges.append(derived)
        if derived.by_identity and callable(pin_hold):
            pin_hold = pin_hold()
        if derived.by_identity and pin_hold:
            if not pm.native_auto_merge(pr, derived, identity, lane_prs_at):
                pinned_merges.add(derived.number)
            elif not json_object(pr.get("autoMerge")).get("nodes"):
                optional_pins.add(derived.number)
    merges.sort(key=lambda m: (str(m.merged_at), m.number))
    pins, done = _resolve_pins_and_settled(req, merges, pinned_merges, optional_pins)
    return _CheckInputs(
        owner=owner,
        name=name,
        branch=branch,
        identity=identity,
        now=now,
        merged_since=merged_since,
        merges=merges,
        pinned_merges=pinned_merges,
        pins=pins,
        done=done,
        warnings=warnings,
    )


def _evaluate_check_merges(
    req: _CheckRequest, inputs: _CheckInputs, ctx: _Context
) -> PostMergeVerdict:
    pm = _pm()
    tally = _Tally()
    judged = [m for m in inputs.merges if m.number not in inputs.done]
    targets = [
        m
        for m in inputs.merges
        if m.number in inputs.done and req.rejudge and req.rejudge(m)
    ]

    def rejudged(states: tuple[MergeState, ...]) -> tuple[MergeState, ...]:
        if not targets:
            return states
        final = pm._final_by_runs(
            ctx,
            targets,
            pins=inputs.pins,
            pin_required=inputs.pinned_merges,
            now=inputs.now,
        )
        return tuple(
            replace(s, final_by_runs=True) if s.merge.number in final else s
            for s in states
        )

    if not judged:
        if req.lane_merges_only:
            inputs.warnings.extend(
                pm._lane_reruns(ctx, inputs.now, tally, list_schedule=bool(inputs.done))
            )
        return PostMergeVerdict(
            True,
            merges=rejudged(tuple(_settled_state(m) for m in inputs.merges)),
            reruns=tuple(tally.reruns.values()),
            warnings=tuple(inputs.warnings),
            branch=inputs.branch,
            pins=inputs.pins,
        )
    floor = (
        min(_time(m.merged_at) for m in judged if m.merged_at)
        if any(m.merged_at for m in judged)
        else inputs.merged_since
    )
    dispatched = (
        pm._dispatch_runs(ctx, floor, inputs.now) if req.stop_uncovered else None
    )
    if dispatched is not None:
        pm._stop_uncovered(judged, dispatched)
    full_runs, canary_runs = pm._listed_runs(
        ctx, floor, inputs.now, record=True, dispatched=dispatched
    )
    if req.stop_uncovered:
        pm._stop_uncovered(
            judged, [r for signal, r in full_runs if signal == SIGNAL_DISPATCH]
        )
    states = tuple(
        _settled_state(merge)
        if merge.number in inputs.done
        else pm._judge(
            merge,
            ctx,
            full_runs=full_runs,
            canary_runs=canary_runs,
            pinned=inputs.pins.get(merge.number),
            pin_required=merge.number in inputs.pinned_merges,
            now=inputs.now,
            tally=tally,
        )
        for merge in inputs.merges
    )
    if req.lane_merges_only:
        inputs.warnings.extend(pm._lane_reruns(ctx, inputs.now, tally))
    states = rejudged(states)
    return PostMergeVerdict(
        True,
        merges=states,
        failures=tuple(tally.failures),
        reruns=tuple(tally.reruns.values()),
        flakes=tuple(tally.flakes),
        unattributed=tuple(tally.unattributed),
        warnings=tuple(inputs.warnings),
        branch=inputs.branch,
        quarantines=tuple(ctx.quarantines.values()),
        excuses_expire_at=ctx.excuses_expire_at,
        pins=inputs.pins,
        outstanding_since=min(tally.outstanding, default=None),
        judged_runs=ctx.judged_runs,
    )


def check(*args: Any, **kwargs: Any) -> PostMergeVerdict:
    """Judge every auto-merge into `branch` since `merged_since`; with no
    `branch`, the repository's default branch, read once from the repos API.
    With `lane_merges_only` (the pr-merge lane), only merges the agent
    identity enqueued are judged.

    `is_human` is the Design's human test for one GraphQL actor (null included).
    `pinned_sha` returns the head SHA the wrapper pinned for a merge, or None when
    no record exists, which leaves the merge unverified without failing it;
    its `prefetch(numbers)`, when it has one, is first given every merge
    whose pin or settled marker is read (`PinReader`). `settled` says whether
    the identity's settled marker stands for one of the identity's merges
    (`PinReader.settled`); such a merge is verified with none of its runs
    read. `rejudge` names the settled merges whose runs are read anyway, for
    `MergeState.final_by_runs` alone (`_final_by_runs`, `anchor_needs`).
    Any read failure makes the verdict unreadable, which is never ok.

    `stop_uncovered` raises `UncoveredMergeStop`, once the dispatch runs are
    listed and before any other run is, for a judged merge with no listed
    dispatch run created at or after it: `_judge` finds no `own` run for it, so the verdict
    would be unreadable or need a dispatch.

    `pin_hold` false (`merge.pin-hold` off, `policy.pin_holds`) reads no pin:
    no merge fails or waits on the pin read-back. A callable is read once, at
    the first merge the identity enqueued."""
    req = _CheckRequest(*args, **kwargs)
    invalid = _validate_check_request(req)
    if invalid is not None:
        return invalid
    pm = _pm()
    now = req.now or pm.datetime.now(UTC)
    ctx: _Context | None = None
    try:
        inputs = _collect_check_inputs(req, now)
        ctx = pm._Context(
            inputs.owner,
            inputs.name,
            inputs.identity,
            branch=inputs.branch,
            now=now,
            quarantine_days=req.quarantine_days,
        )
        return _evaluate_check_merges(req, inputs, ctx)
    except (PostMergeReadError, pm.policy.PolicyReadError) as exc:
        held = exc if isinstance(exc, UnlistedRecordHoldError) else None
        return PostMergeVerdict(
            False,
            f"unreadable: {exc}",
            hold=held.hold if held else None,
            recover_dispatch=bool(held and held.dispatch),
        )
    finally:
        if ctx is not None and req.merged_since is not None:
            ctx.save_lane_records(req.merged_since)
            ctx.save_attempts()


__all__ = [
    "_final_by_runs",
    "_stop_uncovered",
    "check",
    "newest_dispatch_lacks",
]
