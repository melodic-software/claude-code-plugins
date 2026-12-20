"""Lane PR discussion quietness, lane eligibility, and issue recheck."""

from __future__ import annotations

from collections.abc import Callable, Collection, Iterator, Mapping, Sequence
from dataclasses import dataclass, field
from datetime import UTC, datetime
from functools import partial
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from babysit_merge_policy_eligibility import Eligibility
    from babysit_merge_policy_gh import Permission
import babysit_merge_policy_adoption as _adoption
import babysit_merge_policy_cost as _cost
import babysit_merge_policy_eligibility as _eligibility
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_issue_status as _issue_status
import babysit_merge_policy_standards as _standards
import babysit_merge_policy_types as _types
import babysit_merge_policy_vouch as _vouch
from babysit_classify import actor_kind
from babysit_util import json_object


def _discussion(owner: str, name: str, number: int) -> list[dict[str, Any]]:
    """Every comment, review and inline review comment on the pull request,
    over REST."""
    return [
        item
        for kind in ("issues/{n}/comments", "pulls/{n}/reviews", "pulls/{n}/comments")
        for item in _gh._paginated(
            f"repos/{owner}/{name}/{kind.format(n=number)}?per_page=100",
            f"#{number} {kind.split('/')[-1]}",
        )
    ]


def _people_discussion(
    owner: str, name: str, number: int, identity: str
) -> Iterator[dict[str, Any]]:
    """Each `_discussion` item a person wrote: not the agent identity, an
    automation account or a bot."""
    skip = {_gh._login_key(identity), *_types.AUTOMATION_LOGINS}
    for item in _discussion(owner, name, number):
        author = _gh._rest_actor(item.get("user"))
        login = str((author or {}).get("login") or "")
        if (
            actor_kind({"author": author}) == "human"
            and _gh._login_key(login) not in skip
        ):
            yield item


def _quiet_since(
    owner: str, name: str, number: int, identity: str, since: datetime
) -> bool:
    """Whether no person has commented, reviewed or commented inline on the
    pull request at or after `since`, by when it was created, edited or
    submitted. The agent identity, automation accounts and bots do not count;
    a person's item with no readable time does. An unreadable discussion
    raises."""
    for item in _people_discussion(owner, name, number, identity):
        stamps = [item.get(k) for k in ("created_at", "updated_at", "submitted_at")]
        stamps = [s for s in stamps if s]
        if not stamps or any(_gh._time(s) >= since for s in stamps):
            return False
    return True


def _default_false() -> bool:
    return False


def _default_none() -> Any:
    return None


def _default_hold_labels() -> tuple[str, ...]:
    import babysit_merge_policy as _policy

    return _policy.MERGE_HOLD_LABELS


@dataclass(frozen=True)
class _LaneEligibilityOptions:
    pr: Mapping[str, Any]
    denied_paths: Collection[str]
    agent_identity: str | None
    self_logins: Collection[str] = frozenset()
    permission: Permission | None = None
    adoption_idle_hours: int | None = None
    adoption_owner_ids: Collection[int] = ()
    spec_from_body_ids: Collection[int] = ()
    human_gated: str | None = None
    now: datetime | None = None
    queued_at_head: Callable[[], bool] = _default_false
    adoption_human_ids: Collection[int] = ()
    hold_labels: Sequence[str] | None = field(default_factory=_default_hold_labels)
    ejected_enqueue: Callable[[], Any] = _default_none
    toggled_at_head: Callable[[], bool] = _default_false
    issue_holds: Collection[str] = ()
    issue_status: Callable[[int], str | None] | None = None


def _lane_adoption(
    owner: str,
    name: str,
    number: int,
    node: Mapping[str, Any],
    opts: _LaneEligibilityOptions,
) -> tuple[str | None, Eligibility | None]:
    if _vouch._lane_authored(node, opts.agent_identity):
        return None, None

    def committed() -> Any:
        return _adoption._head_committed(owner, name, opts.pr)

    not_adopted = _adoption.adoption_refusal(
        opts.pr,
        committed,
        activity=lambda: max(
            _adoption.trusted_activity(
                opts.pr,
                _issue_status._timeline(owner, name, number, {}),
                opts.adoption_owner_ids,
            ),
            _adoption._head_last_seen(owner, name, opts.pr),
            key=_gh._time,
        ),
        idle_hours=opts.adoption_idle_hours,
        owner_ids=opts.adoption_owner_ids,
        human_gated=opts.human_gated,
        now=opts.now or datetime.now(UTC),
        queued_at_head=opts.queued_at_head,
        toggled_at_head=opts.toggled_at_head,
        hold_labels=opts.hold_labels,
    )
    if not_adopted == _standards.AUTHOR_NOT_OWNER:
        return None, _eligibility.Eligibility(False, "not-lane-authored")
    if not_adopted in _adoption.FRESH_REFUSALS and _adoption.requeued_by_person(
        opts.ejected_enqueue(),
        human_ids=opts.adoption_human_ids,
        head_last_seen=lambda: _adoption._head_last_seen(owner, name, opts.pr),
        queued_at_head=opts.queued_at_head,
        quiet_since=lambda since: _quiet_since(
            owner, name, number, str(opts.agent_identity or ""), since
        ),
    ):
        return _adoption.REQUEUE_ADOPTION, None
    if not_adopted:
        return None, _eligibility.Eligibility(False, f"not-adopted:{not_adopted}")
    return f"idle-owner:{opts.adoption_idle_hours}h", None


