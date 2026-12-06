"""Recent merges, auto-merge derivation, in-flight capacity, and queue entry holds."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Collection, Iterator, Mapping
from dataclasses import dataclass, field
from datetime import datetime
from functools import partial
from types import ModuleType
from typing import Any

from babysit_merge_policy_gh import Permission
from babysit_merge_policy_types import MERGED_PAGE_SIZE


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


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
        if _p()._time(pr.get("updatedAt")) < since:
            return True
        if _p()._time(pr.get("mergedAt")) >= since:
            found.append(pr)
    return False


def _merged_since(
    owner: str, name: str, branch: str, since: datetime
) -> list[dict[str, Any]] | None:
    """Pull requests merged into `branch` at or after `since`, as the post-merge
    check counts them. Read newest update first until one was last updated
    before `since` (a merge updates the PR, so every PR merged since then comes
    first) or the history ends; a PR merged earlier and updated since is
    skipped. A PR updated mid-read jumps to page 1 and can slip past a walk of
    more than one page, so page 1 is then read again and a merge there the
    walk missed is added: pages follow the update time, so a PR the walk
    skipped can only have moved to the front. None when the page limit is
    reached first."""
    found: list[dict[str, Any]] = []
    cursor: str | None = None
    pages_read = 0
    for page_num in range(1, _p().MERGED_PAGE_LIMIT + 1):
        pages_read = page_num
        nodes, info = _p()._merged_page(owner, name, branch, cursor)
        done = _collect_merged_nodes(nodes, since, found)
        if done or not _p()._has_next_page(info, "merged pull requests"):
            break
        cursor = info.get("endCursor")
        if not isinstance(cursor, str) or not cursor:
            raise _p().PolicyReadError(
                "merged pull requests: a next page with no cursor"
            )
    else:
        return None
    if pages_read > 1:
        numbers = {pr.get("number") for pr in found}
        for pr in _p()._merged_page(owner, name, branch, None)[0]:
            if _p()._time(pr.get("updatedAt")) < since:
                break
            if (
                _p()._time(pr.get("mergedAt")) >= since
                and pr.get("number") not in numbers
            ):
                found.append(pr)
    return found


def _merged_page(
    owner: str, name: str, branch: str, cursor: str | None
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    data = _p()._graphql(
        _p().RECENT_MERGES_QUERY,
        "merged pull requests",
        o=owner,
        r=name,
        b=branch,
        c=cursor,
    )
    page = _p().json_object(
        _p().json_object(data.get("repository")).get("pullRequests")
    )
    info = page.get("pageInfo")
    if not _p().is_json_array(page.get("nodes")) or not _p().is_json_object(info):
        raise _p().PolicyReadError("merged pull requests: no page")
    return [_p().json_object(pr) for pr in page["nodes"]], info


@dataclass(frozen=True)
class AutoMerge:
    """A merged pull request a human did not land: its merge-queue enqueue was
    not a human's, or it bypassed the queue and its `mergedBy` is not human."""

    number: int
    merge_commit: str | None
    head_ref_oid: str | None
    merged_at: str | None
    url: str | None = None
    by_identity: bool = False
    queued: bool = True


