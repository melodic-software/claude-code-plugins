"""Unified diff parsing, net-change equivalence, and base-merge carry checks.

All policy verdicts here delegate to the bundled `merge-holds.mjs` CLI (`eval`
subcommand, synced from `.github/scripts/pr-merge/merge-holds.mjs` via
`scripts/shared-copies.txt`), keeping `.github/scripts/pr-merge/merge-holds.mjs`
as the single hand-written implementation.
"""

from __future__ import annotations

import atexit
import contextlib
import json
import shutil
import subprocess
import threading
from collections.abc import Collection, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import babysit_merge_policy_types as _types
from babysit_util import is_json_array, is_json_object

# https://docs.github.com/en/rest/commits/commits#compare-two-commits
COMPARE_FILES = 300

MERGE_HOLDS = Path(__file__).resolve().parents[3] / "lib" / "merge-holds.mjs"

_worker_lock = threading.Lock()
_worker: subprocess.Popen[str] | None = None


def _close_merge_holds_worker() -> None:
    global _worker
    proc = _worker
    _worker = None
    if proc is None:
        return
    if proc.stdin is not None:
        with contextlib.suppress(OSError):
            proc.stdin.close()
    try:
        proc.wait(timeout=2.0)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=2.0)
    finally:
        for stream in (proc.stdout, proc.stderr):
            if stream is not None:
                with contextlib.suppress(OSError):
                    stream.close()


atexit.register(_close_merge_holds_worker)


def _ensure_worker() -> subprocess.Popen[str]:
    global _worker
    if _worker is not None and _worker.poll() is None:
        return _worker
    _close_merge_holds_worker()
    node = shutil.which("node")
    if node is None:
        raise _types.PolicyReadError("node executable not found on PATH")
    if not MERGE_HOLDS.is_file():
        raise _types.PolicyReadError(f"{MERGE_HOLDS} is missing")
    _worker = subprocess.Popen(  # noqa: S603 -- runs resolved node on bundled merge-holds.mjs
        [node, str(MERGE_HOLDS), "eval", "--stream"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        bufsize=1,
    )
    return _worker


def _write_and_read(proc: subprocess.Popen[str], line: str) -> str:
    if proc.stdin is None or proc.stdout is None:
        raise _types.PolicyReadError("merge-holds.mjs eval pipes are unavailable")
    proc.stdin.write(line)
    proc.stdin.flush()
    return proc.stdout.readline()


def _exchange(line: str) -> str:
    reply = _write_and_read(_ensure_worker(), line)
    if reply:
        return reply
    _close_merge_holds_worker()
    reply = _write_and_read(_ensure_worker(), line)
    if not reply:
        _close_merge_holds_worker()
        raise _types.PolicyReadError("merge-holds.mjs eval exited without a reply")
    return reply


def merge_holds_eval(op: str, payload: Mapping[str, Any]) -> Any:
    """Evaluate one merge-holds.mjs policy operation through its `eval` CLI."""
    line = json.dumps({"op": op, "args": dict(payload)}, separators=(",", ":")) + "\n"
    with _worker_lock:
        try:
            reply = _exchange(line)
        except OSError as exc:
            _close_merge_holds_worker()
            raise _types.PolicyReadError(f"merge-holds.mjs eval {op}: {exc}") from exc
    try:
        answer: Any = json.loads(reply)
    except ValueError as exc:
        raise _types.PolicyReadError(
            f"merge-holds.mjs eval {op}: invalid JSON reply"
        ) from exc
    if not is_json_object(answer) or not answer.get("ok"):
        detail: Any = answer.get("error") if is_json_object(answer) else reply.strip()
        raise _types.PolicyReadError(f"merge-holds.mjs eval {op}: {detail}")
    return answer.get("result")


def same_net_change(decided: Any, current: Any, diffs: Any = None) -> bool:
    """Whether two compare answers (base...head) show the same net change
    (merge-holds.mjs `sameNetChange`)."""
    return bool(
        merge_holds_eval(
            "same-net-change",
            {
                "decided": decided,
                "current": current,
                "diffs": diffs if is_json_array(diffs) else None,
            },
        )
    )


def diff_covers(compare: Any, files: Any) -> bool:
    """Whether diff files `files` cover every file in `compare`
    (merge-holds.mjs `diffCovers`)."""
    return bool(merge_holds_eval("diff-covers", {"compare": compare, "files": files}))


def needs_diff(compare: Any) -> bool:
    """Whether a compare answer's file list stops short of what
    `same_net_change` needs (merge-holds.mjs `needsDiff`)."""
    return bool(merge_holds_eval("needs-diff", {"compare": compare}))


def diff_files(text: Any) -> list[dict[str, Any]] | None:
    """The files of a unified diff (merge-holds.mjs `diffFiles`)."""
    result: Any = merge_holds_eval("diff-files", {"text": text})
    return list(result) if is_json_array(result) else None


def merged_parents(then: Any, now: Any) -> list[str]:
    """The non-first parents of each commit `now` lists beyond `then`
    (merge-holds.mjs `mergedParents`)."""
    return list(merge_holds_eval("merged-parents", {"then": then, "now": now}))


def base_merges_only(
    then: Any, now: Any, start: str, in_base: Collection[str] = frozenset()
) -> bool:
    """Whether every commit `now` lists beyond `then` is a merge of the base
    (merge-holds.mjs `baseMergesOnly`)."""
    return bool(
        merge_holds_eval(
            "base-merges-only",
            {
                "then": then,
                "now": now,
                "start": start,
                "inBase": list(in_base),
            },
        )
    )


@dataclass(frozen=True)
class _BaseMergeCarryRequest:
    then: Any
    now: Any
    start: str
    in_base: Collection[str] = frozenset()
    diffs: Any = None
    changed: Any = None


def base_merge_carry(*args: Any, **kwargs: Any) -> bool:
    """The one base-merge carry (merge-holds.mjs `baseMergeCarry`)."""
    req = _BaseMergeCarryRequest(*args, **kwargs)
    return bool(
        merge_holds_eval(
            "base-merge-carry",
            {
                "then": req.then,
                "now": req.now,
                "start": req.start,
                "inBase": list(req.in_base),
                "diffs": req.diffs if is_json_array(req.diffs) else None,
                "changed": req.changed,
            },
        )
    )


def exact_base_carry(
    merges: Any, based: Any, trees: Any = None, diffs: Any = None
) -> bool:
    """Whether the merges brought exactly the base's changes
    (merge-holds.mjs `exactBaseCarry`)."""
    return bool(
        merge_holds_eval(
            "exact-base-carry",
            {
                "merges": merges,
                "based": based,
                "trees": trees,
                "diffs": diffs if is_json_array(diffs) else None,
            },
        )
    )


__all__ = (
    "COMPARE_FILES",
    "MERGE_HOLDS",
    "_close_merge_holds_worker",
    "base_merge_carry",
    "base_merges_only",
    "diff_covers",
    "diff_files",
    "exact_base_carry",
    "merge_holds_eval",
    "merged_parents",
    "needs_diff",
    "same_net_change",
)
