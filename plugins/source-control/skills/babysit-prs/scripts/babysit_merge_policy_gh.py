from __future__ import annotations

import json
import os
import re
import time
from collections.abc import Callable, Collection, Iterable, Mapping
from datetime import UTC, datetime
from functools import partial
from pathlib import Path
from typing import Any, cast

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
    return _gh_api(["api", endpoint], env)


def _get_pages(
    endpoint: str, env: Mapping[str, str] | None = None
) -> tuple[int | None, Any]:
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
    return {
        path
        for entry in entries
        for path in (entry.get("filename"), entry.get("previous_filename"))
        if isinstance(path, str) and path
    }


def names_nothing(text: Any, field: str) -> bool:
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
    return str(login or "").strip().casefold().removesuffix("[bot]")


def _time(value: Any) -> datetime:
    try:
        parsed = datetime.fromisoformat(str(value))
    except ValueError as exc:
        raise _types.PolicyReadError(f"not a timestamp: {value!r}") from exc
    if parsed.utcoffset() is None:
        raise _types.PolicyReadError(f"a timestamp without an offset: {value!r}")
    return parsed


def _stamp(moment: datetime) -> str:
    return moment.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def _has_next_page(info: dict[str, Any], label: str) -> bool:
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

_UNSET = object()


class _PermissionReader:
    def __init__(
        self,
        repo: str,
        trusted_humans: Collection[int] | object | None = _UNSET,
    ) -> None:
        self._repo = repo
        self._owner, self._name = _split_repo(repo)
        self._cache: dict[str, tuple[str | None, datetime]] = {}
        self._user_ids: dict[str, int | None] = {}
        self._org_members: dict[str, bool] = {}
        self._trusted_humans = trusted_humans

    def __call__(self, login: str) -> str | None:
        if login not in self._cache:
            key = f"{self._owner}/{self._name}|{login.casefold()}"
            shared = run_cache.get_dated("permission", key, run_cache.MAX_AGE)
            if shared is not None and isinstance(shared[0], str):
                self._cache[login] = shared
            else:
                at = run_cache.now()
                status, payload = _get(
                    f"repos/{self._owner}/{self._name}/collaborators/{login}/permission"
                )
                value = (
                    payload.get("permission")
                    if status == 200 and is_json_object(payload)
                    else None
                )
                user_obj = (
                    json_object(payload.get("user"))
                    if status == 200 and is_json_object(payload)
                    else {}
                )
                uid = user_obj.get("id")
                if type(uid) is int and uid > 0:
                    self._user_ids[login] = uid
                    run_cache.put("user-id", login.casefold(), uid, at)
                self._cache[login] = (value if isinstance(value, str) else None, at)
                if isinstance(value, str):
                    run_cache.put("permission", key, value, at)
        value, at = self._cache[login]
        run_cache.note(at)
        return value

    def user_id(self, login: str) -> int | None:
        if login not in self._user_ids:
            cached = run_cache.get("user-id", login.casefold(), run_cache.MAX_AGE)
            if type(cached) is int and cached > 0:
                self._user_ids[login] = cached
            else:
                status, payload = _get(f"users/{login}")
                uid = (
                    payload.get("id")
                    if status == 200 and is_json_object(payload)
                    else None
                )
                resolved = uid if type(uid) is int and uid > 0 else None
                self._user_ids[login] = resolved
                if resolved is not None:
                    run_cache.put("user-id", login.casefold(), resolved)
        return self._user_ids[login]

    def trusted_humans(self) -> Collection[int] | None:
        if self._trusted_humans is _UNSET:
            import babysit_merge_policy_standards as _standards

            self._trusted_humans = _standards.trusted_human_policy(self._repo)
        return cast(Collection[int] | None, self._trusted_humans)

    def org_member(self, login: str) -> bool:
        if login not in self._org_members:
            status, payload = _get(f"orgs/{self._owner}/members/{login}")
            self._org_members[login] = status == 200 and payload is None
        return self._org_members[login]


def permission_reader(repo: str) -> Permission:
    return _PermissionReader(repo)


def _positive_int(value: Any) -> int | None:
    return value if type(value) is int and value > 0 else None


def _actor_user_id(
    actor: Mapping[str, Any], login: str, perm: Permission
) -> int | None:
    uid = _positive_int(actor.get("databaseId")) or _positive_int(actor.get("id"))
    if uid is not None:
        return uid
    reader = getattr(perm, "user_id", None)
    if callable(reader):
        return _positive_int(reader(login))
    return None


def _trusted_humans_for(perm: Permission) -> Collection[int] | None:
    reader = getattr(perm, "trusted_humans", None)
    if callable(reader):
        return cast(Collection[int] | None, reader())
    return None


def _is_org_member(actor: Mapping[str, Any], login: str, perm: Permission) -> bool:
    assoc = actor.get("authorAssociation") or actor.get("author_association")
    if assoc in ("OWNER", "MEMBER"):
        return True
    checker = getattr(perm, "org_member", None)
    return bool(checker(login)) if callable(checker) else False


def is_trusted_writer(actor: Mapping[str, Any], login: str, perm: Permission) -> bool:
    listed = _trusted_humans_for(perm)
    if listed is None:
        return True
    uid = _actor_user_id(actor, login, perm)
    if uid is not None and uid in listed:
        return True
    return _is_org_member(actor, login, perm)


def is_human(
    actor: Any,
    *,
    repo: str,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> bool:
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
    perm = permission or permission_reader(repo)
    try:
        if perm(login) not in _types.WRITE_PERMISSIONS:
            return False
        return is_trusted_writer(actor, login, perm)
    except _types.PolicyReadError:
        return False


def human_reader(
    repo: str,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> Callable[[Any], bool]:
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
                    if path in _types.CONFIG_PATHS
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
    owner, name = _split_repo(repo)
    status, payload = _get(f"repos/{owner}/{name}/pulls/{number}")
    pr = json_object(payload) if status == 200 else {}
    if not _pull_request_shaped(pr):
        raise _types.PolicyReadError(f"#{number} could not be read (status {status})")
    record_pull_request_total(repo, number, pr["head"]["sha"], pr.get("commits"))
    return pr


def _pull_request_shaped(pr: dict[str, Any]) -> bool:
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
    "is_trusted_writer",
    "names_nothing",
    "permission_reader",
    "pull_request",
    "pull_request_commits_once",
    "record_pull_request_total",
    "run_command",
    "single_attempt",
)
