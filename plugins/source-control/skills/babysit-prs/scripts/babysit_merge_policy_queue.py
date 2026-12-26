from __future__ import annotations

from collections.abc import Callable, Collection, Iterator, Mapping
from dataclasses import dataclass, field
from datetime import datetime
from typing import Any

import babysit_merge_policy_gh as _gh
import babysit_merge_policy_issue_status as _issue_status
import babysit_merge_policy_lane as _lane
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
from babysit_classify import has_blocking_severity, has_blocking_text
from babysit_merge_policy_types import MERGED_PAGE_SIZE
from babysit_util import is_json_array, is_json_object, json_array, json_object

MERGE_QUEUE = (
    "query PolicyMergeQueue($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){"
    "mergeQueue(branch:$b){entries(first:100){totalCount nodes{"
    "enqueuer{__typename login} pullRequest{number}}}}}}"
)


RECENT_MERGES_QUERY = (
    "query PolicyRecentMerges($o:String!,$r:String!,$b:String!,$c:String){"
    "repository(owner:$o,name:$r){pullRequests(baseRefName:$b,states:MERGED,"
    f"first:{MERGED_PAGE_SIZE},after:$c,orderBy:{{field:UPDATED_AT,direction:DESC}}){{"
    "pageInfo{hasNextPage endCursor} nodes{number url mergedAt updatedAt headRefOid "
    "mergedBy{__typename login} mergeCommit{oid} "
    "timelineItems(itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT],last:1){nodes{"
    "... on AddedToMergeQueueEvent{actor{__typename login} enqueuer{__typename login}}}}}}}}"
)


def _collect_merged_nodes(
    nodes: list[dict[str, Any]], since: datetime, found: list[dict[str, Any]]
) -> bool:
    for pr in nodes:
        if _gh.parse_time(pr.get("updatedAt")) < since:
            return True
        if _gh.parse_time(pr.get("mergedAt")) >= since:
            found.append(pr)
    return False


def _merged_since(
    owner: str, name: str, branch: str, since: datetime
) -> list[dict[str, Any]] | None:
    found: list[dict[str, Any]] = []
    cursor: str | None = None
    for _ in range(_types.MERGED_PAGE_LIMIT):
        nodes, info = _merged_page(owner, name, branch, cursor)
        done = _collect_merged_nodes(nodes, since, found)
        if done or not _gh.has_next_page(info, "merged pull requests"):
            break
        cursor = info.get("endCursor")
        if not isinstance(cursor, str) or not cursor:
            raise _types.PolicyReadError(
                "merged pull requests: a next page with no cursor"
            )
    else:
        return None
    if cursor is not None:
        numbers = {pr.get("number") for pr in found}
        again: list[dict[str, Any]] = []
        _collect_merged_nodes(_merged_page(owner, name, branch, None)[0], since, again)
        found += [pr for pr in again if pr.get("number") not in numbers]
    return found


