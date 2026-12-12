"""Review-lane check notices, decided head tracking, and branch activity."""

from __future__ import annotations

import importlib
import os
import re
import sys
from collections.abc import Collection
from dataclasses import dataclass
from datetime import UTC, datetime
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_merge_settings as merge_settings


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


COST_DECISION_LINK = re.compile(
    r"https://github\.com/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)/(?:issues|pull)/"
    r"([0-9]+)#issuecomment-([0-9]+)"
)


DECISION_LINE = re.compile(r"^\*\*Decision recorded\.\*\*[ \t]+Cost:")


DECISION_ROW = merge_settings.decision_row_pattern(
    merge_settings.load().owner_decisions_record
)


DECISION_QUOTE = re.compile(
    r"(?<![A-Za-z0-9_])verbatim:[ \t]*\"[^\"\n]*[^\" \t\r\n][^\"\n]*\""
)


def decision_gaps(body: Any) -> list[str]:
    """What cost decision comment `body` lacks, outside HTML comments: `row`
    (when DECISION_ROW is configured) and `quote`, in that order; empty when
    every required element is present."""
    text = _p().HTML_COMMENT.sub("", str(body or ""))
    checks: list[tuple[str, re.Pattern[str]]] = []
    if _p().DECISION_ROW is not None:
        checks.append(("row", _p().DECISION_ROW))
    checks.append(("quote", _p().DECISION_QUOTE))
    return [gap for gap, pattern in checks if not pattern.search(text)]


HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)


COMMENT_EDITED = "query PolicyCommentEdited($id:ID!){node(id:$id){... on IssueComment{lastEditedAt}}}"


def names_pull(text: Any, number: Any) -> bool:
    """Whether `text` names pull request `number` as `#<number>`: not part of
    a longer number, and not after a letter, digit, `_`, `#`, `&`, `/`, `.`
    or `-`, so neither `owner/repo#<number>` (another repository's) nor an
    `&#<number>` entity counts. ASCII classes only, as merge-holds.mjs
    `namesPull` and ci-status read it."""
    if not isinstance(number, int) or isinstance(number, bool):
        return False
    return (
        re.search(rf"(?:^|[^A-Za-z0-9_#&/.-])#{number}(?:[^0-9]|$)", str(text or ""))
        is not None
    )


def _after(value: Any, opened: datetime | None) -> bool:
    made = _p().parse_timestamp(value)
    return made is not None and opened is not None and made > opened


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


HOLD_NOTICE = re.compile(
    r"claude-lane-hold lane=[a-z-]+ sha=([0-9a-f]{40}) criteria=([a-z,-]+) label="
)


BASE_BRANCH = re.compile(r"(?!-)(?!.*\.\.)[A-Za-z0-9._/-]{1,255}")


ACTIONS_TOKEN_ENV = "BABYSIT_VERIFY_GH_TOKEN"


_NEVER = datetime.min.replace(tzinfo=UTC)


def lane_change(compare: Any) -> str | None:
    """Why a compare answer (base...head) shows a head whose lane runs cannot
    be trusted, else None: it changes a review-lane workflow, which a
    pull_request run takes from the head and so could write the notice, or it
    lists 300 files or more (the compare API's cap), or no file list
    (merge-holds.mjs `laneChange`)."""
    files = _p().json_object(compare).get("files")
    if not _p().is_json_array(files):
        return "no file list"
    if len(files) >= 300:
        return "too many files"
    lanes = {f".github/workflows/{file}" for file, _ in _p().REVIEW_LANES}
    if any(_p().json_object(f).get("filename") in lanes for f in files):
        return "a review-lane workflow"
    return None


# https://docs.github.com/en/rest/repos/contents#get-repository-content
_DIRECTORY_CAP = 1000


def _workflow_shas(owner: str, name: str, ref: str, env: Any) -> dict[str, str] | None:
    status, entries = _p()._get(
        f"repos/{owner}/{name}/contents/.github/workflows?ref={ref}", env
    )
    if (
        status != 200
        or not _p().is_json_array(entries)
        or len(entries) >= _p()._DIRECTORY_CAP
    ):
        return None
    return {
        str(_p().json_object(e).get("name")): str(_p().json_object(e).get("sha"))
        for e in entries
    }


def _lane_change_in(
    owner: str, name: str, compare: Any, head: str, env: Any
) -> str | None:
    """`lane_change` for a compare of any size (merge-holds.mjs `laneChangeIn`)."""
    why = _p().lane_change(compare)
    if why != "too many files":
        return why
    base = str(
        _p().json_object(_p().json_object(compare).get("merge_base_commit")).get("sha")
        or ""
    )
    if not _p().SHA_RE.fullmatch(base) or not _p().SHA_RE.fullmatch(head):
        return why
    ends = [_p()._workflow_shas(owner, name, ref, env) for ref in (base, head)]
    if ends[0] is None or ends[1] is None:
        return why
    if any(ends[0].get(file) != ends[1].get(file) for file, _ in _p().REVIEW_LANES):
        return "a review-lane workflow"
    return None


