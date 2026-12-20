"""Pull-request comments, commits, reviews, and GraphQL/REST review threads."""

from __future__ import annotations

import contextlib
from collections.abc import Callable, Generator
from typing import Any

import babysit_gh_transport as _transport
from babysit_util import dig, is_json_array, is_json_object, json_object


def normalized_rest_author(item: dict[str, Any]) -> dict[str, Any]:
    user = item.get("user")
    if not is_json_object(user):
        return {"login": ""}
    typename = str(user.get("type") or "")
    return {
        "__typename": typename,
        "login": str(user.get("login") or ""),
        "is_bot": typename == "Bot",
    }


def fetch_issue_comments(repo: str, number: int) -> list[dict[str, Any]]:
    rows = _transport.fetch_paginated_api(
        f"repos/{repo}/issues/{number}/comments?per_page=100",
        f"{repo}#{number} issue comments",
    )
    return [
        {
            "id": row.get("id"),
            "author": normalized_rest_author(row),
            "authorAssociation": str(row.get("author_association") or ""),
            "body": str(row.get("body") or ""),
            "createdAt": str(row.get("created_at") or ""),
            "updatedAt": str(row.get("updated_at") or ""),
            "url": str(row.get("html_url") or ""),
        }
        for row in rows
    ]


_candidate_commits: dict[tuple[str, int, str], list[dict[str, Any]]] | None = None
_candidate_totals: dict[tuple[str, int, str], int] | None = None


@contextlib.contextmanager
def candidate_reads() -> Generator[None, None, None]:
    """Within this scope a pull request's commits are read once per head."""
    global _candidate_commits, _candidate_totals
    saved = _candidate_commits, _candidate_totals
    _candidate_commits, _candidate_totals = {}, {}
    try:
        yield
    finally:
        _candidate_commits, _candidate_totals = saved


def _candidate_key(repo: str, number: int, head: Any) -> tuple[str, int, str]:
    return repo.casefold(), number, str(head or "")


def pull_request_commits_once(
    repo: str, number: int, head: Any, read: Callable[[], list[dict[str, Any]]]
) -> list[dict[str, Any]]:
    """`read()`'s commit rows, or an earlier read's for the same head in this
    `candidate_reads` scope. Kept only when the list ends at `head`, so a list
    read while the head moved, or cut at the API's cap, is read again."""
    if _candidate_commits is None or not head:
        return read()
    key = _candidate_key(repo, number, head)
    rows = _candidate_commits.get(key)
    if rows is None:
        rows = read()
        if rows and rows[-1].get("sha") == head:
            _candidate_commits[key] = rows
    return list(rows)


def record_pull_request_total(repo: str, number: int, head: Any, total: Any) -> None:
    """Keep a pull request record's commit count for its head in this
    `candidate_reads` scope."""
    if _candidate_totals is None or not head or isinstance(total, bool):
        return
    if isinstance(total, int):
        _candidate_totals[_candidate_key(repo, number, head)] = total


def fetch_pull_request_commits(
    repo: str, number: int, head: str | None = None
) -> list[dict[str, Any]]:
    """Every commit on the PR with its signature-verification verdict.

    Reads `.commit.verification` per commit -- `verified` plus GitHub's
    `reason` string (`valid`, `unsigned`, `no_user`, `unknown_key`, ...). A row
    whose verification block is missing is reported unverified with reason
    `unreadable` rather than skipped: the caller enforcing a signature rule may
    only ever over-report.

    GitHub's `GET /repos/{owner}/{repo}/pulls/{n}/commits` endpoint returns at
    most **250** commits regardless of pagination; when the PR carries more, this
    raises `RuntimeError` so callers fail closed rather than under-report.
    `head`, the expected head SHA, lets a `candidate_reads` scope reuse the
    rows and the record's count already read for that head.
    """
    rows = pull_request_commits_once(
        repo,
        number,
        head,
        lambda: _transport.fetch_paginated_api(
            f"repos/{repo}/pulls/{number}/commits?per_page=100",
            f"{repo}#{number} commits",
        ),
    )
    reported_total = None
    if rows and rows[-1].get("sha") == head:
        reported_total = (_candidate_totals or {}).get(
            _candidate_key(repo, number, head)
        )
    if reported_total is None:
        reported_total = _transport.gh_json(
            ["api", f"repos/{repo}/pulls/{number}", "--jq", ".commits"]
        )
    total = int(reported_total) if isinstance(reported_total, int) else 0
    # GitHub lists at most 250 commits per pull request, so a short walk
    # of a larger one under-reports:
    # https://docs.github.com/en/rest/pulls/pulls#list-commits-on-a-pull-request
    if total > len(rows) and len(rows) >= 250:
        raise RuntimeError(
            f"commit list exceeded the API's 250-commit cap "
            f"(walked {len(rows)} of {total})"
        )
    out: list[dict[str, Any]] = []
    for row in rows:
        verification = json_object(dig(row, "commit", "verification"))
        out.append(
            {
                "sha": str(row.get("sha") or ""),
                "verified": verification.get("verified") is True,
                "reason": str(verification.get("reason") or "unreadable"),
            }
        )
    return out


