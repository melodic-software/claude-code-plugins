#!/usr/bin/env python3
"""Post one state-guarded review-trigger comment for a PR head SHA."""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, cast

import babysit_repo_config as repo_policy
from babysit_delta import compute_branch_freshness, head_repository_scope
from babysit_feedback import fetch_current_human_stop, human_stop_blocks_automation
from babysit_gh import (
    fetch_paginated_api,
    gh_json,
    parse_repo_number,
    view_pr,
)
from babysit_review_trigger import (
    ReviewTriggerConfig,
    fetch_reaction_signals,
    fetch_review_evidence,
    has_current_head_review,
    resolve_associated_reactions,
    trigger_regex,
)
from babysit_state import write_state
from babysit_util import (
    configure_stdio,
    is_json_object,
    json_object,
    parse_csv_set,
    parse_timestamp,
)
from guarded_mutation import (
    add_head_pin_arguments,
    add_worker_arguments,
    begin_guarded_mutation,
    require_worker_lease,
    run_under_state_lock,
)


def build_trigger_config(args: argparse.Namespace, repo: str) -> ReviewTriggerConfig:
    """The trigger config for one repository.

    The phrase and reviewer logins are `userConfig`-only: the flags are their
    only source, and a repository's own declaration of either is ignored, so the
    posted comment text is never repository-chosen. The repository config is
    still resolved, so an unreadable one raises `RepoConfigError` and the run
    refuses before it opens any state.
    """
    effective = repo_policy.resolve(repo, repo_policy.fallback_from_args(args))
    return ReviewTriggerConfig(
        trigger_phrase=effective.review_trigger_phrase or "",
        reviewer_logins=effective.review_bot_logins or frozenset(),
        extra_bot_logins=frozenset(
            parse_csv_set(getattr(args, "extra_bot_logins", None))
        ),
    )


def allowed_owners_from_policy(policy: dict[str, Any]) -> frozenset[str]:
    """Rebuild the owner allowlist the snapshot already blessed for this PR.

    The snapshot computed and stored `mutation_policy` under the configured
    watched-owner set, and this run only reaches the live re-check after the
    stored policy proved the base repository review-trigger-allowed -- so the
    base and head owners it recorded were both inside that set. Re-deriving
    `head_repository_scope` on the LIVE PR against exactly those two owners
    re-checks archived-status and ownership drift without re-importing any
    ambient owner configuration; deriving the allowlist from the live PR's own
    owners instead would make it trivially true and detect no drift at all.
    """
    owners = {str(policy.get(key) or "") for key in ("base_owner", "head_owner")}
    return frozenset(owner for owner in owners if owner)


@dataclass(frozen=True)
class CandidateContext:
    config: ReviewTriggerConfig
    allowed_owners: frozenset[str]
    review_trigger: dict[str, Any]


@dataclass(frozen=True)
class ReviewStateTarget:
    state_path: Path
    state: dict[str, Any]
    key: str
    pr_state: dict[str, Any]
    head_sha: str


def validate_current_candidate(
    repo: str,
    number: int,
    expected_head_sha: str,
    context: CandidateContext,
) -> dict[str, Any]:
    config = context.config
    allowed_owners = context.allowed_owners
    review_trigger = context.review_trigger
    current = view_pr(repo, number)
    if str(current.get("state") or "").upper() != "OPEN":
        raise RuntimeError("PR is no longer open")
    if not head_repository_scope(current, allowed_owners)["review_trigger_allowed"]:
        raise RuntimeError(
            "PR base repository is outside the configured owners or archived"
        )
    if current.get("headRefOid") != expected_head_sha:
        raise RuntimeError("PR head changed after the snapshot")
    merge_state = str(current.get("mergeStateStatus") or "").upper()
    mergeable = str(current.get("mergeable") or "").upper()
    behind = compute_branch_freshness(current)["state"] == "behind"
    if (
        current.get("isDraft")
        or behind
        or merge_state in {"", "BEHIND", "DIRTY", "DRAFT", "UNKNOWN"}
        or mergeable == "CONFLICTING"
    ):
        if mergeable == "CONFLICTING":
            reason = "CONFLICTING"
        elif behind:
            reason = "BEHIND"
        else:
            reason = merge_state
        raise RuntimeError(
            f"PR is not a stable fresh review candidate: {reason or 'UNKNOWN'}"
        )
    review_evidence = fetch_review_evidence(repo, number, config=config)
    reaction_signals = fetch_reaction_signals(repo, number, current, config)
    associated_reactions = resolve_associated_reactions(
        reaction_signals, expected_head_sha, review_trigger
    )
    human_stop = fetch_current_human_stop(repo, number, current)
    if human_stop_blocks_automation(human_stop):
        raise RuntimeError(
            "human review stop is active; refusing to post a review trigger"
        )
    if has_current_head_review(
        current, expected_head_sha, review_evidence, config=config
    ):
        raise RuntimeError(
            "a current-head review already exists; refusing to post another review trigger"
        )
    if associated_reactions:
        raise RuntimeError(
            "reviewer reaction signal is present but cannot prove current-head "
            "completion; refusing to post another review trigger"
        )
    return current


