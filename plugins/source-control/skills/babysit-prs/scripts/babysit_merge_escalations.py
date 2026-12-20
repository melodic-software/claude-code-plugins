"""Marker-comment upserts, capped closes, needs-human escalations, and person lift detection."""

from __future__ import annotations

import importlib
import os
import sys
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import timedelta
from types import ModuleType
from typing import Any

from babysit_merge_constants import RISK_MARKER, VERIFY_ESCALATION_MARKER
from babysit_merge_escalation_text import (
    _marker_lines,
    _normalized,
    verify_escalation_body,
)
from babysit_merge_policy_models import PipelineConfig
from babysit_util import is_json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _newest_marker_comment(
    comments: list[dict[str, Any]], identity: str, marker: str
) -> dict[str, Any] | None:
    bm = _bm()
    mine = [
        c
        for c in comments
        if bm.merge_policy.actor_key(
            {
                "__typename": json_object(c.get("user")).get("type"),
                "login": json_object(c.get("user")).get("login"),
            }
        )
        == identity.casefold()
        and marker in _marker_lines(c.get("body"))
    ]
    if not mine:
        return None
    return max(mine, key=lambda c: (str(c.get("created_at")), c.get("id") or 0))


def _stood_unchanged(comment: dict[str, Any], body: str, minutes: int) -> bool:
    bm = _bm()
    if _normalized(comment.get("body")) != _normalized(body):
        return False
    changed = bm.parse_github_timestamp(
        str(comment.get("updated_at") or comment.get("created_at") or "")
    )
    return changed is not None and bm._now() - changed >= timedelta(minutes=minutes)


@dataclass(frozen=True)
class _UpsertMarkerRequest:
    repo: str
    number: int
    identity: str
    body: str
    comments: list[dict[str, Any]] | None
    marker: str = RISK_MARKER
    post_changed: bool = False


def upsert_marker_comment(*args: Any, **kwargs: Any) -> str:
    """Post or rewrite the identity's one comment whose first or second line
    is `marker` (the reasons comment, Design T14, by default): `unchanged` when
    the newest one already says this, else
    `updated` or `created`. With `post_changed`, a changed body is posted as a
    new comment instead of rewriting the newest. Raises `RuntimeError` on a
    failed read or write."""
    req = _UpsertMarkerRequest(*args, **kwargs)
    bm = _bm()
    comments = req.comments
    if comments is None:
        comments = bm.fetch_paginated_api(
            f"repos/{req.repo}/issues/{req.number}/comments?per_page=100",
            f"#{req.number} comments",
        )
    newest = _newest_marker_comment(comments, req.identity, req.marker)
    if newest is not None and _normalized(newest.get("body")) == _normalized(req.body):
        return "unchanged"
    if newest is not None and not req.post_changed:
        cmd = [
            "api",
            "-X",
            "PATCH",
            f"repos/{req.repo}/issues/comments/{newest.get('id')}",
        ]
        outcome = "updated"
    else:
        cmd = ["api", "-X", "POST", f"repos/{req.repo}/issues/{req.number}/comments"]
        outcome = "created"
    proc = bm.gh_capture([*cmd, "-f", f"body={req.body}"])
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip())
    return outcome


def _inputs_head(inputs: Mapping[str, Any]) -> str:
    return str(json_object(json_object(inputs.get("pr")).get("head")).get("sha"))


def _issue_comments(
    repo: str, number: int, comments: list[dict[str, Any]] | None
) -> list[dict[str, Any]]:
    if comments is not None:
        return comments
    return _bm().fetch_paginated_api(
        f"repos/{repo}/issues/{number}/comments?per_page=100", f"#{number} comments"
    )


def _verdict_read_env() -> dict[str, str] | None:
    token = os.environ.get(_bm().verify_evidence.TOKEN_ENV)
    return {"GH_TOKEN": token} if token else None


def escalate_verify(
    repo: str,
    number: int,
    identity: str,
    refusal: str,
    inputs: Mapping[str, Any],
) -> dict[str, Any]:
    """`escalate` for a needs-human verifier refusal."""
    body = verify_escalation_body(refusal, _inputs_head(inputs))
    return escalate(repo, number, identity, body, VERIFY_ESCALATION_MARKER, inputs)


