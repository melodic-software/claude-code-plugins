"""Head pin comments, settled markers, PinReader, and settle posting."""

from __future__ import annotations

import importlib
import re
import sys
from collections.abc import Iterable
from dataclasses import KW_ONLY, dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import (
    _FULL_SHA,
    PIN_BATCH,
    PIN_COMMENTS,
    PIN_PAGE_LIMIT,
    PIN_QUERY,
    PIN_RE,
    PIN_RECORD_RE,
    PIN_RUNGS,
    SETTLED_RE,
    AutoMerge,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    PostMergeWriteError,
    _actor_key,
    _first_line,
    _login_key,
    _split_repo,
)
from babysit_util import is_json_array, is_json_object, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def pin_comment(sha: str, rung: str | None = None) -> str:
    if rung is not None and rung not in PIN_RUNGS:
        raise ValueError(f"pin rung {rung!r} is not one of {PIN_RUNGS}")
    named = f" rung={rung}" if rung else ""
    return (
        f"<!-- babysit-merge-pin sha={sha}{named} -->\n"
        f"The unattended merge path is about to ask GitHub to enqueue this pull request at head `{sha}`. "
        "GitHub can still refuse it after accepting the request."
    )


def settled_comment(sha: str) -> str:
    return (
        f"<!-- babysit-merge-settled sha={sha} -->\n"
        f"The post-merge check verified merge commit `{sha}`; later checks count "
        "it verified from this comment."
    )


def _identity_marks(
    comments: list[dict[str, Any]], identity: str, pattern: re.Pattern[str]
) -> list[int]:
    """The indexes of the identity's comments whose first line is `pattern`,
    oldest first. A comment anyone else wrote is no record."""
    key = _login_key(identity)
    return [
        i
        for i, c in enumerate(comments)
        if _actor_key(c.get("author")) == key
        and pattern.match(_first_line(c.get("body")))
    ]


def _edited(comment: dict[str, Any]) -> bool:
    """Anyone with write access can edit a comment, so an edited record is
    no record."""
    return bool(comment.get("lastEditedAt"))


def _settled_shas(identity: str, comments: list[dict[str, Any]]) -> frozenset[str]:
    return frozenset(
        SETTLED_RE.match(_first_line(comments[i].get("body")))[1]
        for i in _identity_marks(comments, identity, SETTLED_RE)
        if not _edited(comments[i])
    )


def read_pin(
    repo: str, number: int, identity: str, *, alone: bool = False
) -> str | None:
    """The head SHA the agent identity pinned for `number`: its newest pin
    comment, read through every comment page, or None when there is none,
    the thread runs past `PIN_PAGE_LIMIT` pages, or that comment was edited
    (anyone with write access can edit it). `alone` also answers None when
    anyone but the identity commented after that pin or submitted the newest
    review after it; a review list that cannot be read raises."""
    pm = _pm()
    owner, name = _split_repo(repo)
    thread = pm._pin_thread(owner, name, number)
    return (
        None if thread is None else pm._pin_sha(number, identity, *thread, alone=alone)
    )


def read_pins(
    repo: str, numbers: Iterable[int], identity: str
) -> dict[int, str | None]:
    """`read_pin` for each of `numbers`, by number: the first comment page of
    `PIN_BATCH` pull requests per query, and a pull request's later pages
    one at a time, as `read_pin` reads them. Any failed read raises, and so
    does a pull request the response leaves out."""
    pm = _pm()
    return {
        n: None if thread is None else pm._pin_sha(n, identity, *thread)
        for n, thread in pm._pin_threads(repo, numbers).items()
    }


