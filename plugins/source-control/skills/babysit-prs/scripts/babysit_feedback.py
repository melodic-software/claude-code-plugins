#!/usr/bin/env python3
"""Actor typing and bot/human feedback classification for the babysit engine.

Actor typing is structural first (`__typename`/`is_bot`/`[bot]` suffix); any
login-based fallback comes from caller-supplied configuration and ships empty.
Downgrade heuristics likewise apply only to reviewer logins the caller names.

The authorship / finding / approval primitives live in the shared
`babysit_classify` module (extracted per #534 so every babysit surface agrees);
this module orchestrates them into the snapshot's feedback buckets. The moved
names are re-exported here so existing consumers keep importing them from
`babysit_feedback`.
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from typing import Any

from babysit_classify import (
    AUTOMATION_REVIEW_LOGINS,
    BOT_ERROR_RE,
    DEFAULT_FEEDBACK_CONFIG,
    DEPENDENCY_MANAGER_LOGINS,
    FeedbackConfig,
    actor_kind,
    approval_downgrade,
    author_login,
    body_text,
    has_blocking_severity,
    has_blocking_text,
    is_automation_review_author,
    is_bot,
    is_dependency_author,
    is_self_login,
    normalize_dependency_login_set,
    normalize_login_set,
    normalize_self_logins,
    normalized_bot_login,
    skip_downgrade,
)
from babysit_gh import (
    fetch_issue_comments,
    fetch_unresolved_review_comments,
    rest_hydrate_reviews,
)
from babysit_util import is_json_object, json_array, json_object

__all__ = [
    "AUTOMATION_REVIEW_LOGINS",
    "BOT_ERROR_RE",
    "DEFAULT_FEEDBACK_CONFIG",
    "DEPENDENCY_MANAGER_LOGINS",
    "FeedbackConfig",
    "actor_kind",
    "approval_downgrade",
    "author_login",
    "body_text",
    "collect_feedback",
    "fetch_current_human_stop",
    "has_blocking_severity",
    "has_blocking_text",
    "human_stop_blocks_automation",
    "human_stop_from_feedback",
    "human_stop_state",
    "is_automation_review_author",
    "is_bot",
    "is_dependency_author",
    "is_self_login",
    "item_id",
    "latest_reviews_by_author",
    "normalize_login_set",
    "normalize_self_logins",
    "normalized_bot_login",
    "review_commit_oid",
    "skip_downgrade",
]


def item_id(prefix: str, item: dict[str, Any]) -> str:
    for key in (
        "id",
        "databaseId",
        "fullDatabaseId",
        "url",
        "submittedAt",
        "createdAt",
        "updatedAt",
    ):
        value = item.get(key)
        if value:
            return f"{prefix}:{value}"
    payload = json.dumps(item, sort_keys=True, default=str).encode("utf-8")
    return f"{prefix}:sha256:{hashlib.sha256(payload).hexdigest()}"


def review_commit_oid(review: dict[str, Any]) -> str:
    return str(json_object(review.get("commit")).get("oid") or "")


def latest_reviews_by_author(
    pr: dict[str, Any], *, decisive_only: bool = False
) -> list[dict[str, Any]]:
    """Return one latest review per actor, preferring the richer full review.

    With `decisive_only`, only formal review decisions (APPROVED,
    CHANGES_REQUESTED, DISMISSED) participate: COMMENTED reviews are feedback,
    not a superseding decision, so a human changes request remains active
    until that actor approves or GitHub reports the review as dismissed.
    Without it, only PENDING reviews are excluded.
    """
    decisive_states = {"APPROVED", "CHANGES_REQUESTED", "DISMISSED"}
    latest: dict[str, tuple[tuple[str, bool, bool], dict[str, Any]]] = {}
    anonymous: list[dict[str, Any]] = []
    for collection in (
        json_array(pr.get("latestReviews")),
        json_array(pr.get("reviews")),
    ):
        for review in collection:
            if not is_json_object(review):
                continue
            state = str(review.get("state") or "").upper()
            if decisive_only:
                if state not in decisive_states:
                    continue
            elif state == "PENDING":
                continue
            login = author_login(review).casefold()
            if not login:
                anonymous.append(review)
                continue
            rank = (
                str(review.get("submittedAt") or ""),
                bool(review.get("id") or review.get("databaseId")),
                bool(review_commit_oid(review)),
            )
            if login not in latest or rank > latest[login][0]:
                latest[login] = (rank, review)
    return [entry[1] for entry in latest.values()] + anonymous


@dataclass(frozen=True)
class _BotFeedbackContext:
    current_head: str
    dispositions: dict[str, Any]
    approval_downgrade_logins: frozenset[str]
    skip_downgrade_logins: frozenset[str]
    automation_review_logins: frozenset[str] = AUTOMATION_REVIEW_LOGINS


def _human_feedback_bucket(state: str, prefix: str, text: str) -> str:
    if state in {"APPROVED", "DISMISSED"}:
        return "ignored"
    if (
        prefix == "inlineReview"
        or state == "CHANGES_REQUESTED"
        or has_blocking_text(text)
    ):
        return "human_blocking"
    return "human"


def _bot_feedback_bucket(
    item: dict[str, Any],
    record: dict[str, str],
    text: str,
    ctx: _BotFeedbackContext,
) -> str:
    state = record["state"]
    if state == "CHANGES_REQUESTED":
        return "blocking"
    if state in {"APPROVED", "DISMISSED"}:
        return "ignored"
    author = author_login(item)
    if has_blocking_text(text) or has_blocking_severity(
        text,
        author=author,
        automation_review_logins=ctx.automation_review_logins,
    ):
        disposition = json_object(ctx.dispositions.get(record["id"]))
        disposition_applies = (
            bool(ctx.current_head) and disposition.get("head_sha") == ctx.current_head
        )
        if disposition_applies:
            record["disposed_reason"] = str(disposition.get("reason") or "")
            return "material"
        if approval_downgrade(
            text,
            author=author,
            automation_review_logins=ctx.automation_review_logins,
        ):
            record["downgrade"] = "approval_verdict"
            if normalized_bot_login(item) in ctx.approval_downgrade_logins:
                return "material"
            return "ignored"
        if normalized_bot_login(item) in ctx.skip_downgrade_logins and skip_downgrade(
            text
        ):
            record["downgrade"] = "review_skip"
            return "material"
        return "blocking"
    if BOT_ERROR_RE.search(text):
        return "material"
    return "ignored"


def collect_feedback(
    pr: dict[str, Any],
    inline_comments: list[dict[str, Any]] | None = None,
    dispositions: dict[str, Any] | None = None,
    config: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG,
) -> dict[str, list[dict[str, str]]]:
    bot_ctx = _BotFeedbackContext(
        current_head=str(pr.get("headRefOid") or ""),
        dispositions=dispositions or {},
        approval_downgrade_logins=normalize_login_set(config.approval_downgrade_logins),
        skip_downgrade_logins=normalize_login_set(config.skip_downgrade_logins),
        automation_review_logins=normalize_dependency_login_set(
            config.automation_review_logins
        ),
    )
    buckets: dict[str, list[dict[str, str]]] = {
        "blocking": [],
        "material": [],
        "human_blocking": [],
        "human": [],
        "ignored": [],
    }

    sources: list[tuple[str, dict[str, Any]]] = [
        ("comment", comment)
        for comment in json_array(pr.get("comments"))
        if is_json_object(comment)
    ]
    sources.extend(("review", review) for review in latest_reviews_by_author(pr))
    sources.extend(
        ("review", review)
        for review in latest_reviews_by_author(pr, decisive_only=True)
    )
    sources.extend(
        ("inlineReview", comment)
        for comment in inline_comments or []
        if is_json_object(comment)
    )

    seen_ids: set[str] = set()
    for prefix, item in sources:
        fid = item_id(prefix, item)
        if fid in seen_ids:
            continue
        seen_ids.add(fid)
        login = author_login(item)
        kind = actor_kind(item, config)
        text = body_text(item)
        preview = " ".join(text.split())[:180]
        state = str(item.get("state") or "").upper()
        record = {
            "id": fid,
            "author": login,
            "actor_type": kind,
            "kind": prefix,
            "path": str(item.get("path") or ""),
            "state": state,
            "preview": preview,
        }
        bucket = (
            _human_feedback_bucket(state, prefix, text)
            if kind != "bot"
            else _bot_feedback_bucket(item, record, text, bot_ctx)
        )
        buckets[bucket].append(record)
    return buckets


def human_stop_from_feedback(
    feedback: dict[str, list[dict[str, str]]],
    normalized_self: frozenset[str] = frozenset(),
) -> dict[str, Any]:
    """The human-stop record derived from an already-bucketed feedback split.

    The single definition of that record. `human_stop_state` below reaches it by
    collecting the feedback first; the snapshot classifier
    (`babysit_delta.classify_pr`) has already collected the same feedback and
    calls this directly rather than restating the four fields. The two must
    agree field for field: `human_stop_blocks_automation` branches on
    `external_required` being PRESENT, so a field added on one side alone would
    silently change which automation halts.

    `normalized_self` is already casefolded (`normalize_self_logins`); it
    defaults empty so an unconfigured caller keeps every human blocker external.
    """
    human_blocking = feedback["human_blocking"]
    return {
        "required": bool(human_blocking),
        "external_required": any(
            not is_self_login(item.get("author"), normalized_self)
            for item in human_blocking
        ),
        "human_changes_requested": any(
            item.get("kind") == "review" and item.get("state") == "CHANGES_REQUESTED"
            for item in human_blocking
        ),
        "human_blocking_count": len(human_blocking),
    }


def human_stop_state(
    pr: dict[str, Any],
    inline_comments: list[dict[str, Any]] | None,
    config: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG,
    *,
    self_logins: frozenset[str] | None = None,
) -> dict[str, Any]:
    feedback = collect_feedback(pr, inline_comments, config=config)
    return human_stop_from_feedback(feedback, normalize_self_logins(self_logins))


def fetch_current_human_stop(
    repo: str,
    number: int,
    pr: dict[str, Any],
    config: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG,
    *,
    self_logins: frozenset[str] | None = None,
) -> dict[str, Any]:
    hydrated = dict(pr)
    hydrated["comments"] = fetch_issue_comments(repo, number)
    rest_hydrate_reviews(hydrated, repo, number)
    inline_comments = fetch_unresolved_review_comments(repo, number)
    return human_stop_state(hydrated, inline_comments, config, self_logins=self_logins)


def human_stop_blocks_automation(human_stop: dict[str, Any]) -> bool:
    """Return whether automation (refresh, review trigger) must halt.

    Prefer `external_required` when present (#902): self-authored lane replies
    stay in `required` for merge/triage but must not block freshness refresh.
    """
    if "external_required" in human_stop:
        return bool(human_stop.get("external_required"))
    return bool(human_stop.get("required"))
