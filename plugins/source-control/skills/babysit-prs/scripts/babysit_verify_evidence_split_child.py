"""Split-child task-list and scope-target spec trust rules."""

from __future__ import annotations

import re
from typing import Any

from babysit_util import is_json_array, json_object
from babysit_verify_evidence_constants import (
    JS_SPACE,
    REFINE_MARKER,
    SPLIT_CHILD_MARKER,
    SPLIT_PART_RE,
    SPLIT_SOURCE_RE,
)

SCOPE_PREFIX = "Scope: "
SCOPE_BANNED = re.compile(r"[,<>`@#\r\n]")


def split_child_header(
    parent: int,
    part: int,
    parts: int,
    source: tuple[int, str] | None = None,
    scoped: bool = False,
) -> str:
    """size-split.mjs splitChildHeader: the fixed header of part `part` of
    `parts` a size split files from issue `parent`, with size-split.mjs
    splitSourceLine when `source` (id, updated_at) is given, and the
    target-subset wording when `scoped`."""
    also = " and intake's refinement comment on it" if source else ""
    copied = (
        f"The done-when lines below are copied from #{parent}{also} as written, "
        "and the Scope line names the targets this part covers."
        if scoped
        else f"The done-when below is copied from #{parent}{also} as written."
    )
    rows = [
        SPLIT_CHILD_MARKER,
        f"Part {part} of {parts} of #{parent}, split at intake (owner Q93). {copied}",
    ]
    if source:
        rows.append(
            f"<!-- size-split refinement={source[0]} updated_at={source[1]} -->"
        )
    return "\n".join([*rows, "", "## Done when", ""])


def ticked_forms(line: str, task_list: str) -> list[str]:
    """size-split.mjs tickedForms: `line`, a task-list line, with its box ticked,
    the one `[ ]` in `task_list` written `[x]` or `[X]`, indent and text
    unchanged. Empty when `task_list` does not hold exactly one `[ ]`."""
    if task_list.count("[ ]") != 1:
        return []
    rest = line.lstrip(JS_SPACE)
    indent = line[: len(line) - len(rest)]
    text = rest[len(task_list) :]
    return [indent + task_list.replace("[ ]", box, 1) + text for box in ("[x]", "[X]")]


def task_text(line: str, task_list: str) -> str:
    """size-split.mjs taskText: `line` without its indent and task-list marker."""
    return line.lstrip(JS_SPACE)[len(task_list) :]


def scope_target(name: str, texts: set[str]) -> bool:
    """2 to 100 characters, no comma, angle bracket, backtick, at sign,
    number sign or line break, no outer space, and verbatim text of one of
    `texts` (task_text)."""
    units = len(name.encode("utf-16-le", "surrogatepass")) // 2
    return (
        2 <= units <= 100
        and name.strip(JS_SPACE) == name
        and not SCOPE_BANNED.search(name)
        and any(name in text for text in texts)
    )


def _is_listed_human(actor: Any, humans: frozenset[int]) -> bool:
    actor = json_object(actor)
    return (
        actor.get("__typename") == "User"
        and type(actor.get("databaseId")) is int
        and actor["databaseId"] in humans
    )


def _human_written(item: dict[str, Any], humans: frozenset[int]) -> bool:
    return _is_listed_human(item.get("author"), humans) and (
        item.get("lastEditedAt") is None or _is_listed_human(item.get("editor"), humans)
    )


def _task_lines(item: dict[str, Any], task_list: str) -> list[str]:
    return [
        line
        for line in str(item.get("body") or "").split("\n")
        if line.lstrip(JS_SPACE).startswith(task_list)
    ]


