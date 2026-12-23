# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Batched demotion record reads and shared green-main grid tests."""

from __future__ import annotations

import contextlib
import dataclasses
import io
import pathlib
import re
import subprocess
import sys
import unittest
from datetime import datetime, timedelta
from typing import Any, ClassVar
from unittest import mock
from urllib.parse import quote, unquote

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_demotion as policy_demotion  # noqa: E402
import babysit_merge_policy_gh as policy_gh  # noqa: E402
import babysit_merge_policy_history as policy_history  # noqa: E402
import babysit_util  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    DEMOTION_BODY,
    GREEN_RUNS_PATH,
    IDENTITY,
    MAIN_TIP,
    NOW,
    OPERATOR,
    REPO,
    bot,
    green_run,
    ok,
    read_demotion,
    user,
)


class RecordsFake:
    """`read_demotion`'s reads over many records: the identity's listing names
    each of `records`; the batch query answers each alias it asks for, less
    `dropped`, or fails when it asks for any of `failing`; a single read
    answers its record, or nothing for a number with none."""

    ALIAS = re.compile(r"i(\d+):issue\(number:(\d+)\)")

    def __init__(self, records: dict[int, dict[str, Any]]) -> None:
        self.records = records
        self.dropped: set[int] = set()
        self.failing: set[int] = set()
        self.queries: list[str] = []

    def __call__(self, args: list[str], **_: Any) -> subprocess.CompletedProcess[str]:
        if args[1].startswith(GREEN_RUNS_PATH):
            return ok({"workflow_runs": []})
        query = next(a for a in args if a.startswith("query="))
        variables = dict(a.split("=", 1) for a in args if "=" in a and a[0] != "q")
        self.queries.append(query.split("(", 1)[0].removeprefix("query=query "))
        if "PolicyIssuesByAuthor" in query:
            nodes = [
                {"number": n, "body": DEMOTION_BODY, "lastEditedAt": None}
                for n in self.records
                if variables["a"] == IDENTITY
            ]
            page = {"pageInfo": {"hasNextPage": False, "endCursor": None}}
            return ok({"data": {"repository": {"issues": page | {"nodes": nodes}}}})
        if "PolicyDemotionRecords" in query:
            asked = [int(n) for _, n in self.ALIAS.findall(query)]
            if self.failing & set(asked):
                return ok({"errors": [{"type": "NOT_FOUND"}], "data": None})
            repository = {
                f"i{n}": self.records.get(n) for n in asked if n not in self.dropped
            }
            return ok({"data": {"repository": repository}})
        number = int(variables["n"])
        return ok({"data": {"repository": {"issue": self.records.get(number)}}})


def demotion_record(number: int, **issue: Any) -> dict[str, Any]:
    return {
        "number": number,
        "state": "CLOSED",
        "body": DEMOTION_BODY,
        "createdAt": f"2026-10-12T10:{number:02d}:00Z",
        "author": bot("agent-lanes"),
        "userContentEdits": {"totalCount": 0, "nodes": []},
        "timelineItems": {
            "nodes": [
                {
                    "createdAt": f"2026-10-12T12:{number:02d}:00Z",
                    "actor": user(OPERATOR),
                    "closer": None,
                }
            ]
        },
    } | issue


