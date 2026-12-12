"""Post-merge demotion record parsing, filtering, and active-demotion evaluation."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Collection, Iterator, Mapping
from dataclasses import dataclass
from datetime import UTC, datetime
from functools import partial
from types import ModuleType
from typing import Any

from babysit_merge_policy_gh import Permission


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


ISSUES_BY_AUTHOR = (
    "query PolicyIssuesByAuthor($o:String!,$r:String!,$a:String!,$c:String){"
    "repository(owner:$o,name:$r){issues(first:100,after:$c,filterBy:{createdBy:$a}){"
    "pageInfo{hasNextPage endCursor} nodes{number body lastEditedAt}}}}"
)


DEMOTION_FIELDS = (
    "number state body createdAt author{__typename login} "
    "userContentEdits(first:100){totalCount nodes{editedAt deletedAt editor{__typename login} diff}} "
    "timelineItems(itemTypes:[CLOSED_EVENT],last:1){nodes{... on ClosedEvent{"
    "createdAt actor{__typename login} closer{__typename}}}}"
)


DEMOTION_RECORD = (
    "query PolicyDemotionRecord($o:String!,$r:String!,$n:Int!){"
    f"repository(owner:$o,name:$r){{issue(number:$n){{{DEMOTION_FIELDS}}}}}}}"
)


DEMOTION_BATCH = 20


def record_marker(kind: str, sha: str, signal: str) -> str:
    return f"<!-- {kind} sha={sha} signal={signal} -->"


def parse_record_marker(line: str) -> tuple[str, str, str] | None:
    """A record line's kind, SHA and signal; None for any other line."""
    match = _p()._RECORD_LINE.fullmatch(line)
    return None if match is None else (match[1], match[2], match[3])


def red_main_record(line: str) -> str | None:
    """The SHA of a record of a red full run on main, the one kind a later
    green clears (`_recovered_at`). Canary, revert and read-back records lift
    on their own evidence (`_lift`)."""
    record = _p().parse_record_marker(line)
    if (
        record is None
        or record[0] != _p().DEMOTION_KIND
        or record[2] not in ("schedule", "dispatch")
    ):
        return None
    return record[1]


def liftable_record(line: str) -> tuple[str, str] | None:
    """The SHA and signal of a canary, revert or read-back record, which
    `_lift` lifts. A canary record may be a post-merge-failure one, which
    holds nothing but is closed the same way (babysit_lift.py close)."""
    record = _p().parse_record_marker(line)
    if record is None or record[2] not in ("canary", "revert", "read-back"):
        return None
    return record[1], record[2]


@dataclass(frozen=True)
class Demotion:
    active: bool
    reason: str | None
    records: tuple[int, ...]
    newest_created: datetime | None = None
    cleared_at: datetime | None = None


def _candidate_issues(owner: str, name: str, filer: str) -> list[int]:
    """Issues `filer` opened that carry the marker now or were ever edited."""
    numbers: list[int] = []
    cursor: str | None = None
    for _ in range(_p().ISSUES_PAGE_LIMIT):
        data = _p()._graphql(
            _p().ISSUES_BY_AUTHOR,
            f"issues by {filer}",
            o=owner,
            r=name,
            a=filer,
            c=cursor,
        )
        page = _p().json_object(_p().json_object(data.get("repository")).get("issues"))
        nodes = page.get("nodes")
        if not _p().is_json_array(nodes):
            raise _p().PolicyReadError(f"issues by {filer}: no issue list")
        for node in nodes:
            node = _p().json_object(node)
            if not isinstance(node.get("number"), int):
                raise _p().PolicyReadError(
                    f"issues by {filer}: an issue without a number"
                )
            if _p().DEMOTION_MARKER in str(node.get("body") or "") or node.get(
                "lastEditedAt"
            ):
                numbers.append(node["number"])
        info = _p().json_object(page.get("pageInfo"))
        if not _p()._has_next_page(info, f"issues by {filer}"):
            return numbers
        cursor = info.get("endCursor")
        if not isinstance(cursor, str) or not cursor:
            raise _p().PolicyReadError(f"issues by {filer}: a next page with no cursor")
    raise _p().PolicyReadError(
        f"issues by {filer}: more than {_p().ISSUES_PAGE_LIMIT} pages"
    )


