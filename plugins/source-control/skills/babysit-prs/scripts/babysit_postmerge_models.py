"""Exceptions, dataclasses, markers, and pure formatting/parsing helpers for post-merge checks."""

from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Any

import babysit_merge_policy as policy
from babysit_gh import is_owner_repo_pair
from babysit_postmerge_constants import (
    _QUARANTINE_RE,
    _SUITE_RE,
    EXIT_FAILURE,
    EXIT_UNREADABLE,
    EXIT_UNVERIFIED,
    GATE_SUITE_PREFIXES,
    AutoMerge,
)
from babysit_util import json_object


class PostMergeReadError(RuntimeError):
    """A GitHub read the verdict depends on failed or returned an unknown shape."""


class _RunSearchCappedError(PostMergeReadError):
    """A run listing reached RUN_SEARCH_CAP, so it may be missing runs."""


_RunSearchCapped = _RunSearchCappedError


class UnlistedRecordHoldError(PostMergeReadError):
    """A github-actions[bot] dispatch by the deadline whose record listing read
    empty twice, with no recorded lane run after the deadline completed.
    `hold` names the case for the report; `dispatch`: no bot dispatch after
    the deadline exists yet, so the one fresh run is asked for."""

    def __init__(self, message: str, *, hold: str, dispatch: bool = False) -> None:
        super().__init__(message)
        self.hold = hold
        self.dispatch = dispatch


UnlistedRecordHold = UnlistedRecordHoldError


class PostMergeWriteError(RuntimeError):
    """A remediation write failed."""


class UncoveredMergeStopError(Exception):
    """`check(stop_uncovered=True)` found a judged merge that no listed
    dispatch run created at or after its merge can cover, so the verdict is
    unreadable or `needs_dispatch`. Not a `PostMergeReadError`: it ends the
    check rather than making the verdict unreadable."""

    def __init__(self, number: int) -> None:
        super().__init__(f"#{number}: no dispatch run created since its merge")
        self.number = number


UncoveredMergeStop = UncoveredMergeStopError


def demotion_marker(sha: str, signal: str) -> str:
    return policy.record_marker(policy.DEMOTION_KIND, sha, signal)


def quarantine_marker(suite: str) -> str:
    return f"<!-- post-merge-quarantine suite={suite} -->"


def quarantine_title(branch: str, suite: str) -> str:
    return f"Quarantined suite fails on {branch}: {suite}"


def is_gate_suite(suite: str) -> bool:
    return suite.startswith(GATE_SUITE_PREFIXES)


def check_key(check: str) -> str:
    """`check` (`<job>`, `<job> (<leg>)` or `<job>: <gate>`) with its job
    name lower-cased and its spaces made hyphens, so a baseline run tested
    before the jobs got display names (`test-bash (0)`) matches the same check
    after (`Test Bash (0)`)."""
    job, colon, gate = check.partition(": ")
    name, paren, leg = job.partition(" (")
    return f"{name.lower().replace(' ', '-')}{paren}{leg}{colon}{gate}"


def _split_repo(repo: str) -> tuple[str, str]:
    owner, _, name = repo.partition("/")
    if not is_owner_repo_pair(owner, name):
        raise PostMergeReadError(f"not an owner/repo pair: {repo!r}")
    return owner, name


def _login_key(login: Any) -> str:
    """A REST login (an App is `app[bot]`), compared exactly: a User may own the
    bare slug `app`, so the suffix is never stripped."""
    return str(login or "").strip().casefold()


_actor_key = policy.actor_key


def _time(value: Any) -> datetime:
    try:
        parsed = datetime.fromisoformat(str(value))
    except ValueError as exc:
        raise PostMergeReadError(f"not a timestamp: {value!r}") from exc
    if parsed.utcoffset() is None:
        raise PostMergeReadError(f"a timestamp without an offset: {value!r}")
    return parsed


def _stamp(at: datetime) -> str:
    return at.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def _first_line(text: Any) -> str:
    return str(text or "").lstrip().split("\n", 1)[0].strip()


