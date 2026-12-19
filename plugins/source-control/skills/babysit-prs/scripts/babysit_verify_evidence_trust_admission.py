"""Own-agent admission, triage verdict, issue size, and patch-cap trust predicates."""

from __future__ import annotations

import importlib
import json
import re
import sys
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, is_json_object, json_object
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


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def own_agent_ids(section: Any, app_id: int | None) -> frozenset[int]:
    """admit.mjs ownAgentIds over `own-agents` (`section`, the rules file's
    value, a missing one the default list), `lanes-app` standing for the lanes
    App's id `app_id`. github-actions[bot] never counts, listed or not: any
    workflow on GITHUB_TOKEN acts as it, so its filings can quote outside
    text. A list admit.mjs loadRules refuses raises `_Unreadable`."""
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
    """admit.mjs ownAgentText: a Bot in `ids` wrote `issue` and no account but
    that Bot last edited it. Pure."""
    issue = json_object(issue)
    author = json_object(issue.get("author"))
    editor = json_object(issue.get("editor"))
    return (
        author.get("__typename") == "Bot"
        and author.get("databaseId") in ids
        and (
            issue.get("lastEditedAt") is None
            or (
                editor.get("__typename") == "Bot"
                and editor.get("databaseId") == author.get("databaseId")
            )
        )
    )


def one_source_label(names: list[Any]) -> bool:
    """Whether `names` hold exactly one `source:` label and it is well formed
    (admit.mjs sourceLabels and SOURCE_LABEL). Both patterns fold ASCII case
    only, as JavaScript's `i` flag folds these letters: Python's own folding
    would take U+017F for `s`. Pure."""
    found = [n for n in names if SOURCE_PREFIX_RE.match(str(n))]
    return len(found) == 1 and SOURCE_LABEL_RE.fullmatch(str(found[0])) is not None


