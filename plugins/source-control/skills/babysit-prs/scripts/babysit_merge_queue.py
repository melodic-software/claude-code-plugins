"""Merge-queue GraphQL inspection, ejection timeline parsing, and queue routing."""

from __future__ import annotations

import importlib
import json
import sys
from types import ModuleType
from typing import Any

from babysit_merge_constants import (
    ADDED,
    HEAD_CHANGES,
    MERGE_QUEUE_QUERY,
    REMOVED,
    UNATTENDED_QUEUE_QUERY,
)
from babysit_util import dig, is_json_array, is_json_object, json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _ejected_enqueue(pr: dict[str, Any]) -> dict[str, Any] | None:
    """The enqueue whose entry the merge queue then removed for failed checks,
    with no head change since, read from the newest queue events and head
    changes (`queueEvents`, oldest first): `{"enqueue": that
    AddedToMergeQueueEvent, "removedAt": the removal's time, "requeued":
    whether one newer enqueue follows the removal}`. None for any other order,
    a malformed item, or no such removal. Head changes sort as
    `_failed_ejections` reads them."""
    nodes = json_object(pr.get("queueEvents")).get("nodes")
    if not is_json_array(nodes):
        return None
    newest = [json_object(node) for node in reversed(nodes)]
    requeued = bool(newest) and newest[0].get("__typename") == ADDED
    removal, enqueue = ([*newest[requeued:], {}, {}])[:2]
    if (
        removal.get("__typename") != REMOVED
        or removal.get("reason") != "failed_checks"
        or enqueue.get("__typename") != ADDED
    ):
        return None
    return {
        "enqueue": enqueue,
        "removedAt": removal.get("createdAt"),
        "requeued": requeued,
    }


def _failed_ejections(pr: dict[str, Any]) -> int | None:
    removals = _failed_removals(pr)
    return None if removals is None else len(removals)


def _failed_removals(pr: dict[str, Any]) -> list[str] | None:
    """The times of the merge queue's removals of the pull request for failed
    checks since its newest head change, oldest first ("" for a removal with
    no time), read from the timeline items (oldest first), or None when they
    cannot be read: a malformed item, or a full window with no head change in
    it, whose older removals the read did not reach.

    The timeline places a commit by its date, not its push (UNVERIFIED: no
    GitHub page or schema field states either; `PullRequestCommit` carries no
    date of its own). A commit made before a removal but pushed after it then
    sorts before the removal, which is charged to the new head: the count
    only grows, so the gate refuses rather than enqueues. Only a commit dated
    after a removal it was pushed before (a skewed clock) would hide one."""
    bm = _bm()
    nodes = json_object(pr.get("timelineItems")).get("nodes")
    if not is_json_array(nodes):
        return None
    times: list[str] = []
    for node in map(json_object, reversed(nodes)):
        kind = node.get("__typename")
        if kind in HEAD_CHANGES:
            return times[::-1]
        if kind != REMOVED:
            return None
        if node.get("reason") == "failed_checks":
            at = node.get("createdAt")
            times.append(at if isinstance(at, str) else "")
    if len(nodes) >= bm.merge_policy.MAX_QUEUE_EJECTIONS_LIMIT:
        return None
    return times[::-1]


def _last_removal_reason(pr: dict[str, Any]) -> str | None:
    nodes = json_object(pr.get("timelineItems")).get("nodes")
    for node in map(json_object, reversed(json_array(nodes))):
        if node.get("__typename") != REMOVED:
            return None
        reason = node.get("reason")
        return reason if isinstance(reason, str) and reason else None
    return None


