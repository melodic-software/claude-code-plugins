from __future__ import annotations

import importlib
import json
import sys
from dataclasses import dataclass
from types import ModuleType
from typing import Any

from babysit_classify import (
    DEFAULT_FEEDBACK_CONFIG,
    NON_APPROVAL_RE,
    SEVERITY_BADGE_RE,
    SEVERITY_PLAIN_RE,
    FeedbackConfig,
    actor_kind,
    has_blocking_severity,
    has_blocking_text,
    is_bot,
    normalize_login_set,
)
from babysit_feedback import latest_reviews_by_author
from babysit_gh import normalized_rest_author
from babysit_merge_constants import (
    DECISION_DEFAULT_MARKER_RE,
    DECISION_REVOKE_RE,
    RATIFICATION_SIGNAL_RE,
    RATIFYING_ASSOCIATIONS,
    AutopilotMergeTierConfig,
)
from babysit_util import dig, is_json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def approval_reports_blocking(body: str) -> bool:
    return (
        has_blocking_severity(body)
        or bool(SEVERITY_BADGE_RE.search(body))
        or bool(SEVERITY_PLAIN_RE.search(body))
    )


def find_distinct_bot_approval(
    reviews: list[dict[str, Any]],
    author_login: str | None,
    head: str | None,
    approver_bot_logins: frozenset[str],
) -> dict[str, Any] | None:
    author_norm = normalize_login_set([author_login] if author_login else [])
    approver_norm = normalize_login_set(approver_bot_logins)
    match: dict[str, Any] | None = None
    for review in reviews:
        if str(review.get("state") or "") != "APPROVED":
            continue
        review_author = review.get("author")
        if is_json_object(review_author):
            login = review_author.get("login")
            typename = review_author.get("__typename")
        else:
            login, typename = review_author, None
        login_norm = normalize_login_set([login])
        if login_norm & author_norm:
            continue
        if not is_bot(login, typename, approver_bot_logins):
            continue
        if not (login_norm & approver_norm):
            continue
        commit_oid = dig(review, "commit", "oid")
        if not (head and commit_oid and str(commit_oid) == str(head)):
            continue
        match = review
    return match


def _decision_default_ratified(
    comments: list[dict[str, Any]],
    marker_ts: str,
    config: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG,
) -> bool:
    latest_ratify = ""
    latest_revoke = ""
    for comment in comments:
        created_at = str(comment.get("createdAt") or "")
        if created_at <= marker_ts:
            continue
        if actor_kind(comment, config) != "human":
            continue
        association = str(comment.get("authorAssociation") or "").upper()
        if association not in RATIFYING_ASSOCIATIONS:
            continue
        body = str(comment.get("body") or "")
        if NON_APPROVAL_RE.search(body) or DECISION_REVOKE_RE.search(body):
            latest_revoke = max(latest_revoke, created_at)
        elif RATIFICATION_SIGNAL_RE.search(body):
            latest_ratify = max(latest_ratify, created_at)
    return bool(latest_ratify) and latest_ratify > latest_revoke


def _ref_repo(ref: dict[str, Any]) -> str | None:
    name = dig(ref, "repository", "name")
    login = dig(ref, "repository", "owner", "login")
    return f"{login}/{name}" if login and name else None


def evaluate_decision_default_veto(
    repo: str,
    closing_issues: list[Any],
    config: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG,
) -> tuple[list[str], list[str]]:
    bm = _bm()
    blockers: list[str] = []
    held: list[str] = []
    for ref in closing_issues:
        number: Any
        if is_json_object(ref):
            number = ref.get("number")
            issue_repo = _ref_repo(ref) or repo
        else:
            number = ref
            issue_repo = repo
        try:
            issue_number = int(number)
        except (TypeError, ValueError):
            continue
        target = f"{issue_repo}#{issue_number}"
        try:
            comments = bm.fetch_issue_comments(issue_repo, issue_number)
        except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
            blockers.append(
                f"could not verify the decision-default veto on {target} "
                f"({type(exc).__name__}) -- holding for the human merge-ready list"
            )
            held.append(target)
            continue
        marker_timestamps = [
            str(c.get("createdAt") or "")
            for c in comments
            if is_json_object(c)
            and DECISION_DEFAULT_MARKER_RE.search(str(c.get("body") or ""))
        ]
        if not marker_timestamps:
            continue
        if _decision_default_ratified(comments, max(marker_timestamps), config):
            continue
        blockers.append(
            f"linked issue {target} carries an unratified 'Decision defaulted' "
            "marker -- a maintainer must ratify or veto before an autopilot merge"
        )
        held.append(target)
    return blockers, held


