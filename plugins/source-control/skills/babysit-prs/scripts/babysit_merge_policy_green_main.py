"""Green-main run discovery and recovery tracking for demotion records."""

from __future__ import annotations

import importlib
import json
import os
import re
import sys
from collections.abc import Callable, Iterator, Mapping
from datetime import UTC, datetime, timedelta
from functools import partial
from pathlib import Path
from types import ModuleType
from typing import Any
from urllib.parse import quote


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


RECOVERABLE_HOLDS = ("open", "closed-by-non-human", "closed-by-reference")


GREEN_RUNS = (
    "repos/{}/{}/actions/workflows/pr-require-checks.yml/runs"
    "?branch=main&event={}&status=success&created={}&per_page=100&page={}"
)


GREEN_EVENTS = ("schedule", "workflow_dispatch")


GREEN_PAGES = 5


GREEN_GRID = datetime(2026, 1, 5, 10, tzinfo=UTC)


GREEN_CELL_PAGES = 2 * GREEN_PAGES


RECOVERIES_ENV = "BABYSIT_DEMOTION_RECOVERIES"


RECOVERIES_WRITE_ENV = "BABYSIT_DEMOTION_RECOVERIES_WRITE_ENABLED"


RECOVERIES_VERSION = 1


LISTED_MARGIN = timedelta(minutes=1)


_RECOVERY_KEY = re.compile(
    r"[1-9][0-9]{0,15}\|[0-9TZ:-]{20}\|(?:OPEN|CLOSED)\|(?:[0-9TZ:-]{20})?\|[0-9a-f]{40}"
)