def fetch_pull_request_reviews(repo: str, number: int) -> list[dict[str, Any]]:
    rows = _transport.fetch_paginated_api(
        f"repos/{repo}/pulls/{number}/reviews?per_page=100",
        f"{repo}#{number} reviews",
    )
    return [
        {
            "id": row.get("id"),
            "author": normalized_rest_author(row),
            "authorAssociation": str(row.get("author_association") or ""),
            "body": str(row.get("body") or ""),
            "submittedAt": str(row.get("submitted_at") or ""),
            "state": str(row.get("state") or ""),
            "commit": {"oid": str(row.get("commit_id") or "")},
            "url": str(row.get("html_url") or ""),
        }
        for row in rows
    ]


def rest_hydrate_reviews(pr: dict[str, Any], repo: str, number: int) -> None:
    """Replace `pr["reviews"]` with the fully-typed REST list, in place, and
    drop the stale `pr["latestReviews"]` `gh pr view --json` carried.

    `gh pr view --json reviews,latestReviews` (`view_pr`'s `VIEW_FIELDS`)
    returns each review's `author` as `{login}` only -- no `__typename`, no
    `is_bot`, and a bot's login without its `[bot]` suffix (verified live:
    GraphQL's own `latestReviews.nodes.author` reports `__typename: "Bot"`
    for the same actor, so this is a `gh` CLI JSON-field limitation, not a
    GraphQL one). `fetch_pull_request_reviews` (REST) attaches proper typing
    via `normalized_rest_author`, so every current classification caller
    already overwrites `reviews` with it -- but `latestReviews` was left
    behind untouched. `collect_feedback`'s `latest_reviews_by_author` merges
    both collections, so the untyped `latestReviews` entry for the same bot
    actor keyed under a different (suffix-less) login and was not deduped
    against the correctly-typed `reviews` entry, surfacing as a spurious
    "new human feedback" line (#683). Dropping `latestReviews` here is safe:
    the REST `reviews` list is complete and paginated, so
    `latest_reviews_by_author` already derives the latest review per author
    from it alone.

    When the bundle already came from REST (`_graphql_available` False), its
    `reviews` list IS this function's output: `rest_view_pr` builds it with the
    same `fetch_pull_request_reviews` call, to derive `reviewDecision`. Fetching
    it again would repeat an identical paginated request per PR per pass, so
    the drop of `latestReviews` still runs and the refetch does not.
    """
    from_rest = pr.get("_graphql_available") is False
    if not (from_rest and is_json_array(pr.get("reviews"))):
        pr["reviews"] = fetch_pull_request_reviews(repo, number)
    pr.pop("latestReviews", None)


def fetch_pull_request_review_comments(repo: str, number: int) -> list[dict[str, Any]]:
    return _transport.fetch_paginated_api(
        f"repos/{repo}/pulls/{number}/comments?per_page=100",
        f"{repo}#{number} review comments",
    )


_REVIEW_COMMENT_KEYS = frozenset(
    {"body", "path", "url", "createdAt", "updatedAt", "databaseId"}
)


def _parse_review_thread(
    thread: Any, *, repo: str, number: int, include_resolved: bool
) -> dict[str, Any] | None:
    if (
        not is_json_object(thread)
        or not isinstance(thread.get("id"), str)
        or not isinstance(thread.get("isResolved"), bool)
        or not isinstance(thread.get("isOutdated"), bool)
        or not (
            thread.get("resolvedBy") is None or is_json_object(thread["resolvedBy"])
        )
    ):
        raise RuntimeError(f"Malformed review thread for {repo}#{number}")
    if thread["isResolved"] and not include_resolved:
        return None
    comment_connection = json_object(thread.get("comments"))
    comment_page_info = comment_connection.get("pageInfo")
    comment_nodes = comment_connection.get("nodes")
    total_count = comment_connection.get("totalCount")
    if (
        not is_json_object(comment_page_info)
        or not isinstance(comment_page_info.get("hasNextPage"), bool)
        or not is_json_array(comment_nodes)
        or not isinstance(total_count, int)
    ):
        raise RuntimeError(
            f"Malformed comments connection in review thread {thread['id']}"
        )
    comments: list[dict[str, Any]] = []
    for comment in comment_nodes:
        if not is_json_object(comment):
            raise RuntimeError(f"Malformed comment in review thread {thread['id']}")
        author = comment.get("author")
        if author is not None and not is_json_object(author):
            raise RuntimeError(
                f"Malformed comment author in review thread {thread['id']}"
            )
        if not _REVIEW_COMMENT_KEYS.issubset(comment):
            raise RuntimeError(f"Incomplete comment in review thread {thread['id']}")
        comments.append(dict(comment))
    return {
        "id": thread["id"],
        "isResolved": thread["isResolved"],
        "isOutdated": thread["isOutdated"],
        "resolvedBy": thread.get("resolvedBy"),
        "originalStartLine": thread.get("originalStartLine"),
        "originalLine": thread.get("originalLine"),
        "comments": comments,
        "comments_total_count": total_count,
        "comments_truncated": bool(comment_page_info["hasNextPage"]),
    }


