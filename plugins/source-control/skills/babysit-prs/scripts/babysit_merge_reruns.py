"""Rate-limited and lost AI review check rerun policy and dispatch."""

from __future__ import annotations

import importlib
import json
import sys
from datetime import datetime, timedelta
from types import ModuleType
from typing import Any

from babysit_merge_constants import (
    ACTIONS_JOB_URL_RE,
    LEFT_TO_A_PERSON,
    LOST_CHECK_STATES,
    NO_WAIT_RERUN_CLASSES,
    PUBLISH_RATE_LIMIT,
    PUBLISH_RATE_LIMIT_RERUN_DELAY,
    RATE_LIMIT_RERUN_DELAY,
)
from babysit_util import is_json_object, json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def rerun_delay(classes: frozenset[str]) -> timedelta:
    """The wait after a failure before the gate re-runs it: the longest delay
    of any class present, none for a class that waits for nothing."""
    return max(
        (
            timedelta(0)
            if cls in NO_WAIT_RERUN_CLASSES
            else PUBLISH_RATE_LIMIT_RERUN_DELAY
            if cls == PUBLISH_RATE_LIMIT
            else RATE_LIMIT_RERUN_DELAY
            for cls in classes
        ),
        default=timedelta(0),
    )


def job_backs_check(job: dict[str, Any], job_id: str, check: dict[str, Any]) -> bool:
    """Whether the Actions job a check's `details_url` names is the job that
    emitted that check.

    `details_url` is set by whoever creates the check run, so it alone does not
    tie the job to the check. An Actions job's own check run shares its id, and
    its `name` and `workflow_name` are the rollup's check `name` and
    `workflowName`. The rollup's own check-run id is compared when the rollup
    carried one (the REST re-source does; `gh pr view` does not).
    """
    own_check_run = str(job.get("check_run_url") or "").rsplit("/", 1)[-1]
    if str(job.get("id")) != job_id or own_check_run != job_id:
        return False
    if check.get("id") and str(check["id"]) != job_id:
        return False
    if job.get("name") != check["name"]:
        return False
    workflow = check.get("workflow_name")
    return not workflow or job.get("workflow_name") == workflow


def _read_rerun_job(
    repo: str, head: str, check: dict[str, Any], report: dict[str, Any]
) -> tuple[dict[str, Any], bool, datetime, list[Any]] | str:
    bm = _bm()
    match = ACTIONS_JOB_URL_RE.search(check.get("details_url") or "")
    if not match:
        return "not a GitHub Actions job"
    job_id = match.group(1)
    try:
        job = json_object(bm.gh_json(["api", f"repos/{repo}/actions/jobs/{job_id}"]))
        report["runId"] = job.get("run_id")
        if not job_backs_check(job, job_id, check):
            return "the job named by details_url did not emit this check"
        if job.get("head_sha") != head:
            return "the job ran on another head"
        lost = job.get("conclusion") in bm.review_evidence.LOST_CONCLUSIONS
        if job.get("conclusion") != "failure" and not lost:
            return f"job conclusion is {job.get('conclusion')!r}"
        if int(job.get("run_attempt") or 1) > 1:
            return "already re-run on this head; re-run at most once"
        completed = bm.parse_github_timestamp(str(job.get("completed_at") or ""))
        if completed is None:
            return "job completion time unreadable"
        annotations = bm.fetch_paginated_api(
            f"repos/{repo}/check-runs/{job_id}/annotations?per_page=100",
            f"job {job_id} annotations",
        )
    except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
        return f"could not read the job: {type(exc).__name__}: {exc}"
    return job, lost, completed, annotations


def _classify_rerun_eligibility(
    job: dict[str, Any],
    lost: bool,
    annotations: list[Any],
    completed: datetime,
) -> tuple[str | None, str | None]:
    bm = _bm()
    lane = bm.review_evidence.lane_of_job(job.get("name"))
    if lost:
        classes = frozenset({bm.review_evidence.LOST})
        if not lane:
            return None, (
                f"job conclusion is {job.get('conclusion')!r} on a job no review"
                " lane names"
            )
        if bm.review_evidence.recorded({"annotations": annotations}):
            return None, (LEFT_TO_A_PERSON + "its lane recorded a review on this head")
    else:
        classes = bm.review_evidence.rerun_classes(lane, {"annotations": annotations})
    if not classes or not classes <= bm.review_evidence.GATE_RERUN_CLASSES:
        return None, (
            "failure class is not one the gate re-runs ("
            + ", ".join(sorted(bm.review_evidence.GATE_RERUN_CLASSES))
            + "); never re-run"
        )
    delay = rerun_delay(classes)
    due = completed + delay
    if bm._now() < due:
        window = (
            "GitHub's API rate limit"
            if delay == PUBLISH_RATE_LIMIT_RERUN_DELAY
            else "the usage limit"
        )
        return None, (
            f"waiting for {window} to reset; re-run due at "
            + due.isoformat().replace("+00:00", "Z")
        )
    return lane, None


