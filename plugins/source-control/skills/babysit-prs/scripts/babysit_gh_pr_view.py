"""Pull-request hydration, REST check rollups, and repository archive memoization."""

from __future__ import annotations

import json
from collections.abc import Callable, Iterable
from typing import Any, cast

import babysit_gh_pr_meta as _pr_meta
import babysit_gh_reviews as _reviews
import babysit_gh_transport as _transport
from babysit_gh_seam import GraphQLUnavailableError, is_graphql_unavailable
from babysit_util import dig, is_json_object, json_array, json_object

VIEW_FIELD_NAMES: tuple[str, ...] = (
    "author",
    "baseRefName",
    "comments",
    "headRefName",
    "headRefOid",
    "headRepository",
    "headRepositoryOwner",
    "isDraft",
    "isCrossRepository",
    "latestReviews",
    "mergeStateStatus",
    "mergeable",
    "maintainerCanModify",
    "number",
    "reviewDecision",
    "reviews",
    "state",
    "statusCheckRollup",
    "title",
    "updatedAt",
    "url",
)
VIEW_FIELDS = ",".join(VIEW_FIELD_NAMES)
BASE_COMPARE_MERGE_STATES = frozenset({"BLOCKED", "CLEAN", "HAS_HOOKS"})


def view_pr_fields(
    repo: str,
    number: int,
    fields: Iterable[str],
    *,
    run_json: Callable[[list[str]], Any] | None = None,
) -> tuple[dict[str, Any], bool]:
    """`gh pr view --json <fields>`, re-sourced over REST when GraphQL is refused.

    `gh pr view --json` is implemented entirely over GraphQL, so it is the first
    read in this engine to fail where the session's GitHub proxy refuses
    GraphQL. Returns the field bundle plus whether it came from GraphQL; a REST
    bundle carries only the fields `rest_view_pr` can rebuild, so a caller that
    asked for a GraphQL-only field (`closingIssuesReferences`) gets it absent
    rather than fabricated, and must fail closed on the absence.

    `run_json` lets a caller supply its own gh-JSON seam so the snapshot engine
    and the merge gate share this one implementation while each keeps the
    single call seam its own module already exposes; it defaults to this
    module's `gh_json`.
    """
    runner = _transport.gh_json if run_json is None else run_json
    requested = list(fields)
    try:
        data = runner(
            ["pr", "view", str(number), "--repo", repo, "--json", ",".join(requested)]
        )
    except RuntimeError as exc:
        if not is_graphql_unavailable(exc):
            raise
        rest = rest_view_pr(repo, number)
        return {name: rest[name] for name in requested if name in rest}, False
    if not is_json_object(data):
        raise RuntimeError(f"Unexpected gh pr view response for {repo}#{number}")
    return cast(dict[str, Any], data), True


_archived_by_repo: dict[str, bool] = {}


def repository_is_archived(repo: str) -> bool:
    """Whether the repository is archived, over GraphQL or REST.

    `gh repo view --json` is GraphQL-backed and 403s alongside `gh pr view`;
    `GET /repos/{owner}/{repo}` reports the same fact as `.archived`. The
    answer is kept per process, keyed by the casefolded repository, so a
    snapshot of N pull requests in one repository reads it once; a failed
    read is not kept, and the next lookup reads again.
    """
    key = repo.casefold()
    if key not in _archived_by_repo:
        _archived_by_repo[key] = _read_repository_archived(repo)
    return _archived_by_repo[key]


def reset_repository_archived_cache() -> None:
    _archived_by_repo.clear()


def _read_repository_archived(repo: str) -> bool:
    try:
        repository = _transport.gh_json_graphql(
            ["repo", "view", repo, "--json", "isArchived"],
            label=f"{repo} archived state",
        )
        archived = repository.get("isArchived") if is_json_object(repository) else None
    except GraphQLUnavailableError:
        rest = _transport.gh_json(
            ["api", f"repos/{repo}", "--jq", "{archived: .archived}"]
        )
        archived = rest.get("archived") if is_json_object(rest) else None
    if not isinstance(archived, bool):
        raise RuntimeError(f"Unable to determine whether {repo} is archived")
    return archived