def _quarantined_suite(body: Any) -> str | None:
    match = _QUARANTINE_RE.fullmatch(_first_line(body))
    return match[1] if match and _SUITE_RE.fullmatch(match[1]) else None


def _positive_id(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and value > 0


def _is_job_id(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and value > 0


@dataclass(frozen=True)
class Failure:
    signal: str
    merge: AutoMerge
    run_url: str | None
    detail: str
    checks: tuple[str, ...] = ()

    @property
    def marker(self) -> str:
        return demotion_marker(self.merge.merge_commit or "", self.signal)


@dataclass(frozen=True)
class Rerun:
    """A red full run waiting for the wrapper's one `rerun-failed-jobs`."""

    run_id: int
    url: str
    signal: str
    lane: bool = False


@dataclass(frozen=True)
class Quarantine:
    """A failing suite outside the affected set, excused from demotion: with
    no open quarantine issue yet (`file_quarantines` files one) or under an
    open one that has not expired (it gets a sighting comment)."""

    suite: str
    run_url: str
    sha: str


@dataclass(frozen=True)
class MergeState:
    merge: AutoMerge
    verified: bool
    pending: tuple[str, ...]
    dispatch_covered: bool
    settled: bool = False
    settleable: bool = False
    final_by_runs: bool = False


@dataclass(frozen=True)
class PostMergeVerdict:
    readable: bool
    reason: str | None = None
    merges: tuple[MergeState, ...] = ()
    failures: tuple[Failure, ...] = ()
    reruns: tuple[Rerun, ...] = ()
    flakes: tuple[str, ...] = ()
    unattributed: tuple[str, ...] = ()
    warnings: tuple[str, ...] = ()
    branch: str | None = None
    quarantines: tuple[Quarantine, ...] = ()
    hold: str | None = None
    recover_dispatch: bool = False
    excuses_expire_at: datetime | None = None
    pins: Mapping[int, str | None] = field(default_factory=dict)
    outstanding_since: datetime | None = None
    judged_runs: Mapping[int, str] | None = None

    @property
    def ok(self) -> bool:
        return self.readable and not self.failures

    @property
    def needs_dispatch(self) -> bool:
        """An unverified auto-merge has no identity dispatch run covering it.
        One run on the branch tip covers every earlier merge."""
        return self.recover_dispatch or (
            self.readable
            and any(not s.verified and not s.dispatch_covered for s in self.merges)
        )

    def is_verified(self, merge: Any) -> bool:
        """Whether the auto-merge numbered like `merge` is verified; the
        `verified` callable for `in_flight`. Unknown or unreadable is False."""
        number = getattr(merge, "number", None)
        return self.ok and any(
            s.verified and s.merge.number == number for s in self.merges
        )

    def report(self) -> dict[str, Any]:
        judged = (
            {}
            if self.judged_runs is None
            else {
                "judgedRuns": {str(n): at for n, at in sorted(self.judged_runs.items())}
            }
        )
        return {
            "ok": self.ok,
            "readable": self.readable,
            "reason": self.reason,
            "hold": self.hold,
            "autoMerges": [
                {
                    "number": s.merge.number,
                    "url": s.merge.url,
                    "mergeCommit": s.merge.merge_commit,
                    "mergedAt": s.merge.merged_at,
                    "verified": s.verified,
                    "pending": list(s.pending),
                    "settled": s.settled,
                }
                for s in self.merges
            ],
            "settle": [
                {"number": s.merge.number, "mergeCommit": s.merge.merge_commit}
                for s in self.merges
                if self.readable and s.settleable
            ],
            "failures": [
                {
                    "signal": f.signal,
                    "number": f.merge.number,
                    "mergeCommit": f.merge.merge_commit,
                    "run": f.run_url,
                    "detail": f.detail,
                }
                for f in self.failures
            ],
            "reruns": [
                {
                    "runId": r.run_id,
                    "url": r.url,
                    "signal": r.signal,
                    "laneDispatched": r.lane,
                }
                for r in self.reruns
            ],
            "flakes": list(self.flakes),
            "unattributed": list(self.unattributed),
            "quarantines": [
                {"suite": q.suite, "run": q.run_url, "sha": q.sha}
                for q in self.quarantines
            ],
            "needsDispatch": self.needs_dispatch,
            "warnings": list(self.warnings),
            "branch": self.branch,
            "excusesExpireAt": (
                self.excuses_expire_at.isoformat() if self.excuses_expire_at else None
            ),
            "pins": {str(n): sha for n, sha in sorted(self.pins.items())},
            "outstandingSince": (
                self.outstanding_since.isoformat() if self.outstanding_since else None
            ),
            **judged,
        }


@dataclass(frozen=True)
class Run:
    id: int
    attempt: int
    status: str
    conclusion: str | None
    head_sha: str
    head_branch: str | None
    created_at: datetime
    url: str
    actor: str
    triggering_actor: str
    updated_at: str | None = field(default=None, compare=False)

    @classmethod
    def from_api(cls, payload: Any) -> Run:
        item = json_object(payload)
        run_id, attempt = item.get("id"), item.get("run_attempt")
        if (
            not isinstance(run_id, int)
            or not isinstance(attempt, int)
            or not isinstance(item.get("head_sha"), str)
        ):
            raise PostMergeReadError(
                f"workflow run: an unknown shape {str(payload)[:120]!r}"
            )
        return cls(
            id=run_id,
            attempt=attempt,
            status=str(item.get("status") or ""),
            conclusion=item.get("conclusion"),
            head_sha=item["head_sha"],
            head_branch=item.get("head_branch"),
            created_at=_time(item.get("created_at")),
            url=str(item.get("html_url") or ""),
            actor=_login_key(json_object(item.get("actor")).get("login")),
            triggering_actor=_login_key(
                json_object(item.get("triggering_actor")).get("login")
            ),
            updated_at=updated
            if isinstance(updated := item.get("updated_at"), str)
            else None,
        )


@dataclass
class _Tally:
    failures: list[Failure] = field(default_factory=list)
    reruns: dict[int, Rerun] = field(default_factory=dict)
    flakes: dict[str, None] = field(default_factory=dict)
    unattributed: dict[str, None] = field(default_factory=dict)
    outstanding: list[datetime] = field(default_factory=list)


@dataclass(frozen=True)
class Anchor:
    """The floor a trusted run advanced the lane check to, and the merges
    after it that run (or one before it) judged final from their runs."""

    at: datetime
    passed: frozenset[int] = frozenset()


def _settled_state(merge: AutoMerge) -> MergeState:
    return MergeState(merge, True, (), dispatch_covered=True, settled=True)


def verdict_exit(verdict: PostMergeVerdict) -> int:
    """3 unreadable, 1 a failure, 5 an auto-merge not yet verified, else 0:
    only 0 lets a merge proceed, so code, not prose, holds the lane."""
    if not verdict.readable:
        return EXIT_UNREADABLE
    if verdict.failures:
        return EXIT_FAILURE
    if any(not state.verified for state in verdict.merges):
        return EXIT_UNVERIFIED
    return 0


__all__ = [
    "Anchor",
    "Failure",
    "MergeState",
    "PostMergeReadError",
    "PostMergeVerdict",
    "PostMergeWriteError",
    "Quarantine",
    "Rerun",
    "Run",
    "UncoveredMergeStop",
    "UncoveredMergeStopError",
    "UnlistedRecordHold",
    "UnlistedRecordHoldError",
    "_RunSearchCapped",
    "_RunSearchCappedError",
    "_Tally",
    "_actor_key",
    "_first_line",
    "_is_job_id",
    "_login_key",
    "_positive_id",
    "_quarantined_suite",
    "_settled_state",
    "_split_repo",
    "_stamp",
    "_time",
    "check_key",
    "demotion_marker",
    "is_gate_suite",
    "quarantine_marker",
    "quarantine_title",
    "verdict_exit",
]
