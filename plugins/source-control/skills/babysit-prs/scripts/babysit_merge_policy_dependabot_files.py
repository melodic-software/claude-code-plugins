"""Dependabot PR push, config, content, fix-commit, and policy helpers."""

from __future__ import annotations

import importlib
import json
import posixpath
import sys
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_dependabot as dependabot


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


# A commit's file list stops at this many entries, so a full one may hide more: https://docs.github.com/en/rest/commits/commits#get-a-commit
COMMIT_FILES_LIMIT = 300


GATE_CHECK = "CI Status"


GATE_ALIAS = "ci-status"


GATE_NAMES = frozenset({GATE_CHECK, GATE_ALIAS})


ACTIONS_APP_ID = 15368


def gate_entries(entries: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """The gate's own jobs or check runs in a listing: CI Status's, else
    `ci-status`'s. Never the alias's beside CI Status's: its steps and output
    are not the gate's, and a re-run of it alone replays its old `needs`."""
    gate = [e for e in entries if e.get("name") == _p().GATE_CHECK]
    return gate or [e for e in entries if e.get("name") == _p().GATE_ALIAS]


def is_dependabot_pull_request(pr: Mapping[str, Any]) -> bool:
    """A REST pull request opened by Dependabot's App."""
    user = _p().json_object(pr.get("user"))
    return user.get("type") == "Bot" and _p().dependabot.is_dependabot(
        user.get("login")
    )


DEPENDABOT_CONFIG = ".github/dependabot.yml"


@dataclass(frozen=True)
class _DependabotPushesRequest:
    owner: str
    name: str
    number: int
    pr: Mapping[str, Any]
    commits: list[dict[str, Any]]
    lane_identity: str | None


def _dependabot_pushes(*args: Any, **kwargs: Any) -> str | None:
    """Who pushed each update of the head branch (`push_refusal`): what binds
    the pull request to Dependabot beyond its commits' author text. Raises
    `PolicyReadError` when the history cannot be read."""
    req = _DependabotPushesRequest(*args, **kwargs)
    head = _p().json_object(req.pr.get("head"))
    ref = quote(f"refs/heads/{head.get('ref')}", safe="")
    activities = _p()._paginated(
        f"repos/{req.owner}/{req.name}/activity?ref={ref}&per_page=100",
        f"#{req.number} pushes",
    )
    return _p().dependabot.push_refusal(
        activities, str(head.get("sha") or ""), req.commits, req.lane_identity
    )


def _dependabot_config(
    owner: str, name: str, base_sha: str, main_sha: str
) -> list[tuple[str, str]] | None:
    """The (ecosystem, directory) pairs `.github/dependabot.yml` names at both
    the base and the default branch head (`main_sha`), in the base's order:
    coverage only admits, so a pair one side lacks is not covered and neither
    side can widen it. None when either side holds no entry. Raises
    `PolicyReadError` on a read failure."""
    base = _p().dependabot.parse_config(
        _p()._file_at(owner, name, _p().DEPENDABOT_CONFIG, base_sha) or ""
    )
    if base is None or main_sha == base_sha:
        return base
    main = _p().dependabot.parse_config(
        _p()._file_at(owner, name, _p().DEPENDABOT_CONFIG, main_sha) or ""
    )
    return None if main is None else [p for p in base if p in main]


@dataclass(frozen=True)
class _DependabotContentRequest:
    owner: str
    name: str
    number: int
    pr: Mapping[str, Any]
    commits: list[dict[str, Any]]
    files: Callable[[str], list[str] | None]
    main_sha: str
    lane_identity: str | None = None


def _dependabot_content(
    *args: Any, **kwargs: Any
) -> tuple[str | None, str | None, list[str] | None]:
    """(content reason, refusal, changed paths). The content reason,
    `dependabot-content:<x>`, names a diff that is not only covered manifests,
    lock files and `uses:` repins (`content_refusal`, per the pairs
    `.github/dependabot.yml` names at both the base and the default branch
    head, `_dependabot_config`); it sends the pull request to tier
    `review`. A commit that is not Dependabot's (a lanes App fix) must pass
    the fix rule or, as the lanes App (`lane_identity`), be the CDN pins sync
    (`_fix_commit_refusal`), and its paths then count as checked;
    else `dependabot-fix-content:<why>` is the refusal, as is a commit whose file list cannot be read whole. The changed
    paths (either side of a rename) are None when the files listing was not
    read whole. Raises `PolicyReadError` on a read failure."""
    req = _DependabotContentRequest(*args, **kwargs)
    base_sha = str(_p().json_object(req.pr.get("base")).get("sha") or "")
    head_ref = _p().json_object(req.pr.get("head")).get("ref")
    config = _p()._dependabot_config(req.owner, req.name, base_sha, req.main_sha)
    extra: set[str] = set()
    read: list[frozenset[str] | None] = []

    def cdn() -> frozenset[str] | None:
        if not read:
            read.append(_p()._cdn_paths(req.owner, req.name, base_sha))
        return read[0]

    for item in req.commits:
        if _p().dependabot.is_dependabot_commit(item):
            continue
        sha = str(item.get("sha") or "")
        touched = req.files(sha)
        if touched is None:
            return None, f"unreadable: commit files {sha[:12]}", None
        refusal = _p()._fix_commit_refusal(
            req.owner, req.name, sha, config, req.lane_identity, cdn, head_ref
        )
        if refusal:
            return None, f"dependabot-fix-content:{refusal}", None
        extra.update(touched)
    if config is None:
        return "dependabot-config-unreadable", None, None
    listing = _p()._paginated(
        f"repos/{req.owner}/{req.name}/pulls/{req.number}/files?per_page=100",
        f"#{req.number} files",
    )
    changed = req.pr.get("changed_files")
    if not isinstance(changed, int) or changed != len(listing):
        return "dependabot-content:files-incomplete", None, None
    paths = [
        str(p)
        for entry in map(_p().json_object, listing)
        for p in (entry.get("filename"), entry.get("previous_filename"))
        if p
    ]
    return _p().dependabot.content_refusal(listing, config, extra), None, paths


FIX_TREE = """
query FixTree($o: String!, $r: String!, $e: String!) {
  repository(owner: $o, name: $r) {
    object(expression: $e) { ... on Tree { entries { name type mode } } }
  }
}
"""


def _raw_at(
    owner: str, name: str, path: str, sha: str, *, exact: bool = False
) -> str | None:
    """The file's text at `sha` through the raw media type, which serves
    files over 1 MB (docs.github.com/en/rest/repos/contents#get-repository-content,
    as of 2026-10-21; recheck when that section changes its size limits);
    None when absent. `exact` reads the text as it is stored: otherwise each
    line end is a newline and gh rewrites control characters, as it does for a
    `+json` media type. Raises `PolicyReadError` on any other failure."""
    endpoint = f"repos/{owner}/{name}/contents/{quote(path)}?ref={sha}"
    media = f"application/vnd.github.raw{'' if exact else '+json'}"
    try:
        proc = _p().gh_capture(
            ["api", endpoint, "-H", f"Accept: {media}"],
            binary=exact,
        )
        text = proc.stdout.decode("utf-8") if exact else proc.stdout
    except (RuntimeError, ValueError, OSError) as exc:
        raise _p().PolicyReadError(f"{path} at {sha}: {exc}") from exc
    if proc.returncode != 0:
        if _p().gh_http_status(proc.stderr or "") == 404:
            return None
        raise _p().PolicyReadError(f"{path} at {sha} could not be read")
    return text


@dataclass(frozen=True)
class _FixCommitRequest:
    owner: str
    name: str
    sha: str
    config: list[tuple[str, str]] | None
    lane_identity: str | None = None
    cdn: Callable[[], frozenset[str] | None] | None = None
    head_ref: str | None = None


def _fix_commit_refusal(*args: Any, **kwargs: Any) -> str | None:
    """Why a lanes App commit is not a fix the lane may merge with
    (`babysit_dependabot.fix_refusal` against its one parent) nor the CDN
    pins sync (`babysit_dependabot.cdn_sync_refusal` against the base
    registry `cdn()` reads, on the pull request's `head_ref`), or None. The commit's files, modes and both
    sides' text are read here; a read that fails is a refusal."""
    req = _FixCommitRequest(*args, **kwargs)
    status, payload = _p()._get(f"repos/{req.owner}/{req.name}/commits/{req.sha}")
    detail = _p().json_object(payload)
    listing = detail.get("files")
    parents = _p().json_array(detail.get("parents"))
    if (
        status != 200
        or not _p().is_json_array(listing)
        or not listing
        or len(listing) >= _p().COMMIT_FILES_LIMIT
    ):
        return f"commit-files-unreadable:{req.sha[:12]}"
    parent = str(_p().json_object(parents[0]).get("sha") or "") if parents else ""
    if len(parents) != 1 or not _p().SHA_RE.fullmatch(parent):
        return f"commit-parents:{req.sha[:12]}"
    trees: dict[tuple[str, str], list[Any]] = {}

    def entry_at(ref: str, path: str) -> Any:
        folder = posixpath.dirname(path)
        if (ref, folder) not in trees:
            data = _p()._graphql(
                _p().FIX_TREE,
                f"{ref[:12]} tree",
                o=req.owner,
                r=req.name,
                e=f"{ref}:{folder}",
            )
            tree = _p().json_object(
                _p().json_object(data.get("repository")).get("object")
            )
            trees[ref, folder] = _p().json_array(tree.get("entries"))
        base = posixpath.basename(path)
        return next(
            (e for e in trees[ref, folder] if _p().json_object(e).get("name") == base),
            None,
        )

    def text(side: str, path: str) -> str | None:
        return _p()._raw_at(
            req.owner,
            req.name,
            path,
            parent if side == "before" else req.sha,
            exact=True,
        )

    try:
        fix = _p().dependabot.fix_refusal(
            listing, req.config, lambda path: entry_at(req.sha, path), text
        )
    except _p().PolicyReadError as exc:
        fix = f"fix-unreadable:{str(exc)[:120]}"
    if fix is None or req.cdn is None:
        return fix
    try:
        sync = _p().dependabot.cdn_sync_refusal(
            detail,
            req.lane_identity,
            req.cdn,
            lambda side, path: entry_at(parent if side == "before" else req.sha, path),
            req.head_ref,
        )
    except _p().PolicyReadError as exc:
        sync = f"cdn-sync-unreadable:{str(exc)[:120]}"
    return f"{fix};{sync}" if sync else None


def _cdn_paths(owner: str, name: str, base_sha: str) -> frozenset[str] | None:
    """The base pins.json's paths (`babysit_dependabot.cdn_sync_paths`), or
    None when it is absent, invalid or does not read."""
    try:
        text = _p()._file_at(owner, name, _p().dependabot.CDN_RECORD, base_sha)
    except _p().PolicyReadError:
        return None
    return _p().dependabot.cdn_sync_paths(text)


def _dependabot_policy(owner: str, name: str, sha: str) -> Any:
    """The Dependabot policy in the standards repository the team YAML at
    `sha` names (`names_standards`), as parsed JSON, or None when the YAML
    names none, or the policy is absent or not JSON (`review_only` then
    reports it unreadable); the repository's own copy is never read. Raises
    `PolicyReadError` on a read failure."""
    standards = _p().reads_standards(owner, name, sha, _p().names_standards)
    text = (
        _p().standards_file(standards, _p().dependabot.STANDARDS_POLICY)
        if standards
        else None
    )
    try:
        return json.loads(text) if text is not None else None
    except ValueError:
        return None


def _dependabot_policies(
    owner: str, name: str, pr: Mapping[str, Any], main_sha: str
) -> tuple[Any, ...]:
    """The policy at the base and the one at the default branch head
    (`main_sha`), base first, each commit read once. Raises
    `PolicyReadError` on a read failure."""
    base_sha = str(_p().json_object(pr.get("base")).get("sha") or "")
    return tuple(
        _p()._dependabot_policy(owner, name, sha)
        for sha in dict.fromkeys((base_sha, main_sha))
    )


def _review_only(
    repo: str,
    pr: Mapping[str, Any],
    updates: Sequence[dependabot.Update],
    paths: list[str] | None,
    policies: Sequence[Any],
) -> tuple[str, ...]:
    """`review_only`'s reasons under each of `policies`
    (`_dependabot_policies`), in order, each once: an entry either side lists
    sends the pull request to review, and either side unreadable reports
    it."""
    head_ref = str(_p().json_object(pr.get("head")).get("ref") or "")
    return tuple(
        dict.fromkeys(
            reason
            for policy in policies
            for reason in _p().dependabot.review_only(
                policy, repo, head_ref, updates, paths
            )
        )
    )


def _dependabot_main_sha(repo: str, branch: str | None) -> str:
    """The default branch head whose Dependabot inputs bind beside the base's:
    the one `_default_branch_config` reads, saved once per cache window and
    never a failed read. Raises `PolicyReadError` when it cannot be read."""
    return _p()._default_branch_config(repo, branch).base_sha


__all__ = (
    "COMMIT_FILES_LIMIT",
    "GATE_CHECK",
    "GATE_ALIAS",
    "GATE_NAMES",
    "ACTIONS_APP_ID",
    "gate_entries",
    "is_dependabot_pull_request",
    "DEPENDABOT_CONFIG",
    "_dependabot_pushes",
    "_dependabot_config",
    "_dependabot_content",
    "FIX_TREE",
    "_raw_at",
    "_fix_commit_refusal",
    "_cdn_paths",
    "_dependabot_policy",
    "_dependabot_policies",
    "_review_only",
    "_dependabot_main_sha",
)
