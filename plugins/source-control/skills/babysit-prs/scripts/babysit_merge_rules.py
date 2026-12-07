"""Branch rules, unresolved threads, default branch, and required signature checks."""

from __future__ import annotations

import importlib
import json
import sys
from types import ModuleType
from typing import Any, cast
from urllib.parse import quote

from babysit_gh import GraphQLUnavailableError
from babysit_merge_constants import RULES_SECTION, SIGNATURE_REMEDIES
from babysit_util import dig, is_json_array, is_json_object, json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def unresolved_threads(repo: str, number: int) -> list[dict[str, object]] | None:
    """Unresolved review threads via the single shared paginator.

    One comment per thread is enough to attribute the finding; the paginator
    drops resolved threads and fails closed on a malformed connection, so a
    hidden page can never falsely report zero unresolved threads.

    Returns None -- never `[]` -- when the session is not served GraphQL. Thread
    resolution is GraphQL-only, an empty list is indistinguishable from "zero
    unresolved threads", and that reading is the false-clean this gate exists to
    prevent. `evaluate` turns the None into a blocker naming the restriction.
    """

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
    """Return the repository's default branch, or None when it cannot be read.

    Called only when an unprotected base has already cleared every other blocker,
    so neither a protected-base run nor an already-held PR makes a request it did
    not make before. A read failure returns None, which leaves the pre-existing
    self-login exemption in place rather than inventing a hold from missing
    evidence.
    """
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
    """Summarize the effective merge-governing rules for the base branch.

    Rulesets COMPOSE: `/rules/branches/{branch}` returns one rule of a given
    type PER RULESET governing the branch, so the single-rule assumption that
    held under classic branch protection does not hold here. Every repeatable
    rule is therefore folded across all rules rather than assigned from one:

    * `requiredContexts` is the union, deduped and sorted -- keeping a single
      rule's list drops every other ruleset's contexts from both
      `effectiveRules` and the unmet-required blocker. Two rulesets may
      legitimately require the same context, hence the dedupe; the sort makes
      the reported set stable regardless of the order rulesets are returned in.
    * `requireUpToDate` (strict required status checks) is the OR: one active
      strict rule that lists a required check is enough for GitHub to report
      a behind head BEHIND.
    * `requiredApprovingReviews` takes the max and `requireThreadResolution`
      the OR. That is the fail-closed direction whatever GitHub's own
      composition rule turns out to be: max/OR can only ever over-report, which
      holds a PR for a human, where last-wins can under-report and release one.
    """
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
    """Enforce a `required_signatures` rule against the PR's actual commits.

    `branch_rules` has always computed `requireSignatures` and, before #2265,
    nothing consumed it: a head held only by an unsigned or misattributed commit
    reported the generic `mergeStateStatus` line, whose enumeration named four
    other causes and omitted the real one. Called only when the rule is
    present, so an ungoverned base pays no extra request; a fetch failure holds
    rather than passes (the one direction this gate is allowed to be wrong in),
    stated as its own blocker so an operator sees "could not be read", never a
    fabricated "unsigned".
    """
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
