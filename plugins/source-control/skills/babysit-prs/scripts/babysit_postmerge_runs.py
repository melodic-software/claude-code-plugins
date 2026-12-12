"""Workflow run listings, attempt reads, and carried JSON state persistence."""

from __future__ import annotations

import contextlib
import importlib
import json
import os
import re
import sys
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import quote

from babysit_gh import RUN_SEARCH_CAP, run_search_capped, split_created_window
from babysit_postmerge_constants import (
    _ATTEMPT_KEY,
    _FULL_SHA,
    _LANE_RECORD_NAME,
    _SECOND,
    ATTEMPT_JOBS_BYTES,
    ATTEMPT_JOBS_MAX_AGE,
    ATTEMPTS_VERSION,
    FAILED_CONCLUSIONS,
    LANE_RECORDS_VERSION,
    RUN_PAGE_SIZE,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    Run,
    _is_job_id,
    _RunSearchCappedError,
    _stamp,
    _time,
)
from babysit_util import is_json_object, json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _run_rows(
    items: Iterable[dict[str, Any]], event: str, owner: str, name: str
) -> list[Run]:
    """The rows of a run listing that are runs of `event` from this
    repository itself; a row the filter let through otherwise is dropped."""
    return [
        Run.from_api(item)
        for item in items
        if item.get("event") == event
        and json_object(item.get("head_repository")).get("full_name")
        == f"{owner}/{name}"
    ]


def _run_window(endpoint: str, label: str) -> list[dict[str, Any]]:
    """Every run one `created` window lists, read page by page under
    `_listed`'s checks. A first page at RUN_SEARCH_CAP raises before the
    rest is read, so a window that must split costs one call."""
    pm = _pm()
    first = pm._read(["api", f"{endpoint}&page=1"], label)
    total = json_object(first).get("total_count")
    if type(total) is not int:
        raise PostMergeReadError(f"{label}: no total_count")
    if (capped := run_search_capped(first, [])) is not None:
        raise _RunSearchCappedError(
            f"{label}: total_count {capped}, at the {RUN_SEARCH_CAP}-run search cap"
        )
    pages, last = [first], first
    while (
        len(pages) < RUN_SEARCH_CAP // RUN_PAGE_SIZE
        and len(json_array(json_object(last).get("workflow_runs"))) == RUN_PAGE_SIZE
    ):
        last = pm._read(["api", f"{endpoint}&page={len(pages) + 1}"], label)
        pages.append(last)
    items = list(
        {i.get("id"): i for i in pm._listed(pages, label, "workflow_runs")}.values()
    )
    if len(items) != total:
        raise PostMergeReadError(
            f"{label}: total_count {total}, but {len(items)} returned"
        )
    return items


@dataclass(frozen=True)
class _RunsRequest:
    owner: str
    name: str
    workflow: str
    event: str
    branch: str
    since: datetime
    now: datetime


def _runs(*args: Any, **kwargs: Any) -> list[Run]:
    """The runs of `workflow` for `event` on `branch` created since `since`,
    newest window first. The range is read as `created` windows: the newest
    open (`>=start`), so a run created during the read still counts; the
    rest whole seconds `start..end-1s`, disjoint. A window whose search
    reaches RUN_SEARCH_CAP is halved (`split_created_window`), the open one
    at the midpoint of `since` and `now`."""
    req = _RunsRequest(*args, **kwargs)
    pm = _pm()
    endpoint = (
        f"repos/{req.owner}/{req.name}/actions/workflows/{req.workflow}/runs"
        f"?event={req.event}&branch={quote(req.branch, safe='')}&per_page={RUN_PAGE_SIZE}"
    )
    label = f"{req.workflow} {req.event} runs"
    items: list[dict[str, Any]] = []
    windows: list[tuple[datetime, datetime | None]] = [
        (req.since.astimezone(UTC).replace(microsecond=0), None)
    ]
    reads = 0
    while windows:
        start, end = windows.pop()
        reads += 1
        created = (
            f">={_stamp(start)}"
            if end is None
            else f"{_stamp(start)}..{_stamp(end - _SECOND)}"
        )
        try:
            items += pm._run_window(
                f"{endpoint}&created={quote(created, safe='')}",
                f"{label} created {created}",
            )
        except _RunSearchCappedError as exc:
            top = end or req.now.astimezone(UTC).replace(microsecond=0) + _SECOND
            middle = split_created_window(start, top, _SECOND)
            if middle is None:
                raise
            if reads + len(windows) + 2 > pm.RUN_WINDOW_READS:
                raise _RunSearchCappedError(
                    f"{exc}, past {pm.RUN_WINDOW_READS} window reads"
                ) from exc
            windows += [(start, middle), (middle, end)]
    runs = pm._run_rows(items, req.event, req.owner, req.name)
    return [
        r for r in runs if r.created_at >= req.since and r.head_branch == req.branch
    ]


