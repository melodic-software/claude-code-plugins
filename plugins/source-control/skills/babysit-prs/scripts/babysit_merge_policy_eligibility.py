from __future__ import annotations

from collections.abc import Callable, Collection
from dataclasses import dataclass
from typing import Any

import babysit_dependabot as dependabot
import babysit_merge_holds_cli as _cli
import babysit_merge_policy_cost as _cost
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_issue_status as _issue_status
import babysit_merge_policy_types as _types
import babysit_merge_policy_vouch as _vouch
from babysit_util import is_json_object, json_array, json_object

ELIGIBILITY = (
    "query PolicyEligibility($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){number body createdAt lastEditedAt isCrossRepository baseRefName "
    "author{__typename login} headRepositoryOwner{login} labels(first:100){totalCount nodes{name}} "
    "closingIssuesReferences(first:10){totalCount nodes{number lastEditedAt "
    "author{__typename login} repository{nameWithOwner} "
    "labels(first:100){totalCount nodes{name}}}}}}}"
)


@dataclass(frozen=True)
class Eligibility:
    eligible: bool
    reason: str | None
    work_class: str | None = None
    issue: int | None = None
    dependabot: dependabot.Classification | None = None
    adoption: str | None = None
    body_is_intent: bool = False


@dataclass(frozen=True)
class _EligibilityOptions:
    agent_identity: str | None
    self_logins: Collection[str] = frozenset()
    permission: _gh.Permission | None = None
    admission: Callable[[], str] | None = None


def _pull_request_node(owner: str, name: str, number: int) -> dict[str, Any]:
    data = _gh.gh_query(ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
    return json_object(json_object(data.get("repository")).get("pullRequest"))


def eligibility(repo: str, number: int, **kwargs: Any) -> Eligibility:
    opts = _EligibilityOptions(**kwargs)
    owner, name = _gh.split_repo(repo)
    human = _gh.human_reader(
        repo, opts.agent_identity, opts.self_logins, opts.permission
    )
    try:
        pr = _pull_request_node(owner, name, number)
        if not pr:
            return Eligibility(False, "pull-request-unreadable")
        foreign = _cost._foreign_refusal(pr, owner)
        if foreign:
            return Eligibility(False, foreign)
        reads = _issue_status.TrustReads(owner, name, human, {})
        lane_authored = _vouch._lane_authored(pr, opts.agent_identity)
        opt_in = _vouch._opt_in_refusal(reads, number, pr, opts.agent_identity)
        if opt_in:
            return Eligibility(False, opt_in)
        issue, linked = _linked_issue(pr, repo)
        if linked:
            return Eligibility(False, linked)
        issue_number = issue["number"]
        untrusted = _issue_status.trust_refusal(
            owner, name, issue, human, reads.timelines
        )
        if untrusted:
            return Eligibility(False, untrusted)
        vouch = _vouch._vouch_refusal(
            reads,
            issue,
            opts.admission
            or (
                lambda: _vouch.admission_label(owner, name, str(pr.get("baseRefName")))
            ),
        )
        if vouch:
            return Eligibility(False, vouch)
        if lane_authored and not _vouch._claimed_before(
            owner,
            name,
            issue_number,
            str(opts.agent_identity),
            _gh.parse_time(pr.get("createdAt")),
        ):
            return Eligibility(False, "claim-missing")
    except _types.PolicyReadError as exc:
        return Eligibility(False, f"unreadable: {exc}")
    return Eligibility(True, None, issue=issue_number)


def no_issue_here(refusal: str | None) -> bool:
    return refusal in (
        "linked-issues:0",
        "linked-issue-other-repository",
        REFS_NOT_PLAIN,
        REFS_NOT_AN_ISSUE,
    ) or str(refusal).startswith(REFS_SEVERAL)


REFS_NOT_PLAIN = "refs-line-not-plain"


REFS_SEVERAL = "refs-issues:"


REFS_NOT_AN_ISSUE = "refs-not-an-issue"


def refs_issue(body: Any) -> tuple[int | None, str | None]:
    numbers = _cli.merge_holds_eval("refs-numbers", {"body": body})
    if numbers is None:
        return None, REFS_NOT_PLAIN
    if not numbers:
        return None, "linked-issues:0"
    if len(numbers) > 1:
        return None, f"{REFS_SEVERAL}{len(numbers)}"
    return int(numbers[0]), None


REFS_ISSUE = (
    "query PolicyRefsIssue($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issueOrPullRequest(number:$n){__typename ... on Issue{number lastEditedAt "
    "author{__typename login} repository{nameWithOwner} "
    "labels(first:100){totalCount nodes{name}}}}}}"
)


def _linked_issue(pr: dict[str, Any], repo: str) -> tuple[dict[str, Any], str | None]:
    issue, refusal = _closing_issue(pr, repo)
    if refusal != "linked-issues:0":
        return issue, refusal
    number, refusal = refs_issue(pr.get("body"))
    if number is None:
        return {}, refusal
    owner, name = _gh.split_repo(repo)
    data = _gh.gh_query(
        REFS_ISSUE, f"#{number}", "issueOrPullRequest", o=owner, r=name, n=number
    )
    repository = data.get("repository")
    if not is_json_object(repository):
        raise _types.PolicyReadError(
            f"#{number}: the Refs issue answer has no repository"
        )
    node = repository.get("issueOrPullRequest")
    if not is_json_object(node):
        raise _types.PolicyReadError(f"#{number}: the Refs issue answer is empty")
    if node.get("__typename") != "Issue":
        return {}, REFS_NOT_AN_ISSUE
    return _closing_issue(
        {"closingIssuesReferences": {"totalCount": 1, "nodes": [node]}}, repo
    )


def _closing_issue(pr: dict[str, Any], repo: str) -> tuple[dict[str, Any], str | None]:
    linked = json_object(pr.get("closingIssuesReferences"))
    issues = [json_object(n) for n in json_array(linked.get("nodes"))]
    if linked.get("totalCount") != 1 or len(issues) != 1:
        return {}, f"linked-issues:{linked.get('totalCount')}"
    issue = issues[0]
    repository = json_object(issue.get("repository")).get("nameWithOwner")
    if str(repository).casefold() != repo.casefold() or not isinstance(
        issue.get("number"), int
    ):
        return {}, "linked-issue-other-repository"
    return issue, None


__all__ = (
    "ELIGIBILITY",
    "REFS_ISSUE",
    "REFS_NOT_AN_ISSUE",
    "REFS_NOT_PLAIN",
    "REFS_SEVERAL",
    "Eligibility",
    "_closing_issue",
    "_linked_issue",
    "_pull_request_node",
    "eligibility",
    "no_issue_here",
    "refs_issue",
)
