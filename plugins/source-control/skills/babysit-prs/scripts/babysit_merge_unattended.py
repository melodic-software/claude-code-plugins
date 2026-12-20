"""Unattended policy assessment and diff-risk scoring orchestration."""

from __future__ import annotations

import contextlib
import importlib
import sys
from collections.abc import Callable
from dataclasses import KW_ONLY, dataclass, replace
from datetime import datetime
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
import babysit_risk_gate as risk_gate
from babysit_merge_constants import HeadPusherUnproven
from babysit_util import json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _check_verdict_exemption_and_reader(
    repo: str,
    number: int,
    policy: merge_policy.UnattendedPolicy,
    inputs: dict[str, Any],
    details: dict[str, Any],
) -> tuple[Any | None, merge_policy.UnattendedPolicy | None]:
    bm = _bm()
    pr = inputs["pr"]
    config = inputs["config"]
    exempt = (
        None
        if config is None
        else bm.verify_evidence.verdict_exemption(repo, pr, config)
    )
    if exempt is not None:
        details["verify"] = {"detail": exempt.detail}
        if exempt.kind == bm.verify_evidence.SYNCED_COPY:
            details["risk"] = {"score": None, "reason": "not-scored:synced-copy"}
            return None, replace(policy, details=details)
    if (
        exempt is None
        and inputs.get("authority") == bm.merge_policy.PR_MERGE
        and config.require_verifier_verdict
    ):
        reader = bm.verify_evidence.configured_reader(
            repo, str(inputs["branch"]), config
        )
        verdict = reader.evidence(number, str(details["headSha"]), pr, provisional=True)
        details["verify"] = verdict.report()
        inputs["verify_reader"] = reader
        if verdict.refusal:
            inputs["own_refusal"] = inputs.get("own_refusal") or verdict.refusal
            reason = policy.reason or verdict.refusal
            return reader, replace(
                policy, reason=reason, details=details, inputs=inputs
            )
        return reader, None
    return None, None


def _risk_gate_inputs(
    repo: str,
    number: int,
    inputs: dict[str, Any],
    self_logins: frozenset[str],
    has_reader: bool,
) -> tuple[risk_gate.RiskGateRequest, risk_gate.RiskGateDeps]:
    bm = _bm()
    eligible = inputs["eligibility"]
    req = risk_gate.RiskGateRequest(
        repo=repo,
        number=number,
        pr=inputs["pr"],
        config=inputs["config"],
        identity=inputs.get("identity"),
        permission=inputs.get("permission"),
        self_logins=self_logins,
        issue=eligible.issue,
        adoption=bool(eligible.adoption),
        body_is_intent=bool(eligible.body_is_intent),
        trusted_humans=inputs.get("trusted_humans") or (),
        has_reader=has_reader,
        lane_switches=inputs.get("authority") == bm.merge_policy.PR_MERGE,
    )
    deps = risk_gate.RiskGateDeps(
        policy=bm.merge_policy,
        diff_risk_mod=bm.diff_risk,
        review_evidence_mod=bm.review_evidence,
        lane_evidence=bm._lane_evidence,
    )
    return req, deps


def score_unattended(
    repo: str,
    number: int,
    policy: merge_policy.UnattendedPolicy,
    self_logins: frozenset[str],
) -> merge_policy.UnattendedPolicy:
    """Bind the review evidence and score the diff (Design T2, T6) for an
    eligible pull request on a live path; an ineligible one is not scored
    (T3). A score that holds (`diff_risk.holds`) refuses the merge as
    `risk:<score>`."""
    bm = _bm()
    inputs = dict(policy.inputs or {})
    eligible = inputs.get("eligibility")
    if not policy.enabled or eligible is None or not eligible.eligible:
        return policy
    pr = inputs["pr"]
    details = {
        **(policy.details or {}),
        "headSha": json_object(pr.get("head")).get("sha"),
    }
    if eligible.dependabot is not None:
        details["risk"] = {"score": None, "reason": "not-scored:dependabot"}
        return replace(policy, details=details)
    reader, early = _check_verdict_exemption_and_reader(
        repo, number, policy, inputs, details
    )
    if early is not None:
        return early
    gate_req, gate_deps = _risk_gate_inputs(
        repo, number, inputs, self_logins, reader is not None
    )
    try:
        outcome = risk_gate.evaluate_diff_risk(gate_req, gate_deps)
    except HeadPusherUnproven as exc:
        inputs["own_refusal"] = inputs.get("own_refusal") or str(exc)
        return replace(policy, reason=policy.reason or str(exc), inputs=inputs)
    lanes = outcome.evidence.lanes
    comments = outcome.evidence.comments
    risk = outcome.risk
    if outcome.cost_decision:
        details["costDecision"] = outcome.cost_decision
    details |= {
        "risk": {
            "score": risk.score.name,
            "reasons": [
                {"code": r.code, "severity": r.severity.name, "detail": r.detail}
                for r in risk.reasons
            ],
            "pathHoldsSkipped": [
                {"code": r.code, "detail": r.detail} for r in risk.skipped
            ],
        },
        "evidence": [
            {
                "lane": lane.lane,
                "bound": lane.bound,
                "unboundReason": lane.unbound_reason,
                "openFindings": lane.open_findings,
            }
            for lane in lanes
        ],
    }
    details["wholeReviewWanted"] = bm.whole_review.wanted(policy.reason, risk, lanes)
    inputs.update(risk=risk, comments=comments)
    reason = policy.reason or (
        f"risk:{risk.score.name}" if bm.diff_risk.holds(risk) else None
    )
    if reader is not None and reason is None and reader.saved:
        reader.refresh()
        verdict = reader.evidence(number, str(details["headSha"]), pr)
        details["verify"] = verdict.report()
        if verdict.refusal:
            inputs["own_refusal"] = inputs.get("own_refusal") or verdict.refusal
        reason = verdict.refusal
    return replace(policy, reason=reason, details=details, inputs=inputs)


