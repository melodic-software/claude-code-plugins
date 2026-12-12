"""Pending-request handling and direct/async/gh merge execution for the CLI."""

from __future__ import annotations

import argparse
import importlib
import json
import sys
from pathlib import Path
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_merge_constants import UNATTENDED_REFUSED
from babysit_util import json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _prior_pending_hold(
    prior: dict[str, Any], verified: Any, result: dict[str, Any]
) -> tuple[str | None, str | None]:
    bm = _bm()
    if prior.get("queued"):
        hold, reason = bm.queued_entry_hold(prior, verified)
        if prior.get("status") in ("queued", "armed", "unconfirmed"):
            result["enqueued"] = prior.get("status") == "queued"
            result["mergeQueue"] = prior.get("mergeQueue")
        elif prior.get("status") == "dequeued":
            result["dequeued"] = True
        return hold, reason
    if prior.get("corrupt"):
        return (
            f"the recorded async merge request for this PR is corrupt "
            f"({prior.get('message')}) -- merge pending until a human "
            "inspects the record; no new request is sent",
            None,
        )
    if prior.get("status") in (None, "pending"):
        return (
            f"an async merge request ({prior.get('uuid')}) sent at "
            f"{prior.get('requestedAt')} is still pending on GitHub and can "
            "still merge regardless of this verdict -- merge pending; no new "
            "request is sent",
            None,
        )
    if verified is not True:
        msg = f"the async merge request ({prior.get('uuid')}) merged, but " + (
            "the heads it landed could not be read back -- unconfirmed; "
            "the record is kept and re-checked next run"
            if verified is None
            else "a head it landed is not the head the gate evaluated -- "
            "escalate to a human"
        )
        return msg, msg
    return None, None


def handle_prior_pending(
    args: argparse.Namespace,
    repo: str,
    prior: dict[str, Any],
    result: dict[str, Any],
    unattended: merge_policy.UnattendedPolicy | None,
) -> int | None:
    bm = _bm()
    result["pendingMergeRequest"] = prior
    verified = json_object(prior.get("verification")).get("verified", True)
    hold, reason = _prior_pending_hold(prior, verified, result)
    if hold:
        if reason is None:
            result["action"] = "merge-pending"
        result["ready"] = False
        result["blockers"].insert(0, hold)
        result["autoMerge"] = {"ready": False, "blockers": [hold]}
        result["merge"] = {"attempted": False, "reason": reason or "merge pending"}
        return bm._emit(result, 10)
    if prior.get("status") != "merged":
        return None
    refused = (
        [b for b in result["blockers"] if b.startswith(UNATTENDED_REFUSED)]
        if args.unattended
        else []
    )
    result["merged"] = True
    result["ready"] = not refused
    result["blockers"] = refused
    result["merge"] = {
        **prior,
        "attempted": False,
        "source": "pendingMergeRequest",
    }
    inputs = (unattended.inputs or {}) if unattended is not None else {}
    if (
        args.unattended
        and args.merge
        and unattended is not None
        and unattended.enabled
        and inputs.get("identity")
    ):
        try:
            bm.postmerge.dispatch_full_run(repo, ref=str(inputs["branch"]))
            result["unattended"]["dispatched"] = True
        except bm.postmerge.PostMergeWriteError as exc:
            result["unattended"]["dispatched"] = False
            result["unattended"]["dispatchError"] = str(exc)
    return bm._emit(result, 10 if refused else 0)


def _try_direct_async_merge(
    repo: str,
    number: int,
    pin: str,
    method: str,
    context: tuple[dict[str, Any], Path | None],
) -> int | None:
    bm = _bm()
    result, pending_path = context
    stack = json_object(result.get("stack"))
    stack_lands = bool(stack.get("landsLowerLayers"))
    stack_member = bool(stack.get("member"))
    queue = result.get("mergeAction") == "merge_queue"
    use_async = stack_member or stack_lands or queue
    if not use_async:
        default_branch = bm.repository_default_branch(repo)
        use_async = bool(default_branch) and result.get("baseRef") == default_branch
    if not use_async:
        return None
    if queue:
        result["action"] = "enqueue"
    if stack_lands and (drift := bm.stack_drift(repo, number, result)):
        return bm._refuse_merge(result, drift)
    record = bm.async_merge(
        repo,
        number,
        sha=pin,
        merge_action="merge_queue" if queue else "direct_merge",
        method=method,
    )
    if record["endpointMissing"] and not (stack_member or stack_lands or queue):
        result["asyncFallback"] = (
            "the async merge endpoint returned 404 on this host; merged with "
            "gh pr merge instead"
        )
        return None
    if record["endpointMissing"]:
        record["message"] = (
            "the async merge endpoint returned 404 on this host; a queue "
            "or stack merge has no other API -- held"
        )
    result["merge"] = record
    result["merged"] = (
        record["status"] == "merged" and record.get("verifiedMerged") is True
    )
    result["enqueued"] = record["success"] and record["status"] == "enqueued"
    result["mergeUnconfirmed"] = (
        record["status"] == "merged" and record.get("verifiedMerged") is None
    )
    exit_code = 0 if record["success"] else 10
    if result["merged"] and stack_lands:
        verification = bm.verify_stack_landed(repo, result)
        result["stackVerification"] = verification
        if verification["verified"] is not True:
            verification["message"] = verification.get("message") or (
                "a lower stack layer did not land at the head the gate "
                "evaluated -- escalate to a human"
            )
            exit_code = 10
    if pending_path is not None:
        bm._record_pending(pending_path, repo, number, record, pin, result)
    return bm._emit(result, exit_code)


