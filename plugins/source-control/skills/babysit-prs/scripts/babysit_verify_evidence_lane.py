"""Lane risk refusal, merge-queue ejection, timestamp parsing, and post-merge settle."""

from __future__ import annotations

import contextlib
import importlib
import json
import sys
from collections.abc import Callable
from dataclasses import dataclass, replace
from datetime import datetime
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_util import json_object


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass(frozen=True)
class _LaneRiskRequest:
    repo: str
    number: int
    pr: dict[str, Any]
    config: merge_policy.PipelineConfig
    issue: int | None
    humans: Callable[[], frozenset[int]] = frozenset


def lane_risk_refusal(*args: Any, **kwargs: Any) -> tuple[str, bool, bool] | None:
    """Why pr-merge's gate would hold the pull request on its risk score,
    whether only a person clears it (`diff_risk.person_reasons`), and
    whether a clean whole review of the head would clear it
    (`babysit_whole_review.wanted`), or None."""
    req = _LaneRiskRequest(*args, **kwargs)
    ve = _ve()
    mp = ve.merge_policy
    babysit_merge = importlib.import_module("babysit_merge")
    babysit_whole_review = importlib.import_module("babysit_whole_review")
    diff_risk = importlib.import_module("diff_risk")

    try:
        identity = req.config.agent_identity
        if not identity:
            return "unreadable: no agent identity", False, False
        permission = mp.permission_reader(req.repo)
        files, complete = mp.changed_files(req.repo, req.pr)
        lanes, _ = babysit_merge._lane_evidence(
            req.repo,
            req.number,
            req.pr,
            identity,
            frozenset(),
            permission,
            [p for f in files for p in (f.path, f.previous_path) if p]
            if complete
            else None,
            req.config.floor,
        )
        files = mp.with_contents(req.repo, req.pr, files)
        base = json_object(req.pr.get("base"))
        private = json_object(base.get("repo")).get("private")
        risk_input = diff_risk.RiskInput(
            files=files,
            files_complete=complete,
            files_capped=mp.files_capped(req.pr),
            max_changed_lines=req.config.max_changed_lines,
            high_paths=req.config.denied_paths,
            lanes=lanes,
            public=True if private is False else None,
            pulumi_dirs=mp.pulumi_dirs_at(req.repo, req.pr),
            base_sha=base.get("sha"),
            floor_rows=req.config.floor_paths,
            called_texts=mp.called_texts(req.repo, req.pr, files),
            high_floor=req.config.high_path_floor,
            path_holds=req.config.path_holds,
            max_changed_files=req.config.max_changed_files,
            lines_optional=True,
        )
        risk = diff_risk.score(risk_input)
        if any(r.code == diff_risk.COST_CODE for r in risk.reasons):
            decision = mp.cost_decision(
                req.repo,
                req.pr,
                req.issue,
                permission=permission,
                agent_identity=identity,
            )
            if decision:
                risk = diff_risk.score(replace(risk_input, cost_decision=decision))
    except Exception as exc:
        return f"unreadable: {type(exc).__name__}: {exc}", False, False
    held = diff_risk.holding(risk)
    paths = [
        r
        for r in held
        if r.code.startswith("high-path:") and r.code != diff_risk.UNSAFE_PATH_CODE
    ]
    if paths:
        head = str(json_object(req.pr.get("head")).get("sha") or "")
        try:
            reviews = ve.fetch_paginated_api(
                f"repos/{req.repo}/pulls/{req.number}/reviews?per_page=100",
                f"{req.repo}#{req.number} reviews",
            )
            trusted = req.humans()
            lifted = bool(mp.path_lifters(reviews, trusted, head)) or bool(
                mp.carried_lifters(
                    req.repo,
                    req.pr,
                    reviews,
                    trusted,
                    list(req.config.denied_paths),
                    floor=req.config.floor,
                )
            )
        except Exception:
            lifted = False
        if lifted:
            held = [r for r in held if r not in paths]
    text = "; ".join(f"{r.code}: {r.detail}" for r in held)
    kept = tuple(r for r in risk.reasons if r in held or r not in paths)
    whole = babysit_whole_review.wanted(None, replace(risk, reasons=kept), lanes)
    return (text, bool(diff_risk.person_reasons(held)), whole) if text else None


@dataclass(frozen=True)
class _LaneQueueRequest:
    repo: str
    branch: str
    number: int
    head: str
    limit: int
    causes: tuple[str, ...] = merge_policy.QUEUE_EJECTION_INFRA_CAUSES


