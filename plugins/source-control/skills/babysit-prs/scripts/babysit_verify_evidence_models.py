"""Models, errors, listing-budget helpers, diff digests, and head-ref loading."""

from __future__ import annotations

import hashlib
import importlib
import json
import re
import sys
import time
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_classify import is_dependency_author
from babysit_util import is_json_array, is_json_object, json_object
from babysit_verify_evidence_constants import (
    ARTIFACT_ID_RE,
    CAPPED_CLOSE_RE,
    HEAD_REF_DIGEST_HEX,
    HEAD_REFS_VERSION,
    LISTING_MAX_AGE,
    NEEDS_HUMAN,
    NETWORK_ERRORS,
    PAGE_NOT_JSON,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


UNREAD, FOREIGN, ORIGIN, COUNTED = "unreadable", "foreign", "origin", "counted"
RUN_SECTION = "run-record"
RECORD_SECTION = "fail-head-ref"
CARRIED_RUN_SECTION = "carried-run-record"
CARRIED_RECORD_SECTION = "carried-fail-head-ref"
CARRIED_ON_BRANCH = "carried-on-branch"
UNREAD_RECORD_SECTION = "unreadable-fail-head-ref"
DRAFT_JUDGMENT_SECTION = "draft-judgment"
RUN_ARTIFACTS_SECTION = "run-artifacts"
RUN_FIELDS = (
    "id",
    "path",
    "event",
    "head_branch",
    "head_sha",
    "repository",
    "head_repository",
    "status",
    "conclusion",
    "run_attempt",
    "run_started_at",
)
REPOSITORY_FIELDS = ("repository", "head_repository")


def _run_fields(record: dict[str, Any]) -> dict[str, Any]:
    fields = {k: record.get(k) for k in RUN_FIELDS}
    for k in REPOSITORY_FIELDS:
        if is_json_object(fields[k]):
            fields[k] = {"full_name": fields[k].get("full_name")}
    return fields


class _UnreadableError(Exception):
    pass


class _TransientError(_UnreadableError):
    """A failed read that may succeed if repeated."""


class _CutShortError(_TransientError):
    """A page body cut short: read again like a 5xx, but noted for the job
    once its waits run out, since each later Reader would page the whole
    listing again."""


_Unreadable = _UnreadableError
_Transient = _TransientError
_CutShort = _CutShortError


def _transient(detail: str) -> bool:
    """A 5xx, a network error with no HTTP response, or a page body cut
    short. A rate limit is not: a fixed short wait outlasts neither a
    Retry-After nor an hourly reset, and more requests can extend a secondary
    limit."""
    status = _ve().gh_http_status(detail)
    if status is not None:
        return status >= 500
    text = detail.casefold()
    return any(p in text for p in NETWORK_ERRORS) or bool(PAGE_NOT_JSON.search(text))


def listing_pages(total_count: int) -> int:
    """The pages a whole listing of `total_count` artifacts reads."""
    return -(-total_count // _ve().LISTING_PAGE_SIZE)


def listing_seconds(total_count: int) -> float:
    """How long one whole listing of `total_count` artifacts and its top-up
    take at `LISTING_PAGE_SECONDS` a page."""
    ve = _ve()
    return (
        ve.listing_pages(total_count) + ve.LISTING_TOP_UP_PAGES
    ) * ve.LISTING_PAGE_SECONDS


def listing_timeout(total_count: int, cap: float | None = None) -> float | None:
    """The whole listings' shared timeout for `total_count` artifacts: each of
    `LISTING_READS` whole listings and its top-up at `LISTING_PAGE_SECONDS` a
    page, at least `LISTING_TIMEOUT_FLOOR` and at most `cap`; None when even
    one does not fit in `cap` (past `LISTING_PAGES_CAP` pages at the default
    cap)."""
    ve = _ve()
    if cap is None:
        cap = ve.LISTING_TIMEOUT_SECONDS
    each = ve.listing_seconds(total_count)
    if each > cap:
        return None
    return min(cap, max(ve.LISTING_TIMEOUT_FLOOR, ve.LISTING_READS * each))


def _elapsed() -> float:
    ve = _ve()
    return ve.time.monotonic() - ve._STARTED


_STARTED = time.monotonic()


def listing_cap() -> tuple[float, str]:
    """The most one listing may take, and where that bound comes from:
    `LISTING_TIMEOUT_SECONDS`, or less when the caller's limit in
    `DEADLINE_ENV` leaves less after `DEADLINE_MARGIN_SECONDS`. A limit that
    is not a positive number is ignored."""
    ve = _ve()
    cap = (
        ve.LISTING_TIMEOUT_SECONDS,
        f"the {ve.LISTING_TIMEOUT_SECONDS:.0f} s listing cap",
    )
    try:
        limit = float(ve.os.environ.get(ve.DEADLINE_ENV, ""))
    except ValueError:
        return cap
    if not limit > 0 or limit == float("inf"):
        return cap
    left = limit - ve._elapsed() - ve.DEADLINE_MARGIN_SECONDS
    if left >= cap[0]:
        return cap
    left = max(left, 0.0)
    caller = ve.os.environ.get(ve.CALLER_ENV, "").strip()[:80] or "the caller"
    return left, (
        f"the {left:.0f} s left of {caller}'s {limit:.0f} s limit "
        f"(less {ve.DEADLINE_MARGIN_SECONDS:.0f} s for the reads after it)"
    )


def _listing_sleep(seconds: float) -> None:
    _ve().time.sleep(seconds)


def _listing_clock() -> float:
    return _ve().time.monotonic()


def _wall_clock() -> datetime:
    return datetime.now(UTC)


def _recent(
    fetched_at: datetime | None, max_age: timedelta | None = LISTING_MAX_AGE
) -> bool:
    if fetched_at is None or fetched_at.tzinfo is None:
        return False
    age = _ve()._wall_clock() - fetched_at
    return timedelta(0) <= age and (max_age is None or age <= max_age)


def dependency_bot(user: Any) -> bool:
    """A REST user that is a Bot account with a dependency manager's login; a
    User named like one is not. resolve-pr.mjs `isDependencyManager` is its
    twin, and tests/test_verify_rules_sync.py compares them."""
    user = json_object(user)
    return user.get("type") == "Bot" and is_dependency_author(
        str(user.get("login") or "")
    )


def _heads(shas: set[str]) -> str:
    return ", ".join(sorted(shas))


def _bot_login(identity: str | None) -> str:
    """`merge.agent-identity` as GraphQL names a Bot author: no `[bot]`."""
    return (identity or "").strip().lower().removesuffix("[bot]")


def _first_line(body: Any) -> str:
    return str(body or "").split("\n", 1)[0].rstrip("\r")


def _started_attempt(body: Any) -> int | None:
    match = CAPPED_CLOSE_RE.fullmatch(_first_line(body))
    if match is None or match[3] is None or match[5]:
        return None
    return int(match[1])


def _by_lane(actor: Any, identity: str | None) -> bool:
    bot = _bot_login(identity)
    actor = json_object(actor)
    return (
        bool(bot)
        and actor.get("__typename") == "Bot"
        and str(actor.get("login") or "").lower() == bot
    )


def _is_bot(actor: Any, bot_id: Any) -> bool:
    """Whether GraphQL `actor` is the Bot whose databaseId is `bot_id`."""
    actor = json_object(actor)
    return actor.get("__typename") == "Bot" and actor.get("databaseId") == bot_id


def _capped_records(issue: Any, identity: str | None) -> list[Any]:
    """When each capped-close record on `issue` was written (`CAPPED_CLOSE_RE`,
    first line, parked or not), counting only a comment the lanes App
    (`identity`) wrote and nobody else edited: anyone can write the marker,
    and one that reset the cap would buy re-rolls. No identity, none."""
    return [
        node.get("createdAt")
        for node in map(
            json_object,
            json_object(json_object(issue).get("comments")).get("nodes") or [],
        )
        if _by_lane(node.get("author"), identity)
        and (not node.get("editor") or _by_lane(node.get("editor"), identity))
        and CAPPED_CLOSE_RE.fullmatch(_first_line(node.get("body")))
    ]


@dataclass(frozen=True)
class Verdict:
    sha: str
    verdict: str
    run_id: int


@dataclass(frozen=True)
class Evidence:
    refusal: str | None
    head: str
    verdicts: tuple[Verdict, ...]
    ignored: int
    detail: str | None = None
    superseded_at_head: bool = False

    @property
    def needs_human(self) -> bool:
        return self.refusal in NEEDS_HUMAN

    def report(self) -> dict[str, Any]:
        return {
            "refusal": self.refusal,
            "needsHuman": self.needs_human,
            "head": self.head,
            "atHead": sorted({v.verdict for v in self.verdicts if v.sha == self.head}),
            "earlierFails": sorted(
                {
                    v.sha
                    for v in self.verdicts
                    if v.verdict == "fail" and v.sha != self.head
                }
            ),
            "ignored": self.ignored,
            "detail": self.detail,
            "supersededAtHead": self.superseded_at_head,
        }


DIFF_HEADER = re.compile(r"diff --git a/(.*) b/(.*)")
MODE_LINES = ("old mode ", "new mode ", "new file mode ", "deleted file mode ")


def _append_diff_meta(lines: list[str], line: str) -> None:
    if line.startswith("rename from "):
        lines.append("rename " + line.removeprefix("rename from "))
    elif line.startswith((*MODE_LINES, "rename to ")) or (
        line.startswith("Binary files ") and line.endswith(" differ")
    ):
        lines.append(line)


def change_digest(diff: str) -> str | None:
    """A sha256 digest of the changed lines a unified diff holds, so context
    and line numbers (which a base merge moves or edits) leave it alone.
    Each file contributes its path, the old to new path of a rename, its
    mode lines, its binary-change line, and its `-` and `+` lines with all
    whitespace removed and the marker kept, blank ones dropped; a trailing
    carriage return is dropped from every line. Lines within a file and files by
    path are sorted, so reordering hunks or files changes nothing. None for
    a diff with no change, or one that is not a git diff."""
    files: dict[str, list[str]] = {}
    lines: list[str] | None = None
    in_hunk = False
    for raw in diff.split("\n"):
        line = raw.removesuffix("\r")
        header = DIFF_HEADER.fullmatch(line)
        if header:
            lines = files.setdefault(header[2], [])
            in_hunk = False
        elif lines is None:
            if line.strip():
                return None
        elif line.startswith("@@"):
            in_hunk = True
        elif in_hunk:
            if line[:1] in ("-", "+") and (content := "".join(line[1:].split())):
                lines.append(line[0] + content)
        else:
            _append_diff_meta(lines, line)
    changed = sorted((path, sorted(found)) for path, found in files.items() if found)
    if not changed:
        return None
    return hashlib.sha256(json.dumps(changed).encode("utf-8")).hexdigest()


def head_ref_digest(ref: str) -> str:
    """The digest of `ref` that a verdict's artifact name carries."""
    return hashlib.sha256(ref.encode("utf-8")).hexdigest()[:HEAD_REF_DIGEST_HEX]


def _linked_numbers(record: dict[str, Any]) -> frozenset[int]:
    issues = record.get("linked_issues")
    if not is_json_array(issues):
        raise _Unreadable("verdict records no linked issues")
    numbers = [json_object(i).get("number") for i in issues]
    if not all(isinstance(n, int) and not isinstance(n, bool) for n in numbers):
        raise _Unreadable("verdict records a linked issue with no number")
    return frozenset(numbers)


def _issue_numbers(record: dict[str, Any]) -> frozenset[int]:
    numbers = _linked_numbers(record)
    if not numbers:
        raise _Unreadable("verdict records no linked issues")
    return numbers


def _is_id(value: Any, run_id: int) -> bool:
    """`value` is the integer `run_id`; `True` equals 1 but is no id."""
    return type(value) is int and value == run_id


def _is_artifact_id(value: Any) -> bool:
    """An artifact id as the listing gives it: an integer, never a bool."""
    return isinstance(value, int) and not isinstance(value, bool)


def _listed_entry(item: Any) -> bool:
    """A listed artifact `Reader._incremental` can place: a positive id, a
    boolean `expired`, and a `created_at` and `expires_at` each present and
    null (GitHub's artifact schema marks both nullable) or a time with a
    zone."""
    when = _ve()._when
    return (
        is_json_object(item)
        and _is_artifact_id(item.get("id"))
        and item["id"] > 0
        and isinstance(item.get("expired"), bool)
        and all(
            key in item and (item[key] is None or when(item[key]) is not None)
            for key in ("created_at", "expires_at")
        )
    )


def load_head_refs(path: str | None, repo: str) -> dict[int, str]:
    """The head-ref map at `path` for `repo`, by artifact id. A missing or
    unreadable file, another version or repository, or any entry of another
    shape is no map at all, so every untied FAIL is downloaded."""
    if not path:
        return {}
    try:
        data = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
    except (OSError, ValueError):
        return {}
    refs = data.get("head_refs")
    if (
        data.get("version") != HEAD_REFS_VERSION
        or data.get("repo") != repo
        or not is_json_object(refs)
        or not all(
            ARTIFACT_ID_RE.fullmatch(k) and isinstance(v, str) for k, v in refs.items()
        )
    ):
        return {}
    return {int(k): v for k, v in refs.items()}


def _read(args: list[str], label: str) -> Any:
    pm = _ve().postmerge
    try:
        return pm._read(args, label)
    except pm.PostMergeReadError as exc:
        raise _Unreadable(str(exc)) from exc


def git_blob(data: bytes) -> str:
    """`data`'s git blob id, as `git rev-parse HEAD:<path>` names it
    (write-verdict.mjs `trusted_actors_blob`)."""
    return (
        _ve()
        .hashlib.sha1(b"blob %d\0" % len(data) + data, usedforsecurity=False)
        .hexdigest()
    )


__all__ = [
    "CARRIED_ON_BRANCH",
    "CARRIED_RECORD_SECTION",
    "CARRIED_RUN_SECTION",
    "COUNTED",
    "DIFF_HEADER",
    "DRAFT_JUDGMENT_SECTION",
    "FOREIGN",
    "MODE_LINES",
    "ORIGIN",
    "RECORD_SECTION",
    "REPOSITORY_FIELDS",
    "RUN_ARTIFACTS_SECTION",
    "RUN_FIELDS",
    "RUN_SECTION",
    "UNREAD",
    "UNREAD_RECORD_SECTION",
    "_STARTED",
    "Evidence",
    "Verdict",
    "_CutShort",
    "_CutShortError",
    "_Transient",
    "_TransientError",
    "_Unreadable",
    "_UnreadableError",
    "_bot_login",
    "_by_lane",
    "_capped_records",
    "_elapsed",
    "_first_line",
    "_heads",
    "_is_artifact_id",
    "_is_bot",
    "_is_id",
    "_issue_numbers",
    "_linked_numbers",
    "_listed_entry",
    "_listing_clock",
    "_listing_sleep",
    "_read",
    "_recent",
    "_run_fields",
    "_started_attempt",
    "_transient",
    "_wall_clock",
    "change_digest",
    "dependency_bot",
    "git_blob",
    "head_ref_digest",
    "listing_cap",
    "listing_pages",
    "listing_seconds",
    "listing_timeout",
    "load_head_refs",
]
