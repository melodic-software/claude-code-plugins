"""Capped-close planning and issue-mutation helpers."""

from __future__ import annotations

import importlib
import sys
import urllib.parse
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_util import json_object
from babysit_verify_evidence_capped_text import (
    AGENT_READY,
    STATUS_CONFIRMED,
    STATUS_FIELD_CONFIRMED,
    STATUS_READY,
    _capped_record,
    _gh_write,
    _lane_removals,
    _login_is,
    _marked,
    _spent,
)
from babysit_verify_evidence_constants import (
    CLOSE_VERIFY,
    NOT_CONVERGING,
    VERIFY_FINAL,
)
from babysit_verify_evidence_reader import Reader


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass(frozen=True)
class _CappedCloseRequest:
    reader: Reader
    number: int
    head: str
    attempts: int
    holds: tuple[str, ...] = ()
    issue_holds: tuple[str, ...] = ()
    issue_status: merge_policy.IssueStatusConfig | None = None
    reason: str = CLOSE_VERIFY
    admission: str = AGENT_READY


@dataclass(frozen=True)
class _IssuePlanEntry:
    issue: int
    comments: list[dict[str, Any]]
    attempt: tuple[int, int] | None
    parked: bool
    labels: str


def _resolve_close_refusal(
    req: _CappedCloseRequest,
) -> tuple[str | None, str | None, dict[str, Any] | None]:
    if req.reason == NOT_CONVERGING:
        return NOT_CONVERGING, None, None
    if req.reason == CLOSE_VERIFY:
        evidence = req.reader.evidence(req.number, req.head)
        if evidence.refusal not in VERIFY_FINAL:
            return (
                None,
                None,
                {
                    "closed": False,
                    "reason": f"the verifier answers {evidence.refusal} at {req.head}",
                },
            )
        return evidence.refusal, evidence.detail, None
    raise ValueError(f"unknown close reason {req.reason}")


def _validate_close_pr(
    req: _CappedCloseRequest, identity: str
) -> dict[str, Any] | None:
    mp = _ve().merge_policy
    pr = mp.pull_request(req.reader.repo, req.number)
    labels = {
        str(json_object(item).get("name") or "").lower()
        for item in pr.get("labels") or []
    }
    if (
        pr.get("state") != "open"
        or json_object(pr.get("head")).get("sha") != req.head
        or not identity
        or not _login_is(pr.get("user"), identity)
    ):
        return {
            "closed": False,
            "reason": "not an open lanes App pull request at that head",
        }
    if held := sorted(labels & {h.lower() for h in req.holds}):
        return {"closed": False, "reason": f"it carries {', '.join(held)}"}
    if (refused := req.reader.link_refusal(req.number)) is not None:
        return {"closed": False, "reason": refused}
    return None


def _plan_existing_record(
    req: _CappedCloseRequest,
    issue: int,
    node: dict[str, Any],
    found: tuple[Any, datetime],
    context: tuple[str, dict[int, str | None], bool],
) -> tuple[tuple[int, int] | None, bool, str]:
    ve = _ve()
    mp = ve.merge_policy
    identity, states, carried = context
    prior, since = found
    attempt, parked = (int(prior[3]), int(prior[4])), bool(prior[5])
    names = {
        label.lower()
        for label in mp.status_label_names(
            states.get(issue),
            list(mp._label_names(node) or []),
            req.issue_status,
        )
    }
    if parked:
        done = (
            states.get(issue) == STATUS_FIELD_CONFIRMED
            if req.issue_status is not None
            else STATUS_CONFIRMED in names
            and not names & {STATUS_READY, req.admission.lower()}
        )
        return attempt, parked, "none" if done else "park"
    if req.issue_status is not None:
        try:
            restarted = mp.issue_status_set_since(
                req.reader.repo,
                issue,
                req.issue_status,
                identity,
                req.issue_status.ready_state,
                since,
            )
        except mp.PolicyReadError as exc:
            raise RuntimeError(f"#{issue} Work status: {exc}") from exc
        labels = (
            "none"
            if restarted
            or states.get(issue) not in (None, req.issue_status.ready_state)
            else "toggle"
        )
        return attempt, parked, labels
    removed, newest = _lane_removals(
        ve.postmerge._paginated(
            f"repos/{req.reader.repo}/issues/{issue}/events?per_page=100",
            f"#{issue} events",
        ),
        identity,
        since,
        req.admission,
    )
    if carried:
        return attempt, parked, "none" if removed else "toggle"
    return attempt, parked, "add" if newest else "none"