def lane_queue(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """The merge queue's failed-check removals of `head` and whether pr-merge's
    gate would enqueue it again under `merge.max-queue-ejections` `limit`."""
    req = _LaneQueueRequest(*args, **kwargs)
    babysit_merge = importlib.import_module("babysit_merge")

    try:
        queue = babysit_merge.read_merge_queue(req.repo, req.number)
    except Exception as exc:
        queue = {"readError": f"{type(exc).__name__}: {exc}"}
    read_error = queue.get("readError") or None
    count = queue.get("failedEjections")
    if read_error or not isinstance(count, int):
        count = None
    if count is None and read_error is None:
        read_error = "the merge queue's timeline items could not be counted"
    removals = None if read_error else queue.get("failedRemovals")
    excluded: list[dict[str, Any]] = []
    refusal, comment, comment_error = babysit_merge.queue_ejection_hold(
        req.repo,
        req.branch,
        req.number,
        req.head,
        count,
        req.limit,
        removals if isinstance(removals, list) else None,
        causes=req.causes,
        excluded=excluded,
    )
    return {
        "failedEjections": count,
        "limit": req.limit,
        "refusal": refusal,
        "comment": comment,
        "readError": str(read_error) if read_error else None,
        "commentError": comment_error,
        "excludedRemovals": excluded,
    }


def _when(value: Any) -> datetime | None:
    try:
        when = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except ValueError:
        return None
    return when if when.tzinfo is not None else None


UNMOVED_PROBES = ("unattributed", "reruns")


@dataclass(frozen=True)
class _SettleRequest:
    repo: str
    path: str
    code_sha: str
    idle: bool = False
    fresh: bool = False
    unmoved: bool = False


def _settle(*args: Any, **kwargs: Any) -> int:
    """`settle`: whether this run's post-merge report at `path`, its check
    run by the code at commit `code_sha`, stands for the check at the default
    branch head now."""
    req = _SettleRequest(*args, **kwargs)
    ve = _ve()
    shared = ve.postmerge.read_shared(req.path)
    reason: str | None = "post-merge answer missing or unreadable"
    outcome: dict[str, str | None] = {}
    if not ve.merge_policy.check_code_unchanged(req.code_sha):
        reason = "post-merge answer code-changed"
    elif shared is not None:
        try:
            reason = ve._settle_reason(
                req.repo,
                shared,
                idle=req.idle,
                fresh=req.fresh,
                unmoved=req.unmoved,
                outcome=outcome,
            )
        except (RuntimeError, ValueError, OSError) as exc:
            reason = f"unreadable: {exc}"
    print(
        json.dumps(
            {"reuse": reason is None, "reason": reason, "outcome": outcome or None}
        )
    )
    return 0 if reason is None else 1


@dataclass(frozen=True)
class _SettleReasonRequest:
    repo: str
    shared: merge_policy.SharedPostMerge
    idle: bool
    outcome: dict[str, str | None]
    fresh: bool = False
    unmoved: bool = False


def _settle_reason(*args: Any, **kwargs: Any) -> str | None:
    req = _SettleReasonRequest(*args, **kwargs)
    ve = _ve()
    mp = ve.merge_policy
    pm = ve.postmerge

    def idle_tick(refusal: str | None) -> str | None:
        return refusal and f"idle tick {refusal}"

    if req.idle and (refused := pm.idle_report_refusal(req.shared)):
        if refused in UNMOVED_PROBES and req.unmoved:
            report = {**req.shared.gate.report, refused: []}
            cleared = replace(req.shared, gate=replace(req.shared.gate, report=report))
            with contextlib.suppress(RuntimeError, ValueError, OSError):
                if ve._settle_reason(req.repo, cleared, idle=True, outcome={}) is None:
                    return idle_tick(f"{refused}-unmoved")
        return idle_tick(refused)
    default = mp._default_branch(req.repo, shared=True)
    config = mp._default_branch_config(req.repo, default)
    if not config.agent_identity:
        return "no agent identity"
    if (
        req.idle
        and not req.fresh
        and (
            refused := idle_tick(
                pm.idle_runs_refusal(
                    req.repo,
                    req.shared,
                    default,
                    confirm_wait_minutes=config.confirm_wait_minutes,
                )
            )
        )
    ):
        return refused
    _, reason = mp.settle_shared(
        req.repo,
        req.shared,
        default=default,
        base_sha=config.base_sha,
        identity=config.agent_identity,
        code_unchanged=True,
        runs_unchanged=lambda answer, branch: pm.pending_runs_unchanged(
            req.repo, answer, branch
        ),
        outcome=req.outcome,
    )
    if reason is not None or not req.idle:
        return reason
    return idle_tick(
        pm.idle_marks_refusal(req.repo, req.shared)
        or pm.idle_report_refusal(req.shared)
    )


__all__ = [
    "UNMOVED_PROBES",
    "_settle",
    "_settle_reason",
    "_when",
    "lane_queue",
    "lane_risk_refusal",
]