def _check_first_attempt(
    repo: str,
    run_id: Any,
    lost: bool,
) -> tuple[dict[str, Any] | None, str | None]:
    bm = _bm()
    try:
        first = json_object(
            bm.gh_json(["api", f"repos/{repo}/actions/runs/{run_id}/attempts/1"])
        )
    except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
        return None, f"could not read the attempt: {type(exc).__name__}: {exc}"
    conclusion = first.get("conclusion")
    if conclusion is None:
        return None, "attempt 1 has not concluded yet"
    expected = (
        conclusion in bm.review_evidence.LOST_CONCLUSIONS
        if lost
        else conclusion == "failure"
    )
    if not expected:
        return None, (f"attempt 1 concluded {conclusion!r}, so a re-run would not bind")
    return first, None


def _check_lost_lane_comments(
    repo: str,
    number: int | None,
    lane: str | None,
    head: str,
    started_at: Any,
) -> str | None:
    bm = _bm()
    if number is None:
        return "no pull request number, so what the lane posted is unread"
    try:
        comments = bm.fetch_paginated_api(
            f"repos/{repo}/issues/{number}/comments?per_page=100",
            f"#{number} comments",
        )
    except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
        return f"could not read the comments: {type(exc).__name__}: {exc}"
    if bm.review_evidence.lane_posted(
        lane,
        head,
        bm.review_evidence.PostedWindow(started_at, None),
        comments,
        (),
    ):
        return LEFT_TO_A_PERSON + "its lane posted on this head after the run started"
    return None


def rerun_rate_limited_review(
    repo: str, head: str, check: dict[str, Any], number: int | None = None
) -> dict[str, Any]:
    """Re-run one failed AI review check's workflow run when it failed on a
    class in `review_evidence.GATE_RERUN_CLASSES`, a rate limit has reset, and
    the run was not re-run before; or when an outage lost it (cancelled or
    timed out) before its lane posted on the head of pull request
    `number`: no completion record on its job, and no reviewed-head marker
    written or rewritten, or other lane comment, since the run started
    (`review_evidence.lane_posted`).

    Every other case is reported with its reason and left alone: another
    failure class is never re-run. The whole run is re-run, not its failed
    jobs, because a lane whose status job reads a separate review job's output
    would re-read the cached failed result and fail again.
    """
    bm = _bm()
    report: dict[str, Any] = {"check": check["name"], "rerun": False}
    loaded = _read_rerun_job(repo, head, check, report)
    if isinstance(loaded, str):
        report["reason"] = loaded
        return report
    job, lost, completed, annotations = loaded
    lane, refusal = _classify_rerun_eligibility(job, lost, annotations, completed)
    if refusal is not None:
        report["reason"] = refusal
        return report
    run_id = report["runId"]
    first, attempt_refusal = _check_first_attempt(repo, run_id, lost)
    if attempt_refusal is not None or first is None:
        report["reason"] = attempt_refusal
        return report
    if lost:
        lost_refusal = _check_lost_lane_comments(
            repo, number, lane, head, first.get("run_started_at")
        )
        if lost_refusal is not None:
            report["reason"] = lost_refusal
            return report
    proc = bm.gh_capture(
        ["api", "-X", "POST", f"repos/{repo}/actions/runs/{run_id}/rerun"]
    )
    report["rerun"] = proc.returncode == 0
    if proc.returncode != 0:
        report["reason"] = f"re-run request failed: {proc.stderr.strip()}"
    return report


def rerun_rate_limited_reviews(
    repo: str, result: dict[str, Any]
) -> list[dict[str, Any]]:
    """`rerun_rate_limited_review` over every failed AI review check of an
    open, non-draft PR whose live head is the pinned head, and of each stack
    layer below it the gate evaluated, since their holds bind this merge too."""
    bm = _bm()
    layers = json_array(json_object(result.get("stack")).get("layers"))
    reruns = [
        {"pr": layer.get("pr"), **report}
        for layer in layers
        if is_json_object(layer)
        for report in bm.rerun_rate_limited_reviews(repo, layer)
    ]
    head = result.get("headRefOid")
    if (
        result.get("headMatches") is not True
        or result.get("state") != "OPEN"
        or result.get("isDraft")
        or not isinstance(head, str)
    ):
        return reruns
    number = bm._pr_number(result.get("pr"))
    return [
        bm.rerun_rate_limited_review(repo, head, check, number=number)
        for check in result.get("aiReviewChecks") or []
        if check.get("effective_state") == "FAILURE"
        or check.get("effective_state") in LOST_CHECK_STATES
    ] + reruns


__all__ = [
    "job_backs_check",
    "rerun_delay",
    "rerun_rate_limited_review",
    "rerun_rate_limited_reviews",
]