def _refinement_lines(
    nodes: list[dict[str, Any]],
    parent: dict[str, Any],
    source: tuple[int, str],
    context: tuple[int, frozenset[int], str],
) -> list[str] | None:
    app_id, humans, task_list = context
    newest = next(
        (
            c
            for c in reversed(nodes)
            if json_object(c.get("author")).get("__typename") == "Bot"
            and json_object(c.get("author")).get("databaseId") == app_id
            and str(c.get("body") or "").startswith(REFINE_MARKER)
        ),
        None,
    )
    if (
        newest is None
        or newest.get("lastEditedAt") is not None
        or not _human_written(parent, humans)
    ):
        return None
    updated = newest.get("updatedAt")
    if (
        type(newest.get("databaseId")) is not int
        or newest["databaseId"] != source[0]
        or not isinstance(updated, str)
        or updated not in (newest.get("createdAt"), source[1])
    ):
        return None
    return _task_lines(newest, task_list)


def _parse_split_header(
    body: str, number: int
) -> tuple[str, tuple[int, str] | None] | None:
    rows = body.split("\n")
    part = SPLIT_PART_RE.match(rows[1]) if len(rows) > 1 else None
    if part is None:
        return None
    tag = SPLIT_SOURCE_RE.fullmatch(rows[2]) if len(rows) > 2 else None
    source = (
        (int(tag[1]), tag[2]) if tag and int(float(tag[1])) == int(tag[1]) else None
    )
    scoped = rows[-1].startswith(SCOPE_PREFIX)
    header = (
        f"{split_child_header(number, int(part[1]), int(part[2]), source, scoped)}\n"
    )
    return (header, source) if body.startswith(header) else None


def split_child_body(
    issue: Any, repo: str, humans: frozenset[int], app_id: int | None, task_list: Any
) -> str | None:
    """The body of `issue` (as `SPLIT_CHILD_QUERY` reads it) when it counts
    as the text a size split copied into it, else None: the split-child trust
    rule, whose one home is size-split.mjs splitChildBody. Pure."""
    issue = json_object(issue)
    parent = json_object(issue.get("parent"))
    author = json_object(issue.get("author"))
    comments = json_object(parent.get("comments"))
    nodes = comments.get("nodes")
    number = parent.get("number")
    body = issue.get("body")
    if (
        not isinstance(task_list, str)
        or not task_list
        or type(app_id) is not int
        or author.get("__typename") != "Bot"
        or type(author.get("databaseId")) is not int
        or author["databaseId"] != app_id
        or type(number) is not int
        or json_object(parent.get("repository")).get("nameWithOwner") != repo
        or not is_json_array(nodes)
        or comments.get("totalCount") != len(nodes)
        or not isinstance(body, str)
    ):
        return None
    node_list = [json_object(node) for node in nodes]
    edited = issue.get("lastEditedAt") is not None
    if not _is_listed_human(parent.get("author"), humans) or (
        edited and not _is_listed_human(issue.get("editor"), humans)
    ):
        return None
    parsed = _parse_split_header(body, number)
    if parsed is None:
        return None
    header, source = parsed
    refinement: list[str] = []
    if source is not None:
        loaded = _refinement_lines(
            node_list, parent, source, (app_id, humans, task_list)
        )
        if loaded is None:
            return None
        refinement = loaded
    exact = {
        line
        for item in (parent, *node_list)
        if _human_written(item, humans)
        for line in _task_lines(item, task_list)
    }
    exact.update(refinement)
    allowed = (
        exact | {form for line in exact for form in ticked_forms(line, task_list)}
        if edited
        else exact
    )
    lines = body[len(header) :].split("\n")
    if lines[-1].startswith(SCOPE_PREFIX):
        names = lines.pop()[len(SCOPE_PREFIX) :].split(", ")
        texts = {task_text(line, task_list) for line in exact}
        if len(set(names)) != len(names) or not all(
            scope_target(name, texts) for name in names
        ):
            return None
    return body if lines and all(line in allowed for line in lines) else None


__all__ = [
    "SCOPE_BANNED",
    "SCOPE_PREFIX",
    "scope_target",
    "split_child_body",
    "split_child_header",
    "task_text",
    "ticked_forms",
]
