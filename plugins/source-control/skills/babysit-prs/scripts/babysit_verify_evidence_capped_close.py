"""Capped-close orchestration and CLI handler for verifier and feedback caps."""

from __future__ import annotations

import argparse
import importlib
import json
import sys
from collections.abc import Callable
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_verify_evidence_capped_plan import (
    _apply_issue_plan_entry,
    _build_issue_plan,
    _CappedCloseRequest,
    _check_issue_holds,
    _IssuePlanEntry,
    _reopened_after_record,
    _resolve_close_refusal,
    _validate_close_pr,
)
from babysit_verify_evidence_capped_text import (
    AGENT_READY,
    _capped_record,
    _gh_write,
    capped_close_bodies,
    not_converging_stop,
)
from babysit_verify_evidence_constants import NOT_CONVERGING
from babysit_verify_evidence_models import _UnreadableError


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def _apply_park_holds(
    plan: list[_IssuePlanEntry],
    read_status: Any,
    status_fn: Callable[[int], str | None],
    hold_states: Any,
) -> dict[int, str]:
    held: dict[int, str] = {}
    for i, entry in enumerate(plan):
        if (
            entry.labels == "park"
            and read_status
            and (state := status_fn(entry.issue)) in hold_states
        ):
            held[entry.issue] = str(state)
            plan[i] = _IssuePlanEntry(entry.issue, entry.comments, None, False, "none")
    return held


def _write_close_and_records(
    req: _CappedCloseRequest,
    plan: list[_IssuePlanEntry],
    held: dict[int, str],
    context: tuple[str, str, str | None, list[dict[str, Any]], Any],
) -> None:
    identity, refusal, detail, findings, pr_record = context
    repo = req.reader.repo
    first = plan[0] if plan else _IssuePlanEntry(0, [], None, False, "none")
    first_issue = plan[0].issue if plan else None
    pr_body, _ = capped_close_bodies(
        req.number,
        req.head,
        refusal,
        detail,
        findings,
        first_issue,
        first.attempt,
        first.parked,
        None if first_issue is None else held.get(first_issue),
        req.admission,
    )
    if pr_record is None:
        _gh_write(
            [
                "api",
                "-X",
                "POST",
                f"repos/{repo}/issues/{req.number}/comments",
                "-f",
                f"body={pr_body}",
            ],
            "pull request record",
        )
    for entry in plan:
        _, issue_body = capped_close_bodies(
            req.number,
            req.head,
            refusal,
            detail,
            findings,
            entry.issue,
            entry.attempt,
            entry.parked,
            held.get(entry.issue),
            req.admission,
        )
        _apply_issue_plan_entry(req, entry, issue_body, (identity, held))
    _gh_write(
        [
            "api",
            "-X",
            "PATCH",
            f"repos/{repo}/pulls/{req.number}",
            "-f",
            "state=closed",
        ],
        "close",
    )


def _read_close_inputs(
    req: _CappedCloseRequest,
) -> tuple[dict[Any, Any], list[dict[str, Any]], list[dict[str, Any]]]:
    try:
        live = req.reader._closing_issues(req.number)
    except _UnreadableError as exc:
        raise RuntimeError(f"issue link: {exc}") from exc
    return live, [], []


def capped_close(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """Close a lanes App pull request the verifier refuses for good
    (`VERIFY_FINAL`) or stopped as not converging at `head`."""
    req = _CappedCloseRequest(*args, **kwargs)
    ve = _ve()
    mp = ve.merge_policy
    pm = ve.postmerge
    identity = req.reader.agent_identity or ""
    refusal, detail, early = _resolve_close_refusal(req)
    if early is not None:
        return early
    if (blocked := _validate_close_pr(req, identity)) is not None:
        return blocked
    live, _, _ = _read_close_inputs(req)
    read_status = req.issue_status and mp.issue_status_reader(
        req.reader.repo, req.issue_status, req.reader.branch
    )
    hold_states = req.issue_status.hold_states if req.issue_status else mp.HOLD_STATES
    states: dict[int, str | None] = {}

    def status(issue: int) -> str | None:
        try:
            states[issue] = read_status(issue) if read_status else None
        except mp.PolicyReadError as exc:
            raise RuntimeError(f"#{issue} Work status: {exc}") from exc
        return states[issue]

    if (
        issue_blocked := _check_issue_holds(req, live, read_status, status, hold_states)
    ) is not None:
        return issue_blocked
    try:
        findings = req.reader.fail_findings(req.number)
    except _UnreadableError as exc:
        raise RuntimeError(f"FAIL findings: {exc}") from exc
    repo = req.reader.repo
    pr_comments = pm._paginated(
        f"repos/{repo}/issues/{req.number}/comments?per_page=100",
        f"#{req.number} comments",
    )
    if refusal == NOT_CONVERGING:
        if (stop := not_converging_stop(pr_comments, identity, req.head)) is None:
            return {
                "closed": False,
                "reason": f"no lanes App {NOT_CONVERGING} stop at {req.head}",
            }
        detail = str(stop.get("html_url") or "") or None
    pr_record = _capped_record(pr_comments, identity, req.number)
    if _reopened_after_record(repo, req.number, pr_record):
        return {"closed": False, "reason": "reopened after its capped-close record"}
    plan = _build_issue_plan(req, live, identity, states, read_status)
    held = _apply_park_holds(plan, read_status, status, hold_states)
    _write_close_and_records(
        req, plan, held, (identity, str(refusal), detail, findings, pr_record)
    )
    return {
        "closed": True,
        "refusal": refusal,
        "restarted": [e.issue for e in plan if e.labels in ("toggle", "add")],
        "parked": [e.issue for e in plan if e.parked],
        "unrestarted": [e.issue for e in plan if e.labels == "none"],
        **({"held": sorted(held)} if held else {}),
    }


def _capped_close_main(args: argparse.Namespace, now: datetime | None) -> int:
    """`capped-close`: `capped_close` under the config at `--base-sha` and
    the default branch, as one JSON line; exit 1 with `error` on failure."""
    ve = _ve()
    mp = ve.merge_policy
    pm = ve.postmerge
    try:
        base = mp.config_at(args.repo, args.base_sha)
        if base.error:
            raise mp.PolicyReadError(base.error)
        config = mp.with_default_branch(args.repo, base)
        reader = ve._capped_close_reader(args, config, now)
        holds = tuple(h for h in args.hold_label if h)
        owner, _, name = args.repo.partition("/")
        roles = ve.hold_roles(args.repo)
        seam_holds = pm._hold_labels(owner, name)
        issue_holds = mp.issue_hold_labels(config, roles, seam_holds)
        admission = pm._role_label(
            owner,
            name,
            strict=True,
            role=mp.ADMISSION_ROLE,
            default=AGENT_READY,
        )
        result = ve.capped_close(
            reader,
            args.number,
            args.head,
            attempts=config.verify_cap_attempts,
            holds=holds,
            issue_holds=issue_holds,
            reason=args.reason,
            **(
                {
                    "issue_status": mp.with_hold_roles(
                        status,
                        roles,
                        importlib.import_module("babysit_merge").hold_states(args.repo),
                        mp.seam_unset_holds(config, roles, seam_holds),
                    )
                }
                if isinstance(status := config.issue_status, mp.IssueStatusConfig)
                else {}
            ),
            **({"admission": admission} if admission != AGENT_READY else {}),
        )
    except (RuntimeError, mp.PolicyReadError, pm.PostMergeReadError) as exc:
        print(json.dumps({"closed": False, "error": str(exc)}))
        return 1
    print(json.dumps(result))
    return 0


__all__ = ["_capped_close_main", "capped_close"]