def actor_key(actor: Any) -> str:
    """A GraphQL actor in REST spelling, compared exactly: a `Bot` login gains
    the `[bot]` suffix GraphQL omits, and any other type keeps its login, so a
    User who owns the bare slug `app` is never the App `app[bot]`."""
    item = _p().json_object(actor)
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
    """The one derivation `in_flight` and the post-merge check share.

    A merge whose latest `AddedToMergeQueueEvent` has a null or non-human
    `actor` or `enqueuer` is an AutoMerge. A merge with no queue event bypassed
    the queue: it is the warning `unqueued-merge:#N` when its `mergedBy` is
    human, and an AutoMerge (`queued` False) when that is null or non-human.
    A human enqueue is None. With `lane_merges_only` (the pr-merge lane), an
    AutoMerge the identity did not land is None too: another App's own
    enqueue, such as a release PR, is not the lane's to judge."""
    number = pr.get("number")
    events = _p().json_array(_p().json_object(pr.get("timelineItems")).get("nodes"))
    if events:
        event = _p().json_object(events[-1])
        actors = (event.get("actor"), event.get("enqueuer"))
        if all(human(a) for a in actors):
            return None
    else:
        actors = (pr.get("mergedBy"),)
        if human(actors[0]):
            return f"unqueued-merge:#{number}"
    if not isinstance(number, int) or isinstance(number, bool):
        raise _p().PolicyReadError(f"merged pull request: no number {number!r}")
    by_identity = identity.strip().casefold() in {_p().actor_key(a) for a in actors}
    if lane_merges_only and not by_identity:
        return None
    return _p().AutoMerge(
        number=number,
        merge_commit=_p().json_object(pr.get("mergeCommit")).get("oid"),
        head_ref_oid=pr.get("headRefOid"),
        merged_at=pr.get("mergedAt"),
        url=pr.get("url"),
        by_identity=by_identity,
        queued=bool(events),
    )


@dataclass(frozen=True)
class InFlight:
    """`queued` holds every merge-queue entry's pull request number, or None
    when the queue was not read whole; `unverified` counts the unverified
    auto-merges read, all of them when clear; `count` the merges in flight
    when clear (`max_in_flight` or more when not)."""

    clear: bool
    reason: str | None
    queued: frozenset[int] | None = field(default=None, compare=False)
    unverified: int = field(default=0, compare=False)
    count: int = field(default=0, compare=False)


@dataclass(frozen=True)
class _InFlightOptions:
    agent_identity: str | None
    self_logins: Collection[str] = frozenset()
    permission: Permission | None = None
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
    data = _p()._graphql(
        _p().MERGE_QUEUE, "merge queue", o=owner, r=name, b=opts.branch
    )
    queue = _p().json_object(_p().json_object(data.get("repository")).get("mergeQueue"))
    entries = _p().json_object(queue.get("entries"))
    nodes = [_p().json_object(n) for n in _p().json_array(entries.get("nodes"))]
    if not queue or entries.get("totalCount") != len(nodes):
        return None, 0, _p().InFlight(False, "merge-queue-unreadable")
    numbers = [_p().json_object(n.get("pullRequest")).get("number") for n in nodes]
    queued = frozenset(numbers) if all(type(n) is int for n in numbers) else None
    count = 0
    for entry, number in zip(nodes, numbers, strict=True):
        enqueuer = _p().json_object(entry.get("enqueuer"))
        if not enqueuer:
            return (
                queued,
                count,
                _p().InFlight(False, f"entry-enqueuer-unknown:#{number}", queued),
            )
        if _p()._login_key(enqueuer.get("login")) == _p()._login_key(
            opts.agent_identity
        ):
            count += 1
            if count >= opts.max_in_flight:
                return (
                    queued,
                    count,
                    _p().InFlight(False, f"identity-entry-queued:#{number}", queued),
                )
    return queued, count, None


def _count_unverified_merges(
    merges: list[dict[str, Any]],
    human: Callable[[Any], bool],
    opts: _InFlightOptions,
    state: tuple[frozenset[int] | None, int],
) -> tuple[int, int, InFlight | None]:
    queued, count = state
    unverified = 0
    assert opts.agent_identity is not None
    for pr in merges:
        merge = _p().derive_auto_merge(
            pr,
            human,
            opts.agent_identity,
            lane_merges_only=opts.lane_merges_only,
        )
        if not isinstance(merge, _p().AutoMerge):
            continue
        if opts.verified is None or not opts.verified(merge):
            count += 1
            unverified += 1
            if count >= opts.max_in_flight:
                reason = f"unverified-auto-merge:#{merge.number}"
                return (
                    count,
                    unverified,
                    _p().InFlight(False, reason, queued, unverified),
                )
    return count, unverified, None