def own_agent_filing(issue: Any, ids: frozenset[int]) -> bool:
    """Whether `issue` (as `OWN_AGENT_ISSUE_QUERY` reads it) is an own-agent
    filing as admit.mjs decide takes one, Size apart (`counted_size`): its
    body is own-agent text, it opens with no size-split child marker, and its
    whole label list holds one `source:` label. Pure."""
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
    """lib/admission-record.mjs readAdmissionRecord over GraphQL comment
    nodes: the newest record the lanes App (a Bot whose id is `app_id`)
    posted, or None. An App comment opening with the marker that is not a
    canonical, never edited record raises ValueError. Pure."""
    found: list[tuple[float, dict[str, Any]]] = []
    event_time = _ve()._event_time
    for comment in map(json_object, comments):
        author = json_object(comment.get("author"))
        text = comment.get("body")
        if (
            author.get("__typename") != "Bot"
            or author.get("databaseId") != app_id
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
        at = event_time(comment.get("createdAt"))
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
    """The hold role names for `repo` as the tracker seam holds them: the
    human-gated and owner-decision role labels its tracker binding maps,
    each with its role's default name. A failed binding read raises
    `PostMergeReadError`, never a default that could miss a mapped name."""
    owner, _, name = repo.partition("/")
    return _ve().postmerge._hold_roles(owner, name)


def binding_hold_labels(repo: str) -> tuple[str, ...]:
    """The tracker binding's `config.hold_labels` for `repo`, or () when it
    lists none. A failed binding read raises `PostMergeReadError`."""
    owner, _, name = repo.partition("/")
    return _ve().postmerge._hold_labels(owner, name)


def briefed_issue(issue: Any, app_id: int | None, holds: Iterable[str] = ()) -> bool:
    """Whether intake briefed `issue` (as `BRIEFED_ISSUE_QUERY` reads it) and
    no one holds it: the lanes App (`app_id`) filed it, its newest admission
    record (`admission_record`) or intake-triage's verdict (`triage_briefed`)
    names its current title and body by sha256 (a malformed App record counts
    neither), its labels read whole hold no `HOLD_STATES` state, none of
    `holds` (the hold role names, `hold_roles`, and the binding's hold labels,
    `binding_hold_labels`) and not `UNTRUSTED_PROVENANCE_LABEL`, each matched
    in any letter case, and its body has no `hold:` line (`BRIEF_HOLD_RE`).
    These labels hold whatever the issue's Work status is, unlike the merge check (`issue_hold_refusal`), where a
    set Work status alone decides for a label `models.issue-status` maps.
    Pure."""
    ve = _ve()
    issue = json_object(issue)
    author = json_object(issue.get("author"))
    labels = json_object(issue.get("labels"))
    nodes = labels.get("nodes")
    if (
        app_id is None
        or author.get("__typename") != "Bot"
        or author.get("databaseId") != app_id
        or not is_json_array(nodes)
        or labels.get("totalCount") != len(nodes)
    ):
        return False
    held = {
        name.casefold()
        for name in (*ve.merge_policy.HOLD_STATES, *holds, UNTRUSTED_PROVENANCE_LABEL)
    }
    body = issue.get("body") if isinstance(issue.get("body"), str) else ""
    title = issue.get("title") if isinstance(issue.get("title"), str) else ""
    if any(str(json_object(n).get("name")).casefold() in held for n in nodes) or (
        BRIEF_HOLD_RE.search(body) is not None
    ):
        return False
    comments = json_object(issue.get("comments")).get("nodes")
    try:
        record = ve.admission_record(
            comments if is_json_array(comments) else [], app_id
        )
    except ValueError:
        return False

    def digest(text: str) -> str:
        return ve.hashlib.sha256(text.encode("utf-8", "surrogatepass")).hexdigest()

    return (
        record is not None
        and record["title_sha256"] == digest(title)
        and record["body_sha256"] == digest(body)
    ) or ve.triage_briefed(
        comments if is_json_array(comments) else [], app_id, title, body
    )


def triage_briefed(comments: list[Any], app_id: int, title: str, body: str) -> bool:
    """admit.mjs triageBriefed over GraphQL comment nodes: the first lanes App
    (`app_id`) comment opening with `VERDICT_MARKER`, last edited by none or
    the App, whose verdict line opens with `VERDICT_CLEAR` (second line) or,
    under a `VERDICT_HEADING` second line, `VERDICT_CLEARED` (third line),
    then one of `VERDICT_CLEAR_OUTCOMES`, and whose last line (`JUDGED_RE`)
    names `title` and `body` by sha256. Pure.

    The owner's standing rule and its triage-verdict reading: row L318 of
    `docs/owner-decisions.md` in the org's architecture repository, and that
    repository's pull request 167."""

    def app(actor: Any) -> bool:
        actor = json_object(actor)
        return actor.get("__typename") == "Bot" and actor.get("databaseId") == app_id

    own = next(
        (
            comment
            for comment in map(json_object, comments)
            if app(comment.get("author"))
            and isinstance(comment.get("body"), str)
            and comment["body"].startswith(VERDICT_MARKER + "\n")
        ),
        None,
    )
    if own is None or (
        own.get("lastEditedAt") is not None and not app(own.get("editor"))
    ):
        return False
    lines = own["body"].split("\n")
    stamp = JUDGED_RE.fullmatch(lines[-1])
    if lines[1] == VERDICT_HEADING:
        verdict, clear = (lines[2] if len(lines) > 2 else ""), VERDICT_CLEARED
    else:
        verdict, clear = lines[1], VERDICT_CLEAR

    def digest(text: str) -> str:
        return _ve().hashlib.sha256(text.encode("utf-8", "surrogatepass")).hexdigest()

    return (
        any(verdict.startswith(clear + outcome) for outcome in VERDICT_CLEAR_OUTCOMES)
        and stamp is not None
        and stamp[1] == digest(title)
        and stamp[2] == digest(body)
    )


def size_field(text: str) -> dict[str, Any]:
    """The Size field's id and option map in the pipeline config `text`.
    Raises `_Unreadable` when the config names none."""
    mp = _ve().merge_policy
    try:
        rows = mp._records_below(text, SIZE_FIELD_KEY)
    except mp.PolicyReadError as exc:
        raise _UnreadableError(f"{SIZE_FIELD_KEY}: {exc}") from exc
    field_id = rows.get("field-id", "")
    prefix = "options."
    options = {
        key.removeprefix(prefix): value
        for key, value in rows.items()
        if key.startswith(prefix)
    }
    if not field_id.isascii() or not field_id.isdigit() or not options:
        raise _UnreadableError(f"{SIZE_FIELD_KEY}: no field id and options")
    return {"id": int(field_id), "options": options}


def counted_size(
    values: list[Any],
    events: list[Any],
    size: dict[str, Any],
    trusted: Callable[[int], bool],
) -> str | None:
    """The Size key work-unblock's issueVerdict reads for admission: the
    option `values` (REST issue-field-values rows) hold for the field `size`
    names, when the newest of `events` (the field's timeline, oldest first)
    set it and `trusted` takes that account; else None, never a default. Pure
    but for `trusted`."""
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
    """The epoch seconds of GitHub timestamp `text`, or None for what
    JavaScript's Date.parse would read as NaN. Pure."""
    try:
        return datetime.fromisoformat(text).timestamp()
    except (TypeError, ValueError):
        return None


def status_field(text: str) -> dict[str, Any] | None:
    """The Work status field's id and `field-events-since` cutoff (epoch
    seconds, None when unset or no time) in the pipeline config `text`, or
    None when it holds no `models.issue-status` block, so status lives in
    labels. Raises `_Unreadable` on a block with no field id."""
    ve = _ve()
    mp = ve.merge_policy
    key = mp.ISSUE_STATUS_KEY
    try:
        rows = mp._records_below(text, key)
    except mp.PolicyReadError as exc:
        raise _UnreadableError(f"{key}: {exc}") from exc
    if not rows:
        return None
    field_id = rows.get("field-id", "")
    if not field_id.isascii() or not field_id.isdigit():
        raise _UnreadableError(f"{key}: no field id")
    return {
        "id": int(field_id),
        "since": ve._event_time(rows.get("field-events-since")),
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
    """admit.mjs patchCapStopped: whether the lanes App's report-outcome
    comment routed a scan-refused-patch stop to intake after a listed human
    last added agent-ready. The App's own adds do not reset it. `comments` and
    `events` are the issue's REST comments and events. With `status`
    (`status_field`), as read-status.mjs statusEvents and admission-record.mjs
    personAdmissions read it: a label add counts only before its cutoff, and a
    listed human's set of that field to agent-ready in `field_events` (the
    Work status query's timeline nodes) resets the stop too. Pure."""
    req = _PatchCapRequest(*args, **kwargs)
    event_time = _ve()._event_time
    since = None if req.status is None else req.status["since"]
    cutoff = (
        float("inf")
        if req.status is None
        else float("-inf")
        if since is None
        else since
    )
    field = None if req.status is None else str(req.status["id"])
    added = [
        at
        for event in map(json_object, req.events)
        if event.get("event") == "labeled"
        and json_object(event.get("label")).get("name") == AGENT_READY_LABEL
        and json_object(event.get("actor")).get("id") in req.humans
        and (at := event_time(event.get("created_at"))) is not None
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
            and (at := event_time(event.get("createdAt"))) is not None
        ):
            added.append(at)
    reset = max(added, default=float("-inf"))

    def stopped(comment: dict[str, Any]) -> bool:
        rows = re.split(r"\r?\n", str(comment.get("body") or ""))
        author = json_object(comment.get("user")).get("id")
        at = event_time(comment.get("created_at"))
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
    "hold_roles",
    "counted_size",
    "one_source_label",
    "own_agent_filing",
    "own_agent_ids",
    "own_agent_text",
    "patch_cap_stopped",
    "size_field",
    "status_field",
    "triage_briefed",
]
