"""Evaluation sub-checks: scope, labels, mergeability, reviews, CI rules, and stacks."""

from __future__ import annotations

import importlib
import sys
from dataclasses import dataclass
from types import ModuleType
from typing import Any, cast

import babysit_merge_policy as merge_policy
from babysit_classify import is_dependency_author
from babysit_gh import compare_shows_behind, fetch_base_compare
from babysit_merge_constants import (
    MERGE_HOLD_LABELS,
    READY_MERGE_STATES,
    AutopilotMergeTierConfig,
    ReviewSettleConfig,
)
from babysit_review_trigger import ReviewTriggerConfig, fetch_review_evidence


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


@dataclass(frozen=True)
class EvaluateRequest:
    repo: str
    number: int
    expected_head: str | None
    allowed: set[str]
    self_logins: frozenset[str]
    allow_dependency: bool
    allow_unprotected: bool
    tier: AutopilotMergeTierConfig | None = None
    extra_dependency_manager_logins: frozenset[str] = frozenset()
    settle: ReviewSettleConfig | None = None
    stacked: bool = False
    rules_base: str | None = None
    unattended: merge_policy.UnattendedPolicy | None = None


@dataclass
class EvalState:
    req: EvaluateRequest
    owner: str
    pr: dict[str, Any]
    graphql_available: bool
    threads: list[dict[str, object]] | None
    checks: dict[str, Any]
    failing: list[str]
    unarmed_failing: bool
    pending: list[str]
    base_ref: str
    stack: dict[str, Any] | None
    stack_error: str | None
    trunk: str
    stack_mode: bool
    landing_base: str
    rules: dict[str, object]
    head: Any
    head_sha: str | None
    head_matches: bool | None
    review_decision: str
    labels: list[Any]
    author_login: Any
    required_check_status: list[dict[str, object]]
    required_reviews: Any
    base_is_unprotected: bool
    unmet_required: list[object]
    unmet_only_running: bool
    merge_queue_required: bool
    author_is_self: bool
    blockers: list[str]
    waiting: list[str]


def check_scope_and_labels(st: EvalState) -> None:
    bm = _bm()
    if st.owner not in st.req.allowed:
        st.blockers.append(f"owner {st.owner!r} out of scope")
    if st.pr.get("state") != "OPEN":
        st.blockers.append(bm.merge_policy.not_open_refusal(st.pr.get("state")))
    if st.pr.get("isDraft"):
        st.blockers.append("PR is a draft -- mark ready first")
    autonomous = st.req.unattended is not None or st.req.tier is not None
    try:
        human_gated = bm.human_gated_label(st.req.repo) if autonomous else None
    except bm.postmerge.PostMergeReadError as exc:
        human_gated = None
        st.blockers.append(
            f"the human-gated role label is unreadable ({exc}) -- an autonomous "
            "merge cannot tell which label holds it"
        )
    try:
        holds = bm.hold_labels(st.req.repo)
    except bm.postmerge.PostMergeReadError as exc:
        holds = MERGE_HOLD_LABELS
        st.blockers.append(
            f"the tracker binding's merge_hold_labels are unreadable ({exc}) -- "
            "the merge cannot tell which labels hold it"
        )
    if held_by := bm.merge_hold_label(st.labels, human_gated=human_gated, holds=holds):
        st.blockers.append(
            f"PR carries the {held_by!r} label -- a human hold, report it and leave it"
        )


