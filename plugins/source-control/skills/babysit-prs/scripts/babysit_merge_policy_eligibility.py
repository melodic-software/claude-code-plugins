"""Pull request eligibility evaluation and linked-issue/Refs parsing."""

from __future__ import annotations

import importlib
import re
import sys
from collections.abc import Callable, Collection
from dataclasses import dataclass
from functools import partial
from types import ModuleType
from typing import Any

import babysit_dependabot as dependabot
from babysit_merge_policy_gh import Permission


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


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
    permission: Permission | None = None
    admission: Callable[[], str] | None = None


def eligibility(repo: str, number: int, **kwargs: Any) -> Eligibility:
    """Whether a pull request may be considered for an unattended merge at all.

    In order: not a fork; not a dependency manager's; authored by the agent
    identity, or carrying `merge: agent-allowed` from a human; exactly one
    linked issue, in this repository (`_linked_issue`: its closing issue, else
    its one `Refs:` issue); that issue's labels readable, with no
    untrusted-provenance label and none ever removed by a non-human or
    through an App (the trust hold; no work class is read); an issue a human
    vouched for (`_vouch_refusal`: a write-access human wrote it, or one
    applied the admission label in person with no body edit after); and, for
    a lane-authored PR, the identity's claim on that issue predating the PR.
    `admission` overrides the admission label read (`admission_label` at the
    pull request's base branch).
    """
    opts = _EligibilityOptions(**kwargs)
    owner, name = _p()._split_repo(repo)
    human = partial(
        _p().is_human,
        repo=repo,
        agent_identity=opts.agent_identity,
        self_logins=opts.self_logins,
        permission=opts.permission or _p().permission_reader(repo),
    )
    try:
        data = _p()._graphql(_p().ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
        pr = _p().json_object(
            _p().json_object(data.get("repository")).get("pullRequest")
        )
        if not pr:
            return _p().Eligibility(False, "pull-request-unreadable")
        foreign = _p()._foreign_refusal(pr, owner)
        if foreign:
            return _p().Eligibility(False, foreign)
        timelines: dict[int, list[dict[str, Any]]] = {}
        lane_authored = _p()._lane_authored(pr, opts.agent_identity)
        opt_in = _p()._opt_in_refusal(
            owner, name, number, pr, opts.agent_identity, human, timelines
        )
        if opt_in:
            return _p().Eligibility(False, opt_in)
        issue, linked = _p()._linked_issue(pr, repo)
        if linked:
            return _p().Eligibility(False, linked)
        issue_number = issue["number"]
        untrusted = _p().trust_refusal(owner, name, issue, human, timelines)
        if untrusted:
            return _p().Eligibility(False, untrusted)
        vouch = _p()._vouch_refusal(
            owner,
            name,
            issue,
            _p()._label_names(issue) or [],
            human,
            timelines,
            opts.admission
            or (lambda: _p().admission_label(owner, name, str(pr.get("baseRefName")))),
        )
        if vouch:
            return _p().Eligibility(False, vouch)
        if lane_authored and not _p()._claimed_before(
            owner,
            name,
            issue_number,
            str(opts.agent_identity),
            _p()._time(pr.get("createdAt")),
        ):
            return _p().Eligibility(False, "claim-missing")
    except _p().PolicyReadError as exc:
        return _p().Eligibility(False, f"unreadable: {exc}")
    return _p().Eligibility(True, None, issue=issue_number)


def no_issue_here(refusal: str | None) -> bool:
    """A `_linked_issue` refusal that means no single issue in this
    repository: no link, another repository's, or `Refs:` lines that name none
    or several (`refs_issue`)."""
    return refusal in (
        "linked-issues:0",
        "linked-issue-other-repository",
        _p().REFS_NOT_PLAIN,
        _p().REFS_NOT_AN_ISSUE,
    ) or str(refusal).startswith(_p().REFS_SEVERAL)


REFS_LINE = re.compile(r"[Rr][Ee][Ff][Ss]:")


REFS_PLAIN = re.compile(r"Refs:[ \t]*#([1-9][0-9]{0,8})[ \t]*")


FENCE = re.compile(r" {0,3}(`{3,}|~{3,})")


LINE_BREAK = re.compile(r"\r\n|\r|\n")


REFS_NOT_PLAIN = "refs-line-not-plain"


REFS_SEVERAL = "refs-issues:"


REFS_NOT_AN_ISSUE = "refs-not-an-issue"


def refs_issue(body: Any) -> tuple[int | None, str | None]:
    """(the issue number, None) when the visible `Refs:` lines of a pull
    request body name one issue, each as a plain `Refs: #<n>`, else (None,
    the refusal). A line counts only from its first column, outside an HTML
    comment and a fenced code block, which a reader does not see as a link.
    No such line is `linked-issues:0`; a `Refs:` line in any other form
    (another repository's issue, a URL, two issues on one line, any other
    case) is `refs-line-not-plain`; two or more numbers are
    `refs-issues:<count>`."""
    numbers: set[int] = set()
    fence = ""
    for line in _p().LINE_BREAK.split(_p().HTML_COMMENT.sub("", str(body or ""))):
        marker = _p().FENCE.match(line)
        if fence:
            if (
                marker
                and marker[1][0] == fence[0]
                and len(marker[1]) >= len(fence)
                and not line[marker.end() :].strip(" \t")
            ):
                fence = ""
            continue
        if marker:
            fence = marker[1]
            continue
        if not _p().REFS_LINE.match(line):
            continue
        plain = _p().REFS_PLAIN.fullmatch(line)
        if not plain:
            return None, _p().REFS_NOT_PLAIN
        numbers.add(int(plain[1]))
    if not numbers:
        return None, "linked-issues:0"
    if len(numbers) > 1:
        return None, f"{_p().REFS_SEVERAL}{len(numbers)}"
    return numbers.pop(), None


REFS_ISSUE = (
    "query PolicyRefsIssue($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issueOrPullRequest(number:$n){__typename ... on Issue{number lastEditedAt "
    "author{__typename login} repository{nameWithOwner} "
    "labels(first:100){totalCount nodes{name}}}}}}"
)


def _linked_issue(pr: dict[str, Any], repo: str) -> tuple[dict[str, Any], str | None]:
    """The pull request's issue: its one closing issue (`_closing_issue`),
    or, when it has no closing issue at all, the one issue its `Refs:` lines
    name (`refs_issue`), read with the closing issue's fields so every check
    reads it the same way. A closing issue always wins. GitHub never closes a
    `Refs:` issue on merge, and nothing here does."""
    issue, refusal = _p()._closing_issue(pr, repo)
    if refusal != "linked-issues:0":
        return issue, refusal
    number, refusal = _p().refs_issue(pr.get("body"))
    if number is None:
        return {}, refusal
    owner, name = _p()._split_repo(repo)
    data = _p()._graphql(
        _p().REFS_ISSUE, f"#{number}", "issueOrPullRequest", o=owner, r=name, n=number
    )
    repository = data.get("repository")
    if not _p().is_json_object(repository):
        raise _p().PolicyReadError(
            f"#{number}: the Refs issue answer has no repository"
        )
    node = repository.get("issueOrPullRequest")
    if not _p().is_json_object(node):
        raise _p().PolicyReadError(f"#{number}: the Refs issue answer is empty")
    if node.get("__typename") != "Issue":
        return {}, _p().REFS_NOT_AN_ISSUE
    return _p()._closing_issue(
        {"closingIssuesReferences": {"totalCount": 1, "nodes": [node]}}, repo
    )


def _closing_issue(pr: dict[str, Any], repo: str) -> tuple[dict[str, Any], str | None]:
    """(the issue, None) for a pull request with exactly one closing issue in
    this repository, else ({}, the refusal)."""
    linked = _p().json_object(pr.get("closingIssuesReferences"))
    issues = [_p().json_object(n) for n in _p().json_array(linked.get("nodes"))]
    if linked.get("totalCount") != 1 or len(issues) != 1:
        return {}, f"linked-issues:{linked.get('totalCount')}"
    issue = issues[0]
    repository = _p().json_object(issue.get("repository")).get("nameWithOwner")
    if str(repository).casefold() != repo.casefold() or not isinstance(
        issue.get("number"), int
    ):
        return {}, "linked-issue-other-repository"
    return issue, None


__all__ = (
    "ELIGIBILITY",
    "Eligibility",
    "eligibility",
    "no_issue_here",
    "REFS_LINE",
    "REFS_PLAIN",
    "FENCE",
    "LINE_BREAK",
    "REFS_NOT_PLAIN",
    "REFS_SEVERAL",
    "REFS_NOT_AN_ISSUE",
    "refs_issue",
    "REFS_ISSUE",
    "_linked_issue",
    "_closing_issue",
)
