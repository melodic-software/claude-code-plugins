"""Rate-limit pacer, cutover calculation, and window helpers for legacy-fails builds."""

from __future__ import annotations

import base64
import contextlib
import importlib
import json
import sys
import time
from collections.abc import Callable, Iterator
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_util import json_object
from babysit_verify_evidence_constants import WORKFLOW_PATH
from babysit_verify_evidence_models import REPOSITORY_FIELDS, _UnreadableError
from babysit_verify_evidence_reader import Reader


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


LEGACY_CHECKPOINT_VERSION = 2
LISTING_FAILS_PAGES_CAP = 600
CUTOVER_MARGIN = timedelta(hours=1)
RUN_WINDOW_MINIMUM = timedelta(minutes=1)
RUN_FIELDS_KEPT = (
    "id",
    "status",
    "path",
    "event",
    "head_branch",
    "head_sha",
    "created_at",
    "updated_at",
)
# A run can be re-run up to 30 days after its first run; a day over covers the boundary:
# https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs
RERUN_LOOKBACK = timedelta(days=31)
RUNNING_STATUSES = ("queued", "in_progress", "waiting", "requested", "pending")
RATE_LIMIT_SIGNS = (
    "rate limit",
    "HTTP 429",
    "retry-after",
    "Retry-After",
    "x-ratelimit-remaining: 0",
)


class _BuildStoppedError(Exception):
    """The per-run build stopped for a limit; its checkpoint resumes it."""


_BuildStopped = _BuildStoppedError


@dataclass
class _Pacer:
    """Every GitHub call the per-run build makes, paced and counted."""

    real: Callable[..., Any]
    per_second: float
    window_cap: int
    min_remaining: int
    breaker_file: str | None
    state_file: str | None = None
    calls: int = 0
    window_calls: int = 0
    window_reset: int | None = None
    limited: str | None = None
    stopped: str | None = None
    _last: float | None = None

    def _stop(self, why: str) -> _BuildStoppedError:
        self.stopped = why
        return _BuildStoppedError(why)

    def _cap_stop(self, calls: int) -> _BuildStoppedError:
        reset = datetime.fromtimestamp(self.window_reset or 0, UTC).isoformat()
        return self._stop(
            f"{calls} calls in the window that resets at {reset}, the cap"
        )

    def _pace(self) -> None:
        if self._last is not None and self.per_second > 0:
            wait = self._last + 1.0 / self.per_second - time.monotonic()
            if wait > 0:
                _ve()._listing_sleep(wait)
        self._last = time.monotonic()

    def _raw(self, args: list[str], **kwargs: Any) -> Any:
        self._pace()
        self.calls += 1
        self.window_calls += 1
        with _ve().single_attempt():
            proc = self.real(args, **kwargs)
        detail = proc.stderr if isinstance(proc.stderr, str) else ""
        if proc.returncode != 0 and any(s in detail for s in RATE_LIMIT_SIGNS):
            self.limited = detail.strip()[:300] or "a rate-limit answer"
        return proc

    def _read_core_rate_limit(self) -> tuple[int, int]:
        proc = self._raw(["api", "rate_limit"])
        if self.limited:
            raise self._stop(f"rate limited: {self.limited}")
        try:
            body = json_object(json.loads(proc.stdout))
            core = json_object(json_object(body.get("resources")).get("core"))
            remaining, reset = core["remaining"], core["reset"]
        except (ValueError, KeyError, TypeError) as exc:
            raise self._stop(f"the rate limit could not be read: {exc}") from exc
        if type(remaining) is not int or type(reset) is not int:
            raise self._stop("the rate limit could not be read")
        return remaining, reset

    def _saved_window_calls(self, reset: int) -> int:
        if not self.state_file:
            return 0
        try:
            saved = json_object(
                json.loads(Path(self.state_file).read_text(encoding="utf-8"))
            )
        except (OSError, ValueError):
            return 0
        if saved.get("reset") == reset and type(saved.get("calls")) is int:
            return saved["calls"]
        return 0

    def open_window(self) -> None:
        """Read the rate limit and start a window, or raise `_BuildStopped`."""
        if self.breaker_file and Path(self.breaker_file).exists():
            raise self._stop(f"the breaker is on ({self.breaker_file})")
        remaining, reset = self._read_core_rate_limit()
        if remaining < self.min_remaining:
            raise self._stop(
                f"core remaining {remaining} is under {self.min_remaining}"
            )
        if self.window_reset is not None:
            self.report()
        kept = self._saved_window_calls(reset)
        self.window_reset, self.window_calls = reset, kept + 1
        self._keep()
        if self.window_calls > self.window_cap:
            raise self._cap_stop(self.window_calls - 1)

    def _keep(self) -> None:
        if self.state_file and self.window_reset is not None:
            Path(self.state_file).write_text(
                json.dumps({"reset": self.window_reset, "calls": self.window_calls}),
                encoding="utf-8",
            )

    def report(self) -> None:
        reset = (
            datetime.fromtimestamp(self.window_reset, UTC).isoformat()
            if self.window_reset is not None
            else None
        )
        print(
            f"legacy-fails: window reset={reset} calls={self.window_calls} total={self.calls}",
            file=sys.stderr,
        )

    def __call__(self, args: list[str], **kwargs: Any) -> Any:
        if self.limited:
            raise self._stop(f"rate limited: {self.limited}")
        if (
            self.window_reset is None
            or _ve()._wall_clock().timestamp() >= self.window_reset
        ):
            self.open_window()
        if self.window_calls >= self.window_cap:
            raise self._cap_stop(self.window_calls)
        proc = self._raw(args, **kwargs)
        self._keep()
        if self.limited:
            raise self._stop(f"rate limited: {self.limited}")
        return proc