def _attempt(owner: str, name: str, run_id: int, attempt: int) -> Any:
    """The attempt's payload as the API returns it, or None on a 404."""
    pm = _pm()
    args = ["api", f"repos/{owner}/{name}/actions/runs/{run_id}/attempts/{attempt}"]
    try:
        proc = pm.gh_capture(args)
    except (RuntimeError, ValueError, OSError) as exc:
        raise PostMergeReadError(f"run {run_id} attempt {attempt}: {exc}") from exc
    if proc.returncode != 0:
        if pm.gh_http_status(proc.stderr or "") == 404:
            return None
        raise PostMergeReadError(
            f"run {run_id} attempt {attempt}: {(proc.stderr or '').strip()}"
        )
    try:
        return json.loads(proc.stdout)
    except ValueError as exc:
        raise PostMergeReadError(f"run {run_id} attempt {attempt}: {exc}") from exc


def _attempt_fields(payload: Any) -> dict[str, Any]:
    item = json_object(payload)
    return {
        **{
            key: item.get(key)
            for key in (
                "id",
                "run_attempt",
                "status",
                "conclusion",
                "head_sha",
                "head_branch",
                "created_at",
                "html_url",
            )
        },
        "actor": {"login": json_object(item.get("actor")).get("login")},
        "triggering_actor": {
            "login": json_object(item.get("triggering_actor")).get("login")
        },
    }


def load_attempts(path: str, repo: str) -> dict[str, dict[str, Any]]:
    data = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
    attempts = data.get("attempts")
    if (
        data.get("version") != ATTEMPTS_VERSION
        or data.get("repo") != repo
        or not is_json_object(attempts)
    ):
        raise ValueError("an unexpected shape")
    for key, entry in attempts.items():
        try:
            run = Run.from_api(entry)
        except PostMergeReadError as exc:
            raise ValueError(f"{key!r}: {exc}") from exc
        if not (
            _ATTEMPT_KEY.fullmatch(key)
            and key == f"{run.id}:{run.attempt}"
            and run.status == "completed"
            and _FULL_SHA.fullmatch(run.head_sha)
            and entry == _attempt_fields(entry)
        ):
            raise ValueError(f"{key!r}: an entry of another shape")
    return attempts


def _failed_steps(job: Mapping[str, Any]) -> list[dict[str, str]]:
    return [
        {"name": str(s.get("name") or ""), "conclusion": str(s.get("conclusion"))}
        for s in map(json_object, json_array(job.get("steps")))
        if s.get("conclusion") in FAILED_CONCLUSIONS
    ]


def _attempt_settled(
    listed: list[dict[str, Any]], failed: list[dict[str, Any]]
) -> bool:
    """Whether a listing can answer for its attempt from now on: every job
    finished, and every failed job shows its id and a failed step. The jobs
    API can list a completed job's steps empty or cut short, and a later read
    may show them."""
    return (
        bool(listed)
        and all(j.get("status") == "completed" for j in listed)
        and all(_is_job_id(j.get("id")) and _failed_steps(j) for j in failed)
    )


def _attempt_answer_valid(value: Any, head_sha: str) -> bool:
    if not is_json_object(value) or value.get("head_sha") != head_sha:
        return False
    checks, passed, jobs = (value.get(k) for k in ("checks", "passed", "jobs"))
    return (
        isinstance(checks, list)
        and bool(checks)
        and all(isinstance(c, str) for c in checks)
        and isinstance(passed, list)
        and all(isinstance(p, str) for p in passed)
        and is_json_object(jobs)
        and all(
            is_json_object(job)
            and _is_job_id(job.get("id"))
            and isinstance(job.get("steps"), list)
            and bool(job["steps"])
            and all(
                is_json_object(step)
                and isinstance(step.get("name"), str)
                and step.get("conclusion") in FAILED_CONCLUSIONS
                for step in job["steps"]
            )
            for job in jobs.values()
        )
    )


