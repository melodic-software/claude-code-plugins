"""Issue trust provenance, hold labels, and Work status field evaluation."""

from __future__ import annotations

import importlib
import re
import sys
from collections.abc import Callable, Collection, Iterable
from dataclasses import dataclass, replace
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_merge_policy_models import IssueStatusConfig, PipelineConfig


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


def _label_names(node: dict[str, Any]) -> list[str] | None:
    labels = _p().json_object(node.get("labels"))
    names = [
        _p().json_object(n).get("name") for n in _p().json_array(labels.get("nodes"))
    ]
    if labels.get("totalCount") != len(names) or not all(
        isinstance(n, str) for n in names
    ):
        return None
    return names


@dataclass(frozen=True)
class _LabelProvenanceRequest:
    owner: str
    name: str
    number: int
    label: str
    edited_at: Any
    human: Callable[[Any], bool]
    timelines: dict[int, list[dict[str, Any]]]


def _label_provenance(*args: Any, **kwargs: Any) -> str | None:
    """Why `label` on `number` is not trusted: the body must not be edited
    after its latest `labeled` event, and with `merge.vouch-provenance-hold`
    on (`_vouch_bot_hold`) that event must come from a human acting in person
    (no `performed_via_github_app`: an agent driving a human's token through
    an App is not the human)."""
    req = _LabelProvenanceRequest(*args, **kwargs)
    events = [
        e
        for e in _p()._timeline(req.owner, req.name, req.number, req.timelines)
        if e.get("event") == "labeled"
        and _p().json_object(e.get("label")).get("name") == req.label
    ]
    if not events:
        return "no-labeled-event"
    latest = max(events, key=lambda e: _p()._time(e.get("created_at")))
    actor = _p()._rest_actor(latest.get("actor"))
    labeler = (
        "labeler-not-human"
        if not req.human(actor)
        else "labeler-via-app"
        if latest.get("performed_via_github_app") is not None
        else None
    )
    if labeler and (
        not (actor and actor.get("login"))
        or _p()._vouch_bot_hold(req.owner, req.name, req.number, labeler)
    ):
        return labeler
    if req.edited_at and _p()._time(req.edited_at) > _p()._time(
        latest.get("created_at")
    ):
        return "body-edited-after-label"
    return None


def _timeline(
    owner: str, name: str, number: int, timelines: dict[int, list[dict[str, Any]]]
) -> list[dict[str, Any]]:
    if number not in timelines:
        timelines[number] = _p()._paginated(
            f"repos/{owner}/{name}/issues/{number}/timeline?per_page=100",
            f"#{number} timeline",
        )
    return timelines[number]


UNTRUSTED = re.compile("untrusted", re.IGNORECASE | re.ASCII)


def _untrusted(label: Any) -> bool:
    """`label` names untrusted work: any label holding "untrusted" in any
    ASCII case, so a variant spelling of the untrusted-provenance label
    (another separator, a dash variant, no prefix) still holds. ASCII-only,
    as the merge queue's jq `ascii_downcase` matches it, so the two agree."""
    return _p().UNTRUSTED.search(str(label or "")) is not None