def existing_trigger(
    repo: str,
    number: int,
    recognizer: re.Pattern[str],
    known_comment_ids: set[str] | None = None,
) -> dict[str, Any] | None:
    comments = fetch_paginated_api(
        f"repos/{repo}/issues/{number}/comments?per_page=100", "PR issue comments"
    )
    known = known_comment_ids or set()
    for comment in comments:
        if (
            recognizer.fullmatch(str(comment.get("body") or ""))
            and str(comment.get("id")) not in known
        ):
            return comment
    return None


def record_request(
    target: ReviewStateTarget,
    comment: dict[str, Any],
) -> dict[str, Any]:
    state_path = target.state_path
    state = target.state
    key = target.key
    pr_state = target.pr_state
    head_sha = target.head_sha
    review_trigger = json_object(pr_state.get("review_trigger"))
    requested_at = str(comment.get("created_at") or datetime.now(UTC).isoformat())
    confirmed_at = datetime.now(UTC).isoformat()
    history = json_object(review_trigger.get("request_history"))
    history[head_sha] = {
        "comment_id": comment.get("id"),
        "requested_at": requested_at,
    }
    attempt_history = json_object(review_trigger.get("request_attempt_history"))
    attempt_history[head_sha] = {
        "status": "confirmed",
        "attempted_at": str(review_trigger.get("request_attempted_at") or confirmed_at),
        "confirmed_at": confirmed_at,
        "comment_id": comment.get("id"),
    }
    review_trigger.update(
        {
            "state": "requested",
            "request_eligible": False,
            "requested_head_sha": head_sha,
            "request_attempt_head_sha": head_sha,
            "request_attempted_at": str(
                review_trigger.get("request_attempted_at") or requested_at
            ),
            "request_attempt_status": "confirmed",
            "request_attempt_error": "",
            "request_history": history,
            "request_attempt_history": attempt_history,
            "request_comment_id": comment.get("id"),
            "requested_at": requested_at,
        }
    )
    pr_state["review_trigger"] = review_trigger
    ledger_entry = cast(
        dict[str, Any], state.setdefault("mutation_ledger", {}).setdefault(key, {})
    )
    ledger_entry["review_request_history"] = history
    ledger_entry["review_attempt_history"] = attempt_history
    state["updated_at"] = confirmed_at
    write_state(state_path, state)
    return review_trigger