def _human_comments(
    repo: str,
    number: int,
    reviews: list[dict[str, Any]],
    review_comments: list[dict[str, Any]] | None,
    actor_config: FeedbackConfig,
) -> list[tuple[str, str]]:
    bm = _bm()
    corpus: list[dict[str, Any]] = list(bm.fetch_issue_comments(repo, number))
    corpus.extend(reviews)
    if review_comments is None:
        review_comments = bm.fetch_pull_request_review_comments(repo, number)
    corpus.extend(
        {
            "author": normalized_rest_author(row),
            "body": row.get("body"),
            "createdAt": row.get("created_at"),
            "authorAssociation": row.get("author_association"),
        }
        for row in review_comments
    )
    found = []
    for item in corpus:
        if actor_kind(item, actor_config) != "human":
            continue
        login = item.get("author")
        login = login.get("login") if is_json_object(login) else login
        found.append((str(login or "unknown"), str(item.get("body") or "")))
    return found


def human_blocking_logins(
    repo: str,
    number: int,
    reviews: list[dict[str, Any]],
    review_comments: list[dict[str, Any]] | None,
    actor_config: FeedbackConfig,
) -> list[str]:
    return sorted(
        {
            login
            for login, body in _human_comments(
                repo, number, reviews, review_comments, actor_config
            )
            if has_blocking_text(body) or has_blocking_severity(body)
        }
    )


@dataclass(frozen=True)
class _AutopilotTierRequest:
    repo: str
    number: int
    head: str | None
    author_login: str | None
    labels: list[Any]
    closing_issues: list[Any]
    tier: AutopilotMergeTierConfig
    reviews: list[dict[str, Any]] | None = None
    review_comments: list[dict[str, Any]] | None = None


def evaluate_autopilot_tier(
    *args: Any, **kwargs: Any
) -> tuple[list[str], dict[str, Any]]:
    req = _AutopilotTierRequest(*args, **kwargs)
    bm = _bm()
    blockers: list[str] = []

    issue_linked = bool(req.closing_issues)
    if not issue_linked:
        blockers.append(
            "not issue-linked -- no closing-issue reference (autopilot merge tier)"
        )

    label_names = {str(name).casefold() for name in req.labels if name}
    blocking_labels = sorted(
        label for label in req.tier.block_labels if label.casefold() in label_names
    )
    if blocking_labels:
        blockers.append(
            "blocked by label(s) " + ", ".join(repr(b) for b in blocking_labels)
        )

    lane_authored = bool(
        normalize_login_set([req.author_login] if req.author_login else [])
        & normalize_login_set(req.tier.lane_logins)
    )
    if not lane_authored:
        blockers.append(
            f"author {req.author_login!r} is not a configured pipeline lane "
            "(autopilot merge tier requires a lane-authored PR)"
        )

    reviews = (
        bm.fetch_pull_request_reviews(req.repo, req.number)
        if req.reviews is None
        else req.reviews
    )
    decisive_reviews = latest_reviews_by_author(
        {"reviews": reviews}, decisive_only=True
    )
    approval = find_distinct_bot_approval(
        decisive_reviews, req.author_login, req.head, req.tier.approver_bot_logins
    )
    if approval is not None and approval_reports_blocking(
        str(approval.get("body") or "")
    ):
        blockers.append(
            "distinct-bot approving review reports blocking findings in its body "
            "(CRITICAL/IMPORTANT or a P0-P3 severity marker) -- an "
            "approve-with-blocking-findings verdict is not a clean tier approval, "
            "so it is treated as no approval"
        )
        approval = None
    elif approval is None:
        blockers.append(
            "no distinct-bot approving review on the live head "
            "(need author != approver via bot identity, approval unchanged since head)"
        )

    human_blocking = human_blocking_logins(
        req.repo,
        req.number,
        reviews,
        req.review_comments,
        req.tier.automation_actor_config,
    )
    if human_blocking:
        blockers.append(
            "human blocking comment(s) from "
            + ", ".join(human_blocking)
            + " -- resolve before an autopilot merge"
        )

    veto_blockers, decision_default_held = evaluate_decision_default_veto(
        req.repo, req.closing_issues, req.tier.automation_actor_config
    )
    blockers.extend(veto_blockers)

    tier_result = {
        "enabled": True,
        "issueLinked": issue_linked,
        "closingIssues": [
            c.get("number") if is_json_object(c) else c for c in req.closing_issues
        ],
        "laneAuthored": lane_authored,
        "blockingLabels": blocking_labels,
        "distinctBotApproval": (
            {
                "author": dig(approval, "author", "login"),
                "commit": dig(approval, "commit", "oid"),
            }
            if approval
            else None
        ),
        "humanBlockingComments": human_blocking,
        "decisionDefaultHeldIssues": decision_default_held,
    }
    return blockers, tier_result


__all__ = [
    "_decision_default_ratified",
    "_human_comments",
    "_ref_repo",
    "approval_reports_blocking",
    "evaluate_autopilot_tier",
    "evaluate_decision_default_veto",
    "find_distinct_bot_approval",
    "human_blocking_logins",
]
