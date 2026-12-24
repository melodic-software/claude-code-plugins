from __future__ import annotations

import json
from dataclasses import KW_ONLY, dataclass
from datetime import UTC, datetime
from typing import Any

from babysit_merge_constants import ReviewSettleConfig
from babysit_merge_primitives import _bm
from babysit_review_trigger import ReviewTriggerConfig, has_current_head_review
from babysit_util import dig, is_json_object, json_array


def head_committed_at(repo: str, head_sha: str) -> datetime | None:
    bm = _bm()
    try:
        data = bm.gh_json(["api", f"repos/{repo}/commits/{head_sha}"])
    except (RuntimeError, json.JSONDecodeError):
        return None
    return bm.parse_github_timestamp(
        str(dig(data, "commit", "committer", "date") or "")
    )


def latest_check_activity(status_rollup: Any) -> datetime | None:
    bm = _bm()
    starts = (
        parsed
        for entry in json_array(status_rollup)
        if is_json_object(entry)
        for parsed in [
            bm.parse_github_timestamp(
                str(entry.get("startedAt") or entry.get("createdAt") or "")
            )
        ]
        if parsed is not None
    )
    return max(starts, default=None)


def head_appeared_at(
    repo: str, head_sha: str, status_rollup: Any
) -> tuple[datetime | None, str]:
    server_seen = latest_check_activity(status_rollup)
    if server_seen is not None:
        return server_seen, "check-start"
    return head_committed_at(repo, head_sha), "committer-date"


@dataclass(frozen=True)
class _ReviewSettleRequest:
    repo: str
    head: str | None
    settle: ReviewSettleConfig
    review_evidence: list[dict[str, str]]
    status_rollup: Any
    _: KW_ONLY
    now: datetime | None = None


def evaluate_review_settle(
    *args: Any, **kwargs: Any
) -> tuple[list[str], dict[str, Any]]:
    req = _ReviewSettleRequest(*args, **kwargs)
    bm = _bm()
    reviewers = ", ".join(repr(login) for login in sorted(req.settle.reviewer_logins))
    result: dict[str, Any] = {
        "enabled": True,
        "reviewerLogins": sorted(req.settle.reviewer_logins),
        "settleSeconds": req.settle.settle_seconds,
        "currentHeadReview": False,
        "reviewRecencyFloor": None,
        "headAgeSeconds": None,
        "headAgeSource": None,
        "state": "unknown",
    }
    if not req.head:
        result["state"] = "no-head"
        return [], result

    recency_floor = latest_check_activity(req.status_rollup)
    if recency_floor is not None:
        result["reviewRecencyFloor"] = recency_floor.isoformat()
    if has_current_head_review(
        {},
        req.head,
        req.review_evidence,
        config=ReviewTriggerConfig(reviewer_logins=req.settle.reviewer_logins),
        not_before=recency_floor,
    ):
        result["currentHeadReview"] = True
        result["state"] = "reviewed"
        return [], result

    appeared_at, source = bm.head_appeared_at(req.repo, req.head, req.status_rollup)
    result["headAgeSource"] = source
    if appeared_at is None:
        result["state"] = "head-age-unreadable"
        return [
            "cannot establish when the live head appeared, so whether the "
            f"configured reviewer(s) {reviewers} still owe it a review is "
            "undecidable -- holding rather than merging on an unverifiable "
            "clock; re-run to retry"
        ], result

    age_seconds = int(((req.now or bm.datetime.now(UTC)) - appeared_at).total_seconds())
    result["headAgeSeconds"] = age_seconds
    if age_seconds < req.settle.settle_seconds:
        result["state"] = "settling"
        return [
            f"no review of the live head from {reviewers} and the head is "
            f"{age_seconds}s old by {source} (settle window "
            f"{req.settle.settle_seconds}s) -- a re-review may still be in flight; "
            "wait out the window rather than merging past it"
        ], result

    result["state"] = "settled"
    return [], result


__all__ = [
    "evaluate_review_settle",
    "head_appeared_at",
    "head_committed_at",
    "latest_check_activity",
]
