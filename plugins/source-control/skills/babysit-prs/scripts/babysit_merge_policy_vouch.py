"""Pull request opt-in, baseline/synced-copy exemptions, and vouch provenance."""

from __future__ import annotations

import json
from collections.abc import Callable, Collection, Mapping, Sequence
from datetime import datetime
from typing import Any
from urllib.parse import quote

import babysit_merge_holds_cli as _cli
import babysit_merge_policy_config as _config
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_demotion as _demotion
import babysit_merge_policy_eligibility as _eligibility
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_issue_status as _issue_status
import babysit_merge_policy_types as _types
import babysit_merge_policy_yaml as _yaml
import babysit_tracker_binding as tracker_binding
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


def _lane_authored(pr: Mapping[str, Any], agent_identity: str | None) -> bool:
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
    `paths` is exactly `baseline_file` (merge-holds.mjs `baselineOnlyFor`)."""
    return bool(
        _cli.merge_holds_eval(
            "baseline-only",
            {
                "author": json_object(pr.get("user")),
                "files": None if paths is None else list(paths),
                "login": agent_identity,
                "baselineFile": baseline_file,
            },
        )
    )


def synced_copy(pr: Mapping[str, Any], apps: Sequence[int], branch: str | None) -> bool:
    """Whether the REST pull request `pr` is `merge.synced-copy`'s
    (merge-holds.mjs `syncedCopy`)."""
    return bool(
        _cli.merge_holds_eval(
            "synced-copy",
            {
                "pull": dict(pr),
                "config": {"apps": list(apps), "branch": branch},
            },
        )
    )


def _opt_in_refusal(
    reads: _issue_status.TrustReads,
    number: int,
    pr: dict[str, Any],
    agent_identity: str | None,
) -> str | None:
    """Why a pull request the identity did not author lacks a standing opt-in:
    the label is absent, or (`_label_provenance`) its latest application is
    not a human's in person or has a body edit after it. None for a
    lane-authored one."""
    if _lane_authored(pr, agent_identity):
        return None
    labels = _issue_status._label_names(pr)
    if labels is None:
        return "labels-unreadable"
    if _types.OPT_IN_LABEL not in labels:
        return "not-lane-authored-or-opted-in"
    untrusted = _issue_status._label_provenance(
        reads, number, _types.OPT_IN_LABEL, pr.get("lastEditedAt")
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


def _vouch_refusal(
    reads: _issue_status.TrustReads,
    issue: dict[str, Any],
    label: Callable[[], str],
) -> str | None:
    """Why no human vouched for the linked issue, or None (the non-human
    clauses hold only with `merge.vouch-provenance-hold` on): a human with write
    access wrote it, no non-human edited its body since (`_edits_refusal`
    over the `DEMOTION_RECORD` read) and none retitled it (`renamed`
    timeline events by a non-human or through an App), or a human applied
    the admission label in person with no body edit or title change after it
    (`_label_provenance`, `renamed` timeline events). Either suffices; when
    neither does, the author path's reason wins for a human-authored issue
    with no admission label."""
    authored: str | None = None
    if reads.human(issue.get("author")):
        authored = _author_vouch_refusal(reads, issue)
        if not authored:
            return None
    wanted = label().casefold()
    labels = _issue_status._label_names(issue) or []
    applied = next((n for n in labels if n.casefold() == wanted), None)
    if applied is None:
        return authored or "issue-not-vouched:no-human-author-or-admission-label"
    vouched = _label_vouch_refusal(reads, issue, applied)
    return (authored or vouched) if vouched else None


def _author_vouch_refusal(
    reads: _issue_status.TrustReads, issue: dict[str, Any]
) -> str | None:
    """Why a write-access human's issue no longer carries their vouch, or
    None: a non-human, or anyone through an App, retitled it or edited its
    body. Only another write-access person, our bot or our App can retitle or
    edit it, so this holds only with `merge.vouch-provenance-hold` on
    (`_vouch_bot_hold`)."""
    owner, name, number = reads.owner, reads.name, issue["number"]
    renames = [
        _gh._rest_actor(e.get("actor"))
        for e in reads.timeline(number)
        if e.get("event") == "renamed" and _issue_status._not_in_person(e, reads.human)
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
    edited = _demotion._edits_refusal(record, reads.human)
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


def _label_vouch_refusal(
    reads: _issue_status.TrustReads, issue: dict[str, Any], applied: str
) -> str | None:
    """Why the admission label `applied` does not vouch for `issue`, or None."""
    number = issue["number"]
    untrusted = _issue_status._label_provenance(
        reads, number, applied, issue.get("lastEditedAt")
    )
    if untrusted:
        return f"issue-not-vouched:{untrusted}"
    labeled = max(
        (_gh._time(e.get("created_at")) for e in reads.labeled(number, applied)),
        default=None,
    )
    if labeled is None:
        return "issue-not-vouched:no-labeled-event"
    if any(
        e.get("event") == "renamed" and _gh._time(e.get("created_at")) > labeled
        for e in reads.timeline(number)
    ):
        return "issue-not-vouched:title-edited-after-label"
    return None


def recheck_opt_in(
    repo: str,
    number: int,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: _gh.Permission | None = None,
) -> str | None:
    """The opt-in read again, presence and provenance, right before the
    enqueue: a removal (or a removal and a non-human re-add) after the
    eligibility read refuses. None when it stands or is not needed."""
    owner, name = _gh._split_repo(repo)
    human = _gh.human_reader(repo, agent_identity, self_logins, permission)
    try:
        pr = _eligibility._pull_request_node(owner, name, number)
        if not pr:
            return "pull-request-unreadable"
        return _opt_in_refusal(
            _issue_status.TrustReads(owner, name, human, {}), number, pr, agent_identity
        )
    except _types.PolicyReadError as exc:
        return f"unreadable: {exc}"


__all__ = (
    "ADMISSION_ROLE",
    "DEFAULT_ADMISSION_LABEL",
    "_author_vouch_refusal",
    "_claimed_before",
    "_label_vouch_refusal",
    "_lane_authored",
    "_opt_in_refusal",
    "_vouch_refusal",
    "admission_label",
    "baseline_only",
    "recheck_opt_in",
    "synced_copy",
)
