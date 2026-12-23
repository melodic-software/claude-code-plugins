"""Issue trust provenance, hold labels, and Work status field evaluation."""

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
    """What the trust and vouch checks of one repository read with:
    `timelines` keeps each issue timeline already read."""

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
        not human(_gh._rest_actor(event.get("actor")))
        or event.get("performed_via_github_app") is not None
    )


def _label_provenance(
    reads: TrustReads, number: int, label: str, edited_at: Any
) -> str | None:
    """Why `label` on `number` is not trusted: the body must not be edited
    after its latest `labeled` event, and with `merge.vouch-provenance-hold`
    on (`_vouch_bot_hold`) that event must come from a human acting in person
    (no `performed_via_github_app`: an agent driving a human's token through
    an App is not the human)."""
    events = reads.labeled(number, label)
    if not events:
        return "no-labeled-event"
    latest = max(events, key=lambda e: _gh._time(e.get("created_at")))
    actor = _gh._rest_actor(latest.get("actor"))
    labeler = (
        "labeler-not-human"
        if not reads.human(actor)
        else "labeler-via-app"
        if latest.get("performed_via_github_app") is not None
        else None
    )
    if labeler and (
        not (actor and actor.get("login"))
        or _config._vouch_bot_hold(reads.owner, reads.name, number, labeler)
    ):
        return labeler
    if edited_at and _gh._time(edited_at) > _gh._time(latest.get("created_at")):
        return "body-edited-after-label"
    return None


def _timeline(
    owner: str, name: str, number: int, timelines: dict[int, list[dict[str, Any]]]
) -> list[dict[str, Any]]:
    if number not in timelines:
        timelines[number] = _gh._paginated(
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
    return UNTRUSTED.search(str(label or "")) is not None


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
    """Why the trust hold refuses the linked `issue` (a node read with its
    `labels`), or None: labels that cannot be read whole, a label naming
    untrusted work (`_untrusted`), or one ever removed by a non-human
    (`_untrusted_removed_by_non_human`). A failed timeline read raises
    `PolicyReadError`."""
    labels = _label_names(issue)
    if labels is None:
        return "issue-labels-unreadable"
    if any(_untrusted(label) for label in labels):
        return "untrusted-provenance"
    if _untrusted_removed_by_non_human(owner, name, issue["number"], human, timelines):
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
    seam = tuple(binding_labels) or _models.SEAM_HOLD_LABELS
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
    """The tracker seam's hold labels (`issue_hold_labels`) that are neither
    in the config's `issue_holds` nor among `roles`: on Work status storage
    they hold only while the issue's Work status is unset, as the seam's
    autonomous frontier reads `hold_labels`."""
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
    """The Work status bot setters as (id, login). With `explicit` (the
    block's `bot-setters`), each entry that is `ACTIONS_BOT` or that `actors`
    (`trusted_listing`) lists as a bot with the same id and login; without
    it, github-actions[bot], then each `kind` bot of `actors` whose login
    starts with `melodic-`, other than `STATUS_LANES_APP`, in list order."""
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
    """The state a Work status field event left, or None for a removal."""
    kind = event.get("__typename")
    if kind == "IssueFieldRemovedEvent":
        return None
    return event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")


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
        raise _types.PolicyReadError(config.error)
    owner, name = _gh._split_repo(repo)
    data = _gh._graphql(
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
    """`names` (an issue's labels) as its Work status `state` decides them
    (read-status.mjs statusLabels). With no config, `names` unchanged. With
    one: every label the config maps, hold labels and the ready state's
    included, is dropped, and a state adds its first label."""
    if config is None:
        return names
    mapped = {n.casefold() for n in config.mapped_labels}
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
        f"X-GitHub-Api-Version: {FIELD_API_VERSION}",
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
    """Whether `login` set issue `number`'s Work status field to `state` at
    or after `since` (one-second resolution), read from the Work status
    query's field events. Raises `PolicyReadError` on a failed or malformed
    read, or a full event window with no such set, which may have pushed it
    out."""
    req = _IssueStatusSetSinceRequest(*args, **kwargs)
    owner, name = _gh._split_repo(req.repo)
    data = _gh._graphql(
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
            and _gh._login_key(json_object(event.get("actor")).get("login"))
            == _gh._login_key(req.login)
            and _gh._time(event.get("createdAt")) >= req.since
        ):
            return True
    if len(events) >= FIELD_EVENT_WINDOW:
        raise _types.PolicyReadError(
            f"#{req.number} Work status: no {req.state} set in its newest {FIELD_EVENT_WINDOW} field events"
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
        head = _config._default_branch_config(self.repo, self.branch).base_sha
        return issue_status(self.repo, head, number, self.config)


def issue_status_reader(
    repo: str, status: IssueStatusConfig | None, branch: str | None = None
) -> IssueStatusReader | None:
    """`issue_status` for `issue_hold_refusal` under `status` (a config's
    `issue_status`), the trusted list read at the default branch head
    (`branch` when already read); None when `status` is None, which reads no
    field."""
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