def _demotion_records(owner: str, name: str, numbers: list[int]) -> dict[int, Any]:
    """`DEMOTION_RECORD`'s issue for each of `numbers` that one aliased query
    returned; an issue it left out or answered with no number is absent, and
    a failed query answers none, so the caller reads those one at a time."""
    aliases = " ".join(f"i{n}:issue(number:{n}){{...d}}" for n in numbers)
    query = (
        "query PolicyDemotionRecords($o:String!,$r:String!){"
        f"repository(owner:$o,name:$r){{{aliases}}}}} "
        f"fragment d on Issue{{{DEMOTION_FIELDS}}}"
    )
    try:
        data = _p()._graphql(query, f"issues #{numbers[0]}+", o=owner, r=name)
    except _p().PolicyReadError:
        return {}
    repository = _p().json_object(data.get("repository"))
    return {
        n: issue
        for n in numbers
        if _p().is_json_object(issue := repository.get(f"i{n}"))
        and issue.get("number") == n
    }


def _record_hold(issue: dict[str, Any], human: Callable[[Any], bool]) -> str | None:
    """Why a demotion record still holds the rung off, or None once a human
    closed it directly and no non-human ever edited it."""
    edits = _p().json_object(issue.get("userContentEdits"))
    nodes = [_p().json_object(node) for node in _p().json_array(edits.get("nodes"))]
    if edits.get("totalCount") != len(nodes):
        return "edit-history-incomplete"
    if issue.get("state") != "CLOSED":
        return "open"
    closes = _p().json_array(_p().json_object(issue.get("timelineItems")).get("nodes"))
    close = _p().json_object(closes[-1]) if closes else {}
    if not close:
        return "close-unreadable"
    if close.get("closer") is not None:
        return "closed-by-reference"
    if not human(close.get("actor")):
        return "closed-by-non-human"
    return _p()._edits_refusal(issue, human)


def _edits_refusal(issue: dict[str, Any], human: Callable[[Any], bool]) -> str | None:
    """Why an issue's edit history (`userContentEdits`, as `DEMOTION_RECORD`
    reads it) is not all a human's, or None: it was read short, an edit was
    deleted, or a non-human made an edit other than the author's original."""
    edits = _p().json_object(issue.get("userContentEdits"))
    nodes = [_p().json_object(node) for node in _p().json_array(edits.get("nodes"))]
    if edits.get("totalCount") != len(nodes):
        return "edit-history-incomplete"
    if any(edit.get("deletedAt") or edit.get("diff") is None for edit in nodes):
        return "edit-history-deleted"
    author = _p().json_object(issue.get("author"))
    earliest = _p().json_object(nodes[-1]) if nodes else {}
    editor = _p().json_object(earliest.get("editor"))
    original_is_earliest = bool(
        earliest.get("editedAt") == issue.get("createdAt")
        and author.get("login")
        and editor.get("login")
        and editor.get("__typename") == author.get("__typename")
        and _p()._login_key(editor.get("login")) == _p()._login_key(author.get("login"))
        and all(
            _p()._time(e.get("editedAt")) >= _p()._time(earliest.get("editedAt"))
            for e in nodes
        )
    )
    judged = nodes[:-1] if original_is_earliest else nodes
    if any(not human(edit.get("editor")) for edit in judged):
        return "edited-by-non-human"
    return None


def _fetch_demotion_issue(
    owner: str, name: str, number: int, batch: dict[int, Any]
) -> dict[str, Any]:
    if number in batch:
        issue = batch[number]
    else:
        data = _p()._graphql(
            _p().DEMOTION_RECORD, f"issue #{number}", o=owner, r=name, n=number
        )
        issue = _p().json_object(_p().json_object(data.get("repository")).get("issue"))
    if not issue:
        raise _p().PolicyReadError(f"issue #{number} returned nothing")
    return issue


def _is_demotion_issue(issue: Mapping[str, Any]) -> bool:
    edits = _p().json_object(issue.get("userContentEdits"))
    revisions = _p().json_array(edits.get("nodes"))
    texts = [
        issue.get("body"),
        *(_p().json_object(e).get("diff") for e in revisions),
    ]
    truncated = edits.get("totalCount") != len(revisions)
    return truncated or any(t is None or _p().DEMOTION_MARKER in str(t) for t in texts)


@dataclass(frozen=True)
class _DemotionEvalContext:
    human: Callable[[Any], bool]
    green: Any
    clock: datetime
    agent_identity: str | None