@dataclass(frozen=True)
class _AssessUnattendedRequest:
    repo: str
    number: int
    _: KW_ONLY
    self_logins: frozenset[str]
    authority: str = merge_policy.LOCAL_BABYSIT
    lane_kill_switch: str | None = None
    lane_rung_cap: str | None = None
    shared: merge_policy.SharedPostMerge | None = None
    share: Callable[[merge_policy.SharedPostMerge], object] | None = None
    stop_when_closed: bool = False
    postmerge_result: str | None = None


def assess_unattended(*args: Any, **kwargs: Any) -> merge_policy.UnattendedPolicy:
    """The unattended decision for one pull request, in the wiring order:
    identity, the credential chokepoint, the kill switch, a default-branch
    base, the post-merge check (or the run's `shared` answer), demotion and cap, in flight, promotion evidence, eligibility, then
    the review evidence and the score. Raises `PolicyReadError` when the
    pull request or its pipeline config cannot be read."""
    req = _AssessUnattendedRequest(*args, **kwargs)
    bm = _bm()
    lane = req.authority == bm.merge_policy.PR_MERGE
    post_merge = bm.postmerge.gate_reader(
        req.repo, req.self_logins, lane_merges_only=lane
    )
    if req.postmerge_result is not None:

        def main_head() -> str | None:
            try:
                owner, name = bm.merge_policy._split_repo(req.repo)
                branch = bm.merge_policy._default_branch(req.repo, shared=True)
                return bm.merge_policy.base_tip(owner, name, branch)
            except bm.merge_policy.PolicyReadError:
                return None

        post_merge = bm.postmerge.reuse_unreadable(
            req.postmerge_result, post_merge, main_head, lane_merges_only=lane
        )

    def promotion(window_start: datetime | None) -> merge_policy.Promotion:
        return bm.merge_policy.read_promotion(
            checkout=bm._checkout(),
            window_start=window_start,
        )

    human_gated = None
    hold_roles: tuple[str, ...] | None = None
    hold_states: tuple[str, ...] = ()
    seam_holds: tuple[str, ...] | None = None
    holds: tuple[str, ...] | None = None
    if req.authority == bm.merge_policy.PR_MERGE:
        with contextlib.suppress(bm.postmerge.PostMergeReadError):
            human_gated = bm.human_gated_label(req.repo)
        try:
            owner, _, name = req.repo.partition("/")
            hold_states = bm.hold_states(req.repo)
            hold_roles = bm.hold_role_labels(req.repo)
            seam_holds = bm.postmerge._hold_labels(owner, name)
        except bm.postmerge.PostMergeReadError:
            hold_states, hold_roles = (), None
        with contextlib.suppress(bm.postmerge.PostMergeReadError):
            holds = bm.hold_labels(req.repo)
    policy = bm.merge_policy.assess(
        req.repo,
        req.number,
        human_gated=human_gated,
        hold_roles=hold_roles,
        hold_states=hold_states,
        seam_hold_labels=seam_holds,
        hold_labels=holds,
        self_logins=req.self_logins,
        post_merge=post_merge,
        promotion=promotion,
        authority=req.authority,
        lane_kill_switch=req.lane_kill_switch,
        lane_rung_cap=req.lane_rung_cap,
        shared=req.shared,
        share=req.share,
        stop_when_closed=req.stop_when_closed,
        runs_unchanged=lambda answer, branch: bm.postmerge.pending_runs_unchanged(
            req.repo, answer, branch
        ),
    )
    return bm.score_unattended(req.repo, req.number, policy, req.self_logins)


__all__ = [
    "assess_unattended",
    "score_unattended",
]
