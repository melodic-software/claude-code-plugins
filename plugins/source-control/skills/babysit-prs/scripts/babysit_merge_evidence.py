"""Review-lane evidence binding and main-review collection for unattended merges."""

from __future__ import annotations

import importlib
import os
import sys
from collections.abc import Callable, Mapping, Sequence
from dataclasses import KW_ONLY, dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

import diff_risk
from babysit_gh import (
    GraphQLUnavailableError,
    LaneRunOptions,
    main_review_critical,
    main_review_stop,
    pull_request_commits_once,
)
from babysit_merge_constants import HeadPusherUnproven
from babysit_util import json_object
from diff_risk import LaneEvidence


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


@dataclass(frozen=True)
class _LaneEvidenceRequest:
    repo: str
    number: int
    pr: dict[str, Any]
    identity: str
    self_logins: frozenset[str]
    permission: Callable[[str], str | None]
    changed_paths: Sequence[str] | None
    floor: diff_risk.Floor


def lane_evidence(
    *args: Any, **kwargs: Any
) -> tuple[tuple[LaneEvidence, ...], list[dict[str, Any]]]:
    """Each lane's evidence for the pull request's head, and its comments.
    `changed_paths` is `bind()`'s: None when the changed files are unproven.

    The human test bound into `bind()` is the merge policy's, and it also
    returns False for the pull request's author and every head pusher (commit
    authors and committers, force-push actors): none of them may resolve a
    finding away. A commit with no linked author or committer, or a head with
    more commits than the list returns, raises `HeadPusherUnproven`. A retargeted base unbinds every lane.

    The timeline, the comments and the lane runs are read under the verdict
    reader's token when one is set, keeping them off the lane App's quota;
    every read here is a GET. A refused read, a rate limit included, raises
    and is never made again with the lane token: GitHub's Terms of Service
    bar sharing tokens to exceed its rate limits, so the candidate holds."""
    req = _LaneEvidenceRequest(*args, **kwargs)
    bm = _bm()
    head = json_object(req.pr.get("head"))
    token = os.environ.get(bm.verify_evidence.TOKEN_ENV)
    read_env = {"GH_TOKEN": token} if token else None
    timeline = bm.fetch_paginated_api(
        f"repos/{req.repo}/issues/{req.number}/timeline?per_page=100",
        f"#{req.number} timeline",
        env_overrides=read_env,
    )
    commits = pull_request_commits_once(
        req.repo,
        req.number,
        head.get("sha"),
        lambda: bm.fetch_paginated_api(
            f"repos/{req.repo}/pulls/{req.number}/commits?per_page=100",
            f"#{req.number} commits",
        ),
    )
    total = req.pr.get("commits")
    if not isinstance(total, int) or isinstance(total, bool) or total > len(commits):
        raise HeadPusherUnproven(
            f"head-pusher-unproven:commits-listed:{len(commits)}-of:{total}"
        )
    unlinked = [
        str(item.get("sha") or "?")[:12]
        for item in commits
        if not all(
            json_object(item.get(role)).get("login") for role in ("author", "committer")
        )
    ]
    if unlinked:
        raise HeadPusherUnproven(f"head-pusher-unproven:{','.join(unlinked)}")
    excluded = {
        str(json_object(item.get(role)).get("login") or "").casefold()
        for item in commits
        for role in ("author", "committer")
    }
    excluded |= {
        str(json_object(e.get("actor")).get("login") or "").casefold()
        for e in timeline
        if e.get("event") == "head_ref_force_pushed"
    }
    excluded.add(str(json_object(req.pr.get("user")).get("login") or "").casefold())
    excluded.discard("")
    comments = bm.fetch_paginated_api(
        f"repos/{req.repo}/issues/{req.number}/comments?per_page=100",
        f"#{req.number} comments",
        env_overrides=read_env,
    )
    bm._attach_edits(comments, f"#{req.number}")
    try:
        threads: list[Any] | None = bm.fetch_review_threads(
            req.repo, req.number, include_resolved=True
        )
    except GraphQLUnavailableError:
        threads = None
    bm._attach_lane_bindings(
        bm._lane_checker(req.repo, req.number, read_env), comments, threads
    )
    head_sha = str(head.get("sha"))
    head_file = bm._head_file(req.repo, head_sha)
    base_sha = json_object(req.pr.get("base")).get("sha")
    main = bm.review_evidence.needs_main_review(
        req.changed_paths, head_file, base_sha, req.floor
    )
    runs = bm.collect_lane_runs(
        req.repo,
        req.number,
        str(head.get("ref")),
        [bm.review_evidence.LANES[bm.review_evidence.SEVERITY_LANE]]
        if main
        else bm.review_evidence.LANES.values(),
        LaneRunOptions(
            created_at=str(req.pr.get("created_at") or ""),
            env_overrides=read_env,
        ),
    )

    def human(actor: Any) -> bool:
        return bm.merge_policy.actor_key(
            actor
        ) not in excluded and bm.merge_policy.is_human(
            actor,
            repo=req.repo,
            agent_identity=req.identity,
            self_logins=req.self_logins,
            permission=req.permission,
        )

    main_reviews, main_context = bm._main_reviews(
        req.repo,
        req.number,
        head_sha,
        req.changed_paths,
        head_file,
        base_sha,
        read_env,
        [str(item.get("sha")) for item in commits],
        main=main,
        floor=req.floor,
    )
    lanes = bm.review_evidence.bind(
        bm.review_evidence.BindRequest(
            head_sha=head_sha,
            runs=runs,
            comments=comments,
            threads=threads,
            is_human=human,
            changed_paths=req.changed_paths,
            retargeted_at=_retargeted_at(timeline),
            head_file=head_file,
            base_sha=base_sha,
            main_reviews=main_reviews,
            main_context=main_context,
            floor=req.floor,
        )
    )
    return lanes, comments