def _try_recover_record(
    number: int,
    issue: dict[str, Any],
    hold: str | None,
    ctx: _DemotionEvalContext,
) -> datetime | None:
    if hold not in _p().RECOVERABLE_HOLDS:
        return None
    try:
        recovered = _p()._recovered_at(issue, ctx.human, ctx.green, ctx.clock)
        if recovered is None:
            recovered = _p()._lifted_at(issue, ctx.human, ctx.green, ctx.agent_identity)
        return recovered
    except _p().PolicyReadError as exc:
        print(
            f"::warning::demotion #{number}: recovery read failed: {exc}",
            file=sys.stderr,
        )
        return None


def _iter_demotion_issues(
    owner: str, name: str, candidates: list[int]
) -> Iterator[tuple[int, dict[str, Any]]]:
    batch: dict[int, Any] = {}
    for i, number in enumerate(candidates):
        if i % _p().DEMOTION_BATCH == 0:
            batch = _p()._demotion_records(
                owner, name, candidates[i : i + _p().DEMOTION_BATCH]
            )
        issue = _fetch_demotion_issue(owner, name, number, batch)
        if _is_demotion_issue(issue):
            yield number, issue


def read_demotion(
    repo: str,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
    now: datetime | None = None,
) -> Demotion:
    """Whether a demotion record holds the rung off.

    Records are issues the agent identity or `github-actions[bot]` opened whose
    body carries the demotion marker now or in any revision, so stripping the
    marker or the label hides none. A record holds the rung off unless its
    latest `ClosedEvent` has no `closer` and a human actor, and no non-human
    ever edited it, or, for a red-main record however it stands, main went
    green past it (`_recovered_at`), or, for a canary, revert or read-back
    record, its lift evidence holds (`_lift`), whose time clears it. The first holding
    record names the reason and ends `records`; the rest are still read, so
    the hold carries the newest clear before that record's creation (the
    post-merge floor in force when the hold began). Any read failure holds it
    off, and after a hold any failure keeps that hold with no clear. Records
    are read
    `DEMOTION_BATCH` to a query (`_demotion_records`), and one the batch did
    not return is read on its own, so the answer is the per-issue read's.
    """
    owner, name = _p()._split_repo(repo)
    filers = [
        _p().DEMOTION_FILER,
        *([agent_identity.strip()] if agent_identity else []),
    ]
    human = partial(
        _p().is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or _p().permission_reader(repo),
    )
    records: list[int] = []
    created: list[datetime] = []
    cleared: list[datetime] = []
    held: Demotion | None = None
    held_since: datetime | None = None
    green = _p()._GreenMain(owner, name)
    green.carried = _p()._carried_recoveries(repo)
    ctx = _DemotionEvalContext(human, green, now or datetime.now(UTC), agent_identity)
    complete = False
    try:
        candidates = sorted(
            {n for f in filers for n in _p()._candidate_issues(owner, name, f)}
        )
        for number, issue in _iter_demotion_issues(owner, name, candidates):
            records.append(number)
            hold = _p()._record_hold(issue, human)
            recovered = _try_recover_record(number, issue, hold, ctx)
            if hold and recovered is None:
                if held is None:
                    held = _p().Demotion(True, f"#{number} {hold}", tuple(records))
                    held_since = _p()._time(issue.get("createdAt"))
                continue
            created.append(_p()._time(issue.get("createdAt")))
            if recovered is not None:
                cleared.append(recovered)
                continue
            closes = _p().json_array(
                _p().json_object(issue.get("timelineItems")).get("nodes")
            )
            cleared.append(_p()._time(_p().json_object(closes[-1]).get("createdAt")))
        complete = True
    except _p().PolicyReadError as exc:
        return held or _p().Demotion(
            True, f"demotion-unreadable: {exc}", tuple(records)
        )
    except Exception:
        if held:
            return held
        raise
    finally:
        _p()._save_recoveries(
            repo, green.proven if complete else {**green.carried, **green.proven}
        )
    if held:
        earlier = (t for t in cleared if held_since is not None and t < held_since)
        return _p().replace(held, cleared_at=max(earlier, default=None))
    return _p().Demotion(
        False,
        None,
        tuple(records),
        max(created, default=None),
        max(cleared, default=None),
    )


__all__ = (
    "ISSUES_BY_AUTHOR",
    "DEMOTION_FIELDS",
    "DEMOTION_RECORD",
    "DEMOTION_BATCH",
    "record_marker",
    "parse_record_marker",
    "red_main_record",
    "liftable_record",
    "Demotion",
    "_candidate_issues",
    "_demotion_records",
    "_record_hold",
    "_edits_refusal",
    "read_demotion",
)