def _pin_threads(
    repo: str, numbers: Iterable[int]
) -> dict[int, tuple[list[dict[str, Any]], Any, Any] | None]:
    pm = _pm()
    owner, name = _split_repo(repo)
    wanted = list(dict.fromkeys(numbers))
    threads: dict[int, tuple[list[dict[str, Any]], Any, Any] | None] = {}
    for start in range(0, len(wanted), PIN_BATCH):
        chunk = wanted[start : start + PIN_BATCH]
        aliases = " ".join(f"p{n}:pullRequest(number:{n}){{...c}}" for n in chunk)
        query = (
            "query PostMergeHeadPins($o:String!,$r:String!){"
            f"repository(owner:$o,name:$r){{{aliases}}}}} "
            f"fragment c on PullRequest{{number {PIN_COMMENTS}}}"
        )
        data = pm._graphql(query, f"#{chunk[0]} pins", o=owner, r=name)
        repository = json_object(data.get("repository"))
        for n in chunk:
            pull = repository.get(f"p{n}")
            if not is_json_object(pull) or pull.get("number") != n:
                raise PostMergeReadError(f"#{n} pin: no pull request in the response")
            threads[n] = pm._pin_thread(owner, name, n, first=pull)
    return threads


def _pin_thread(
    owner: str, name: str, number: int, first: dict[str, Any] | None = None
) -> tuple[list[dict[str, Any]], Any, Any] | None:
    """The pull request's comments, its newest review and its author, read
    from the first page."""
    pm = _pm()
    comments: list[dict[str, Any]] = []
    reviews: Any = None
    author: Any = None
    cursor: str | None = None
    for _ in range(PIN_PAGE_LIMIT):
        if first is not None:
            pull, first = first, None
        else:
            args = ["api", "graphql", "-f", f"query={PIN_QUERY}", "-f", f"o={owner}"]
            args += ["-f", f"r={name}", "-F", f"n={number}"]
            if cursor:
                args += ["-f", f"c={cursor}"]
            payload = pm._read(args, f"#{number} pin")
            if not is_json_object(payload) or payload.get("errors"):
                raise PostMergeReadError(f"#{number} pin: the response carried no data")
            pull = json_object(
                json_object(json_object(payload.get("data")).get("repository")).get(
                    "pullRequest"
                )
            )
        page = json_object(pull.get("comments"))
        nodes, info = page.get("nodes"), json_object(page.get("pageInfo"))
        if not is_json_array(nodes) or not isinstance(info.get("hasNextPage"), bool):
            raise PostMergeReadError(f"#{number} pin: no comment page")
        comments += map(json_object, nodes)
        if reviews is None:
            reviews = json_object(pull.get("reviews")).get("nodes")
            author = pull.get("author")
        cursor = info.get("endCursor")
        if not info["hasNextPage"]:
            return comments, reviews, author
        if not isinstance(cursor, str) or not cursor:
            raise PostMergeReadError(f"#{number} pin: a next page with no cursor")
    return None


@dataclass(frozen=True)
class _PinShaRequest:
    number: int
    identity: str
    comments: list[dict[str, Any]]
    reviews: Any
    author: Any = None
    _: KW_ONLY
    alone: bool = False


def _pin_sha(*args: Any, **kwargs: Any) -> str | None:
    """The identity's unpin record ends its pin only on a pull request another
    author opened, whose author read: enable-auto-merge's trusted-author arm
    posts it there, and only a newer pin ends a pin on the identity's own."""
    req = _PinShaRequest(*args, **kwargs)
    key = _login_key(req.identity)
    opener = _actor_key(req.author) if is_json_object(req.author) else ""
    records = PIN_RECORD_RE if opener and opener != key else PIN_RE
    pins = _identity_marks(req.comments, req.identity, records)
    if not pins or _edited(req.comments[pins[-1]]):
        return None
    newest = req.comments[pins[-1]]
    if req.alone:
        if any(_actor_key(c.get("author")) != key for c in req.comments[pins[-1] :]):
            return None
        if not is_json_array(req.reviews):
            raise PostMergeReadError(f"#{req.number} pin: no review list")
        try:
            pinned_at = datetime.fromisoformat(str(newest.get("createdAt")))
            for review in map(json_object, req.reviews):
                submitted = review.get("submittedAt")
                if (
                    _actor_key(review.get("author")) != key
                    and submitted is not None
                    and datetime.fromisoformat(str(submitted)) >= pinned_at
                ):
                    return None
        except (TypeError, ValueError) as exc:
            raise PostMergeReadError(f"#{req.number} pin: {exc}") from exc
    match = PIN_RE.match(_first_line(newest.get("body")))
    return match[1] if match else None


