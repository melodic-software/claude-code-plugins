"""Shared diff-risk input assembly, lane evidence collection, and scoring."""

from __future__ import annotations

import json
from collections.abc import Callable, Collection, Mapping
from dataclasses import dataclass, replace
from typing import Any

import babysit_merge_evidence as merge_evidence
import babysit_merge_policy as merge_policy
import babysit_review_evidence as review_evidence
import diff_risk
from babysit_merge_policy_gh import Permission
from babysit_merge_policy_models import PipelineConfig
from babysit_util import json_object
from diff_risk import ChangedFile, LaneEvidence


@dataclass(frozen=True)
class RiskGateRequest:
    """Inputs needed to collect diff-risk evidence and score one pull request."""

    repo: str
    number: int
    pr: Mapping[str, Any]
    config: PipelineConfig
    identity: str | None
    permission: Permission | None = None
    self_logins: frozenset[str] = frozenset()
    issue: int | None = None
    adoption: bool = False
    body_is_intent: bool = True
    trusted_humans: Collection[int] | Callable[[], Collection[int]] = ()
    has_reader: bool = False
    lane_switches: bool = True


lane_evidence = merge_evidence.lane_evidence


@dataclass(frozen=True)
class RiskGateDeps:
    """Collaborator seams injected by callers or tests."""

    policy: Any = merge_policy
    diff_risk_mod: Any = diff_risk
    review_evidence_mod: Any = review_evidence
    lane_evidence: (
        Callable[..., tuple[tuple[LaneEvidence, ...], list[dict[str, Any]]]] | None
    ) = None


@dataclass(frozen=True)
class CollectedRiskEvidence:
    """Changed files and bound review-lane evidence for one pull request."""

    files: tuple[ChangedFile, ...]
    complete: bool
    paths: tuple[str, ...]
    lanes: tuple[LaneEvidence, ...]
    comments: list[dict[str, Any]] | None


@dataclass(frozen=True)
class RiskGateOutcome:
    """Combined evidence, scored risk, and optional cost-decision override."""

    evidence: CollectedRiskEvidence
    risk: Any
    cost_decision: Any = None


def collect_files_and_lanes(
    req: RiskGateRequest,
    deps: RiskGateDeps | None = None,
) -> CollectedRiskEvidence:
    """Collect changed files and review-lane evidence with fail-closed fallbacks."""
    d = deps or RiskGateDeps()
    try:
        files, complete = d.policy.changed_files(req.repo, req.pr)
    except d.policy.PolicyReadError:
        files, complete = (), False
    paths = tuple(p for f in files for p in (f.path, f.previous_path) if p)
    comments: list[dict[str, Any]] | None = None
    loader = d.lane_evidence or lane_evidence
    try:
        lanes, comments = loader(
            req.repo,
            req.number,
            req.pr,
            req.identity,
            req.self_logins,
            req.permission,
            list(paths) if complete else None,
            req.config.floor,
        )
    except (RuntimeError, ValueError, json.JSONDecodeError):
        lanes = tuple(
            LaneEvidence(lane, False, "evidence-missing", None)
            for lane in d.review_evidence_mod.LANES
        )
    return CollectedRiskEvidence(
        files=tuple(files),
        complete=complete,
        paths=paths,
        lanes=tuple(lanes),
        comments=comments,
    )


def _resolve_trusted_humans(req: RiskGateRequest) -> Collection[int]:
    trusted = req.trusted_humans
    if callable(trusted):
        user = json_object(req.pr.get("user"))
        if user.get("type") != "User" or type(user.get("id")) is not int:
            return ()
        resolved: Any = trusted()
        return resolved
    return trusted


def build_and_score_risk(
    req: RiskGateRequest,
    collected: CollectedRiskEvidence,
    deps: RiskGateDeps | None = None,
) -> RiskGateOutcome:
    """Apply own-path and author-reviewed exemptions, score risk, and apply
    any cost-decision rescore."""
    d = deps or RiskGateDeps()
    path_set = frozenset(collected.paths)
    own: frozenset[str] = (
        d.policy.own_paths(
            req.repo,
            req.pr,
            path_set,
            None if req.body_is_intent else d.policy.MODEL_APP_OWN,
            floor=req.config.floor,
        )
        if req.adoption
        else frozenset()
    )
    reviewed: frozenset[str] = (
        d.policy.author_reviewed_paths(
            req.repo,
            req.pr,
            path_set,
            _resolve_trusted_humans(req),
            req.has_reader,
            req.config.floor,
        )
        if collected.complete
        else frozenset()
    )
    files = d.policy.with_contents(req.repo, req.pr, collected.files)
    lane_kwargs: dict[str, Any] = (
        {"max_changed_files": req.config.max_changed_files, "lines_optional": True}
        if req.lane_switches
        else {}
    )
    base = json_object(req.pr.get("base"))
    private = json_object(base.get("repo")).get("private")
    risk_input = d.diff_risk_mod.RiskInput(
        files=files,
        files_complete=collected.complete,
        files_capped=d.policy.files_capped(req.pr),
        max_changed_lines=req.config.max_changed_lines,
        high_paths=req.config.denied_paths,
        lanes=collected.lanes,
        floor_exempt=own,
        author_reviewed=reviewed,
        public=True if private is False else None,
        pulumi_dirs=d.policy.pulumi_dirs_at(req.repo, req.pr),
        base_sha=base.get("sha"),
        floor_rows=req.config.floor_paths,
        called_texts=d.policy.called_texts(req.repo, req.pr, files),
        high_floor=req.config.high_path_floor,
        path_holds=req.config.path_holds,
        **lane_kwargs,
    )
    risk = d.diff_risk_mod.score(risk_input)
    cost_decision = None
    if any(r.code == d.diff_risk_mod.COST_CODE for r in risk.reasons):
        cost_decision = d.policy.cost_decision(
            req.repo,
            req.pr,
            req.issue,
            permission=req.permission,
            agent_identity=req.identity,
            self_logins=req.self_logins,
        )
        if cost_decision:
            risk = d.diff_risk_mod.score(
                replace(risk_input, cost_decision=cost_decision)
            )
    return RiskGateOutcome(
        evidence=replace(collected, files=tuple(files)),
        risk=risk,
        cost_decision=cost_decision,
    )


def evaluate_diff_risk(
    req: RiskGateRequest,
    deps: RiskGateDeps | None = None,
) -> RiskGateOutcome:
    """Collect diff-risk evidence and evaluate the risk score for one pull request."""
    collected = collect_files_and_lanes(req, deps)
    return build_and_score_risk(req, collected, deps)


__all__ = [
    "CollectedRiskEvidence",
    "RiskGateDeps",
    "RiskGateOutcome",
    "RiskGateRequest",
    "build_and_score_risk",
    "collect_files_and_lanes",
    "evaluate_diff_risk",
    "lane_evidence",
]