class ReadDemotionBatched(unittest.TestCase):
    """`read_demotion` reads records `DEMOTION_BATCH` to a query and answers
    exactly as reading each one on its own does."""

    def read(self, fake: RecordsFake, *, per_issue: bool = False) -> Any:
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(policy_gh, "gh_capture", fake))
            if per_issue:
                stack.enter_context(
                    mock.patch.object(
                        policy_demotion, "_demotion_records", lambda *_a: {}
                    )
                )
            return read_demotion()

    def test_45_records_take_two_listings_and_three_batches(self) -> None:
        fake = RecordsFake({n: demotion_record(n) for n in range(1, 46)})
        result = self.read(fake)
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.records, tuple(range(1, 46)))
        self.assertEqual(
            fake.queries,
            ["PolicyIssuesByAuthor"] * 2 + ["PolicyDemotionRecords"] * 3,
        )

    def test_batched_reads_equal_per_issue_reads(self) -> None:
        open_hold = {"state": "OPEN", "timelineItems": {"nodes": []}}
        edit = {"editedAt": "2026-10-12T11:00:00Z", "deletedAt": None}
        edit |= {"editor": bot("agent-lanes"), "diff": "scrubbed"}
        truncated = {
            "body": "scrubbed",
            "userContentEdits": {"totalCount": 150, "nodes": [edit] * 100},
        }
        cases: dict[str, tuple[dict[int, dict[str, Any]], set[int], set[int]]] = {
            "all clear": ({}, set(), set()),
            "a hold before an unreadable record": ({5: open_hold}, set(), set()),
            "a truncated edit history": ({12: truncated}, set(), set()),
            "a batch error falls back": ({3: open_hold}, {7}, set()),
            "an issue missing from the batch answer": ({}, set(), {24}),
            "a missing issue with no single read either": ({}, set(), {30}),
        }
        for name, (overrides, failing, dropped) in cases.items():
            with self.subTest(name):
                records = {n: demotion_record(n) for n in range(1, 31)}
                for n, issue in overrides.items():
                    records[n] |= issue
                if name.startswith("a missing issue"):
                    records[30] = None  # type: ignore[assignment]
                if name.startswith("a hold before"):
                    records[22] = None  # type: ignore[assignment]
                batched_fake = RecordsFake(records)
                batched_fake.failing, batched_fake.dropped = failing, dropped
                batched = self.read(batched_fake)
                expected = self.read(RecordsFake(records), per_issue=True)
                self.assertEqual(batched, expected)
                singles = batched_fake.queries.count("PolicyDemotionRecord")
                if failing:
                    self.assertEqual(singles, policy.DEMOTION_BATCH)
                if dropped:
                    self.assertEqual(singles, len(dropped))

    def test_the_cases_reach_their_answers(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 31)}
        records[12] |= {"userContentEdits": {"totalCount": 101, "nodes": []}}
        self.assertEqual(
            self.read(RecordsFake(records)).reason, "#12 edit-history-incomplete"
        )
        records = {n: demotion_record(n) for n in range(1, 31)}
        records[30] = None  # type: ignore[assignment]
        reason = self.read(RecordsFake(records)).reason
        self.assertEqual(reason, "demotion-unreadable: issue #30 returned nothing")

    OPEN: ClassVar[dict[str, Any]] = {"state": "OPEN", "timelineItems": {"nodes": []}}

    def test_a_hold_keeps_the_newest_clear_as_the_floor(self) -> None:
        opened_later = self.OPEN | {"createdAt": "2026-10-12T13:00:00Z"}
        cases = {
            "open after the cleared ones": (4, (1, 2, 3, 4), "12:03"),
            "open before the cleared ones": (1, (1,), "12:04"),
        }
        for name, (held, records, clear) in cases.items():
            with self.subTest(name):
                fake = RecordsFake(
                    {
                        n: demotion_record(n, **(opened_later if n == held else {}))
                        for n in range(1, 5)
                    }
                )
                newest = datetime.fromisoformat(f"2026-10-12T{clear}:00Z")
                self.assertEqual(
                    self.read(fake),
                    policy.Demotion(True, f"#{held} open", records, None, newest),
                )

    def test_a_clear_after_the_hold_began_does_not_raise_the_floor(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 4)}
        records[3] |= self.OPEN | {"createdAt": "2026-10-12T12:01:30Z"}
        self.assertEqual(
            self.read(RecordsFake(records)),
            policy.Demotion(
                True,
                "#3 open",
                (1, 2, 3),
                None,
                datetime.fromisoformat("2026-10-12T12:01:00Z"),
            ),
        )
        records[3] |= {"createdAt": "2026-10-12T12:00:30Z"}
        self.assertEqual(
            self.read(RecordsFake(records)),
            policy.Demotion(True, "#3 open", (1, 2, 3)),
        )

    def test_any_failure_after_a_hold_keeps_the_hold(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 6)}
        records[2] |= self.OPEN
        real = policy._record_hold

        def broken_at(number: int) -> Any:
            def judge(issue: Any, human: Any) -> Any:
                if issue["number"] == number:
                    raise RuntimeError("unexpected shape")
                return real(issue, human)

            return judge

        with mock.patch.object(policy_demotion, "_record_hold", broken_at(4)):
            self.assertEqual(
                self.read(RecordsFake(records)),
                policy.Demotion(True, "#2 open", (1, 2)),
            )
        with (
            mock.patch.object(policy_demotion, "_record_hold", broken_at(1)),
            self.assertRaises(RuntimeError),
        ):
            self.read(RecordsFake(records))

    def test_a_read_failure_after_a_hold_keeps_the_hold_with_no_clear(self) -> None:
        records = {n: demotion_record(n) for n in range(1, 31)}
        records[5] |= self.OPEN
        records[22] = None  # type: ignore[assignment]
        self.assertEqual(
            self.read(RecordsFake(records)),
            policy.Demotion(True, "#5 open", (1, 2, 3, 4, 5)),
        )

    def test_a_hold_with_no_cleared_record_keeps_the_enabling_commit(self) -> None:
        fake = RecordsFake({1: demotion_record(1, **self.OPEN)})
        result = self.read(fake)
        self.assertEqual(result, policy.Demotion(True, "#1 open", (1,)))
        enabled = datetime.fromisoformat("2026-10-01T00:00:00Z")
        with mock.patch.object(policy_history, "enabled_since", return_value=enabled):
            self.assertEqual(policy.merged_since_floor(REPO, "a" * 40, result), enabled)
        cleared = dataclasses.replace(
            result, cleared_at=datetime.fromisoformat("2026-10-12T12:03:00Z")
        )
        with mock.patch.object(policy_history, "enabled_since", return_value=enabled):
            self.assertEqual(
                policy.merged_since_floor(REPO, "a" * 40, cleared), cleared.cleared_at
            )


