from __future__ import annotations

import json
from typing import Any, cast
from urllib.parse import quote

from babysit_gh import GraphQLUnavailableError
from babysit_merge_constants import RULES_SECTION, SIGNATURE_REMEDIES
from babysit_merge_primitives import _bm
from babysit_util import dig, is_json_array, is_json_object, json_array, json_object


def unresolved_threads(repo: str, number: int) -> list[dict[str, object]] | None:
    def project(thread: dict[str, Any]) -> dict[str, object]:
        comments = json_array(thread.get("comments"))
        first = json_object(comments[0] if comments else None)
        return {
            "author": dig(first, "author", "login"),
            "path": first.get("path"),
            "url": first.get("url"),
            "isOutdated": thread.get("isOutdated", False),
        }

    try:
        records = _bm().fetch_review_threads(
            repo, number, include_resolved=False, comments_first=1, projection=project
        )
    except GraphQLUnavailableError:
        return None
    return [cast(dict[str, object], record) for record in records]


def repository_default_branch(repo: str) -> str | None:
    bm = _bm()
    cached = (
        bm.run_cache.get(
            bm.merge_policy.DEFAULT_BRANCH_SECTION, repo, bm.run_cache.MAX_AGE
        )
        if bm.SHARE_BASE_READS
        else None
    )
    if isinstance(cached, str) and cached:
        bm.merge_policy.SHARED_DEFAULT_BRANCHES.add(repo)
        return cached
    try:
        data = bm.gh_json(["api", f"repos/{repo}", "--jq", "{name: .default_branch}"])
    except (RuntimeError, json.JSONDecodeError):
        return None
    name = json_object(data).get("name")
    if not name:
        return None
    bm.run_cache.put(bm.merge_policy.DEFAULT_BRANCH_SECTION, repo, str(name))
    return str(name)


def _fold_status_checks_rule(
    params: dict[str, Any],
    summary: dict[str, object],
    required_contexts: set[str],
) -> None:
    rule_contexts = [
        str(c["context"])
        for c in json_array(params.get("required_status_checks"))
        if is_json_object(c) and c.get("context")
    ]
    required_contexts.update(rule_contexts)
    # The strict setting "will not take effect unless at least one status
    # check is enabled" (https://docs.github.com/en/rest/repos/rules).
    if params.get("strict_required_status_checks_policy") is True and rule_contexts:
        summary["requireUpToDate"] = True


def _fold_pull_request_rule(
    params: dict[str, Any], required_reviews: int, require_thread_resolution: bool
) -> tuple[int, bool]:
    if "required_approving_review_count" not in params:
        count = 0
    else:
        raw = params["required_approving_review_count"]
        count = int(raw) if isinstance(raw, int) else 1
    return (
        max(required_reviews, count),
        require_thread_resolution
        or bool(params.get("required_review_thread_resolution", False)),
    )


def _fetch_branch_rules(repo: str, branch: str, *, shared: bool) -> tuple[Any, bool]:
    bm = _bm()
    key = f"{repo}|{branch}"
    rules = (
        bm.run_cache.get(RULES_SECTION, key, bm.run_cache.MAX_AGE)
        if shared and bm.SHARE_BASE_READS
        else None
    )
    cached = is_json_array(rules)
    if not cached:
        rules = bm.gh_json(
            ["api", f"repos/{repo}/rules/branches/{quote(branch, safe='')}"]
        )
        if is_json_array(rules):
            bm.run_cache.put(RULES_SECTION, key, rules)
    return rules, cached


def branch_rules(repo: str, branch: str, *, shared: bool = True) -> dict[str, object]:
    bm = _bm()
    summary: dict[str, object] = {
        "requiredContexts": [],
        "requiredApprovingReviews": 0,
        "requireThreadResolution": False,
        "requireSignatures": False,
        "requireLinearHistory": False,
        "mergeQueueRequired": False,
        "requireUpToDate": False,
    }
    try:
        rules, cached = _fetch_branch_rules(repo, branch, shared=shared)
    except (RuntimeError, json.JSONDecodeError) as exc:
        summary["error"] = f"could not read branch rules: {exc}"
        return summary
    required_contexts: set[str] = set()
    required_reviews = 0
    require_thread_resolution = False
    for rule in rules if is_json_array(rules) else []:
        if not is_json_object(rule):
            continue
        rtype = rule.get("type")
        params = json_object(rule.get("parameters"))
        if rtype == "required_status_checks":
            _fold_status_checks_rule(params, summary, required_contexts)
        elif rtype == "pull_request":
            required_reviews, require_thread_resolution = _fold_pull_request_rule(
                params, required_reviews, require_thread_resolution
            )
        elif rtype == "required_signatures":
            summary["requireSignatures"] = True
        elif rtype == "required_linear_history":
            summary["requireLinearHistory"] = True
        elif rtype == "merge_queue":
            summary["mergeQueueRequired"] = True
    summary["requiredContexts"] = sorted(required_contexts)
    summary["requiredApprovingReviews"] = required_reviews
    summary["requireThreadResolution"] = require_thread_resolution
    if cached:
        bm.SHARED_RULES[branch] = summary
    return summary


def evaluate_required_signatures(
    repo: str, number: int, head: str | None = None
) -> tuple[list[str], dict[str, Any]]:
    record: dict[str, Any] = {"required": True, "checked": False, "unverified": []}
    try:
        commits = _bm().fetch_pull_request_commits(repo, number, head)
    except (RuntimeError, json.JSONDecodeError) as exc:
        return (
            [
                "base branch requires signed commits and commit verification "
                f"could not be read ({exc}) -- held"
            ],
            record,
        )
    record["checked"] = True
    offending = [c for c in commits if not c.get("verified")]
    record["unverified"] = offending
    by_reason: dict[str, list[str]] = {}
    for commit in offending:
        sha = str(commit.get("sha") or "")[:12]
        by_reason.setdefault(str(commit.get("reason") or "unreadable"), []).append(sha)
    blockers = [
        f"base branch requires signed commits; verified:false reason={reason} "
        f"on {', '.join(shas)} -- "
        + SIGNATURE_REMEDIES.get(
            reason, f"GitHub reports verification reason {reason!r}"
        )
        for reason, shas in sorted(by_reason.items())
    ]
    return blockers, record


__all__ = [
    "branch_rules",
    "evaluate_required_signatures",
    "repository_default_branch",
    "unresolved_threads",
]
