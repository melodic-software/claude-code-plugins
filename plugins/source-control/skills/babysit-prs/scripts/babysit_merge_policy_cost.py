"""Cost-decision verification, fork/base/denied-path checks, and path lifters."""

from __future__ import annotations

from collections.abc import Collection, Mapping, Sequence
from dataclasses import dataclass
from functools import partial
from typing import Any

import babysit_merge_holds_cli as _cli
import babysit_merge_policy_carry as _carry
import babysit_merge_policy_diff as _diff
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_notices as _notices
import babysit_merge_policy_types as _types
from babysit_classify import is_dependency_author
from babysit_util import is_json_object, json_object
from diff_risk import glob_match


def _carries(repo: str, pr: Mapping[str, Any], comment: Mapping[str, Any]) -> bool:
    """Whether the decision `comment` covers the pull request at its head
    (owner decisions Q17 c and Q18 d on #9436): its decided head
    (`_noticed_head`, from the head branch's review-lane runs) is the head,
    with no compare read, or every change since is a merge of the base
    branch, so the net change against it is the same at both
    (`base_merge_carry`). The base is resolved once to its tip commit
    (`base_tip`), which the lane-change vet and every compare name. No decided
    head, an unusable base name or a read that fails carries nothing."""
    sha = str(json_object(pr.get("head")).get("sha") or "")
    branch = json_object(pr.get("head")).get("ref")
    base = json_object(pr.get("base")).get("ref")
    if not isinstance(base, str) or not _notices.BASE_BRANCH.fullmatch(base):
        return False
    owner, name = _gh._split_repo(repo)
    try:
        tip = _carry.carry_base_tip(owner, name, base)
        decided = _notices._noticed_head(
            owner, name, branch, tip, comment.get("created_at")
        )
    except _types.PolicyReadError:
        return False
    if decided is None:
        return False
    if decided == sha:
        return True
    compare = partial(_carry._compare, owner, name)

    def whole(spec: str) -> Any:
        return _carry._whole_commits(owner, name, spec, compare(spec))

    try:
        then, now = whole(f"{tip}...{decided}"), whole(f"{tip}...{sha}")
        diffs = _carry._cap_diffs(
            owner, name, [f"{tip}...{decided}", f"{tip}...{sha}"], [then, now]
        )
        in_base = _carry.base_parents(compare, tip, then, now)
        return _diff.base_merge_carry(
            then, now, decided, in_base, diffs, pr.get("changed_files")
        )
    except _types.PolicyReadError:
        return False


@dataclass(frozen=True)
class _CostDecisionOptions:
    permission: _gh.Permission
    agent_identity: str | None
    self_logins: Collection[str] = frozenset()


@dataclass(frozen=True)
class _CostScanContext:
    owner: str
    name: str
    pr: Mapping[str, Any]
    covered: set[Any]
    excluded: set[str]
    permission: _gh.Permission


def _decision_comment(
    ctx: _CostScanContext, entry: Mapping[str, Any]
) -> dict[str, Any] | None:
    target = entry["target"]
    if target not in ctx.covered:
        return None
    status, comment = _gh._get(
        f"repos/{ctx.owner}/{ctx.name}/issues/comments/{entry['commentId']}"
    )
    if status != 200 or not is_json_object(comment):
        return None
    login = json_object(comment.get("user")).get("login")
    if not isinstance(login, str) or _gh._login_key(login) in ctx.excluded:
        return None
    try:
        if not _cli.merge_holds_eval(
            "decision-comment-shape",
            {
                "comment": comment,
                "target": target,
                "number": ctx.pr.get("number"),
                "opened": ctx.pr.get("created_at"),
            },
        ):
            return None
        if ctx.permission(login) != "admin":
            return None
        node = _gh._graphql(
            _notices.COMMENT_EDITED, "cost decision", id=str(comment.get("node_id"))
        ).get("node")
    except _types.PolicyReadError:
        return None
    if is_json_object(node) and "lastEditedAt" in node and node["lastEditedAt"] is None:
        return {
            "own": target == ctx.pr.get("number"),
            "link": entry["link"],
            "comment": comment,
        }
    return None


