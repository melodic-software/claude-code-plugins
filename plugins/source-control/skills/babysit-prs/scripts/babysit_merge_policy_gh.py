"""GitHub API transport, time formatting, permission, and PR/branch read helpers."""

from __future__ import annotations

import json
import os
import re
import time
from collections.abc import Callable, Collection, Iterable, Mapping
from datetime import UTC, datetime
from functools import partial
from pathlib import Path
from typing import Any

import babysit_merge_policy_carry as _carry
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_notices as _notices
import babysit_merge_policy_types as _types
import babysit_run_cache as run_cache
from babysit_gh_pulls import is_owner_repo_pair
from babysit_gh_reviews import pull_request_commits_once, record_pull_request_total
from babysit_gh_seam import gh_http_status, gh_timeout_seconds, single_attempt
from babysit_gh_transport import (
    flatten_paginated_items,
    gh_api_with_headers,
    gh_capture,
)
from babysit_merge_policy_models import PipelineConfig
from babysit_util import (
    dig,
    is_json_array,
    is_json_object,
    json_object,
    run_command,
)


def _split_repo(repo: str) -> tuple[str, str]:
    owner, _, name = repo.partition("/")
    if not is_owner_repo_pair(owner, name):
        raise _types.PolicyReadError(f"not an owner/repo pair: {repo!r}")
    return owner, name


def _get(endpoint: str, env: Mapping[str, str] | None = None) -> tuple[int | None, Any]:
    """(status, payload): 200 and the JSON on success; on failure the status gh
    reported, or None when it named none. `env` overrides gh's environment."""
    return _gh_api(["api", endpoint], env)


def _get_pages(
    endpoint: str, env: Mapping[str, str] | None = None
) -> tuple[int | None, Any]:
    """`_get` of the activity `endpoint` page by page, one payload entry per
    page (merge-holds.mjs `branchActivity`): the API ignores `page`, so each
    next page is `endpoint` plus the `after` cursor of the answer's Link
    rel="next", as the link spells it; a short page, or one that is no list,
    ends the read. A failed read on any page gives its status and None. A full
    page with no next link, a next link with no new cursor, or a full
    ACTIVITY_PAGES-th page raises with no further read. The pages share the
    one timeout a single call gets."""
    deadline = time.monotonic() + gh_timeout_seconds()
    pages: list[Any] = []
    cursors: set[str] = set()
    path = endpoint
    while len(cursors) < _notices.ACTIVITY_PAGES:
        left = deadline - time.monotonic()
        if left <= 0:
            return None, None
        try:
            proc, headers = gh_api_with_headers(
                ["api", path], timeout_seconds=left, env_overrides=env
            )
        except (RuntimeError, ValueError, OSError):
            return None, None
        if proc.returncode != 0:
            return gh_http_status(proc.stderr or ""), None
        try:
            page = json.loads(proc.stdout) if proc.stdout.strip() else None
        except ValueError:
            return None, None
        pages.append(page)
        if not is_json_array(page) or len(page) < 100:
            return 200, pages
        following = re.search(r'<([^>]*)>;\s*rel="next"', headers.get("link", ""))
        if following is None:
            raise _types.PolicyReadError(
                "the branch's push history has a full page with no next link"
            )
        after = re.search(r"[?&]after=([^&#]+)", following[1])
        if after is None or after[1] in cursors:
            raise _types.PolicyReadError("the branch's push history names no new page")
        cursors.add(after[1])
        path = f"{endpoint}&after={after[1]}"
    raise _types.PolicyReadError(
        f"the branch's push history runs past {_notices.ACTIVITY_PAGES} pages"
    )


def _gh_api(args: list[str], env: Mapping[str, str] | None) -> tuple[int | None, Any]:
    try:
        proc = gh_capture(args, env_overrides=env)
    except (RuntimeError, ValueError, OSError):
        return None, None
    if proc.returncode != 0:
        return gh_http_status(proc.stderr or ""), None
    try:
        return 200, json.loads(proc.stdout) if proc.stdout.strip() else None
    except ValueError:
        return None, None