class GreenRunsApi:
    """GitHub's green-run listing over `runs`: each endpoint's event and
    `created=a..b` range, both ends included, newest first, 100 a page. A
    compare answers ahead and main's tip is `MAIN_TIP`."""

    QUERY = re.compile(
        r"event=(\w+)&status=success&created=([^&]+)\.\.([^&]+)&per_page=100&page=(\d+)$"
    )

    def __init__(self, runs: list[dict[str, Any]]) -> None:
        self.runs = runs
        self.listings: list[str] = []

    def __call__(self, args: list[str], **_: Any) -> subprocess.CompletedProcess[str]:
        endpoint = unquote(args[1])
        if endpoint.startswith(GREEN_RUNS_PATH):
            self.listings.append(endpoint)
            event, since, until, page = self.QUERY.search(endpoint).groups()
            low, high = datetime.fromisoformat(since), datetime.fromisoformat(until)
            hits = sorted(
                (
                    run
                    for run in self.runs
                    if run["event"] == event
                    and low <= datetime.fromisoformat(run["created_at"]) <= high
                ),
                key=lambda run: run["created_at"],
                reverse=True,
            )
            first = (int(page) - 1) * 100
            return ok({"workflow_runs": hits[first : first + 100]})
        if "/compare/" in endpoint:
            return ok({"status": "ahead"})
        if endpoint.endswith("/git/ref/heads/main"):
            return ok({"object": {"sha": MAIN_TIP}})
        raise AssertionError(f"unexpected gh call: {args}")


class PerRecordGreenMain(policy._GreenMain):
    """The reference: each record's span listed by its own `created=` range,
    as `_GreenMain._window` read it before the shared grid. A pin: it proves
    the grid answers the same, not that either answer is right."""

    def _window(self, since: str, until: str) -> list[dict[str, Any]]:
        found: list[dict[str, Any]] = []
        created = quote(f"{since}..{until}", safe=":")
        for event in policy.GREEN_EVENTS:
            for page in range(1, policy.GREEN_PAGES + 1):
                answer = self._read(
                    policy.GREEN_RUNS.format(
                        self.owner, self.name, event, created, page
                    )
                )
                runs = babysit_util.json_array(
                    babysit_util.json_object(answer).get("workflow_runs")
                )
                found += map(babysit_util.json_object, runs)
                if len(runs) < 100:
                    break
            else:
                raise policy.PolicyReadError(
                    f"{event} green runs: more than {policy.GREEN_PAGES} pages"
                )
        return found


def grid_run(created_at: str, **fields: Any) -> dict[str, Any]:
    return green_run(id=next(GRID_IDS), created_at=created_at) | fields


GRID_IDS = iter(range(10_000, 1_000_000))


GRID_RECORD = "2026-10-14T03:00:00Z"


def minutes_from(start: str, count: int, **fields: Any) -> list[dict[str, Any]]:
    base = datetime.fromisoformat(start)
    return [
        grid_run(
            (base + timedelta(minutes=i)).strftime("%Y-%m-%dT%H:%M:%SZ"),
            **({"run_attempt": 2} | fields),
        )
        for i in range(count)
    ]