class PinReader:
    """`check()`'s `pinned_sha` callable: the identity's pin on each merge,
    from the batch `prefetch` read for this check, else read on its own.
    `settled` is `check()`'s `settled` callable, read from the same threads."""

    def __init__(self, repo: str, identity: str) -> None:
        self.repo, self.identity = repo, identity
        self.pins: dict[int, str | None] = {}
        self.marks: dict[int, frozenset[str]] = {}

    def prefetch(self, numbers: Iterable[int]) -> None:
        """Read every pin and settled marker of `numbers` afresh, replacing
        any earlier read."""
        pm = _pm()
        threads = pm._pin_threads(self.repo, numbers)
        self.pins = {
            n: None if t is None else pm._pin_sha(n, self.identity, *t)
            for n, t in threads.items()
        }
        self.marks = {
            n: frozenset() if t is None else _settled_shas(self.identity, t[0])
            for n, t in threads.items()
        }

    def __call__(self, merge: AutoMerge) -> str | None:
        if merge.number in self.pins:
            return self.pins[merge.number]
        return _pm().read_pin(self.repo, merge.number, self.identity)

    def settled(self, merge: AutoMerge) -> bool:
        """Whether the identity's unedited settled marker names the merge
        commit. A thread past `PIN_PAGE_LIMIT` pages holds none."""
        if merge.number not in self.marks:
            thread = _pm()._pin_thread(*_split_repo(self.repo), merge.number)
            self.marks[merge.number] = (
                frozenset()
                if thread is None
                else _settled_shas(self.identity, thread[0])
            )
        return (
            bool(merge.merge_commit) and merge.merge_commit in self.marks[merge.number]
        )


def settle(repo: str, merges: Any, identity: str) -> tuple[list[int], list[str]]:
    pm = _pm()
    owner, name = _split_repo(repo)
    posted: list[int] = []
    warnings: list[str] = []
    if not is_json_array(merges):
        return posted, ["settle-unposted: the report lists no merges to settle"]
    wanted: dict[int, str] = {}
    for entry in merges:
        item = json_object(entry)
        number, sha = item.get("number"), item.get("mergeCommit")
        if (
            not isinstance(number, int)
            or isinstance(number, bool)
            or number < 1
            or not isinstance(sha, str)
            or _FULL_SHA.fullmatch(sha) is None
        ):
            warnings.append(f"settle-unposted: not a merge: {entry!r}"[:300])
        else:
            wanted[number] = sha
    try:
        threads = pm._pin_threads(repo, wanted)
    except PostMergeReadError as exc:
        return posted, warnings + [f"settle-unposted: {exc}"]
    for number, sha in wanted.items():
        thread = threads.get(number)
        if thread is None:
            warnings.append(f"settle-unposted: #{number}: the thread was not read")
            continue
        if sha in _settled_shas(identity, thread[0]):
            continue
        try:
            pm._write(
                [
                    "api",
                    "-X",
                    "POST",
                    f"repos/{owner}/{name}/issues/{number}/comments",
                    "-f",
                    f"body={settled_comment(sha)}",
                ],
                f"settle #{number}",
            )
            posted.append(number)
        except PostMergeWriteError as exc:
            warnings.append(f"settle-unposted: {exc}")
    return posted, warnings


pin_reader = PinReader


__all__ = [
    "PinReader",
    "_edited",
    "_identity_marks",
    "_pin_sha",
    "_pin_thread",
    "_pin_threads",
    "_settled_shas",
    "pin_comment",
    "pin_reader",
    "read_pin",
    "read_pins",
    "settle",
    "settled_comment",
]
