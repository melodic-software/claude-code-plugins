from __future__ import annotations

import os
import sys
from collections.abc import Collection, Mapping
from dataclasses import dataclass, replace
from typing import Any
from urllib.parse import quote

import babysit_merge_policy_config_read as _config_read
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_history as _history
import babysit_merge_policy_types as _types
from babysit_util import dig, is_json_object, json_array, json_object
from diff_risk import (
    MEDIA_SUFFIXES,
    ChangedFile,
    Floor,
    called_workflows,
    glob_match,
    is_manifest_path,
    is_trusted_actors_path,
    is_workflow_path,
)


def _tree_entries(
    owner: str, name: str, sha: str
) -> dict[str, tuple[str, str | None]] | None:
    for root in _history._clones_holding(sha):
        listing = _history._git(root, "ls-tree", "-r", "-t", "-z", "--full-tree", sha)
        if listing is not None:
            # Each entry is `<mode> <type> <id>\t<path>`: https://git-scm.com/docs/git-ls-tree#_output_format
            return {
                path: (meta.partition(" ")[0], meta.rpartition(" ")[2])
                for meta, _, path in (
                    entry.partition("\t") for entry in listing.split("\0") if entry
                )
            }
    status, payload = _gh._get(f"repos/{owner}/{name}/git/trees/{sha}?recursive=1")
    if status != 200 or not is_json_object(payload):
        raise _types.PolicyReadError(
            f"the tree at {sha} could not be read (status {status})"
        )
    if payload.get("truncated") is not False:
        return None
    entries: dict[str, tuple[str, str | None]] = {}
    for entry in map(json_object, json_array(payload.get("tree"))):
        blob = entry.get("sha")
        entries[str(entry.get("path"))] = (
            str(entry.get("mode")),
            blob if isinstance(blob, str) else None,
        )
    return entries


def _tree_modes(owner: str, name: str, sha: str) -> dict[str, str] | None:
    entries = _tree_entries(owner, name, sha)
    return None if entries is None else {p: e[0] for p, e in entries.items()}


def _changed_files(
    owner: str, name: str, pr: dict[str, Any], base_sha: str
) -> tuple[tuple[ChangedFile, ...], bool]:
    number, head = pr.get("number"), pr.get("headRefOid")
    if not _types.SHA_RE.fullmatch(str(head)):
        raise _types.PolicyReadError(f"#{number}: no head commit")
    listing = _gh._pull_files(owner, name, number)
    head_tree = _tree_entries(owner, name, str(head))
    base_tree = _tree_entries(owner, name, base_sha)
    complete = (
        head_tree is not None
        and base_tree is not None
        and pr.get("changedFiles") == len(listing)
    )
    files: list[ChangedFile] = []
    for entry in listing:
        path = str(entry.get("filename") or "")
        previous = entry.get("previous_filename")
        previous_str = str(previous) if isinstance(previous, str) else None
        status = str(entry.get("status") or "")
        side = (base_tree if status == "removed" else head_tree) or {}
        mode, blob = side.get(path, (None, None))
        previous_mode, previous_blob = (
            (None, None)
            if status in ("added", "removed")
            else (base_tree or {}).get(previous_str or path, (None, None))
        )
        raw_additions: Any = entry.get("additions")
        raw_deletions: Any = entry.get("deletions")
        raw_mode: Any = mode
        files.append(
            ChangedFile(
                path=path,
                previous_path=previous_str,
                status=status,
                additions=raw_additions,
                deletions=raw_deletions,
                has_patch="patch" in entry,
                patch=entry.get("patch"),
                mode=raw_mode,
                previous_mode=previous_mode,
                blob=blob,
                previous_blob=previous_blob,
                diff_read="patch" not in entry
                and not path.casefold().endswith(MEDIA_SUFFIXES)
                and _diff_read(base_sha, str(head), path),
            )
        )
    return tuple(files), complete


EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"


def _diff_read(base_sha: str, head: str, path: str) -> bool:
    if not (_types.SHA_RE.fullmatch(base_sha) and _types.SHA_RE.fullmatch(head)):
        return False
    for root in _history._clones_holding(head):
        numstat = _history._git(
            root,
            f"--attr-source={EMPTY_TREE}",
            "-c",
            f"core.attributesFile={os.devnull}",
            "diff",
            "--numstat",
            "--no-renames",
            "--no-ext-diff",
            "--no-textconv",
            f"{base_sha}...{head}",
            "--",
            f":(literal){path}",
        )
        if numstat is None:
            continue
        rows = [line.split("\t", 2) for line in numstat.splitlines() if line]
        return bool(rows) and all(
            len(row) == 3
            and row[0].isdigit()
            and row[1].isdigit()
            and int(row[0]) + int(row[1]) > 0
            for row in rows
        )
    return False


# The most files GitHub's pull request files listing returns
# (https://docs.github.com/en/rest/pulls/pulls#list-pull-requests-files).
FILES_API_CAP = 3000


def files_capped(pr: Mapping[str, Any]) -> bool:
    count = pr.get("changed_files")
    return (
        isinstance(count, int) and not isinstance(count, bool) and count > FILES_API_CAP
    )


def changed_files(
    repo: str, pr: Mapping[str, Any]
) -> tuple[tuple[ChangedFile, ...], bool]:
    owner, name = _gh._split_repo(repo)
    shaped = {
        "number": pr.get("number"),
        "headRefOid": json_object(pr.get("head")).get("sha"),
        "changedFiles": pr.get("changed_files"),
    }
    return _changed_files(
        owner, name, shaped, str(json_object(pr.get("base")).get("sha"))
    )


# magic-id: allow GitHub platform web-flow committer user ID (https://docs.github.com/en/rest/users/users)
WEB_FLOW_ID = 19864447


def _own_commit(commit: Mapping[str, Any], user: Mapping[str, Any]) -> bool:
    author = json_object(commit.get("author")).get("id")
    committer = json_object(commit.get("committer")).get("id")
    verified = dig(commit, "commit", "verification", "verified")
    allowed = (author, WEB_FLOW_ID) if user.get("type") == "Bot" else (author,)
    return verified is True and author == user.get("id") and committer in allowed


def foreign_paths(
    repo: str, pr: Mapping[str, Any], changed: Collection[str]
) -> frozenset[str] | None:
    owner, name = _gh._split_repo(repo)
    user = json_object(pr.get("user"))
    try:
        commits = _gh._paginated(
            f"repos/{owner}/{name}/pulls/{pr.get('number')}/commits?per_page=100",
            f"#{pr.get('number')} commits",
        )
        if type(user.get("id")) is not int or len(commits) >= 250:
            return None
        paths: set[str] = set()
        for commit in commits:
            if _own_commit(commit, user):
                continue
            status, payload = _gh._get(
                f"repos/{owner}/{name}/commits/{commit.get('sha')}"
            )
            files = json_array(json_object(payload).get("files"))
            if status != 200 or len(files) >= 300:
                return None
            paths |= _gh._both_sides(map(json_object, files))
    except _types.PolicyReadError:
        return None
    return frozenset(paths.intersection(changed))


MODEL_APP_OWN = ("plugins/*/scripts/**",)


def own_paths(
    repo: str,
    pr: Mapping[str, Any],
    changed: Collection[str],
    only: tuple[str, ...] | None = None,
    *,
    floor: Floor,
) -> frozenset[str]:
    others = foreign_paths(repo, pr, changed)
    if others is None:
        return frozenset()
    return frozenset(
        p
        for p in changed
        if p not in others
        and not any(glob_match(g, p) for g in floor.all)
        and (only is None or any(glob_match(g, p) for g in only))
    )


