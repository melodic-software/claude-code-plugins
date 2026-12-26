from __future__ import annotations

import re
from collections.abc import Callable, Collection, Iterable
from dataclasses import dataclass, replace
from datetime import datetime
from typing import Any

import babysit_merge_policy_config as _config
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_models as _models
import babysit_merge_policy_standards as _standards
import babysit_merge_policy_types as _types
from babysit_merge_policy_models import IssueStatusConfig, PipelineConfig
from babysit_util import is_json_array, is_json_object, json_array, json_object


def _label_names(node: dict[str, Any]) -> list[str] | None:
    labels = json_object(node.get("labels"))
    names = [json_object(n).get("name") for n in json_array(labels.get("nodes"))]
    typed_names = [n for n in names if isinstance(n, str)]
    if labels.get("totalCount") != len(names) or len(typed_names) != len(names):
        return None
    return typed_names


@dataclass(frozen=True)
class TrustReads:
    owner: str
    name: str
    human: Callable[[Any], bool]
    timelines: dict[int, list[dict[str, Any]]]

    def timeline(self, number: int) -> list[dict[str, Any]]:
        return _timeline(self.owner, self.name, number, self.timelines)

    def labeled(self, number: int, label: str) -> list[dict[str, Any]]:
        return [
            e
            for e in self.timeline(number)
            if e.get("event") == "labeled"
            and json_object(e.get("label")).get("name") == label
        ]


def _not_in_person(event: dict[str, Any], human: Callable[[Any], bool]) -> bool:
    return (
        not human(_gh.rest_actor(event.get("actor")))
        or event.get("performed_via_github_app") is not None
    )


def _label_provenance(
    reads: TrustReads, number: int, label: str, edited_at: Any
) -> str | None:
    events = reads.labeled(number, label)
    if not events:
        return "no-labeled-event"
    latest = max(events, key=lambda e: _gh.parse_time(e.get("created_at")))
    actor = _gh.rest_actor(latest.get("actor"))
    labeler = (
        (None if latest.get("performed_via_github_app") is None else "labeler-via-app")
        if reads.human(actor)
        else "labeler-not-human"
    )
    if labeler and (
        not (actor and actor.get("login"))
        or _config._vouch_bot_hold(reads.owner, reads.name, number, labeler)
    ):
        return labeler
    if edited_at and _gh.parse_time(edited_at) > _gh.parse_time(
        latest.get("created_at")
    ):
        return "body-edited-after-label"
    return None


def _timeline(
    owner: str, name: str, number: int, timelines: dict[int, list[dict[str, Any]]]
) -> list[dict[str, Any]]:
    if number not in timelines:
        timelines[number] = _gh.paginated(
            f"repos/{owner}/{name}/issues/{number}/timeline?per_page=100",
            f"#{number} timeline",
        )
    return timelines[number]


UNTRUSTED = re.compile("untrusted", re.IGNORECASE | re.ASCII)


def _untrusted(label: Any) -> bool:
    return UNTRUSTED.search(str(label or "")) is not None