def record_attempt_problem(
    target: ReviewStateTarget,
    error: str,
    created_comment: dict[str, Any] | None = None,
    found_trigger: dict[str, Any] | None = None,
) -> None:
    state_path = target.state_path
    state = target.state
    key = target.key
    pr_state = target.pr_state
    head_sha = target.head_sha
    recorded_at = datetime.now(UTC).isoformat()
    review_trigger = json_object(pr_state.get("review_trigger"))
    attempt_history = json_object(review_trigger.get("request_attempt_history"))
    attempt = json_object(attempt_history.get(head_sha))
    attempt.update(
        {
            "status": "ambiguous",
            "recorded_at": recorded_at,
            "error": error,
        }
    )
    if created_comment:
        attempt["comment_id"] = created_comment.get("id")
        attempt["comment_url"] = created_comment.get("html_url")
    if found_trigger:
        attempt["found_trigger_id"] = found_trigger.get("id")
        attempt["found_trigger_url"] = found_trigger.get("html_url")
    attempt_history[head_sha] = attempt
    review_trigger.update(
        {
            "state": "request_ambiguous",
            "request_eligible": False,
            "request_attempt_head_sha": head_sha,
            "request_attempt_status": "ambiguous",
            "request_attempt_error": error,
            "request_attempt_history": attempt_history,
        }
    )
    pr_state["review_trigger"] = review_trigger
    ledger_entry = cast(
        dict[str, Any], state.setdefault("mutation_ledger", {}).setdefault(key, {})
    )
    ledger_entry["review_attempt_history"] = attempt_history
    state["updated_at"] = recorded_at
    write_state(state_path, state)


def _validate_trigger_preconditions(
    pr_state: dict[str, Any],
    ledger_entry: dict[str, Any],
    expected_head_sha: str,
) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any]]:
    review_trigger = json_object(pr_state.get("review_trigger"))
    request_history = json_object(review_trigger.get("request_history"))
    request_history.update(json_object(ledger_entry.get("review_request_history")))
    attempt_history = json_object(review_trigger.get("request_attempt_history"))
    attempt_history.update(json_object(ledger_entry.get("review_attempt_history")))
    review_trigger["request_history"] = request_history
    review_trigger["request_attempt_history"] = attempt_history
    pr_state["review_trigger"] = review_trigger
    if expected_head_sha in request_history:
        raise RuntimeError("a review was already requested for this head SHA")
    prior_attempt = attempt_history.get(expected_head_sha)
    if (
        is_json_object(prior_attempt)
        and prior_attempt.get("status") == "requesting"
        and prior_attempt.get("comment_id") is None
    ):
        raise RuntimeError(
            "a review request attempt is still 'requesting' with no recorded comment; the process may have stopped mid-flight, so inspect durable state before any manual clear"
        )
    if prior_attempt is not None:
        raise RuntimeError("a review was already attempted for this head SHA")
    if review_trigger.get("requested_head_sha") == expected_head_sha:
        raise RuntimeError("a review was already requested for this head SHA")
    if review_trigger.get("request_attempt_head_sha") == expected_head_sha:
        raise RuntimeError("a review was already attempted for this head SHA")
    if not review_trigger.get("request_eligible"):
        raise RuntimeError(
            "snapshot state has not passed the review request observation gate"
        )
    first_seen = parse_timestamp(review_trigger.get("missing_first_seen_at"))
    last_seen = parse_timestamp(review_trigger.get("missing_last_seen_at"))
    if (
        review_trigger.get("missing_head_sha") != expected_head_sha
        or int(review_trigger.get("missing_observations") or 0) < 2
        or first_seen is None
        or last_seen is None
        or (last_seen - first_seen).total_seconds() < 180
    ):
        raise RuntimeError("durable review observation evidence is incomplete")
    branch_history = json_object(pr_state.get("branch_refresh_history"))
    ledger_branch_history = json_object(ledger_entry.get("branch_refresh_history"))
    if (
        expected_head_sha in branch_history
        or expected_head_sha in ledger_branch_history
    ):
        raise RuntimeError("current head has a branch-refresh attempt")
    return review_trigger, request_history, attempt_history