def cost_decision(
    repo: str,
    pr: Mapping[str, Any],
    issue: int | None,
    **kwargs: Any,
) -> str | None:
    """The comment link in the body that is an owner decision covering this
    pull request at its head, else None (merge-holds.mjs `costDecision`
    comment rules with Python's admin/self permission checks)."""
    opts = _CostDecisionOptions(**kwargs)
    owner, name = _gh._split_repo(repo)
    excluded = {_gh._login_key(opts.agent_identity)} | {
        _gh._login_key(x) for x in opts.self_logins
    }
    ctx = _CostScanContext(
        owner=owner,
        name=name,
        pr=pr,
        covered={pr.get("number"), issue} - {None},
        excluded=excluded,
        permission=opts.permission,
    )
    try:
        links = _cli.merge_holds_eval(
            "decision-links", {"body": pr.get("body"), "repo": repo}
        )
        decisions = [
            found
            for entry in links
            if (found := _decision_comment(ctx, entry)) is not None
        ]
        if not decisions:
            return None
        winner = _cli.merge_holds_eval("pick-decision", {"decisions": decisions})
        if not is_json_object(winner):
            return None
        comment = json_object(winner.get("comment"))
        if _notices.decision_gaps(comment.get("body")):
            return None
        return str(winner["link"]) if _carries(repo, pr, comment) else None
    except _types.PolicyReadError:
        return None


def _is_fork(pr: Mapping[str, Any], owner: str) -> bool:
    """Whether the GraphQL pull request's head is outside `owner`'s
    repository, or does not read as inside it."""
    head_owner = json_object(pr.get("headRepositoryOwner")).get("login")
    return (
        pr.get("isCrossRepository") is not False
        or str(head_owner).casefold() != owner.casefold()
    )


def _foreign_refusal(pr: dict[str, Any], owner: str) -> str | None:
    """`fork` for a head outside this repository, `dependency-manager` for a
    dependency manager's pull request, else None."""
    if _is_fork(pr, owner):
        return "fork"
    if is_dependency_author(str(json_object(pr.get("author")).get("login") or "")):
        return "dependency-manager"
    return None


LANE_CLASS = "C2"


def _base_refusal(
    owner: str, name: str, node: Mapping[str, Any], *, shared: bool = False
) -> str | None:
    """`base-not-default:<ref>` when the pull request's base is not the
    default branch, read fresh unless `shared` (`_default_branch`). A failed
    read raises, which refuses."""
    branch = _gh._default_branch(f"{owner}/{name}", shared=shared)
    base = node.get("baseRefName")
    return None if base == branch else f"base-not-default:{base}"


def _denied_path_refusal(
    owner: str, name: str, number: int, changed: Any, denied: Collection[str]
) -> str | None:
    """Why the diff may not merge in the lane: a file listing short of the
    pull request's changed-file count, or a path (either side of a rename)
    matching a denied glob. No denied paths configured denies none (owner
    decision Q624)."""
    if not denied:
        return None
    listing = _gh._paginated(
        f"repos/{owner}/{name}/pulls/{number}/files?per_page=100", f"#{number} files"
    )
    if not isinstance(changed, int) or changed != len(listing):
        return "changed-files-incomplete"
    paths = sorted(
        {
            path
            for entry in listing
            for path in (entry.get("filename"), entry.get("previous_filename"))
            if isinstance(path, str) and path
        }
    )
    hits = [p for p in paths if any(glob_match(glob, p) for glob in denied)]
    return f"denied-path:{','.join(hits)}" if hits else None


def path_lifters(
    reviews: Sequence[Mapping[str, Any]], humans: Collection[int], head: str
) -> list[str]:
    """The logins of the trusted people (`humans` ids) whose newest deciding
    review of `head` among the REST `reviews` approves it, sorted
    (merge-holds.mjs `pathLifters` over `fromRest`)."""
    return list(
        _cli.merge_holds_eval(
            "path-lifters",
            {
                "reviews": list(reviews),
                "humans": [h for h in humans if type(h) is int],
                "head": head,
            },
        )
    )


__all__ = (
    "LANE_CLASS",
    "_base_refusal",
    "_carries",
    "_denied_path_refusal",
    "_foreign_refusal",
    "_is_fork",
    "cost_decision",
    "path_lifters",
)