def _paginated(
    endpoint: str,
    label: str,
    items_key: str | None = None,
    env: Mapping[str, str] | None = None,
) -> list[dict[str, Any]]:
    try:
        proc = gh_capture(
            ["api", endpoint, "--paginate", "--slurp"],
            env_overrides=env,
        )
    except (RuntimeError, ValueError, OSError) as exc:
        raise _types.PolicyReadError(f"{label}: {exc}") from exc
    if proc.returncode != 0:
        raise _types.PolicyReadError(
            f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
        )
    try:
        return flatten_paginated_items(
            json.loads(proc.stdout), label, items_key=items_key
        )
    except (ValueError, RuntimeError) as exc:
        raise _types.PolicyReadError(f"{label}: {exc}") from exc


def _pull_files(owner: str, name: str, number: Any) -> list[dict[str, Any]]:
    return _paginated(
        f"repos/{owner}/{name}/pulls/{number}/files?per_page=100", f"#{number} files"
    )


def _both_sides(entries: Iterable[Mapping[str, Any]]) -> set[str]:
    """Every path the file entries name, either side of a rename."""
    return {
        path
        for entry in entries
        for path in (entry.get("filename"), entry.get("previous_filename"))
        if isinstance(path, str) and path
    }


def names_nothing(text: Any, field: str) -> bool:
    """Whether a GraphQL answer says only that `repository.<field>` names
    nothing: null there, and every error a NOT_FOUND at that path, as GitHub
    answers `issueOrPullRequest` for a number that is no issue or pull
    request (a `Refs: #<n>` typo). gh exits nonzero on it."""
    try:
        payload = json.loads(text or "")
    except ValueError:
        return False
    if not is_json_object(payload):
        return False
    repository = json_object(payload.get("data")).get("repository")
    errors = payload.get("errors")
    return (
        is_json_object(repository)
        and field in repository
        and repository[field] is None
        and is_json_array(errors)
        and bool(errors)
        and all(
            is_json_object(e)
            and e.get("type") == "NOT_FOUND"
            and e.get("path") == ["repository", field]
            for e in errors
        )
    )


def _graphql(
    query: str, label: str, missing: str | None = None, **variables: str | int | None
) -> dict[str, Any]:
    """The query's data. A NOT_FOUND for `repository.<missing>` alone
    (`names_nothing`) reads as `missing` an empty object, so a null there
    without that error stays apart; any other error raises."""
    args = ["api", "graphql", "-f", f"query={query}"]
    for name, value in variables.items():
        if value is not None:
            args += ["-F" if isinstance(value, int) else "-f", f"{name}={value}"]
    try:
        proc = gh_capture(args)
    except (RuntimeError, ValueError, OSError) as exc:
        raise _types.PolicyReadError(f"{label}: {exc}") from exc
    if missing and names_nothing(proc.stdout, missing):
        return {"repository": {missing: {}}}
    if proc.returncode != 0:
        raise _types.PolicyReadError(
            f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
        )
    try:
        payload = json.loads(proc.stdout)
    except ValueError as exc:
        raise _types.PolicyReadError(f"{label}: {exc}") from exc
    if (
        not is_json_object(payload)
        or payload.get("errors")
        or not is_json_object(payload.get("data"))
    ):
        raise _types.PolicyReadError(f"{label}: the response carried no data")
    return payload["data"]


def _login_key(login: Any) -> str:
    """A login compared across REST (`app[bot]`) and GraphQL (`app`) spellings."""
    return str(login or "").strip().casefold().removesuffix("[bot]")


def _time(value: Any) -> datetime:
    """A timestamp with an offset; anything else, a naive one included, raises
    `PolicyReadError` rather than a comparison `TypeError` later."""
    try:
        parsed = datetime.fromisoformat(str(value))
    except ValueError as exc:
        raise _types.PolicyReadError(f"not a timestamp: {value!r}") from exc
    if parsed.utcoffset() is None:
        raise _types.PolicyReadError(f"a timestamp without an offset: {value!r}")
    return parsed


def _stamp(moment: datetime) -> str:
    """`moment` to the second in UTC, as a `created=` qualifier names it."""
    return moment.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def _has_next_page(info: dict[str, Any], label: str) -> bool:
    """`pageInfo.hasNextPage`, which must be a boolean: only False ends a read."""
    more = info.get("hasNextPage")
    if not isinstance(more, bool):
        raise _types.PolicyReadError(f"{label}: a page without a boolean hasNextPage")
    return more


def _rest_actor(actor: Any) -> dict[str, Any] | None:
    actor = json_object(actor)
    if not actor:
        return None
    return {"__typename": actor.get("type"), "login": actor.get("login")}


Permission = Callable[[str], str | None]


