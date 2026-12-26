from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

import diff_risk
from babysit_gh import (
    GraphQLUnavailableError,
    LaneRunOptions,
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
    req = _LaneEvidenceRequest(*args, **kwargs)
    bm = _bm()
    head = json_object(req.pr.get("head"))
    read_env = bm._verdict_read_env()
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
            floor=req.floor,
        )
    )
    return lanes, comments


_lane_evidence = lane_evidence


def _retargeted_at(timeline: Sequence[Mapping[str, Any]]) -> str | None:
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


__all__ = [
    "_lane_evidence",
    "_retargeted_at",
    "lane_evidence",
]