def _build_issue_plan(
    req: _CappedCloseRequest,
    live: dict[Any, Any],
    identity: str,
    states: dict[int, str | None],
    read_status: Any,
) -> list[_IssuePlanEntry]:
    ve = _ve()
    mp = ve.merge_policy
    repo = req.reader.repo
    issues = sorted(n for n in live if type(n) is int)
    plan: list[_IssuePlanEntry] = []
    for issue in issues:
        comments = ve.postmerge._paginated(
            f"repos/{repo}/issues/{issue}/comments?per_page=100", f"#{issue} comments"
        )
        found = _capped_record(comments, identity, req.number)
        carried = (
            states.get(issue) == req.issue_status.ready_state
            if req.issue_status is not None and read_status
            else req.admission.lower()
            in (label.lower() for label in mp._label_names(live[issue]) or [])
        )
        if found is not None and found[0][3] is not None:
            attempt, parked, labels = _plan_existing_record(
                req, issue, live[issue], found, (identity, states, carried)
            )
        elif found is not None:
            attempt, parked, labels = None, False, "none"
        else:
            spent = _spent(comments, identity, req.number)
            parked = spent >= req.attempts
            attempt = (
                (spent if parked else spent + 1, req.attempts)
                if parked or carried
                else None
            )
            labels = "park" if parked else ("toggle" if carried else "none")
        plan.append(_IssuePlanEntry(issue, comments, attempt, parked, labels))
    return plan


def _remove_issue_label(repo: str, issue: int, label: str) -> None:
    _gh_write(
        [
            "api",
            "-X",
            "DELETE",
            f"repos/{repo}/issues/{issue}/labels/" + urllib.parse.quote(label, safe=""),
        ],
        f"#{issue} {label}",
        missing_ok=True,
    )


def _apply_status_or_label_restart(
    req: _CappedCloseRequest, entry: _IssuePlanEntry, base: str
) -> None:
    ve = _ve()
    repo = req.reader.repo
    if req.issue_status is not None:
        if entry.parked:
            return
        _gh_write(
            ve.merge_policy.issue_status_clear(
                repo, entry.issue, req.issue_status.field_id
            ),
            f"#{entry.issue} Work status clear",
            missing_ok=True,
        )
        ve.postmerge.set_issue_status(
            repo, entry.issue, req.issue_status, req.issue_status.ready_state
        )
        return
    if entry.labels != "add":
        _remove_issue_label(repo, entry.issue, req.admission)
    if entry.parked:
        return
    args = ["api", "-X", "POST", base, "-f", f"labels[]={req.admission}"]
    try:
        _gh_write(args, f"#{entry.issue} {req.admission}")
    except RuntimeError:
        _gh_write(
            args,
            f"#{entry.issue} {req.admission} was removed for a fresh attempt but not added back",
        )


def _apply_issue_plan_entry(
    req: _CappedCloseRequest,
    entry: _IssuePlanEntry,
    issue_body: str | None,
    context: tuple[str, dict[int, str]],
) -> None:
    repo = req.reader.repo
    identity, held = context
    base = f"repos/{repo}/issues/{entry.issue}/labels"
    if entry.issue in held and req.issue_status is None:
        _remove_issue_label(repo, entry.issue, req.admission)
    if _marked(entry.comments, identity, req.number) is None:
        _gh_write(
            [
                "api",
                "-X",
                "POST",
                f"repos/{repo}/issues/{entry.issue}/comments",
                "-f",
                f"body={issue_body}",
            ],
            f"#{entry.issue} record",
        )
    if entry.labels == "park" and req.issue_status is not None:
        _ve().postmerge.set_issue_status(
            repo, entry.issue, req.issue_status, STATUS_FIELD_CONFIRMED
        )
    elif entry.labels == "park":
        _gh_write(
            ["api", "-X", "POST", base, "-f", f"labels[]={STATUS_CONFIRMED}"],
            f"#{entry.issue} {STATUS_CONFIRMED}",
        )
        _remove_issue_label(repo, entry.issue, STATUS_READY)
    if entry.labels != "none":
        _apply_status_or_label_restart(req, entry, base)


def _check_issue_holds(
    req: _CappedCloseRequest,
    live: dict[Any, Any],
    read_status: Any,
    status_fn: Callable[[int], str | None],
    hold_states: Any,
) -> dict[str, Any] | None:
    mp = _ve().merge_policy
    mapped = (
        [
            *(n for _, group in req.issue_status.labels for n in group),
            *req.issue_status.unset_holds,
        ]
        if req.issue_status is not None and read_status
        else []
    )
    for node in live.values():
        refused = mp.issue_hold_refusal(
            node, req.issue_holds, read_status and status_fn, hold_states, mapped
        )
        if refused is not None:
            return {"closed": False, "reason": refused}
    return None


def _reopened_after_record(
    repo: str, number: int, pr_record: tuple[Any, datetime] | None
) -> bool:
    pm = _ve().postmerge
    return pr_record is not None and any(
        json_object(e).get("event") == "reopened"
        and pm._time(json_object(e).get("created_at")) > pr_record[1]
        for e in pm._paginated(
            f"repos/{repo}/issues/{number}/events?per_page=100", f"#{number} events"
        )
    )


__all__ = [
    "_CappedCloseRequest",
    "_IssuePlanEntry",
    "_apply_issue_plan_entry",
    "_build_issue_plan",
    "_check_issue_holds",
    "_reopened_after_record",
    "_resolve_close_refusal",
    "_validate_close_pr",
]