def _attempt_jobs_entry_usable(key: str, entry: Any, now: datetime) -> bool:
    pm = _pm()
    if not _ATTEMPT_KEY.fullmatch(key) or not is_json_object(entry):
        return False
    head_sha = entry.get("head_sha")
    if not isinstance(head_sha, str) or not _FULL_SHA.fullmatch(head_sha):
        return False
    version = entry.get("version")
    if type(version) is not int or version != pm.ATTEMPT_JOBS_VERSION:
        return False
    try:
        at = datetime.fromisoformat(entry["at"])
        age = now - at
    except (KeyError, TypeError, ValueError):
        return False
    return (
        timedelta(0) <= age <= ATTEMPT_JOBS_MAX_AGE
        and len(json.dumps(entry)) <= ATTEMPT_JOBS_BYTES
        and _attempt_answer_valid(entry, head_sha)
    )


def load_attempt_jobs(path: str, repo: str, now: datetime) -> dict[str, dict[str, Any]]:
    data = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
    entries = data.get("jobs")
    if (
        data.get("version") != ATTEMPTS_VERSION
        or data.get("repo") != repo
        or not is_json_object(entries)
    ):
        return {}
    return {
        key: entry
        for key, entry in entries.items()
        if _attempt_jobs_entry_usable(key, entry, now)
    }


def _sender_fields(record: dict[str, Any]) -> dict[str, Any]:
    return {
        **{
            k: record.get(k)
            for k in ("id", "path", "event", "status", "head_branch", "head_sha")
        },
        **{
            k: {"full_name": json_object(record.get(k)).get("full_name")}
            for k in ("repository", "head_repository")
        },
    }


def load_lane_records(
    path: str, repo: str
) -> tuple[dict[str, dict[str, Any]], datetime | None]:
    data = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
    records = data.get("records")
    if (
        data.get("version") != LANE_RECORDS_VERSION
        or data.get("repo") != repo
        or not is_json_object(records)
    ):
        raise ValueError("an unexpected shape")
    try:
        floor = None if data.get("floor") is None else _time(data["floor"])
    except PostMergeReadError as exc:
        raise ValueError(f"floor: {exc}") from exc
    for name, entry in records.items():
        entry = json_object(entry)
        sender = json_object(entry.get("sender"))
        artifact = entry.get("artifact")
        try:
            _time(entry.get("created_at"))
            _time(entry.get("expires_at"))
        except PostMergeReadError as exc:
            raise ValueError(f"{name!r}: {exc}") from exc
        if not (
            _LANE_RECORD_NAME.fullmatch(name)
            and type(artifact) is int
            and artifact > 0
            and isinstance(sender.get("id"), int)
            and sender.get("status") == "completed"
            and sender == _sender_fields(sender)
        ):
            raise ValueError(f"{name!r}: an entry of another shape")
    return records, floor


def _read_lane_file(
    path: str, repo: str
) -> tuple[dict[str, dict[str, Any]], datetime | None]:
    if not Path(path).exists():
        return {}, None
    try:
        return load_lane_records(path, repo)
    except Exception as exc:
        text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")[:300]
        print(f"lane records not used: {text}", file=sys.stderr)
        return {}, None


def _write_carried(path: str, payload: dict[str, Any], label: str) -> None:
    target = Path(path)
    tmp = target.with_name(f"{target.name}.{os.getpid()}.tmp")
    try:
        tmp.write_text(json.dumps(payload), encoding="utf-8")
        os.replace(tmp, target)
    except OSError as exc:
        print(f"{label} not written to {path}: {exc}", file=sys.stderr)
        with contextlib.suppress(OSError):
            tmp.unlink(missing_ok=True)


def _replace_json(path: str, payload: Mapping[str, Any]) -> bool:
    """Write `payload` to a temp file beside `path`, then `os.replace` it,
    so a reader sees the old file or the new one, never part of one. Best
    effort: a failure is logged and the old file stays."""
    tmp: Path | None = None
    try:
        target = Path(path)
        tmp = target.with_name(f"{target.name}.{os.getpid()}.tmp")
        tmp.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        os.replace(tmp, target)
    except (OSError, TypeError, ValueError) as exc:
        print(f"post-merge answer not written to {path}: {exc}", file=sys.stderr)
        if tmp is not None:
            with contextlib.suppress(OSError):
                tmp.unlink(missing_ok=True)
        return False
    return True


def _read_json_object(path: str) -> dict[str, Any]:
    with Path(path).open(encoding="utf-8") as handle:
        return json_object(json.load(handle))


__all__ = [
    "_attempt",
    "_attempt_answer_valid",
    "_attempt_fields",
    "_attempt_jobs_entry_usable",
    "_attempt_settled",
    "_failed_steps",
    "_read_json_object",
    "_read_lane_file",
    "_replace_json",
    "_run_rows",
    "_run_window",
    "_runs",
    "_sender_fields",
    "_write_carried",
    "load_attempt_jobs",
    "load_attempts",
    "load_lane_records",
]