def _merged_page(
    owner: str, name: str, branch: str, cursor: str | None
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    data = _gh.gh_query(
        RECENT_MERGES_QUERY,
        "merged pull requests",
        o=owner,
        r=name,
        b=branch,
        c=cursor,
    )
    page = json_object(json_object(data.get("repository")).get("pullRequests"))
    info = page.get("pageInfo")
    if not is_json_array(page.get("nodes")) or not is_json_object(info):
        raise _types.PolicyReadError("merged pull requests: no page")
    return [json_object(pr) for pr in page["nodes"]], info


@dataclass(frozen=True)
class AutoMerge:
    number: int
    merge_commit: str | None
    head_ref_oid: str | None
    merged_at: str | None
    url: str | None = None
    by_identity: bool = False
    queued: bool = True


def actor_key(actor: Any) -> str:
    item = json_object(actor)
    login = str(item.get("login") or "").strip().casefold()
    if login and item.get("__typename") == "Bot" and not login.endswith("[bot]"):
        login += "[bot]"
    return login


def derive_auto_merge(
    pr: Mapping[str, Any],
    human: Callable[[Any], bool],
    identity: str,
    *,
    lane_merges_only: bool = False,
) -> AutoMerge | str | None:
    number = pr.get("number")
    events = json_array(json_object(pr.get("timelineItems")).get("nodes"))
    if events:
        event = json_object(events[-1])
        actors = (event.get("actor"), event.get("enqueuer"))
        if all(human(a) for a in actors):
            return None
    else:
        actors = (pr.get("mergedBy"),)
        if human(actors[0]):
            return f"unqueued-merge:#{number}"
    if not isinstance(number, int) or isinstance(number, bool):
        raise _types.PolicyReadError(f"merged pull request: no number {number!r}")
    by_identity = identity.strip().casefold() in {actor_key(a) for a in actors}
    if lane_merges_only and not by_identity:
        return None
    return AutoMerge(
        number=number,
        merge_commit=json_object(pr.get("mergeCommit")).get("oid"),
        head_ref_oid=pr.get("headRefOid"),
        merged_at=pr.get("mergedAt"),
        url=pr.get("url"),
        by_identity=by_identity,
        queued=bool(events),
    )


ENTRY_QUEUED = "identity-entry-queued:"
MERGE_UNVERIFIED = "unverified-auto-merge:"
FLIGHT_COUNTED = (ENTRY_QUEUED, MERGE_UNVERIFIED)


@dataclass(frozen=True)
class InFlight:
    clear: bool
    reason: str | None
    queued: frozenset[int] | None = field(default=None, compare=False)
    unverified: int = field(default=0, compare=False)
    count: int = field(default=0, compare=False)

    @property
    def at_cap(self) -> bool:
        return str(self.reason).startswith(FLIGHT_COUNTED)


@dataclass(frozen=True)
class _InFlightOptions:
    agent_identity: str | None
    self_logins: Collection[str] = frozenset()
    permission: _gh.Permission | None = None
    verified: Callable[[AutoMerge], bool] | None = None
    branch: str = "main"
    merged_since: datetime | None = None
    lane_merges_only: bool = False
    max_in_flight: int = 1


def _count_queued_entries(
    owner: str,
    name: str,
    opts: _InFlightOptions,
) -> tuple[frozenset[int] | None, int, InFlight | None]:
    data = _gh.gh_query(MERGE_QUEUE, "merge queue", o=owner, r=name, b=opts.branch)
    queue = json_object(json_object(data.get("repository")).get("mergeQueue"))
    entries = json_object(queue.get("entries"))
    nodes = [json_object(n) for n in json_array(entries.get("nodes"))]
    if not queue or entries.get("totalCount") != len(nodes):
        return None, 0, InFlight(False, "merge-queue-unreadable")
    numbers = [json_object(n.get("pullRequest")).get("number") for n in nodes]
    queued: frozenset[int] | None = (
        frozenset(n for n in numbers if type(n) is int)
        if all(type(n) is int for n in numbers)
        else None
    )
    count = 0
    for entry, number in zip(nodes, numbers, strict=True):
        enqueuer = json_object(entry.get("enqueuer"))
        if not enqueuer:
            return (
                queued,
                count,
                InFlight(False, f"entry-enqueuer-unknown:#{number}", queued),
            )
        if _gh.login_key(enqueuer.get("login")) == _gh.login_key(opts.agent_identity):
            count += 1
            if count >= opts.max_in_flight:
                return (
                    queued,
                    count,
                    InFlight(False, f"{ENTRY_QUEUED}#{number}", queued),
                )
    return queued, count, None


def _count_unverified_merges(
    merges: list[dict[str, Any]],
    human: Callable[[Any], bool],
    opts: _InFlightOptions,
    queued: frozenset[int] | None,
    count: int,
) -> tuple[int, int, InFlight | None]:
    unverified = 0
    if opts.agent_identity is None:
        raise ValueError("agent_identity is required to count unverified merges")
    for pr in merges:
        merge = derive_auto_merge(
            pr,
            human,
            opts.agent_identity,
            lane_merges_only=opts.lane_merges_only,
        )
        if not isinstance(merge, AutoMerge):
            continue
        if opts.verified is None or not opts.verified(merge):
            count += 1
            unverified += 1
            if count >= opts.max_in_flight:
                reason = f"{MERGE_UNVERIFIED}#{merge.number}"
                return (
                    count,
                    unverified,
                    InFlight(False, reason, queued, unverified),
                )
    return count, unverified, None


def in_flight(repo: str, **kwargs: Any) -> InFlight:
    opts = _InFlightOptions(**kwargs)
    owner, name = _gh.split_repo(repo)
    if not opts.agent_identity:
        return InFlight(False, "agent-identity-unconfigured")
    if opts.merged_since is None:
        return InFlight(False, "merged-since-unset")
    if opts.merged_since.utcoffset() is None:
        return InFlight(False, "merged-since-not-timezone-aware")
    human = _gh.human_reader(
        repo, opts.agent_identity, opts.self_logins, opts.permission
    )
    queued: frozenset[int] | None = None
    try:
        queued, count, blocked = _count_queued_entries(owner, name, opts)
        if blocked is not None:
            return blocked
        merges = _merged_since(owner, name, opts.branch, opts.merged_since)
        if merges is None:
            return InFlight(False, "merged-history-truncated", queued)
        count, unverified, blocked = _count_unverified_merges(
            merges, human, opts, queued, count
        )
        if blocked is not None:
            return blocked
    except _types.PolicyReadError as exc:
        return InFlight(False, f"unreadable: {exc}", queued)
    return InFlight(True, None, queued, unverified, count)


ENTRY_HOLD_QUERY = (
    "query PolicyEntryHold($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){number labels(first:100){totalCount nodes{name}} "
    "timelineItems(itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT],last:1){nodes{"
    "... on AddedToMergeQueueEvent{createdAt}}}}}}"
)


def _member_discussion(
    owner: str, name: str, number: int, identity: str
) -> Iterator[dict[str, Any]]:
    for item in _lane._people_discussion(owner, name, number, identity):
        if (
            str(item.get("author_association") or "").upper()
            in _types.BLOCKER_ASSOCIATIONS
        ):
            yield item


def _discussion_login(item: dict[str, Any]) -> str:
    return str((_gh.rest_actor(item.get("user")) or {}).get("login") or "unknown")


def _human_blockers(owner: str, name: str, number: int, identity: str) -> list[str]:
    return sorted(
        {
            _discussion_login(item)
            for item in _member_discussion(owner, name, number, identity)
            if has_blocking_text(body := str(item.get("body") or ""))
            or has_blocking_severity(body)
        }
    )


def _opt_in_hold(
    owner: str,
    name: str,
    pr: dict[str, Any],
    enqueued_at: Any,
    human: Callable[[Any], bool],
) -> str | None:
    labels = _issue_status._label_names(pr)
    if labels is None:
        raise _types.PolicyReadError(f"#{pr.get('number')}: labels unreadable")
    number = int(pr.get("number") or 0)
    at = _gh.parse_time(enqueued_at)
    reads = _issue_status.TrustReads(owner, name, human, {})
    events = sorted(
        (
            e
            for e in reads.timeline(number)
            if e.get("event") in ("labeled", "unlabeled")
            and json_object(e.get("label")).get("name") == _types.OPT_IN_LABEL
        ),
        key=lambda e: _gh.parse_time(e.get("created_at")),
    )
    present = False
    for event in events:
        if _gh.parse_time(event.get("created_at")) > at:
            break
        present = event.get("event") == "labeled"
    if _types.OPT_IN_LABEL not in labels:
        return "opt-in-label-removed" if present else None
    if events and events[-1].get("event") == "unlabeled":
        return "opt-in-label-removed"
    if not any(_gh.parse_time(e.get("created_at")) > at for e in events):
        return None
    untrusted = _issue_status._label_provenance(
        reads, number, _types.OPT_IN_LABEL, None
    )
    return f"opt-in-label:{untrusted}" if untrusted else None


@dataclass(frozen=True)
class _EntryHoldOptions:
    self_logins: Collection[str] = frozenset()
    permission: _gh.Permission | None = None
    queued: bool = True
    authority: str | None = None


def entry_hold(repo: str, number: int, identity: str, **kwargs: Any) -> str | None:
    from babysit_merge import (
        hold_labels,
        human_gated_label,
        merge_hold_label,
    )
    from babysit_postmerge import PostMergeReadError

    opts = _EntryHoldOptions(**kwargs)
    owner, name = _gh.split_repo(repo)
    human = _gh.human_reader(repo, identity, opts.self_logins, opts.permission)
    try:
        data = _gh.gh_query(ENTRY_HOLD_QUERY, f"#{number}", o=owner, r=name, n=number)
        pr = json_object(json_object(data.get("repository")).get("pullRequest"))
        labels = _issue_status._label_names(pr)
        events = json_array(json_object(pr.get("timelineItems")).get("nodes"))
        if labels is None or (opts.queued and not events):
            return "unreadable"
        if held_by := merge_hold_label(
            labels, human_gated=human_gated_label(repo), holds=hold_labels(repo)
        ):
            return held_by
        if opts.authority != _models.PR_MERGE and (
            blockers := _human_blockers(owner, name, number, identity)
        ):
            return f"human-blocking-comment:{','.join(blockers)}"
        if not opts.queued:
            return None
        return _opt_in_hold(
            owner, name, pr, json_object(events[-1]).get("createdAt"), human
        )
    except (_types.PolicyReadError, PostMergeReadError) as exc:
        return f"unreadable: {exc}"


__all__ = (
    "ENTRY_HOLD_QUERY",
    "FLIGHT_COUNTED",
    "MERGE_QUEUE",
    "RECENT_MERGES_QUERY",
    "AutoMerge",
    "InFlight",
    "_discussion_login",
    "_human_blockers",
    "_member_discussion",
    "_merged_page",
    "_merged_since",
    "_opt_in_hold",
    "actor_key",
    "derive_auto_merge",
    "entry_hold",
    "in_flight",
)
