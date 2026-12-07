"""Core pull-request merge-readiness evaluation pipeline."""

from __future__ import annotations

import importlib
import json
import sys
from types import ModuleType
from typing import Any, cast

from babysit_checks import check_identity_key, classify_checks
from babysit_classify import is_self_login
from babysit_gh import view_pr_fields
from babysit_merge_constants import (
    AI_REVIEW_CHECKS,
    MERGE_QUEUE_AUTO_HOLD,
    STACK_AUTO_HOLD,
    UNATTENDED_REFUSED,
)
from babysit_merge_evaluate_checks import (
    EvalState,
    EvaluateRequest,
    check_author_settle_and_tier,
    check_ci_and_branch_rules,
    check_mergeability_and_reviews,
    check_scope_and_labels,
    check_unprotected_freshness_and_stack,
)
from babysit_util import dig, is_json_object, json_array, split_owner


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _build_required_check_status(
    required_context_list: list[Any],
    checks_by_key: dict[tuple[str, str, str], dict[str, Any]],
) -> list[dict[str, object]]:
    status: list[dict[str, object]] = []
    for raw_context in required_context_list:
        ctx = str(raw_context)
        match = next(
            (
                check
                for key, check in checks_by_key.items()
                if key[1]
                and (key[1] == ctx or ctx.endswith(key[1]) or key[1].endswith(ctx))
            ),
            None,
        )
        category = match.get("category") if match else None
        status.append(
            {
                "context": ctx,
                "found": bool(match),
                "satisfied": category == "success",
                "category": category,
            }
        )
    return status


def _collect_eval_state(req: EvaluateRequest) -> EvalState:
    bm = _bm()
    owner = split_owner(req.repo)
    view_fields = [
        "state",
        "isDraft",
        "mergeable",
        "mergeStateStatus",
        "reviewDecision",
        "headRefOid",
        "baseRefName",
        "author",
        "url",
        "title",
        "labels",
        "body",
        "statusCheckRollup",
    ]
    if req.tier is not None:
        view_fields.append("closingIssuesReferences")
    pr, graphql_available = view_pr_fields(
        req.repo, req.number, view_fields, run_json=bm.gh_json
    )
    threads = bm.unresolved_threads(req.repo, req.number)
    checks = classify_checks(pr.get("statusCheckRollup"))
    failing = [
        check["name"]
        for check in checks["checks"]
        if check["category"] == "failing" and not bm.is_unarmed_status(check)
    ]
    unarmed_failing = any(
        check["category"] == "failing" and bm.is_unarmed_status(check)
        for check in checks["checks"]
    )
    checks_by_key: dict[tuple[str, str, str], dict[str, Any]] = {
        check_identity_key(check): check for check in checks["checks"]
    }
    base_ref = str(pr.get("baseRefName") or "")
    stack: dict[str, Any] | None = None
    stack_error: str | None = None
    if req.stacked:
        try:
            stack = bm.pull_request_stack(req.repo, req.number)
        except (RuntimeError, json.JSONDecodeError) as exc:
            stack_error = str(exc)
    trunk = str(dig(stack, "base", "ref") or "")
    stack_mode = bool(stack and trunk and base_ref and base_ref != trunk)
    landing_base = req.rules_base or (trunk if stack_mode else base_ref)
    rules = bm.branch_rules(req.repo, landing_base or "main")
    head = pr.get("headRefOid")
    head_sha = str(head) if head else None
    head_matches = (
        None
        if not req.expected_head
        else bool(head and str(head).startswith(req.expected_head))
    )
    labels = [
        label.get("name")
        for label in cast(list[Any], pr.get("labels") or [])
        if is_json_object(label) and label.get("name")
    ]
    author_login = dig(pr, "author", "login")
    required_context_list = json_array(rules.get("requiredContexts"))
    required_check_status = _build_required_check_status(
        required_context_list, checks_by_key
    )
    required_reviews = rules.get("requiredApprovingReviews") or 0
    unmet = [r for r in required_check_status if not r["satisfied"]]
    return EvalState(
        req=req,
        owner=owner,
        pr=pr,
        graphql_available=graphql_available,
        threads=threads,
        checks=checks,
        failing=failing,
        unarmed_failing=unarmed_failing,
        pending=checks["pending"],
        base_ref=base_ref,
        stack=stack,
        stack_error=stack_error,
        trunk=trunk,
        stack_mode=stack_mode,
        landing_base=landing_base,
        rules=rules,
        head=head,
        head_sha=head_sha,
        head_matches=head_matches,
        review_decision=pr.get("reviewDecision") or "",
        labels=labels,
        author_login=author_login,
        required_check_status=required_check_status,
        required_reviews=required_reviews,
        base_is_unprotected=not required_reviews and not required_context_list,
        unmet_required=[r["context"] for r in unmet],
        unmet_only_running=all(r["category"] in (None, "pending") for r in unmet),
        merge_queue_required=bool(rules.get("mergeQueueRequired")),
        author_is_self=is_self_login(author_login, req.self_logins),
        blockers=[],
        waiting=[],
    )