def _execute_gh_pr_merge(
    repo: str,
    number: int,
    pin: str,
    method: str,
    context: tuple[bool, dict[str, Any], Path | None],
) -> int:
    bm = _bm()
    arm_auto, result, pending_path = context
    merge_cmd = ["pr", "merge", str(number), "-R", repo, f"--{method}"]
    if arm_auto:
        merge_cmd.append("--auto")
    merge_cmd += ["--match-head-commit", pin]
    proc = bm.gh_capture(merge_cmd)
    result["merge"] = {
        "attempted": True,
        "auto": arm_auto,
        "success": proc.returncode == 0,
        "stdout": proc.stdout.strip(),
        "stderr": proc.stderr.strip(),
    }
    result["merged"] = proc.returncode == 0 and not arm_auto
    result["autoMergeEnabled"] = proc.returncode == 0 and arm_auto
    exit_code = 10
    if proc.returncode == 0:
        exit_code = bm.report_queue_routing(result, bm.read_merge_queue(repo, number))
        unconfirmed = bool(json_object(result.get("mergeQueue")).get("unconfirmed"))
        if pending_path is not None and (result.get("enqueued") or unconfirmed):
            bm._write_pending(
                pending_path,
                f"{repo}#{number}",
                bm._queued_entry(pin, unconfirmed=unconfirmed),
                result,
            )
        elif unconfirmed:
            result["merge"]["message"] += (
                "; without --state-dir nothing is recorded, so a later run cannot "
                "confirm it"
            )
    return bm._emit(result, exit_code)


def execute_merge_phase(
    args: argparse.Namespace,
    repo: str,
    number: int,
    result: dict[str, Any],
    context: tuple[Any, merge_policy.UnattendedPolicy | None, Path | None],
) -> int:
    bm = _bm()
    policy, unattended, pending_path = context
    if not args.expected_head and not args.allow_unpinned_head:
        return bm._refuse_merge(
            result,
            "--merge requires --expected-head to pin the vetted head SHA "
            "(a newer push could be CLEAN yet unvetted); pass "
            "--allow-unpinned-head to override interactively",
        )
    go = result["autoMerge"]["ready"] if args.auto else result["ready"]
    arm_auto = go and args.auto and not result["ready"]
    if not go:
        result["merge"] = {"attempted": False, "reason": "not ready"}
        if not args.unattended or (
            unattended is not None and (unattended.inputs or {}).get("identity")
        ):
            result["aiReviewReruns"] = bm.rerun_rate_limited_reviews(repo, result)
        return bm._emit(result, 10)
    if arm_auto:
        result["action"] = "auto-merge"
    if args.unattended and unattended is not None:
        return bm.unattended_enqueue(repo, number, result, unattended, pending_path)
    try:
        method = bm.allowed_method(repo, "squash" if arm_auto else policy.merge_method)
    except (RuntimeError, json.JSONDecodeError) as exc:
        result["error"] = f"{type(exc).__name__}: {exc}"
        return bm._emit(result, 2)
    result["mergeMethod"] = method
    pin = result.get("headRefOid")
    if not isinstance(pin, str) or not pin:
        return bm._refuse_merge(
            result, "the gate read no head SHA to pin the merge to -- held"
        )
    if not arm_auto:
        code = _try_direct_async_merge(
            repo, number, pin, method, (result, pending_path)
        )
        if code is not None:
            return code
    return _execute_gh_pr_merge(
        repo, number, pin, method, (arm_auto, result, pending_path)
    )


__all__ = [
    "execute_merge_phase",
    "handle_prior_pending",
]