def _untrusted_removed_by_non_human(
    owner: str,
    name: str,
    number: int,
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> bool:
    """The untrusted-provenance label was ever removed by a non-human, or
    through an App: an agent cannot lift the trust hold."""
    return any(
        e.get("event") == "unlabeled"
        and _p()._untrusted(_p().json_object(e.get("label")).get("name"))
        and (
            not human(_p()._rest_actor(e.get("actor")))
            or e.get("performed_via_github_app") is not None
        )
        for e in _p()._timeline(owner, name, number, timelines)
    )


def trust_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why the trust hold refuses the linked `issue` (a node read with its
    `labels`), or None: labels that cannot be read whole, a label naming
    untrusted work (`_untrusted`), or one ever removed by a non-human
    (`_untrusted_removed_by_non_human`). A failed timeline read raises
    `PolicyReadError`."""
    labels = _p()._label_names(issue)
    if labels is None:
        return "issue-labels-unreadable"
    if any(_p()._untrusted(label) for label in labels):
        return "untrusted-provenance"
    if _p()._untrusted_removed_by_non_human(
        owner, name, issue["number"], human, timelines
    ):
        return "untrusted-provenance-removed-by-non-human"
    return None


def hold_role_names(*roles: Iterable[str]) -> tuple[str, ...]:
    """The names in `roles` (each a role's mapped label and default name), in
    order, the first of each case-insensitive spelling kept."""
    seen: set[str] = set()
    names: list[str] = []
    for name in (n for role in roles for n in role):
        if name and name.casefold() not in seen:
            seen.add(name.casefold())
            names.append(name)
    return tuple(names)


def issue_hold_labels(
    config: PipelineConfig,
    roles: Collection[str] | None,
    binding_labels: Collection[str] | None,
) -> tuple[str, ...]:
    """The labels that hold a lane pull request through its linked issue,
    in order, the first of each case-insensitive spelling kept: the config's
    `issue_holds` (`ISSUE_HOLDS_KEY`), `roles`, the hold role names
    (`hold_role_labels`: the human-gated and owner-decision role labels, each
    with its default name), and the tracker seam's hold labels: the binding's
    `hold_labels` (`binding_labels`), or, when it lists none,
    `SEAM_HOLD_LABELS`, with the owner-decision role label among `roles`.
    Empty when `roles` or `binding_labels` did not resolve (None), even with
    `issue_holds`, since a default could miss a mapped hold;
    `issue_hold_refusal` refuses empty holds."""
    if not roles or binding_labels is None:
        return ()
    seam = tuple(binding_labels) or _p().SEAM_HOLD_LABELS
    return hold_role_names(config.issue_holds, roles, seam)


def with_hold_roles(
    status: IssueStatusConfig | None,
    roles: Collection[str] | None,
    binding_states: Collection[str],
    unset_holds: Collection[str] = (),
) -> IssueStatusConfig | None:
    """`status` whose hold states also hold on the tracker seam's: the
    binding's `hold_states` (`binding_states`), or, when it lists none, the
    defaults (`HOLD_STATES`) and `roles`, the hold role names. So the lane
    holds every Work status the seam holds, and its own `hold-states` too.
    `unset_holds` (`seam_unset_holds`) that `status` does not map become its
    `unset_holds`. Unchanged when `roles` did not resolve, where
    `issue_hold_labels` refuses. Each spelling is kept, since a Work status
    matches its hold state exactly."""
    if status is None or not roles:
        return status
    seam = tuple(binding_states) or (*_p().HOLD_STATES, *roles)
    holds = tuple(dict.fromkeys(n for n in (*status.hold_states, *seam) if n))
    mapped = {n.casefold() for _, group in status.labels for n in group}
    unset = tuple(n for n in unset_holds if n.casefold() not in mapped)
    if holds == status.hold_states and unset == status.unset_holds:
        return status
    return replace(status, hold_states=holds, unset_holds=unset)


def seam_unset_holds(
    config: PipelineConfig,
    roles: Collection[str] | None,
    binding_labels: Collection[str] | None,
) -> tuple[str, ...]:
    """The tracker seam's hold labels (`issue_hold_labels`) that are neither
    in the config's `issue_holds` nor among `roles`: on Work status storage
    they hold only while the issue's Work status is unset, as the seam's
    autonomous frontier reads `hold_labels`."""
    if not roles or binding_labels is None:
        return ()
    always = {n.casefold() for n in (*config.issue_holds, *roles)}
    seam = tuple(binding_labels) or _p().SEAM_HOLD_LABELS
    return tuple(n for n in hold_role_names(seam) if n.casefold() not in always)


def issue_hold_refusal(
    issue: dict[str, Any],
    holds: Collection[str],
    status: Callable[[int], str | None] | None = None,
    hold_states: Collection[str] | None = None,
    mapped: Collection[str] = (),
) -> str | None:
    """Why a hold refuses the lane's linked `issue` (a node read with its
    `labels`), or None: no hold label resolved (`issue_hold_labels`), labels
    that cannot be read whole, or a label in `holds`, matched
    case-insensitively and named; then, when `status` reads the issue's Work
    status (`issue_status_reader`), a state in `hold_states` (by default the
    reader's config's, else `HOLD_STATES`), named, or a read that raises
    `PolicyReadError`. With a Work status reader, a hold label `models.issue-status`
    maps holds nothing while the Work status is set: the field alone holds; with
    the status unset the labels decide, as the tracker seam's autonomous
    frontier reads them; so do the config's `unset_holds`. `mapped` names
    those labels when `status` is a plain reader. A person clears a hold by removing
    the label or setting the field; an edit to the issue is the verifier's
    (`verify:spec-changed`)."""
    if hold_states is None:
        hold_states = (
            status.config.hold_states
            if isinstance(status, _p().IssueStatusReader)
            else _p().HOLD_STATES
        )
    if not holds:
        return "closing-issue-holds-unresolved"
    if isinstance(status, _p().IssueStatusReader):
        mapped = [
            *(n for _, group in status.config.labels for n in group),
            *status.config.unset_holds,
        ]
    folded = {n.casefold() for n in mapped}
    labels = _p()._label_names(issue)
    if labels is None:
        return "issue-labels-unreadable"
    names = {label.casefold() for label in labels}

    def held_by(candidates: Iterable[str]) -> str | None:
        held = next((h for h in candidates if h.casefold() in names), None)
        return f"closing-issue-held:{held}" if held else None

    if not status:
        return held_by(holds)
    refusal = held_by(h for h in holds if h.casefold() not in folded)
    if refusal:
        return refusal
    try:
        state = status(issue["number"])
    except _p().PolicyReadError:
        return "closing-issue-status-unreadable"
    if state is None:
        return held_by(holds)
    return f"closing-issue-held:{state}" if state in hold_states else None


FIELD_VALUE_PAGE = 25


ISSUE_STATUS_QUERY = (
    "query PolicyIssueStatus($o:String!,$r:String!,$n:Int!){"
    "repository(owner:$o,name:$r){issue(number:$n){"
    f"issueFieldValues(first:{FIELD_VALUE_PAGE}){{nodes{{"
    "... on IssueFieldSingleSelectValue{"
    "name field{...field}}}} "
    "timelineItems(last:100,itemTypes:[ISSUE_FIELD_ADDED_EVENT,"
    "ISSUE_FIELD_CHANGED_EVENT,ISSUE_FIELD_REMOVED_EVENT]){nodes{__typename "
    "... on IssueFieldAddedEvent{createdAt value actor{...who} issueField{...field}} "
    "... on IssueFieldChangedEvent{createdAt newValue actor{...who} issueField{...field}} "
    "... on IssueFieldRemovedEvent{actor{...who} issueField{...field}}}}}}} "
    "fragment who on Actor{__typename login ... on User{databaseId} "
    "... on Bot{databaseId}} "
    "fragment field on IssueFields{... on IssueFieldSingleSelect{fullDatabaseId}}"
)


FIELD_EVENT_WINDOW = 100


def status_bot_setters(
    actors: Iterable[tuple[int, Any, Any]],
    explicit: tuple[tuple[int, str], ...] | None = None,
) -> tuple[tuple[int, str], ...]:
    """The Work status bot setters as (id, login). With `explicit` (the
    block's `bot-setters`), each entry that is `ACTIONS_BOT` or that `actors`
    (`trusted_listing`) lists as a bot with the same id and login; without
    it, github-actions[bot], then each `kind` bot of `actors` whose login
    starts with `melodic-`, other than `STATUS_LANES_APP`, in list order."""
    actors = tuple(actors)
    if explicit is not None:
        bots = {(i, login) for i, login, kind in actors if kind == "bot"}
        return tuple(e for e in explicit if e == _p().ACTIONS_BOT or e in bots)
    return (_p().ACTIONS_BOT,) + tuple(
        (i, login)
        for i, login, kind in actors
        if kind == "bot"
        and isinstance(login, str)
        and login.startswith("melodic-")
        and login != _p().STATUS_LANES_APP
    )


def issue_status(
    repo: str, ref: str, number: int, config: IssueStatusConfig
) -> str | None:
    """The state the newest counted Work status event on issue `number` left
    (`config`), or None when that event removed the value or no event counts.
    An event counts when a listed human or the lanes App on the trusted list
    at `ref` wrote it, or a `status_bot_setters` account (`config.bot_setters`
    or that list's) wrote any state but `config.ready_state`. Unlike
    issue-status.mjs issueStatus, which reads the newest event's setter, an
    uncounted later change or removal leaves a counted state standing.
    Raises `PolicyReadError` on a malformed `config`, a failed or malformed
    read, an unreadable trusted list, a counted state no option maps, a full
    page of field values, or a full event window with a value and no counted
    event."""
    if config.error:
        raise _p().PolicyReadError(config.error)
    owner, name = _p()._split_repo(repo)
    data = _p()._graphql(
        _p().ISSUE_STATUS_QUERY, f"#{number} Work status", o=owner, r=name, n=number
    )
    issue = _p().json_object(data.get("repository")).get("issue")
    if not _p().is_json_object(issue):
        raise _p().PolicyReadError(f"#{number} Work status: the answer names no issue")
    values = _p().json_object(issue.get("issueFieldValues")).get("nodes")
    events = _p().json_object(issue.get("timelineItems")).get("nodes")
    if not _p().is_json_array(values) or not _p().is_json_array(events):
        raise _p().PolicyReadError(f"#{number} Work status: the answer holds no list")
    if len(values) >= _p().FIELD_VALUE_PAGE:
        raise _p().PolicyReadError(
            f"#{number} Work status: {len(values)} field values fill the page"
        )
    field_id = str(config.field_id)

    def ours(node: Any, key: str) -> bool:
        return (
            _p().json_object(_p().json_object(node).get(key)).get("fullDatabaseId")
            == field_id
        )

    value = next(
        (_p().json_object(v).get("name") for v in values if ours(v, "field")), None
    )
    ours_newest_first = [
        _p().json_object(e) for e in reversed(events) if ours(e, "issueField")
    ]
    actors = _p().trusted_listing(repo, ref) if ours_newest_first else ()
    people = {
        i
        for i, login, kind in actors
        if kind == "human" or (_p().LANES_APP_LOGIN and login == _p().LANES_APP_LOGIN)
    }
    bots = {i for i, _ in _p().status_bot_setters(actors, config.bot_setters)}
    for event in ours_newest_first:
        setter = _p().json_object(event.get("actor")).get("databaseId")
        kind = event.get("__typename")
        state = (
            None
            if kind == "IssueFieldRemovedEvent"
            else event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")
        )
        if type(setter) is not int or not (
            setter in people or setter in bots and state != config.ready_state
        ):
            continue
        if state is not None and state not in config.order:
            raise _p().PolicyReadError(
                f"#{number} Work status holds {state!r}, which {_p().ISSUE_STATUS_KEY} does not map"
            )
        return state
    if value is not None and len(events) >= _p().FIELD_EVENT_WINDOW:
        raise _p().PolicyReadError(
            f"#{number} Work status: no counted setter in its newest {_p().FIELD_EVENT_WINDOW} field events"
        )
    return None


def status_label_names(
    state: str | None, names: list[str], config: IssueStatusConfig | None
) -> list[str]:
    """`names` (an issue's labels) as its Work status `state` decides them
    (read-status.mjs statusLabels). With no config, `names` unchanged. With
    one: every label the config maps, hold labels and the ready state's
    included, is dropped, and a state adds its first label."""
    if config is None:
        return names
    mapped = {n.casefold() for _, group in config.labels for n in group}
    kept = [n for n in names if n.casefold() not in mapped]
    label = next(iter(dict(config.labels).get(state, ())), None) if state else None
    return kept if label is None else [*kept, label]


FIELD_API_VERSION = "2026-03-10"


def issue_status_write(repo: str, issue: int, field_id: int, state: str) -> list[str]:
    """The gh arguments that set issue `issue`'s Work status field
    `field_id` to `state` with one POST (write-status.mjs writeState), never
    PUT, which replaces every field value on the issue."""
    return [
        "api",
        "-X",
        "POST",
        f"repos/{repo}/issues/{issue}/issue-field-values",
        "-H",
        f"X-GitHub-Api-Version: {_p().FIELD_API_VERSION}",
        "-F",
        f"issue_field_values[][field_id]={field_id}",
        "-f",
        f"issue_field_values[][value]={state}",
    ]


def issue_status_clear(repo: str, issue: int, field_id: int) -> list[str]:
    """The gh arguments that clear issue `issue`'s Work status field
    `field_id` (write-status.mjs restart), so the next set sends the
    field_added that starts a run."""
    return [
        "api",
        "-X",
        "DELETE",
        f"repos/{repo}/issues/{issue}/issue-field-values/{field_id}",
        "-H",
        f"X-GitHub-Api-Version: {_p().FIELD_API_VERSION}",
    ]


@dataclass(frozen=True)
class _IssueStatusSetSinceRequest:
    repo: str
    number: int
    config: IssueStatusConfig
    login: str
    state: str
    since: datetime


def issue_status_set_since(*args: Any, **kwargs: Any) -> bool:
    """Whether `login` set issue `number`'s Work status field to `state` at
    or after `since` (one-second resolution), read from the Work status
    query's field events. Raises `PolicyReadError` on a failed or malformed
    read, or a full event window with no such set, which may have pushed it
    out."""
    req = _IssueStatusSetSinceRequest(*args, **kwargs)
    owner, name = _p()._split_repo(req.repo)
    data = _p()._graphql(
        _p().ISSUE_STATUS_QUERY,
        f"#{req.number} Work status",
        o=owner,
        r=name,
        n=req.number,
    )
    events = (
        _p()
        .json_object(
            _p()
            .json_object(_p().json_object(data.get("repository")).get("issue"))
            .get("timelineItems")
        )
        .get("nodes")
    )
    if not _p().is_json_array(events):
        raise _p().PolicyReadError(
            f"#{req.number} Work status: the answer holds no list"
        )
    for event in map(_p().json_object, events):
        kind = event.get("__typename")
        if (
            kind in ("IssueFieldAddedEvent", "IssueFieldChangedEvent")
            and _p().json_object(event.get("issueField")).get("fullDatabaseId")
            == str(req.config.field_id)
            and event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")
            == req.state
            and _p()._login_key(_p().json_object(event.get("actor")).get("login"))
            == _p()._login_key(req.login)
            and _p()._time(event.get("createdAt")) >= req.since
        ):
            return True
    if len(events) >= _p().FIELD_EVENT_WINDOW:
        raise _p().PolicyReadError(
            f"#{req.number} Work status: no {req.state} set in its newest {_p().FIELD_EVENT_WINDOW} field events"
        )
    return False


@dataclass(frozen=True)
class IssueStatusReader:
    """`issue_status` on `repo` under `config`, called with an issue number:
    the trusted list read at the default branch head (`branch` when already
    read). `issue_hold_refusal` reads the hold states from `config`."""

    repo: str
    config: IssueStatusConfig
    branch: str | None = None

    def __call__(self, number: int) -> str | None:
        head = _p()._default_branch_config(self.repo, self.branch).base_sha
        return _p().issue_status(self.repo, head, number, self.config)


def issue_status_reader(
    repo: str, status: IssueStatusConfig | None, branch: str | None = None
) -> IssueStatusReader | None:
    """`issue_status` for `issue_hold_refusal` under `status` (a config's
    `issue_status`), the trusted list read at the default branch head
    (`branch` when already read); None when `status` is None, which reads no
    field."""
    return None if status is None else _p().IssueStatusReader(repo, status, branch)


__all__ = (
    "_label_names",
    "_label_provenance",
    "_timeline",
    "UNTRUSTED",
    "_untrusted",
    "_untrusted_removed_by_non_human",
    "trust_refusal",
    "hold_role_names",
    "issue_hold_labels",
    "with_hold_roles",
    "seam_unset_holds",
    "issue_hold_refusal",
    "FIELD_VALUE_PAGE",
    "ISSUE_STATUS_QUERY",
    "FIELD_EVENT_WINDOW",
    "status_bot_setters",
    "issue_status",
    "status_label_names",
    "FIELD_API_VERSION",
    "issue_status_write",
    "issue_status_clear",
    "issue_status_set_since",
    "IssueStatusReader",
    "issue_status_reader",
)
