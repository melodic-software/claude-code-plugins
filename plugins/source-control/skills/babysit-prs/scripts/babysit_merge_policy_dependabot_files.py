from __future__ import annotations

import json
import posixpath
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from functools import cache
from typing import Any
from urllib.parse import quote

import babysit_dependabot as dependabot
import babysit_merge_policy_config as _config
import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_standards as _standards
import babysit_merge_policy_types as _types
from babysit_checks import GATE_CHECK
from babysit_dependabot_review_only import review_only
from babysit_util import is_json_array, json_array, json_object

# A commit's file list stops at this many entries, so a full one may hide more: https://docs.github.com/en/rest/commits/commits#get-a-commit
COMMIT_FILES_LIMIT = 300


GATE_ALIAS = "ci-status"


GATE_NAMES = frozenset({GATE_CHECK, GATE_ALIAS})


ACTIONS_APP_ID = 15368


def gate_entries(entries: list[dict[str, Any]]) -> list[dict[str, Any]]:
    gate = [e for e in entries if e.get("name") == GATE_CHECK]
    return gate or [e for e in entries if e.get("name") == GATE_ALIAS]


def is_dependabot_pull_request(pr: Mapping[str, Any]) -> bool:
    user = json_object(pr.get("user"))
    return user.get("type") == "Bot" and dependabot.is_dependabot(user.get("login"))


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
    req = _DependabotPushesRequest(*args, **kwargs)
    head = json_object(req.pr.get("head"))
    ref = quote(f"refs/heads/{head.get('ref')}", safe="")
    activities = _gh.paginated(
        f"repos/{req.owner}/{req.name}/activity?ref={ref}&per_page=100",
        f"#{req.number} pushes",
    )
    return dependabot.push_refusal(
        activities, str(head.get("sha") or ""), req.commits, req.lane_identity
    )