def _untrusted_removed_by_non_human(
    owner: str,
    name: str,
    number: int,
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> bool:
    return any(
        e.get("event") == "unlabeled"
        and _untrusted(json_object(e.get("label")).get("name"))
        and _not_in_person(e, human)
        for e in _timeline(owner, name, number, timelines)
    )


def trust_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    labels = _label_names(issue)
    if labels is None:
        return "issue-labels-unreadable"
    if any(_untrusted(label) for label in labels):
        return "untrusted-provenance"
    if _untrusted_removed_by_non_human(owner, name, issue["number"], human, timelines):
        return "untrusted-provenance-removed-by-non-human"
    return None


def hold_role_names(*roles: Iterable[str]) -> tuple[str, ...]:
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
    if not roles or binding_labels is None:
        return ()
    seam = tuple(binding_labels) or _models.SEAM_HOLD_LABELS
    return hold_role_names(config.issue_holds, roles, seam)


def with_hold_roles(
    status: IssueStatusConfig | None,
    roles: Collection[str] | None,
    binding_states: Collection[str],
    unset_holds: Collection[str] = (),
) -> IssueStatusConfig | None:
    if status is None or not roles:
        return status
    seam = tuple(binding_states) or (*_models.HOLD_STATES, *roles)
    holds = tuple(dict.fromkeys(n for n in (*status.hold_states, *seam) if n))
    mapped = {n.casefold() for n in status.mapped_labels}
    unset = tuple(n for n in unset_holds if n.casefold() not in mapped)
    if holds == status.hold_states and unset == status.unset_holds:
        return status
    return replace(status, hold_states=holds, unset_holds=unset)


def seam_unset_holds(
    config: PipelineConfig,
    roles: Collection[str] | None,
    binding_labels: Collection[str] | None,
) -> tuple[str, ...]:
    if not roles or binding_labels is None:
        return ()
    always = {n.casefold() for n in (*config.issue_holds, *roles)}
    seam = tuple(binding_labels) or _models.SEAM_HOLD_LABELS
    return tuple(n for n in hold_role_names(seam) if n.casefold() not in always)


def issue_hold_refusal(
    issue: dict[str, Any],
    holds: Collection[str],
    status: Callable[[int], str | None] | None = None,
    hold_states: Collection[str] | None = None,
    mapped: Collection[str] = (),
) -> str | None:
    if hold_states is None:
        hold_states = (
            status.config.hold_states
            if isinstance(status, IssueStatusReader)
            else _models.HOLD_STATES
        )
    if not holds:
        return "closing-issue-holds-unresolved"
    if isinstance(status, IssueStatusReader):
        mapped = status.config.unset_only_labels
    folded = {n.casefold() for n in mapped}
    labels = _label_names(issue)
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
    except _types.PolicyReadError:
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
    actors = tuple(actors)
    if explicit is not None:
        bots = {(i, login) for i, login, kind in actors if kind == "bot"}
        return tuple(e for e in explicit if e == _models.ACTIONS_BOT or e in bots)
    return (
        _models.ACTIONS_BOT,
        *tuple(
            (i, login)
            for i, login, kind in actors
            if kind == "bot"
            and isinstance(login, str)
            and login.startswith("melodic-")
            and login != _models.STATUS_LANES_APP
        ),
    )


def _on_field(node: dict[str, Any], key: str, config: IssueStatusConfig) -> bool:
    return json_object(node.get(key)).get("fullDatabaseId") == str(config.field_id)


def _event_state(event: dict[str, Any]) -> Any:
    kind = event.get("__typename")
    if kind == "IssueFieldRemovedEvent":
        return None
    return event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")


def issue_status(
    repo: str, ref: str, number: int, config: IssueStatusConfig
) -> str | None:
    if config.error:
        raise _types.PolicyReadError(config.error)
    owner, name = _gh.split_repo(repo)
    data = _gh.gh_query(
        ISSUE_STATUS_QUERY, f"#{number} Work status", o=owner, r=name, n=number
    )
    issue = json_object(data.get("repository")).get("issue")
    if not is_json_object(issue):
        raise _types.PolicyReadError(
            f"#{number} Work status: the answer names no issue"
        )
    values = json_object(issue.get("issueFieldValues")).get("nodes")
    events = json_object(issue.get("timelineItems")).get("nodes")
    if not is_json_array(values) or not is_json_array(events):
        raise _types.PolicyReadError(f"#{number} Work status: the answer holds no list")
    if len(values) >= FIELD_VALUE_PAGE:
        raise _types.PolicyReadError(
            f"#{number} Work status: {len(values)} field values fill the page"
        )
    value = next(
        (
            v.get("name")
            for v in map(json_object, values)
            if _on_field(v, "field", config)
        ),
        None,
    )
    ours_newest_first = [
        e
        for e in map(json_object, reversed(events))
        if _on_field(e, "issueField", config)
    ]
    actors = _standards.trusted_listing(repo, ref) if ours_newest_first else ()
    people = {
        i
        for i, login, kind in actors
        if kind == "human"
        or (_models.LANES_APP_LOGIN and login == _models.LANES_APP_LOGIN)
    }
    bots = {i for i, _ in status_bot_setters(actors, config.bot_setters)}
    for event in ours_newest_first:
        setter = json_object(event.get("actor")).get("databaseId")
        state = _event_state(event)
        if type(setter) is not int or not (
            setter in people or (setter in bots and state != config.ready_state)
        ):
            continue
        if state is not None and state not in config.order:
            raise _types.PolicyReadError(
                f"#{number} Work status holds {state!r}, which {_models.ISSUE_STATUS_KEY} does not map"
            )
        return state
    if value is not None and len(events) >= FIELD_EVENT_WINDOW:
        raise _types.PolicyReadError(
            f"#{number} Work status: no counted setter in its newest {FIELD_EVENT_WINDOW} field events"
        )
    return None


def status_label_names(
    state: str | None, names: list[str], config: IssueStatusConfig | None
) -> list[str]:
    if config is None:
        return names
    mapped = {n.casefold() for n in config.mapped_labels}
    kept = [n for n in names if n.casefold() not in mapped]
    label = next(iter(dict(config.labels).get(state, ())), None) if state else None
    return kept if label is None else [*kept, label]


FIELD_API_VERSION = "2026-03-10"


def issue_status_write(repo: str, issue: int, field_id: int, state: str) -> list[str]:
    return [
        "api",
        "-X",
        "POST",
        f"repos/{repo}/issues/{issue}/issue-field-values",
        "-H",
        f"X-GitHub-Api-Version: {FIELD_API_VERSION}",
        "-F",
        f"issue_field_values[][field_id]={field_id}",
        "-f",
        f"issue_field_values[][value]={state}",
    ]


def issue_status_clear(repo: str, issue: int, field_id: int) -> list[str]:
    return [
        "api",
        "-X",
        "DELETE",
        f"repos/{repo}/issues/{issue}/issue-field-values/{field_id}",
        "-H",
        f"X-GitHub-Api-Version: {FIELD_API_VERSION}",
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
    req = _IssueStatusSetSinceRequest(*args, **kwargs)
    owner, name = _gh.split_repo(req.repo)
    data = _gh.gh_query(
        ISSUE_STATUS_QUERY,
        f"#{req.number} Work status",
        o=owner,
        r=name,
        n=req.number,
    )
    events = json_object(
        json_object(json_object(data.get("repository")).get("issue")).get(
            "timelineItems"
        )
    ).get("nodes")
    if not is_json_array(events):
        raise _types.PolicyReadError(
            f"#{req.number} Work status: the answer holds no list"
        )
    for event in map(json_object, events):
        if (
            event.get("__typename")
            in ("IssueFieldAddedEvent", "IssueFieldChangedEvent")
            and _on_field(event, "issueField", req.config)
            and _event_state(event) == req.state
            and _gh.login_key(json_object(event.get("actor")).get("login"))
            == _gh.login_key(req.login)
            and _gh.parse_time(event.get("createdAt")) >= req.since
        ):
            return True
    if len(events) >= FIELD_EVENT_WINDOW:
        raise _types.PolicyReadError(
            f"#{req.number} Work status: no {req.state} set in its newest {FIELD_EVENT_WINDOW} field events"
        )
    return False


@dataclass(frozen=True)
class IssueStatusReader:
    repo: str
    config: IssueStatusConfig
    branch: str | None = None

    def __call__(self, number: int) -> str | None:
        head = _config._default_branch_config(self.repo, self.branch).base_sha
        return issue_status(self.repo, head, number, self.config)


def issue_status_reader(
    repo: str, status: IssueStatusConfig | None, branch: str | None = None
) -> IssueStatusReader | None:
    return None if status is None else IssueStatusReader(repo, status, branch)


__all__ = (
    "FIELD_API_VERSION",
    "FIELD_EVENT_WINDOW",
    "FIELD_VALUE_PAGE",
    "ISSUE_STATUS_QUERY",
    "UNTRUSTED",
    "IssueStatusReader",
    "TrustReads",
    "_label_names",
    "_label_provenance",
    "_not_in_person",
    "_timeline",
    "_untrusted",
    "_untrusted_removed_by_non_human",
    "hold_role_names",
    "issue_hold_labels",
    "issue_hold_refusal",
    "issue_status",
    "issue_status_clear",
    "issue_status_reader",
    "issue_status_set_since",
    "issue_status_write",
    "seam_unset_holds",
    "status_bot_setters",
    "status_label_names",
    "trust_refusal",
    "with_hold_roles",
)