def view_pr(repo: str, number: int) -> dict[str, Any]:
    repo = repo.casefold()
    data, graphql_available = view_pr_fields(repo, number, VIEW_FIELD_NAMES)
    data["repo"] = repo
    data["_graphql_available"] = graphql_available
    data["baseRepositoryArchived"] = repository_is_archived(repo)
    merge_state = str(data.get("mergeStateStatus") or "").upper()
    if merge_state in BASE_COMPARE_MERGE_STATES:
        base_ref = str(data.get("baseRefName") or "")
        compare = _pr_meta.fetch_base_compare(
            repo, base_ref, str(data.get("headRefOid") or "")
        )
        data["_base_compare"] = compare
        if merge_state != "BLOCKED" and _pr_meta.compare_shows_behind(compare):
            data["_base_merge_queue"] = _pr_meta.base_requires_merge_queue(
                repo, base_ref
            )
    return data


def rest_check_rollup(repo: str, head_sha: str) -> list[dict[str, Any]]:
    """Rebuild GraphQL's `statusCheckRollup` for one commit out of REST.

    Two endpoints, because the rollup is a union of two node types that
    `babysit_checks.normalize_check` keys apart by `__typename`:
    `/commits/{sha}/check-runs` supplies the CheckRun half and
    `/commits/{sha}/status` the StatusContext half. REST spells the enum values
    in lower case where GraphQL spells them upper; `normalize_check` upper-cases
    them itself, so the raw strings pass through unchanged.

    REST check-runs carry no workflow name or event, and the check rollup rule
    (`lib/check-rollup.jq`, run by `babysit_checks.classify_checks`) keys on
    both, and on the app, so that neither two workflows exposing the same job
    name, nor a push and a pull_request run of one workflow, nor two apps
    posting one check name can hide each other's result. Workflow and event
    are recovered best-effort from every page of the commit's workflow runs,
    keyed by check-suite id; when that lookup is unavailable (Actions disabled,
    a permission gap) they are left empty, as for any rollup entry GitHub
    reports without them.
    """
    workflow_names: dict[int, str] = {}
    workflow_events: dict[int, str] = {}
    try:
        runs = _transport.fetch_paginated_api(
            f"repos/{repo}/actions/runs?head_sha={head_sha}&per_page=100",
            f"{repo}@{head_sha} workflow runs",
            items_key="workflow_runs",
        )
    except (RuntimeError, json.JSONDecodeError):
        runs = []
    for run in runs:
        if not is_json_object(run):
            continue
        suite_id = run.get("check_suite_id")
        if isinstance(suite_id, int):
            workflow_names[suite_id] = str(run.get("name") or "")
            workflow_events[suite_id] = str(run.get("event") or "")

    rollup: list[dict[str, Any]] = []
    for run in _transport.fetch_paginated_api(
        f"repos/{repo}/commits/{head_sha}/check-runs?per_page=100",
        f"{repo}@{head_sha} check runs",
        items_key="check_runs",
    ):
        suite_id = dig(run, "check_suite", "id")
        suite_key = suite_id if isinstance(suite_id, int) else -1
        rollup.append(
            {
                "__typename": "CheckRun",
                "databaseId": run.get("id"),
                "name": str(run.get("name") or ""),
                "status": str(run.get("status") or ""),
                "conclusion": str(run.get("conclusion") or ""),
                "startedAt": str(run.get("started_at") or ""),
                "completedAt": str(run.get("completed_at") or ""),
                "detailsUrl": str(run.get("details_url") or ""),
                "app": str(dig(run, "app", "slug") or ""),
                "workflowName": workflow_names.get(suite_key, ""),
                "event": workflow_events.get(suite_key, ""),
            }
        )

    # The combined status returns 30 statuses per page by default:
    # https://docs.github.com/en/rest/commits/statuses
    for status in _transport.fetch_paginated_api(
        f"repos/{repo}/commits/{head_sha}/status?per_page=100",
        f"{repo}@{head_sha} commit statuses",
        items_key="statuses",
    ):
        if not is_json_object(status):
            continue
        rollup.append(
            {
                "__typename": "StatusContext",
                "context": str(status.get("context") or ""),
                "state": str(status.get("state") or ""),
                "targetUrl": str(status.get("target_url") or ""),
                "createdAt": str(status.get("created_at") or ""),
            }
        )
    return rollup