def _dependabot_config(
    owner: str, name: str, base_sha: str, main_sha: str
) -> list[tuple[str, str]] | None:
    base = dependabot.parse_config(
        _config_read._file_at(owner, name, DEPENDABOT_CONFIG, base_sha) or ""
    )
    if base is None or main_sha == base_sha:
        return base
    main = dependabot.parse_config(
        _config_read._file_at(owner, name, DEPENDABOT_CONFIG, main_sha) or ""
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
    req = _DependabotContentRequest(*args, **kwargs)
    base_sha = str(json_object(req.pr.get("base")).get("sha") or "")
    head_ref = json_object(req.pr.get("head")).get("ref")
    config = _dependabot_config(req.owner, req.name, base_sha, req.main_sha)
    extra: set[str] = set()

    @cache
    def cdn() -> frozenset[str] | None:
        return _cdn_paths(req.owner, req.name, base_sha)

    for item in req.commits:
        if dependabot.is_dependabot_commit(item):
            continue
        sha = str(item.get("sha") or "")
        touched = req.files(sha)
        if touched is None:
            return None, f"unreadable: commit files {sha[:12]}", None
        refusal = _fix_commit_refusal(
            req.owner, req.name, sha, config, req.lane_identity, cdn, head_ref
        )
        if refusal:
            return None, f"dependabot-fix-content:{refusal}", None
        extra.update(touched)
    if config is None:
        return "dependabot-config-unreadable", None, None
    listing = _gh.pull_files(req.owner, req.name, req.number)
    changed = req.pr.get("changed_files")
    if not isinstance(changed, int) or changed != len(listing):
        return "dependabot-content:files-incomplete", None, None
    paths = [
        str(p)
        for entry in map(json_object, listing)
        for p in (entry.get("filename"), entry.get("previous_filename"))
        if p
    ]
    return dependabot.content_refusal(listing, config, extra), None, paths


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
    endpoint = f"repos/{owner}/{name}/contents/{quote(path)}?ref={sha}"
    media = f"application/vnd.github.raw{'' if exact else '+json'}"
    try:
        proc = _gh.gh_capture(
            ["api", endpoint, "-H", f"Accept: {media}"],
            binary=exact,
        )
        text = (
            proc.stdout.decode("utf-8")
            if isinstance(proc.stdout, bytes)
            else str(proc.stdout)
        )
    except (RuntimeError, ValueError, OSError) as exc:
        raise _types.PolicyReadError(f"{path} at {sha}: {exc}") from exc
    if proc.returncode != 0:
        if _gh.gh_http_status(proc.stderr or "") == 404:
            return None
        raise _types.PolicyReadError(f"{path} at {sha} could not be read")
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
    req = _FixCommitRequest(*args, **kwargs)
    status, payload = _gh.get(f"repos/{req.owner}/{req.name}/commits/{req.sha}")
    detail = json_object(payload)
    listing = detail.get("files")
    parents = json_array(detail.get("parents"))
    if (
        status != 200
        or not is_json_array(listing)
        or not listing
        or len(listing) >= COMMIT_FILES_LIMIT
    ):
        return f"commit-files-unreadable:{req.sha[:12]}"
    parent = str(json_object(parents[0]).get("sha") or "") if parents else ""
    if len(parents) != 1 or not _types.SHA_RE.fullmatch(parent):
        return f"commit-parents:{req.sha[:12]}"
    trees: dict[tuple[str, str], list[Any]] = {}

    def entry_at(ref: str, path: str) -> Any:
        folder = posixpath.dirname(path)
        if (ref, folder) not in trees:
            data = _gh.gh_query(
                FIX_TREE,
                f"{ref[:12]} tree",
                o=req.owner,
                r=req.name,
                e=f"{ref}:{folder}",
            )
            tree = json_object(json_object(data.get("repository")).get("object"))
            trees[ref, folder] = json_array(tree.get("entries"))
        base = posixpath.basename(path)
        return next(
            (e for e in trees[ref, folder] if json_object(e).get("name") == base),
            None,
        )

    def text(side: str, path: str) -> str | None:
        return _raw_at(
            req.owner,
            req.name,
            path,
            parent if side == "before" else req.sha,
            exact=True,
        )

    try:
        fix = dependabot.fix_refusal(
            listing, req.config, lambda path: entry_at(req.sha, path), text
        )
    except _types.PolicyReadError as exc:
        fix = f"fix-unreadable:{str(exc)[:120]}"
    if fix is None or req.cdn is None:
        return fix
    try:
        sync = dependabot.cdn_sync_refusal(
            detail,
            req.lane_identity,
            req.cdn,
            lambda side, path: entry_at(parent if side == "before" else req.sha, path),
            req.head_ref,
        )
    except _types.PolicyReadError as exc:
        sync = f"cdn-sync-unreadable:{str(exc)[:120]}"
    return f"{fix};{sync}" if sync else None


def _cdn_paths(owner: str, name: str, base_sha: str) -> frozenset[str] | None:
    try:
        text = _config_read._file_at(owner, name, dependabot.CDN_RECORD, base_sha)
    except _types.PolicyReadError:
        return None
    return dependabot.cdn_sync_paths(text)


def _dependabot_policy(owner: str, name: str, sha: str) -> Any:
    standards = _standards.reads_standards(owner, name, sha, _standards.names_standards)
    text = (
        _standards.standards_file(standards, dependabot.STANDARDS_POLICY)
        if standards
        else None
    )
    try:
        return None if text is None else json.loads(text)
    except ValueError:
        return None


def _dependabot_policies(
    owner: str, name: str, pr: Mapping[str, Any], main_sha: str
) -> tuple[Any, ...]:
    base_sha = str(json_object(pr.get("base")).get("sha") or "")
    return tuple(
        _dependabot_policy(owner, name, sha)
        for sha in dict.fromkeys((base_sha, main_sha))
    )


def _review_only(
    repo: str,
    pr: Mapping[str, Any],
    updates: Sequence[dependabot.Update],
    paths: list[str] | None,
    policies: Sequence[Any],
) -> tuple[str, ...]:
    head_ref = str(json_object(pr.get("head")).get("ref") or "")
    return tuple(
        dict.fromkeys(
            reason
            for policy in policies
            for reason in review_only(policy, repo, head_ref, updates, paths)
        )
    )


def _dependabot_main_sha(repo: str, branch: str | None) -> str:
    return _config._default_branch_config(repo, branch).base_sha


__all__ = (
    "ACTIONS_APP_ID",
    "COMMIT_FILES_LIMIT",
    "DEPENDABOT_CONFIG",
    "FIX_TREE",
    "GATE_ALIAS",
    "GATE_CHECK",
    "GATE_NAMES",
    "_cdn_paths",
    "_dependabot_config",
    "_dependabot_content",
    "_dependabot_main_sha",
    "_dependabot_policies",
    "_dependabot_policy",
    "_dependabot_pushes",
    "_fix_commit_refusal",
    "_raw_at",
    "_review_only",
    "gate_entries",
    "is_dependabot_pull_request",
)
