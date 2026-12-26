from __future__ import annotations

import importlib
from collections.abc import Callable, Collection, Mapping, Sequence
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from typing import Any

import babysit_merge_policy_dependabot_files as _dependabot_files
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_lane as _lane
import babysit_merge_policy_models as _models
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_standards as _standards
import babysit_merge_policy_types as _types
import babysit_whole_review as whole_review
from babysit_util import dig, is_json_array, json_array, json_object

ACTIVITY_EVENTS = frozenset(
    {
        "commented",
        "reviewed",
        "line-commented",
        "labeled",
        "unlabeled",
        "renamed",
        "review_requested",
        "ready_for_review",
        "reopened",
        "head_ref_force_pushed",
    }
)


def _untrusted_hold(event: Mapping[str, Any], act: Mapping[str, Any]) -> bool:
    return (
        str(act.get("author_association") or "").upper() in _types.BLOCKER_ASSOCIATIONS
        and event.get("event") == "reviewed"
        and str(act.get("state") or "").lower() == "changes_requested"
    )


def trusted_activity(
    pr: Mapping[str, Any],
    timeline: Sequence[Any],
    actor_ids: Collection[int],
) -> str:
    stamps = [_gh.parse_time(pr.get("created_at"))]
    for raw in timeline:
        event = json_object(raw)
        if event.get("event") not in ACTIVITY_EVENTS:
            continue
        acts = (
            [(json_object(c).get("user"), json_object(c)) for c in event["comments"]]
            if is_json_array(event.get("comments"))
            else [(event.get("actor") or event.get("user"), event)]
        )
        for who, act in acts:
            uid = json_object(who).get("id")
            if type(uid) is not int:
                raise _types.PolicyReadError(
                    f"{event.get('event')} event actor unreadable"
                )
            if uid not in actor_ids and not _untrusted_hold(event, act):
                continue
            times = [
                act.get(k)
                for k in ("created_at", "updated_at", "submitted_at")
                if act.get(k) is not None
            ]
            if not times:
                raise _types.PolicyReadError(
                    f"{event.get('event')} event time unreadable"
                )
            stamps.extend(_gh.parse_time(t) for t in times)
    return max(stamps).isoformat()


def _default_false() -> bool:
    return False


@dataclass(frozen=True)
class _AdoptionOptions:
    activity: Callable[[], Any]
    idle_hours: int | None
    owner_ids: Collection[int]
    human_gated: str | None
    now: datetime
    queued_at_head: Callable[[], bool] = _default_false
    toggled_at_head: Callable[[], bool] = _default_false
    hold_labels: Sequence[str] | None = field(default_factory=_types.merge_hold_labels)


def _adoption_precheck(pr: Mapping[str, Any], opts: _AdoptionOptions) -> str | None:
    user = json_object(pr.get("user"))
    uid = user.get("id")
    if (
        user.get("type") not in ("User", "Bot")
        or type(uid) is not int
        or uid not in opts.owner_ids
    ):
        return _standards.AUTHOR_NOT_OWNER
    if pr.get("draft") is not False:
        return "draft"
    if opts.idle_hours is None:
        return "idle-hours-invalid"
    if not opts.human_gated:
        return "human-gated-label-unresolved"
    if opts.hold_labels is None:
        return "merge-hold-labels-unresolved"
    labels = {
        str(json_object(label).get("name") or "").casefold()
        for label in json_array(pr.get("labels"))
    }
    gated = (opts.human_gated, _models.DEFAULT_HUMAN_GATED_LABEL)
    held = next(
        (h for h in (*opts.hold_labels, *gated) if h.casefold() in labels),
        None,
    )
    return f"hold-label:{held}" if held else None


def adoption_refusal(
    pr: Mapping[str, Any],
    head_committed: Callable[[], Any],
    **kwargs: Any,
) -> str | None:
    opts = _AdoptionOptions(**kwargs)
    refusal = _adoption_precheck(pr, opts)
    idle_hours = opts.idle_hours
    if refusal is not None or idle_hours is None:
        return refusal or "idle-hours-invalid"
    if json_object(pr.get("user")).get("type") == "Bot":
        return None

    def idle(read: Callable[[], Any]) -> bool:
        try:
            return opts.now - _gh.parse_time(read()) >= timedelta(hours=idle_hours)
        except _types.PolicyReadError:
            return False

    if (
        not idle(opts.activity)
        and not opts.queued_at_head()
        and not opts.toggled_at_head()
    ):
        return "updated-fresh"
    if not idle(head_committed):
        return "head-fresh"
    return None


