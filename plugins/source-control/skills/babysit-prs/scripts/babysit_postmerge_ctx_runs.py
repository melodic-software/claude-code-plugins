"""Run lookup, superseding, replacement, attempt caching, and outcome mixin for _Context."""

from __future__ import annotations

import importlib
import re
import sys
from datetime import datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import quote

from babysit_postmerge_constants import (
    _FULL_SHA,
    ATTEMPT_JOBS_MAX,
    ATTEMPTS_VERSION,
    FLAKE,
    FULL_RUN_ALLOWANCE,
    FULL_RUN_EVENTS,
    FULL_RUN_WORKFLOW,
    GREEN,
    LANE_DISPATCH_ACTOR,
    LANE_DISPATCH_ARTIFACT,
    PENDING,
    RED,
    RERUN,
    SETTLE_COMPARE_CAP,
    SETTLED,
    SIGNAL_SCHEDULE,
)
from babysit_postmerge_models import PostMergeReadError, Run, _stamp
from babysit_util import json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


class _ContextRunsMixin:
    def dispatch_runs_through(
        self, commit: str, merged_at: datetime, deadline: datetime
    ) -> dict[int, Run]:
        """The branch's full-run dispatches, by id, at `commit` or at any
        commit the branch gained between `merged_at` and `deadline` that
        descends from it: every run that could cover the merge in time, read
        independently of the dated listing. A failed read raises. The commit
        listing is a bare array with no total, so a 200 that silently drops a
        commit cannot be told from a complete one; that case falls back to
        the read at `commit` alone, which can still file a failure but never
        reads as a pass. pr-merge's `.base` checkout holds full history, so
        `contains` answers from it without an API call for every commit the
        checkout already has."""
        window = "&".join(
            f"{key}={quote(_stamp(t), safe='')}"
            for key, t in (("since", merged_at), ("until", deadline))
        )
        listed = _pm()._paginated(
            f"repos/{self.owner}/{self.name}/commits"
            f"?sha={quote(self.branch, safe='')}&{window}&per_page=100",
            f"{self.branch} commits after {commit[:12]}",
        )
        shas = [commit] + [
            sha
            for sha in (c.get("sha") for c in listed)
            if isinstance(sha, str)
            and _FULL_SHA.fullmatch(sha)
            and self.contains(commit, sha)
        ]
        return {
            run.id: run
            for sha in dict.fromkeys(shas)
            for run in self.dispatch_runs_at(sha).values()
        }

    def dispatch_runs_at(self, commit: str) -> dict[int, Run]:
        """The branch's full-run dispatches at `commit`, by id, read by head
        SHA with no created filter: a check independent of the dated
        listing. A failed or short read raises."""
        if commit not in self.dispatch_at_cache:
            self.dispatch_at_cache[commit] = {
                r.id: r
                for r in self._full_run_rows_at("workflow_dispatch", "dispatch", commit)
                if self.on_branch(r)
            }
        return self.dispatch_at_cache[commit]

    def _full_run_rows_at(self, event: str, label: str, commit: str) -> list[Run]:
        """The branch's full runs of `event` at `commit`, read by head SHA
        with no created filter. A failed or short read raises."""
        pm = _pm()
        rows = pm._paginated(
            f"repos/{self.owner}/{self.name}/actions/workflows/{FULL_RUN_WORKFLOW}"
            f"/runs?event={event}&branch={quote(self.branch, safe='')}"
            f"&head_sha={commit}&per_page=100",
            f"{FULL_RUN_WORKFLOW} {label} runs at {commit[:12]}",
            "workflow_runs",
        )
        return [
            r
            for r in pm._run_rows(rows, event, self.owner, self.name)
            if r.head_branch == self.branch
        ]

    def _full_runs_at(self, commit: str) -> list[Run]:
        """The branch's full runs at `commit`, of both events. A failed read
        raises."""
        if commit not in self.full_runs_cache:
            self.full_runs_cache[commit] = [
                r
                for event in FULL_RUN_EVENTS.values()
                for r in self._full_run_rows_at(event, event, commit)
            ]
        return self.full_runs_cache[commit]

    def _last_green(self, run: Run) -> Run | None:
        """The branch's newest green full run before `run`, on another commit."""
        pm = _pm()
        if run.id not in self.green_cache:
            created = quote(f"<{_stamp(run.created_at)}", safe="")
            greens: list[Run] = []
            for event in FULL_RUN_EVENTS.values():
                listing = pm._read(
                    [
                        "api",
                        f"repos/{self.owner}/{self.name}/actions/workflows/{FULL_RUN_WORKFLOW}"
                        f"/runs?event={event}&branch={quote(self.branch, safe='')}"
                        f"&status=success&created={created}&per_page=20",
                    ],
                    f"{FULL_RUN_WORKFLOW} {event} green runs",
                )
                greens += [
                    r
                    for r in map(
                        Run.from_api,
                        json_array(json_object(listing).get("workflow_runs")),
                    )
                    if r.conclusion == "success"
                    and r.head_branch == self.branch
                    and r.created_at < run.created_at
                    and r.head_sha != run.head_sha
                ]
            self.green_cache[run.id] = self._newest_on_branch(greens)
        return self.green_cache[run.id]

    def superseded(self, run: Run) -> Run | None:
        """A full run already listed (`held_full_runs`), a schedule run or a
        dispatch the check counts as the identity's (`_own`), whose attempt 1
        passed after `run`, on a commit that has `run`'s head in its history
        and is on the branch, or None. It reads the newest SETTLE_COMPARE_CAP
        such candidates, newest first, and stops at the first that descends
        (newer-green.bash reads only the newest), spending uncached compares
        from the check's SETTLE_COMPARE_BUDGET. A failed read, or a spent
        budget, is None: the run waits for its re-run. It lists nothing, and
        `contains` caches each answer by commit pair, `on_branch`'s included."""
        newer = sorted(
            (
                (signal, r)
                for signal, r in self.held_full_runs.values()
                if r.conclusion == "success"
                and (
                    signal == SIGNAL_SCHEDULE
                    or r.actor in (self.identity, LANE_DISPATCH_ACTOR)
                )
                and r.attempt == 1
                and r.id != run.id
                and r.created_at > run.created_at
                and _FULL_SHA.fullmatch(r.head_sha or "")
            ),
            key=lambda item: item[1].created_at,
            reverse=True,
        )
        try:
            for signal, r in newer[:SETTLE_COMPARE_CAP]:
                if not self._own(signal, r):
                    continue
                if not self._settle_read(run.head_sha, r.head_sha):
                    return None
                if self.contains(run.head_sha, r.head_sha):
                    if not self._settle_read(r.head_sha, self._branch_tip()):
                        return None
                    if self.on_branch(r):
                        return r
        except PostMergeReadError:
            return None
        return None

    def _own(self, signal: str, run: Run) -> bool:
        """Whether `superseded` may count `run` as main's recovery: a schedule
        run, or a dispatch `_judge` treats as the identity's (its own, or one
        the lane sent). A person dispatching until a run passes cannot clear
        a red attempt 1, as their re-run cannot (`_outcome`). An unread lane
        record is read from the budget, one compare's worth."""
        if signal == SIGNAL_SCHEDULE or run.actor == self.identity:
            return True
        if f"{LANE_DISPATCH_ARTIFACT}{run.id}" not in self.lane_cache:
            if self.settle_compares_left <= 0:
                return False
            self.settle_compares_left -= 1
        return self.lane_dispatched(run)

    def _settle_read(self, ancestor: str, sha: str) -> bool:
        """Whether `superseded` may read `contains(ancestor, sha)`: a cached
        answer is free; otherwise SETTLE_COMPARE_BUDGET must have a compare
        left, and the compares the read sends are spent from it, never
        below zero."""
        if (ancestor, sha) in self.contains_cache:
            return True
        if self.settle_compares_left <= 0:
            return False
        before = self.compare_reads
        self.contains(ancestor, sha)
        self.settle_compares_left = max(
            0, self.settle_compares_left - (self.compare_reads - before)
        )
        return True

    def replaced(self, run: Run) -> bool:
        """Whether `run` is one pr-require-checks.yml's main-dispatch
        concurrency group cancelled while it waited, replaced by a newer
        dispatch: attempt 1 cancelled with no job. It never ran, so it is no
        signal at all, neither red nor pending; the run that replaced it holds
        a later tip. A run cancelled once its jobs started stays red."""
        if (
            run.attempt != 1
            or run.status != "completed"
            or run.conclusion != "cancelled"
        ):
            return False
        if run.id not in self.replaced_cache:
            listing = json_object(
                _pm()._read(
                    [
                        "api",
                        f"repos/{self.owner}/{self.name}/actions/runs/{run.id}"
                        "/attempts/1/jobs?per_page=1",
                    ],
                    f"run {run.id} attempt 1 jobs",
                )
            )
            total = listing.get("total_count")
            if not isinstance(total, int):
                raise PostMergeReadError(f"run {run.id}: an unknown jobs listing")
            self.replaced_cache[run.id] = total == 0
        return self.replaced_cache[run.id]

    def lane_rerun_lookback(self) -> timedelta:
        if self.lane_rerun_window is None:
            wait = (
                _pm()
                .policy.read_config_at(f"{self.owner}/{self.name}", self._branch_tip())
                .confirm_wait_minutes
            )
            self.lane_rerun_window = timedelta(minutes=wait) + FULL_RUN_ALLOWANCE
        return self.lane_rerun_window

    def outcome(self, run: Run, *, attributable: bool) -> tuple[str, str]:
        """(state, detail). Attempt 1 decides; for a full run (`attributable`)
        a red attempt 1 waits for the wrapper's attempt 2, and any later attempt
        is ignored."""
        key = (run.id, "full" if attributable else "canary")
        if key not in self.outcome_cache:
            self.outcome_cache[key] = self._outcome(run, attributable)
        return self.outcome_cache[key]

    def _attempt(self, run: Run, n: int) -> Run | None:
        """Attempt `n` of `run`: the listed run itself, a completed attempt
        the last check carried for the same run and head SHA, or a read."""
        if run.attempt == n:
            return run
        pm = _pm()
        key = f"{run.id}:{n}"
        payload = self._carried_attempts().get(key)
        if payload is None or Run.from_api(payload).head_sha != run.head_sha:
            payload = pm._attempt(self.owner, self.name, run.id, n)
            if payload is None:
                return None
        found = Run.from_api(payload)
        if (
            found.status == "completed"
            and f"{found.id}:{found.attempt}" == key
            and found.head_sha == run.head_sha
        ):
            self.attempts_used[key] = pm._attempt_fields(payload)
        return found

    def _carried_attempts(self) -> dict[str, dict[str, Any]]:
        if self.attempts_carried is None:
            self.attempts_carried = {}
            path = self.attempts_path
            if path and Path(path).exists():
                try:
                    self.attempts_carried = _pm().load_attempts(
                        path, f"{self.owner}/{self.name}"
                    )
                except Exception as exc:
                    text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")
                    print(f"attempts not used: {text[:300]}", file=sys.stderr)
        return self.attempts_carried

    def save_attempts(self) -> None:
        """Write the attempts file: the completed attempts this check used,
        and the newest usable attempt answers, carried or new. Untouched when
        the check looked up no attempt and computed no answer. Best effort: a
        failure is logged, and the file is left as it was."""
        path = self.attempts_path
        looked_up = self.attempts_carried is not None
        if not path or not (looked_up or self.attempt_jobs_new):
            return
        answers = {**self._carried_attempt_jobs(), **self.attempt_jobs_new}
        newest = sorted(answers, key=lambda k: answers[k]["at"], reverse=True)
        payload = {
            "version": ATTEMPTS_VERSION,
            "repo": f"{self.owner}/{self.name}",
            "attempts": self.attempts_used if looked_up else self._carried_attempts(),
            "jobs": {k: answers[k] for k in newest[:ATTEMPT_JOBS_MAX]},
        }
        _pm()._write_carried(path, payload, "attempts")

    def _outcome_without_second(self, run: Run, first: Run) -> tuple[str, str]:
        if (newer := self.superseded(run)) is not None:
            if newer.head_sha == run.head_sha:
                return (
                    FLAKE,
                    f"attempt 1 {first.conclusion}; run {newer.id} passed "
                    "on the same commit after it",
                )
            return (
                SETTLED,
                f"attempt 1 {first.conclusion}; run {newer.id} passed on "
                f"{newer.head_sha[:12]} after it",
            )
        return RERUN, f"attempt 1 {first.conclusion}; awaiting the wrapper's re-run"

    def _outcome_with_second(
        self, run: Run, first: Run, second: Run
    ) -> tuple[str, str]:
        if (
            second.status != "completed"
            and second.triggering_actor == LANE_DISPATCH_ACTOR
            and first.triggering_actor == LANE_DISPATCH_ACTOR
            and self.lane_dispatched(run)
        ):
            return PENDING, "re-run-in-progress"
        if second.triggering_actor != self.identity and not (
            second.triggering_actor == LANE_DISPATCH_ACTOR
            and (first.triggering_actor != LANE_DISPATCH_ACTOR or self.lane_rerun(run))
        ):
            return (
                RED,
                f"attempt 1 {first.conclusion}; attempt 2 not triggered by the agent identity",
            )
        if second.status != "completed":
            return PENDING, "re-run-in-progress"
        if second.conclusion == "success":
            self.flaked_on_rerun.add(run.id)
            return FLAKE, "attempt 1 failed, the one re-run passed"
        self.red_on_rerun.add(run.id)
        return RED, f"attempt 1 {first.conclusion}; re-run {second.conclusion}"

    def _outcome(self, run: Run, attributable: bool) -> tuple[str, str]:
        first = self._attempt(run, 1)
        if first is None:
            raise PostMergeReadError(f"run {run.id}: attempt 1 is missing")
        if first.status != "completed":
            return PENDING, "run-in-progress"
        if first.conclusion == "success":
            return GREEN, "attempt 1 success"
        if not attributable:
            return RED, f"attempt 1 {first.conclusion}"
        second = self._attempt(run, 2) if run.attempt >= 2 else None
        if second is None:
            return self._outcome_without_second(run, first)
        return self._outcome_with_second(run, first, second)

    def sighting(self, run: Run) -> str:
        """The failing attempt's URL, in the demotion workflow's form: a run's
        URL names no attempt, and a later failing attempt is a new sighting."""
        return f"{run.url}/attempts/{2 if run.id in self.red_on_rerun else 1}"


__all__ = ["_ContextRunsMixin"]