def permission_reader(repo: str) -> Permission:
    """A cached reader of a login's repository permission (`admin`, `write`, ...).
    A permission read in the last `run_cache.MAX_AGE` by another gate process
    of the run is reused; a failed read is never shared. Each answer notes
    when it was read (`run_cache.note`)."""
    owner, name = _split_repo(repo)
    cache: dict[str, tuple[str | None, datetime]] = {}

    def read(login: str) -> str | None:
        if login not in cache:
            key = f"{owner}/{name}|{login.casefold()}"
            shared = run_cache.get_dated("permission", key, run_cache.MAX_AGE)
            if shared is not None and isinstance(shared[0], str):
                cache[login] = shared
            else:
                at = run_cache.now()
                status, payload = _get(
                    f"repos/{owner}/{name}/collaborators/{login}/permission"
                )
                value = (
                    payload.get("permission")
                    if status == 200 and is_json_object(payload)
                    else None
                )
                cache[login] = (value if isinstance(value, str) else None, at)
                if isinstance(value, str):
                    run_cache.put("permission", key, value, at)
        value, at = cache[login]
        run_cache.note(at)
        return value

    return read


def is_human(
    actor: Any,
    *,
    repo: str,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> bool:
    """An actor whose GraphQL `__typename` is `User`, whose login is not the
    agent identity (in either spelling), not a self-login, not `github-actions`
    and not a `[bot]` login, and who has write or admin permission. A null actor,
    or a permission that cannot be read, is non-human.

    `self_logins` must name only lane or bot self identities, never the
    operator's personal login: each one listed is treated as non-human."""
    if not is_json_object(actor) or actor.get("__typename") != "User":
        return False
    login = actor.get("login")
    if not isinstance(login, str) or not _types.USER_LOGIN_RE.fullmatch(login):
        return False
    excluded = _types.AUTOMATION_LOGINS | {_login_key(s) for s in self_logins}
    if agent_identity:
        excluded |= {_login_key(agent_identity)}
    if _login_key(login) in excluded:
        return False
    try:
        return (permission or permission_reader(repo))(
            login
        ) in _types.WRITE_PERMISSIONS
    except _types.PolicyReadError:
        return False


def human_reader(
    repo: str,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> Callable[[Any], bool]:
    """`is_human` of an actor in `repo`, every call sharing one permission
    reader."""
    return partial(
        is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or permission_reader(repo),
    )


DEFAULT_BRANCH_SECTION = "default-branch"


SHARED_DEFAULT_BRANCHES: set[str] = set()


DEFAULT_BRANCH_ENV = "BABYSIT_DEFAULT_BRANCH"


def _default_branch(repo: str, *, shared: bool = False) -> str:
    """The default branch's name. `shared` takes one another gate process of
    the run read within `run_cache.MAX_AGE`; every read is saved for them, a
    failed one never. `DEFAULT_BRANCH_ENV` answers for the run's own
    repository without a read and is not saved."""
    cached = (
        run_cache.get(DEFAULT_BRANCH_SECTION, repo, run_cache.MAX_AGE)
        if shared
        else None
    )
    if isinstance(cached, str) and cached:
        SHARED_DEFAULT_BRANCHES.add(repo)
        return cached
    event = os.environ.get(DEFAULT_BRANCH_ENV, "")
    if (
        os.environ.get("GITHUB_REPOSITORY", "").casefold() == repo.casefold()
        and re.fullmatch(r"[A-Za-z0-9._/-]+", event)
        and not event.startswith("-")
        and ".." not in event
    ):
        return event
    owner, name = _split_repo(repo)
    status, payload = _get(f"repos/{owner}/{name}")
    branch = (
        payload.get("default_branch")
        if status == 200 and is_json_object(payload)
        else None
    )
    if not isinstance(branch, str) or not branch:
        raise _types.PolicyReadError(f"{repo}: the default branch could not be read")
    run_cache.put(DEFAULT_BRANCH_SECTION, repo, branch)
    return branch


def _default_branch_head(repo: str, branch: str | None = None) -> tuple[str, str]:
    """The default branch's name (`branch` when already read) and its head
    SHA, read by its full ref (`base_tip`)."""
    owner, name = _split_repo(repo)
    branch = branch or _default_branch(repo)
    try:
        return branch, _carry.base_tip(owner, name, branch)
    except _types.PolicyReadError:
        raise _types.PolicyReadError(
            f"{repo}: the head of {branch} could not be read"
        ) from None


MAX_IN_FLIGHT_SECTION = "max-in-flight"


def _run_max_in_flight(
    repo: str,
    branch: str,
    head: str | None,
    base: PipelineConfig,
    *,
    shared: bool = True,
) -> tuple[int, str]:
    """`merge.max-in-flight` and where it was read. It caps the one merge
    queue, so every candidate reads it at the head of `branch` (the default
    branch; `head` when already read), not at its own base. `shared` reads
    and saves it once per cache window (`run_cache.MAX_AGE`) for the run's
    gate processes, never saving a failed read; a failed read falls back to
    `base`'s value."""
    cached = (
        run_cache.get(MAX_IN_FLIGHT_SECTION, repo, run_cache.MAX_AGE)
        if shared
        else None
    )
    if type(cached) is int and cached >= 1:
        return cached, "default-branch"
    owner, name = _split_repo(repo)
    try:
        if head is None:
            head = _carry.base_tip(owner, name, branch)
        config = (
            base
            if head == base.base_sha
            else _config_read.read_config_at(
                repo,
                head,
                lambda path, sha: (
                    _config_read._file_at(owner, name, path, sha)
                    if path == _types.CONFIG_PATH
                    else None
                ),
            )
        )
    except _types.PolicyReadError:
        return base.max_in_flight, "base"
    if config.error:
        return base.max_in_flight, "base"
    if shared:
        run_cache.put(MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config.max_in_flight, "default-branch"


def pull_request(repo: str, number: int) -> dict[str, Any]:
    """The pull request's REST record, with a base and head SHA that are full
    commit ids."""
    owner, name = _split_repo(repo)
    status, payload = _get(f"repos/{owner}/{name}/pulls/{number}")
    pr = json_object(payload) if status == 200 else {}
    if not _pull_request_shaped(pr):
        raise _types.PolicyReadError(f"#{number} could not be read (status {status})")
    record_pull_request_total(repo, number, pr["head"]["sha"], pr.get("commits"))
    return pr


def _pull_request_shaped(pr: dict[str, Any]) -> bool:
    """Whether `pr` has a base and head SHA that are full commit ids and refs."""
    base, head = json_object(pr.get("base")), json_object(pr.get("head"))
    return bool(
        _types.SHA_RE.fullmatch(str(base.get("sha")))
        and _types.SHA_RE.fullmatch(str(head.get("sha")))
        and isinstance(base.get("ref"), str)
        and isinstance(head.get("ref"), str)
    )


def cached_pull_request(
    path: str | None, repo: str, number: int, head: str
) -> dict[str, Any] | None:
    """`pull_request`'s record from the file at `path`, which the caller read
    in this run, when it is `repo`'s #`number` at `head`; None for anything
    else (no path, an unreadable or other record), so the caller reads live."""
    if not path:
        return None
    try:
        pr = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not is_json_object(pr) or not _pull_request_shaped(pr):
        return None
    full = dig(pr, "base", "repo", "full_name")
    if (
        type(pr.get("number")) is not int
        or pr["number"] != number
        or pr["head"]["sha"] != head
        or not isinstance(full, str)
        or full.casefold() != repo.casefold()
    ):
        return None
    record_pull_request_total(repo, number, head, pr.get("commits"))
    return pr


__all__ = (
    "DEFAULT_BRANCH_ENV",
    "DEFAULT_BRANCH_SECTION",
    "MAX_IN_FLIGHT_SECTION",
    "SHARED_DEFAULT_BRANCHES",
    "Permission",
    "_both_sides",
    "_default_branch",
    "_default_branch_head",
    "_get",
    "_get_pages",
    "_gh_api",
    "_graphql",
    "_has_next_page",
    "_login_key",
    "_paginated",
    "_pull_files",
    "_pull_request_shaped",
    "_rest_actor",
    "_run_max_in_flight",
    "_split_repo",
    "_stamp",
    "_time",
    "cached_pull_request",
    "flatten_paginated_items",
    "gh_api_with_headers",
    "gh_capture",
    "gh_http_status",
    "gh_timeout_seconds",
    "human_reader",
    "is_human",
    "is_owner_repo_pair",
    "names_nothing",
    "permission_reader",
    "pull_request",
    "pull_request_commits_once",
    "record_pull_request_total",
    "run_command",
    "single_attempt",
)