def _verify_post_trigger_state(
    repo_number: tuple[str, int],
    comment: dict[str, Any],
    candidate_context: CandidateContext,
    state_target: ReviewStateTarget,
    known_comment_ids: set[str],
) -> None:
    repo, number = repo_number
    expected_head_sha = state_target.head_sha
    recognizer = trigger_regex(candidate_context.config.trigger_phrase)
    assert_recognizer = recognizer
    if assert_recognizer is None:
        raise RuntimeError("a non-empty review trigger phrase is required")
    try:
        after = view_pr(repo, number)
    except Exception as exc:
        error = f"unable to verify PR head after posting: {exc}"
        record_attempt_problem(state_target, error, created_comment=comment)
        raise RuntimeError(error) from exc
    after_head = str(after.get("headRefOid") or "")
    after_state = str(after.get("state") or "").upper()
    if after_head != expected_head_sha or after_state != "OPEN":
        error = (
            "PR changed while posting the review request: "
            f"state={after_state or 'UNKNOWN'} head={after_head or 'UNKNOWN'}"
        )
        record_attempt_problem(state_target, error, created_comment=comment)
        raise RuntimeError(error)
    post_known_comment_ids = {*known_comment_ids, str(comment["id"])}
    try:
        concurrent_trigger = existing_trigger(
            repo, number, assert_recognizer, post_known_comment_ids
        )
        post_reactions = fetch_reaction_signals(
            repo, number, after, candidate_context.config
        )
    except Exception as exc:
        error = f"unable to verify trigger uniqueness after posting: {exc}"
        record_attempt_problem(state_target, error, created_comment=comment)
        raise RuntimeError(error) from exc
    unexpected_reactions = [
        signal
        for signal in resolve_associated_reactions(
            post_reactions, expected_head_sha, candidate_context.review_trigger
        )
        if not (
            signal.get("scope") == "trigger_comment"
            and str(signal.get("comment_id") or "") == str(comment["id"])
        )
    ]
    if concurrent_trigger or unexpected_reactions:
        details: list[str] = []
        if concurrent_trigger:
            details.append(f"concurrent trigger comment {concurrent_trigger.get('id')}")
        if unexpected_reactions:
            details.append("unexpected reviewer reaction signal")
        error = "trigger uniqueness became ambiguous after posting: " + ", ".join(
            details
        )
        record_attempt_problem(
            state_target,
            error,
            created_comment=comment,
            found_trigger=concurrent_trigger,
        )
        raise RuntimeError(error)


def _post_review_trigger_comment(
    args: argparse.Namespace,
    state_dir: Path,
    repo_number: tuple[str, int],
    candidate_context: CandidateContext,
    state_target: ReviewStateTarget,
) -> dict[str, Any]:
    repo, number = repo_number
    expected_head_sha = state_target.head_sha
    review_trigger = candidate_context.review_trigger
    request_history = json_object(review_trigger.get("request_history"))
    attempt_history = json_object(review_trigger.get("request_attempt_history"))
    known_comment_ids = {
        str(entry.get("comment_id"))
        for entry in (*request_history.values(), *attempt_history.values())
        if is_json_object(entry) and entry.get("comment_id") is not None
    }
    if review_trigger.get("request_comment_id") is not None:
        known_comment_ids.add(str(review_trigger["request_comment_id"]))
    recognizer = trigger_regex(candidate_context.config.trigger_phrase)
    if recognizer is None:
        raise RuntimeError("a non-empty review trigger phrase is required")
    try:
        require_worker_lease(args, state_dir, repo, number)
        validate_current_candidate(repo, number, expected_head_sha, candidate_context)
        late_trigger = existing_trigger(repo, number, recognizer, known_comment_ids)
    except Exception as exc:
        record_attempt_problem(state_target, str(exc))
        raise
    if late_trigger:
        error = "found a new unattributed review trigger immediately before posting"
        record_attempt_problem(state_target, error, found_trigger=late_trigger)
        raise RuntimeError(error)
    try:
        require_worker_lease(args, state_dir, repo, number, renew=True)
        comment = gh_json(
            [
                "api",
                f"repos/{repo}/issues/{number}/comments",
                "--method",
                "POST",
                "-f",
                f"body={candidate_context.config.trigger_phrase}",
            ]
        )
    except Exception as exc:
        record_attempt_problem(state_target, str(exc))
        raise
    if not is_json_object(comment) or not comment.get("id"):
        error = "GitHub did not return the created trigger comment"
        record_attempt_problem(state_target, error)
        raise RuntimeError(error)
    _verify_post_trigger_state(
        repo_number, comment, candidate_context, state_target, known_comment_ids
    )
    return comment


