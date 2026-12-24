from __future__ import annotations

import re
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any
from urllib.parse import quote

import babysit_gh_transport as _transport
import babysit_lane_binding as lane_binding
import babysit_run_cache as run_cache
from babysit_util import is_json_array, is_json_object, json_array, json_object

# A filtered workflow-run listing returns at most this many runs per search:
# https://docs.github.com/en/rest/actions/workflow-runs#list-workflow-runs-for-a-workflow
RUN_SEARCH_CAP = 1000


def run_search_capped(payload: Any, items: list[dict[str, Any]]) -> int | None:
    pages = payload if is_json_array(payload) else [payload]
    total = max(
        (
            p["total_count"]
            for p in pages
            if is_json_object(p) and isinstance(p.get("total_count"), int)
        ),
        default=0,
    )
    return total if max(total, len(items)) >= RUN_SEARCH_CAP else None


def split_created_window(
    start: datetime, end: datetime, minimum: timedelta
) -> datetime | None:
    if end - start <= minimum:
        return None
    middle = (start + (end - start) / 2).replace(microsecond=0)
    return middle if start < middle < end else None


LANE_RUN_SECTION = "lane-run"
CARRIED_LANE_RUN_SECTION = "carried-lane-run"
LANE_RUN_FORMAT = "v2"
LANE_ATTEMPT_FIELDS = (
    "id",
    "run_attempt",
    "status",
    "conclusion",
    "head_sha",
    "run_started_at",
)
LANE_JOB_FIELDS = (
    "id",
    "name",
    "conclusion",
    "head_sha",
    "run_id",
    "run_attempt",
    "started_at",
    "completed_at",
)
LANE_ANNOTATION_FIELDS = ("annotation_level", "title", "message")


def _pick(record: Mapping[str, Any], fields: Iterable[str]) -> dict[str, Any]:
    return {k: record[k] for k in fields if k in record}


def _slim_job(job: Mapping[str, Any]) -> dict[str, Any]:
    out = _pick(job, LANE_JOB_FIELDS)
    if "annotations" in job:
        out["annotations"] = [
            _pick(a, LANE_ANNOTATION_FIELDS) if is_json_object(a) else a
            for a in job["annotations"]
        ]
    return out


def lane_run_key(repo: str, run_id: int, attempt: int, job_suffix: str) -> str:
    return f"{repo}|{run_id}|{attempt}|{job_suffix}|{LANE_RUN_FORMAT}"


def lane_run_value(latest: Mapping[str, Any], attempts: list[dict[str, Any]]) -> Any:
    return {
        "updated_at": latest.get("updated_at"),
        "attempts": [
            {
                **_pick(a, LANE_ATTEMPT_FIELDS),
                "jobs": [_slim_job(j) for j in a["jobs"]],
            }
            for a in attempts
        ],
    }


def carried_lane_attempts(
    item: Mapping[str, Any], value: Any
) -> list[dict[str, Any]] | None:
    run_id = item.get("id")
    count = item.get("run_attempt")
    if (
        item.get("status") != "completed"
        or not isinstance(count, int)
        or isinstance(count, bool)
        or not is_json_object(value)
        or not isinstance(item.get("updated_at"), str)
        or value.get("updated_at") != item.get("updated_at")
    ):
        return None
    attempts = value.get("attempts")
    if not is_json_array(attempts) or len(attempts) != count:
        return None
    typed_attempts: list[dict[str, Any]] = []
    for n, attempt in enumerate(attempts, 1):
        if (
            not is_json_object(attempt)
            or attempt.get("id") != run_id
            or attempt.get("run_attempt") != n
            or not is_json_array(attempt.get("jobs"))
            or not all(
                is_json_object(job)
                and job.get("run_id") == run_id
                and job.get("run_attempt") == n
                and job.get("head_sha") == item.get("head_sha")
                for job in attempt["jobs"]
            )
        ):
            return None
        typed_attempts.append(attempt)
    latest = typed_attempts[-1]
    if any(
        (k in latest) != (k in item) or latest.get(k) != item.get(k)
        for k in LANE_ATTEMPT_FIELDS
    ):
        return None
    return [*typed_attempts[:-1], {**item, "jobs": latest["jobs"]}]


def _api_read(
    path: str, env: Mapping[str, str] | None = None, binary: bool = False
) -> Any:
    if binary:
        return _transport._run_gh(
            ["api", path],
            timeout_seconds=None,
            check=True,
            env_overrides=env,
            binary=True,
        ).stdout
    return (
        _transport.gh_json(["api", path], env)
        if env
        else _transport.gh_json(["api", path])
    )


def lane_binding_checker(
    repo: str,
    number: int,
    workflows: Mapping[str, str],
    env_overrides: Mapping[str, str] | None = None,
) -> lane_binding.Check:
    def list_artifacts(run_id: str) -> list[Mapping[str, Any]]:
        return list(
            _transport.fetch_paginated_api(
                f"repos/{repo}/actions/runs/{run_id}/artifacts?per_page=100",
                f"run {run_id} artifacts",
                items_key="artifacts",
                env_overrides=env_overrides,
            )
        )

    return lane_binding.lane_checker(
        pr=number,
        api=lane_binding.LaneBindingApi(
            get_pull=lambda pr: json_object(
                _api_read(f"repos/{repo}/pulls/{pr}", env_overrides)
            ),
            get_run=lambda run_id: json_object(
                _api_read(f"repos/{repo}/actions/runs/{run_id}", env_overrides)
            ),
            list_artifacts=list_artifacts,
            download=lambda artifact_id: _api_read(
                f"repos/{repo}/actions/artifacts/{artifact_id}/zip", env_overrides, True
            ),
        ),
        workflows=workflows,
    )