class _GreenMain:
    """`_recovered_at`'s reads, shared by the records of one `read_demotion`:
    each `GREEN_GRID` cell's listing, one read of main's tip, and each compare
    once. Nothing outlives the instance, so every `read_demotion` reads fresh."""

    def __init__(self, owner: str, name: str) -> None:
        self.owner, self.name = owner, name
        self.runs: dict[str, list[dict[str, Any]]] = {}
        self.cells: dict[tuple[str, int], tuple[datetime, list[dict[str, Any]]]] = {}
        self.tip: str | None = None
        self.compares: dict[tuple[str, str], str | None] = {}
        self.local: Any = None
        self.carried: dict[str, str] = {}
        self.proven: dict[str, str] = {}
        self.first_listed: datetime | None = None
        self.pin_hold: bool | Callable[[], bool] = partial(
            _p().pin_holds, f"{owner}/{name}"
        )

    def holds_pins(self) -> bool:
        """`merge.pin-hold` for the read-back records, read once when a
        callable stands in for it."""
        if callable(self.pin_hold):
            self.pin_hold = self.pin_hold()
        return self.pin_hold

    def _read(self, endpoint: str) -> Any:
        """One retry for no answer (a timeout included) or a 5xx, each read a
        single attempt so babysit_gh's retry does not multiply it; 403 and 429
        belong to babysit_gh's rate guard and are never retried."""
        with _p().single_attempt():
            status, answer = _p()._get(endpoint)
            if status is None or status >= 500:
                status, answer = _p()._get(endpoint)
        if status != 200:
            raise _p().PolicyReadError(f"{endpoint}: {status}")
        return answer

    def _cell(self, event: str, cell: int, low: datetime) -> list[dict[str, Any]]:
        """Every green `event` full run on main created in `GREEN_GRID` cell
        `cell` from `low` (or the cell's start, when later) to its end, both
        ends included as `created=a..b` includes them. A cell is listed again
        only when `low` is earlier than its listing started, so the runs
        before the earliest record in it are never paged. More than
        `GREEN_CELL_PAGES` pages raises, so the earliest is never a guess:
        the days after a record's span are in its cell too, and a cell that
        cannot be read whole holds the record where its span would not have.
        Main listed 582 green dispatch runs in the week from
        2026-10-19T10:00:00Z."""
        start = _p().GREEN_GRID + cell * _p().GREEN_SPAN
        begin = max(start, low.replace(microsecond=0))
        listed = self.cells.get((event, cell))
        if listed is None or listed[0] > begin:
            self.first_listed = (
                self.first_listed or datetime.now(UTC) - _p().LISTED_MARGIN
            )
            created = quote(
                f"{_p()._stamp(begin)}..{_p()._stamp(start + _p().GREEN_SPAN)}",
                safe=":",
            )
            found: list[dict[str, Any]] = []
            for page in range(1, _p().GREEN_CELL_PAGES + 1):
                answer = self._read(
                    _p().GREEN_RUNS.format(self.owner, self.name, event, created, page)
                )
                runs = _p().json_array(_p().json_object(answer).get("workflow_runs"))
                found += map(_p().json_object, runs)
                if len(runs) < 100:
                    break
            else:
                raise _p().PolicyReadError(
                    f"{event} green runs: more than {_p().GREEN_CELL_PAGES} pages"
                    f" in the week from {_p()._stamp(start)}"
                )
            self.cells[event, cell] = (begin, found)
        return self.cells[event, cell][1]

    def _window(self, since: str, until: str) -> list[dict[str, Any]]:
        """Every green schedule and workflow_dispatch full run on main
        created from `since` to `until`, cut from the cells that cover them.
        A run on the line between two cells is listed by both and kept once.
        `GREEN_PAGES` full pages of either event in the window raises, as
        listing the window itself would. The new ways to raise are a cell
        past `GREEN_CELL_PAGES` and a listed run with no readable
        `created_at`."""
        low, high = _p()._time(since), _p()._time(until)
        first = (low - _p().GREEN_GRID) // _p().GREEN_SPAN
        last = max(first, -((_p().GREEN_GRID - high) // _p().GREEN_SPAN) - 1)
        found: list[dict[str, Any]] = []
        for event in _p().GREEN_EVENTS:
            runs = [
                run
                for cell in range(first, last + 1)
                for run in self._cell(event, cell, low)
                if low <= _p()._time(run.get("created_at")) <= high
                and (
                    cell == first
                    or _p()._time(run.get("created_at"))
                    > _p().GREEN_GRID + cell * _p().GREEN_SPAN
                )
            ]
            if len(runs) >= _p().GREEN_PAGES * 100:
                raise _p().PolicyReadError(
                    f"{event} green runs: more than {_p().GREEN_PAGES} pages"
                )
            found += runs
        return found

    def listed(self, since: datetime, now: datetime) -> Iterator[dict[str, Any]]:
        """The green full runs on main created since `since`, oldest first,
        one `GREEN_SPAN` at a time up to now, kept as newer-green.bash and
        `babysit_postmerge._Context.superseded` keep them: attempt 1, this
        repository's main, and a schedule or the lane's github-actions[bot]
        dispatch (a person dispatching until a run passes is no recovery).
        More than `GREEN_SPANS` spans raises."""
        for span in range(_p().GREEN_SPANS):
            start = since + span * _p().GREEN_SPAN
            if start > now:
                return
            yield from self._span(start, min(start + _p().GREEN_SPAN, now))
        raise _p().PolicyReadError(f"green runs: more than {_p().GREEN_SPANS} spans")

    def _span(self, start: datetime, end: datetime) -> list[dict[str, Any]]:
        """`listed`'s runs created from `start` to `end`, read once."""
        stamp, until = _p()._stamp(start), _p()._stamp(end)
        if stamp not in self.runs:
            repo = f"{self.owner}/{self.name}"
            self.runs[stamp] = sorted(
                (
                    run
                    for run in self._window(stamp, until)
                    if run.get("conclusion") == "success"
                    and run.get("run_attempt") == 1
                    and run.get("head_branch") == "main"
                    and _p().json_object(run.get("head_repository")).get("full_name")
                    == repo
                    and _p().SHA_RE.fullmatch(str(run.get("head_sha") or ""))
                    and (
                        run.get("event") == "schedule"
                        or (
                            run.get("event") == "workflow_dispatch"
                            and _p().json_object(run.get("actor")).get("login")
                            == _p().DEMOTION_FILER
                            and _p()
                            .json_object(run.get("triggering_actor"))
                            .get("login")
                            == _p().DEMOTION_FILER
                        )
                    )
                ),
                key=lambda run: _p()._time(run.get("created_at")),
            )
        return self.runs[stamp]

    def settled(self, start: datetime, end: datetime) -> bool:
        """Whether every full run on main created from `start` to `end` has
        completed, none since the first green listing this read used, so no
        earlier run can still turn green or did after that listing; any doubt
        is False."""
        if self.first_listed is None:
            return False
        created = quote(f"{_p()._stamp(start)}..{_p()._stamp(end)}", safe=":")
        try:
            answer = _p().json_object(
                self._read(
                    f"repos/{self.owner}/{self.name}/actions/workflows/"
                    f"pr-require-checks.yml/runs?branch=main&created={created}&per_page=100"
                )
            )
        except _p().PolicyReadError:
            return False
        runs = [
            _p().json_object(run)
            for run in _p().json_array(answer.get("workflow_runs"))
        ]
        try:
            return answer.get("total_count") == len(runs) and all(
                run.get("status") == "completed"
                and _p()._time(run.get("updated_at")) < self.first_listed
                for run in runs
            )
        except _p().PolicyReadError:
            return False

    def ahead(self, base: str, head: str) -> bool:
        """Whether `head` has `base` in its history and is a later commit:
        from a local full-history clone when one can decide two different
        commits (`_local_ancestor`), else the compare API's `ahead`."""
        if (base, head) not in self.compares:
            local = None if base == head else self._local_ancestor(base, head)
            if local is not None:
                self.compares[base, head] = "ahead" if local else "not-ancestor"
            else:
                answer = self._read(
                    f"repos/{self.owner}/{self.name}/compare/{base}...{head}"
                )
                self.compares[base, head] = _p().json_object(answer).get("status")
        return self.compares[base, head] == "ahead"

    def _local_ancestor(self, ancestor: str, sha: str) -> bool | None:
        """`babysit_postmerge._Context._local_contains` on main, with its
        shallow, graft, replace-ref and lazy-fetch guards, or None when no
        clone can decide."""
        if self.local is None:
            try:
                import babysit_postmerge as postmerge
            except ImportError:
                self.local = False
            else:
                self.local = postmerge._Context(
                    self.owner, self.name, "", branch="main"
                )
        return self.local._local_contains(ancestor, sha) if self.local else None

    def on_main(self, sha: str) -> bool:
        """Whether `sha` is on main's history, read by heads/main: a ref named
        main, a tag included, can sit anywhere."""
        tip = self.main_tip()
        return sha == tip or self.ahead(sha, tip)

    def main_tip(self) -> str:
        """main's tip, the step's (`passed_main_tip`) or read once by
        heads/main."""
        if self.tip is None:
            self.tip = _p().passed_main_tip(self.owner, self.name)
        if self.tip is None:
            answer = self._read(f"repos/{self.owner}/{self.name}/git/ref/heads/main")
            tip = str(
                _p().json_object(_p().json_object(answer).get("object")).get("sha")
                or ""
            )
            if not _p().SHA_RE.fullmatch(tip):
                raise _p().PolicyReadError("main's tip names no commit")
            self.tip = tip
        return self.tip


def _recovered_at(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    now: datetime,
) -> datetime | None:
    """When main went green again past a red-main record: the creation of
    the earliest green full run
    (`_GreenMain.listed`) created after the record, at a commit after the
    record's SHA and on main's history. None for any other record, one a
    non-human edited (the SHA comes from its body), or no such run; a failed
    read raises."""
    first = str(issue.get("body") or "").lstrip().split("\n", 1)[0].rstrip()
    sha = _p().red_main_record(first)
    if sha is None or _p()._edits_refusal(issue, human):
        return None
    created = _p()._time(issue.get("createdAt"))
    key = _p()._recovery_key(issue, created, sha)
    if key in green.carried:
        green.proven[key] = green.carried[key]
        return _p()._time(green.carried[key])
    for run in green.listed(created, now):
        if _p()._time(run.get("created_at")) <= created:
            continue
        head = str(run["head_sha"])
        if green.ahead(sha, head) and green.on_main(head):
            recovered = _p()._time(run.get("created_at"))
            if key and _p()._writes_recoveries() and green.settled(created, recovered):
                green.proven[key] = _p()._stamp(recovered)
            return recovered
    return None


def _recovery_key(issue: dict[str, Any], created: datetime, sha: str) -> str:
    """The record's recovery key: number, creation, state, newest close (empty
    when none) and SHA, so a reopened or re-closed record misses the cache."""
    closes = _p().json_array(_p().json_object(issue.get("timelineItems")).get("nodes"))
    closed = _p().json_object(closes[-1]).get("createdAt") if closes else None
    key = "|".join(
        [
            str(issue.get("number")),
            _p()._stamp(created),
            str(issue.get("state")),
            _p()._stamp(_p()._time(closed)) if closed else "",
            sha,
        ]
    )
    return key if _p()._RECOVERY_KEY.fullmatch(key) else ""


def _carried_recoveries(repo: str) -> dict[str, str]:
    """The recoveries in RECOVERIES_ENV's file for `repo`; any unusable file,
    or entry, is none."""
    path = os.environ.get(_p().RECOVERIES_ENV)
    if not path or not Path(path).is_file():
        return {}
    try:
        data = _p().json_object(json.loads(Path(path).read_text(encoding="utf-8")))
        if data.get("version") != _p().RECOVERIES_VERSION or data.get("repo") != repo:
            raise ValueError("another version or repository")
        return {
            key: stamp
            for key, stamp in _p().json_object(data.get("recoveries")).items()
            if _p()._RECOVERY_KEY.fullmatch(key)
            and isinstance(stamp, str)
            and _p()._time(stamp) > _p()._time(key.split("|")[1])
        }
    except (OSError, ValueError, _p().PolicyReadError) as exc:
        text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")
        print(f"demotion recoveries not used: {text[:300]}", file=sys.stderr)
        return {}


def _writes_recoveries() -> bool:
    """Whether RECOVERIES_WRITE_ENV is `true`, compared without case."""
    return os.environ.get(_p().RECOVERIES_WRITE_ENV, "").strip().lower() == "true"


def _save_recoveries(repo: str, proven: Mapping[str, str]) -> None:
    """Write `proven` to RECOVERIES_ENV's file when `_writes_recoveries`.
    Best effort: a failure is logged, and the file is left as it was."""
    path = os.environ.get(_p().RECOVERIES_ENV)
    if not path or not _p()._writes_recoveries():
        return
    payload = {
        "version": _p().RECOVERIES_VERSION,
        "repo": repo,
        "recoveries": dict(sorted(proven.items())),
    }
    try:
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        staged = target.with_name(f"{target.name}.tmp")
        staged.write_text(json.dumps(payload, indent=1) + "\n", encoding="utf-8")
        os.replace(staged, target)
    except OSError as exc:
        print(f"demotion recoveries not written: {type(exc).__name__}", file=sys.stderr)


def _read_back_holds(
    pull: dict[str, Any], identity: str | None, pin_hold: bool = True
) -> bool:
    """Whether a merged pull request's read-back holds: the agent identity's
    newest pin comment, among its first 100 comments, is unedited, was
    posted no later than the merge, and names the head that merged. With
    `pin_hold` false (`merge.pin-hold` off) any merged pull request reads back."""
    if not pin_hold:
        return bool(pull.get("merged"))
    comments = _p().json_object(pull.get("comments"))
    if (
        not identity
        or _p().json_object(comments.get("pageInfo")).get("hasNextPage") is not False
    ):
        return False
    pins = [
        (c, pinned)
        for c in map(_p().json_object, _p().json_array(comments.get("nodes")))
        if _p().actor_key(c.get("author")) == str(identity).strip().casefold()
        and (
            pinned := _p().PIN_LINE.match(
                str(c.get("body") or "").split("\n", 1)[0].rstrip()
            )
        )
    ]
    if not pins or not pull.get("merged"):
        return False
    pin, pinned = pins[-1]
    sha = pinned[1]
    return (
        not pin.get("lastEditedAt")
        and _p()._time(pin.get("createdAt")) <= _p()._time(pull.get("mergedAt"))
        and sha == pull.get("headRefOid")
    )


__all__ = (
    "RECOVERABLE_HOLDS",
    "GREEN_RUNS",
    "GREEN_EVENTS",
    "GREEN_PAGES",
    "GREEN_GRID",
    "GREEN_CELL_PAGES",
    "RECOVERIES_ENV",
    "RECOVERIES_WRITE_ENV",
    "RECOVERIES_VERSION",
    "LISTED_MARGIN",
    "_RECOVERY_KEY",
    "_GreenMain",
    "_recovered_at",
    "_recovery_key",
    "_carried_recoveries",
    "_writes_recoveries",
    "_save_recoveries",
    "_read_back_holds",
)
