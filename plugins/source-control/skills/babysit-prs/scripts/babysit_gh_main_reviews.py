from __future__ import annotations

import io
import json
import re
import zipfile
from collections.abc import Iterable, Mapping
from typing import Any
from urllib.parse import quote

import babysit_gh_lanes as _lanes
import babysit_gh_transport as _transport
from babysit_util import json_array, json_object


def collect_main_reviews(
    repo: str,
    names: Mapping[str, str],
    workflow_path: str,
    branch: str,
    env_overrides: Mapping[str, str] | None = None,
) -> list[dict[str, Any]]:
    env = env_overrides

    def read(path: str, binary: bool = False) -> Any:
        return _lanes._api_read(path, env, binary)

    records: list[dict[str, Any]] = []
    on_branch: dict[str, bool] = {}
    for lane, name in names.items():
        listing = _transport.fetch_paginated_api(
            f"repos/{repo}/actions/artifacts?name={quote(name, safe='')}&per_page=100",
            f"{name} artifacts",
            items_key="artifacts",
            env_overrides=env,
        )
        for artifact in listing:
            if artifact.get("name") != name or artifact.get("expired") is True:
                continue
            run_id = json_object(artifact.get("workflow_run")).get("id")
            if not isinstance(run_id, int) or isinstance(run_id, bool):
                continue
            run = json_object(read(f"repos/{repo}/actions/runs/{run_id}"))
            if (
                run.get("path") != workflow_path
                or run.get("event") != "workflow_run"
                or run.get("head_branch") != branch
            ):
                continue
            head = run.get("head_sha")
            if not isinstance(head, str) or not re.fullmatch(r"[0-9a-f]{40}", head):
                continue
            if head not in on_branch:
                compare = json_object(
                    read(f"repos/{repo}/compare/{head}...{quote(branch, safe='')}")
                )
                on_branch[head] = compare.get("status") in ("ahead", "identical")
            raw = read(f"repos/{repo}/actions/artifacts/{artifact.get('id')}/zip", True)
            try:
                with zipfile.ZipFile(io.BytesIO(raw)) as archive:
                    verdict = json.loads(archive.read("verdict.json").decode("utf-8"))
            except Exception as exc:
                raise RuntimeError(
                    f"{name} artifact {artifact.get('id')}: {exc}"
                ) from exc
            records.append(
                {
                    "lane": lane,
                    "artifact": artifact,
                    "run": run,
                    "on_branch": on_branch[head],
                    "verdict": verdict,
                }
            )
    return records


MAIN_REVIEW_CHECK_TITLE = re.compile(r"findings=(\d{1,6}) critical=(\d{1,6})")
MAIN_REVIEW_STOP_TITLE = re.compile(
    r"verdict=none reason=(too-large|binary|long-line|chunk-failed)"
)

MainReviewRecord = tuple[int, int] | tuple[str, str] | None


def main_review_stop(record: MainReviewRecord) -> str | None:
    if isinstance(record, tuple) and len(record) == 2 and record[0] == "stop":
        return str(record[1])
    return None


def collect_main_review_counts(
    repo: str,
    shas: Mapping[str, Iterable[str]],
    names: Mapping[str, str],
    env_overrides: Mapping[str, str] | None = None,
) -> dict[str, dict[str, list[MainReviewRecord]]]:
    found: dict[str, dict[str, list[MainReviewRecord]]] = {}
    for lane, name in names.items():
        for sha in dict.fromkeys(shas.get(lane, ())):
            if not re.fullmatch(r"[0-9a-f]{40}", str(sha)):
                raise RuntimeError(f"a pull request head is not a SHA: {sha!r}")
            runs = _transport.fetch_paginated_api(
                f"repos/{repo}/commits/{sha}/check-runs"
                f"?check_name={quote(name, safe='')}&filter=all&per_page=100",
                f"{name} on {sha[:12]}",
                items_key="check_runs",
                env_overrides=env_overrides,
            )
            counts: list[MainReviewRecord] = []
            for check in runs:
                app = json_object(check.get("app")).get("slug")
                if check.get("name") != name or app != "github-actions":
                    continue
                title = str(json_object(check.get("output")).get("title") or "")
                if match := MAIN_REVIEW_CHECK_TITLE.fullmatch(title):
                    counts.append((int(match[1]), int(match[2])))
                elif match := MAIN_REVIEW_STOP_TITLE.fullmatch(title):
                    counts.append(("stop", match[1]))
                else:
                    counts.append(None)
            found.setdefault(sha, {})[lane] = counts
    return found


def main_review_critical(
    counts: Mapping[str, Mapping[str, list[MainReviewRecord]]],
    names: Iterable[str],
) -> dict[str, int]:
    found = dict.fromkeys(names, 0)
    for by_lane in counts.values():
        for lane in found:
            for each in by_lane.get(lane, ()):
                if each is None:
                    found[lane] = max(found[lane], 1)
                elif main_review_stop(each) is None:
                    found[lane] = max(found[lane], int(each[1]))
    return found


def collect_main_review_pending(
    repo: str,
    head_sha: str,
    review_workflow: str,
    require_workflow: str,
    env_overrides: Mapping[str, str] | None = None,
) -> dict[str, list[Any] | None]:
    def runs(path: str) -> list[Any] | None:
        try:
            listed = json_object(_lanes._api_read(path, env_overrides)).get(
                "workflow_runs"
            )
        except (RuntimeError, ValueError):
            return None
        return json_array(listed) if isinstance(listed, list) else None

    base = f"repos/{repo}/actions/workflows"
    return {
        "review_runs": runs(
            f"{base}/{quote(review_workflow.rsplit('/', 1)[-1])}/runs?per_page=100"
        ),
        "require_runs": runs(
            f"{base}/{quote(require_workflow.rsplit('/', 1)[-1])}/runs"
            f"?head_sha={head_sha}&event=pull_request&per_page=100"
        ),
    }


def collect_main_review_critical(
    repo: str,
    shas: Iterable[str],
    names: Mapping[str, str],
    env_overrides: Mapping[str, str] | None = None,
) -> dict[str, int]:
    heads = list(shas)
    return main_review_critical(
        collect_main_review_counts(
            repo, dict.fromkeys(names, heads), names, env_overrides
        ),
        names,
    )


__all__ = (
    "MAIN_REVIEW_CHECK_TITLE",
    "MAIN_REVIEW_STOP_TITLE",
    "MainReviewRecord",
    "collect_main_review_counts",
    "collect_main_review_critical",
    "collect_main_review_pending",
    "collect_main_reviews",
    "main_review_critical",
    "main_review_stop",
)
