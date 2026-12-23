"""Merge-group failure listing, job annotation reading, and diagnostic line parsing."""

from __future__ import annotations

import importlib
import json
import sys
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_merge_constants import (
    CONSEQUENCE_RE,
    GENERIC_FAILURE_RE,
    HOLD_RESET_RE,
    HYGIENE_HEADLINE_RE,
    INFRA_CAUSE_LINES,
    INFRA_ENTRY_SECTION,
    ISO_STAMP_RE,
    LINE_WRAPPER_RE,
    MERGE_GROUP_FAILURE_PAGES,
    MERGE_GROUP_FAILURES_SECTION,
    MERGE_GROUP_RUN_FIELDS,
    PASSING_JOB_CONCLUSIONS,
    PRODUCER_LINE_RE,
)
from babysit_util import is_json_array, is_json_object, json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _verdict_read(path: str) -> Any:
    bm = _bm()
    proc = bm.gh_capture(["api", path], env_overrides=bm._verdict_read_env())
    if proc.returncode != 0:
        raise RuntimeError(f"gh api {path}: {proc.stderr.strip()}")
    return json.loads(proc.stdout)


def _merge_group_failures(
    repo: str, branch: str, number: int, since: datetime | None = None
) -> list[dict[str, Any]] | None:
    """The pull request's failed merge_group runs among the repository's
    newest 100, newest first, or None when they cannot be read. With `since`,
    further pages (up to `MERGE_GROUP_FAILURE_PAGES`) are read until one
    holds a run created before it. The listing is shared through the run
    cache for `run_cache.MAX_AGE`."""
    bm = _bm()
    listing = json_object(
        bm.run_cache.get(MERGE_GROUP_FAILURES_SECTION, repo, bm.run_cache.MAX_AGE)
    )
    runs, pages, done = listing.get("runs"), listing.get("pages"), listing.get("done")
    if not is_json_array(runs) or type(pages) is not int:
        runs, pages, done = [], 0, False

    def reached() -> bool:
        oldest = (
            bm.parse_github_timestamp(
                str(json_object(runs[-1]).get("created_at") or "")
            )
            if runs
            else None
        )
        return oldest is not None and since is not None and oldest < since

    read = False
    while (
        not done
        and pages < MERGE_GROUP_FAILURE_PAGES
        and (pages == 0 or (since is not None and not reached()))
    ):
        try:
            page = json_object(
                bm._verdict_read(
                    "repos/"
                    f"{repo}/actions/runs?event=merge_group&status=failure&per_page=100"
                    + (f"&page={pages + 1}" if pages else "")
                )
            ).get("workflow_runs")
        except (RuntimeError, ValueError):
            return None
        if not is_json_array(page):
            return None
        runs = runs + [
            {field: json_object(run).get(field) for field in MERGE_GROUP_RUN_FIELDS}
            for run in page
        ]
        pages, done, read = pages + 1, len(page) < 100, True
    if read:
        bm.run_cache.put(
            MERGE_GROUP_FAILURES_SECTION,
            repo,
            {"runs": runs, "pages": pages, "done": done},
        )
    prefix = f"gh-readonly-queue/{branch}/pr-{number}-"
    return [
        run
        for run in map(json_object, runs)
        if str(run.get("head_branch") or "").startswith(prefix)
    ]


def _failed_merge_group_runs(repo: str, branch: str, number: int) -> list[str] | None:
    runs = _merge_group_failures(repo, branch, number)
    if runs is None:
        return None
    return [str(run["html_url"]) for run in runs if run.get("html_url")]


def _diagnostic_lines(message: str) -> list[str]:
    """A failure annotation's lines, each judged alone: one annotation can
    quote a check's output, a real failure beside an infra line. Wrappers
    (`HYGIENE_HEADLINE_RE`, `LINE_WRAPPER_RE`) are dropped."""
    body = message[m.end() :] if (m := HYGIENE_HEADLINE_RE.match(message)) else message
    lines = [
        LINE_WRAPPER_RE.sub("", line.strip(), count=1) for line in body.splitlines()
    ]
    return [line for line in lines if line] or [message]


def _annotation_lines(repo: str, check_run: Any) -> list[str]:
    bm = _bm()
    annotations = bm.fetch_paginated_api(
        f"repos/{repo}/check-runs/{check_run}/annotations?per_page=100",
        f"check run {check_run} annotations",
        env_overrides=bm._verdict_read_env(),
    )
    return [
        line
        for a in map(json_object, annotations)
        if a.get("annotation_level") == "failure"
        for line in _diagnostic_lines(str(a.get("message") or ""))
    ]


def _failure_line(message: str, gate: bool = True) -> dict[str, Any]:
    """One diagnostic line: the infra causes it names, whether it is a
    generic or consequence line, and the reset times a hold line names.
    Outside the gate, whose lines are the gate's own, a cause line must
    start as a producer writes it (`PRODUCER_LINE_RE`) or with the cause, so
    a test's output quoting a cause names none."""
    shaped = gate or bool(PRODUCER_LINE_RE.match(message))
    return {
        "text": message,
        "causes": [
            c
            for c, rx in INFRA_CAUSE_LINES.items()
            if (m := rx.search(message)) and (shaped or m.start() == 0)
        ],
        "generic": bool(GENERIC_FAILURE_RE.fullmatch(message)),
        "consequence": bool(CONSEQUENCE_RE.fullmatch(message)),
        "stamps": ISO_STAMP_RE.findall(message)
        if HOLD_RESET_RE.search(message)
        else [],
    }


def _attempt_jobs(repo: str, run: dict[str, Any]) -> list[dict[str, Any]] | None:
    jobs = json_object(
        _bm()._verdict_read(
            f"repos/{repo}/actions/runs/{run.get('id')}/attempts/"
            f"{run.get('run_attempt') or 1}/jobs?per_page=100"
        )
    )
    listed = json_array(jobs.get("jobs"))
    return listed if jobs.get("total_count") == len(listed) else None


def _entry_jobs(repo: str, run: dict[str, Any]) -> list[dict[str, Any]] | None:
    """Each failed job of a failed merge_group run attempt, with its failure
    lines (`_failure_line`, read from every annotation page; None only in an
    older run-cache entry), or None
    when the jobs cannot be listed whole. The gate's alias mirrors the gate,
    so its lines are not read. A completed attempt cannot change, so its
    answer is kept for the run."""
    bm = _bm()
    key = f"{repo}/{run.get('id')}/{run.get('run_attempt') or 1}"
    cached = bm.run_cache.get(INFRA_ENTRY_SECTION, key, None)
    if is_json_object(cached):
        return cached.get("jobs")
    listed = _attempt_jobs(repo, run)
    found: list[dict[str, Any]] | None = None
    if listed is not None:
        found = []
        for job in map(json_object, listed):
            name = job.get("name")
            if (
                job.get("conclusion") in PASSING_JOB_CONCLUSIONS
                or name == bm.merge_policy.GATE_ALIAS
            ):
                continue
            lines = _annotation_lines(repo, job.get("id"))
            gate = name == bm.merge_policy.GATE_CHECK
            found.append(
                {
                    "name": name,
                    "lines": [_failure_line(line, gate) for line in lines],
                }
            )
    if run.get("status") == "completed":
        bm.run_cache.put(INFRA_ENTRY_SECTION, key, {"jobs": found})
    return found


__all__ = [
    "_annotation_lines",
    "_attempt_jobs",
    "_diagnostic_lines",
    "_entry_jobs",
    "_failed_merge_group_runs",
    "_failure_line",
    "_merge_group_failures",
    "_verdict_read",
]