def evaluate(*args: Any, **kwargs: Any) -> dict[str, Any]:
    req = EvaluateRequest(*args, **kwargs)
    bm = _bm()
    st = _collect_eval_state(req)
    check_scope_and_labels(st)
    check_mergeability_and_reviews(st)
    signature_result = check_ci_and_branch_rules(st)
    settle_result, tier_result = check_author_settle_and_tier(st)
    freshness, stack_result = check_unprotected_freshness_and_stack(st)
    if req.unattended is not None and req.unattended.reason is not None:
        st.blockers.append(f"{UNATTENDED_REFUSED}{req.unattended.reason}")
    ready = not st.blockers
    ai_review_holds = [
        f"AI review check {lane!r} has not succeeded on the live head"
        for lane, names in AI_REVIEW_CHECKS.items()
        if not (
            matches := [
                c
                for c in st.checks["checks"]
                if bm.is_ai_review_check(c["name"], names)
            ]
        )
        or any(c["effective_state"] != "SUCCESS" for c in matches)
    ]
    ai_review_checks = [
        {
            "name": c["name"],
            "id": c["id"],
            "workflow_name": c["workflow_name"],
            "effective_state": c["effective_state"],
            "details_url": c["details_url"],
        }
        for c in st.checks["checks"]
        if any(bm.is_ai_review_check(c["name"], n) for n in AI_REVIEW_CHECKS.values())
    ]
    ai_review_holds += stack_result.get("aiReviewHolds") or []
    auto_blockers = [b for b in st.blockers if b not in st.waiting] + ai_review_holds
    if not ready and st.merge_queue_required:
        auto_blockers.append(MERGE_QUEUE_AUTO_HOLD)
    if not ready and st.stack_mode:
        auto_blockers.append(STACK_AUTO_HOLD)
    report: dict[str, Any] = {
        "pr": f"{req.repo}#{req.number}",
        "autopilotMergeTier": tier_result,
        "reviewSettle": settle_result,
        "stack": stack_result,
        "landingBase": st.landing_base,
        "mergeAction": "merge_queue" if st.merge_queue_required else "direct_merge",
        "url": st.pr.get("url"),
        "title": st.pr.get("title"),
        "author": st.author_login,
        "owner": st.owner,
        "inScope": st.owner in req.allowed,
        "baseRef": st.pr.get("baseRefName"),
        "baseUnprotected": st.base_is_unprotected,
        "state": st.pr.get("state"),
        "isDraft": st.pr.get("isDraft"),
        "mergeable": st.pr.get("mergeable"),
        "mergeStateStatus": st.pr.get("mergeStateStatus"),
        "reviewDecision": st.review_decision,
        "headRefOid": st.head,
        "labels": st.labels,
        "expectedHead": req.expected_head,
        "headMatches": st.head_matches,
        "effectiveRules": st.rules,
        "baseFreshness": freshness,
        "requiredSignatures": signature_result,
        "requiredChecks": st.required_check_status,
        "graphqlAvailable": st.graphql_available,
        "unresolvedThreadCount": None if st.threads is None else len(st.threads),
        "unresolvedThreads": st.threads,
        "threadResolutionProven": st.threads is not None,
        "failingChecks": st.failing,
        "pendingChecks": st.pending,
        "ready": ready,
        "blockers": st.blockers,
        "autoMerge": {"ready": not auto_blockers, "blockers": auto_blockers},
        "aiReviewHolds": ai_review_holds,
        "aiReviewChecks": ai_review_checks,
    }
    if req.unattended is not None:
        report["unattended"] = req.unattended.report()
    return report


__all__ = ["evaluate"]