def check_mergeability_and_reviews(st: EvalState) -> None:
    if st.pr.get("mergeable") != "MERGEABLE":
        st.blockers.append(
            f"mergeable={st.pr.get('mergeable')} (conflict or still computing)"
        )
    unstable_from_unarmed_only = (
        st.pr.get("mergeStateStatus") == "UNSTABLE"
        and st.unarmed_failing
        and not st.failing
    )
    if (
        st.pr.get("mergeStateStatus") not in READY_MERGE_STATES
        and not unstable_from_unarmed_only
    ):
        st.blockers.append(
            f"mergeStateStatus={st.pr.get('mergeStateStatus')} "
            + "(need CLEAN/HAS_HOOKS: integrates required checks, up-to-date, "
            + "approvals, conversation resolution, signatures)"
        )
        if st.unmet_only_running and st.pr.get("mergeStateStatus") in (
            "BLOCKED",
            "UNSTABLE",
        ):
            st.waiting.append(st.blockers[-1])
    if st.review_decision == "CHANGES_REQUESTED":
        st.blockers.append(
            "reviewDecision=CHANGES_REQUESTED -- a reviewer requested changes (human stop)"
        )
    elif st.required_reviews and st.review_decision != "APPROVED":
        st.blockers.append(
            f"needs {st.required_reviews} approving review(s); "
            f"reviewDecision={st.review_decision or 'none'}"
        )
    if st.threads is None:
        st.blockers.append(
            "unresolved review threads could not be read: GitHub's GraphQL API "
            "is not served to this session, and thread resolution has no REST "
            "equivalent -- readiness is UNPROVEN, not clean"
        )
    elif st.threads:
        who = ", ".join(sorted({str(t.get("author")) for t in st.threads}))
        st.blockers.append(
            f"{len(st.threads)} unresolved review thread(s) [{who}] "
            "-- resolve or address the finding"
        )


def check_ci_and_branch_rules(st: EvalState) -> dict[str, Any]:
    bm = _bm()
    if st.failing:
        st.blockers.append("failing checks: " + ", ".join(str(n) for n in st.failing))
    if st.pending:
        st.blockers.append("pending checks: " + ", ".join(str(n) for n in st.pending))
        st.waiting.append(st.blockers[-1])
    if st.unmet_required:
        st.blockers.append(
            "required checks not satisfied: "
            + ", ".join(str(c) for c in st.unmet_required)
        )
        if st.unmet_only_running:
            st.waiting.append(st.blockers[-1])
    if st.stack_error is not None:
        st.blockers.append(
            f"stack membership could not be read ({st.stack_error}) -- held: a stack "
            "layer's merge lands the layers below it, so an unknown membership "
            "cannot be merged"
        )
    if st.stack_mode and st.merge_queue_required:
        st.blockers.append(
            f"stack trunk {st.trunk!r} requires a merge queue -- held: merge-queue "
            "support for stacks is not relied on yet; merge the stack by hand"
        )
    elif st.merge_queue_required and not st.stack_mode and not st.req.rules_base:
        default_branch = bm.repository_default_branch(st.req.repo)
        if not default_branch or st.base_ref != default_branch:
            st.blockers.append(
                "base branch requires a merge queue and is not the default branch "
                "-- a direct merge is not allowed; add to the queue by hand"
            )
    signature_result: dict[str, Any] = {
        "required": bool(st.rules.get("requireSignatures")),
        "checked": False,
        "unverified": [],
    }
    if st.rules.get("requireSignatures"):
        sig_blockers, signature_result = bm.evaluate_required_signatures(
            st.req.repo, st.req.number, st.head_sha
        )
        st.blockers.extend(sig_blockers)
    return signature_result


