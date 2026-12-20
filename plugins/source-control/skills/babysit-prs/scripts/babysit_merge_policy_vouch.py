"""Pull request opt-in, baseline/synced-copy exemptions, and vouch provenance."""

from __future__ import annotations

import json
from collections.abc import Callable, Collection, Mapping, Sequence
from dataclasses import dataclass
from datetime import datetime
from functools import partial
from typing import Any
from urllib.parse import quote

import babysit_merge_policy_config as _config
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_demotion as _demotion
import babysit_merge_policy_eligibility as _eligibility
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_issue_status as _issue_status
import babysit_merge_policy_types as _types
import babysit_merge_policy_yaml as _yaml
import babysit_tracker_binding as tracker_binding
from babysit_merge_policy_gh import Permission
from babysit_util import json_array, json_object


def _claimed_before(
    owner: str, name: str, issue: int, identity: str, created: datetime
) -> bool:
    """A work-item lease comment held by the identity on `issue`, posted by the
    identity's App before `created` (server time; commit dates are
    client-set). The holder is text anyone can write, so the poster decides."""
    comments = _gh._paginated(
        f"repos/{owner}/{name}/issues/{issue}/comments?per_page=100",
        f"#{issue} comments",
    )
    for comment in comments:
        poster = json_object(comment.get("user"))
        if poster.get("type") != "Bot" or _gh._login_key(
            poster.get("login")
        ) != _gh._login_key(identity):
            continue
        body = str(comment.get("body") or "").strip()
        if not (body.startswith(_types.LEASE_MARKER) and body.endswith("-->")):
            continue
        try:
            lease = json.loads(body[len(_types.LEASE_MARKER) : -3])
        except ValueError:
            continue
        holder = json_object(lease).get("holder")
        if (
            _gh._login_key(holder) == _gh._login_key(identity)
            and _gh._time(comment.get("created_at")) < created
        ):
            return True
    return False


def _lane_authored(pr: dict[str, Any], agent_identity: str | None) -> bool:
    author = json_object(pr.get("author"))
    return bool(
        agent_identity
        and author.get("__typename") == "Bot"
        and _gh._login_key(author.get("login")) == _gh._login_key(agent_identity)
    )


def baseline_only(
    pr: Mapping[str, Any],
    agent_identity: str | None,
    baseline_file: str | None,
    paths: Sequence[str] | None,
) -> bool:
    """Whether the REST pull request `pr` is `agent_identity`'s Bot and
    `paths`, every changed path with renamed-from paths, read whole, is
    exactly `baseline_file` (`merge.baseline-file`; merge-holds.mjs
    baselineOnly, which test_merge_holds_sync.py keeps equal). An unset file
    takes no pull request."""
    user = json_object(pr.get("user"))
    return bool(
        agent_identity
        and baseline_file
        and user.get("type") == "Bot"
        and _gh._login_key(user.get("login")) == _gh._login_key(agent_identity)
        and paths is not None
        and list(paths) == [baseline_file]
    )


def synced_copy(pr: Mapping[str, Any], apps: Sequence[int], branch: str | None) -> bool:
    """Whether the REST pull request `pr` is `merge.synced-copy`'s: a Bot the
    `apps` list names, from its `branch` in this repository, which the
    managed-files guard holds to the standards sync manifest (merge-holds.mjs
    syncedCopy, which test_merge_holds_sync.py keeps equal)."""
    user = json_object(pr.get("user"))
    head = json_object(pr.get("head"))
    head_repo = json_object(head.get("repo")).get("full_name")
    base_repo = json_object(json_object(pr.get("base")).get("repo")).get("full_name")
    return bool(
        user.get("type") == "Bot"
        and user.get("id") in apps
        and branch
        and head.get("ref") == branch
        and isinstance(head_repo, str)
        and head_repo == base_repo
    )


@dataclass(frozen=True)
class _OptInRequest:
    owner: str
    name: str
    number: int
    pr: dict[str, Any]
    agent_identity: str | None
    human: Callable[[Any], bool]
    timelines: dict[int, list[dict[str, Any]]]


def _opt_in_refusal(*args: Any, **kwargs: Any) -> str | None:
    """Why a pull request the identity did not author lacks a standing opt-in:
    the label is absent, or (`_label_provenance`) its latest application is
    not a human's in person or has a body edit after it. None for a
    lane-authored one."""
    req = _OptInRequest(*args, **kwargs)
    if _lane_authored(req.pr, req.agent_identity):
        return None
    labels = _issue_status._label_names(req.pr)
    if labels is None:
        return "labels-unreadable"
    if _types.OPT_IN_LABEL not in labels:
        return "not-lane-authored-or-opted-in"
    untrusted = _issue_status._label_provenance(
        req.owner,
        req.name,
        req.number,
        _types.OPT_IN_LABEL,
        req.pr.get("lastEditedAt"),
        req.human,
        req.timelines,
    )
    return f"opt-in-label:{untrusted}" if untrusted else None


ADMISSION_ROLE = "autonomous-eligible"


DEFAULT_ADMISSION_LABEL = "agent-ready"


def admission_label(owner: str, name: str, ref: str) -> str:
    """The tracker binding's admission role label at `ref` (`agent-ready`
    unless it maps `autonomous-eligible`; `babysit_tracker_binding`). Raises
    `PolicyReadError` when the binding cannot be read or parsed."""
    at = quote(ref, safe="")
    try:
        return tracker_binding.role_label(
            lambda path: _config_read._file_at(owner, name, path, at),
            _yaml.yaml_records,
            ADMISSION_ROLE,
            DEFAULT_ADMISSION_LABEL,
        )
    except tracker_binding.BindingError as exc:
        raise _types.PolicyReadError(f"{exc} (at {ref})") from exc


