from __future__ import annotations

import importlib
import re
import sys
from types import ModuleType
from typing import Any, TypeGuard

from babysit_util import is_json_array, json_array, json_object
from babysit_verify_evidence_constants import (
    ACTIONS_BOT_ID,
    DRIFT_MARKER_RE,
    MAIN_RED_MARKER_RE,
    MAIN_RED_TITLE,
    SCHEDULE_MARKER_RE,
    VENDORED_ROW_ID_RE,
    VENDORED_ROW_RE,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def is_bot_actor(actor: Any, bot_id: Any) -> bool:
    actor = json_object(actor)
    return actor.get("__typename") == "Bot" and actor.get("databaseId") == bot_id


def recurring_row(issue: Any, schedule: Any) -> bool:
    issue = json_object(issue)
    body = issue.get("body")
    marks = SCHEDULE_MARKER_RE.findall(body) if isinstance(body, str) else []
    if not is_bot_actor(issue.get("author"), ACTIONS_BOT_ID) or len(marks) != 1:
        return False
    rows = [
        row
        for row in map(json_object, json_array(json_object(schedule).get("items")))
        if row.get("id") == marks[0]
    ]
    return (
        len(rows) == 1
        and isinstance(rows[0].get("title"), str)
        and rows[0]["title"] != ""
    )


def actions_bot_only(issue: Any) -> bool:
    issue = json_object(issue)
    return is_bot_actor(issue.get("author"), ACTIONS_BOT_ID) and (
        issue.get("lastEditedAt") is None
        or is_bot_actor(issue.get("editor"), ACTIONS_BOT_ID)
    )


def drift_issue(issue: Any) -> str | None:
    issue = json_object(issue)
    body = issue.get("body")
    if not actions_bot_only(issue) or not isinstance(body, str):
        return None
    lines = body.split("\n", 2)
    if len(lines) < 2:
        return None
    marker_line = lines[0].removesuffix("\r")
    match = DRIFT_MARKER_RE.fullmatch(marker_line)
    if match is None:
        return None
    lead = lines[1].removesuffix("\r")
    if lead != f"Upstream `{match[1]}` no longer matches the copy vendored here.":
        return None
    return match[1]


def main_red_incident(issue: Any) -> bool:
    issue = json_object(issue)
    body = issue.get("body")
    return (
        actions_bot_only(issue)
        and issue.get("title") == MAIN_RED_TITLE
        and isinstance(body, str)
        and MAIN_RED_MARKER_RE.fullmatch(body.split("\n", 1)[0]) is not None
    )


def _whole_listing(files: Any) -> TypeGuard[list[Any]]:
    return is_json_array(files) and 0 < len(files) < _ve().COMPARE_FILES_CAP


def vendored_plugin(text: Any, id: str) -> str | None:
    if not isinstance(text, str):
        return None
    lines = [
        line
        for line in text.split("\n")
        if (head := VENDORED_ROW_ID_RE.match(line)) and head[1] == id
    ]
    rows = [row for line in lines if (row := VENDORED_ROW_RE.fullmatch(line))]
    if not rows or len(rows) != len(lines):
        return None
    plugins = {row[2] for row in rows}
    if len(plugins) != 1 or not all(row[3] for row in rows):
        return None
    return plugins.pop()


VENDORED_UNSAFE = frozenset(
    {"scripts", "hooks", "lib", ".claude-plugin", ".mcp.json", "evals", "..", "."}
)
VENDOR_INERT_RE = re.compile(r".*\.(?:md|jsonc)|LICENSE")


def vendored_path(plugin: Any, name: Any) -> bool:
    if not isinstance(plugin, str) or not isinstance(name, str):
        return False
    fragment = f".changes/{plugin}/"
    if name.startswith(fragment):
        return re.fullmatch(r"[^/]+\.md", name[len(fragment) :]) is not None
    parts = name.split("/")
    vendored = "vendor" in parts[4:-1]
    procedure = (len(parts) > 3 and parts[3] == "update" and not vendored) or parts[
        -2:
    ] == [
        "actions",
        "update.md",
    ]
    return (
        name.startswith(f"plugins/{plugin}/skills/")
        and len(parts) > 4
        and all(part and part not in VENDORED_UNSAFE for part in parts)
        and not procedure
        and (
            VENDOR_INERT_RE.fullmatch(parts[-1]) is not None
            if vendored
            else name.endswith(".md")
        )
    )


SKILL_FILE_RE = re.compile(r"plugins/[^/]+/skills/(?:[^/]+/)+SKILL\.md", re.IGNORECASE)
SKILL_READS_MAX = 10
SYNC_STAMP_RE = re.compile(
    r' {2}(upstream-version|upstream-sha|synced): ("?)[\w./@:+-]+\2', re.ASCII
)
PRECOMPUTE_FENCE_RE = re.compile(r"(?:`{3,}|~{3,})\s*!")


def skill_file(name: Any) -> bool:
    return (
        isinstance(name, str)
        and SKILL_FILE_RE.fullmatch(name) is not None
        and "vendor" not in name.split("/")[4:-1]
    )


def _skill_surface(text: Any) -> tuple[list[str], list[str]] | None:
    lines = text.split("\n") if isinstance(text, str) else []
    if not lines or lines[0] != "---" or "---" not in lines[1:]:
        return None
    end = lines.index("---", 1)
    if any(PRECOMPUTE_FENCE_RE.search(line) for line in lines):
        return None
    front = [
        line[: line.index(":") + 1] if SYNC_STAMP_RE.fullmatch(line) else line
        for line in lines[1:end]
    ]
    return front, [line for line in lines[end + 1 :] if "!`" in line]


def skill_text_safe(base: Any, head: Any) -> bool:
    before = _skill_surface(base)
    return before is not None and before == _skill_surface(head)


def _vendored_skill_safe(
    file: dict[str, Any], texts: dict[str, tuple[str, str]]
) -> bool:
    if skill_file(file.get("previous_filename")):
        return False
    name = file.get("filename")
    if not skill_file(name):
        return True
    pair = texts.get(name)
    return (
        file.get("status") == "modified" and pair is not None and skill_text_safe(*pair)
    )


def vendored_scope(
    files: Any, plugin: str, texts: dict[str, tuple[str, str]] | None = None
) -> bool:
    if not _whole_listing(files):
        return False

    def inside(path: Any) -> bool:
        return vendored_path(plugin, path)

    return all(
        inside(file.get("filename"))
        and ("previous_filename" not in file or inside(file["previous_filename"]))
        and _vendored_skill_safe(file, texts or {})
        for file in map(json_object, files)
    )


__all__ = [
    "PRECOMPUTE_FENCE_RE",
    "SKILL_FILE_RE",
    "SKILL_READS_MAX",
    "SYNC_STAMP_RE",
    "VENDORED_UNSAFE",
    "VENDOR_INERT_RE",
    "_skill_surface",
    "_vendored_skill_safe",
    "actions_bot_only",
    "drift_issue",
    "main_red_incident",
    "recurring_row",
    "skill_file",
    "skill_text_safe",
    "vendored_path",
    "vendored_plugin",
    "vendored_scope",
]