def check_author_settle_and_tier(
    st: EvalState,
) -> tuple[dict[str, Any], dict[str, Any]]:
    bm = _bm()
    if st.head_matches is False:
        st.blockers.append(
            f"head moved: live={str(st.head)[:12] if st.head else None} "
            f"expected={st.req.expected_head}"
        )
    if (
        is_dependency_author(
            str(st.author_login or ""), st.req.extra_dependency_manager_logins
        )
        and not st.req.allow_dependency
    ):
        st.blockers.append(
            f"author {st.author_login!r} is a dependency manager "
            "-- held (pass --allow-dependency to override)"
        )
    if (
        st.base_is_unprotected
        and not st.author_is_self
        and not st.req.allow_unprotected
    ):
        st.blockers.append(
            "base branch is unprotected (0 required reviews AND 0 required "
            f"contexts) and author {st.author_login!r} is not a configured self "
            "login -- held (pass --allow-unprotected to override)"
        )
    closing_issues = cast(list[Any], st.pr.get("closingIssuesReferences") or [])
    reviews: list[dict[str, Any]] | None = None
    review_comments: list[dict[str, Any]] | None = None
    settle_result: dict[str, Any] = {"enabled": False}
    if st.req.settle is not None:
        reviews = bm.fetch_pull_request_reviews(st.req.repo, st.req.number)
        review_comments = bm.fetch_pull_request_review_comments(
            st.req.repo, st.req.number
        )
        settle_blockers, settle_result = bm.evaluate_review_settle(
            st.req.repo,
            st.head_sha,
            st.req.settle,
            fetch_review_evidence(
                st.req.repo,
                st.req.number,
                reviews,
                review_comments,
                config=ReviewTriggerConfig(
                    reviewer_logins=st.req.settle.reviewer_logins
                ),
            ),
            st.pr.get("statusCheckRollup"),
        )
        st.blockers.extend(settle_blockers)
    tier_result: dict[str, Any] = {"enabled": False}
    if st.req.tier is not None:
        tier_blockers, tier_result = bm.evaluate_autopilot_tier(
            st.req.repo,
            st.req.number,
            st.head_sha,
            st.author_login,
            st.labels,
            closing_issues,
            st.req.tier,
            reviews,
            review_comments,
        )
        st.blockers.extend(tier_blockers)
    return settle_result, tier_result


def check_unprotected_freshness_and_stack(
    st: EvalState,
) -> tuple[dict[str, Any], dict[str, Any]]:
    bm = _bm()
    if (
        not st.blockers
        and st.base_is_unprotected
        and st.author_is_self
        and not st.req.allow_unprotected
    ):
        default_branch = bm.repository_default_branch(st.req.repo)
        if default_branch and st.landing_base and st.landing_base != default_branch:
            st.blockers.append(
                f"base branch {st.landing_base!r} is unprotected (0 required reviews AND "
                "0 required contexts) and is not the default branch "
                f"{default_branch!r} -- the default branch's required checks never "
                "governed this merge -- held (pass --allow-unprotected to override)"
            )
    freshness: dict[str, Any] = {"checked": False, "compare": None, "behind": None}
    if (
        not st.merge_queue_required
        and not st.rules.get("requireUpToDate")
        and all(b in st.waiting for b in st.blockers)
    ):
        compare = fetch_base_compare(
            st.req.repo, st.base_ref, str(st.head or ""), run_json=bm.gh_json
        )
        behind = compare_shows_behind(compare)
        freshness = {"checked": True, "compare": compare, "behind": behind}
        if compare is None:
            st.blockers.append(
                f"head could not be compared against base {st.base_ref!r} -- the base "
                "does not require up-to-date branches, so CLEAN does not prove this "
                "head current; freshness is UNPROVEN, held"
            )
        elif behind:
            st.blockers.append(
                f"head is {compare['behind_by']} commit(s) behind base {st.base_ref!r}, "
                "which does not require up-to-date branches -- refresh the branch "
                "before merging"
            )
    stack_result: dict[str, Any] = {
        "enabled": st.req.stacked,
        "member": st.stack is not None,
        "landsLowerLayers": st.stack_mode,
    }
    if st.stack_mode and st.stack is not None and not st.blockers:

        def evaluate_layer(layer_number: int, layer_head: str) -> dict[str, Any]:
            return bm.evaluate(
                st.req.repo,
                layer_number,
                layer_head,
                st.req.allowed,
                st.req.self_logins,
                st.req.allow_dependency,
                st.req.allow_unprotected,
                st.req.tier,
                st.req.extra_dependency_manager_logins,
                st.req.settle,
                rules_base=st.trunk,
                unattended=st.req.unattended,
            )

        layer_blockers, stack_result = bm.evaluate_stack_layers(
            st.req.repo, st.req.number, st.base_ref, st.stack, evaluate_layer
        )
        stack_result["enabled"] = True
        st.blockers.extend(layer_blockers)
    return freshness, stack_result


__all__ = [
    "EvalState",
    "EvaluateRequest",
    "check_author_settle_and_tier",
    "check_ci_and_branch_rules",
    "check_mergeability_and_reviews",
    "check_scope_and_labels",
    "check_unprotected_freshness_and_stack",
]