def run_locked(
    args: argparse.Namespace, state_dir: Path, state_path: Path
) -> dict[str, object]:
    target_repo, _ = parse_repo_number(args.pr)
    config = build_trigger_config(args, target_repo)
    recognizer = trigger_regex(config.trigger_phrase)
    if recognizer is None:
        raise RuntimeError("a non-empty review trigger phrase is required")
    opened = begin_guarded_mutation(args, state_dir, state_path)
    repo, number, key, state, pr_state, expected_head_sha = opened
    mutation_policy = json_object(pr_state.get("mutation_policy"))
    if not mutation_policy.get("review_trigger_allowed"):
        raise RuntimeError(
            "snapshot base repository is outside configured owners or archived"
        )
    if human_stop_blocks_automation(json_object(pr_state.get("human_stop"))):
        raise RuntimeError("snapshot has an active human review stop")
    allowed_owners = allowed_owners_from_policy(mutation_policy)

    ledger_entry = cast(
        dict[str, Any], state.setdefault("mutation_ledger", {}).setdefault(key, {})
    )
    review_trigger, request_history, attempt_history = _validate_trigger_preconditions(
        pr_state, ledger_entry, expected_head_sha
    )
    candidate_context = CandidateContext(config, allowed_owners, review_trigger)
    state_target = ReviewStateTarget(
        state_path, state, key, pr_state, expected_head_sha
    )
    validate_current_candidate(repo, number, expected_head_sha, candidate_context)

    known_comment_ids = {
        str(entry.get("comment_id"))
        for entry in (*request_history.values(), *attempt_history.values())
        if is_json_object(entry) and entry.get("comment_id") is not None
    }
    if review_trigger.get("request_comment_id") is not None:
        known_comment_ids.add(str(review_trigger["request_comment_id"]))
    found = existing_trigger(repo, number, recognizer, known_comment_ids)
    result: dict[str, object] = {
        "key": key,
        "expected_head_sha": expected_head_sha,
        "apply": args.apply,
        "eligible": True,
        "existing_trigger": bool(found),
    }
    if found:
        raise RuntimeError(
            "found a review trigger that durable state cannot attribute to a head SHA"
        )
    if not args.apply:
        return result

    attempted_at = datetime.now(UTC).isoformat()
    attempt_history[expected_head_sha] = {
        "status": "requesting",
        "attempted_at": attempted_at,
    }
    review_trigger.update(
        {
            "state": "requesting",
            "request_eligible": False,
            "request_attempt_head_sha": expected_head_sha,
            "request_attempted_at": attempted_at,
            "request_attempt_status": "requesting",
            "request_attempt_error": "",
            "request_attempt_history": attempt_history,
        }
    )
    ledger_entry["review_request_history"] = request_history
    ledger_entry["review_attempt_history"] = attempt_history
    state["updated_at"] = attempted_at
    write_state(state_path, state)

    comment = _post_review_trigger_comment(
        args, state_dir, (repo, number), candidate_context, state_target
    )
    record_request(state_target, comment)
    result.update(
        {
            "requested": True,
            "comment_id": comment.get("id"),
            "url": comment.get("html_url"),
        }
    )
    return result


def main() -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    add_head_pin_arguments(parser)
    add_worker_arguments(parser, "post the exact one-shot review request")
    parser.add_argument(
        "--trigger-phrase",
        required=True,
        help=(
            "Exact review-trigger comment body to post and recognize. Required: "
            "the CLI is inert without it. It is userConfig-only; a repository's "
            "own declaration is ignored."
        ),
    )
    parser.add_argument(
        "--review-bot-logins",
        default=None,
        help=(
            "Comma-separated reviewer-bot logins whose reviews and reactions "
            "count as engagement (structural bot detection is primary)."
        ),
    )
    parser.add_argument(
        "--extra-bot-logins",
        default=None,
        help=(
            "Comma-separated automation logins GitHub misreports as users, so "
            "a reviewer among them still counts as engagement."
        ),
    )
    args = parser.parse_args()
    if not (args.trigger_phrase or "").strip():
        parser.error("--trigger-phrase must not be empty")
    try:
        print(
            json.dumps(run_under_state_lock(args, run_locked), indent=2, sort_keys=True)
        )
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
