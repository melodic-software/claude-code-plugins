"""Async merge API, polling, merge-method lookup, and GraphQL enqueue operations."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable
from dataclasses import KW_ONLY, dataclass
from types import ModuleType
from typing import Any

from babysit_merge_constants import (
    ASYNC_MERGE_POLL_INTERVAL_SECONDS,
    ASYNC_MERGE_POLL_TIMEOUT_SECONDS,
    ASYNC_TERMINAL_STATUSES,
    ASYNC_UUID_RE,
    ENQUEUE_MUTATION,
)
from babysit_util import is_json_object, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def allowed_method(repo: str, requested: str | None) -> str:
    data = json_object(
        _bm().gh_json(
            [
                "repo",
                "view",
                repo,
                "--json",
                "squashMergeAllowed,mergeCommitAllowed,rebaseMergeAllowed",
            ]
        )
    )
    allowed = {
        "squash": bool(data.get("squashMergeAllowed")),
        "merge": bool(data.get("mergeCommitAllowed")),
        "rebase": bool(data.get("rebaseMergeAllowed")),
    }
    if requested:
        if not allowed.get(requested):
            raise RuntimeError(f"merge method {requested!r} not enabled on {repo}")
        return requested
    for method in ("squash", "merge", "rebase"):
        if allowed[method]:
            return method
    raise RuntimeError(f"no merge method enabled on {repo}")


def _async_payload(text: str) -> dict[str, Any]:
    try:
        data = json.loads(text) if text.strip() else None
    except json.JSONDecodeError:
        return {}
    return json_object(data)


def request_async_merge(
    repo: str,
    number: int,
    *,
    sha: str,
    merge_action: str,
    method: str | None,
) -> dict[str, Any]:
    """PUT one async merge request; never sets `bypass_rules`.

    `sha` is the vetted head, the server-side equivalent of
    `--match-head-commit`: GitHub cancels the merge if the head moved. A 409
    means a request is already pending for this PR and carries its UUID. The
    HTTP status of a failure comes from `gh`'s own message, since `gh api`
    exits 1 for every non-2xx response.
    """
    bm = _bm()
    cmd = [
        "api",
        "-X",
        "PUT",
        f"repos/{repo}/pulls/{number}/merge-async",
        "-f",
        f"merge_action={merge_action}",
        "-F",
        "bypass_rules=false",
        "-f",
        f"sha={sha}",
    ]
    if method and merge_action == "direct_merge":
        cmd += ["-f", f"merge_method={method}"]
    proc = bm.gh_capture(cmd)
    payload = _async_payload(proc.stdout)
    details = json_object(payload.get("details"))
    return {
        "httpStatus": None if proc.returncode == 0 else bm.gh_http_status(proc.stderr),
        "ok": proc.returncode == 0,
        "status": str(payload.get("status") or ""),
        "uuid": str(details.get("uuid") or ""),
        "message": str(details.get("message") or payload.get("message") or ""),
        "stderr": proc.stderr.strip(),
        "options": {
            key: details[key]
            for key in ("expected_head_sha", "merge_action")
            if key in details
        },
    }


@dataclass(frozen=True)
class _PollAsyncRequest:
    repo: str
    number: int
    uuid: str
    _: KW_ONLY
    timeout_seconds: float = ASYNC_MERGE_POLL_TIMEOUT_SECONDS
    interval_seconds: float = ASYNC_MERGE_POLL_INTERVAL_SECONDS
    sleep: Callable[[float], None] | None = None
    clock: Callable[[], float] | None = None


def poll_async_merge(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """Poll one async merge request until it is terminal or the bound elapses."""
    req = _PollAsyncRequest(*args, **kwargs)
    bm = _bm()
    sleep = req.sleep or bm._poll_sleep
    clock = req.clock or bm._poll_clock
    deadline = clock() + req.timeout_seconds
    while True:
        result = bm.read_async_merge(req.repo, req.number, req.uuid)
        if (
            result["status"] in ASYNC_TERMINAL_STATUSES
            or result["readError"]
            or clock() >= deadline
        ):
            return result
        sleep(req.interval_seconds)


def read_async_merge(repo: str, number: int, uuid: str) -> dict[str, Any]:
    """One read of an async merge request. `expired` is a 404: GitHub keeps a
    result for 24 hours after its last update and then forgets the UUID.

    A UUID that is not GitHub's shape never reaches the API path: it reads as
    `corrupt`, which keeps a recorded request held.
    """
    bm = _bm()
    if not ASYNC_UUID_RE.fullmatch(uuid):
        return {
            "status": "",
            "message": f"unusable async merge request id {uuid!r}",
            "readError": True,
            "expired": False,
            "corrupt": True,
        }
    try:
        payload = json_object(
            bm.gh_json(["api", f"repos/{repo}/pulls/{number}/merge-async/{uuid}"])
        )
    except (RuntimeError, json.JSONDecodeError) as exc:
        return {
            "status": "",
            "message": f"could not read the request: {exc}",
            "readError": True,
            "expired": bm.gh_http_status(str(exc)) == 404,
        }
    return {
        "status": str(payload.get("status") or ""),
        "message": str(json_object(payload.get("details")).get("message") or ""),
        "readError": False,
        "expired": False,
    }


def pull_request_landed(repo: str, number: int) -> dict[str, Any]:
    """Whether GitHub reads the PR as merged, and its head SHA.

    `merged` is None, and `head` with it, when the PR cannot be read or reads
    merged with no head: the head a merge landed cannot then be confirmed.
    """
    try:
        data = json_object(
            _bm().gh_json(
                [
                    "api",
                    f"repos/{repo}/pulls/{number}",
                    "--jq",
                    "{merged: .merged, head: .head.sha}",
                ]
            )
        )
    except (RuntimeError, json.JSONDecodeError):
        data = {}
    merged, head = data.get("merged"), data.get("head")
    head = head if isinstance(head, str) and head else None
    if not isinstance(merged, bool) or (merged and head is None):
        return {"merged": None, "head": None}
    return {"merged": merged, "head": head}


def enqueue_pull_request(repo: str, number: int, *, sha: str) -> dict[str, Any]:
    """Add the PR to its base's merge queue at the vetted head.

    GraphQL `enqueuePullRequest`, which enqueues for an App installation token
    where REST `merge-async` with `merge_action=merge_queue` answers "Enqueuer
    is not authorized to merge". `expectedHeadOid` is the server-side pin.
    Returns the `merge` record; `success` only when GitHub answers with the new
    queue entry. The call returns before the queue lands the PR: a later run
    reads the recorded entry back as merged and dispatches the verifying run.
    """
    bm = _bm()
    record: dict[str, Any] = {
        "attempted": True,
        "auto": False,
        "api": "graphql",
        "mergeAction": "merge_queue",
        "uuid": None,
        "status": None,
        "message": "",
        "success": False,
        "endpointMissing": False,
    }
    try:
        node = bm.gh_json(
            ["api", f"repos/{repo}/pulls/{number}", "--jq", "{id: .node_id}"]
        )
    except (RuntimeError, json.JSONDecodeError) as exc:
        node = None
        record["message"] = f"could not read the pull request id: {exc}"
    node_id = json_object(node).get("id")
    if not isinstance(node_id, str) or not node_id:
        record["attempted"] = False
        record["message"] = (
            record["message"] or "the pull request read returned no id"
        ) + " -- not enqueued"
        return record
    proc = bm.gh_capture(
        [
            "api",
            "graphql",
            "-f",
            f"query={ENQUEUE_MUTATION}",
            "-f",
            f"id={node_id}",
            "-f",
            f"head={sha}",
        ]
    )
    payload = _async_payload(proc.stdout)
    data = json_object(json_object(payload.get("data")).get("enqueuePullRequest"))
    entry = data.get("mergeQueueEntry")
    errors = [
        str(json_object(error).get("message") or "")
        for error in payload.get("errors") or []
        if is_json_object(error)
    ]
    error_text = "; ".join(e for e in errors if e)
    if is_json_object(entry):
        record["status"] = "enqueued"
        record["success"] = True
        record["mergeQueue"] = {
            "state": entry.get("state"),
            "position": entry.get("position"),
        }
        if errors:
            record["message"] = error_text
        return record
    stderr = proc.stderr.strip()
    record["status"] = "failed" if errors else None
    record["message"] = (
        error_text or stderr or "enqueuePullRequest returned no merge queue entry"
    )
    if stderr:
        record["stderr"] = stderr
    return record


def _verify_async_merged(
    repo: str, number: int, sha: str, record: dict[str, Any]
) -> None:
    landed = _bm().pull_request_landed(repo, number)
    verified = landed["merged"]
    record["verifiedMerged"] = verified
    record["mergedHead"] = landed["head"]
    record["success"] = verified is True and landed["head"] == sha
    if verified is True and landed["head"] != sha:
        record["message"] = (
            f"the pull request merged at head {landed['head']}, not the vetted "
            f"head {sha} -- escalate to a human"
        )
    elif verified is False:
        record["message"] = (
            "the async merge API reported merged but the pull request reads "
            "unmerged -- not counted as merged"
        )
    elif verified is None:
        record["message"] = (
            "the async merge API reported merged but the pull request could "
            "not be read back -- unconfirmed; re-run the read-only check"
        )


def async_merge(
    repo: str,
    number: int,
    *,
    sha: str,
    merge_action: str,
    method: str | None,
) -> dict[str, Any]:
    """Request an async merge or enqueue, poll it, and verify a reported merge.

    Returns the `merge` record. An enqueue goes through
    `enqueue_pull_request`; only a direct merge uses `merge-async`.
    `endpointMissing` marks a 404 on the request itself (a host without the
    endpoint, such as an older GitHub Enterprise Server): the PR was just read,
    so the 404 is the endpoint's, not the PR's.
    """
    if merge_action == "merge_queue":
        return enqueue_pull_request(repo, number, sha=sha)
    request = request_async_merge(
        repo, number, sha=sha, merge_action=merge_action, method=method
    )
    record: dict[str, Any] = {
        "attempted": True,
        "auto": False,
        "api": "merge-async",
        "mergeAction": merge_action,
        "httpStatus": request["httpStatus"],
        "uuid": request["uuid"] or None,
        "status": request["status"] or None,
        "message": request["message"],
        "success": False,
        "endpointMissing": not request["ok"] and request["httpStatus"] == 404,
    }
    if not request["ok"] and request["stderr"]:
        record["stderr"] = request["stderr"]
    if not (request["ok"] or request["httpStatus"] == 409):
        return record
    expected = {"expected_head_sha": sha, "merge_action": merge_action}
    if request["httpStatus"] == 409 and any(
        request["options"].get(key, value) != value for key, value in expected.items()
    ):
        record["conflictingRequest"] = request["options"]
        record["message"] = (
            f"another async merge request is pending for this pull request "
            f"({request['options']}), not this run's vetted merge -- held; it "
            "can still merge"
        )
        return record
    status = request["status"]
    if status not in ASYNC_TERMINAL_STATUSES:
        polled = poll_async_merge(repo, number, request["uuid"])
        status = polled["status"]
        record["message"] = polled["message"] or record["message"]
    record["status"] = status or None
    if status == "merged":
        _verify_async_merged(repo, number, sha, record)
    elif status == "enqueued":
        record["success"] = merge_action == "merge_queue"
    elif status == "pending":
        record["message"] = (
            f"still pending after {int(ASYNC_MERGE_POLL_TIMEOUT_SECONDS)}s; the "
            "next run's request returns this one and polls it again"
        )
    return record


__all__ = [
    "_async_payload",
    "allowed_method",
    "async_merge",
    "enqueue_pull_request",
    "poll_async_merge",
    "pull_request_landed",
    "read_async_merge",
    "request_async_merge",
]
