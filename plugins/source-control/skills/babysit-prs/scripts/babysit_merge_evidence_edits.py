"""Force-push history, comment edit history, lane bindings, and head-file reading."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Mapping
from types import ModuleType
from typing import Any
from urllib.parse import quote

import babysit_lane_binding as lane_binding
from babysit_merge_constants import (
    _EDITS_QUERY,
    _FORCE_PUSH_PAGES,
    _FORCE_PUSHES_QUERY,
    _LANE_AUTHORS,
    _LANE_WORKFLOWS,
    HeadFileUnproven,
)
from babysit_util import dig, is_json_array, is_json_object, json_array, json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _force_pushed_heads(repo: str, number: int) -> list[str]:
    """The heads force pushes replaced, which the commits list no longer
    names but whose recorded counts still hold, read a page of 100 at a time
    up to _FORCE_PUSH_PAGES. Any doubt raises, so the evidence is unbound
    rather than missing a count. The listing is whole when its last page says
    `hasNextPage: false`: the connection's totalCount counts every timeline
    item, not only the itemTypes asked for, so no count checks it."""
    bm = _bm()
    owner, name = repo.split("/", 1)
    nodes: list[Any] = []
    cursor = None
    for _ in range(_FORCE_PUSH_PAGES):
        args = [
            "api",
            "graphql",
            "-f",
            f"query={_FORCE_PUSHES_QUERY}",
            "-f",
            f"o={owner}",
            "-f",
            f"r={name}",
            "-F",
            f"n={number}",
        ]
        if cursor is not None:
            args += ["-f", f"c={cursor}"]
        data = bm.gh_json_graphql(args, label=f"#{number} force pushes")
        items = json_object(
            dig(data, "data", "repository", "pullRequest", "timelineItems")
        )
        page = items.get("nodes")
        info = json_object(items.get("pageInfo"))
        if not is_json_array(page):
            raise RuntimeError(f"#{number} force pushes: unread")
        nodes.extend(page)
        more = info.get("hasNextPage")
        if more is False:
            break
        cursor = info.get("endCursor")
        if more is not True or not isinstance(cursor, str) or not cursor:
            raise RuntimeError(f"#{number} force pushes: unread or incomplete")
    else:
        raise RuntimeError(f"#{number} force pushes: past {_FORCE_PUSH_PAGES} pages")
    heads = []
    for node in nodes:
        if not isinstance(node, dict) or "beforeCommit" not in node:
            raise RuntimeError(f"#{number} force pushes: unread")
        oid = json_object(node["beforeCommit"]).get("oid")
        if oid is not None:
            heads.append(str(oid))
    return heads


def _pending_edit_comments(comments: Any) -> dict[str, dict[str, Any]]:
    pending: dict[str, dict[str, Any]] = {}
    for comment in comments:
        if not is_json_object(comment):
            continue
        if json_object(comment.get("user")).get("login") not in _LANE_AUTHORS:
            continue
        created, updated = comment.get("created_at"), comment.get("updated_at")
        if isinstance(created, str) and created and created == updated:
            comment["edit"] = {"lastEditedAt": None}
        elif isinstance(comment.get("node_id"), str):
            pending[comment["node_id"]] = comment
    return pending


def _apply_edit_batch(
    batch: list[str], pending: dict[str, dict[str, Any]], label: str
) -> bool:
    args = ["api", "graphql", "-f", f"query={_EDITS_QUERY}"]
    for node in batch:
        args.extend(["-f", f"ids[]={node}"])
    try:
        data = _bm().gh_json_graphql(args, label=f"{label} comment edits")
    except Exception:
        return False
    nodes = json_object(json_object(data).get("data")).get("nodes")
    if not is_json_array(nodes):
        return False
    for node in nodes:
        if (
            is_json_object(node)
            and node.get("id") in pending
            and "lastEditedAt" in node
        ):
            pending[node["id"]]["edit"] = {
                "lastEditedAt": node["lastEditedAt"],
                "editor": node.get("editor"),
                "history": node.get("userContentEdits"),
            }
    return True


def _attach_edits(comments: Any, label: str) -> None:
    """Give each lane-author comment the `edit` record `bind()` reads
    (babysit_review_evidence._edited_by_another): unedited when REST's
    `updated_at` equals `created_at`, else GraphQL's `lastEditedAt` and
    `editor`, with its `userContentEdits` as `history`
    (babysit_review_evidence._marker_revisions), read 100 node ids at a time.
    A comment whose record cannot be read gets none, so `bind()` holds it
    unproven."""
    if not is_json_array(comments):
        return
    pending = _pending_edit_comments(comments)
    ids = list(pending)
    for start in range(0, len(ids), 100):
        if not _apply_edit_batch(ids[start : start + 100], pending, label):
            return


def _lane_checker(
    repo: str, number: int, read_env: Mapping[str, str] | None
) -> lane_binding.Check:
    """One pull request's lane-binding checker, reading with `read_env`: the
    lane token holds no Actions permission."""
    return _bm().lane_binding_checker(repo, number, _LANE_WORKFLOWS, read_env)


def _attach_lane_bindings(
    check: lane_binding.Check, comments: Any, threads: Any
) -> None:
    """Give each github-actions[bot] issue comment, and each thread's first
    comment, that ends in a lane footer and carries a binding the checker's
    verdict (`babysit_lane_binding.VERDICT`), which `bind()` reads. A
    comment with no binding is left for `bind()`'s legacy rule and costs no
    read. A failed read raises."""
    bm = _bm()
    for comment in comments if is_json_array(comments) else ():
        if (
            is_json_object(comment)
            and json_object(comment.get("user")).get("login")
            in bm.review_evidence.ACTIONS_LOGINS
            and lane_binding.binding_of(comment.get("body")) is not None
        ):
            comment[lane_binding.VERDICT] = check(
                lane_binding.issue_comment_view(comment)
            )
    for thread in threads if is_json_array(threads) else ():
        first = json_array(json_object(thread).get("comments"))[:1]
        for comment in first:
            if (
                is_json_object(comment)
                and json_object(comment.get("author")).get("login")
                in bm.review_evidence.ACTIONS_LOGINS
                and lane_binding.binding_of(comment.get("body")) is not None
            ):
                comment[lane_binding.VERDICT] = check(
                    lane_binding.review_comment_view(comment)
                )


def _head_file(repo: str, head: str) -> Callable[[str, str], str | None]:
    """`bind()`'s `head_file`: a file's text at `head`, or None only when the
    comparison from the thread's commit lists it removed. A rename, a capped
    file list or any other failure raises, so the thread keeps its human test.
    After the first failed read (a refused or rate-limited contents or
    comparison read) every later call raises without a read: it is never sent
    again, however many threads or candidate heads
    (review_evidence._carried_blocking) ask. `HeadFileUnproven` is a verdict
    about its own path and latches nothing."""
    bm = _bm()
    cache: dict[tuple[str, str], str | None] = {}
    failed: list[str] = []

    def read(path: str, original: str) -> str | None:
        if (path, original) in cache:
            return cache[(path, original)]
        if failed:
            raise RuntimeError(f"head-file-not-read-after:{failed[0]}")
        try:
            text = _read_head_file(path, original)
        except HeadFileUnproven:
            raise
        except Exception as exc:
            failed.append(str(exc))
            raise
        cache[(path, original)] = text
        return text

    def _read_head_file(path: str, original: str) -> str | None:
        proc = bm.gh_capture(
            [
                "api",
                "-H",
                "Accept: application/vnd.github.raw",
                f"repos/{repo}/contents/{quote(path)}?ref={head}",
            ]
        )
        if proc.returncode == 0:
            return proc.stdout
        if bm.gh_http_status(proc.stderr or "") != 404:
            raise RuntimeError(f"head-file-unread:{path}")
        files = json_object(
            bm.gh_json(["api", f"repos/{repo}/compare/{original}...{head}"])
        ).get("files")
        # The comparison lists at most 300 files; a full page may hide one:
        # https://docs.github.com/en/rest/commits/commits#compare-two-commits
        if (
            not is_json_array(files)
            or len(files) >= 300
            or not any(
                is_json_object(item)
                and item.get("filename") == path
                and item.get("status") == "removed"
                for item in files
            )
        ):
            raise HeadFileUnproven(f"head-file-unproven:{path}")
        return None

    return read


__all__ = [
    "_attach_edits",
    "_attach_lane_bindings",
    "_force_pushed_heads",
    "_head_file",
    "_lane_checker",
]
