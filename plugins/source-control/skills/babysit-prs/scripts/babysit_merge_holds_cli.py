"""Persistent CLI bridge to the bundled `merge-holds.mjs` policy module."""

from __future__ import annotations

import atexit
import contextlib
import json
import queue
import shutil
import subprocess
import threading
from collections.abc import Mapping
from pathlib import Path
from typing import Any

import babysit_merge_policy_types as _types
from babysit_util import is_json_object

MERGE_HOLDS = Path(__file__).resolve().parents[3] / "lib" / "merge-holds.mjs"

_REPLY_TIMEOUT_S = 30.0
_worker_lock = threading.Lock()
_worker: subprocess.Popen[str] | None = None
_worker_replies: queue.Queue[str | Exception] | None = None


def _terminate_worker(proc: subprocess.Popen[str], *, force: bool = False) -> None:
    if proc.stdin is not None:
        with contextlib.suppress(OSError):
            proc.stdin.close()
    try:
        if force:
            with contextlib.suppress(OSError):
                proc.kill()
        proc.wait(timeout=2.0)
    except subprocess.TimeoutExpired:
        with contextlib.suppress(OSError):
            proc.kill()
        with contextlib.suppress(subprocess.TimeoutExpired):
            proc.wait(timeout=2.0)
    finally:
        for stream in (proc.stdout, proc.stderr):
            if stream is not None:
                with contextlib.suppress(OSError, ValueError):
                    stream.close()


def _close_merge_holds_worker(*, force: bool = False) -> None:
    global _worker, _worker_replies
    proc = _worker
    _worker = None
    _worker_replies = None
    if proc is None:
        return
    _terminate_worker(proc, force=force)


atexit.register(_close_merge_holds_worker)


def _pump_stdout(stream: Any, replies: queue.Queue[str | Exception]) -> None:
    try:
        while True:
            line: str = stream.readline()
            replies.put(line)
            if not line:
                return
    except (OSError, ValueError) as exc:
        replies.put(exc)


def _ensure_worker() -> tuple[subprocess.Popen[str], queue.Queue[str | Exception]]:
    global _worker, _worker_replies
    if _worker is not None and _worker.poll() is None and _worker_replies is not None:
        return _worker, _worker_replies
    _close_merge_holds_worker()
    node = shutil.which("node")
    if node is None:
        raise _types.PolicyReadError("node executable not found on PATH")
    if not MERGE_HOLDS.is_file():
        raise _types.PolicyReadError(f"{MERGE_HOLDS} is missing")
    proc = subprocess.Popen(  # noqa: S603 -- runs resolved node on bundled merge-holds.mjs
        [node, str(MERGE_HOLDS), "eval", "--stream"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        encoding="utf-8",
        bufsize=1,
    )
    if proc.stdin is None or proc.stdout is None:
        _terminate_worker(proc, force=True)
        raise _types.PolicyReadError("merge-holds.mjs eval pipes are unavailable")
    replies: queue.Queue[str | Exception] = queue.Queue()
    reader = threading.Thread(
        target=_pump_stdout, args=(proc.stdout, replies), daemon=True
    )
    reader.start()
    _worker = proc
    _worker_replies = replies
    return proc, replies


def _write_and_read(
    proc: subprocess.Popen[str],
    replies: queue.Queue[str | Exception],
    line: str,
) -> str:
    if proc.stdin is None or proc.stdout is None:
        raise _types.PolicyReadError("merge-holds.mjs eval pipes are unavailable")
    proc.stdin.write(line)
    proc.stdin.flush()
    try:
        item = replies.get(timeout=_REPLY_TIMEOUT_S)
    except queue.Empty as exc:
        if _worker is proc:
            _close_merge_holds_worker(force=True)
        else:
            _terminate_worker(proc, force=True)
        raise _types.PolicyReadError(
            f"merge-holds.mjs eval timed out after {_REPLY_TIMEOUT_S:g}s"
        ) from exc
    if isinstance(item, Exception):
        if _worker is proc:
            _close_merge_holds_worker(force=True)
        else:
            _terminate_worker(proc, force=True)
        raise _types.PolicyReadError(
            f"merge-holds.mjs eval read failed: {item}"
        ) from item
    return item


def _exchange(line: str) -> str:
    proc, replies = _ensure_worker()
    reply = _write_and_read(proc, replies, line)
    if reply:
        return reply
    _close_merge_holds_worker()
    proc, replies = _ensure_worker()
    reply = _write_and_read(proc, replies, line)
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


__all__ = (
    "MERGE_HOLDS",
    "_REPLY_TIMEOUT_S",
    "_close_merge_holds_worker",
    "merge_holds_eval",
)