def in_flight(repo: str, **kwargs: Any) -> InFlight:
    """Clear only while the merges in flight number fewer than
    `max_in_flight`: the agent identity's merge-queue entries plus every
    auto-merge (`derive_auto_merge`: a non-human enqueue, or a queue-bypassing
    merge by a non-human; with `lane_merges_only`, only the identity's)
    merged into `branch` since `merged_since` and not verified. The reason
    names the entry or merge that reached the count. Any queue entry with an
    unknown enqueuer is not clear. With no floor it is not clear and reads
    nothing; a history the read cannot reach the floor or end of is not
    clear. `verified` judges one auto-merge; without it none is."""
    opts = _InFlightOptions(**kwargs)
    owner, name = _p()._split_repo(repo)
    if not opts.agent_identity:
        return _p().InFlight(False, "agent-identity-unconfigured")
    if opts.merged_since is None:
        return _p().InFlight(False, "merged-since-unset")
    if opts.merged_since.utcoffset() is None:
        return _p().InFlight(False, "merged-since-not-timezone-aware")
    human = partial(
        _p().is_human,
        repo=repo,
        agent_identity=opts.agent_identity,
        self_logins=opts.self_logins,
        permission=opts.permission or _p().permission_reader(repo),
    )
    queued: frozenset[int] | None = None
    unverified = 0
    try:
        queued, count, blocked = _count_queued_entries(owner, name, opts)
        if blocked is not None:
            return blocked
        merges = _p()._merged_since(owner, name, opts.branch, opts.merged_since)
        if merges is None:
            return _p().InFlight(False, "merged-history-truncated", queued)
        count, unverified, blocked = _count_unverified_merges(
            merges, human, opts, (queued, count)
        )
        if blocked is not None:
            return blocked
    except _p().PolicyReadError as exc:
        return _p().InFlight(False, f"unreadable: {exc}", queued, unverified)
    return _p().InFlight(True, None, queued, unverified, count)


ENTRY_HOLD_QUERY = (
    "query PolicyEntryHold($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){number labels(first:100){totalCount nodes{name}} "
    "timelineItems(itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT],last:1){nodes{"
    "... on AddedToMergeQueueEvent{createdAt}}}}}}"
)


def _member_discussion(
    owner: str, name: str, number: int, identity: str
) -> Iterator[dict[str, Any]]:
    """Each human's comment, review or inline comment on the pull request. Only
    an owner, member or collaborator counts: on a public repository anyone can
    comment, and a stranger's text must not dequeue the identity's entry."""
    for item in _p()._people_discussion(owner, name, number, identity):
        if (
            str(item.get("author_association") or "").upper()
            in _p().BLOCKER_ASSOCIATIONS
        ):
            yield item


def _discussion_login(item: dict[str, Any]) -> str:
    return str((_p()._rest_actor(item.get("user")) or {}).get("login") or "unknown")


def _human_blockers(owner: str, name: str, number: int, identity: str) -> list[str]:
    """Logins of members whose item on the pull request reads as blocking, by
    the autopilot tier's predicates."""
    return sorted(
        {
            _p()._discussion_login(item)
            for item in _p()._member_discussion(owner, name, number, identity)
            if _p().has_blocking_text(body := str(item.get("body") or ""))
            or _p().has_blocking_severity(body)
        }
    )


