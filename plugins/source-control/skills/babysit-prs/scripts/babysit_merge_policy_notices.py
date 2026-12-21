"""Review-lane check notices, decided head tracking, and branch activity."""

from __future__ import annotations

import os
import re
from collections.abc import Collection
from dataclasses import dataclass
from datetime import datetime
from typing import Any
from urllib.parse import quote

import babysit_merge_policy_diff as _diff
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_types as _types
import babysit_merge_settings as merge_settings
from babysit_util import is_json_array, json_object, parse_timestamp

DECISION_ROW = merge_settings.decision_row_pattern(
    merge_settings.load().owner_decisions_record
)

HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)

COMMENT_EDITED = "query PolicyCommentEdited($id:ID!){node(id:$id){... on IssueComment{lastEditedAt}}}"


def decision_gaps(body: Any) -> list[str]:
    """What cost decision comment `body` lacks, outside HTML comments: `row`
    (when DECISION_ROW is configured) and `quote` (from merge-holds.mjs
    `decisionGaps`), in that order; empty when every required element is
    present."""
    gaps: list[str] = []
    if DECISION_ROW is not None:
        text = HTML_COMMENT.sub("", str(body or ""))
        if not DECISION_ROW.search(text):
            gaps.append("row")
    if _diff.merge_holds_eval("decision-gaps", {"body": body}):
        gaps.append("quote")
    return gaps


def names_pull(text: Any, number: Any) -> bool:
    """Whether `text` names pull request `number` as `#<number>`
    (merge-holds.mjs `namesPull`)."""
    return bool(_diff.merge_holds_eval("names-pull", {"text": text, "number": number}))


REVIEW_LANES = (
    (
        "pr-review-hosted.yml",
        (
            "PR Review / review-status",
            "pr-review / review-status",
            "PR Review / claude-review-status",
            "pr-review / claude-review-status",
            "PR Review / Status",
            "pr-review / Status",
            "PR Review / Claude",
            "pr-review / Claude",
            "PR Review / Publish Review",
            "pr-review / Publish Review",
        ),
    ),
    (
        "pr-review-security-hosted.yml",
        (
            "PR Review Security / review-status",
            "pr-review-security / review-status",
            "PR Review Security / security-review",
            "pr-review-security / security-review",
            "PR Review Security / Status",
            "pr-review-security / Status",
            "PR Review Security / Claude",
            "pr-review-security / Claude",
            "PR Review Security / Publish Review",
            "pr-review-security / Publish Review",
        ),
    ),
)

BASE_BRANCH = re.compile(r"(?!-)(?!.*\.\.)[A-Za-z0-9._/-]{1,255}")

ACTIONS_TOKEN_ENV = "BABYSIT_VERIFY_GH_TOKEN"  # noqa: S105 -- label/env-var name, not a secret


def lane_change(compare: Any) -> str | None:
    """Why a compare answer shows a head whose lane runs cannot be trusted,
    else None (merge-holds.mjs `laneChange`)."""
    result = _diff.merge_holds_eval("lane-change", {"compare": compare})
    return str(result) if isinstance(result, str) else None


def _lane_change_in(
    owner: str, name: str, compare: Any, head: str, env: Any
) -> str | None:
    """`lane_change` for a compare of any size (merge-holds.mjs `laneChangeIn`)."""
    why = lane_change(compare)
    if why != "too many files":
        return why
    base = str(
        json_object(json_object(compare).get("merge_base_commit")).get("sha") or ""
    )
    if not _types.SHA_RE.fullmatch(base) or not _types.SHA_RE.fullmatch(head):
        return why
    from_status, from_entries = _gh._get(
        f"repos/{owner}/{name}/contents/.github/workflows?ref={base}", env
    )
    to_status, to_entries = _gh._get(
        f"repos/{owner}/{name}/contents/.github/workflows?ref={head}", env
    )
    result = _diff.merge_holds_eval(
        "lane-change-listed",
        {
            "compare": compare,
            "from": from_entries if from_status == 200 else None,
            "to": to_entries if to_status == 200 else None,
        },
    )
    return str(result) if isinstance(result, str) else None


def cost_notices(annotations: Any, head: str, at: Any) -> list[tuple[str, Any]]:
    """The cost hold notices among one status job's `annotations`, as (sha, at)
    (merge-holds.mjs `costNotices`)."""
    found = _diff.merge_holds_eval(
        "cost-notices", {"annotations": annotations, "head": head, "at": at}
    )
    return [(str(row["sha"]), row["at"]) for row in found]


def decided_head(notices: Collection[tuple[str, Any]], at: Any) -> str | None:
    """The sha of the newest of `notices` before `at`, else None
    (merge-holds.mjs `decidedHead`)."""
    result = _diff.merge_holds_eval(
        "decided-head",
        {"notices": [{"sha": sha, "at": when} for sha, when in notices], "at": at},
    )
    return str(result) if isinstance(result, str) else None


def unran_head(activity: Any, ran: Any, decided: str, at: Any) -> str | None:
    """Why the head branch's push history shows a lane run missing before a
    decision made at `at`, else None (merge-holds.mjs `unranHead`)."""
    result = _diff.merge_holds_eval(
        "unran-head",
        {"activity": activity, "ran": ran, "decided": decided, "at": at},
    )
    return str(result) if isinstance(result, str) else None