class SharedGreenGrid(unittest.TestCase):
    """Records read main's green runs from shared `GREEN_GRID` cells, each
    page once per `read_demotion`, and each record's recovery is the one its
    own span listing gives; only a cell overflowing where the span would not
    answers differently, and that holds."""

    def recovered(
        self, green_class: type, runs: list[dict[str, Any]], created: str = GRID_RECORD
    ) -> Any:
        api = GreenRunsApi(runs)
        issue = {
            "body": DEMOTION_BODY,
            "createdAt": created,
            "userContentEdits": {"totalCount": 0, "nodes": []},
        }
        green = green_class("owner", "repo")
        green.local = False
        with mock.patch.object(policy_gh, "gh_capture", api):
            try:
                return policy._recovered_at(issue, lambda _: False, green, NOW)
            except policy.PolicyReadError as exc:
                return exc

    def test_each_recovery_matches_the_per_record_listing(self) -> None:
        at = datetime.fromisoformat
        cases = {
            "none": ([], None),
            "only before the record": ([grid_run("2026-10-13T00:00:00Z")], None),
            "at the record's own second": ([grid_run(GRID_RECORD)], None),
            "after the record": (
                [grid_run("2026-10-14T05:00:00Z")],
                at("2026-10-14T05:00:00Z"),
            ),
            "before and after": (
                [grid_run("2026-10-13T00:00:00Z"), grid_run("2026-10-15T00:00:00Z")],
                at("2026-10-15T00:00:00Z"),
            ),
            "on the line between two cells": (
                [grid_run("2026-10-19T10:00:00Z")],
                at("2026-10-19T10:00:00Z"),
            ),
            "on the line between two spans": (
                [grid_run("2026-10-21T03:00:00Z")],
                at("2026-10-21T03:00:00Z"),
            ),
            "in a later span": (
                [grid_run("2026-10-29T00:00:00Z")],
                at("2026-10-29T00:00:00Z"),
            ),
            "a schedule run beside two pages of dispatch runs": (
                [
                    *minutes_from("2026-10-15T00:00:00Z", 150),
                    grid_run("2026-10-14T04:00:00Z", event="schedule"),
                ],
                at("2026-10-14T04:00:00Z"),
            ),
            "the earliest on a second page": (
                [
                    *minutes_from("2026-10-15T00:00:00Z", 150),
                    grid_run("2026-10-14T04:00:00Z"),
                ],
                at("2026-10-14T04:00:00Z"),
            ),
        }
        for name, (runs, expected) in cases.items():
            with self.subTest(name):
                self.assertEqual(self.recovered(PerRecordGreenMain, runs), expected)
                self.assertEqual(self.recovered(policy._GreenMain, runs), expected)

    def test_a_span_past_the_page_bound_raises_though_no_cell_is(self) -> None:
        runs = [
            grid_run("2026-10-14T03:30:00Z"),
            *minutes_from("2026-10-14T04:00:00Z", 300),
            *minutes_from("2026-10-19T10:00:00Z", 199),
        ]
        for green_class in (PerRecordGreenMain, policy._GreenMain):
            with self.subTest(green_class.__name__):
                got = self.recovered(green_class, runs)
                self.assertIsInstance(got, policy.PolicyReadError)
                self.assertEqual(
                    str(got), "workflow_dispatch green runs: more than 5 pages"
                )
        for green_class in (PerRecordGreenMain, policy._GreenMain):
            self.assertEqual(
                self.recovered(green_class, runs[:-1]),
                datetime.fromisoformat("2026-10-14T03:30:00Z"),
            )

    def test_a_cell_past_its_page_bound_raises_only_after_the_record(self) -> None:
        """1000 runs in the cell before the record: the cell is listed from
        the record, so it holds one run and clears, as the span does. 1000 in
        the next cell after the span ends: the span holds none of them and
        clears, but the shared cell cannot be read whole."""
        before = [
            *minutes_from("2026-10-12T11:00:00Z", 1000),
            grid_run("2026-10-14T05:00:00Z"),
        ]
        for green_class in (PerRecordGreenMain, policy._GreenMain):
            self.assertEqual(
                self.recovered(green_class, before),
                datetime.fromisoformat("2026-10-14T05:00:00Z"),
            )
        after = [
            grid_run("2026-10-14T05:00:00Z"),
            *minutes_from("2026-10-21T04:00:00Z", 1000),
        ]
        self.assertEqual(
            self.recovered(PerRecordGreenMain, after),
            datetime.fromisoformat("2026-10-14T05:00:00Z"),
        )
        got = self.recovered(policy._GreenMain, after)
        self.assertIsInstance(got, policy.PolicyReadError)
        self.assertEqual(
            str(got),
            "workflow_dispatch green runs: more than 10 pages"
            " in the week from 2026-10-19T10:00:00Z",
        )

    def test_a_busy_week_before_the_record_still_reads(self) -> None:
        runs = [
            *minutes_from("2026-10-12T11:00:00Z", 998),
            grid_run("2026-10-14T05:00:00Z"),
        ]
        self.assertEqual(
            self.recovered(policy._GreenMain, runs),
            datetime.fromisoformat("2026-10-14T05:00:00Z"),
        )

    def read(self, records: dict[int, str], runs: list[dict[str, Any]]) -> Any:
        """`read_demotion` over open red-main records filed at `records`'
        times, with `GreenRunsApi(runs)` answering every REST read."""
        api = GreenRunsApi(runs)
        fake = RecordsFake(
            {
                n: demotion_record(
                    n, createdAt=created, state="OPEN", timelineItems={"nodes": []}
                )
                for n, created in records.items()
            }
        )

        def gh(args: list[str], **kwargs: Any) -> subprocess.CompletedProcess[str]:
            return fake(args, **kwargs) if args[:2] == ["api", "graphql"] else api(args)

        with mock.patch.object(policy_gh, "gh_capture", gh):
            return read_demotion(), api.listings

    def test_records_filed_close_together_read_each_page_once(self) -> None:
        records = {
            1: GRID_RECORD,
            2: "2026-10-16T08:00:00Z",
            3: "2026-10-18T20:00:00Z",
        }
        result, listings = self.read(records, [grid_run("2026-10-20T00:00:00Z")])
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, datetime.fromisoformat("2026-10-20T00:00:00Z")
        )
        cells = (
            f"created={GRID_RECORD}..2026-10-19T10:00:00Z",
            "created=2026-10-19T10:00:00Z..2026-10-26T10:00:00Z",
        )
        self.assertEqual(
            sorted(listings),
            sorted(
                f"{GREEN_RUNS_PATH}?branch=main&event={event}&status=success"
                f"&{cell}&per_page=100&page=1"
                for cell in cells
                for event in ("schedule", "workflow_dispatch")
            ),
        )

    def test_one_record_reads_its_first_cell_from_its_own_time(self) -> None:
        """The record's span straddles two cells: the first is listed from
        the record, not from the grid line before it; the second from its
        start."""
        result, listings = self.read(
            {1: GRID_RECORD}, [grid_run("2026-10-14T05:00:00Z")]
        )
        self.assertEqual(
            result.cleared_at, datetime.fromisoformat("2026-10-14T05:00:00Z")
        )
        cells = (
            f"created={GRID_RECORD}..2026-10-19T10:00:00Z",
            "created=2026-10-19T10:00:00Z..2026-10-26T10:00:00Z",
        )
        self.assertEqual(
            sorted(listings),
            sorted(
                f"{GREEN_RUNS_PATH}?branch=main&event={event}&status=success"
                f"&{cell}&per_page=100&page=1"
                for cell in cells
                for event in ("schedule", "workflow_dispatch")
            ),
        )

    def test_a_cell_read_from_a_later_time_is_read_again_for_an_earlier_one(
        self,
    ) -> None:
        """An earlier record's later span can list a cell from inside it
        before a record filed earlier in that cell is read: that record still
        sees the green between its filing and the first listing's start."""
        at = datetime.fromisoformat
        runs = [grid_run("2026-10-13T00:00:00Z"), grid_run("2026-10-14T00:00:00Z")]
        green = policy._GreenMain("owner", "repo")
        with mock.patch.object(policy_gh, "gh_capture", GreenRunsApi(runs)):
            later = next(green.listed(at("2026-10-13T12:00:00Z"), NOW))
            earlier = next(green.listed(at("2026-10-12T12:00:00Z"), NOW))
        self.assertEqual(
            (later["created_at"], earlier["created_at"]),
            ("2026-10-14T00:00:00Z", "2026-10-13T00:00:00Z"),
        )

    def test_a_span_past_the_page_bound_holds_the_record(self) -> None:
        runs = [
            grid_run("2026-10-14T03:30:00Z"),
            *minutes_from("2026-10-14T04:00:00Z", 300),
            *minutes_from("2026-10-19T10:00:00Z", 199),
        ]
        with contextlib.redirect_stderr(io.StringIO()) as err:
            result, _ = self.read({1: GRID_RECORD}, runs)
        self.assertEqual((result.active, result.reason), (True, "#1 open"))
        self.assertIn(
            "recovery read failed: workflow_dispatch green runs", err.getvalue()
        )


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
