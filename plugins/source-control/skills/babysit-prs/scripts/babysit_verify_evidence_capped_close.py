"""Capped-close orchestration and CLI handler for verifier and feedback caps."""

from __future__ import annotations

import argparse
import importlib
import json
from collections.abc import Callable
from dataclasses import replace
from datetime import datetime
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
    _CappedCloseBodiesRequest,
    _gh_write,
    _post_comment,
    capped_close_bodies,
    not_converging_stop,
)
from babysit_verify_evidence_constants import NOT_CONVERGING, _ve
from babysit_verify_evidence_models import _UnreadableError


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
            plan[i] = replace(entry, attempt=None, parked=False, labels="none")
    return held


def _write_close_and_records(
    req: _CappedCloseRequest,
    plan: list[_IssuePlanEntry],
    held: dict[int, str],
    context: tuple[str, str | None, list[dict[str, Any]], Any],
) -> None:
    refusal, detail, findings, pr_record = context
    repo = req.reader.repo

    def bodies(entry: _IssuePlanEntry | None) -> tuple[str, str | None]:
        return capped_close_bodies(
            _CappedCloseBodiesRequest(
                number=req.number,
                head=req.head,
                refusal=refusal,
                detail=detail,
                findings=findings,
                issue=entry.issue if entry else None,
                attempt=entry.attempt if entry else None,
                parked=entry.parked if entry else False,
                held=held.get(entry.issue) if entry else None,
                admission=req.admission,
            )
        )

    pr_body, _ = bodies(plan[0] if plan else None)
    if pr_record is None:
        _post_comment(repo, req.number, pr_body, "pull request record")
    for entry in plan:
        _, issue_body = bodies(entry)
        _apply_issue_plan_entry(req, entry, issue_body, held)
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
    try:
        live = req.reader._closing_issues(req.number)
    except _UnreadableError as exc:
        raise RuntimeError(f"issue link: {exc}") from exc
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
        req, plan, held, (str(refusal), detail, findings, pr_record)
    )
    return {
        "closed": True,
        "refusal": refusal,
        "restarted": [e.issue for e in plan if e.labels in ("toggle", "add")],
        "parked": [e.issue for e in plan if e.parked],
        "unrestarted": [e.issue for e in plan if e.labels == "none"],
        **({"held": sorted(held)} if held else {}),
    }


def capped_close_options(
    repo: str,
    config: Any,
    roles: tuple[str, ...],
    read_hold_states: Callable[[str], tuple[str, ...]],
) -> dict[str, Any]:
    """`capped_close`'s issue holds, Work status and admission label under
    `config`, the hold role names `roles` and the tracker binding, whose
    `hold_states` are read only when Work status is set. An unreadable binding
    raises `PostMergeReadError`: a default could miss the mapped label."""
    ve = _ve()
    mp = ve.merge_policy
    pm = ve.postmerge
    owner, _, name = repo.partition("/")
    seam_holds = pm._hold_labels(owner, name)
    options: dict[str, Any] = {
        "issue_holds": mp.issue_hold_labels(config, roles, seam_holds)
    }
    admission = pm._role_label(
        owner, name, strict=True, role=mp.ADMISSION_ROLE, default=AGENT_READY
    )
    if admission != AGENT_READY:
        options["admission"] = admission
    if isinstance(status := config.issue_status, mp.IssueStatusConfig):
        options["issue_status"] = mp.with_hold_roles(
            status,
            roles,
            read_hold_states(repo),
            mp.seam_unset_holds(config, roles, seam_holds),
        )
    return options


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
        options = capped_close_options(
            args.repo,
            config,
            ve.hold_roles(args.repo),
            lambda repo: importlib.import_module("babysit_merge").hold_states(repo),
        )
        result = ve.capped_close(
            reader,
            args.number,
            args.head,
            attempts=config.verify_cap_attempts,
            holds=holds,
            reason=args.reason,
            **options,
        )
    except (RuntimeError, mp.PolicyReadError, pm.PostMergeReadError) as exc:
        print(json.dumps({"closed": False, "error": str(exc)}))
        return 1
    print(json.dumps(result))
    return 0


__all__ = ["_capped_close_main", "capped_close", "capped_close_options"]
