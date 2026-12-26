from __future__ import annotations

import json
from collections.abc import Callable, Collection
from dataclasses import dataclass
from typing import Any

import babysit_merge_policy_carry as _carry
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_history as _history
import babysit_merge_policy_types as _types
import babysit_merge_policy_yaml as _yaml
import babysit_repo_config as repo_config
from babysit_util import json_array, json_object

AUTHOR_NOT_OWNER = "author-not-owner"


_TRUSTED_IDS: dict[tuple[str, ...], tuple[tuple[int, ...], tuple[int, ...]]] = {}

_TRUSTED_HUMAN_POLICY: dict[tuple[str, str], frozenset[int] | None] = {}

STANDARDS_CACHES = (
    "_READS_STANDARDS",
    "_STANDARDS_SHA",
    "_STANDARDS_TEXT",
    "_TRUSTED_HUMAN_POLICY",
)


def clear_trusted_human_policy_cache() -> None:
    _TRUSTED_HUMAN_POLICY.clear()


def _parse_trusted_listing(text: str, ref: str) -> tuple[tuple[int, Any, Any], ...]:
    try:
        listing = json_object(json.loads(text or "{}"))
    except ValueError as exc:
        raise _types.PolicyReadError(
            f"{_types.TRUSTED_ACTORS_PATH} at {ref}: {exc}"
        ) from exc
    actors = [json_object(a) for a in json_array(listing.get("actors"))]
    if listing.get("version") != 1 or not all(
        type(a.get("id")) is int and a["id"] > 0 for a in actors
    ):
        raise _types.PolicyReadError(
            f"{_types.TRUSTED_ACTORS_PATH} at {ref} is absent or invalid"
        )
    return tuple((a["id"], a.get("login"), a.get("kind")) for a in actors)


def trusted_human_policy(repo: str, ref: str | None = None) -> frozenset[int] | None:
    try:
        owner, name = _gh.split_repo(repo)
        resolved_ref = ref or _carry.base_tip(owner, name, _gh.default_branch(repo))
    except _types.PolicyReadError:
        return frozenset()
    key = (repo, resolved_ref)
    if key in _TRUSTED_HUMAN_POLICY:
        return _TRUSTED_HUMAN_POLICY[key]
    try:
        source, standards_repo = _standards_keys(
            team_yaml_at(owner, name, resolved_ref)
        )
        if source == "standards":
            text = standards_file(
                _standards_repo(standards_repo), _types.STANDARDS_TRUSTED_ACTORS
            )
            if text is None:
                result: frozenset[int] | None = frozenset()
            else:
                actors = _parse_trusted_listing(text, resolved_ref)
                result = frozenset(i for i, _, kind in actors if kind == "human")
        else:
            text = _config_read._file_at(
                owner, name, _types.TRUSTED_ACTORS_PATH, resolved_ref
            )
            if text is None:
                result = None
            else:
                actors = _parse_trusted_listing(text, resolved_ref)
                result = frozenset(i for i, _, kind in actors if kind == "human")
    except _types.PolicyReadError:
        result = frozenset()
    _TRUSTED_HUMAN_POLICY[key] = result
    return result


def trusted_actors(
    repo: str, ref: str, exclude: Collection[str] = ()
) -> tuple[tuple[int, ...], tuple[int, ...]]:
    key = (repo, ref, *sorted(exclude))
    if key not in _TRUSTED_IDS:
        try:
            actors = trusted_listing(repo, ref)
        except _types.PolicyReadError:
            actors = ()
        humans = tuple(i for i, _, kind in actors if kind == "human")
        kept = tuple(i for i, login, _ in actors if _gh.login_key(login) not in exclude)
        _TRUSTED_IDS[key] = (kept, humans)
    return _TRUSTED_IDS[key]


_READS_STANDARDS: dict[tuple[str, str, str, str], str | None] = {}


_STANDARDS_SHA: dict[str, str] = {}


_STANDARDS_TEXT: dict[tuple[str, str], str | None] = {}


def opts_in_to_standards(text: str | None) -> str | None:
    source, repo = _standards_keys(text)
    return _standards_repo(repo) if source == "standards" else None


def names_standards(text: str | None) -> str | None:
    source, repo = _standards_keys(text)
    return _standards_repo(repo) if repo or source == "standards" else None


def _standards_keys(text: str | None) -> tuple[str | None, str]:
    if text is None:
        return None, ""
    keys = (_types.STANDARDS_SOURCE_KEY, _types.STANDARDS_REPO_KEY)
    read = [(k, False) for k in keys]
    values = _yaml._concern_values(text, read)
    if values is None:
        raise _types.PolicyReadError(
            repo_config.subset_text(_yaml.yaml_refusal(text, read))
        )
    for key in keys:
        if not values[key] and (
            repo_config.yaml_writes(text, key)
            or (key in text and _yaml._records_below(text, key))
        ):
            raise _types.PolicyReadError(repo_config.scalar_text(key))
    found = values[_types.STANDARDS_SOURCE_KEY]
    if found and found[0] not in _types.STANDARDS_SOURCES:
        raise _types.PolicyReadError(
            repo_config.choice_text(
                _types.STANDARDS_SOURCE_KEY, found[0], _types.STANDARDS_SOURCES
            )
        )
    return (found[0] if found else None), (values[_types.STANDARDS_REPO_KEY] or [""])[0]