_lane_evidence = lane_evidence


def _retargeted_at(timeline: Sequence[Mapping[str, Any]]) -> str | None:
    """The `created_at` of the newest base change, by a person or by GitHub when
    the base branch was deleted, or None when the pull request was never
    retargeted. An event without a readable time gives "", which `bind()` reads
    as unbound evidence."""
    times = [
        e.get("created_at")
        for e in timeline
        if e.get("event") in ("base_ref_changed", "automatic_base_change_succeeded")
    ]
    if not times:
        return None
    try:
        return max(times, key=datetime.fromisoformat)
    except (TypeError, ValueError):
        return ""


@dataclass(frozen=True)
class _MainReviewsRequest:
    repo: str
    number: int
    head_sha: str
    changed_paths: Sequence[str] | None
    head_file: Any
    base_sha: Any
    read_env: Mapping[str, str] | None
    pull_request_heads: Sequence[str] = ()
    _: KW_ONLY
    main: bool | None = None
    floor: diff_risk.Floor


def _main_reviews(
    *args: Any, **kwargs: Any
) -> tuple[list[dict[str, Any]] | None, dict[str, Any] | None]:
    req = _MainReviewsRequest(*args, **kwargs)
    bm = _bm()
    main = (
        bm.review_evidence.needs_main_review(
            req.changed_paths, req.head_file, req.base_sha, req.floor
        )
        if req.main is None
        else req.main
    )
    if not main:
        return None, None
    branch = bm.repository_default_branch(req.repo)
    if not branch:
        return None, None
    commit = json_object(
        bm.gh_json(
            ["api", f"repos/{req.repo}/git/commits/{req.head_sha}"], req.read_env
        )
        if req.read_env
        else bm.gh_json(["api", f"repos/{req.repo}/git/commits/{req.head_sha}"])
    )
    tree = json_object(commit.get("tree")).get("sha")
    if not isinstance(tree, str):
        return None, None
    names = {
        lane: bm.review_evidence.main_review_name(lane, req.number, tree)
        for lane in bm.review_evidence.LANES
    }
    reviews = bm.collect_main_reviews(
        req.repo, names, bm.review_evidence.MAIN_REVIEW_WORKFLOW, branch, req.read_env
    )
    checks = {
        lane: bm.review_evidence.main_review_check(lane)
        for lane in bm.review_evidence.LANES
    }
    every = [
        req.head_sha,
        *req.pull_request_heads,
        *bm._force_pushed_heads(req.repo, req.number),
    ]
    counts = bm.collect_main_review_counts(
        req.repo,
        {
            lane: every if lane == bm.review_evidence.SEVERITY_LANE else [req.head_sha]
            for lane in checks
        },
        checks,
        req.read_env,
    )
    on_head = counts.get(req.head_sha, {})
    return reviews, {
        "repo": req.repo,
        "pr": req.number,
        "tree": tree,
        "branch": branch,
        "carried_critical": main_review_critical(counts, checks),
        "head_records": {
            lane: [
                list(c)
                for c in on_head.get(lane, ())
                if c is not None and main_review_stop(c) is None
            ]
            for lane in checks
        },
        "head_stops": {
            lane: sorted(
                {s for c in on_head.get(lane, ()) if (s := main_review_stop(c))}
            )
            for lane in checks
        },
        **bm.collect_main_review_pending(
            req.repo,
            req.head_sha,
            bm.review_evidence.MAIN_REVIEW_WORKFLOW,
            bm.review_evidence.REQUIRE_CHECKS_WORKFLOW,
            req.read_env,
        ),
    }


__all__ = [
    "_lane_evidence",
    "_main_reviews",
    "_retargeted_at",
    "lane_evidence",
]
