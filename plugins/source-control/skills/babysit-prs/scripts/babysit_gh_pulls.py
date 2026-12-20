"""GitHub repository parsing, author resolution, and pull-request discovery."""

from __future__ import annotations

import re
from collections.abc import Iterable
from typing import Any
from urllib.parse import unquote, urlparse

import babysit_gh_transport as _transport
from babysit_gh_seam import gh_http_status, is_graphql_unavailable
from babysit_util import dig, is_json_object, json_array, json_object

REPOSITORY_LIST_LIMIT = 1001
SEARCH_FIELDS = "number,repository,url,title,updatedAt,isDraft"
RECONCILE_FIELDS = "number,url,title,updatedAt,isDraft"
GITHUB_OWNER_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]*$")
GITHUB_REPOSITORY_RE = re.compile(r"^[A-Za-z0-9._-]+$")


def is_owner_repo_pair(owner: str, repo: str) -> bool:
    """Whether `owner`/`repo` are both well-formed GitHub path segments.

    The one place the segment rules live. The PR-reference and scope-key parsers
    below, and both call sites in `babysit_resolve_thread.py`, all route through
    here, so none of the four can drift apart on what it accepts. `.` and `..`
    match `GITHUB_REPOSITORY_RE` but are path traversal, never a repository.
    """
    return bool(
        GITHUB_OWNER_RE.fullmatch(owner)
        and GITHUB_REPOSITORY_RE.fullmatch(repo)
        and repo not in {".", ".."}
    )


def parse_repo_number(value: str) -> tuple[str, int]:
    value = value.strip()
    owner = repo = number = ""
    parsed = urlparse(value)
    if parsed.scheme or parsed.netloc:
        parts = [unquote(part) for part in parsed.path.strip("/").split("/")]
        if (
            parsed.scheme.casefold() == "https"
            and parsed.hostname
            and parsed.hostname.casefold() == "github.com"
            and parsed.username is None
            and parsed.password is None
            and parsed.port is None
            and len(parts) == 4
            and parts[2].casefold() == "pull"
        ):
            owner, repo, number = parts[0], parts[1], parts[3]
    else:
        short_match = re.fullmatch(r"([^/\\#\s]+)/([^/\\#\s]+)#(\d+)", value)
        if short_match:
            owner, repo, number = short_match.groups()
    if is_owner_repo_pair(owner, repo) and number.isdigit():
        return f"{owner}/{repo}".casefold(), int(number)
    raise ValueError(f"Expected PR URL or owner/repo#number, got: {value}")


def parse_repo(value: str) -> str:
    """Validate and normalize an `owner/repo` scope key (no PR number)."""
    match = re.fullmatch(r"([^/\\#\s]+)/([^/\\#\s]+)", value.strip())
    if not match or not is_owner_repo_pair(match.group(1), match.group(2)):
        raise ValueError(f"Expected owner/repo, got: {value}")
    return f"{match.group(1)}/{match.group(2)}".casefold()


def rest_list_repos_for_owner(owner: str) -> list[str]:
    """`gh repo list` rebuilt from REST, for a session whose GraphQL calls are refused.

    `gh repo list --json` is a GraphQL `RepositoryList` query, so it 403s
    alongside `gh pr view` and takes owner-mode discovery with it. REST spells
    the same listing two ways and nothing upstream knows which kind of account
    an owner is, so the organization endpoint is tried first and its 404 -- the
    answer for a user account -- falls through to the user endpoint. Any other
    failure is re-raised: a listing that failed for another reason must not
    read as an owner with no repositories.

    Pagination walks every page, so unlike the GraphQL path there is no result
    cap to detect and no truncation to warn about.
    """
    if not GITHUB_OWNER_RE.fullmatch(owner):
        raise ValueError(f"Expected a GitHub owner, got: {owner}")
    try:
        rows = _transport.fetch_paginated_api(
            f"orgs/{owner}/repos?per_page=100", f"{owner} repositories"
        )
    except RuntimeError as exc:
        if gh_http_status(str(exc)) != 404:
            raise
        rows = _transport.fetch_paginated_api(
            f"users/{owner}/repos?per_page=100", f"{owner} repositories"
        )
    names = (str(row.get("full_name") or "").strip().casefold() for row in rows)
    return [name for name in names if name]


def list_repos_for_owner(owner: str) -> list[str]:
    try:
        text = _transport.run_gh(
            [
                "repo",
                "list",
                owner,
                "--limit",
                str(REPOSITORY_LIST_LIMIT),
                "--json",
                "nameWithOwner",
                "--jq",
                ".[].nameWithOwner",
            ]
        )
    except RuntimeError as exc:
        if not is_graphql_unavailable(exc):
            raise
        return rest_list_repos_for_owner(owner)
    repos = [line.strip().casefold() for line in text.splitlines() if line.strip()]
    if len(repos) >= REPOSITORY_LIST_LIMIT:
        raise RuntimeError(
            f"repository result limit {REPOSITORY_LIST_LIMIT} reached for {owner}; "
            "queue may be incomplete"
        )
    return repos


