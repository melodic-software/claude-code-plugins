"""Review-lane check notices, decided head tracking, and branch activity."""

from __future__ import annotations

import os
import re
from collections.abc import Collection
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any
from urllib.parse import quote

import babysit_merge_policy_gh as _gh
import babysit_merge_policy_types as _types
import babysit_merge_settings as merge_settings
from babysit_util import is_json_array, json_array, json_object, parse_timestamp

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
    text = HTML_COMMENT.sub("", str(body or ""))
    checks: list[tuple[str, re.Pattern[str]]] = []
    if DECISION_ROW is not None:
        checks.append(("row", DECISION_ROW))
    checks.append(("quote", DECISION_QUOTE))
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
    made = parse_timestamp(value)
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


ACTIONS_TOKEN_ENV = "BABYSIT_VERIFY_GH_TOKEN"  # noqa: S105 -- label/env-var name, not a secret


_NEVER = datetime.min.replace(tzinfo=UTC)


def lane_change(compare: Any) -> str | None:
    """Why a compare answer (base...head) shows a head whose lane runs cannot
    be trusted, else None: it changes a review-lane workflow, which a
    pull_request run takes from the head and so could write the notice, or it
    lists 300 files or more (the compare API's cap), or no file list
    (merge-holds.mjs `laneChange`)."""
    files = json_object(compare).get("files")
    if not is_json_array(files):
        return "no file list"
    if len(files) >= 300:
        return "too many files"
    lanes = {f".github/workflows/{file}" for file, _ in REVIEW_LANES}
    if any(json_object(f).get("filename") in lanes for f in files):
        return "a review-lane workflow"
    return None


# https://docs.github.com/en/rest/repos/contents#get-repository-content
_DIRECTORY_CAP = 1000


def _workflow_shas(owner: str, name: str, ref: str, env: Any) -> dict[str, str] | None:
    status, entries = _gh._get(
        f"repos/{owner}/{name}/contents/.github/workflows?ref={ref}", env
    )
    if status != 200 or not is_json_array(entries) or len(entries) >= _DIRECTORY_CAP:
        return None
    return {
        str(json_object(e).get("name")): str(json_object(e).get("sha")) for e in entries
    }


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
    ends = [_workflow_shas(owner, name, ref, env) for ref in (base, head)]
    if ends[0] is None or ends[1] is None:
        return why
    if any(ends[0].get(file) != ends[1].get(file) for file, _ in REVIEW_LANES):
        return "a review-lane workflow"
    return None


def cost_notices(annotations: Any, head: str, at: Any) -> list[tuple[str, Any]]:
    """The cost hold notices among one status job's `annotations`, as (sha,
    at) with `at` the job's completion: only those naming `head`, the head its
    run ran on, so a notice can speak for no other commit (merge-holds.mjs
    `costNotices`)."""
    found: list[tuple[str, Any]] = []
    for row in json_array(annotations):
        row = json_object(row)
        notice = (
            HOLD_NOTICE.match(str(row.get("message") or ""))
            if row.get("annotation_level") == "notice"
            else None
        )
        if notice and notice[1] == head and "cost" in notice[2].split(","):
            found.append((notice[1], at))
    return found


def decided_head(notices: Collection[tuple[str, Any]], at: Any) -> str | None:
    """The sha of the newest of `notices` before `at`, else None; None too
    when two heads share that time (merge-holds.mjs `decidedHead`)."""
    when = parse_timestamp(at)
    if when is None:
        return None
    before = [
        (made, sha)
        for sha, made in ((sha, parse_timestamp(t)) for sha, t in notices)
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
    if not is_json_array(activity):
        return "the branch's push history is unreadable"
    if (
        not is_json_array(ran)
        or len(ran) != len(REVIEW_LANES)
        or not all(is_json_array(heads) for heads in ran)
    ):
        return "the lane runs do not cover every review lane"
    moves: list[tuple[str, datetime]] = []
    for move in activity:
        after = str(json_object(move).get("after") or "")
        if _types.SHA_RE.fullmatch(after) and after != "0" * 40:
            made = parse_timestamp(json_object(move).get("timestamp"))
            if made is None:
                return "the branch's push history is unreadable"
            moves.append((after, made))
    cutoff = parse_timestamp(at)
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
    first, read to its end (merge-holds.mjs `branchActivity`): the API keeps a
    branch name's history across deletions, so a name recreated for each sync
    fills any one page. Only a short page ends the history, so a full last
    page raises, as does more than ACTIVITY_PAGES pages; `_get_pages` raises
    both before reading on. No page, or a page that is no list, gives
    None (`unran_head`'s unreadable)."""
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
    "COST_DECISION_LINK",
    "DECISION_LINE",
    "DECISION_QUOTE",
    "DECISION_ROW",
    "HOLD_NOTICE",
    "HTML_COMMENT",
    "REVIEW_LANES",
    "_DIRECTORY_CAP",
    "_NEVER",
    "_after",
    "_lane_change_in",
    "_noticed_head",
    "_workflow_shas",
    "branch_activity",
    "cost_notices",
    "decided_head",
    "decision_gaps",
    "lane_change",
    "names_pull",
    "unran_head",
)