def cost_notices(annotations: Any, head: str, at: Any) -> list[tuple[str, Any]]:
    """The cost hold notices among one status job's `annotations`, as (sha,
    at) with `at` the job's completion: only those naming `head`, the head its
    run ran on, so a notice can speak for no other commit (merge-holds.mjs
    `costNotices`)."""
    found: list[tuple[str, Any]] = []
    for row in _p().json_array(annotations):
        row = _p().json_object(row)
        notice = (
            _p().HOLD_NOTICE.match(str(row.get("message") or ""))
            if row.get("annotation_level") == "notice"
            else None
        )
        if notice and notice[1] == head and "cost" in notice[2].split(","):
            found.append((notice[1], at))
    return found


def decided_head(notices: Collection[tuple[str, Any]], at: Any) -> str | None:
    """The sha of the newest of `notices` before `at`, else None; None too
    when two heads share that time (merge-holds.mjs `decidedHead`)."""
    when = _p().parse_timestamp(at)
    if when is None:
        return None
    before = [
        (made, sha)
        for sha, made in ((sha, _p().parse_timestamp(t)) for sha, t in notices)
        if made is not None and made < when
    ]
    if not before:
        return None
    newest = max(made for made, _ in before)
    heads = {sha for made, sha in before if made == newest}
    return heads.pop() if len(heads) == 1 else None


def unran_head(activity: Any, ran: Any, decided: str, at: Any) -> str | None:
    """Why the head branch's push history shows a lane run missing before a
    decision made at `at`, else None (merge-holds.mjs `unranHead`, and
    ci-status's cost-hold step). `activity` is the repository activity API for
    the branch read to its end (`branch_activity`), newest first, which
    deleting a run leaves; `ran` lists, per REVIEW_LANES entry, the heads of
    its runs started before `at`. Every head the branch moved to after its
    last push of `decided` before `at` needs a run of every lane: with one
    deleted, an older notice would become the decided head (#10437). No push
    of `decided` before `at` keeps the hold too."""
    if not _p().is_json_array(activity):
        return "the branch's push history is unreadable"
    if (
        not _p().is_json_array(ran)
        or len(ran) != len(_p().REVIEW_LANES)
        or not all(_p().is_json_array(heads) for heads in ran)
    ):
        return "the lane runs do not cover every review lane"
    moves: list[tuple[str, datetime]] = []
    for move in activity:
        after = str(_p().json_object(move).get("after") or "")
        if _p().SHA_RE.fullmatch(after) and after != "0" * 40:
            made = _p().parse_timestamp(_p().json_object(move).get("timestamp"))
            if made is None:
                return "the branch's push history is unreadable"
            moves.append((after, made))
    cutoff = _p().parse_timestamp(at)
    before = [
        (after, made) for after, made in moves if cutoff is not None and made < cutoff
    ]
    pushed = [made for after, made in before if after == decided]
    if not pushed:
        return f"the branch shows no push of {decided} before the decision"
    last = max(pushed)
    for after, made in before:
        if (
            after != decided
            and made >= last
            and not all(after in heads for heads in ran)
        ):
            return (
                f"{after} was pushed after the decided head with no run of every"
                " review lane before the decision"
            )
    return None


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
    status, compare = _p()._get(
        f"repos/{ctx.owner}/{ctx.name}/compare/{ctx.base}...{head}", ctx.env
    )
    if status != 200:
        raise _p().PolicyReadError(f"the changes of {head} are unreadable")
    if _p()._lane_change_in(ctx.owner, ctx.name, compare, head, ctx.env) is not None:
        return False
    vetted.add(head)
    return True


