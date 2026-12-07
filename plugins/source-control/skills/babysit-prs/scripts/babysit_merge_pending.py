"""Pending async merge and merge-queue request state persistence and inspection."""

from __future__ import annotations

import importlib
import json
import sys
from dataclasses import dataclass
from datetime import UTC
from pathlib import Path
from types import ModuleType
from typing import Any, cast

from babysit_merge_constants import (
    ASYNC_TERMINAL_STATUSES,
    QUEUE_UNCONFIRMED_LATER_READS,
    SQUASH_SIGNATURE_CAUSE,
)
from babysit_state import state_lock
from babysit_util import is_json_object, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _load_pending(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as exc:
        raise RuntimeError(
            f"pending merge records unreadable at {path}: {exc}"
        ) from exc
    requests = data.get("requests") if is_json_object(data) else None
    if not is_json_object(requests):
        raise RuntimeError(f"pending merge records malformed at {path}")
    return cast(dict[str, Any], requests)


def update_pending(path: Path, key: str, entry: dict[str, Any] | None) -> None:
    """Record (or with None, clear) the one live async merge request for a PR."""
    bm = _bm()
    with state_lock(path):
        requests = _load_pending(path)
        if entry is None:
            if key not in requests:
                return
            requests.pop(key)
        else:
            requests[key] = entry
        bm.write_state(path, {"schema_version": 1, "requests": requests})


def check_pending_request(
    repo: str, number: int, path: Path, *, write: bool = True
) -> dict[str, Any] | None:
    """The PR's recorded async merge request as GitHub reports it now.

    A request left pending stays live on GitHub: it can still merge after a
    hold appears that would refuse a new one. There is no route to cancel it,
    so every later run reads it first. A terminal request, or one GitHub no
    longer returns (404: it keeps a result 24 hours after its latest update),
    clears the record; an unreadable one stays recorded and counts as pending,
    and a corrupt one (an unusable request id) is held however old it is.

    A merged request is checked against every head the gate evaluated
    (`verification`), since its `sha` pinned only this PR. A check that cannot
    read the heads back keeps the record for the next run.

    With `write` False (a report-only run) the report is the same and the
    record is left as it was.
    """
    bm = _bm()
    key = f"{repo}#{number}"
    with state_lock(path):
        entry = _load_pending(path).get(key)
    if not is_json_object(entry):
        return None
    if entry.get("queued"):
        return check_queued_entry(repo, number, path, entry, write=write)
    current = bm.read_async_merge(repo, number, str(entry.get("uuid") or ""))
    report = {
        **entry,
        "status": current["status"] or None,
        "message": current["message"],
    }
    if current.get("corrupt"):
        report["corrupt"] = True
    if current["expired"]:
        report["status"] = "expired"
    if current["status"] == "merged":
        report["verification"] = bm.verify_request_landed(repo, number, entry)
        if report["verification"]["verified"] is None:
            return report
    if write and (current["expired"] or current["status"] in ASYNC_TERMINAL_STATUSES):
        update_pending(path, key, None)
    return report


def _record_active_queue_entry(
    key: str,
    path: Path,
    entry: dict[str, Any],
    queue: dict[str, Any],
    *,
    write: bool,
) -> dict[str, Any]:
    report: dict[str, Any] = {**entry, "status": None, "message": ""}
    if queue["inQueue"]:
        report["status"] = "queued"
        report["mergeQueue"] = {
            "state": queue["state"],
            "position": queue["position"],
        }
    else:
        report["status"] = "armed"
        report["mergeQueue"] = {
            "state": None,
            "position": None,
            "entersWhenReady": True,
        }
    if write and entry.get("unconfirmed"):
        confirmed = {
            field: value
            for field, value in entry.items()
            if field not in ("unconfirmed", "unseenReads")
        }
        update_pending(path, key, confirmed)
    return report


def _handle_unconfirmed_queue_entry(
    key: str,
    path: Path,
    entry: dict[str, Any],
    report: dict[str, Any],
    *,
    write: bool,
) -> bool:
    unseen = _unseen_reads(entry) + 1
    report["unseenReads"] = unseen
    if unseen < QUEUE_UNCONFIRMED_LATER_READS:
        report["status"] = "unconfirmed"
        report["mergeQueue"] = {
            "state": None,
            "position": None,
            "unconfirmed": True,
        }
        if write:
            update_pending(path, key, {**entry, "unseenReads": unseen})
        return True
    report["status"] = "dequeued"
    return False


def check_queued_entry(
    repo: str, number: int, path: Path, entry: dict[str, Any], *, write: bool = True
) -> dict[str, Any]:
    """A recorded merge-queue entry as GitHub reports it now.

    `queued` while the PR is still in the queue, `armed` while auto-merge will
    put it there, `merged` once it landed (checked against the recorded head),
    and `dequeued` when it left the queue without merging. An entry recorded
    `unconfirmed` (the queue showed no result yet) that reads back queued or
    armed is confirmed; one still showing nothing reads `unconfirmed` for
    `QUEUE_UNCONFIRMED_LATER_READS` runs and then `dequeued`. An unreadable
    queue keeps the record with status None; a merge whose head cannot be read
    back keeps it with status `merged` and `verified` None, and
    `queued_entry_hold` holds a merged entry on `verified`.
    """
    bm = _bm()
    key = f"{repo}#{number}"
    queue = bm.read_merge_queue(repo, number)
    report: dict[str, Any] = {**entry, "status": None, "message": ""}
    if queue["readError"]:
        report["message"] = queue["readError"]
        return report
    if queue["inQueue"] or (queue["autoMergeArmed"] and not queue["merged"]):
        return _record_active_queue_entry(key, path, entry, queue, write=write)
    if queue["merged"]:
        report["status"] = "merged"
        report["verification"] = bm.verify_request_landed(repo, number, entry)
        if report["verification"]["verified"] is None:
            return report
    elif entry.get("unconfirmed"):
        if _handle_unconfirmed_queue_entry(key, path, entry, report, write=write):
            return report
    else:
        report["status"] = "dequeued"
        report["removalReason"] = queue.get("lastRemovalReason")
    if write:
        update_pending(path, key, None)
    return report


def _unseen_reads(entry: dict[str, Any]) -> int:
    count = entry.get("unseenReads")
    return count if isinstance(count, int) and not isinstance(count, bool) else 0


@dataclass(frozen=True)
class _RecordPendingRequest:
    path: Path
    repo: str
    number: int
    record: dict[str, Any]
    pin: str
    result: dict[str, Any]


def _record_pending(*args: Any, **kwargs: Any) -> None:
    req = _RecordPendingRequest(*args, **kwargs)
    bm = _bm()
    key = f"{req.repo}#{req.number}"
    live = (
        bool(req.record.get("uuid"))
        and req.record.get("status") not in ASYNC_TERMINAL_STATUSES
    )
    entry: dict[str, Any] | None = None
    if req.record.get("success") and req.record.get("status") == "enqueued":
        entry = _queued_entry(req.pin)
    elif live:
        entry = {
            "uuid": req.record["uuid"],
            "head": req.pin,
            "mergeAction": req.record.get("mergeAction"),
            "requestedAt": _requested_at(),
        }
        stack = json_object(req.result.get("stack"))
        if stack.get("landsLowerLayers"):
            entry["stack"] = {
                "number": stack.get("number"),
                "layers": [
                    {"number": layer, "headRefOid": head}
                    for layer, head in bm._evaluated_layers(req.result)
                ],
            }
    _write_pending(req.path, key, entry, req.result)


def _requested_at() -> str:
    return _bm().datetime.now(UTC).isoformat().replace("+00:00", "Z")


def _queued_entry(pin: str, *, unconfirmed: bool = False) -> dict[str, Any]:
    entry: dict[str, Any] = {
        "queued": True,
        "head": pin,
        "mergeAction": "merge_queue",
        "requestedAt": _requested_at(),
    }
    if unconfirmed:
        entry["unconfirmed"] = True
        entry["unseenReads"] = 0
    return entry


def _write_pending(
    path: Path, key: str, entry: dict[str, Any] | None, result: dict[str, Any]
) -> None:
    try:
        update_pending(path, key, entry)
    except (RuntimeError, OSError) as exc:
        result["pendingRecordError"] = (
            f"could not record the pending merge request ({exc}); a later run will "
            "not know it is live"
        )


def _queue_position(queue: dict[str, Any]) -> str:
    position = queue.get("position")
    where = "position unknown" if position is None else f"position {position}"
    return f"{where}, state {queue.get('state') or 'unknown'}"


def queued_entry_hold(
    prior: dict[str, Any], verified: Any
) -> tuple[str | None, str | None]:
    """`(hold, reason)` for a recorded merge-queue entry. A hold with no reason
    is a merge that may still land; `(None, None)` is a confirmed merge."""
    status = prior.get("status")
    since = prior.get("requestedAt")
    if status == "queued":
        queue = json_object(prior.get("mergeQueue"))
        return (
            f"in the merge queue ({_queue_position(queue)}) since {since} -- "
            "queued, not merged; it may still land; no new request is sent",
            None,
        )
    if status == "armed":
        return (
            f"armed since {since} to enter the merge queue when its requirements "
            "pass -- not merged; it may still land; no new request is sent",
            None,
        )
    if status == "unconfirmed":
        return (
            f"gh pr merge succeeded at {since} on a merge-queue base, and the pull "
            f"request still reads back as neither queued, armed, nor merged (later "
            f"read {prior.get('unseenReads')} of {QUEUE_UNCONFIRMED_LATER_READS}) -- "
            "merge pending, unconfirmed; it may still land; no new request is sent",
            None,
        )
    if status == "dequeued" and prior.get("unconfirmed"):
        unseen = (
            f"gh pr merge succeeded at {since} on a merge-queue base, but the pull "
            f"request read back as neither queued, armed, nor merged on "
            f"{prior.get('unseenReads')} later runs -- dequeued, not merged; the "
            "record is cleared and the next run gates it again"
        )
        return unseen, unseen
    if status is None:
        return (
            f"the merge-queue entry recorded at {since} could not be read "
            f"({prior.get('message')}) -- merge pending; it may still land; no new "
            "request is sent",
            None,
        )
    if status == "dequeued":
        removal = prior.get("removalReason")
        cause = (
            f"the queue removed it as {removal!r}"
            if removal
            else "removed by hand or through the API, a failed or timed-out queue "
            "check, or a requirement it no longer meets"
        )
        if removal == "branch_protection_failure":
            cause += f"; {SQUASH_SIGNATURE_CAUSE}"
        dequeued = (
            f"left the merge queue without merging (queued at {since}): {cause} -- "
            "dequeued, not merged; the record is cleared and the next run gates it "
            "again"
        )
        return dequeued, dequeued
    if verified is not True:
        unconfirmed = "the merge-queue entry merged, but " + (
            "the head it landed could not be read back -- unconfirmed; the record "
            "is kept and re-checked next run"
            if verified is None
            else "the head it landed is not the head the gate evaluated -- "
            "escalate to a human"
        )
        return unconfirmed, unconfirmed
    return None, None


__all__ = [
    "_load_pending",
    "_queue_position",
    "_queued_entry",
    "_record_pending",
    "_requested_at",
    "_unseen_reads",
    "_write_pending",
    "check_pending_request",
    "check_queued_entry",
    "queued_entry_hold",
    "update_pending",
]
