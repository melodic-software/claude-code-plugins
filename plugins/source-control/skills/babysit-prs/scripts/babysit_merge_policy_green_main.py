from __future__ import annotations

import json
import os
import re
import sys
from collections.abc import Callable, Iterator, Mapping
from datetime import UTC, datetime, timedelta
from functools import partial
from pathlib import Path
from typing import Any
from urllib.parse import quote

import babysit_merge_policy_carry as _carry
import babysit_merge_policy_config as _config
import babysit_merge_policy_demotion as _demotion
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_lift as _lift_mod
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_types as _types
from babysit_util import dig, json_array, json_object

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
            _config.pin_holds, f"{owner}/{name}"
        )

    def holds_pins(self) -> bool:
        if callable(self.pin_hold):
            self.pin_hold = self.pin_hold()
        return self.pin_hold

    def _read(self, endpoint: str) -> Any:
        with _gh.single_attempt():
            status, answer = _gh._get(endpoint)
            if status is None or status >= 500:
                status, answer = _gh._get(endpoint)
        if status != 200:
            raise _types.PolicyReadError(f"{endpoint}: {status}")
        return answer

    def _cell(self, event: str, cell: int, low: datetime) -> list[dict[str, Any]]:
        import babysit_merge_policy as _policy

        start = GREEN_GRID + cell * _policy.GREEN_SPAN
        begin = max(start, low.replace(microsecond=0))
        listed = self.cells.get((event, cell))
        if listed is None or listed[0] > begin:
            self.first_listed = self.first_listed or datetime.now(UTC) - LISTED_MARGIN
            created = quote(
                f"{_gh._stamp(begin)}..{_gh._stamp(start + _policy.GREEN_SPAN)}",
                safe=":",
            )
            found: list[dict[str, Any]] = []
            for page in range(1, GREEN_CELL_PAGES + 1):
                answer = self._read(
                    GREEN_RUNS.format(self.owner, self.name, event, created, page)
                )
                runs = json_array(json_object(answer).get("workflow_runs"))
                found += map(json_object, runs)
                if len(runs) < 100:
                    break
            else:
                raise _types.PolicyReadError(
                    f"{event} green runs: more than {GREEN_CELL_PAGES} pages"
                    f" in the week from {_gh._stamp(start)}"
                )
            self.cells[event, cell] = (begin, found)
        return self.cells[event, cell][1]

    def _window(self, since: str, until: str) -> list[dict[str, Any]]:
        import babysit_merge_policy as _policy

        low, high = _gh._time(since), _gh._time(until)
        first = (low - GREEN_GRID) // _policy.GREEN_SPAN
        last = max(first, -((GREEN_GRID - high) // _policy.GREEN_SPAN) - 1)
        found: list[dict[str, Any]] = []
        for event in GREEN_EVENTS:
            runs = [
                run
                for cell in range(first, last + 1)
                for run in self._cell(event, cell, low)
                if low <= _gh._time(run.get("created_at")) <= high
                and (
                    cell == first
                    or _gh._time(run.get("created_at"))
                    > GREEN_GRID + cell * _policy.GREEN_SPAN
                )
            ]
            if len(runs) >= GREEN_PAGES * 100:
                raise _types.PolicyReadError(
                    f"{event} green runs: more than {GREEN_PAGES} pages"
                )
            found += runs
        return found

    def listed(self, since: datetime, now: datetime) -> Iterator[dict[str, Any]]:
        import babysit_merge_policy as _policy

        for span in range(_policy.GREEN_SPANS):
            start = since + span * _policy.GREEN_SPAN
            if start > now:
                return
            yield from self._span(start, min(start + _policy.GREEN_SPAN, now))
        raise _types.PolicyReadError(
            f"green runs: more than {_policy.GREEN_SPANS} spans"
        )

    def _span(self, start: datetime, end: datetime) -> list[dict[str, Any]]:
        stamp, until = _gh._stamp(start), _gh._stamp(end)
        if stamp not in self.runs:
            repo = f"{self.owner}/{self.name}"
            self.runs[stamp] = sorted(
                (
                    run
                    for run in self._window(stamp, until)
                    if run.get("conclusion") == "success"
                    and run.get("run_attempt") == 1
                    and run.get("head_branch") == "main"
                    and json_object(run.get("head_repository")).get("full_name") == repo
                    and _types.SHA_RE.fullmatch(str(run.get("head_sha") or ""))
                    and (
                        run.get("event") == "schedule"
                        or (
                            run.get("event") == "workflow_dispatch"
                            and json_object(run.get("actor")).get("login")
                            == _types.DEMOTION_FILER
                            and json_object(run.get("triggering_actor")).get("login")
                            == _types.DEMOTION_FILER
                        )
                    )
                ),
                key=lambda run: _gh._time(run.get("created_at")),
            )
        return self.runs[stamp]

    def settled(self, start: datetime, end: datetime) -> bool:
        if self.first_listed is None:
            return False
        created = quote(f"{_gh._stamp(start)}..{_gh._stamp(end)}", safe=":")
        try:
            answer = json_object(
                self._read(
                    f"repos/{self.owner}/{self.name}/actions/workflows/"
                    f"pr-require-checks.yml/runs?branch=main&created={created}&per_page=100"
                )
            )
        except _types.PolicyReadError:
            return False
        runs = [json_object(run) for run in json_array(answer.get("workflow_runs"))]
        try:
            return answer.get("total_count") == len(runs) and all(
                run.get("status") == "completed"
                and _gh._time(run.get("updated_at")) < self.first_listed
                for run in runs
            )
        except _types.PolicyReadError:
            return False

    def ahead(self, base: str, head: str) -> bool:
        if (base, head) not in self.compares:
            local = None if base == head else self._local_ancestor(base, head)
            if local is not None:
                self.compares[base, head] = "ahead" if local else "not-ancestor"
            else:
                answer = self._read(
                    f"repos/{self.owner}/{self.name}/compare/{base}...{head}"
                )
                self.compares[base, head] = json_object(answer).get("status")
        return self.compares[base, head] == "ahead"

    def _local_ancestor(self, ancestor: str, sha: str) -> bool | None:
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
        tip = self.main_tip()
        return sha == tip or self.ahead(sha, tip)

    def main_tip(self) -> str:
        if self.tip is None:
            self.tip = _carry.passed_main_tip(self.owner, self.name)
        if self.tip is None:
            answer = self._read(f"repos/{self.owner}/{self.name}/git/ref/heads/main")
            tip = str(dig(answer, "object", "sha") or "")
            if not _types.SHA_RE.fullmatch(tip):
                raise _types.PolicyReadError("main's tip names no commit")
            self.tip = tip
        return self.tip


def _recovered_at(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    now: datetime,
) -> datetime | None:
    first = str(issue.get("body") or "").lstrip().split("\n", 1)[0].rstrip()
    sha = _demotion.red_main_record(first)
    if sha is None or _demotion._edits_refusal(issue, human):
        return None
    created = _gh._time(issue.get("createdAt"))
    key = _recovery_key(issue, created, sha)
    if key in green.carried:
        green.proven[key] = green.carried[key]
        return _gh._time(green.carried[key])
    for run in green.listed(created, now):
        if _gh._time(run.get("created_at")) <= created:
            continue
        head = str(run["head_sha"])
        if green.ahead(sha, head) and green.on_main(head):
            recovered = _gh._time(run.get("created_at"))
            if key and _writes_recoveries() and green.settled(created, recovered):
                green.proven[key] = _gh._stamp(recovered)
            return recovered
    return None


def _recovery_key(issue: dict[str, Any], created: datetime, sha: str) -> str:
    closed = _demotion._newest_close(issue).get("createdAt")
    key = "|".join(
        [
            str(issue.get("number")),
            _gh._stamp(created),
            str(issue.get("state")),
            _gh._stamp(_gh._time(closed)) if closed else "",
            sha,
        ]
    )
    return key if _RECOVERY_KEY.fullmatch(key) else ""


def _carried_recoveries(repo: str) -> dict[str, str]:
    path = os.environ.get(RECOVERIES_ENV)
    if not path or not Path(path).is_file():
        return {}
    try:
        data = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
        if data.get("version") != RECOVERIES_VERSION or data.get("repo") != repo:
            raise ValueError("another version or repository")
        return {
            key: stamp
            for key, stamp in json_object(data.get("recoveries")).items()
            if _RECOVERY_KEY.fullmatch(key)
            and isinstance(stamp, str)
            and _gh._time(stamp) > _gh._time(key.split("|")[1])
        }
    except (OSError, ValueError, _types.PolicyReadError) as exc:
        text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")
        print(f"demotion recoveries not used: {text[:300]}", file=sys.stderr)
        return {}


def _writes_recoveries() -> bool:
    return os.environ.get(RECOVERIES_WRITE_ENV, "").strip().lower() == "true"


def _save_recoveries(repo: str, proven: Mapping[str, str]) -> None:
    path = os.environ.get(RECOVERIES_ENV)
    if not path or not _writes_recoveries():
        return
    payload = {
        "version": RECOVERIES_VERSION,
        "repo": repo,
        "recoveries": dict(sorted(proven.items())),
    }
    try:
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        staged = target.with_name(f"{target.name}.tmp")
        staged.write_text(json.dumps(payload, indent=1) + "\n", encoding="utf-8")
        staged.replace(target)
    except OSError as exc:
        print(f"demotion recoveries not written: {type(exc).__name__}", file=sys.stderr)


def _read_back_holds(
    pull: dict[str, Any], identity: str | None, pin_hold: bool = True
) -> bool:
    if not pin_hold:
        return bool(pull.get("merged"))
    comments = json_object(pull.get("comments"))
    if (
        not identity
        or json_object(comments.get("pageInfo")).get("hasNextPage") is not False
    ):
        return False
    pins = [
        (c, pinned)
        for c in map(json_object, json_array(comments.get("nodes")))
        if _queue.actor_key(c.get("author")) == str(identity).strip().casefold()
        and (
            pinned := _lift_mod.PIN_LINE.match(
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
        and _gh._time(pin.get("createdAt")) <= _gh._time(pull.get("mergedAt"))
        and sha == pull.get("headRefOid")
    )


__all__ = (
    "GREEN_CELL_PAGES",
    "GREEN_EVENTS",
    "GREEN_GRID",
    "GREEN_PAGES",
    "GREEN_RUNS",
    "LISTED_MARGIN",
    "RECOVERABLE_HOLDS",
    "RECOVERIES_ENV",
    "RECOVERIES_VERSION",
    "RECOVERIES_WRITE_ENV",
    "_RECOVERY_KEY",
    "_GreenMain",
    "_carried_recoveries",
    "_read_back_holds",
    "_recovered_at",
    "_recovery_key",
    "_save_recoveries",
    "_writes_recoveries",
)
