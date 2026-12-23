"""Infra-caused queue ejection exclusion, main-red matching, and queue ejection holds."""

from __future__ import annotations

import functools
import importlib
import sys
from collections.abc import Callable
from dataclasses import KW_ONLY, dataclass
from datetime import datetime, timedelta
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_merge_constants import (
    DEFAULT_RESET,
    MAIN_RED,
    MAIN_RED_WINDOW,
    MAIN_RUNS_SECTION,
    PASSING_JOB_CONCLUSIONS,
    QUEUE_EJECTION_MARKER,
    REMOVAL_RUN_WINDOW,
)
from babysit_util import is_json_array, json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _job_causes(
    job: dict[str, Any], causes: tuple[str, ...]
) -> dict[str, list[str]] | None:
    bm = _bm()
    lines = job.get("lines")
    if not is_json_array(lines):
        return None
    named: dict[str, list[str]] = {}
    for line in map(json_object, lines):
        hit = set(json_array(line.get("causes"))) & set(causes)
        for cause in hit:
            named.setdefault(cause, []).extend(
                str(s) for s in json_array(line.get("stamps"))
            )
        if not (hit or line.get("generic") or line.get("consequence")):
            return None
    if not named and not (
        job.get("name") == bm.merge_policy.GATE_CHECK
        and all(json_object(line).get("generic") for line in lines)
    ):
        return None
    return named


def _failed_main_jobs(
    repo: str, branch: str, run: dict[str, Any], removed: datetime
) -> list[dict[str, Any]]:
    bm = _bm()
    workflow = run.get("workflow_id")
    if not workflow:
        return []
    key = f"{repo}/{workflow}/{branch}"
    runs = bm.run_cache.get(MAIN_RUNS_SECTION, key, bm.run_cache.MAX_AGE)
    if not is_json_array(runs):
        runs = json_array(
            json_object(
                bm._verdict_read(
                    f"repos/{repo}/actions/workflows/{workflow}/runs?branch={branch}"
                    "&status=completed&per_page=100"
                )
            ).get("workflow_runs")
        )
        runs = [
            {
                f: json_object(r).get(f)
                for f in ("id", "run_attempt", "status", "conclusion", "created_at")
            }
            for r in runs
        ]
        bm.run_cache.put(MAIN_RUNS_SECTION, key, runs)
    at_the_time = [
        (created, r)
        for r in map(json_object, runs)
        if (created := bm.parse_github_timestamp(str(r.get("created_at") or "")))
        and removed - MAIN_RED_WINDOW <= created <= removed
    ]
    if not at_the_time:
        return []
    main = max(at_the_time, key=lambda pair: pair[0])[1]
    if main.get("conclusion") != "failure":
        return []
    return [
        j
        for j in map(json_object, bm._attempt_jobs(repo, main) or [])
        if j.get("conclusion") not in PASSING_JOB_CONCLUSIONS
    ]


def _red_on_main(
    repo: str,
    job: dict[str, Any],
    failed_main_jobs: Callable[[], list[dict[str, Any]]],
) -> bool:
    own = job.get("lines")
    if not is_json_array(own):
        return False
    wanted = {
        str(line.get("text"))
        for line in map(json_object, own)
        if not (line.get("generic") or line.get("consequence"))
    }
    if not wanted:
        return False
    bm = _bm()
    return any(
        wanted <= set(bm._annotation_lines(repo, j.get("id")))
        for j in failed_main_jobs()
        if j.get("name") == job.get("name")
    )


def _matching_entry_sha(runs: list[dict[str, Any]], removed: datetime) -> Any | None:
    bm = _bm()
    near: set[Any] = set()
    for run in runs:
        created = bm.parse_github_timestamp(str(run.get("created_at") or ""))
        ended = bm.parse_github_timestamp(str(run.get("updated_at") or ""))
        if (
            created
            and ended
            and created <= removed
            and abs(ended - removed) <= REMOVAL_RUN_WINDOW
        ):
            near.add(run.get("head_sha"))
    if len(near) != 1:
        return None
    sha = next(iter(near))
    return sha or None