def read_merge_queue(repo: str, number: int) -> dict[str, Any]:
    """The PR's merge-queue standing as GitHub reports it now.

    GraphQL-only: REST exposes neither queue membership nor position. Any
    failure, the session's GraphQL refusal included, sets `readError`, and the
    caller reports the queue standing as unconfirmed rather than absent.
    """
    owner, name = repo.split("/", 1)
    try:
        data = _bm().gh_json(
            [
                "api",
                "graphql",
                "-f",
                f"query={MERGE_QUEUE_QUERY}",
                "-F",
                f"o={owner}",
                "-F",
                f"r={name}",
                "-F",
                f"n={number}",
            ]
        )
    except (RuntimeError, json.JSONDecodeError) as exc:
        return {"readError": f"could not read the merge queue: {exc}"}
    pr = json_object(dig(data, "data", "repository", "pullRequest"))
    flags = (pr.get("merged"), pr.get("isInMergeQueue"), pr.get("isMergeQueueEnabled"))
    if not all(isinstance(flag, bool) for flag in flags):
        return {"readError": "the merge queue read returned no pull request state"}
    entry = pr.get("mergeQueueEntry")
    entry = entry if is_json_object(entry) else None
    return {
        "readError": None,
        "merged": pr["merged"],
        "inQueue": pr["isInMergeQueue"] or entry is not None,
        "queueRequired": pr["isMergeQueueEnabled"],
        "autoMergeArmed": is_json_object(pr.get("autoMergeRequest")),
        "state": entry.get("state") if entry else None,
        "position": entry.get("position") if entry else None,
        "failedEjections": _failed_ejections(pr),
        "failedRemovals": _failed_removals(pr),
        "lastRemovalReason": _last_removal_reason(pr),
        "ejectedEnqueue": _ejected_enqueue(pr),
    }


def report_queue_routing(result: dict[str, Any], queue: dict[str, Any]) -> int:
    """Correct a successful `gh pr merge` report for a base with a merge queue,
    returning the exit code.

    `gh pr merge` routes every merge on a queue base into the queue, `--auto`
    or not, and exits 0 either way; a queue the rules read did not report is
    therefore seen only here. A base without a queue keeps the report as it was.
    A queue base that shows no result yet reports `merge-pending` with
    `mergeQueue.unconfirmed`, since the request may still be taking effect.
    """
    if queue["readError"]:
        result["merge"]["queueReadError"] = queue["readError"]
        return 0
    if queue["inQueue"]:
        result["action"] = "enqueue"
        result["merged"] = result["autoMergeEnabled"] = False
        result["enqueued"] = True
        result["mergeQueue"] = {"state": queue["state"], "position": queue["position"]}
        return 0
    if not queue["queueRequired"] or queue["merged"]:
        return 0
    result["merged"] = False
    result["autoMergeEnabled"] = queue["autoMergeArmed"]
    result["mergeQueue"] = {
        "state": None,
        "position": None,
        "entersWhenReady": queue["autoMergeArmed"],
    }
    if queue["autoMergeArmed"]:
        result["action"] = "auto-merge"
        return 0
    hold = (
        "gh pr merge succeeded on a merge-queue base, but the pull request does not "
        "yet read back as queued, armed to enter the queue, or merged -- merge "
        "pending, unconfirmed; it may still land; no new request is sent"
    )
    result["action"] = "merge-pending"
    result["ready"] = False
    result["mergeQueue"]["unconfirmed"] = True
    result.setdefault("blockers", []).insert(0, hold)
    result["autoMerge"] = {"ready": False, "blockers": [hold]}
    result["merge"]["message"] = hold
    return 10


def _identity_queue_entries(
    repo: str, branch: str, identity: str
) -> list[dict[str, Any]] | None:
    bm = _bm()
    owner, name = repo.split("/", 1)
    try:
        data = bm.gh_json(
            [
                "api",
                "graphql",
                "-f",
                f"query={UNATTENDED_QUEUE_QUERY}",
                "-f",
                f"o={owner}",
                "-f",
                f"r={name}",
                "-f",
                f"b={branch}",
            ]
        )
    except (RuntimeError, json.JSONDecodeError):
        return None
    queue = json_object(dig(data, "data", "repository", "mergeQueue"))
    entries = json_object(queue.get("entries"))
    nodes = [json_object(n) for n in json_array(entries.get("nodes"))]
    if entries.get("totalCount") != len(nodes):
        return None
    mine = [
        n
        for n in nodes
        if bm.merge_policy.actor_key(n.get("enqueuer")) == identity.casefold()
    ]
    return sorted(
        mine, key=lambda n: (str(n.get("enqueuedAt")), n.get("position") or 0)
    )


__all__ = [
    "_ejected_enqueue",
    "_failed_ejections",
    "_failed_removals",
    "_identity_queue_entries",
    "_last_removal_reason",
    "read_merge_queue",
    "report_queue_routing",
]
