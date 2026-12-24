from __future__ import annotations

import hashlib
import importlib
import json
import re
import sys
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, is_json_object, json_array, json_object
from babysit_verify_evidence_constants import (
    ACTIONS_BOT_ID,
    ADMISSION_RECORD_MARKER,
    AGENT_READY_LABEL,
    BRIEF_HOLD_RE,
    HEX64_RE,
    INTAKE_OUTCOME_RE,
    JUDGED_RE,
    LANES_APP_IDENTITY,
    MAX_SAFE_INTEGER,
    OWN_AGENT_DEFAULT_IDENTITIES,
    PATCH_CAP_STOP_LINE,
    SIZE_FIELD_KEY,
    SOURCE_LABEL_RE,
    SOURCE_PREFIX_RE,
    SPLIT_CHILD_MARKER,
    UNTRUSTED_PROVENANCE_LABEL,
    VERDICT_CLEAR,
    VERDICT_CLEAR_OUTCOMES,
    VERDICT_CLEARED,
    VERDICT_HEADING,
    VERDICT_MARKER,
)
from babysit_verify_evidence_models import _UnreadableError
from babysit_verify_evidence_trust_rules import is_bot_actor


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def _text_sha256(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8", "surrogatepass")).hexdigest()


def own_agent_ids(section: Any, app_id: int | None) -> frozenset[int]:
    if section is None:
        section = {}
    if not is_json_object(section):
        raise _UnreadableError("admission rules: `own-agents` is not an object")
    identities = section.get("identities", list(OWN_AGENT_DEFAULT_IDENTITIES))
    if not is_json_array(identities) or not all(
        i == LANES_APP_IDENTITY or (type(i) is int and 0 < i <= MAX_SAFE_INTEGER)
        for i in identities
    ):
        raise _UnreadableError("admission rules: `own-agents.identities` is malformed")
    named = {app_id if i == LANES_APP_IDENTITY else i for i in identities}
    return frozenset(i for i in named if i is not None and i != ACTIONS_BOT_ID)


def own_agent_text(issue: Any, ids: frozenset[int]) -> bool:
    issue = json_object(issue)
    author = json_object(issue.get("author"))
    return (
        author.get("__typename") == "Bot"
        and author.get("databaseId") in ids
        and (
            issue.get("lastEditedAt") is None
            or is_bot_actor(issue.get("editor"), author.get("databaseId"))
        )
    )


def one_source_label(names: list[Any]) -> bool:
    found = [n for n in names if SOURCE_PREFIX_RE.match(str(n))]
    return len(found) == 1 and SOURCE_LABEL_RE.fullmatch(str(found[0])) is not None


def own_agent_filing(issue: Any, ids: frozenset[int]) -> bool:
    issue = json_object(issue)
    labels = json_object(issue.get("labels"))
    nodes = labels.get("nodes")
    return (
        own_agent_text(issue, ids)
        and not str(issue.get("body") or "").startswith(SPLIT_CHILD_MARKER)
        and is_json_array(nodes)
        and labels.get("totalCount") == len(nodes)
        and one_source_label([json_object(n).get("name") for n in nodes])
    )


def admission_record(comments: list[Any], app_id: int) -> dict[str, Any] | None:
    found: list[tuple[float, dict[str, Any]]] = []
    for comment in map(json_object, comments):
        text = comment.get("body")
        if (
            not is_bot_actor(comment.get("author"), app_id)
            or not isinstance(text, str)
            or not text.startswith(ADMISSION_RECORD_MARKER)
        ):
            continue
        try:
            parsed = json.loads(text[len(ADMISSION_RECORD_MARKER) + 1 :])
        except ValueError:
            parsed = None
        record = json_object(parsed)
        actor = record.get("actor_id")
        canonical = (
            ADMISSION_RECORD_MARKER
            + "\n"
            + json.dumps(
                {
                    "v": 1,
                    "actor_id": actor,
                    "title_sha256": record.get("title_sha256"),
                    "body_sha256": record.get("body_sha256"),
                },
                separators=(",", ":"),
            )
        )
        at = _event_time(comment.get("createdAt"))
        edited = comment.get("lastEditedAt")
        if (
            record.get("v") != 1
            or type(record.get("v")) is not int
            or type(actor) is not int
            or abs(actor) > MAX_SAFE_INTEGER
            or not all(
                isinstance(record.get(key), str)
                and HEX64_RE.fullmatch(record[key]) is not None
                for key in ("title_sha256", "body_sha256")
            )
            or canonical != text
            or at is None
            or (edited is not None and edited != comment.get("createdAt"))
        ):
            raise ValueError("an admission record is not one as written")
        found.append((at, record))
    return max(found, key=lambda item: item[0])[1] if found else None


def hold_roles(repo: str) -> tuple[str, ...]:
    owner, _, name = repo.partition("/")
    return _ve().postmerge._hold_roles(owner, name)


def binding_hold_labels(repo: str) -> tuple[str, ...]:
    owner, _, name = repo.partition("/")
    return _ve().postmerge._hold_labels(owner, name)


def briefed_issue(issue: Any, app_id: int | None, holds: Iterable[str] = ()) -> bool:
    issue = json_object(issue)
    labels = json_object(issue.get("labels"))
    nodes = labels.get("nodes")
    if (
        app_id is None
        or not is_bot_actor(issue.get("author"), app_id)
        or not is_json_array(nodes)
        or labels.get("totalCount") != len(nodes)
    ):
        return False
    held = {
        name.casefold()
        for name in (
            *_ve().merge_policy.HOLD_STATES,
            *holds,
            UNTRUSTED_PROVENANCE_LABEL,
        )
    }
    body = issue.get("body") if isinstance(issue.get("body"), str) else ""
    title = issue.get("title") if isinstance(issue.get("title"), str) else ""
    if any(str(json_object(n).get("name")).casefold() in held for n in nodes) or (
        BRIEF_HOLD_RE.search(body) is not None
    ):
        return False
    comments = json_array(json_object(issue.get("comments")).get("nodes"))
    try:
        record = admission_record(comments, app_id)
    except ValueError:
        return False
    return (
        record is not None
        and record["title_sha256"] == _text_sha256(title)
        and record["body_sha256"] == _text_sha256(body)
    ) or triage_briefed(comments, app_id, title, body)


def triage_briefed(comments: list[Any], app_id: int, title: str, body: str) -> bool:
    own = next(
        (
            comment
            for comment in map(json_object, comments)
            if is_bot_actor(comment.get("author"), app_id)
            and isinstance(comment.get("body"), str)
            and comment["body"].startswith(VERDICT_MARKER + "\n")
        ),
        None,
    )
    if own is None or (
        own.get("lastEditedAt") is not None
        and not is_bot_actor(own.get("editor"), app_id)
    ):
        return False
    lines = own["body"].split("\n")
    stamp = JUDGED_RE.fullmatch(lines[-1])
    if lines[1] == VERDICT_HEADING:
        verdict, clear = (lines[2] if len(lines) > 2 else ""), VERDICT_CLEARED
    else:
        verdict, clear = lines[1], VERDICT_CLEAR
    return (
        any(verdict.startswith(clear + outcome) for outcome in VERDICT_CLEAR_OUTCOMES)
        and stamp is not None
        and stamp[1] == _text_sha256(title)
        and stamp[2] == _text_sha256(body)
    )


def _field_rows(text: str, key: str) -> dict[str, str]:
    mp = _ve().merge_policy
    try:
        return mp._records_below(text, key)
    except mp.PolicyReadError as exc:
        raise _UnreadableError(f"{key}: {exc}") from exc


def _is_field_id(value: str) -> bool:
    return value.isascii() and value.isdigit()


def size_field(text: str) -> dict[str, Any]:
    rows = _field_rows(text, SIZE_FIELD_KEY)
    field_id = rows.get("field-id", "")
    prefix = "options."
    options = {
        key.removeprefix(prefix): value
        for key, value in rows.items()
        if key.startswith(prefix)
    }
    if not _is_field_id(field_id) or not options:
        raise _UnreadableError(f"{SIZE_FIELD_KEY}: no field id and options")
    return {"id": int(field_id), "options": options}


def counted_size(
    values: list[Any],
    events: list[Any],
    size: dict[str, Any],
    trusted: Callable[[int], bool],
) -> str | None:
    row = next(
        (r for r in map(json_object, values) if r.get("issue_field_id") == size["id"]),
        None,
    )
    setter = None
    for event in map(json_object, events):
        field_id = json_object(event.get("issueField")).get("fullDatabaseId")
        if field_id == str(size["id"]):
            removed = event.get("__typename") == "IssueFieldRemovedEvent"
            setter = (
                None if removed else json_object(event.get("actor")).get("databaseId")
            )
    if row is None or type(setter) is not int or not trusted(setter):
        return None
    return size["options"].get(
        str(json_object(row.get("single_select_option")).get("id"))
    )


def _event_time(text: Any) -> float | None:
    try:
        return datetime.fromisoformat(text).timestamp()
    except (TypeError, ValueError):
        return None


def status_field(text: str) -> dict[str, Any] | None:
    key = _ve().merge_policy.ISSUE_STATUS_KEY
    rows = _field_rows(text, key)
    if not rows:
        return None
    field_id = rows.get("field-id", "")
    if not _is_field_id(field_id):
        raise _UnreadableError(f"{key}: no field id")
    return {
        "id": int(field_id),
        "since": _event_time(rows.get("field-events-since")),
    }


@dataclass(frozen=True)
class _PatchCapRequest:
    comments: list[Any]
    events: list[Any]
    humans: frozenset[int]
    app_id: int | None
    field_events: list[Any] | None = None
    status: dict[str, Any] | None = None


def patch_cap_stopped(*args: Any, **kwargs: Any) -> bool:
    req = _PatchCapRequest(*args, **kwargs)
    cutoff, field = float("inf"), None
    if req.status is not None:
        since = req.status["since"]
        cutoff = float("-inf") if since is None else since
        field = str(req.status["id"])
    added = [
        at
        for event in map(json_object, req.events)
        if event.get("event") == "labeled"
        and json_object(event.get("label")).get("name") == AGENT_READY_LABEL
        and json_object(event.get("actor")).get("id") in req.humans
        and (at := _event_time(event.get("created_at"))) is not None
        and at < cutoff
    ]
    for event in map(json_object, req.field_events or []):
        kind = event.get("__typename")
        actor = json_object(event.get("actor"))
        if (
            field is not None
            and kind in ("IssueFieldAddedEvent", "IssueFieldChangedEvent")
            and json_object(event.get("issueField")).get("fullDatabaseId") == field
            and event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")
            == AGENT_READY_LABEL
            and actor.get("__typename") == "User"
            and actor.get("databaseId") in req.humans
            and (at := _event_time(event.get("createdAt"))) is not None
        ):
            added.append(at)
    reset = max(added, default=float("-inf"))

    def stopped(comment: dict[str, Any]) -> bool:
        rows = re.split(r"\r?\n", str(comment.get("body") or ""))
        author = json_object(comment.get("user")).get("id")
        at = _event_time(comment.get("created_at"))
        return (
            req.app_id is not None
            and author is not None
            and str(author) == str(req.app_id)
            and INTAKE_OUTCOME_RE.fullmatch(rows[0]) is not None
            and len(rows) > 1
            and rows[1].startswith(PATCH_CAP_STOP_LINE)
            and at is not None
            and at > reset
        )

    return any(stopped(comment) for comment in map(json_object, req.comments))


__all__ = [
    "_event_time",
    "admission_record",
    "binding_hold_labels",
    "briefed_issue",
    "counted_size",
    "hold_roles",
    "one_source_label",
    "own_agent_filing",
    "own_agent_ids",
    "own_agent_text",
    "patch_cap_stopped",
    "size_field",
    "status_field",
    "triage_briefed",
]
