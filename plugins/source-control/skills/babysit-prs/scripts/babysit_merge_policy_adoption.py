"""Trusted PR activity, adoption refusal, and queue-toggle provenance checks."""

from __future__ import annotations

from collections.abc import Callable, Collection, Mapping, Sequence
from dataclasses import dataclass, field
from datetime import datetime, timedelta
import importlib
from typing import Any
from babysit_util import is_json_array, json_array, json_object
import babysit_merge_policy_dependabot_files as _dependabot_files
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_lane as _lane
import babysit_merge_policy_models as _models
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_standards as _standards
import babysit_merge_policy_types as _types
import babysit_whole_review as whole_review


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
    """An act by an account off the trusted-actor list that still holds the
    pull request: a changes-requested review. Only an OWNER, MEMBER or
    COLLABORATOR (`author_association`) holds: on a public repository anyone
    else's review would keep any pull request from going idle."""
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
    """When a person's pull request last moved by an account whose activity
    counts toward its idle test (#9136): its opening (`created_at`, its
    author's) and each `ACTIVITY_EVENTS` timeline event whose actor id
    (`actor`, else `user`; an inline thread's each comment by its own `user`)
    is in `actor_ids`, at its newest `created_at`, `updated_at` or
    `submitted_at`. Commits and pushes are read apart (`_head_committed`,
    `_head_last_seen`); a body edit, which names no editor here, is not read.
    Any other account's activity moves nothing, so it cannot keep the pull
    request from going idle, but for a repository member's or collaborator's
    hold (`_untrusted_hold`, owner decision Q30): its changes-requested review
    counts like a trusted account's. The lane's
    own pin and reasons comments do not count when `actor_ids` leaves the
    lane's identity out, as `trusted_actors(exclude=...)` does. An event whose
    actor id, or a counted one's time, cannot be read raises
    `PolicyReadError`, which is not idle."""
    stamps = [_gh._time(pr.get("created_at"))]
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
            stamps.extend(_gh._time(t) for t in times)
    return max(stamps).isoformat()


def _default_false() -> bool:
    return False


def _default_hold_labels() -> tuple[str, ...]:
    import babysit_merge_policy as _policy

    return _policy.MERGE_HOLD_LABELS


@dataclass(frozen=True)
class _AdoptionOptions:
    activity: Callable[[], Any]
    idle_hours: int | None
    owner_ids: Collection[int]
    human_gated: str | None
    now: datetime
    queued_at_head: Callable[[], bool] = _default_false
    toggled_at_head: Callable[[], bool] = _default_false
    hold_labels: Sequence[str] | None = field(default_factory=_default_hold_labels)


def _adoption_precheck(
    pr: Mapping[str, Any], opts: _AdoptionOptions
) -> tuple[str | None, str | None]:
    user = json_object(pr.get("user"))
    uid = user.get("id")
    kind = user.get("type")
    if kind not in ("User", "Bot") or type(uid) is not int or uid not in opts.owner_ids:
        return kind, _standards.AUTHOR_NOT_OWNER
    if pr.get("draft") is not False:
        return kind, "draft"
    if opts.idle_hours is None:
        return kind, "idle-hours-invalid"
    if not opts.human_gated:
        return kind, "human-gated-label-unresolved"
    if opts.hold_labels is None:
        return kind, "merge-hold-labels-unresolved"
    labels = {
        str(json_object(label).get("name") or "").casefold()
        for label in json_array(pr.get("labels"))
    }
    gated = (opts.human_gated, _models.DEFAULT_HUMAN_GATED_LABEL)
    held = next(
        (h for h in (*opts.hold_labels, *gated) if h.casefold() in labels),
        None,
    )
    return kind, f"hold-label:{held}" if held else None


def adoption_refusal(
    pr: Mapping[str, Any],
    head_committed: Callable[[], Any],
    **kwargs: Any,
) -> str | None:
    """Why the pr-merge lane does not adopt this REST pull request, or None
    when it does (owner decisions Q22 and 2026-10-22): not a draft; opened by
    a User or Bot whose id is in `owner_ids` (`trusted_actor_ids`; never
    matched by login); for a User, its newest activity, `activity()`
    (`trusted_activity` and the head's arrival, `_head_last_seen`; never the
    raw `updated_at`, which any commenter moves: #9136), and its head
    commit's committer date, `head_committed()`,
    read last, both at least `idle_hours` old, an unreadable one not idle;
    and no hold: one of `hold_labels` (`merge_hold_labels`; None when the
    tracker binding did not read), the resolved `human_gated` role label or that role's default name. Fresh activity is excused
    while `queued_at_head()` (`lane_queued_at_head`) or `toggled_at_head()`
    (`lane_toggled_at_head`), read only then and in that order: the lane's
    own enqueue, with nobody else speaking after its pin, and its whole-review
    record, draft toggle and the review that toggle starts."""
    opts = _AdoptionOptions(**kwargs)
    kind, refusal = _adoption_precheck(pr, opts)
    if refusal is not None:
        return refusal
    if kind == "Bot":
        return None
    idle_hours = opts.idle_hours
    if idle_hours is None:
        return "idle-hours-invalid"

    def idle(read: Callable[[], Any]) -> bool:
        try:
            return opts.now - _gh._time(read()) >= timedelta(hours=idle_hours)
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
    """The committer date of the pull request's head commit."""
    sha = str(json_object(pr.get("head")).get("sha") or "")
    status, payload = _gh._get(f"repos/{owner}/{name}/commits/{sha}")
    commit = json_object(payload) if status == 200 else {}
    if not _types.SHA_RE.fullmatch(sha) or commit.get("sha") != sha:
        raise _types.PolicyReadError(
            f"head commit {sha!r} unreadable (status {status})"
        )
    return json_object(json_object(commit.get("commit")).get("committer")).get("date")