def _standards_repo(repo: str) -> str:
    try:
        _gh.split_repo(repo)
    except _types.PolicyReadError as exc:
        raise _types.PolicyReadError(
            repo_config.fix_text(
                f"{_types.STANDARDS_REPO_KEY} {repo!r} is not an owner/repo pair",
                "write the standards repository as owner/repo for "
                f"{_types.STANDARDS_REPO_KEY}",
            )
        ) from exc
    return repo


def team_yaml_at(owner: str, name: str, ref: str) -> str | None:
    for path in repo_config.YAML_CONFIG_PATHS:
        text = _history.checkout_file_at(path, ref)
        if text is not None:
            return text
    for path in repo_config.YAML_CONFIG_PATHS:
        text = _config_read._file_at(owner, name, path, ref, probe=False)
        if text is not None:
            return text
    return None


def reads_standards(
    owner: str,
    name: str,
    ref: str,
    choose: Callable[[str | None], str | None] = opts_in_to_standards,
) -> str | None:
    key = (owner, name, ref, choose.__name__)
    if key not in _READS_STANDARDS:
        _READS_STANDARDS[key] = choose(team_yaml_at(owner, name, ref))
    return _READS_STANDARDS[key]


def standards_sha(repo: str) -> str:
    if repo not in _STANDARDS_SHA:
        try:
            _STANDARDS_SHA[repo] = _carry.base_tip(*_gh.split_repo(repo), "main")
        except _types.PolicyReadError as exc:
            raise _types.PolicyReadError(f"{repo}: {exc}") from exc
    return _STANDARDS_SHA[repo]


def standards_file(repo: str, path: str) -> str | None:
    key = (repo, path)
    if key not in _STANDARDS_TEXT:
        owner, name = _gh.split_repo(repo)
        sha = standards_sha(repo)
        text = _history.checkout_file_at(path, sha, _history.STANDARDS_CHECKOUT_ENV)
        _STANDARDS_TEXT[key] = (
            _config_read._file_at(owner, name, path, sha) if text is None else text
        )
    return _STANDARDS_TEXT[key]


def standards_list_changed_at(repo: str) -> str | None:
    owner, name = _gh.split_repo(repo)
    sha = standards_sha(repo)
    status, payload = _gh.get(
        f"repos/{owner}/{name}/commits?path={_types.STANDARDS_TRUSTED_ACTORS}&sha={sha}&per_page=1"
    )
    if status != 200 or not isinstance(payload, list):
        raise _types.PolicyReadError(
            f"the {repo} commits touching the trusted list could not be read"
        )
    if not payload:
        return None
    at = json_object(
        json_object(json_object(payload[0]).get("commit")).get("committer")
    ).get("date")
    if not isinstance(at, str) or not at:
        raise _types.PolicyReadError(
            f"the newest {repo} commit touching the trusted list has no time"
        )
    return at


@dataclass(frozen=True)
class _SyncedFileRequest:
    owner: str
    name: str
    copy: str
    component: str
    ref: str
    choose: Callable[[str | None], str | None] = opts_in_to_standards


def synced_file(req: _SyncedFileRequest) -> str | None:
    standards = reads_standards(req.owner, req.name, req.ref, req.choose)
    if standards:
        return standards_file(standards, req.component)
    return _config_read._file_at(req.owner, req.name, req.copy, req.ref)


def trusted_listing(repo: str, ref: str) -> tuple[tuple[int, Any, Any], ...]:
    owner, name = _gh.split_repo(repo)
    text = synced_file(
        _SyncedFileRequest(
            owner,
            name,
            _types.TRUSTED_ACTORS_PATH,
            _types.STANDARDS_TRUSTED_ACTORS,
            ref,
        )
    )
    return _parse_trusted_listing(text or "{}", ref)


_gh.register_trusted_humans_loader(lambda repo: trusted_human_policy(repo))


__all__ = (
    "AUTHOR_NOT_OWNER",
    "STANDARDS_CACHES",
    "_READS_STANDARDS",
    "_STANDARDS_SHA",
    "_STANDARDS_TEXT",
    "_TRUSTED_HUMAN_POLICY",
    "_TRUSTED_IDS",
    "_standards_keys",
    "_standards_repo",
    "clear_trusted_human_policy_cache",
    "names_standards",
    "opts_in_to_standards",
    "reads_standards",
    "standards_file",
    "standards_list_changed_at",
    "standards_sha",
    "synced_file",
    "team_yaml_at",
    "trusted_actors",
    "trusted_human_policy",
    "trusted_listing",
)