def lane_eligibility(repo: str, number: int, **kwargs: Any) -> Eligibility:
    """Whether the pr-merge lane may consider a pull request: not a fork or a
    dependency manager's, opened by the agent identity or adopted
    (`adoption_refusal`, with `adoption_idle_hours`, `adoption_owner_ids`,
    the resolved `human_gated` label, `hold_labels`, `queued_at_head` and
    `toggled_at_head`; None or empty
    adopts nothing; a refusal only for not being idle is excused by
    `requeued_by_person` over `ejected_enqueue()` and `adoption_human_ids`),
    exactly one linked
    issue in this repository (`_linked_issue`; the verifier verdict binds to
    it), and a diff
    touching no `merge.diff-check.denied-paths`. Such a pull request is
    class `LANE_CLASS`; no `work-class:` label is read, but the linked issue
    must clear the trust hold (`trust_refusal`, as `eligibility` reads it,
    a human judged with `agent_identity`, `self_logins` and `permission`)
    and carry none of `issue_holds` nor a held `issue_status`
    (`issue_hold_refusal`; empty `issue_holds` refuses).
    `pr` is the REST record, whose `changed_files` the file listing must
    reach. A hold on the pull request (the hold label) is the gate's, and
    adoption's too."""
    opts = _LaneEligibilityOptions(**kwargs)
    owner, name = _gh._split_repo(repo)
    issue_number = None
    adoption = None
    body_is_intent = False
    try:
        data = _gh._graphql(
            _eligibility.ELIGIBILITY, f"#{number}", o=owner, r=name, n=number
        )
        node = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not node:
            return _eligibility.Eligibility(False, "pull-request-unreadable")
        foreign = _cost._foreign_refusal(node, owner)
        if foreign:
            return _eligibility.Eligibility(False, foreign)
        adoption, rejected = _lane_adoption(owner, name, number, node, opts)
        if rejected is not None:
            return rejected
        issue, refusal = _eligibility._linked_issue(node, repo)
        if refusal is None:
            issue_number = issue["number"]
            human = partial(
                _gh.is_human,
                repo=repo,
                agent_identity=opts.agent_identity,
                self_logins=opts.self_logins,
                permission=opts.permission or _gh.permission_reader(repo),
            )
            refusal = _issue_status.trust_refusal(owner, name, issue, human, {})
            refusal = refusal or _issue_status.issue_hold_refusal(
                issue, opts.issue_holds, opts.issue_status
            )
        body_is_intent = (
            json_object(opts.pr.get("user")).get("id") in opts.spec_from_body_ids
        )
        if refusal is None or (
            adoption and body_is_intent and _eligibility.no_issue_here(refusal)
        ):
            refusal = _cost._base_refusal(owner, name, node, shared=True)
        if refusal is None:
            refusal = _cost._denied_path_refusal(
                owner, name, number, opts.pr.get("changed_files"), opts.denied_paths
            )
    except _types.PolicyReadError as exc:
        return _eligibility.Eligibility(False, f"unreadable: {exc}")
    return _eligibility.Eligibility(
        refusal is None,
        refusal,
        _cost.LANE_CLASS,
        issue_number,
        adoption=adoption,
        body_is_intent=bool(adoption) and body_is_intent,
    )


def recheck_lane_issue(
    repo: str,
    number: int,
    *,
    issue: int | None,
    holds: Collection[str] = (),
    status: Callable[[int], str | None] | None = None,
) -> str | None:
    """The linked issue read again right before the enqueue: it must still
    be the one, in this repository, that the eligibility read found (`issue`),
    since the verifier verdict binds to it, still carry none of `holds` nor a
    held `status` (`issue_hold_refusal`; empty `holds` refuses), and the base
    must still be the default branch (`_base_refusal`, read fresh)."""
    owner, name = _gh._split_repo(repo)
    try:
        data = _gh._graphql(
            _eligibility.ELIGIBILITY, f"#{number}", o=owner, r=name, n=number
        )
        node = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not node:
            return "pull-request-unreadable"
        found, refusal = _eligibility._linked_issue(node, repo)
        if issue is None and _eligibility.no_issue_here(refusal):
            return _cost._base_refusal(owner, name, node)
        if refusal:
            return refusal
        if found["number"] != issue:
            return f"closing-issue-changed:{issue}>{found['number']}"
        return _issue_status.issue_hold_refusal(
            found, holds, status
        ) or _cost._base_refusal(owner, name, node)
    except _types.PolicyReadError as exc:
        return f"unreadable: {exc}"


__all__ = (
    "_discussion",
    "_people_discussion",
    "_quiet_since",
    "lane_eligibility",
    "recheck_lane_issue",
)