def _collect_run_infra_causes(
    repo: str,
    branch: str,
    run: dict[str, Any],
    causes: tuple[str, ...],
    removed: datetime,
) -> dict[str, list[str]] | None:
    bm = _bm()
    jobs = bm._entry_jobs(repo, run)
    if jobs is None:
        return None
    failed_main_jobs = functools.cache(
        lambda: _failed_main_jobs(repo, branch, run, removed)
    )
    found: dict[str, list[str]] = {}
    for job in map(json_object, jobs):
        name = str(job.get("name"))
        named = _job_causes(job, causes)
        if named is None and not (
            MAIN_RED in causes
            and name != bm.merge_policy.GATE_CHECK
            and _red_on_main(repo, job, failed_main_jobs)
        ):
            return None
        for cause, stamps in ({MAIN_RED: []} if named is None else named).items():
            found.setdefault(cause, []).extend(stamps)
    return found


def _infra_removal(
    repo: str,
    branch: str,
    runs: list[dict[str, Any]],
    at: str,
    causes: tuple[str, ...],
) -> list[str] | None:
    """The infra `causes` the merge queue's removal at `at` is excused for,
    sorted, or None when it counts. The removal is charged to the one queue
    entry (merge-group commit) whose failed run among `runs` ended within
    `REMOVAL_RUN_WINDOW` of it. Each failed job of that entry's failed runs
    must have failed on `causes` alone (`_job_causes`), or, with `MAIN_RED`
    among them, be a job other than the gate that main failed at the time
    too (`_red_on_main`): on main the gate fails whenever any job does.
    Every cause excuses it only once its reset passed: the latest its lines
    name, or `DEFAULT_RESET` after the removal when they name none. Any
    doubt counts it."""
    bm = _bm()
    removed = bm.parse_github_timestamp(at)
    if removed is None:
        return None
    entry_sha = _matching_entry_sha(runs, removed)
    if entry_sha is None:
        return None
    found: dict[str, list[str]] = {}
    for run in (r for r in runs if r.get("head_sha") == entry_sha):
        per_run = _collect_run_infra_causes(repo, branch, run, causes, removed)
        if per_run is None:
            return None
        for cause, stamps in per_run.items():
            found.setdefault(cause, []).extend(stamps)
    if not found:
        return None
    resets = [
        max(
            filter(None, map(bm.parse_github_timestamp, stamps)),
            default=removed + DEFAULT_RESET,
        )
        for stamps in found.values()
    ]
    if bm._now() < max(resets):
        return None
    return sorted(found)


@dataclass(frozen=True)
class _InfraRemovalsRequest:
    repo: str
    branch: str
    number: int
    removals: list[str]
    limit: int
    causes: tuple[str, ...] = merge_policy.QUEUE_EJECTION_INFRA_CAUSES


def infra_removals(*args: Any, **kwargs: Any) -> list[dict[str, Any]]:
    """The head's failed-check `removals` (`_failed_removals`) an infra cause
    among `causes` excuses (`_infra_removal`), newest first, each as
    `{"at", "causes"}`, stopping once `limit` others make the gate's refusal
    certain. Any read that fails counts the removal."""
    req = _InfraRemovalsRequest(*args, **kwargs)
    bm = _bm()
    if not req.causes:
        return []
    oldest = [t for t in map(bm.parse_github_timestamp, req.removals) if t]
    try:
        runs = bm._merge_group_failures(
            req.repo,
            req.branch,
            req.number,
            min(oldest) - timedelta(hours=1) if oldest else None,
        )
    except Exception:
        return []
    if not runs:
        return []
    excused: list[dict[str, Any]] = []
    counted = 0
    for at in reversed(req.removals):
        if counted >= req.limit:
            break
        try:
            hit = _infra_removal(req.repo, req.branch, runs, at, req.causes)
        except Exception:
            hit = None
        if hit is None:
            counted += 1
        else:
            excused.append({"at": at, "causes": hit})
    return excused