def lane_queued_at_head(
    repo: str, number: int, branch: str, identity: str, head: str
) -> bool:
    """Whether the pull request sits in the merge queue on `branch` as the
    agent identity's own entry, enqueued at `head`, and nobody else has
    spoken since: the identity enqueued it, its newest unedited pin comment,
    posted just before the enqueue, names `head`, and no other author
    commented or reviewed after that pin (`read_pin(alone=True)`), so a
    human asking to wait still refuses. An unreadable queue, pin, comment or
    review is not queued."""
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
    """Whether the agent identity's newest reasons comment (its first or
    second line `whole_review.RISK_MARKER`) records a whole-review request at
    `head` (`whole_review.RECORD_RE`), the identity's newest conversion to
    draft of pull request `node_id` belongs to that record
    (`whole_review.toggled`), and no person has spoken since that record
    (`_quiet_since`): the record, the draft toggle and the bots' whole review
    it starts refresh `updated_at`, while a person asking to wait still
    refuses. Anyone with write access can edit the record's time; the
    conversion's server time bounds it. The comments are read first; the
    conversion and the rest of the discussion only when they hold such a
    record. Anything unreadable is not toggled."""
    owner, name = _gh._split_repo(repo)
    try:
        comments = _gh._paginated(
            f"repos/{owner}/{name}/issues/{number}/comments?per_page=100",
            f"#{number} comments",
        )
        mine = [
            item
            for item in comments
            if _queue.actor_key(_gh._rest_actor(item.get("user")))
            == identity.casefold()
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
    """`babysit_merge.read_merge_queue`'s `ejectedEnqueue` for the pull
    request, or None when the queue cannot be read."""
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
    """Whether a person's merge-queue enqueue of this head stands in for the
    idle wait (owner decision Q-REQ (a)): `ejected` (`ejected_enqueue`) is the
    enqueue whose entry the queue removed for failed checks with no head
    change since; its actor and its enqueuer are both a kind human id on the
    trusted list (`human_ids`; never a login or a GitHub type, since GitHub
    types an App's enqueuer a User); no other enqueue followed but the lane's
    own entry at this head (`queued_at_head`); GitHub had seen this head on
    the branch by the enqueue and not since (`head_last_seen`,
    `_head_last_seen`), so it is the head the person queued; and no person has
    spoken since the enqueue (`quiet_since`, `_quiet_since`), so a request to
    wait, made before or after the run failed, keeps the idle rule. Anything
    unreadable is False."""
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
        _gh._time(item.get("removedAt"))
        enqueued = _gh._time(enqueue.get("createdAt"))
        return _gh._time(head_last_seen()) <= enqueued and quiet_since(enqueued)
    except _types.PolicyReadError:
        return False


def _head_last_seen(owner: str, name: str, pr: Mapping[str, Any]) -> str:
    """When GitHub last saw the pull request's head commit arrive on its head
    branch: the newest `created_at` of GitHub Actions' check suites for that
    commit whose `head_branch` is the pull request's. GitHub sets it when a
    push arrives, unlike a commit's dates, which the pusher sets, and a head
    pushed again (reset away and pushed back) gets a newer suite. A
    `pull_request` run that a label or title edit starts adds a suite too, so
    any account's label change can delay adoption, never grant it. No such
    suite, a listing past one page, or an unreadable one raises."""
    head = json_object(pr.get("head"))
    sha, ref = str(head.get("sha") or ""), head.get("ref")
    if not _types.SHA_RE.fullmatch(sha) or not isinstance(ref, str) or not ref:
        raise _types.PolicyReadError(f"head {sha!r} on {ref!r} unreadable")
    status, payload = _gh._get(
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
    return max(seen, key=_gh._time)


__all__ = (
    "ACTIVITY_EVENTS",
    "_untrusted_hold",
    "trusted_activity",
    "adoption_refusal",
    "_head_committed",
    "lane_queued_at_head",
    "lane_toggled_at_head",
    "REQUEUE_ADOPTION",
    "FRESH_REFUSALS",
    "ejected_enqueue",
    "requeued_by_person",
    "_head_last_seen",
)