def _kept_run(run: dict[str, Any]) -> dict[str, Any]:
    return {
        **{k: run.get(k) for k in RUN_FIELDS_KEPT},
        **{
            k: {"full_name": json_object(run.get(k)).get("full_name")}
            for k in REPOSITORY_FIELDS
        },
    }


def cutover_of(reader: Reader, merge_sha: str) -> datetime:
    """When FAIL_INDEX reached main: the committer date of `merge_sha`, a
    commit main holds whose pr-verify.yml sets FAIL_INDEX, plus
    `CUTOVER_MARGIN`."""
    ve = _ve()
    if ve.merge_policy.SHA_RE.fullmatch(merge_sha) is None:
        raise _UnreadableError("--merge-sha must be a full commit SHA")
    commit = json_object(
        reader._actions(
            ["api", f"repos/{reader.repo}/commits/{merge_sha}"], "merge commit"
        )
    )
    date = ve._when(
        json_object(json_object(commit.get("commit")).get("committer")).get("date")
    )
    if date is None:
        raise _UnreadableError(f"commit {merge_sha} has no committer date")
    if not reader._contains(merge_sha):
        raise _UnreadableError(f"commit {merge_sha} is not on {reader.branch}")
    workflow = json_object(
        reader._actions(
            ["api", f"repos/{reader.repo}/contents/{WORKFLOW_PATH}?ref={merge_sha}"],
            "pr-verify.yml at the merge commit",
        )
    )
    try:
        text = base64.b64decode(str(workflow.get("content") or "")).decode("utf-8")
    except ValueError as exc:
        raise _UnreadableError(f"pr-verify.yml at {merge_sha}: {exc}") from exc
    if 'FAIL_INDEX: "1"' not in text:
        raise _UnreadableError(f"pr-verify.yml at {merge_sha} sets no FAIL_INDEX")
    return date + CUTOVER_MARGIN


def _windows(since: datetime, until: datetime) -> list[tuple[datetime, datetime]]:
    out, start = [], since
    while start < until:
        end = min(start + timedelta(days=1), until)
        out.append((start, end))
        start = end
    return out


def _stamp(at: datetime) -> str:
    return at.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


@contextlib.contextmanager
def _paced_gh(pacer: _Pacer) -> Iterator[None]:
    """Route the reader's gh calls (`postmerge.gh_capture`) through `pacer`."""
    pm = _ve().postmerge
    real = pm.gh_capture
    pm.gh_capture = pacer
    try:
        yield
    finally:
        pm.gh_capture = real


__all__ = [
    "CUTOVER_MARGIN",
    "LEGACY_CHECKPOINT_VERSION",
    "LISTING_FAILS_PAGES_CAP",
    "RATE_LIMIT_SIGNS",
    "RERUN_LOOKBACK",
    "RUNNING_STATUSES",
    "RUN_FIELDS_KEPT",
    "RUN_WINDOW_MINIMUM",
    "_BuildStopped",
    "_BuildStoppedError",
    "_Pacer",
    "_kept_run",
    "_paced_gh",
    "_stamp",
    "_windows",
    "cutover_of",
]