def resolve_author(author: str | None) -> str | None:
    """Resolve an author filter to a concrete login. '@me' -> authenticated user.

    Resolving '@me' up front keeps the scope gate deterministic and identical
    across `gh search prs` and `gh pr list`, which differ in how they treat the
    '@me' token.
    """
    if not author:
        return None
    if author != "@me":
        return author
    login = _transport.run_gh(["api", "user", "--jq", ".login"]).strip()
    if not login:
        raise RuntimeError("could not resolve '@me': gh returned no login")
    return login


def resolve_authors(value: str | None) -> list[str]:
    """Resolve a comma-separated author filter to concrete logins.

    `self_logins` is a multi-value key, but `gh`'s `--author` accepts a single
    login: a comma-joined value would match no one, silently dropping owned PRs
    for users with more than one login. Split it, resolve each ('@me' -> the
    authenticated user), and deduplicate case-insensitively (GitHub logins are
    case-insensitive) while preserving order.
    """
    resolved: dict[str, str] = {}
    for part in (value or "").split(","):
        login = resolve_author(part.strip())
        if login:
            resolved.setdefault(login.casefold(), login)
    return list(resolved.values())


def _search_prs_for_owners(
    owners: list[str], limit: int, author: str | None
) -> tuple[dict[str, tuple[str, int]], list[str]]:
    found: dict[str, tuple[str, int]] = {}
    errors: list[str] = []
    per_owner_limit = max(limit, 1)
    for owner in owners:
        try:
            rows = _transport.gh_json(
                [
                    "search",
                    "prs",
                    "--state",
                    "open",
                    "--owner",
                    owner,
                    *(["--author", author] if author else []),
                    "--json",
                    SEARCH_FIELDS,
                    "--limit",
                    str(per_owner_limit),
                ]
            )
        except RuntimeError as exc:
            try:
                owner_has_repos = bool(list_repos_for_owner(owner))
            except RuntimeError:
                owner_has_repos = True
            if not owner_has_repos:
                continue
            errors.append(f"owner search {owner}: {exc}")
            continue
        for row in json_array(rows):
            if not is_json_object(row):
                continue
            repo_obj = json_object(row.get("repository"))
            repo = str(repo_obj.get("nameWithOwner") or "").casefold()
            number = row.get("number")
            if repo and number:
                found[f"{repo}#{number}"] = (repo, int(number))
    return found, errors


def rest_list_prs_for_repo(
    repo: str, per_repo_limit: int, author: str | None
) -> list[dict[str, Any]]:
    """`gh pr list --json` rebuilt from REST, in the shape discovery reads.

    `gh pr list --json` is a GraphQL `PullRequestList` query -- confirmed
    against a restricted session, which answers it with the proxy's GraphQL
    403 that takes out `gh pr view`. Queue discovery is the FIRST
    call in the fleet loop, so without this substitution the loop finds no PRs
    and every REST hydration path downstream is never reached.

    Only the two members discovery actually reads are rebuilt --
    `repository.nameWithOwner` and `number`. The rest of `RECONCILE_FIELDS`
    (`url`, `title`, `updatedAt`, `isDraft`) is read by nobody here: each PR is
    hydrated field for field by `view_pr`, which has its own REST path.

    `--author` filters server-side over GraphQL and `GET /pulls` has no author
    parameter, so the filter is applied here, and truncation to
    `per_repo_limit` happens after it -- keeping the caller's "result limit
    reached" warning meaning exactly what it means on the GraphQL path.
    """
    rows = _transport.fetch_paginated_api(
        f"repos/{repo}/pulls?state=open&per_page=100",
        f"{repo} open pull requests",
    )
    out: list[dict[str, Any]] = []
    for row in rows:
        number = row.get("number")
        if not isinstance(number, int):
            continue
        login = str(json_object(row.get("user")).get("login") or "")
        if author and login.casefold() != author.casefold():
            continue
        base_repo = str(
            json_object(json_object(row.get("base")).get("repo")).get("full_name")
            or repo
        )
        out.append({"number": number, "repository": {"nameWithOwner": base_repo}})
        if len(out) >= per_repo_limit:
            break
    return out