@dataclass(frozen=True)
class LaneRunOptions:
    created_at: str = ""
    env_overrides: Mapping[str, str] | None = None


DEFAULT_LANE_RUN_OPTIONS = LaneRunOptions()


def _needs_job_annotations(
    job: Mapping[str, Any], lane_jobs: list[dict[str, Any]]
) -> bool:
    if job in lane_jobs:
        return True
    if not lane_jobs:
        return job.get("name") in (
            "Kill Switch",
            "kill-switch",
            "Check Kill Switch",
        ) and job.get("conclusion") in ("success", "failure")
    return job.get("conclusion") == "success" and any(
        is_json_object(step)
        and step.get("name") == "Claude review"
        and step.get("conclusion") == "skipped"
        for step in json_array(job.get("steps"))
    )


def _fetch_run_attempts(
    repo: str,
    run_id: int,
    job_names: tuple[str, ...],
    env: Mapping[str, str] | None,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    def pages(endpoint: str, label: str, items_key: str | None = None) -> list[Any]:
        return _transport.fetch_paginated_api(
            endpoint, label, items_key=items_key, env_overrides=env
        )

    latest = json_object(_api_read(f"repos/{repo}/actions/runs/{run_id}", env))
    count = latest.get("run_attempt")
    if not isinstance(count, int) or isinstance(count, bool) or count < 1:
        raise RuntimeError(f"run {run_id}: no attempt count")
    attempts: list[dict[str, Any]] = []
    for n in range(1, count + 1):
        base = f"repos/{repo}/actions/runs/{run_id}/attempts/{n}"
        attempt = latest if n == count else json_object(_api_read(base, env))
        jobs = pages(f"{base}/jobs?per_page=100", f"run {run_id} jobs", "jobs")
        lane_jobs = [job for job in jobs if job.get("name") in job_names]
        for job in jobs:
            if _needs_job_annotations(job, lane_jobs):
                job["annotations"] = pages(
                    f"repos/{repo}/check-runs/{job.get('id')}/annotations?per_page=100",
                    f"job {job.get('id')} annotations",
                )
        attempts.append({**attempt, "jobs": jobs})
    return latest, attempts


def collect_lane_runs(
    repo: str,
    number: int,
    head_ref: str,
    lanes: Iterable[tuple[str, tuple[str, ...]]],
    options: LaneRunOptions = DEFAULT_LANE_RUN_OPTIONS,
) -> list[dict[str, Any]]:
    created_at = options.created_at
    env = options.env_overrides

    def read_all(path: str) -> Any:
        args = ["api", path, "--paginate", "--slurp"]
        return _transport.gh_json(args, env) if env else _transport.gh_json(args)

    runs: list[dict[str, Any]] = []
    since = (
        f"&created={quote('>=' + created_at, safe='')}"
        if re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", created_at)
        else ""
    )
    for path, job_names in lanes:
        if not path or not job_names:
            continue
        job_suffix = job_names[0].rsplit(" / ", 1)[-1]
        workflow = quote(path.rsplit("/", 1)[-1], safe="")
        payload = read_all(
            f"repos/{repo}/actions/workflows/{workflow}/runs"
            f"?branch={quote(head_ref, safe='')}&event=pull_request{since}"
            "&per_page=100"
        )
        listing = _transport.flatten_paginated_items(
            payload, f"{workflow} runs", items_key="workflow_runs"
        )
        total = run_search_capped(payload, listing)
        if total is not None:
            raise RuntimeError(
                f"{workflow} runs: total_count {total}, {len(listing)} returned, "
                f"at the {RUN_SEARCH_CAP}-run search cap"
            )
        for item in listing:
            if not any(
                json_object(pr).get("number") == number
                for pr in json_array(item.get("pull_requests"))
            ):
                continue
            run_id = item.get("id")
            if not isinstance(run_id, int) or isinstance(run_id, bool):
                raise RuntimeError(f"{workflow} run without an id")
            listed = item.get("run_attempt")
            if item.get("status") == "completed" and isinstance(listed, int):
                saved = carried_lane_attempts(
                    item,
                    run_cache.get(
                        CARRIED_LANE_RUN_SECTION,
                        lane_run_key(repo, run_id, listed, job_suffix),
                        None,
                    ),
                )
                if saved is not None:
                    runs.append({**item, "attempts": saved})
                    continue
            latest, attempts = _fetch_run_attempts(repo, run_id, job_names, env)
            if latest.get("status") == "completed":
                run_cache.put(
                    LANE_RUN_SECTION,
                    lane_run_key(repo, run_id, len(attempts), job_suffix),
                    lane_run_value(latest, attempts),
                )
            runs.append({**item, "attempts": attempts})
    return runs


__all__ = (
    "CARRIED_LANE_RUN_SECTION",
    "DEFAULT_LANE_RUN_OPTIONS",
    "LANE_ANNOTATION_FIELDS",
    "LANE_ATTEMPT_FIELDS",
    "LANE_JOB_FIELDS",
    "LANE_RUN_FORMAT",
    "LANE_RUN_SECTION",
    "RUN_SEARCH_CAP",
    "LaneRunOptions",
    "_api_read",
    "_pick",
    "_slim_job",
    "carried_lane_attempts",
    "collect_lane_runs",
    "lane_binding_checker",
    "lane_run_key",
    "lane_run_value",
    "run_search_capped",
    "split_created_window",
)
