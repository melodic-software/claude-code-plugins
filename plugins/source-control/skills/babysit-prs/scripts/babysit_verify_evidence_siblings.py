"""Cross-PR FAIL aggregation and sibling-PR counting mixin for Reader."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import json_object
from babysit_verify_evidence_constants import SIBLING_UNREADABLE
from babysit_verify_evidence_models import (
    _bot_login,
    _by_lane,
    _capped_records,
    _UnreadableError,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass(frozen=True)
class _ElsewhereRequest:
    number: int
    failed_by_pr: dict[int, set[str]]
    unread_prs: dict[int, list[Any]]
    failed_by_issue: dict[int, set[tuple[int, str]]]
    unread_issues: dict[int, set[int]]
    fail_times: dict[tuple[int, str], list[Any]]


class _ReaderSiblingsMixin:
    def _other_pr_counted(self, other: int) -> bool:
        mp = _ve().merge_policy
        if other not in self._counted:
            try:
                pull = self._pull(other)
            except mp.PolicyReadError as exc:
                raise _UnreadableError(f"#{other} state: {exc}") from exc
            user = json_object(pull.get("user"))
            self._counted[other] = self._counts(
                "MERGED" if pull.get("merged_at") else str(pull.get("state")).upper(),
                {
                    "__typename": user.get("type"),
                    "login": _bot_login(str(user.get("login") or "")),
                },
            )
        return self._counted[other]

    def _is_stamp_after_floor(self, stamp: Any, floor: datetime | None) -> bool:
        pm = _ve().postmerge
        try:
            return floor is None or pm._time(stamp) > floor
        except pm.PostMergeReadError:
            return True

    def _stamp_after_floor(self, stamps: Iterable[Any], floor: datetime | None) -> bool:
        return any(self._is_stamp_after_floor(stamp, floor) for stamp in stamps)

    def _is_drafted_fail(self, pr_n: int, sha: str) -> bool:
        run_ids = self._fail_runs.get((pr_n, sha), [])
        return bool(run_ids) and all(self._draft_judged(sha, r) for r in run_ids)

    def _collect_issue_siblings(
        self,
        req: _ElsewhereRequest,
        live: dict[Any, Any],
        closers: dict[Any, dict[int, bool]],
        floors: dict[Any, datetime | None],
    ) -> tuple[dict[int, set[str]], dict[int, set[int]]]:
        heads: dict[int, set[str]] = {}
        for_issues: dict[int, set[int]] = {}
        for n in live:
            named = req.failed_by_issue.get(n, set())
            pairs = named | {
                (p, sha) for p in closers[n] for sha in req.failed_by_pr.get(p, set())
            }
            for pr_n, sha in pairs:
                if self._stamp_after_floor(
                    req.fail_times.get((pr_n, sha), [None]), floors[n]
                ) and not self._is_drafted_fail(pr_n, sha):
                    heads.setdefault(pr_n, set()).add(sha)
            for pr_n in {
                *closers[n],
                *req.unread_issues.get(n, set()),
                *(p for p, _ in named),
            }:
                for_issues.setdefault(pr_n, set()).add(n)
        return heads, for_issues

    def _elsewhere(self, *args: Any, **kwargs: Any) -> tuple[dict[Any, Any], set[str]]:
        """The live issues (`_closing_issues`) and the heads of counted FAILs
        of the other pull requests for them that still count (`_counts`)."""
        req = _ElsewhereRequest(*args, **kwargs)
        live = self._live_issues.pop(req.number, None)
        if live is None:
            live = self._closing_issues(req.number)
        closers = {n: self._closers(issue) for n, issue in live.items()}
        floors = {n: self._attempt_floor(issue) for n, issue in live.items()}
        heads, for_issues = self._collect_issue_siblings(req, live, closers, floors)
        unread = {
            pr_n
            for pr_n, issues in for_issues.items()
            if any(
                self._stamp_after_floor(req.unread_prs.get(pr_n, []), floors[n])
                for n in issues
            )
        }
        listed = {p: on for states in closers.values() for p, on in states.items()}
        others = {p for p, counted in listed.items() if counted}
        for other in sorted((heads.keys() | unread) - listed.keys() - {req.number}):
            if self._other_pr_counted(other):
                others.add(other)
        others.discard(req.number)
        if others & unread:
            raise _UnreadableError(SIBLING_UNREADABLE)
        return live, set().union(*(heads.get(n, set()) for n in others))

    def _finished(self, number: int) -> bool:
        """Whether pull request `number`, whose FAIL ties to the one judged
        only by recording its head branch, merged."""
        mp = _ve().merge_policy
        try:
            pull = json_object(self._pull(number))
        except mp.PolicyReadError:
            return False
        return bool(pull.get("merged_at"))

    def _counts(self, state: Any, author: Any) -> bool:
        """Whether a pull request in `state` (`OPEN`, `CLOSED` or `MERGED`)
        by `author` still counts toward another's cap."""
        return state == "OPEN" or (
            state == "CLOSED" and not _by_lane(author, self.agent_identity)
        )

    def _closers(self, issue: Any) -> dict[int, bool]:
        """Each pull request in this repository that closes `issue`, and
        whether it still counts (`_counts`)."""
        return {
            node["number"]: self._counts(node.get("state"), node.get("author"))
            for node in map(
                json_object,
                json_object(issue.get("closedByPullRequestsReferences")).get("nodes"),
            )
            if json_object(node.get("repository")).get("nameWithOwner") == self.repo
            and type(node.get("number")) is int
        }

    def _parse_stamp(self, stamp: Any) -> datetime | None:
        pm = _ve().postmerge
        try:
            return pm._time(stamp)
        except pm.PostMergeReadError:
            return None

    def _attempt_floor(self, issue: Any) -> datetime | None:
        """The newest capped-close record on `issue` the lanes App wrote and
        nobody else edited (`_capped_records`)."""
        times = [
            parsed
            for stamp in _capped_records(issue, self.agent_identity)
            if (parsed := self._parse_stamp(stamp)) is not None
        ]
        return max(times, default=None)

    def _newest(self, passes: list[tuple[int, str, Any]]) -> list[tuple[int, str, Any]]:
        """The passes whose runs started last (`run_started_at`). When any
        start time is missing or unreadable, every pass decides."""
        pm = _ve().postmerge
        try:
            started = [pm._time(self._started.get(r)) for r, _, _ in passes]
        except pm.PostMergeReadError:
            return passes
        last = max(started)
        return [p for p, s in zip(passes, started, strict=True) if s == last]


__all__ = ["_ReaderSiblingsMixin"]
