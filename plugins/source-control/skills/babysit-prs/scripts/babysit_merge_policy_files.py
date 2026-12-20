"""Changed-file listing, tree modes, own-path, author-reviewed, and file contents."""

from __future__ import annotations

import importlib
import os
import sys
from collections.abc import Collection, Mapping
from dataclasses import dataclass
from types import ModuleType
from typing import Any
from urllib.parse import quote

from diff_risk import ChangedFile, Floor, called_workflows


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


def _tree_entries(
    owner: str, name: str, sha: str
) -> dict[str, tuple[str, str | None]] | None:
    """Each path's git mode and object id at `sha`, or None when the listing
    is truncated: from a local clone holding `sha` (`_clones_holding`), else
    the trees API."""
    for root in _p()._clones_holding(sha):
        listing = _p()._git(root, "ls-tree", "-r", "-t", "-z", "--full-tree", sha)
        if listing is not None:
            # Each entry is `<mode> <type> <id>\t<path>`: https://git-scm.com/docs/git-ls-tree#_output_format
            return {
                path: (meta.partition(" ")[0], meta.rpartition(" ")[2])
                for meta, _, path in (
                    entry.partition("\t") for entry in listing.split("\0") if entry
                )
            }
    status, payload = _p()._get(f"repos/{owner}/{name}/git/trees/{sha}?recursive=1")
    if status != 200 or not _p().is_json_object(payload):
        raise _p().PolicyReadError(
            f"the tree at {sha} could not be read (status {status})"
        )
    if payload.get("truncated") is not False:
        return None
    entries = {}
    for entry in map(_p().json_object, _p().json_array(payload.get("tree"))):
        blob = entry.get("sha")
        entries[str(entry.get("path"))] = (
            str(entry.get("mode")),
            blob if isinstance(blob, str) else None,
        )
    return entries


def _tree_modes(owner: str, name: str, sha: str) -> dict[str, str] | None:
    """Each path's git mode at `sha` (`_tree_entries`)."""
    entries = _p()._tree_entries(owner, name, sha)
    return None if entries is None else {p: e[0] for p, e in entries.items()}


def _changed_files(
    owner: str, name: str, pr: dict[str, Any], base_sha: str
) -> tuple[tuple[ChangedFile, ...], bool]:
    """The pull request's files with git modes and blob ids from
    `_tree_entries` (the files API carries neither): the head side at its
    head, the previous side at `base_sha`. Complete only when every listing
    reads to its end."""
    number, head = pr.get("number"), pr.get("headRefOid")
    if not _p().SHA_RE.fullmatch(str(head)):
        raise _p().PolicyReadError(f"#{number}: no head commit")
    listing = _p()._paginated(
        f"repos/{owner}/{name}/pulls/{number}/files?per_page=100", f"#{number} files"
    )
    head_tree = _p()._tree_entries(owner, name, str(head))
    base_tree = _p()._tree_entries(owner, name, base_sha)
    complete = (
        head_tree is not None
        and base_tree is not None
        and pr.get("changedFiles") == len(listing)
    )
    files = []
    for entry in listing:
        path, previous = entry.get("filename"), entry.get("previous_filename")
        status = entry.get("status")
        side = (base_tree if status == "removed" else head_tree) or {}
        mode, blob = side.get(path, (None, None))
        previous_mode, previous_blob = (
            (None, None)
            if status in ("added", "removed")
            else (base_tree or {}).get(previous or path, (None, None))
        )
        files.append(
            _p().ChangedFile(
                path=path,
                previous_path=previous,
                status=status,
                additions=entry.get("additions"),
                deletions=entry.get("deletions"),
                has_patch="patch" in entry,
                patch=entry.get("patch"),
                mode=mode,
                previous_mode=previous_mode,
                blob=blob,
                previous_blob=previous_blob,
                diff_read="patch" not in entry
                and isinstance(path, str)
                and not path.casefold().endswith(_p().MEDIA_SUFFIXES)
                and _p()._diff_read(base_sha, str(head), path),
            )
        )
    return tuple(files), complete


EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"


