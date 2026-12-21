"""Persistent CLI bridge to the bundled `merge-holds.mjs` policy module."""

from __future__ import annotations

import atexit
import contextlib
import json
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
    global _worker
    proc = _worker
    _worker = None
    if proc is None:
        return
    _terminate_worker(proc, force=force)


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
        stderr=subprocess.DEVNULL,
        text=True,
        encoding="utf-8",
        bufsize=1,
    )
    return _worker


def _read_line_with_timeout(stream: Any, timeout: float) -> str:
    result: list[str] = []
    errors: list[Exception] = []

    def _reader() -> None:
        try:
            result.append(stream.readline())
        except (OSError, ValueError) as exc:
            errors.append(exc)

    thread = threading.Thread(target=_reader, daemon=True)
    thread.start()
    thread.join(timeout)
    if thread.is_alive():
        raise TimeoutError(f"merge-holds.mjs eval timed out after {timeout:g}s")
    if errors:
        raise errors[0]
    return result[0] if result else ""


def _write_and_read(proc: subprocess.Popen[str], line: str) -> str:
    if proc.stdin is None or proc.stdout is None:
        raise _types.PolicyReadError("merge-holds.mjs eval pipes are unavailable")
    proc.stdin.write(line)
    proc.stdin.flush()
    try:
        return _read_line_with_timeout(proc.stdout, _REPLY_TIMEOUT_S)
    except TimeoutError as exc:
        if _worker is proc:
            _close_merge_holds_worker(force=True)
        else:
            _terminate_worker(proc, force=True)
        raise _types.PolicyReadError(str(exc)) from exc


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


__all__ = (
    "MERGE_HOLDS",
    "_REPLY_TIMEOUT_S",
    "_close_merge_holds_worker",
    "merge_holds_eval",
)
