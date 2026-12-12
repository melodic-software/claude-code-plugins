"""Baseline runs, failing checks, annotations, attempt-jobs cache, and suite lookup mixin for _Context."""

from __future__ import annotations

import importlib
import json
import re
import sys
from datetime import UTC, datetime
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import quote

from babysit_gh import flatten_paginated_items
from babysit_postmerge_constants import (
    _ATTEMPT_KEY,
    ATTEMPT_JOBS_BYTES,
    FAILED_CONCLUSIONS,
    FULL_RUN_EVENTS,
    FULL_RUN_WORKFLOW,
    HYGIENE_AGGREGATE_STEP,
    SUITE_STEPS,
    UNATTRIBUTABLE_GATES,
)
from babysit_postmerge_models import PostMergeReadError, Run, _stamp
from babysit_util import json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


class _ContextChecksMixin:
    def _baseline(self, signal: str, before: datetime) -> frozenset[str] | None:
        key = (signal, before)
        if key not in self.baseline_cache:
            created = quote(f"<{_stamp(before)}", safe="")
            listing = _pm()._read(
                [
                    "api",
                    f"repos/{self.owner}/{self.name}/actions/workflows/{FULL_RUN_WORKFLOW}"
                    f"/runs?event={FULL_RUN_EVENTS[signal]}&branch={quote(self.branch, safe='')}"
                    f"&status=completed&created={created}&per_page=20",
                ],
                f"{FULL_RUN_WORKFLOW} {signal} baseline",
            )
            runs = [
                r
                for r in map(
                    Run.from_api, json_array(json_object(listing).get("workflow_runs"))
                )
                if r.created_at < before
                and r.head_branch == self.branch
                and r.status == "completed"
                and not self.replaced(r)
            ]
            newest = self._newest_on_branch(runs)
            self.baseline_cache[key] = (
                None
                if newest is None
                else frozenset()
                if newest.conclusion == "success"
                else self.failing_checks(newest, newest.attempt)
                - self.unknown_checks[(newest.id, newest.attempt)]
            )
        return self.baseline_cache[key]

    def _attempt_carry_key(self, run: Run, attempt: int) -> str | None:
        """The attempts file's key for `attempt` of `run`, or None while that
        attempt must be read live: no file is named, or its run has not
        completed."""
        key = f"{run.id}:{attempt}"
        if (
            not self.attempts_path
            or run.status != "completed"
            or not 1 <= attempt <= run.attempt
            or not _ATTEMPT_KEY.fullmatch(key)
        ):
            return None
        return key

    def _carried_attempt_jobs(self) -> dict[str, dict[str, Any]]:
        if self.attempt_jobs_carried is None:
            self.attempt_jobs_carried = {}
            path = self.attempts_path
            if path and Path(path).exists():
                pm = _pm()
                try:
                    self.attempt_jobs_carried = pm.load_attempt_jobs(
                        path, f"{self.owner}/{self.name}", pm.datetime.now(UTC)
                    )
                except Exception as exc:
                    text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")
                    print(f"attempt jobs not used: {text[:300]}", file=sys.stderr)
        return self.attempt_jobs_carried

    def _restore_attempt(self, run: Run, attempt: int) -> bool:
        """Answer `failing_checks` from a carried answer. An answer is kept
        only with no unknown steps, so none is restored."""
        carry_key = self._attempt_carry_key(run, attempt)
        if carry_key is None:
            return False
        value = self._carried_attempt_jobs().get(carry_key)
        if not _pm()._attempt_answer_valid(value, run.head_sha):
            return False
        key = (run.id, attempt)
        self.checks_cache[key] = frozenset(value["checks"])
        self.unknown_checks[key] = frozenset()
        self.passed_jobs[key] = frozenset(value["passed"])
        self.check_jobs[key] = value["jobs"]
        return True

    def _keep_attempt(self, run: Run, attempt: int) -> None:
        carry_key = self._attempt_carry_key(run, attempt)
        if carry_key is None:
            return
        pm = _pm()
        key = (run.id, attempt)
        entry = {
            "at": pm.datetime.now(UTC).isoformat(),
            "version": pm.ATTEMPT_JOBS_VERSION,
            "head_sha": run.head_sha,
            "checks": sorted(self.checks_cache[key]),
            "passed": sorted(self.passed_jobs[key]),
            "jobs": {
                name: {"id": job.get("id"), "steps": pm._failed_steps(job)}
                for name, job in self.check_jobs[key].items()
            },
        }
        if len(json.dumps(entry)) <= ATTEMPT_JOBS_BYTES:
            self.attempt_jobs_new[carry_key] = entry

    def failing_checks(self, run: Run, attempt: int) -> frozenset[str]:
        """The checks one attempt of a full run failed (see FAILED_CONCLUSIONS).
        A change to what this returns requires bumping ATTEMPT_JOBS_VERSION."""
        key = (run.id, attempt)
        if key not in self.checks_cache and not self._restore_attempt(run, attempt):
            pm = _pm()
            policy = pm.policy
            listed = pm._paginated(
                f"repos/{self.owner}/{self.name}/actions/runs/{run.id}"
                f"/attempts/{attempt}/jobs?per_page=100",
                f"run {run.id} attempt {attempt} jobs",
                "jobs",
            )
            jobs = [j for j in listed if j.get("conclusion") in FAILED_CONCLUSIONS]
            if any(j.get("name") == policy.GATE_CHECK for j in jobs):
                jobs = [j for j in jobs if j.get("name") != policy.GATE_ALIAS]
            self.passed_jobs[key] = frozenset(
                str(j.get("name") or "")
                for j in listed
                if j.get("conclusion") == "success"
            )
            checks: set[str] = (
                set() if jobs else {f"{FULL_RUN_WORKFLOW}: no failed jobs"}
            )
            by_name: dict[str, dict[str, Any]] = {}
            unknown: set[str] = set()
            gates_read = True
            for job in jobs:
                name = str(job.get("name") or "")
                if name in policy.GATE_NAMES and len(jobs) > 1:
                    continue
                by_name[name] = job
                read_gates = self._failed_gates(job.get("id"))
                gates_read = gates_read and read_gates is not None
                gates = read_gates or frozenset()
                steps = {
                    str(s.get("name") or "")
                    for s in map(json_object, json_array(job.get("steps")))
                    if s.get("conclusion") in FAILED_CONCLUSIONS
                }
                if not gates or steps - {HYGIENE_AGGREGATE_STEP}:
                    checks.add(name)
                elif not steps:
                    unknown.add(name)
                checks |= {f"{name}: {g}" for g in gates - UNATTRIBUTABLE_GATES}
            self.check_jobs[key] = by_name
            self.unknown_checks[key] = frozenset(unknown - checks)
            self.checks_cache[key] = frozenset(checks | unknown)
            if (
                gates_read
                and self.checks_cache[key]
                and pm._attempt_settled(listed, jobs)
            ):
                self._keep_attempt(run, attempt)
        return self.checks_cache[key]

    def _failed_gates(self, job_id: Any) -> frozenset[str] | None:
        """The titles of a job's failure annotations. A job id is its check
        run id; an annotation read the token may not make (403, 404) is None,
        so the whole job stays one check, nothing is excused, and the answer
        is not kept for a token that may read them."""
        pm = _pm()
        args = [
            "api",
            f"repos/{self.owner}/{self.name}/check-runs/{job_id}/annotations?per_page=100",
            "--paginate",
            "--slurp",
        ]
        try:
            proc = pm.gh_capture(args)
        except (RuntimeError, ValueError, OSError) as exc:
            raise PostMergeReadError(f"job {job_id} annotations: {exc}") from exc
        if proc.returncode != 0:
            if pm.gh_http_status(proc.stderr or "") in (403, 404):
                return None
            raise PostMergeReadError(
                f"job {job_id} annotations: {(proc.stderr or '').strip()}"
            )
        try:
            items = flatten_paginated_items(
                json.loads(proc.stdout or "[]"), f"job {job_id} annotations"
            )
        except (RuntimeError, ValueError) as exc:
            raise PostMergeReadError(f"job {job_id} annotations: {exc}") from exc
        return frozenset(
            str(a.get("title")).strip()
            for a in map(json_object, items)
            if a.get("annotation_level") == "failure"
            and str(a.get("title") or "").strip()
        )

    def failing_suites(
        self, run: Run, attempt: int, check: str
    ) -> frozenset[str] | None:
        """The suites failing check `check` names, or None: the check is not
        a test leg whose one failed step is its suite step, or its log cannot
        be read or name them (`suite_failures`). A job listing no failed step
        (the jobs API can list steps empty or cut short) is None too: a log
        cannot show that the suite step was the only one that failed."""
        self.failing_checks(run, attempt)
        job = self.check_jobs.get((run.id, attempt), {}).get(check)
        if job is None:
            return None
        failed = {
            str(s.get("name") or "")
            for s in map(json_object, json_array(job.get("steps")))
            if s.get("conclusion") in FAILED_CONCLUSIONS
        }
        kind = SUITE_STEPS.get(next(iter(failed))) if len(failed) == 1 else None
        job_id = job.get("id")
        if kind is None or not isinstance(job_id, int):
            return None
        if job_id not in self.suite_cache:
            pm = _pm()
            try:
                proc = pm.gh_capture(
                    [
                        "api",
                        "--allow-escape-sequences",
                        f"repos/{self.owner}/{self.name}/actions/jobs/{job_id}/logs",
                    ]
                )
            except (RuntimeError, ValueError, OSError):
                proc = None
            self.suite_cache[job_id] = (
                pm.suite_failures(proc.stdout or "", kind)
                if proc is not None and proc.returncode == 0
                else None
            )
        return self.suite_cache[job_id]

    def affected(self, run: Run) -> frozenset[str] | None:
        """The affected set of the merges between the branch's newest green
        full run before `run` and `run` itself (`affected_suites`), or None
        when there is no such run or the set cannot be computed."""
        if run.id not in self.affected_cache:
            green = self._last_green(run)
            self.affected_cache[run.id] = (
                None
                if green is None
                else _pm().affected_suites(green.head_sha, run.head_sha)
            )
        return self.affected_cache[run.id]


__all__ = ["_ContextChecksMixin"]