@dataclass(frozen=True)
class _NoticeScanContext:
    owner: str
    name: str
    base: str
    cutoff: datetime
    env: dict[str, str] | None


def _vet_noticed_head(ctx: _NoticeScanContext, head: str, vetted: set[str]) -> bool:
    if head in vetted:
        return True
    status, compare = _gh._get(
        f"repos/{ctx.owner}/{ctx.name}/compare/{ctx.base}...{head}", ctx.env
    )
    if status != 200:
        raise _types.PolicyReadError(f"the changes of {head} are unreadable")
    if _lane_change_in(ctx.owner, ctx.name, compare, head, ctx.env) is not None:
        return False
    vetted.add(head)
    return True


def _run_cost_notices(
    ctx: _NoticeScanContext,
    run_id: Any,
    checks: Collection[str],
    head: str,
) -> list[tuple[str, Any]]:
    jobs = _gh._paginated(
        f"repos/{ctx.owner}/{ctx.name}/actions/runs/{run_id}/jobs?filter=all&per_page=100",
        f"run {run_id} jobs",
        items_key="jobs",
        env=ctx.env,
    )
    found: list[tuple[str, Any]] = []
    for job in jobs:
        done = parse_timestamp(job.get("completed_at"))
        if job.get("name") not in checks or done is None or done >= ctx.cutoff:
            continue
        found += cost_notices(
            _gh._paginated(
                f"repos/{ctx.owner}/{ctx.name}/check-runs/{job.get('id')}/annotations?per_page=100",
                f"job {job.get('id')} annotations",
                env=ctx.env,
            ),
            head,
            job.get("completed_at"),
        )
    return found


def _scan_lane_notices(
    ctx: _NoticeScanContext,
    branch: str,
    lane: tuple[str, Collection[str]],
    vetted: set[str],
) -> tuple[list[str], list[tuple[str, Any]]] | None:
    file, checks = lane
    heads: list[str] = []
    notices: list[tuple[str, Any]] = []
    runs = _gh._paginated(
        f"repos/{ctx.owner}/{ctx.name}/actions/workflows/{file}/runs"
        f"?event=pull_request&branch={quote(branch, safe='')}&per_page=100",
        f"{file} runs",
        items_key="workflow_runs",
        env=ctx.env,
    )
    for run in runs:
        started = parse_timestamp(run.get("created_at"))
        head_repo = json_object(run.get("head_repository")).get("full_name")
        if (
            head_repo != f"{ctx.owner}/{ctx.name}"
            or started is None
            or started >= ctx.cutoff
        ):
            continue
        head = str(run.get("head_sha") or "")
        if not _types.SHA_RE.fullmatch(head) or not _vet_noticed_head(
            ctx, head, vetted
        ):
            return None
        heads.append(head)
        notices += _run_cost_notices(ctx, run.get("id"), checks, head)
    return heads, notices


def _noticed_head(owner: str, name: str, branch: Any, base: str, at: Any) -> str | None:
    """The head a decision made at `at` decided, from the review lanes'
    check-run annotations."""
    cutoff = parse_timestamp(at)
    if (
        cutoff is None
        or not isinstance(branch, str)
        or not BASE_BRANCH.fullmatch(branch)
    ):
        return None
    token = os.environ.get(ACTIONS_TOKEN_ENV)
    ctx = _NoticeScanContext(
        owner, name, base, cutoff, {"GH_TOKEN": token} if token else None
    )
    notices: list[tuple[str, Any]] = []
    vetted: set[str] = set()
    ran: list[list[str]] = []
    for lane in REVIEW_LANES:
        scanned = _scan_lane_notices(ctx, branch, lane, vetted)
        if scanned is None:
            return None
        heads, lane_notices = scanned
        ran.append(heads)
        notices += lane_notices
    decided = decided_head(notices, at)
    if decided is None:
        return None
    ref = quote(f"refs/heads/{branch}", safe="")
    status, pages = _gh._get_pages(
        f"repos/{owner}/{name}/activity?ref={ref}&direction=desc&per_page=100", ctx.env
    )
    if status != 200:
        raise _types.PolicyReadError("the head branch's push history is unreadable")
    activity = branch_activity(pages)
    return decided if unran_head(activity, ran, decided, at) is None else None


ACTIVITY_PAGES = 20


def branch_activity(pages: Any) -> list[Any] | None:
    """The head branch's activity from `_get_pages`' one entry per page, newest
    first, read to its end (merge-holds.mjs `branchActivity`)."""
    if (
        not is_json_array(pages)
        or not pages
        or not all(is_json_array(page) for page in pages)
    ):
        return None
    if len(pages) > ACTIVITY_PAGES:
        raise _types.PolicyReadError(
            f"the branch's push history runs past {ACTIVITY_PAGES} pages"
        )
    if len(pages[-1]) >= 100:
        raise _types.PolicyReadError(
            "the branch's push history has a full page with no next link"
        )
    return [move for page in pages for move in page]


__all__ = (
    "ACTIONS_TOKEN_ENV",
    "ACTIVITY_PAGES",
    "BASE_BRANCH",
    "COMMENT_EDITED",
    "DECISION_ROW",
    "HTML_COMMENT",
    "REVIEW_LANES",
    "_lane_change_in",
    "_noticed_head",
    "branch_activity",
    "cost_notices",
    "decided_head",
    "decision_gaps",
    "lane_change",
    "names_pull",
    "unran_head",
)