def _opt_in_hold(
    owner: str,
    name: str,
    pr: dict[str, Any],
    enqueued_at: Any,
    human: Callable[[Any], bool],
) -> str | None:
    """Why the opt-in label no longer stands as it did at enqueue: it was on
    the pull request then and is gone now, or it changed since and its latest
    application is not a human's in person (`_label_provenance`, with
    `merge.vouch-provenance-hold` on), so a non-human cannot restore an
    opt-in a human revoked."""
    labels = _p()._label_names(pr)
    if labels is None:
        raise _p().PolicyReadError(f"#{pr.get('number')}: labels unreadable")
    number = int(pr.get("number") or 0)
    at = _p()._time(enqueued_at)
    timelines: dict[int, list[dict[str, Any]]] = {}
    events = sorted(
        (
            e
            for e in _p()._timeline(owner, name, number, timelines)
            if e.get("event") in ("labeled", "unlabeled")
            and _p().json_object(e.get("label")).get("name") == _p().OPT_IN_LABEL
        ),
        key=lambda e: _p()._time(e.get("created_at")),
    )
    present = False
    for event in events:
        if _p()._time(event.get("created_at")) > at:
            break
        present = event.get("event") == "labeled"
    if _p().OPT_IN_LABEL not in labels:
        return "opt-in-label-removed" if present else None
    if events and events[-1].get("event") == "unlabeled":
        return "opt-in-label-removed"
    if not any(_p()._time(e.get("created_at")) > at for e in events):
        return None
    untrusted = _p()._label_provenance(
        owner, name, number, _p().OPT_IN_LABEL, None, human, timelines
    )
    return f"opt-in-label:{untrusted}" if untrusted else None


@dataclass(frozen=True)
class _EntryHoldOptions:
    self_logins: Collection[str] = frozenset()
    permission: Permission | None = None
    queued: bool = True
    authority: str | None = None


def entry_hold(repo: str, number: int, identity: str, **kwargs: Any) -> str | None:
    """Why a queued entry of the agent identity must leave the queue (D3): a
    merge-hold label (`hold_labels`) or the human-gated label, a human
    blocking comment, or the opt-in
    label removed since the enqueue or put back by a non-human. An unreadable
    entry is a hold. Not `queued` (a pull request never enqueued, as the
    gate's capped close reads it), no queue event is needed and the opt-in
    label is not compared; a failed read still holds. The pr-merge lane's
    `authority` reads no comment: its arm path holds on labels alone, and a
    wider read would dequeue what the next run arms again."""
    from babysit_merge import (
        hold_labels,
        human_gated_label,
        merge_hold_label,
    )
    from babysit_postmerge import PostMergeReadError

    opts = _EntryHoldOptions(**kwargs)
    owner, name = _p()._split_repo(repo)
    human = partial(
        _p().is_human,
        repo=repo,
        agent_identity=identity,
        self_logins=opts.self_logins,
        permission=opts.permission or _p().permission_reader(repo),
    )
    try:
        data = _p()._graphql(
            _p().ENTRY_HOLD_QUERY, f"#{number}", o=owner, r=name, n=number
        )
        pr = _p().json_object(
            _p().json_object(data.get("repository")).get("pullRequest")
        )
        labels = _p()._label_names(pr)
        events = _p().json_array(_p().json_object(pr.get("timelineItems")).get("nodes"))
        if labels is None or (opts.queued and not events):
            return "unreadable"
        if held_by := merge_hold_label(
            labels, human_gated=human_gated_label(repo), holds=hold_labels(repo)
        ):
            return held_by
        if opts.authority != _p().PR_MERGE and (
            blockers := _p()._human_blockers(owner, name, number, identity)
        ):
            return f"human-blocking-comment:{','.join(blockers)}"
        if not opts.queued:
            return None
        return _p()._opt_in_hold(
            owner, name, pr, _p().json_object(events[-1]).get("createdAt"), human
        )
    except (_p().PolicyReadError, PostMergeReadError) as exc:
        return f"unreadable: {exc}"


__all__ = (
    "MERGE_QUEUE",
    "RECENT_MERGES_QUERY",
    "_merged_since",
    "_merged_page",
    "AutoMerge",
    "actor_key",
    "derive_auto_merge",
    "InFlight",
    "in_flight",
    "ENTRY_HOLD_QUERY",
    "_member_discussion",
    "_discussion_login",
    "_human_blockers",
    "_opt_in_hold",
    "entry_hold",
)
