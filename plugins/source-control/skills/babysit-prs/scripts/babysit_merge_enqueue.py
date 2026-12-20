"""Unattended merge-queue enqueue flow: pre-checks, stale input updates, pin, and cap verification."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Mapping
from dataclasses import replace
from pathlib import Path
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_merge_constants import (
    DISARM_MUTATION,
    QUEUE_EJECTION_MARKER,
    SHARED_COPY_ESCALATION_MARKER,
    UNATTENDED_REFUSED,
)
from babysit_util import is_json_object, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _check_queue_and_ejections(
    repo: str,
    number: int,
    pin: str,
    inputs: Mapping[str, Any],
    step: dict[str, Any],
) -> str | None:
    bm = _bm()
    identity, branch = str(inputs["identity"]), str(inputs["branch"])
    queue = bm.read_merge_queue(repo, number)
    if queue["readError"]:
        return f"merge queue unreadable ({queue['readError']})"
    if queue["autoMergeArmed"]:
        node_id = str(inputs["pr"].get("node_id") or "")
        step["disarmed"] = bool(node_id) and bm._graphql_write(DISARM_MUTATION, node_id)
        return "auto-merge is armed on this pull request; disarmed, not enqueued"
    if queue["inQueue"] or queue["merged"]:
        return "the pull request is already queued or merged"
    if is_json_object(json_object(inputs["pr"]).get("stack")):
        return (
            "native-stack-layer: GitHub refuses an unattended enqueue of a stack "
            "layer; a person enqueues it"
        )
    ejections = queue.get("failedEjections")
    step["failedEjections"] = ejections
    step["excludedRemovals"] = []
    ejected, body, error = bm.queue_ejection_hold(
        repo,
        branch,
        number,
        pin,
        ejections,
        inputs["config"].max_queue_ejections,
        queue.get("failedRemovals"),
        causes=inputs["config"].queue_ejection_infra_causes,
        excluded=step["excludedRemovals"],
    )
    if error is not None:
        step["ejectionComment"] = error
    if body is not None:
        try:
            step["ejectionComment"] = bm.upsert_marker_comment(
                repo,
                number,
                identity,
                body,
                inputs.get("comments"),
                marker=QUEUE_EJECTION_MARKER,
            )
        except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
            step["ejectionComment"] = f"error: {exc}"
    return ejected


def _recheck_kill_switch_and_opt_in(
    repo: str,
    number: int,
    inputs: Mapping[str, Any],
    step: dict[str, Any],
) -> str | None:
    bm = _bm()
    identity, branch = str(inputs["identity"]), str(inputs["branch"])
    kill = bm.merge_policy.kill_switch(
        repo,
        authority=str(inputs.get("authority")),
        lane_value=inputs.get("lane_kill_switch"),
    )
    step["killSwitch"] = {"proceed": kill.proceed, "reason": kill.reason}
    if not kill.proceed:
        try:
            step["dequeued"] = []
            bm.postmerge.dequeue_identity_entries(
                repo, branch, identity, dequeued=step["dequeued"]
            )
        except (
            bm.postmerge.PostMergeReadError,
            bm.postmerge.PostMergeWriteError,
        ) as exc:
            step["dequeueError"] = str(exc)
        return f"kill-switch:{kill.reason}"
    eligible = inputs.get("eligibility")
    eligible_dependabot = getattr(eligible, "dependabot", None)
    if eligible_dependabot is not None:
        try:
            _, main_sha = bm.merge_policy._default_branch_head(repo, branch)
        except bm.merge_policy.PolicyReadError as exc:
            step["optIn"] = f"unreadable: {exc}"
            return f"ineligible:{step['optIn']}"
        opt_in = bm.merge_policy.dependabot_eligibility(
            repo,
            number,
            pr=inputs["pr"],
            agent_identity=identity,
            hold_majors=inputs["config"].dependabot_majors == "hold",
            main_sha=main_sha,
        ).reason
    elif inputs.get("authority") == bm.merge_policy.PR_MERGE:
        work_status = inputs.get("issue_status")
        opt_in = bm.merge_policy.recheck_lane_issue(
            repo,
            number,
            issue=getattr(eligible, "issue", None),
            holds=inputs.get("issue_holds") or (),
            **({"status": work_status} if work_status else {}),
        )
    else:
        opt_in = bm.merge_policy.recheck_opt_in(
            repo,
            number,
            agent_identity=identity,
            self_logins=inputs.get("self_logins") or frozenset(),
            permission=inputs.get("permission"),
        )
    step["optIn"] = opt_in
    return f"ineligible:{opt_in}" if opt_in else None


def _recheck_shared_reads_drift(
    repo: str, branch: str, inputs: Mapping[str, Any]
) -> str | None:
    bm = _bm()
    if (cached_head := bm.merge_policy.SHARED_HEAD_CONFIGS.get(repo)) is not None:
        try:
            _, head = bm.merge_policy._default_branch_head(repo, branch)
            if head != cached_head:
                config = inputs["config"]
                main = bm.merge_policy.read_config_at(repo, head)
                if main.error:
                    raise bm.merge_policy.PolicyReadError(main.error)
                fresh = bm.merge_policy.stricter_config(config, main)
                if replace(fresh, notes=()) != replace(config, notes=()):
                    return (
                        "the default branch's merge config changed since the "
                        "gate read it"
                    )
        except bm.merge_policy.PolicyReadError as exc:
            return f"the default branch's merge config is unreadable: {exc}"
    if repo in bm.merge_policy.SHARED_DEFAULT_BRANCHES:
        try:
            default = bm.merge_policy._default_branch(repo)
        except bm.merge_policy.PolicyReadError:
            return bm.merge_policy.DEFAULT_BRANCH_UNREADABLE
        if default != branch:
            return f"base-not-default:{branch}"
    if any(
        bm.branch_rules(repo, base, shared=False) != served
        for base, served in list(bm.SHARED_RULES.items())
    ):
        return "the base branch's rules changed since the gate read them"
    return None


def _update_stale_branch(
    repo: str,
    number: int,
    pin: str,
    stale: str,
    inputs_read: dict[str, Any],
) -> str | None:
    bm = _bm()
    try:
        proc = bm.gh_capture(
            [
                "api",
                "-X",
                "PUT",
                f"repos/{repo}/pulls/{number}/update-branch",
                "-f",
                f"expected_head_sha={pin}",
            ]
        )
    except (RuntimeError, ValueError, OSError) as exc:
        proc = None
        inputs_read["updateError"] = {"status": None, "message": str(exc)[:500]}
    if proc is not None and proc.returncode == 0:
        inputs_read["updated"] = True
        return (
            f"{stale}; the branch was updated from the base, so the new head "
            "is enqueued once its checks pass"
        )
    if proc is not None:
        inputs_read["updateError"] = bm.update_error(proc)
    status = inputs_read["updateError"]["status"]
    if status is None or not 400 <= status < 500:
        inputs_read["updated"] = None
        return (
            f"{stale}; the update from the base got no answer "
            f"({status or 'no status'}) and may have landed, so this head "
            "is not enqueued"
        )
    inputs_read["updated"] = False
    return None


def _handle_check_inputs(
    repo: str,
    number: int,
    pin: str,
    inputs: Mapping[str, Any],
    step: dict[str, Any],
) -> str | None:
    bm = _bm()
    identity, branch = str(inputs["identity"]), str(inputs["branch"])
    eligible_dependabot = getattr(inputs.get("eligibility"), "dependabot", None)
    inputs_read = bm.check_inputs.changed_since_merge_base(
        inputs["config"].check_inputs,
        pin,
        branch,
        extra=inputs["config"].head_check_inputs,
    )
    step["checkInputs"] = inputs_read
    if sources := inputs_read.get("regenerate"):
        reason = (
            f"shared-copy-sources-changed:{','.join(sources)} "
            f"changed on {branch} since merge base {inputs_read['mergeBase']}; "
            f"merge {branch} and run scripts/sync-shared-copies.sh, then the new "
            "head is enqueued once its checks pass"
        )
        body = bm.shared_copy_escalation_body(
            reason, sources, branch, str(inputs_read["mergeBase"]), pin
        )
        try:
            step["escalation"] = bm.escalate(
                repo, number, identity, body, SHARED_COPY_ESCALATION_MARKER, inputs
            )
        except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
            step["escalationError"] = str(exc)
        return reason
    stale_update = inputs_read["state"] == "stale" and eligible_dependabot is None
    if not stale_update:
        return None
    stale = (
        f"check-inputs-changed:{','.join(inputs_read['changed'])} changed on "
        f"{branch} since merge base {inputs_read['mergeBase']}"
    )
    pr = json_object(inputs["pr"])
    if bm.dependabot.is_dependabot_head(
        json_object(pr.get("head")).get("ref"), json_object(pr.get("user")).get("login")
    ):
        held, why = bm.request_dependabot_rebase(
            repo, number, branch, inputs_read, inputs
        )
        return f"{held}:{stale}; {why}"
    owner, name = repo.split("/", 1)
    try:
        skip = bm.postmerge.standards_sync_skip(owner, name, inputs["pr"].get("labels"))
    except bm.postmerge.PostMergeReadError as exc:
        return f"the standards-sync role label is unreadable ({exc})"
    if skip:
        inputs_read.update(updated=False, updateSkipped=skip)
        return None
    decision = bm.branch_update_decision(repo, number, pin)
    if decision["method"] == "hold":
        return f"{stale}; the branch update is held: {decision['reason']}"
    if decision["method"] == "delegate":
        held, why = bm.request_dependabot_rebase(
            repo, number, branch, inputs_read, inputs
        )
        return f"{held}:{stale}; {why}"
    return _update_stale_branch(repo, number, pin, stale, inputs_read)


def _check_post_enqueue_cap(
    repo: str,
    number: int,
    inputs: Mapping[str, Any],
    result: dict[str, Any],
    step: dict[str, Any],
) -> str | None:
    bm = _bm()
    identity, branch = str(inputs["identity"]), str(inputs["branch"])
    entries = bm._identity_queue_entries(repo, branch, identity)
    numbers = [json_object(e.get("pullRequest")).get("number") for e in entries or []]
    step["identityEntries"] = numbers
    cap, source = bm.merge_policy._run_max_in_flight(
        repo, branch, None, inputs["config"], shared=False
    )
    if source == "base":
        cap = min(cap, inputs.get("flight_cap", cap))
    room = cap - inputs["flight"].unverified
    if entries is not None and number in numbers[: max(room, 0)]:
        return None
    mine = next(
        (
            e
            for e in entries or []
            if json_object(e.get("pullRequest")).get("number") == number
        ),
        None,
    )
    node_id = str(
        json_object((mine or {}).get("pullRequest")).get("id")
        or inputs["pr"].get("node_id")
        or ""
    )
    step["dequeuedSelf"] = bool(node_id) and bm._graphql_write(
        bm.postmerge.DEQUEUE_MUTATION, node_id
    )
    why = (
        "the merge.max-in-flight cap is full"
        if entries is not None
        else "the queue could not be re-read whole"
    )
    if step["dequeuedSelf"]:
        result["enqueued"] = False
        return f"{why}; this entry dequeued itself"
    return (
        f"{why}; this entry could not be dequeued and may still merge -- "
        "escalate to a human"
    )


def _check_enqueue_preconditions(
    repo: str,
    number: int,
    pin: str,
    result: dict[str, Any],
    context: tuple[Mapping[str, Any], dict[str, Any]],
) -> str | None:
    bm = _bm()
    inputs, step = context
    branch = str(inputs["branch"])
    scored = str((inputs["pr"].get("head") or {}).get("sha") or "")
    if not bm.merge_policy.SHA_RE.match(pin) or pin != scored:
        return "the head to enqueue is not the head the policy scored"
    if result.get("mergeAction") != "merge_queue":
        return "the base has no merge queue; unattended merges only enqueue"
    checks = (
        lambda: _check_queue_and_ejections(repo, number, pin, inputs, step),
        lambda: _recheck_kill_switch_and_opt_in(repo, number, inputs, step),
        lambda: _recheck_shared_reads_drift(repo, branch, inputs),
        lambda: _handle_check_inputs(repo, number, pin, inputs, step),
    )
    for run_check in checks:
        if (refusal := run_check()) is not None:
            return refusal
    return None


def unattended_enqueue(
    repo: str,
    number: int,
    result: dict[str, Any],
    policy: merge_policy.UnattendedPolicy,
    pending_path: Path | None,
) -> int:
    """Enqueue a ready, permitted pull request its score does not hold at its pinned head (C4,
    D4, D22), returning the exit code.

    Only a merge-queue base; an armed auto-merge is disarmed and refused; the
    kill switch and the opt-in label are read again; the pin comment is
    posted before the enqueue and the enqueue goes nowhere without it; after
    the enqueue the queue is
    re-read and, when the identity entries enqueued earlier and the unverified
    lane merges already fill `merge.max-in-flight`, this one dequeues itself.
    In the pr-merge lane the kill switch "read again" is the value the
    workflow passed at the start of its run, so a flip during the run does not
    stop this enqueue."""
    bm = _bm()
    inputs = policy.inputs or {}
    pin = str(result.get("headRefOid") or "")
    step: dict[str, Any] = {"pin": pin}
    result["unattended"]["enqueue"] = step

    def hold(reason: str) -> int:
        result["ready"] = False
        result["blockers"].append(f"{UNATTENDED_REFUSED}{reason}")
        result["merge"] = result.get("merge") or {"attempted": False, "reason": reason}
        return bm._emit(result, 10)

    if (
        refusal := _check_enqueue_preconditions(
            repo, number, pin, result, (inputs, step)
        )
    ) is not None:
        return hold(refusal)
    rung = inputs.get("rung")
    pin_rung = rung if rung in bm.postmerge.PIN_RUNGS else None
    proc = bm.gh_capture(
        [
            "api",
            "-X",
            "POST",
            f"repos/{repo}/issues/{number}/comments",
            "-f",
            f"body={bm.postmerge.pin_comment(pin, pin_rung)}",
        ]
    )
    if proc.returncode != 0:
        return hold(f"the pin comment could not be posted ({proc.stderr.strip()})")
    step["pinned"] = True
    result["action"] = "enqueue"
    record = bm.async_merge(
        repo, number, sha=pin, merge_action="merge_queue", method=None
    )
    result["merge"] = record
    result["enqueued"] = record["success"] and record["status"] == "enqueued"
    if pending_path is not None:
        bm._record_pending(pending_path, repo, number, record, pin, result)
    if not result["enqueued"]:
        return bm._emit(result, 10)
    if (
        cap_refusal := _check_post_enqueue_cap(repo, number, inputs, result, step)
    ) is not None:
        return hold(cap_refusal)
    return bm._emit(result, 0)


__all__ = ["unattended_enqueue"]