def rest_review_decision(reviews: list[dict[str, Any]]) -> str:
    """The one direction of `reviewDecision` REST can prove: CHANGES_REQUESTED.

    GraphQL's `reviewDecision` folds in CODEOWNERS and the branch's required
    reviewer count, neither of which the reviews list carries, so a derived
    `APPROVED` would claim more than the evidence supports and would clear the
    merge gate's `required_reviews and reviewDecision != "APPROVED"` hold. The
    blocking direction is safe to derive and dangerous to lose: it is the human
    stop that both the snapshot and the merge gate key on. So the latest
    decisive review per author is folded, a single CHANGES_REQUESTED wins, and
    everything else reports empty -- which the merge gate already treats as
    "not approved" and holds on any protected base.
    """
    latest: dict[str, str] = {}
    for review in sorted(reviews, key=lambda item: str(item.get("submittedAt") or "")):
        state = str(review.get("state") or "").upper()
        if state not in {"APPROVED", "CHANGES_REQUESTED", "DISMISSED"}:
            continue
        login = str(json_object(review.get("author")).get("login") or "")
        latest[login] = state
    return "CHANGES_REQUESTED" if "CHANGES_REQUESTED" in latest.values() else ""


def rest_view_pr(repo: str, number: int) -> dict[str, Any]:
    """The `gh pr view --json` bundle rebuilt from REST, field for field.

    Every field in `VIEW_FIELD_NAMES` that REST can source is sourced here, so
    the engine keeps reading the same fact from the same key whichever API
    answered. Three deliberate gaps:

    * `comments` is left empty. It is the issue-comment list, which the snapshot
      overwrites with `fetch_issue_comments` (REST already) on the very next
      line; refetching it here would double the call for no new fact.
    * `latestReviews` is omitted entirely, exactly as `rest_hydrate_reviews`
      drops it -- the paginated `reviews` list supersedes it.
    * `reviewDecision` carries only the blocking direction (see
      `rest_review_decision`).

    Nothing here reconstructs review-thread RESOLUTION: REST has no equivalent,
    and inventing one would substitute a lesser signal for a gate verdict
    (`reference/safety.md`). `fetch_review_threads` fails closed instead.
    """
    data = _transport.gh_json(["api", f"repos/{repo}/pulls/{number}"])
    if not is_json_object(data):
        raise RuntimeError(f"Unexpected REST pull request response for {repo}#{number}")
    pull = cast(dict[str, Any], data)
    head = json_object(pull.get("head"))
    base = json_object(pull.get("base"))
    head_repo = str(dig(head, "repo", "full_name") or "")
    base_repo = str(dig(base, "repo", "full_name") or "")
    head_sha = str(head.get("sha") or "")
    mergeable = pull.get("mergeable")
    reviews = _reviews.fetch_pull_request_reviews(repo, number)
    return {
        "author": _reviews.normalized_rest_author(pull),
        "baseRefName": str(base.get("ref") or ""),
        "body": str(pull.get("body") or ""),
        "comments": [],
        "headRefName": str(head.get("ref") or ""),
        "headRefOid": head_sha,
        "headRepository": {"nameWithOwner": head_repo},
        "headRepositoryOwner": {
            "login": str(dig(head, "repo", "owner", "login") or "")
        },
        "isDraft": bool(pull.get("draft")),
        "isCrossRepository": bool(head_repo and base_repo and head_repo != base_repo),
        "labels": json_array(pull.get("labels")),
        "mergeStateStatus": str(pull.get("mergeable_state") or "").upper(),
        "mergeable": (
            "MERGEABLE"
            if mergeable is True
            else "CONFLICTING"
            if mergeable is False
            else "UNKNOWN"
        ),
        "maintainerCanModify": bool(pull.get("maintainer_can_modify")),
        "number": pull.get("number"),
        "reviewDecision": rest_review_decision(reviews),
        "reviews": reviews,
        "state": (
            "MERGED" if pull.get("merged") else str(pull.get("state") or "").upper()
        ),
        "statusCheckRollup": rest_check_rollup(repo, head_sha) if head_sha else [],
        "title": str(pull.get("title") or ""),
        "updatedAt": str(pull.get("updated_at") or ""),
        "url": str(pull.get("html_url") or ""),
    }


__all__ = (
    "BASE_COMPARE_MERGE_STATES",
    "VIEW_FIELDS",
    "VIEW_FIELD_NAMES",
    "_archived_by_repo",
    "_read_repository_archived",
    "repository_is_archived",
    "reset_repository_archived_cache",
    "rest_check_rollup",
    "rest_review_decision",
    "rest_view_pr",
    "view_pr",
    "view_pr_fields",
)