@dataclass(frozen=True)
class _AuthorReviewedRequest:
    repo: str
    pr: Mapping[str, Any]
    changed: Collection[str]
    humans: Collection[int]
    verified: bool
    floor: Floor


def author_reviewed_paths(*args: Any, **kwargs: Any) -> frozenset[str]:
    req = _AuthorReviewedRequest(*args, **kwargs)
    user = json_object(req.pr.get("user"))
    uid = user.get("id")
    if (
        not req.verified
        or user.get("type") != "User"
        or type(uid) is not int
        or uid not in req.humans
    ):
        return frozenset()
    gate = [
        p for p in req.changed if any(glob_match(g, p) for g in req.floor.author_review)
    ]
    others = foreign_paths(req.repo, req.pr, req.changed) if gate else frozenset()
    if others is None:
        return frozenset()
    return frozenset(p for p in gate if p not in others)


_TEXT_AT: dict[tuple[str, str, str, str], str | None] = {}


def _text_at(owner: str, name: str, path: str, sha: str) -> str | None:
    key = (owner, name, path, sha)
    if key not in _TEXT_AT:
        _TEXT_AT[key] = _config_read._file_at(owner, name, quote(path, safe="/"), sha)
    return _TEXT_AT[key]


def with_contents(
    repo: str, pr: Mapping[str, Any], files: tuple[ChangedFile, ...]
) -> tuple[ChangedFile, ...]:
    owner, name = _gh._split_repo(repo)
    base = json_object(pr.get("base")).get("sha")
    head = json_object(pr.get("head")).get("sha")
    read = []
    for changed in files:
        if changed.status == "removed" or not (
            is_manifest_path(changed.path)
            or is_workflow_path(changed.path)
            or is_trusted_actors_path(changed.path)
        ):
            read.append(changed)
            continue
        try:
            if not (
                isinstance(base, str)
                and _types.SHA_RE.fullmatch(base)
                and isinstance(head, str)
                and _types.SHA_RE.fullmatch(head)
            ):
                raise _types.PolicyReadError(
                    "the pull request record names no base or head SHA"
                )
            before = (
                None
                if changed.status == "added"
                else _text_at(owner, name, changed.previous_path or changed.path, base)
            )
            after = _text_at(owner, name, changed.path, head)
            read.append(replace(changed, contents=(before, after)))
        except Exception as exc:
            reason = f"{type(exc).__name__}: {exc}"
            print(f"contents of {changed.path!r}: {reason!r}", file=sys.stderr)
            read.append(replace(changed, contents_error=reason))
    return tuple(read)


def _read_called_text(owner: str, name: str, path: str, base: Any) -> str | None:
    try:
        if not (isinstance(base, str) and _types.SHA_RE.fullmatch(base)):
            raise _types.PolicyReadError("the pull request record names no base SHA")
        return _text_at(owner, name, path, base)
    except Exception as exc:
        reason = f"{type(exc).__name__}: {exc}"
        print(f"base text of {path!r}: {reason!r}", file=sys.stderr)
        return None


def called_texts(
    repo: str, pr: Mapping[str, Any], files: tuple[ChangedFile, ...]
) -> tuple[tuple[str, str | None], ...]:
    owner, name = _gh._split_repo(repo)
    base = json_object(pr.get("base")).get("sha")
    return tuple(
        (path, _read_called_text(owner, name, path, base))
        for path in called_workflows(files)
    )


__all__ = (
    "EMPTY_TREE",
    "FILES_API_CAP",
    "MODEL_APP_OWN",
    "WEB_FLOW_ID",
    "_TEXT_AT",
    "_changed_files",
    "_diff_read",
    "_own_commit",
    "_text_at",
    "_tree_entries",
    "_tree_modes",
    "author_reviewed_paths",
    "called_texts",
    "changed_files",
    "files_capped",
    "foreign_paths",
    "own_paths",
    "with_contents",
)