@dataclass(frozen=True)
class _CloseCappedRequest:
    repo: str
    number: int
    identity: str
    branch: str
    config: PipelineConfig
    inputs: Mapping[str, Any]


def close_capped(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """`verify_evidence.capped_close` for the gate's pull request at its
    head, under `merge.verify-cap-attempts`; do-not-merge and the human-gated
    label hold it open, and the issue's hold labels
    (`merge_policy.issue_hold_labels`) or Work status
    (`config.issue_status`, with the binding's `hold_states` read only when
    it is set) keep it so. Any hold the gate reads on
    a queued entry (`merge_policy.entry_hold`: a hold label, or off the
    pr-merge lane a member's blocking comment; an unreadable one holds) keeps
    it open first,
    as the merge lane's decision gate does. An unreadable hold role label,
    binding `hold_labels` or binding `hold_states` raises
    `PostMergeReadError`: a default could miss the mapped one."""
    req = _CloseCappedRequest(*args, **kwargs)
    bm = _bm()
    if hold := bm.merge_policy.entry_hold(
        req.repo,
        req.number,
        req.identity,
        self_logins=req.inputs.get("self_logins") or frozenset(),
        permission=req.inputs.get("permission"),
        queued=False,
        authority=req.inputs.get("authority"),
    ):
        return {"closed": False, "reason": f"held: {hold}"}
    head = _inputs_head(req.inputs)
    label = bm.human_gated_label(req.repo)
    roles = bm.hold_role_labels(req.repo)
    owner, _, name = req.repo.partition("/")
    seam_holds = bm.postmerge._hold_labels(owner, name)
    status = req.config.issue_status
    admission = bm.postmerge._role_label(
        owner,
        name,
        strict=True,
        role=bm.merge_policy.ADMISSION_ROLE,
        default=bm.verify_evidence.AGENT_READY,
    )
    reader = bm.verify_evidence.configured_reader(
        req.repo, req.branch, req.config, agent_identity=req.identity
    )
    return bm.verify_evidence.capped_close(
        reader,
        req.number,
        head,
        attempts=req.config.verify_cap_attempts,
        holds=("do-not-merge", label),
        issue_holds=bm.merge_policy.issue_hold_labels(req.config, roles, seam_holds),
        **(
            {
                "issue_status": bm.merge_policy.with_hold_roles(
                    status,
                    roles,
                    bm.hold_states(req.repo),
                    bm.merge_policy.seam_unset_holds(req.config, roles, seam_holds),
                )
            }
            if status
            else {}
        ),
        **(
            {"admission": admission}
            if admission != bm.verify_evidence.AGENT_READY
            else {}
        ),
    )


@dataclass(frozen=True)
class _EscalateRequest:
    repo: str
    number: int
    identity: str
    body: str
    marker: str
    inputs: Mapping[str, Any]


def escalate(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """The escalation contract (loop-lane README §2): a comment carrying
    `marker`, then the tracker's human-gated role label on the pull request,
    added only when no label matches it case-insensitively. The comment goes
    first so a label never stands unexplained, and a changed one is posted
    new: an edit notifies no one and keeps the old date. An unchanged one is
    not posted again; a failed label is retried by
    the next run, which finds the comment unchanged. A label a person removed
    after that comment last changed is not a failed write but a lift
    (`_lifted_by_person`): it stays off, as `lifted`, until the comment
    changes (a new head or reason). Raises `RuntimeError` on a failed write."""
    req = _EscalateRequest(*args, **kwargs)
    bm = _bm()
    pr = json_object(req.inputs.get("pr"))
    comments = _issue_comments(req.repo, req.number, req.inputs.get("comments"))
    comment = bm.upsert_marker_comment(
        req.repo,
        req.number,
        req.identity,
        req.body,
        comments,
        marker=req.marker,
        post_changed=True,
    )
    try:
        label = bm.human_gated_label(req.repo)
    except bm.postmerge.PostMergeReadError:
        label = bm.postmerge.DEFAULT_ROLE_LABEL
    labels = pr.get("labels")
    present = is_json_array(labels) and any(
        str(json_object(item).get("name") or "").casefold() == label.casefold()
        for item in labels
    )
    unread = ""
    if not present and comment == "unchanged":
        lifted, unread = _lifted_by_person(
            req.repo,
            req.number,
            req.identity,
            label,
            req.marker,
            comments,
            req.inputs,
        )
        if lifted:
            return {"label": "lifted", "comment": comment}
    if not present:
        proc = bm.gh_capture(
            [
                "api",
                "-X",
                "POST",
                f"repos/{req.repo}/issues/{req.number}/labels",
                "-f",
                f"labels[]={label}",
            ]
        )
        if proc.returncode != 0:
            raise RuntimeError(f"label {label}: {proc.stderr.strip()}")
    result = {"label": "present" if present else "added", "comment": comment}
    if unread:
        result["liftUnread"] = unread
    return result


@dataclass(frozen=True)
class _LiftedByPersonRequest:
    repo: str
    number: int
    identity: str
    label: str
    marker: str
    comments: list[dict[str, Any]]
    inputs: Mapping[str, Any]


def _lifted_by_person(*args: Any, **kwargs: Any) -> tuple[bool, str]:
    """Whether the newest removal of `label` came strictly after the
    identity's `marker` comment last changed and was a person's, acting in
    person (no `performed_via_github_app`): a User of kind `human` on the
    trusted-actor list read at the repository's default branch (never the
    head, nor a base a retarget could pick), who also passes
    `merge_policy.is_human` (write access, not a bot, the agent identity or
    a self-login). That comment names the head and the reasons, so the
    removal lifted this escalation. The timeline is read under the verdict
    reader's token when one is set; any failure, unreadable list or default
    branch, or unparsable time is no lift, so the label goes on. The second
    value names a read that failed, empty otherwise."""
    req = _LiftedByPersonRequest(*args, **kwargs)
    bm = _bm()
    try:
        prior = _newest_marker_comment(req.comments, req.identity, req.marker) or {}
        escalated = bm.parse_github_timestamp(
            str(prior.get("updated_at") or prior.get("created_at") or "")
        )
        if escalated is None:
            return False, ""
        timeline = bm.fetch_paginated_api(
            f"repos/{req.repo}/issues/{req.number}/timeline?per_page=100",
            f"#{req.number} timeline",
            env_overrides=_verdict_read_env(),
        )
        removals = [
            (at, event)
            for event in timeline
            if event.get("event") == "unlabeled"
            and str(json_object(event.get("label")).get("name") or "").casefold()
            == req.label.casefold()
            and (at := bm.parse_github_timestamp(str(event.get("created_at") or "")))
            is not None
        ]
        if not removals:
            return False, ""
        default = bm.repository_default_branch(req.repo)
        if not default:
            return False, "default branch unread"
        owner, _, name = req.repo.partition("/")
        tip = bm.merge_policy.base_tip(owner, name, default)
        at, event = max(enumerate(removals), key=lambda r: (r[1][0], r[0]))[1]
        actor = json_object(event.get("actor"))
        return (
            at > escalated
            and event.get("performed_via_github_app") is None
            and actor.get("type") == "User"
            and actor.get("id") in bm.merge_policy.trusted_actors(req.repo, tip)[1]
            and bm.merge_policy.is_human(
                {"__typename": "User", "login": actor.get("login")},
                repo=req.repo,
                agent_identity=req.identity or None,
                self_logins=req.inputs.get("self_logins") or frozenset(),
                permission=req.inputs.get("permission"),
            )
        ), ""
    except Exception as exc:
        return False, f"{type(exc).__name__}: {exc}"


__all__ = [
    "_inputs_head",
    "_issue_comments",
    "_lifted_by_person",
    "_newest_marker_comment",
    "_stood_unchanged",
    "_verdict_read_env",
    "close_capped",
    "escalate",
    "escalate_verify",
    "upsert_marker_comment",
]