def _diff_read(base_sha: str, head: str, path: str) -> bool:
    """Whether a local clone holding both commits counts `path`'s changed
    lines as text in `git diff <base_sha>...<head>`, the diff both review
    lanes read with `--text`, so a review read a change the files API sent
    no patch for. Git's binary call (`-` counts), no changed line, or a diff
    no clone can read is False, which holds the file for a person. The
    attributes come from the empty tree, not the checkout, and no user
    attributes file is read, so a checked-out `.gitattributes` cannot make a
    binary file count as text."""
    if not (_p().SHA_RE.fullmatch(base_sha) and _p().SHA_RE.fullmatch(head)):
        return False
    for root in _p()._clones_holding(head):
        numstat = _p()._git(
            root,
            f"--attr-source={_p().EMPTY_TREE}",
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
    """Whether the REST pull request record changes more files than the
    listing returns (`FILES_API_CAP`), so no read ever lists them all."""
    count = pr.get("changed_files")
    return (
        isinstance(count, int)
        and not isinstance(count, bool)
        and count > _p().FILES_API_CAP
    )


def changed_files(
    repo: str, pr: Mapping[str, Any]
) -> tuple[tuple[ChangedFile, ...], bool]:
    """`_changed_files` for a REST pull request record, the previous side read
    at its base SHA."""
    owner, name = _p()._split_repo(repo)
    shaped = {
        "number": pr.get("number"),
        "headRefOid": _p().json_object(pr.get("head")).get("sha"),
        "changedFiles": pr.get("changed_files"),
    }
    return _p()._changed_files(
        owner, name, shaped, str(_p().json_object(pr.get("base")).get("sha"))
    )


# magic-id: allow GitHub platform web-flow committer user ID (https://docs.github.com/en/rest/users/users)
WEB_FLOW_ID = 19864447


def _own_commit(commit: Mapping[str, Any], user: Mapping[str, Any]) -> bool:
    """Whether a pull request commit is its author's own: GitHub verified
    its signature, its author account is the pull request's author, and,
    for a person, so is its committer. The author account alone comes from
    the git author email, which anyone can set. An App commits through the
    API, which GitHub's web-flow (`WEB_FLOW_ID`) commits, so its committer
    may be web-flow or itself: the weaker case."""
    author = _p().json_object(commit.get("author")).get("id")
    committer = _p().json_object(commit.get("committer")).get("id")
    verified = (
        _p()
        .json_object(
            _p().json_object(_p().json_object(commit.get("commit")).get("verification"))
        )
        .get("verified")
    )
    allowed = (author, _p().WEB_FLOW_ID) if user.get("type") == "Bot" else (author,)
    return verified is True and author == user.get("id") and committer in allowed


def foreign_paths(
    repo: str, pr: Mapping[str, Any], changed: Collection[str]
) -> frozenset[str] | None:
    """The `changed` paths (the pull request's, both sides of a rename) that
    a commit not its author's own (`_own_commit`) touched: what an adopted
    pull request's floor scores (owner decision 2026-10-22: a trusted
    author's own lines, a person's or an App's, need no person; a lane's fix
    still does, and the lanes App's own pull requests, never adopted, are
    scored whole). A merge commit counts too, intersected with `changed`, so
    main's incoming files outside the pull request's diff score nothing
    while a conflict resolved inside it scores. None, which scores every
    path, when a listing may be cut off or cannot be read."""
    owner, name = _p()._split_repo(repo)
    user = _p().json_object(pr.get("user"))
    try:
        commits = _p()._paginated(
            f"repos/{owner}/{name}/pulls/{pr.get('number')}/commits?per_page=100",
            f"#{pr.get('number')} commits",
        )
        if type(user.get("id")) is not int or len(commits) >= 250:
            return None
        paths: set[str] = set()
        for commit in commits:
            if _p()._own_commit(commit, user):
                continue
            status, payload = _p()._get(
                f"repos/{owner}/{name}/commits/{commit.get('sha')}"
            )
            files = _p().json_array(_p().json_object(payload).get("files"))
            if status != 200 or len(files) >= 300:
                return None
            for entry in map(_p().json_object, files):
                paths.update(
                    p
                    for p in (entry.get("filename"), entry.get("previous_filename"))
                    if isinstance(p, str) and p
                )
    except _p().PolicyReadError:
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
    """The `changed` paths only the author's own commits touched
    (`foreign_paths`), less every `floor` path, a security-cleared one included,
    so an adopted pull request's own lines hold there too,
    and inside `only` when given: what the denied paths and manifest review leave out of an
    adopted pull request. Empty when the commits cannot be read."""
    others = _p().foreign_paths(repo, pr, changed)
    if others is None:
        return frozenset()
    return frozenset(
        p
        for p in changed
        if p not in others
        and not any(_p().glob_match(g, p) for g in floor.all)
        and (only is None or any(_p().glob_match(g, p) for g in only))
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
    """The `changed` `gate` floor paths (`Floor.author_review`) only the
    author's own commits touched (`foreign_paths`), when a person on the
    trusted-actor list (`humans`, `trusted_actors`' people) opened the pull
    request and pr-verify passed its head (`verified`): what
    `RiskInput.author_reviewed` clears on a clean security review (owner
    direction 2026-10-27). The lanes App, any other bot, a person off the
    list, a lane's fix commit on a gate path and commits that do not read
    get none, so a lane changing its own powers still waits for a person."""
    req = _AuthorReviewedRequest(*args, **kwargs)
    user = _p().json_object(req.pr.get("user"))
    uid = user.get("id")
    if (
        not req.verified
        or user.get("type") != "User"
        or type(uid) is not int
        or uid not in req.humans
    ):
        return frozenset()
    gate = [
        p
        for p in req.changed
        if any(_p().glob_match(g, p) for g in req.floor.author_review)
    ]
    others = _p().foreign_paths(req.repo, req.pr, req.changed) if gate else frozenset()
    if others is None:
        return frozenset()
    return frozenset(p for p in gate if p not in others)


_TEXT_AT: dict[tuple[str, str, str, str], str | None] = {}


def _text_at(owner: str, name: str, path: str, sha: str) -> str | None:
    key = (owner, name, path, sha)
    if key not in _p()._TEXT_AT:
        _p()._TEXT_AT[key] = _p()._file_at(owner, name, quote(path, safe="/"), sha)
    return _p()._TEXT_AT[key]


def with_contents(
    repo: str, pr: Mapping[str, Any], files: tuple[ChangedFile, ...]
) -> tuple[ChangedFile, ...]:
    """Each changed manifest, workflow or trusted-actor list (not removed)
    with its base text at the base SHA, from its previous path on a rename or
    copy, and its head text at the head SHA, or the reason either could not be
    read."""
    owner, name = _p()._split_repo(repo)
    base = _p().json_object(pr.get("base")).get("sha")
    head = _p().json_object(pr.get("head")).get("sha")
    read = []
    for changed in files:
        if changed.status == "removed" or not (
            _p().is_manifest_path(changed.path)
            or _p().is_workflow_path(changed.path)
            or _p().is_trusted_actors_path(changed.path)
        ):
            read.append(changed)
            continue
        try:
            if not (
                isinstance(base, str)
                and _p().SHA_RE.fullmatch(base)
                and isinstance(head, str)
                and _p().SHA_RE.fullmatch(head)
            ):
                raise _p().PolicyReadError(
                    "the pull request record names no base or head SHA"
                )
            before = (
                None
                if changed.status == "added"
                else _p()._text_at(
                    owner, name, changed.previous_path or changed.path, base
                )
            )
            after = _p()._text_at(owner, name, changed.path, head)
            read.append(_p().replace(changed, contents=(before, after)))
        except Exception as exc:
            reason = f"{type(exc).__name__}: {exc}"
            print(f"contents of {changed.path!r}: {reason!r}", file=sys.stderr)
            read.append(_p().replace(changed, contents_error=reason))
    return tuple(read)


def called_texts(
    repo: str, pr: Mapping[str, Any], files: tuple[ChangedFile, ...]
) -> tuple[tuple[str, str | None], ...]:
    """`diff_risk.RiskInput.called_texts`: each local reusable workflow a
    changed workflow calls that the pull request leaves alone, with its text
    at the base SHA, or None when it could not be read."""
    owner, name = _p()._split_repo(repo)
    base = _p().json_object(pr.get("base")).get("sha")
    read: list[tuple[str, str | None]] = []
    for path in called_workflows(files):
        try:
            if not (isinstance(base, str) and _p().SHA_RE.fullmatch(base)):
                raise _p().PolicyReadError("the pull request record names no base SHA")
            read.append((path, _p()._text_at(owner, name, path, base)))
        except Exception as exc:
            reason = f"{type(exc).__name__}: {exc}"
            print(f"base text of {path!r}: {reason!r}", file=sys.stderr)
            read.append((path, None))
    return tuple(read)


__all__ = (
    "_tree_entries",
    "_tree_modes",
    "_changed_files",
    "EMPTY_TREE",
    "_diff_read",
    "FILES_API_CAP",
    "files_capped",
    "changed_files",
    "WEB_FLOW_ID",
    "_own_commit",
    "foreign_paths",
    "MODEL_APP_OWN",
    "own_paths",
    "author_reviewed_paths",
    "_TEXT_AT",
    "_text_at",
    "with_contents",
    "called_texts",
)
