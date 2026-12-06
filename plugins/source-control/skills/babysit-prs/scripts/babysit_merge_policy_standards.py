"""Standards repository opt-in, trusted-actor listing, and synced-file reads."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable, Collection
from dataclasses import dataclass
from types import ModuleType
from typing import Any


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


AUTHOR_NOT_OWNER = "author-not-owner"


_TRUSTED_IDS: dict[tuple[str, ...], tuple[tuple[int, ...], tuple[int, ...]]] = {}


def trusted_actors(
    repo: str, ref: str, exclude: Collection[str] = ()
) -> tuple[tuple[int, ...], tuple[int, ...]]:
    """Every account id on the trusted list `trusted_listing` reads for `ref`,
    people and Apps alike (whose pull requests the lane adopts), but those whose login
    (`_login_key`) is in `exclude`, and the ids of kind `human` (the people;
    a GitHub User may be a model's account). A list that cannot be read or
    does not match its schema is empty, which adopts nothing."""
    key = (repo, ref, *sorted(exclude))
    if key not in _p()._TRUSTED_IDS:
        try:
            actors = _p().trusted_listing(repo, ref)
        except _p().PolicyReadError:
            actors = ()
        humans = tuple(i for i, _, kind in actors if kind == "human")
        kept = tuple(
            i for i, login, _ in actors if _p()._login_key(login) not in exclude
        )
        _p()._TRUSTED_IDS[key] = (kept, humans)
    return _p()._TRUSTED_IDS[key]


_READS_STANDARDS: dict[tuple[str, str, str, str], str | None] = {}


_STANDARDS_SHA: dict[str, str] = {}


_STANDARDS_TEXT: dict[tuple[str, str], str | None] = {}


def opts_in_to_standards(text: str | None) -> str | None:
    """The `standards_repository` a team YAML names when it sets
    `trusted_actors_source: standards`, else None: where the trusted list is
    read. Raises `PolicyReadError` when the shared reader rejects it, the
    source is not one of `STANDARDS_SOURCES`, or an opted-in YAML names no
    owner/repo pair, so nothing is read from either source."""
    source, repo = _p()._standards_keys(text)
    return _p()._standards_repo(repo) if source == "standards" else None


def names_standards(text: str | None) -> str | None:
    """The `standards_repository` a team YAML names, whatever its
    `trusted_actors_source`, else None: where the Dependabot policy is read.
    Raises `PolicyReadError` as `opts_in_to_standards` does, and when the
    repository it names is not an owner/repo pair."""
    source, repo = _p()._standards_keys(text)
    return _p()._standards_repo(repo) if repo or source == "standards" else None


def _standards_keys(text: str | None) -> tuple[str | None, str]:
    """A team YAML's `trusted_actors_source` and `standards_repository`
    (None and "" when absent). Raises `PolicyReadError` when the shared
    reader rejects it, either is not a scalar, or the source is not one of
    `STANDARDS_SOURCES`."""
    if text is None:
        return None, ""
    keys = (_p().STANDARDS_SOURCE_KEY, _p().STANDARDS_REPO_KEY)
    values = _p()._concern_values(text, [(k, False) for k in keys])
    if values is None:
        raise _p().PolicyReadError(
            f"{_p().repo_config.YAML_CONFIG_PATH}: the shared YAML reader rejects it"
        )
    for key in keys:
        if not values[key] and (
            _p().repo_config._yaml_writes(text, key)
            or (key in text and _p()._records_below(text, key))
        ):
            raise _p().PolicyReadError(
                f"{_p().repo_config.YAML_CONFIG_PATH}: {key} is not a scalar value"
            )
    found = values[_p().STANDARDS_SOURCE_KEY]
    if found and found[0] not in _p().STANDARDS_SOURCES:
        raise _p().PolicyReadError(
            f"{_p().repo_config.YAML_CONFIG_PATH}: {_p().STANDARDS_SOURCE_KEY} "
            f"{found[0]!r} is not one of {_p().STANDARDS_SOURCES}"
        )
    return (found[0] if found else None), (values[_p().STANDARDS_REPO_KEY] or [""])[0]


def _standards_repo(repo: str) -> str:
    """`repo` when it is an owner/repo pair; raises `PolicyReadError`."""
    try:
        _p()._split_repo(repo)
    except _p().PolicyReadError as exc:
        raise _p().PolicyReadError(
            f"{_p().repo_config.YAML_CONFIG_PATH}: {_p().STANDARDS_REPO_KEY}: {exc}"
        ) from exc
    return repo


def team_yaml_at(owner: str, name: str, ref: str) -> str | None:
    """The team YAML at `ref`, from a checkout holding `ref` or the contents
    API; None on a 404, since a YAML hidden from the token hides the copy it
    would leave in place too."""
    text = _p().checkout_file_at(_p().repo_config.YAML_CONFIG_PATH, ref)
    if text is not None:
        return text
    return _p()._file_at(
        owner, name, _p().repo_config.YAML_CONFIG_PATH, ref, probe=False
    )


def reads_standards(
    owner: str,
    name: str,
    ref: str,
    choose: Callable[[str | None], str | None] = opts_in_to_standards,
) -> str | None:
    """The standards repository `choose` (`opts_in_to_standards` or
    `names_standards`) finds in the repository's team YAML at `ref`, read
    once a process per ref and chooser."""
    key = (owner, name, ref, choose.__name__)
    if key not in _p()._READS_STANDARDS:
        _p()._READS_STANDARDS[key] = choose(_p().team_yaml_at(owner, name, ref))
    return _p()._READS_STANDARDS[key]


def standards_sha(repo: str) -> str:
    """The standards repository `repo`'s main branch tip (`base_tip`, by its
    full ref) at its first read in this process, so every file a process
    reads from it comes from one commit."""
    if repo not in _p()._STANDARDS_SHA:
        try:
            _p()._STANDARDS_SHA[repo] = _p().base_tip(*_p()._split_repo(repo), "main")
        except _p().PolicyReadError as exc:
            raise _p().PolicyReadError(f"{repo}: {exc}") from exc
    return _p()._STANDARDS_SHA[repo]


def standards_file(repo: str, path: str) -> str | None:
    """`path` in the standards repository `repo` at `standards_sha`, or None
    when absent; each path read once a process, from the job's standards
    checkout (`STANDARDS_CHECKOUT_ENV`) when its HEAD is that commit, else
    through the contents API."""
    key = (repo, path)
    if key not in _p()._STANDARDS_TEXT:
        owner, name = _p()._split_repo(repo)
        sha = _p().standards_sha(repo)
        text = _p().checkout_file_at(path, sha, _p().STANDARDS_CHECKOUT_ENV)
        _p()._STANDARDS_TEXT[key] = (
            text if text is not None else _p()._file_at(owner, name, path, sha)
        )
    return _p()._STANDARDS_TEXT[key]


def standards_list_changed_at(repo: str) -> str | None:
    """The committer time of the newest commit touching the trusted list in
    the standards repository `repo` at `standards_sha`, or None when none
    does (resolve-pr.mjs `listChangedAt`). Raises `PolicyReadError` on a
    failed or malformed read."""
    owner, name = _p()._split_repo(repo)
    sha = _p().standards_sha(repo)
    status, payload = _p()._get(
        f"repos/{owner}/{name}/commits?path={_p().STANDARDS_TRUSTED_ACTORS}&sha={sha}&per_page=1"
    )
    if status != 200 or not isinstance(payload, list):
        raise _p().PolicyReadError(
            f"the {repo} commits touching the trusted list could not be read"
        )
    if not payload:
        return None
    at = (
        _p()
        .json_object(
            _p()
            .json_object(_p().json_object(payload[0]).get("commit"))
            .get("committer")
        )
        .get("date")
    )
    if not isinstance(at, str) or not at:
        raise _p().PolicyReadError(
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


def synced_file(*args: Any, **kwargs: Any) -> str | None:
    """A standards-synced file: `component` in the standards repository
    `choose` finds at `ref` (`reads_standards`), else its copy at `ref`."""
    req = _SyncedFileRequest(*args, **kwargs)
    standards = _p().reads_standards(req.owner, req.name, req.ref, req.choose)
    if standards:
        return _p().standards_file(standards, req.component)
    return _p()._file_at(req.owner, req.name, req.copy, req.ref)


def trusted_listing(repo: str, ref: str) -> tuple[tuple[int, Any, Any], ...]:
    """Each actor on the trusted list (`synced_file`) at `ref` as (id, login,
    kind). Raises `PolicyReadError` when the list is absent, unreadable or
    does not match its schema (version 1, every id a positive whole number)."""
    owner, name = _p()._split_repo(repo)
    try:
        text = _p().synced_file(
            owner, name, _p().TRUSTED_ACTORS_PATH, _p().STANDARDS_TRUSTED_ACTORS, ref
        )
        listing = _p().json_object(json.loads(text or "{}"))
    except ValueError as exc:
        raise _p().PolicyReadError(
            f"{_p().TRUSTED_ACTORS_PATH} at {ref}: {exc}"
        ) from exc
    actors = [_p().json_object(a) for a in _p().json_array(listing.get("actors"))]
    if listing.get("version") != 1 or not all(
        type(a.get("id")) is int and a["id"] > 0 for a in actors
    ):
        raise _p().PolicyReadError(
            f"{_p().TRUSTED_ACTORS_PATH} at {ref} is absent or invalid"
        )
    return tuple((a["id"], a.get("login"), a.get("kind")) for a in actors)


__all__ = (
    "AUTHOR_NOT_OWNER",
    "_TRUSTED_IDS",
    "trusted_actors",
    "_READS_STANDARDS",
    "_STANDARDS_SHA",
    "_STANDARDS_TEXT",
    "opts_in_to_standards",
    "names_standards",
    "_standards_keys",
    "_standards_repo",
    "team_yaml_at",
    "reads_standards",
    "standards_sha",
    "standards_file",
    "standards_list_changed_at",
    "synced_file",
    "trusted_listing",
)