def fetch_review_threads(
    repo: str,
    number: int,
    *,
    include_resolved: bool = False,
    comments_first: int = 100,
    projection: Callable[[dict[str, Any]], Any] | None = None,
) -> list[Any]:
    """The single GraphQL reviewThreads paginator behind every consumer.

    Pages the thread connection with fail-closed pageInfo validation: any
    malformed node, connection, or cursor raises, because an undisclosed page
    could hide an unresolved thread. Comment-connection size is the deliberate
    exception -- a thread with more than `comments_first` comments is returned
    truncated with `comments_truncated` True, and a zero-comment thread is
    returned with an empty list, so one oversized or degenerate thread can
    never fail the whole snapshot. Callers that need every comment (or an
    exact count) consult `comments_truncated`/`comments_total_count` instead
    of trusting `comments` to be complete.

    Raises `GraphQLUnavailableError` where the session is not served GraphQL.
    Thread RESOLUTION has no REST equivalent, and an empty list would read as
    "zero unresolved threads" -- a false-clean signal on the exact input the
    merge gate keys on -- so the refusal is raised as itself and every caller
    fails closed on it. Callers that need only the comments, not their
    resolution state, re-source those over REST
    (`fetch_unresolved_review_comments`).

    Each thread record carries: `id`, `isResolved`, `isOutdated`, `resolvedBy`
    ({__typename login}, or None when open or the resolver is unknown),
    `originalStartLine` and `originalLine` (the commented range), `comments`
    (each with author{__typename login}, body, path, url, createdAt, updatedAt,
    databaseId, lastEditedAt, editor{__typename login}, diffHunk,
    originalCommit{oid}), `comments_total_count`, and `comments_truncated`. Resolved
    threads are dropped unless `include_resolved`. `projection` maps each
    record to the caller's shape inside the loop.
    """
    if isinstance(comments_first, bool) or not 1 <= comments_first <= 100:
        raise ValueError("comments_first must be an integer between 1 and 100")
    owner, name = repo.split("/", 1)
    query = (
        "query($o:String!,$r:String!,$n:Int!,$cursor:String){"
        "repository(owner:$o,name:$r){pullRequest(number:$n){"
        "reviewThreads(first:100,after:$cursor){pageInfo{hasNextPage endCursor} "
        "nodes{id isResolved isOutdated resolvedBy{__typename login} "
        "originalStartLine originalLine "
        f"comments(first:{comments_first})"
        "{totalCount pageInfo{hasNextPage} "
        "nodes{author{__typename login} body path url createdAt updatedAt databaseId "
        "lastEditedAt editor{__typename login} "
        "diffHunk originalCommit{oid}}}}}}}}"
    )
    threads: list[Any] = []
    cursor: str | None = None
    while True:
        args = [
            "api",
            "graphql",
            "-f",
            f"query={query}",
            "-F",
            f"o={owner}",
            "-F",
            f"r={name}",
            "-F",
            f"n={number}",
        ]
        if cursor:
            args.extend(["-F", f"cursor={cursor}"])
        data = _transport.gh_json_graphql(args, label=f"{repo}#{number} review threads")
        if not is_json_object(data) or data.get("errors"):
            raise RuntimeError(f"Incomplete review-thread response for {repo}#{number}")
        connection = dig(data, "data", "repository", "pullRequest", "reviewThreads")
        if not is_json_object(connection):
            raise RuntimeError(f"Missing review-thread connection for {repo}#{number}")
        nodes = connection.get("nodes")
        page_info = connection.get("pageInfo")
        if not is_json_array(nodes) or not is_json_object(page_info):
            raise RuntimeError(
                f"Malformed review-thread connection for {repo}#{number}"
            )
        has_next_page = page_info.get("hasNextPage")
        if not isinstance(has_next_page, bool):
            raise RuntimeError(f"Malformed review-thread page info for {repo}#{number}")
        for thread in nodes:
            record = _parse_review_thread(
                thread, repo=repo, number=number, include_resolved=include_resolved
            )
            if record is not None:
                threads.append(projection(record) if projection is not None else record)
        if not has_next_page:
            break
        cursor = str(page_info.get("endCursor") or "")
        if not cursor:
            raise RuntimeError(f"Missing review-thread cursor for {repo}#{number}")
    return threads


__all__ = (
    "_REVIEW_COMMENT_KEYS",
    "_candidate_commits",
    "_candidate_key",
    "_candidate_totals",
    "candidate_reads",
    "fetch_issue_comments",
    "fetch_pull_request_commits",
    "fetch_pull_request_review_comments",
    "fetch_pull_request_reviews",
    "fetch_review_threads",
    "normalized_rest_author",
    "pull_request_commits_once",
    "record_pull_request_total",
    "rest_hydrate_reviews",
)