def _run_cost_notices(
    ctx: _NoticeScanContext,
    run_id: Any,
    checks: Collection[str],
    head: str,
) -> list[tuple[str, Any]]:
    jobs = _p()._paginated(
        f"repos/{ctx.owner}/{ctx.name}/actions/runs/{run_id}/jobs?filter=all&per_page=100",
        f"run {run_id} jobs",
        items_key="jobs",
        env=ctx.env,
    )
    found: list[tuple[str, Any]] = []
    for job in jobs:
        done = _p().parse_timestamp(job.get("completed_at"))
        if job.get("name") not in checks or done is None or done >= ctx.cutoff:
            continue
        found += _p().cost_notices(
            _p()._paginated(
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
    runs = _p()._paginated(
        f"repos/{ctx.owner}/{ctx.name}/actions/workflows/{file}/runs"
        f"?event=pull_request&branch={quote(branch, safe='')}&per_page=100",
        f"{file} runs",
        items_key="workflow_runs",
        env=ctx.env,
    )
    for run in runs:
        started = _p().parse_timestamp(run.get("created_at"))
        head_repo = _p().json_object(run.get("head_repository")).get("full_name")
        if (
            head_repo != f"{ctx.owner}/{ctx.name}"
            or started is None
            or started >= ctx.cutoff
        ):
            continue
        head = str(run.get("head_sha") or "")
        if not _p().SHA_RE.fullmatch(head) or not _vet_noticed_head(ctx, head, vetted):
            return None
        heads.append(head)
        notices += _run_cost_notices(ctx, run.get("id"), checks, head)
    return heads, notices


def _noticed_head(owner: str, name: str, branch: Any, base: str, at: Any) -> str | None:
    """The head a decision made at `at` decided, from the review lanes'
    check-run annotations, never a comment (any GITHUB_TOKEN workflow posts as
    github-actions[bot]): every pull_request run of a REVIEW_LANES workflow on
    the head `branch` of `owner`/`name` started before `at` (a run from
    another repository's same-named branch speaks for another pull request),
    each run's head vetted against `base`, the base branch's tip commit
    (`lane_change`), its status job's cost notices (`cost_notices`)
    from jobs done before `at`, then `decided_head`, kept only while the
    branch's push history shows no lane run missing since the decided head
    (`unran_head`). A run on a head that fails the vet decides nothing, and a
    read that fails raises."""
    cutoff = _p().parse_timestamp(at)
    if (
        cutoff is None
        or not isinstance(branch, str)
        or not _p().BASE_BRANCH.fullmatch(branch)
    ):
        return None
    token = os.environ.get(_p().ACTIONS_TOKEN_ENV)
    ctx = _NoticeScanContext(
        owner, name, base, cutoff, {"GH_TOKEN": token} if token else None
    )
    notices: list[tuple[str, Any]] = []
    vetted: set[str] = set()
    ran: list[list[str]] = []
    for lane in _p().REVIEW_LANES:
        scanned = _scan_lane_notices(ctx, branch, lane, vetted)
        if scanned is None:
            return None
        heads, lane_notices = scanned
        ran.append(heads)
        notices += lane_notices
    decided = _p().decided_head(notices, at)
    if decided is None:
        return None
    ref = quote(f"refs/heads/{branch}", safe="")
    status, pages = _p()._get_pages(
        f"repos/{owner}/{name}/activity?ref={ref}&direction=desc&per_page=100", ctx.env
    )
    if status != 200:
        raise _p().PolicyReadError("the head branch's push history is unreadable")
    activity = _p().branch_activity(pages)
    return decided if _p().unran_head(activity, ran, decided, at) is None else None


ACTIVITY_PAGES = 20


def branch_activity(pages: Any) -> list[Any] | None:
    """The head branch's activity from `_get_pages`' one entry per page, newest
    first, read to its end (merge-holds.mjs `branchActivity`): the API keeps a
    branch name's history across deletions, so a name recreated for each sync
    fills any one page. Only a short page ends the history, so a full last
    page raises, as does more than ACTIVITY_PAGES pages; `_get_pages` raises
    both before reading on. No page, or a page that is no list, gives
    None (`unran_head`'s unreadable)."""
    if (
        not _p().is_json_array(pages)
        or not pages
        or not all(_p().is_json_array(page) for page in pages)
    ):
        return None
    if len(pages) > _p().ACTIVITY_PAGES:
        raise _p().PolicyReadError(
            f"the branch's push history runs past {_p().ACTIVITY_PAGES} pages"
        )
    if len(pages[-1]) >= 100:
        raise _p().PolicyReadError(
            "the branch's push history has a full page with no next link"
        )
    return [move for page in pages for move in page]


__all__ = (
    "COST_DECISION_LINK",
    "DECISION_LINE",
    "DECISION_ROW",
    "DECISION_QUOTE",
    "decision_gaps",
    "HTML_COMMENT",
    "COMMENT_EDITED",
    "names_pull",
    "_after",
    "REVIEW_LANES",
    "HOLD_NOTICE",
    "BASE_BRANCH",
    "ACTIONS_TOKEN_ENV",
    "_NEVER",
    "lane_change",
    "_DIRECTORY_CAP",
    "_workflow_shas",
    "_lane_change_in",
    "cost_notices",
    "decided_head",
    "unran_head",
    "_noticed_head",
    "ACTIVITY_PAGES",
    "branch_activity",
)