def _head_committed(owner: str, name: str, pr: Mapping[str, Any]) -> Any:
    sha = str(json_object(pr.get("head")).get("sha") or "")
    status, payload = _gh.get(f"repos/{owner}/{name}/commits/{sha}")
    commit = json_object(payload) if status == 200 else {}
    if not _types.SHA_RE.fullmatch(sha) or commit.get("sha") != sha:
        raise _types.PolicyReadError(
            f"head commit {sha!r} unreadable (status {status})"
        )
    return dig(commit, "commit", "committer", "date")


def lane_queued_at_head(
    repo: str, number: int, branch: str, identity: str, head: str
) -> bool:
    from babysit_postmerge_models import PostMergeReadError

    postmerge = importlib.import_module("babysit_postmerge")

    try:
        return bool(
            _types.SHA_RE.fullmatch(head)
            and number in postmerge.identity_queue(repo, branch, identity)[0]
            and postmerge.read_pin(repo, number, identity, alone=True) == head
        )
    except PostMergeReadError:
        return False


def lane_toggled_at_head(
    repo: str, number: int, identity: str, head: str, node_id: str
) -> bool:
    owner, name = _gh.split_repo(repo)
    try:
        comments = _gh.paginated(
            f"repos/{owner}/{name}/issues/{number}/comments?per_page=100",
            f"#{number} comments",
        )
        mine = [
            item
            for item in comments
            if _queue.actor_key(_gh.rest_actor(item.get("user"))) == identity.casefold()
            and whole_review.RISK_MARKER
            in [line.rstrip() for line in str(item.get("body") or "").split("\n")[:2]]
        ]
        newest = max(mine, key=lambda c: str(c.get("created_at")), default=None)
        body = (newest or {}).get("body")
        stamps = [at for sha, at in whole_review.records(body) if sha == head]
        if not _types.SHA_RE.fullmatch(head) or not stamps:
            return False
        stamps = whole_review.toggled(node_id, identity, stamps)
        return bool(
            stamps and _lane._quiet_since(owner, name, number, identity, min(stamps))
        )
    except (_types.PolicyReadError, ValueError):
        return False


REQUEUE_ADOPTION = "requeue-after-ejection"


FRESH_REFUSALS = ("updated-fresh", "head-fresh")


def ejected_enqueue(repo: str, number: int) -> Any:
    babysit_merge = importlib.import_module("babysit_merge")

    queue = babysit_merge.read_merge_queue(repo, number)
    return None if queue.get("readError") else queue.get("ejectedEnqueue")


def requeued_by_person(
    ejected: Any,
    *,
    human_ids: Collection[int],
    head_last_seen: Callable[[], Any],
    queued_at_head: Callable[[], bool],
    quiet_since: Callable[[datetime], bool],
) -> bool:
    item = json_object(ejected)
    enqueue = json_object(item.get("enqueue"))
    ids = [
        json_object(enqueue.get(who)).get("databaseId") for who in ("actor", "enqueuer")
    ]
    if not all(type(i) is int and i in human_ids for i in ids):
        return False
    requeued = item.get("requeued")
    if requeued is not False and not (requeued is True and queued_at_head()):
        return False
    try:
        _gh.parse_time(item.get("removedAt"))
        enqueued = _gh.parse_time(enqueue.get("createdAt"))
        return _gh.parse_time(head_last_seen()) <= enqueued and quiet_since(enqueued)
    except _types.PolicyReadError:
        return False


def _head_last_seen(owner: str, name: str, pr: Mapping[str, Any]) -> str:
    head = json_object(pr.get("head"))
    sha, ref = str(head.get("sha") or ""), head.get("ref")
    if not _types.SHA_RE.fullmatch(sha) or not isinstance(ref, str) or not ref:
        raise _types.PolicyReadError(f"head {sha!r} on {ref!r} unreadable")
    status, payload = _gh.get(
        f"repos/{owner}/{name}/commits/{sha}/check-suites"
        f"?app_id={_dependabot_files.ACTIONS_APP_ID}&per_page=100"
    )
    listing = json_object(payload)
    suites = json_array(listing.get("check_suites"))
    if status != 200 or listing.get("total_count") != len(suites):
        raise _types.PolicyReadError(
            f"head {sha} check suites unreadable (status {status})"
        )
    seen = [
        json_object(s).get("created_at")
        for s in suites
        if json_object(s).get("head_branch") == ref
    ]
    if not seen:
        raise _types.PolicyReadError(f"head {sha} has no check suite on {ref}")
    return max(seen, key=_gh.parse_time)


__all__ = (
    "ACTIVITY_EVENTS",
    "FRESH_REFUSALS",
    "REQUEUE_ADOPTION",
    "_head_committed",
    "_head_last_seen",
    "_untrusted_hold",
    "adoption_refusal",
    "ejected_enqueue",
    "lane_queued_at_head",
    "lane_toggled_at_head",
    "requeued_by_person",
    "trusted_activity",
)