def queue_ejection_refusal(ejections: int | None, limit: int, head: str) -> str | None:
    """Why the gate does not enqueue `head` again, from its failed-check
    removals since it last changed (`_failed_ejections`, None when unread)
    and `merge.max-queue-ejections` `limit`, or None while under it.
    The merge lane refuses to arm on the same answer
    (babysit_verify_evidence.py `evidence --lane-queue`)."""
    if ejections is None:
        return "the merge queue's removals of this head are unreadable"
    if ejections >= limit:
        return (
            f"queue-ejected:{ejections} failed-check removals from the merge queue "
            f"at head {head}; a push resets the count"
        )
    return None


@dataclass(frozen=True)
class _QueueEjectionHoldRequest:
    repo: str
    branch: str
    number: int
    head: str
    ejections: int | None
    limit: int
    removals: list[str] | None = None
    _: KW_ONLY
    causes: tuple[str, ...] = merge_policy.QUEUE_EJECTION_INFRA_CAUSES
    excluded: list[dict[str, Any]] | None = None


def queue_ejection_hold(
    *args: Any, **kwargs: Any
) -> tuple[str | None, str | None, str | None]:
    """The gate's refusal of `head` (`queue_ejection_refusal`), its marked
    comment body at the cap (`queue_ejection_body`, naming the failing
    merge_group runs), and the error when the runs read raised, which leaves
    no body. At the cap, a removal among `removals` (`_failed_removals`) an
    infra cause among `causes` excuses is not counted (`infra_removals`);
    each is appended to `excluded` and logged, so they can be counted.
    The unattended enqueue and `evidence --lane-queue` both use it."""
    req = _QueueEjectionHoldRequest(*args, **kwargs)
    bm = _bm()
    ejections = req.ejections
    if ejections is not None and ejections >= req.limit and req.removals:
        excused = bm.infra_removals(
            req.repo, req.branch, req.number, req.removals, req.limit, req.causes
        )
        ejections -= len(excused)
        for item in excused:
            print(
                f"::notice title=queue-ejection::#{req.number} removal at {item['at']} "
                f"not counted toward merge.max-queue-ejections: infra "
                f"({', '.join(item['causes'])})",
                file=sys.stderr,
            )
        if req.excluded is not None:
            req.excluded.extend(excused)
    refusal = queue_ejection_refusal(ejections, req.limit, req.head)
    if refusal is None or ejections is None:
        return refusal, None, None
    try:
        runs = bm._failed_merge_group_runs(req.repo, req.branch, req.number)
    except (RuntimeError, ValueError, OSError) as exc:
        return refusal, None, f"error: {exc}"
    return refusal, queue_ejection_body(req.head, ejections, runs), None


def queue_ejection_body(head: str, count: int, runs: list[str] | None) -> str:
    """The comment for a head the gate stopped enqueuing: a function of the
    head, the count and the runs read, so a rerun renders the same body."""
    lines = [
        QUEUE_EJECTION_MARKER,
        f"Unattended merge: the merge queue removed head `{head}` {count} times "
        "for failed checks, so the pr-merge lane will not enqueue it again. "
        "A push resets the count.",
        "",
    ]
    if runs is None:
        lines.append("The failing merge_group runs could not be read.")
    elif not runs:
        lines.append("No failing merge_group run was found among the newest 100.")
    else:
        lines += ["Failing merge_group runs:", *(f"- {url}" for url in runs)]
    return "\n".join(lines)


__all__ = [
    "_infra_removal",
    "_job_causes",
    "_red_on_main",
    "infra_removals",
    "queue_ejection_body",
    "queue_ejection_hold",
    "queue_ejection_refusal",
]