@dataclass(frozen=True)
class _VouchRequest:
    owner: str
    name: str
    issue: dict[str, Any]
    labels: list[str]
    human: Callable[[Any], bool]
    timelines: dict[int, list[dict[str, Any]]]
    label: Callable[[], str]


def _vouch_refusal(*args: Any, **kwargs: Any) -> str | None:
    """Why no human vouched for the linked issue, or None (the non-human
    clauses hold only with `merge.vouch-provenance-hold` on): a human with write
    access wrote it, no non-human edited its body since (`_edits_refusal`
    over the `DEMOTION_RECORD` read) and none retitled it (`renamed`
    timeline events by a non-human or through an App), or a human applied
    the admission label in person with no body edit or title change after it
    (`_label_provenance`, `renamed` timeline events). Either suffices; when
    neither does, the author path's reason wins for a human-authored issue
    with no admission label."""
    req = _VouchRequest(*args, **kwargs)
    authored: str | None = None
    if req.human(req.issue.get("author")):
        authored = _author_vouch_refusal(
            req.owner, req.name, req.issue, req.human, req.timelines
        )
        if not authored:
            return None
    wanted = req.label().casefold()
    applied = next((n for n in req.labels if n.casefold() == wanted), None)
    if applied is None:
        return authored or "issue-not-vouched:no-human-author-or-admission-label"
    vouched = _label_vouch_refusal(
        req.owner, req.name, req.issue, applied, req.human, req.timelines
    )
    return (authored or vouched) if vouched else None


def _author_vouch_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why a write-access human's issue no longer carries their vouch, or
    None: a non-human, or anyone through an App, retitled it or edited its
    body. Only another write-access person, our bot or our App can retitle or
    edit it, so this holds only with `merge.vouch-provenance-hold` on
    (`_vouch_bot_hold`)."""
    number = issue["number"]
    renames = [
        _gh._rest_actor(e.get("actor"))
        for e in _issue_status._timeline(owner, name, number, timelines)
        if e.get("event") == "renamed"
        and (
            not human(_gh._rest_actor(e.get("actor")))
            or e.get("performed_via_github_app") is not None
        )
    ]
    refusal = "issue-not-vouched:title-edited-by-non-human"
    if renames and (
        not all(actor and actor.get("login") for actor in renames)
        or _config._vouch_bot_hold(owner, name, number, refusal)
    ):
        return refusal
    if not issue.get("lastEditedAt"):
        return None
    data = _gh._graphql(
        _demotion.DEMOTION_RECORD, f"issue #{number}", o=owner, r=name, n=number
    )
    record = json_object(json_object(data.get("repository")).get("issue"))
    if not record:
        raise _types.PolicyReadError(f"issue #{number}: the edit history is unreadable")
    edited = _demotion._edits_refusal(record, human)
    if not edited:
        return None
    refusal = "issue-not-vouched:" + (
        "body-edited-by-non-human" if edited == "edited-by-non-human" else edited
    )
    editors = (
        json_object(json_object(edit).get("editor"))
        for edit in json_array(json_object(record.get("userContentEdits")).get("nodes"))
    )
    if (
        edited == "edited-by-non-human"
        and all(editor.get("login") for editor in editors)
        and not _config._vouch_bot_hold(owner, name, number, refusal)
    ):
        return None
    return refusal


@dataclass(frozen=True)
class _LabelVouchRequest:
    owner: str
    name: str
    issue: dict[str, Any]
    applied: str
    human: Callable[[Any], bool]
    timelines: dict[int, list[dict[str, Any]]]


def _label_vouch_refusal(*args: Any, **kwargs: Any) -> str | None:
    """Why the admission label `applied` does not vouch for `issue`, or None."""
    req = _LabelVouchRequest(*args, **kwargs)
    untrusted = _issue_status._label_provenance(
        req.owner,
        req.name,
        req.issue["number"],
        req.applied,
        req.issue.get("lastEditedAt"),
        req.human,
        req.timelines,
    )
    if untrusted:
        return f"issue-not-vouched:{untrusted}"
    events = _issue_status._timeline(
        req.owner, req.name, req.issue["number"], req.timelines
    )
    labeled = max(
        (
            _gh._time(e.get("created_at"))
            for e in events
            if e.get("event") == "labeled"
            and json_object(e.get("label")).get("name") == req.applied
        ),
        default=None,
    )
    if labeled is None:
        return "issue-not-vouched:no-labeled-event"
    if any(
        e.get("event") == "renamed" and _gh._time(e.get("created_at")) > labeled
        for e in events
    ):
        return "issue-not-vouched:title-edited-after-label"
    return None


def recheck_opt_in(
    repo: str,
    number: int,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> str | None:
    """The opt-in read again, presence and provenance, right before the
    enqueue: a removal (or a removal and a non-human re-add) after the
    eligibility read refuses. None when it stands or is not needed."""
    owner, name = _gh._split_repo(repo)
    human = partial(
        _gh.is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or _gh.permission_reader(repo),
    )
    try:
        data = _gh._graphql(
            _eligibility.ELIGIBILITY, f"#{number}", o=owner, r=name, n=number
        )
        pr = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not pr:
            return "pull-request-unreadable"
        return _opt_in_refusal(owner, name, number, pr, agent_identity, human, {})
    except _types.PolicyReadError as exc:
        return f"unreadable: {exc}"


__all__ = (
    "_claimed_before",
    "_lane_authored",
    "baseline_only",
    "synced_copy",
    "_opt_in_refusal",
    "ADMISSION_ROLE",
    "DEFAULT_ADMISSION_LABEL",
    "admission_label",
    "_vouch_refusal",
    "_author_vouch_refusal",
    "_label_vouch_refusal",
    "recheck_opt_in",
)