def _list_prs_for_repo(
    repo: str,
    per_repo_limit: int,
    author: str | None,
    found: dict[str, tuple[str, int]],
    errors: list[str],
) -> None:
    try:
        rows = _transport.gh_json(
            [
                "pr",
                "list",
                "-R",
                repo,
                "--state",
                "open",
                *(["--author", author] if author else []),
                "--json",
                RECONCILE_FIELDS,
                "--limit",
                str(per_repo_limit),
            ]
        )
    except RuntimeError as exc:
        if not is_graphql_unavailable(exc):
            errors.append(f"repository reconcile {repo}: {exc}")
            return
        try:
            rows = rest_list_prs_for_repo(repo, per_repo_limit, author)
        except RuntimeError as rest_exc:
            errors.append(f"repository reconcile {repo}: {rest_exc}")
            return
    if len(rows or []) >= per_repo_limit:
        errors.append(
            f"repository reconcile {repo}: result limit {per_repo_limit} reached; "
            "queue may be incomplete"
        )
    for row in json_array(rows):
        if not is_json_object(row):
            continue
        repo_obj = json_object(row.get("repository"))
        repo_name = str(repo_obj.get("nameWithOwner") or repo).casefold()
        number = row.get("number")
        if repo_name and number:
            found[f"{repo_name}#{number}"] = (repo_name, int(number))


def _list_prs_for_owners(
    owners: list[str], limit: int, author: str | None
) -> tuple[dict[str, tuple[str, int]], list[str]]:
    found: dict[str, tuple[str, int]] = {}
    errors: list[str] = []
    per_repo_limit = max(limit, 1)
    for owner in owners:
        try:
            repos = list_repos_for_owner(owner)
        except RuntimeError as exc:
            errors.append(f"repository list {owner}: {exc}")
            continue
        for repo in repos:
            _list_prs_for_repo(repo, per_repo_limit, author, found, errors)
    return found, errors


def discover_prs(
    *,
    owners: Iterable[str] | None = None,
    repos: Iterable[str] | None = None,
    authors: Iterable[str] | None = None,
    limit: int = 1000,
) -> tuple[list[tuple[str, int]], list[str]]:
    """Discover open PRs along exactly one axis: watched owners or explicit repos.

    Owner mode unions two independent strategies so neither's blind spot loses
    a PR: an owner-wide search (tolerates owners with zero repositories, whose
    search qualifier GitHub rejects outright) and a per-repository listing
    sweep (detects when a repository hits the per-repo result limit and flags
    the queue as possibly incomplete). Explicit-repo mode lists just those
    repositories -- the normal shape for one babysit session per repo -- with
    the same limit-reached detection and no owner-wide sweep. Output is always
    sorted and deduplicated by `owner/repo#number`.

    `gh`'s `--author` accepts a single login, so multiple authors are queried
    one at a time and their results unioned; an empty author list discovers
    every author under the axis. Errors are deduplicated across author passes
    since they are keyed by owner/repo, not author.

    Which of the three underlying `gh` commands are GraphQL matters here,
    because discovery runs before any hydration: a queue that cannot be built
    never reaches the REST substitutions downstream. `gh repo list` and
    `gh pr list --json` are GraphQL (`RepositoryList`, `PullRequestList`) and
    each has a REST substitute (`rest_list_repos_for_owner`,
    `rest_list_prs_for_repo`) wired in behind `is_graphql_unavailable`.
    `gh search prs` is NOT: it calls the REST search API (`GET /search/issues`)
    and needs no substitute, so leave it alone.
    """
    owner_list = [owner for owner in (owners or []) if owner]
    repo_list = [repo for repo in (repos or []) if repo]
    if bool(owner_list) == bool(repo_list):
        raise ValueError("discover_prs requires exactly one of owners or repos")
    author_list: list[str | None] = [
        author for author in (authors or []) if author
    ] or [None]
    found: dict[str, tuple[str, int]] = {}
    errors: list[str] = []
    for author in author_list:
        if repo_list:
            for repo in repo_list:
                _list_prs_for_repo(repo, max(limit, 1), author, found, errors)
            continue
        for strategy in (_search_prs_for_owners, _list_prs_for_owners):
            rows, strategy_errors = strategy(owner_list, limit, author)
            found.update(rows)
            errors.extend(strategy_errors)
    return sorted(found.values()), list(dict.fromkeys(errors))


def fetch_pull_request_author(repo: str, number: int) -> str:
    """The PR author's login from `gh pr view --json author`."""
    repo = repo.casefold()
    payload = _transport.gh_json(
        ["pr", "view", str(number), "--repo", repo, "--json", "author"]
    )
    login = dig(payload, "author", "login")
    if not isinstance(login, str) or not login:
        raise RuntimeError(f"Unexpected gh pr view author for {repo}#{number}")
    return login


__all__ = (
    "GITHUB_OWNER_RE",
    "GITHUB_REPOSITORY_RE",
    "RECONCILE_FIELDS",
    "REPOSITORY_LIST_LIMIT",
    "SEARCH_FIELDS",
    "_list_prs_for_owners",
    "_list_prs_for_repo",
    "_search_prs_for_owners",
    "discover_prs",
    "fetch_pull_request_author",
    "is_owner_repo_pair",
    "list_repos_for_owner",
    "parse_repo",
    "parse_repo_number",
    "resolve_author",
    "resolve_authors",
    "rest_list_prs_for_repo",
    "rest_list_repos_for_owner",
)
