"""Full-run dispatch, attribution reruns, merge-queue dequeue, and native auto-merge disarm."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Collection
from types import ModuleType

from babysit_postmerge_constants import (
    ARMED_PAGE_LIMIT,
    ARMED_QUERY,
    DEQUEUE_MUTATION,
    DISARM_MUTATION,
    FULL_RUN_WORKFLOW,
    QUEUE_QUERY,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    PostMergeVerdict,
    PostMergeWriteError,
    _actor_key,
    _login_key,
    _split_repo,
)
from babysit_util import is_json_array, is_json_object, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def dispatch_full_run(repo: str, *, ref: str) -> None:
    """Dispatch the full `pr-require-checks` run on `ref`; called by
    `--remediate` when the verdict needs a dispatch, and by the unattended
    merge gate (`babysit_merge.py`) once a landed merge reads back at its pin.
    When neither dispatches under the identity, each auto-merge fails at the
    deadline."""
    owner, name = _split_repo(repo)
    _pm()._write(
        [
            "api",
            "-X",
            "POST",
            f"repos/{owner}/{name}/actions/workflows/{FULL_RUN_WORKFLOW}/dispatches",
            "-f",
            f"ref={ref}",
        ],
        "dispatch the full run",
    )


def attribute(repo: str, verdict: PostMergeVerdict) -> list[int]:
    """Trigger the one `rerun-failed-jobs` on each red full run awaiting it,
    unless another re-run (post-merge-file-demotion-issues.yml's) started since."""
    pm = _pm()
    owner, name = _split_repo(repo)
    triggered: list[int] = []
    for rerun in verdict.reruns:
        current = json_object(
            pm._call(
                ["api", f"repos/{owner}/{name}/actions/runs/{rerun.run_id}"],
                f"run {rerun.run_id}",
                PostMergeWriteError,
            )
        ).get("run_attempt")
        if not isinstance(current, int) or current >= 2:
            continue
        triggered.append(rerun.run_id)
        pm._write(
            [
                "api",
                "-X",
                "POST",
                f"repos/{owner}/{name}/actions/runs/{rerun.run_id}/rerun-failed-jobs",
            ],
            f"re-run {rerun.run_id}",
        )
    return triggered


def _identity_entries(
    owner: str, name: str, branch: str, identity: str
) -> tuple[list[tuple[str, int]], int]:
    """The identity's entries (node id, PR number), and how many entries have
    an unknown enqueuer: those cannot be judged the identity's, so the caller
    dequeues the known ones and still reports the unknown ones as an error."""
    data = _pm()._graphql(QUEUE_QUERY, "merge queue", o=owner, r=name, b=branch)
    queue = json_object(json_object(data.get("repository")).get("mergeQueue"))
    entries = json_object(queue.get("entries"))
    nodes = [json_object(n) for n in json_array(entries.get("nodes"))]
    if entries.get("totalCount") != len(nodes):
        raise PostMergeReadError(
            "merge queue: the entries read are not the whole queue"
        )
    key = _login_key(identity)
    found = []
    unknown = 0
    for entry in nodes:
        enqueuer = _actor_key(entry.get("enqueuer"))
        if not enqueuer:
            unknown += 1
        elif enqueuer == key:
            pr = json_object(entry.get("pullRequest"))
            found.append((str(pr.get("id")), pr.get("number")))
    return found, unknown


def identity_queue(repo: str, branch: str, identity: str) -> tuple[list[int], int]:
    """The pull request numbers of the agent identity's merge-queue entries on
    `branch`, and how many entries have an unknown enqueuer."""
    owner, name = _split_repo(repo)
    entries, unknown = _pm()._identity_entries(owner, name, branch, identity)
    return [number for _, number in entries], unknown


def dequeue_identity_entries(
    repo: str,
    branch: str,
    identity: str,
    *,
    numbers: Collection[int] | None = None,
    dequeued: list[int] | None = None,
) -> int:
    """Dequeue the agent identity's merge-queue entries on `branch`, only those
    for `numbers` when given, appending each pull request number to
    `dequeued` as it goes. Returns how many entries have an unknown enqueuer:
    those cannot be judged the identity's and are left for the caller to
    report. Never touches another actor's entry. Every entry is tried; a
    failed one does not stop the rest. Raises `PostMergeReadError`, or
    `PostMergeWriteError` naming every failed entry."""
    pm = _pm()
    owner, name = _split_repo(repo)
    entries, unknown = pm._identity_entries(owner, name, branch, identity)
    failed: list[str] = []
    for pr_id, number in entries:
        if numbers is not None and number not in numbers:
            continue
        try:
            pm._graphql(
                DEQUEUE_MUTATION, f"dequeue #{number}", PostMergeWriteError, id=pr_id
            )
        except PostMergeWriteError as exc:
            failed.append(str(exc))
            continue
        if dequeued is not None:
            dequeued.append(number)
    if failed:
        raise PostMergeWriteError("; ".join(failed))
    return unknown


def _list_armed_pulls(
    owner: str, name: str, branch: str, key: str
) -> tuple[list[tuple[str, int]], bool]:
    pm = _pm()
    armed: list[tuple[str, int]] = []
    cursor = None
    for _ in range(ARMED_PAGE_LIMIT):
        data = pm._graphql(
            ARMED_QUERY, "armed pull requests", o=owner, r=name, b=branch, c=cursor
        )
        pulls = json_object(json_object(data.get("repository")).get("pullRequests"))
        nodes = pulls.get("nodes")
        page = pulls.get("pageInfo")
        if not is_json_array(nodes) or not is_json_object(page):
            raise PostMergeReadError("armed pull requests: the listing did not read")
        for pr in (json_object(n) for n in nodes):
            request = pr.get("autoMergeRequest")
            if (
                is_json_object(request)
                and _actor_key(pr.get("author")) == key
                and _actor_key(request.get("enabledBy")) == key
            ):
                armed.append((str(pr.get("id")), pr.get("number")))
        if not page.get("hasNextPage"):
            return armed, False
        cursor = page.get("endCursor")
    return armed, True


def disarm_identity_pulls(
    repo: str, branch: str, identity: str, *, disarmed: list[int] | None = None
) -> None:
    """Turn off native auto-merge on every open pull request into `branch`
    that the agent identity both opened and armed, appending each number to
    `disarmed` as it goes. A pull request a person armed, or one the identity
    did not open, is left armed. Every one is tried; a failed one does not
    stop the rest. A read past the page limit still disarms what it found,
    then raises `PostMergeReadError`; otherwise `PostMergeWriteError` names
    every failed one."""
    pm = _pm()
    owner, name = _split_repo(repo)
    armed, overflow = _list_armed_pulls(owner, name, branch, _login_key(identity))
    failed: list[str] = []
    for pr_id, number in armed:
        try:
            pm._graphql(
                DISARM_MUTATION, f"disarm #{number}", PostMergeWriteError, id=pr_id
            )
        except PostMergeWriteError as exc:
            failed.append(str(exc))
            continue
        if disarmed is not None:
            disarmed.append(number)
    if overflow:
        failed.insert(
            0,
            f"armed pull requests: more than {ARMED_PAGE_LIMIT} pages of open pull requests",
        )
        raise PostMergeReadError("; ".join(failed))
    if failed:
        raise PostMergeWriteError("; ".join(failed))


__all__ = [
    "_identity_entries",
    "attribute",
    "dequeue_identity_entries",
    "disarm_identity_pulls",
    "dispatch_full_run",
    "identity_queue",
]
