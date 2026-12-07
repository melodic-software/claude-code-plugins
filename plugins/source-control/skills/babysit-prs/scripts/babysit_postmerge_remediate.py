"""Post-merge remediation: quarantines, disarm/dequeue, demotion issue filing, and telemetry."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable
from dataclasses import KW_ONLY, dataclass, field
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import _UNREAD, DEMOTION_FILERS, FAILURE_NOTE
from babysit_postmerge_models import (
    Failure,
    PostMergeReadError,
    PostMergeVerdict,
    PostMergeWriteError,
    _first_line,
    _login_key,
    _split_repo,
)
from babysit_util import json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


@dataclass(frozen=True)
class _RemediateRequest:
    repo: str
    verdict: PostMergeVerdict
    _: KW_ONLY
    agent_identity: str
    branch: str | None = None
    label: str | None = None
    record_telemetry: Callable[[int], None] | None = None


@dataclass
class _DemotionFilingState:
    owner: str
    name: str
    filers: set[str]
    existing: list[dict[str, Any]]
    role_label: str
    report: dict[str, Any]
    status: Any = _UNREAD
    created: int = 0
    records: dict[str, dict[str, Any]] = field(default_factory=dict)
    notes_by_issue: dict[Any, list[Any]] = field(default_factory=dict)

    def read_status(self) -> Any:
        if self.status is _UNREAD:
            self.status = _pm()._issue_status(self.owner, self.name)
        return self.status


def _remediate_quarantines(req: _RemediateRequest, report: dict[str, Any]) -> None:
    if not req.verdict.quarantines:
        return
    pm = _pm()
    try:
        pm.file_quarantines(
            req.repo,
            req.verdict.quarantines,
            agent_identity=req.agent_identity,
            branch=req.branch or req.verdict.branch or "the default branch",
            days=pm.policy.read_config_at(
                req.repo, req.verdict.quarantines[0].sha
            ).quarantine_days,
            report=report["quarantine"],
        )
    except (PostMergeReadError, PostMergeWriteError, pm.policy.PolicyReadError) as exc:
        report["errors"].append(f"quarantine issue: {exc}")


def _remediate_queue(req: _RemediateRequest, report: dict[str, Any]) -> None:
    pm = _pm()
    queue_branch = req.branch or req.verdict.branch
    try:
        if not queue_branch:
            raise PostMergeReadError("no branch to read the pull requests of")
        pm.disarm_identity_pulls(
            req.repo, queue_branch, req.agent_identity, disarmed=report["disarmed"]
        )
    except (PostMergeReadError, PostMergeWriteError) as exc:
        report["errors"].append(f"disarm: {exc}")
    try:
        if not queue_branch:
            raise PostMergeReadError("no branch to read the merge queue of")
        unknown = pm.dequeue_identity_entries(
            req.repo, queue_branch, req.agent_identity, dequeued=report["dequeued"]
        )
        if unknown:
            raise PostMergeReadError(
                f"merge queue: {unknown} entries have an unknown enqueuer"
            )
    except (PostMergeReadError, PostMergeWriteError) as exc:
        report["errors"].append(f"dequeue: {exc}")


def _file_new_demotion(
    req: _RemediateRequest, state: _DemotionFilingState, failure: Failure
) -> None:
    pm = _pm()
    also = [
        f.merge
        for f in req.verdict.failures
        if f.run_url
        and f.run_url == failure.run_url
        and f.merge.number != failure.merge.number
    ]
    body = pm._issue_body(failure, {m.number: m for m in also}.values())
    status = state.read_status()
    issue = pm._write(
        [
            "api",
            "-X",
            "POST",
            f"repos/{state.owner}/{state.name}/issues",
            "-f",
            f"title=Post-merge {failure.signal} failure after #{failure.merge.number}: unattended merging demoted",
            "-f",
            f"body={body}",
            *(() if status else ("-f", f"labels[]={state.role_label}")),
        ],
        "file the demotion issue",
    )
    state.created += 1
    filed = json_object(issue).get("number")
    state.report["issues"].append(filed)
    if not isinstance(filed, int):
        raise PostMergeWriteError("the filed issue carried no number")
    pm._set_bug_type(state.owner, state.name, filed)
    state.records[failure.marker] = {
        "number": filed,
        "state": "open",
        "body": body,
    }
    state.existing.append(state.records[failure.marker])
    state.notes_by_issue[filed] = []
    if status:
        try:
            pm._hold_record(state.owner, state.name, filed, status)
        except PostMergeWriteError as exc:
            state.report["errors"].append(f"demotion issue: {exc}")


def _ensure_existing_notes(
    state: _DemotionFilingState, match: dict[str, Any], number: Any
) -> list[Any]:
    pm = _pm()
    if number not in state.notes_by_issue:
        if match.get("state") == "open" and isinstance(number, int):
            status = state.read_status()
            if status:
                try:
                    if pm._status_unset(state.owner, state.name, number, status):
                        pm._hold_record(state.owner, state.name, number, status)
                except (pm.policy.PolicyReadError, PostMergeWriteError) as exc:
                    state.report["errors"].append(f"demotion issue: {exc}")
        state.notes_by_issue[number] = pm._filer_notes(
            state.owner, state.name, number, state.filers
        )
    return state.notes_by_issue[number]


def _update_existing_demotion(
    state: _DemotionFilingState, failure: Failure, match: dict[str, Any]
) -> None:
    pm = _pm()
    state.records[failure.marker] = match
    number = match.get("number")
    notes = _ensure_existing_notes(state, match, number)
    if pm._recorded(failure, match, notes):
        return
    if match.get("state") != "open":
        pm._write(
            [
                "api",
                "-X",
                "PATCH",
                f"repos/{state.owner}/{state.name}/issues/{number}",
                "-f",
                "state=open",
            ],
            f"reopen #{number}",
        )
        state.report["reopened"].append(number)
        state.records[failure.marker] = {**match, "state": "open"}
    note = f"{FAILURE_NOTE}{pm._sighting(failure)}"
    pm._post_comment(state.owner, state.name, number, note)
    state.report["comments"].append(number)
    notes.append(note)


def _remediate_failures(
    req: _RemediateRequest, owner: str, name: str, report: dict[str, Any]
) -> int:
    pm = _pm()
    filer_logins = (req.agent_identity, *DEMOTION_FILERS)
    state = _DemotionFilingState(
        owner=owner,
        name=name,
        filers={_login_key(f) for f in filer_logins},
        existing=pm._demotion_issues(owner, name, filer_logins, state="all"),
        role_label=req.label or pm._role_label(owner, name),
        report=report,
    )
    seen: set[tuple[str, str]] = set()
    for failure in req.verdict.failures:
        sighting = pm._sighting(failure)
        if (failure.marker, sighting) in seen:
            continue
        seen.add((failure.marker, sighting))
        match = state.records.get(failure.marker) or next(
            (
                i
                for i in state.existing
                if _first_line(i.get("body")) == failure.marker
                or pm._same_run(failure, i.get("body"))
            ),
            None,
        )
        if match is None:
            _file_new_demotion(req, state, failure)
        else:
            _update_existing_demotion(state, failure, match)
    return state.created


def remediate(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """Act on the verdict's failures: turn off native auto-merge on every open
    pull request the agent identity opened and armed, so GitHub enqueues none
    of them, then dequeue every merge-queue entry the agent identity enqueued,
    then file one demotion issue per (signal, merge SHA) or
    failing run, or comment on the existing one, also found by its failing run (reopening it first when closed and the sighting
    is new; only the filers' own comments count as a prior sighting), then
    record the number of new issues as
    `demotion_events`. Each step runs even when an earlier one failed; errors are
    listed in the report. No failure, no write."""
    req = _RemediateRequest(*args, **kwargs)
    report: dict[str, Any] = {
        "disarmed": [],
        "dequeued": [],
        "issues": [],
        "comments": [],
        "reopened": [],
        "quarantine": {"issues": [], "comments": []},
        "telemetry": {"demotion_events": 0},
        "errors": [],
    }
    owner, name = _split_repo(req.repo)
    _remediate_quarantines(req, report)
    if not req.verdict.failures:
        return report
    _remediate_queue(req, report)
    created = 0
    try:
        created = _remediate_failures(req, owner, name, report)
    except (PostMergeReadError, PostMergeWriteError) as exc:
        report["errors"].append(f"demotion issue: {exc}")
    report["telemetry"] = {"demotion_events": created}
    if req.record_telemetry is not None:
        req.record_telemetry(created)
    return report


__all__ = ["remediate"]
