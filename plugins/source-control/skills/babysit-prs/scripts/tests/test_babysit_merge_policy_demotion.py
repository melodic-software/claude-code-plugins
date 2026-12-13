# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Demotion reading, green-run auto-clear, and revert record tests."""

from __future__ import annotations

import contextlib
import io
import json
import os
import pathlib
import shutil
import sys
import tempfile
import unittest
from typing import Any
from unittest import mock

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    DEMOTION_BODY,
    DISPATCH_RUNS,
    GREEN_HEAD,
    GREEN_RUNS_PATH,
    IDENTITY,
    MAIN_TIP,
    NOW,
    OPERATOR,
    PR_CREATED,
    REPO,
    REVERT_BODY,
    SCHEDULE_RUNS,
    TIMEOUT,
    Answers,
    GhFake,
    bot,
    demotion_fake,
    green_run,
    green_runs,
    later_spans,
    permissions,
    read_demotion,
    user,
)

FAILED_HEAD = "b" * 40


class ReadDemotion(unittest.TestCase):
    def test_closed_directly_by_a_human_with_no_non_human_edit_is_clear(self) -> None:
        demotion_fake(self)
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.records, (9,))
        self.assertEqual(
            (result.newest_created, result.cleared_at),
            (
                policy.datetime.fromisoformat("2026-10-12T10:00:00Z"),
                policy.datetime.fromisoformat("2026-10-12T12:00:00Z"),
            ),
        )

    def test_a_cleared_record_without_a_close_time_is_off(self) -> None:
        demotion_fake(
            self,
            timelineItems={"nodes": [{"actor": user(OPERATOR), "closer": None}]},
        )
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertTrue(result.reason.startswith("demotion-unreadable"), result.reason)

    def test_no_record_has_no_window_restart(self) -> None:
        gh = demotion_fake(self)
        empty = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": empty}}
        result = read_demotion()
        self.assertEqual(
            (result.active, result.newest_created, result.cleared_at),
            (False, None, None),
        )

    def test_open_is_off(self) -> None:
        demotion_fake(self, state="OPEN", timelineItems={"nodes": []})
        self.assertTrue(read_demotion().active)

    def test_closed_by_the_identity_is_off(self) -> None:
        demotion_fake(
            self,
            timelineItems={"nodes": [{"actor": bot("agent-lanes"), "closer": None}]},
        )
        self.assertTrue(read_demotion().active)

    def test_closed_by_a_pull_request_reference_is_off(self) -> None:
        demotion_fake(
            self,
            timelineItems={
                "nodes": [
                    {"actor": user(OPERATOR), "closer": {"__typename": "PullRequest"}}
                ]
            },
        )
        self.assertTrue(read_demotion().active)

    def test_issues_past_the_page_limit_are_off(self) -> None:
        gh = demotion_fake(self)
        page = {"pageInfo": {"hasNextPage": True, "endCursor": "next"}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": page}}
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertIn(f"more than {policy.ISSUES_PAGE_LIMIT} pages", result.reason)

    def test_marker_beyond_a_truncated_edit_history_is_off(self) -> None:
        edit = {"editedAt": "2026-10-12T11:00:00Z", "deletedAt": None}
        edit |= {"editor": bot("agent-lanes"), "diff": "scrubbed"}
        demotion_fake(
            self,
            state="OPEN",
            body="scrubbed",
            lastEditedAt="2026-10-12T11:00:00Z",
            userContentEdits={"totalCount": 150, "nodes": [edit] * 100},
            timelineItems={"nodes": []},
        )
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertEqual(result.reason, "#9 edit-history-incomplete")

    def test_marker_edited_away_by_the_identity_is_still_found_and_off(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": "PR #5",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(
            self,
            body="PR #5",
            lastEditedAt="2026-10-12T11:00:00Z",
            userContentEdits=edits,
        )
        result = read_demotion()
        self.assertEqual(result.records, (9,))
        self.assertTrue(result.active)

    def test_role_label_removed_is_still_off(self) -> None:
        gh = demotion_fake(
            self,
            timelineItems={"nodes": [{"actor": bot("agent-lanes"), "closer": None}]},
        )
        result = read_demotion()
        self.assertEqual((result.active, result.records), (True, (9,)))
        queries = [a for call in gh.calls for a in call if a.startswith("query=")]
        self.assertEqual(len(queries), 3)
        for query in queries:
            self.assertNotIn("labels", query)

    def test_only_the_earliest_revision_at_creation_is_the_original(self) -> None:
        edits = {
            "totalCount": 3,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": user(OPERATOR),
                    "diff": DEMOTION_BODY + " note",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY + " rewritten",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(self, lastEditedAt="2026-10-12T11:00:00Z", userContentEdits=edits)
        result = read_demotion()
        self.assertEqual(result.reason, "#9 edited-by-non-human")

    def test_a_null_author_or_editor_is_never_the_original(self) -> None:
        original = {
            "editedAt": "2026-10-12T10:00:00Z",
            "deletedAt": None,
            "editor": None,
            "diff": DEMOTION_BODY,
        }
        for name, author, editor in (
            ("both null", None, None),
            ("null editor", bot("agent-lanes"), None),
            ("null author", None, bot("agent-lanes")),
        ):
            with self.subTest(name):
                edits = {"totalCount": 1, "nodes": [original | {"editor": editor}]}
                demotion_fake(self, author=author, userContentEdits=edits)
                self.assertEqual(read_demotion().reason, "#9 edited-by-non-human")

    def test_any_non_human_edit_is_off(self) -> None:
        for editor in (bot("renovate"), user("reader"), None):
            with self.subTest(editor):
                edits = {
                    "totalCount": 2,
                    "nodes": [
                        {
                            "editedAt": "2026-10-12T11:00:00Z",
                            "deletedAt": None,
                            "editor": editor,
                            "diff": DEMOTION_BODY + " x",
                        },
                        {
                            "editedAt": "2026-10-12T10:00:00Z",
                            "deletedAt": None,
                            "editor": bot("agent-lanes"),
                            "diff": DEMOTION_BODY,
                        },
                    ],
                }
                demotion_fake(
                    self, lastEditedAt="2026-10-12T11:00:00Z", userContentEdits=edits
                )
                self.assertTrue(read_demotion().active)

    def test_a_human_edit_keeps_it_clear(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": user(OPERATOR),
                    "diff": DEMOTION_BODY + " note",
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(self, lastEditedAt="2026-10-12T11:00:00Z", userContentEdits=edits)
        self.assertFalse(read_demotion().active)

    def test_an_unedited_issue_without_the_marker_is_not_a_record(self) -> None:
        demotion_fake(self, body="an unrelated lane issue", state="OPEN")
        result = read_demotion()
        self.assertEqual((result.active, result.records), (False, ()))

    def test_an_unreadable_listing_is_off(self) -> None:
        gh = demotion_fake(self)
        gh.graphql["PolicyIssuesByAuthor"] = 502
        self.assertTrue(read_demotion().active)

    def test_a_listing_page_without_a_boolean_has_next_page_is_off(self) -> None:
        gh = demotion_fake(self)
        page = {"pageInfo": {"endCursor": "p0"}, "nodes": []}
        gh.graphql["PolicyIssuesByAuthor"] = {"repository": {"issues": page}}
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertTrue(result.reason.startswith("demotion-unreadable"), result.reason)

    def test_a_timestamp_without_an_offset_is_off(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T11:00:00Z",
                    "deletedAt": None,
                    "editor": user(OPERATOR),
                    "diff": DEMOTION_BODY + " note",
                },
                {
                    "editedAt": "2026-10-12T10:00:00",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY,
                },
            ],
        }
        demotion_fake(
            self,
            createdAt="2026-10-12T10:00:00",
            lastEditedAt="2026-10-12T11:00:00Z",
            userContentEdits=edits,
        )
        result = read_demotion()
        self.assertTrue(result.active)
        self.assertTrue(result.reason.startswith("demotion-unreadable"), result.reason)


SETTLED_RUNS = (
    f"repos/{REPO}/actions/workflows/pr-require-checks.yml/runs"
    "?branch=main&created=2026-10-12T10:00:00Z..2026-10-12T11:00:00Z&per_page=100"
)


class AutoClearOnGreen(unittest.TestCase):
    """An open `schedule` or `dispatch` record clears once a newer attempt-1
    green full run on main sits at a later commit; a green full run clears
    no other record."""

    def fake(self, body: str = DEMOTION_BODY, runs: Any = None, **issue: Any) -> GhFake:
        issue = {"state": "OPEN", "timelineItems": {"nodes": []}} | issue
        gh = demotion_fake(self, body=body, **issue)
        gh.rest[DISPATCH_RUNS] = (
            {"workflow_runs": [green_run()]} if runs is None else runs
        )
        gh.rest[f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}"] = {
            "status": "ahead"
        }
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": MAIN_TIP}}
        gh.rest[f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}"] = {"status": "ahead"}
        return gh

    def test_a_newer_descendant_green_clears_and_sets_the_floor(self) -> None:
        for signal in ("dispatch", "schedule"):
            with self.subTest(signal):
                self.fake(body=DEMOTION_BODY.replace("dispatch", signal))
                result = read_demotion()
                self.assertFalse(result.active, result.reason)
                self.assertEqual(result.records, (9,))
                self.assertEqual(
                    (result.newest_created, result.cleared_at),
                    (
                        policy.datetime.fromisoformat("2026-10-12T10:00:00Z"),
                        policy.datetime.fromisoformat("2026-10-12T11:00:00Z"),
                    ),
                )

    def test_the_earliest_qualifying_listed_run_is_the_floor(self) -> None:
        later = green_run(id=501, created_at="2026-10-12T13:00:00Z")
        self.fake(runs={"workflow_runs": [later, green_run()]})
        self.assertEqual(
            read_demotion().cleared_at,
            policy.datetime.fromisoformat("2026-10-12T11:00:00Z"),
        )

    def test_a_schedule_run_counts(self) -> None:
        self.fake(
            runs={
                "workflow_runs": [
                    green_run(
                        event="schedule",
                        actor={"login": OPERATOR},
                        triggering_actor={"login": OPERATOR},
                    )
                ]
            }
        )
        self.assertFalse(read_demotion().active)

    def test_without_a_qualifying_green_it_stays(self) -> None:
        for name, run in (
            ("none", None),
            ("before the record", green_run(created_at="2026-10-12T09:00:00Z")),
            ("attempt 2", green_run(run_attempt=2)),
            ("failed", green_run(conclusion="failure")),
            ("off main", green_run(head_branch="feature")),
            ("a fork", green_run(head_repository={"full_name": "fork/repo"})),
            (
                "a person's dispatch",
                green_run(
                    actor={"login": OPERATOR}, triggering_actor={"login": OPERATOR}
                ),
            ),
            ("a person's re-run", green_run(triggering_actor={"login": OPERATOR})),
            ("a push", green_run(event="push")),
            ("no head", green_run(head_sha="nope")),
        ):
            with self.subTest(name):
                self.fake(runs={"workflow_runs": [run] if run else []})
                result = read_demotion()
                self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def test_a_green_at_the_failed_head_or_off_its_history_stays(self) -> None:
        for status in ("identical", "behind", "diverged"):
            with self.subTest(status):
                gh = self.fake()
                gh.rest[f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}"] = {
                    "status": status
                }
                self.assertTrue(read_demotion().active)

    def test_a_green_not_on_main_stays(self) -> None:
        for status in ("behind", "diverged"):
            with self.subTest(status):
                gh = self.fake()
                gh.rest[f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}"] = {
                    "status": status
                }
                self.assertTrue(read_demotion().active)

    def test_a_green_at_main_tip_needs_no_on_main_compare(self) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": GREEN_HEAD}}
        del gh.rest[f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}"]
        self.assertFalse(read_demotion().active)

    def test_any_failed_read_stays(self) -> None:
        for endpoint in (
            SCHEDULE_RUNS,
            DISPATCH_RUNS,
            f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}",
            f"repos/{REPO}/git/ref/heads/main",
            f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}",
        ):
            with self.subTest(endpoint):
                gh = self.fake()
                gh.rest[endpoint] = 502
                result = read_demotion()
                self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def listings(self, gh: GhFake) -> int:
        return sum(1 for call in gh.calls if call[1] == DISPATCH_RUNS)

    def test_a_server_error_then_an_answer_recovers(self) -> None:
        gh = self.fake()
        gh.rest[DISPATCH_RUNS] = Answers([502, {"workflow_runs": [green_run()]}])
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(self.listings(gh), 2, "one retry after the 502")

    def test_two_timeouts_hold_and_warn(self) -> None:
        gh = self.fake()
        gh.rest[DISPATCH_RUNS] = Answers([TIMEOUT, TIMEOUT])
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))
        self.assertEqual(self.listings(gh), 2, "one retry after the timeout")
        self.assertIn(
            f"::warning::demotion #9: recovery read failed: {DISPATCH_RUNS}: None\n",
            err.getvalue(),
        )

    def test_a_403_is_not_retried_and_holds(self) -> None:
        gh = self.fake()
        gh.rest[DISPATCH_RUNS] = Answers([403, {"workflow_runs": [green_run()]}])
        with contextlib.redirect_stderr(io.StringIO()):
            result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))
        self.assertEqual(self.listings(gh), 1, "the rate guard owns 403")

    def test_other_records_never_clear_on_green_and_read_no_runs(self) -> None:
        for name, body in (
            ("canary", DEMOTION_BODY.replace("dispatch", "canary")),
            ("read-back", DEMOTION_BODY.replace("dispatch", "read-back")),
            ("revert", REVERT_BODY),
            ("marker not first", "note\n" + DEMOTION_BODY),
            ("short sha", DEMOTION_BODY.replace("b" * 40, "b" * 12)),
        ):
            with self.subTest(name):
                gh = self.fake(body=body)
                self.assertTrue(read_demotion().active)
                self.assertFalse([c for c in gh.calls if c[:2] != ["api", "graphql"]])

    def test_a_record_a_non_human_edited_stays(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T10:30:00Z",
                    "deletedAt": None,
                    "editor": bot("renovate"),
                    "diff": DEMOTION_BODY,
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": DEMOTION_BODY.replace("b" * 40, "e" * 40),
                },
            ],
        }
        self.fake(lastEditedAt="2026-10-12T10:30:00Z", userContentEdits=edits)
        result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def test_a_bot_closed_record_clears_on_the_same_evidence(self) -> None:
        self.fake(
            state="CLOSED",
            timelineItems={
                "nodes": [
                    {
                        "createdAt": "2026-10-12T10:30:00Z",
                        "actor": bot("github-actions"),
                        "closer": None,
                    }
                ]
            },
        )
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-12T11:00:00Z")
        )

    def test_close_cleared_closing_a_recovered_record_leaves_the_floor(self) -> None:
        green = policy.datetime.fromisoformat("2026-10-12T11:00:00Z")
        closed_at = "2026-10-12T13:00:00Z"
        for name, actor, floor in (
            ("open, recovered by the 11:00 green", None, green),
            (
                "close-cleared's github-actions[bot] close keeps the recovery",
                bot("github-actions"),
                green,
            ),
            (
                "a User login github-actions with write is still not human",
                user("github-actions"),
                green,
            ),
            (
                "a person's close moves the floor to the close",
                user(OPERATOR),
                policy.datetime.fromisoformat(closed_at),
            ),
        ):
            with self.subTest(name):
                issue = (
                    {}
                    if actor is None
                    else {
                        "state": "CLOSED",
                        "timelineItems": {
                            "nodes": [
                                {"createdAt": closed_at, "actor": actor, "closer": None}
                            ]
                        },
                    }
                )
                self.fake(**issue)
                result = policy.read_demotion(
                    REPO,
                    agent_identity=IDENTITY,
                    permission=permissions(
                        {OPERATOR: "admin", "github-actions": "write"}
                    ),
                    now=NOW,
                )
                self.assertFalse(result.active, result.reason)
                self.assertEqual(result.cleared_at, floor)

    def test_a_record_cleared_early_reads_no_later_span(self) -> None:
        gh = self.fake()
        for listing in later_spans():
            gh.rest[listing] = 502
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-12T11:00:00Z")
        )

    def test_a_green_in_a_later_span_clears(self) -> None:
        later = green_run(created_at="2026-10-20T11:00:00Z")
        gh = self.fake(runs={"workflow_runs": []})
        gh.rest[later_spans()[1]] = {"workflow_runs": [later]}
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-20T11:00:00Z")
        )

    def closed(self, at: str = "2026-10-12T10:30:00Z") -> dict[str, Any]:
        return {
            "state": "CLOSED",
            "timelineItems": {
                "nodes": [
                    {"createdAt": at, "actor": bot("github-actions"), "closer": None}
                ]
            },
        }

    def recoveries(self, write: bool = True) -> tuple[pathlib.Path, Any]:
        path = pathlib.Path(tempfile.mkdtemp()) / "recoveries.json"
        self.addCleanup(shutil.rmtree, path.parent)
        env = {policy.RECOVERIES_ENV: str(path)}
        if write:
            env[policy.RECOVERIES_WRITE_ENV] = "true"
        return path, mock.patch.dict(os.environ, env)

    @staticmethod
    def run_listings(gh: GhFake) -> list[Any]:
        return [c for c in gh.calls if any("/runs?" in str(a) for a in c)]

    def proving(self, *statuses: str) -> GhFake:
        """A closed record's first read, the runs created up to its recovery
        listed with `statuses`."""
        gh = self.fake(**self.closed())
        runs = [
            {"id": n, "status": s, "updated_at": "2026-10-12T11:30:00Z"}
            for n, s in enumerate(statuses or ("completed",))
        ]
        gh.rest[SETTLED_RUNS] = {"total_count": len(runs), "workflow_runs": runs}
        return gh

    def test_a_carried_recovery_answers_with_no_run_listing(self) -> None:
        path, env = self.recoveries()
        with env:
            first = self.proving()
            proven = read_demotion()
            self.assertTrue(self.run_listings(first))
            second = self.fake(runs=502, **self.closed())
            carried = read_demotion()
        self.assertEqual(self.run_listings(second), [])
        self.assertEqual(
            (carried.active, carried.cleared_at), (proven.active, proven.cleared_at)
        )
        self.assertEqual(
            list(json.loads(path.read_text())["recoveries"].values()),
            ["2026-10-12T11:00:00Z"],
        )

    def test_a_reopened_or_reclosed_record_walks_the_green_runs(self) -> None:
        for name, issue in (
            ("reopened", {"state": "OPEN", "timelineItems": {"nodes": []}}),
            ("re-closed", self.closed("2026-10-13T08:00:00Z")),
        ):
            with self.subTest(name):
                _, env = self.recoveries()
                with env:
                    self.proving()
                    read_demotion()
                    gh = self.fake(runs={"workflow_runs": []}, **issue)
                    result = read_demotion()
                self.assertTrue(self.run_listings(gh))
                self.assertTrue(result.active, result.reason)

    def test_a_recovery_with_an_earlier_run_still_going_is_not_kept(self) -> None:
        path, env = self.recoveries()
        with env:
            self.proving("completed", "in_progress")
            self.assertFalse(read_demotion().active)
        self.assertEqual(json.loads(path.read_text())["recoveries"], {})

    def test_a_run_finished_after_the_green_listing_keeps_nothing(self) -> None:
        path, env = self.recoveries()
        with env:
            gh = self.proving()
            gh.rest[SETTLED_RUNS]["workflow_runs"][0]["updated_at"] = (
                "2099-01-01T00:00:00Z"
            )
            self.assertFalse(read_demotion().active)
        self.assertEqual(json.loads(path.read_text())["recoveries"], {})

    def test_an_unfinished_read_keeps_the_recoveries_it_never_reached(self) -> None:
        path, env = self.recoveries()
        with env:
            self.proving()
            read_demotion()
            kept = json.loads(path.read_text())["recoveries"]
            gh = self.fake(**self.closed())
            gh.graphql["PolicyIssuesByAuthor"] = 502
            self.assertTrue(read_demotion().active)
        self.assertTrue(kept)
        self.assertEqual(json.loads(path.read_text())["recoveries"], kept)

    def test_the_write_switch_reads_true_without_case(self) -> None:
        path, _ = self.recoveries()
        with mock.patch.dict(
            os.environ,
            {policy.RECOVERIES_ENV: str(path), policy.RECOVERIES_WRITE_ENV: " TRUE "},
        ):
            self.proving()
            read_demotion()
        self.assertTrue(json.loads(path.read_text())["recoveries"])

    def test_only_a_writer_keeps_recoveries_and_a_bad_file_is_none(self) -> None:
        path, env = self.recoveries(write=False)
        with env:
            self.fake(**self.closed())
            read_demotion()
        self.assertFalse(path.exists())
        for text in (
            "not json",
            json.dumps({"version": 1, "repo": "other/repo", "recoveries": {}}),
        ):
            with self.subTest(text):
                path.write_text(text)
                with env:
                    gh = self.fake(**self.closed())
                    self.assertFalse(read_demotion().active)
                self.assertTrue(self.run_listings(gh))

    def test_a_lane_closed_record_holds_while_main_is_still_red(self) -> None:
        self.fake(
            runs={"workflow_runs": []},
            state="CLOSED",
            timelineItems={
                "nodes": [
                    {
                        "createdAt": "2026-10-12T10:30:00Z",
                        "actor": bot("agent-lanes"),
                        "closer": None,
                    }
                ]
            },
        )
        result = read_demotion()
        self.assertEqual(
            (result.active, result.reason), (True, "#9 closed-by-non-human")
        )

    def test_a_clear_costs_two_listings_one_tip_read_and_two_compares(self) -> None:
        gh = self.fake()
        read_demotion()
        rest = [c[1] for c in gh.calls if c[:2] != ["api", "graphql"]]
        self.assertEqual(
            rest,
            [
                SCHEDULE_RUNS,
                DISPATCH_RUNS,
                f"repos/{REPO}/compare/{FAILED_HEAD}...{GREEN_HEAD}",
                f"repos/{REPO}/git/ref/heads/main",
                f"repos/{REPO}/compare/{GREEN_HEAD}...{MAIN_TIP}",
            ],
        )

    def test_newer_runs_do_not_move_the_clear(self) -> None:
        gh = self.fake()
        first = read_demotion().cleared_at
        newer = [
            green_run(
                id=600 + i, created_at=f"2026-10-13T{i // 60:02d}:{i % 60:02d}:00Z"
            )
            for i in range(100)
        ]
        gh.rest[DISPATCH_RUNS] = {"workflow_runs": newer}
        gh.rest[green_runs("workflow_dispatch", 2)] = {"workflow_runs": [green_run()]}
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.cleared_at, first)
        self.assertEqual(first, policy.datetime.fromisoformat("2026-10-12T11:00:00Z"))

    def test_the_earliest_run_outside_the_newest_ten_is_the_floor(self) -> None:
        newer = [
            green_run(id=700 + i, created_at=f"2026-10-12T{12 + i:02d}:00:00Z")
            for i in range(10)
        ]
        self.fake(runs={"workflow_runs": [*newer, green_run()]})
        self.assertEqual(
            read_demotion().cleared_at,
            policy.datetime.fromisoformat("2026-10-12T11:00:00Z"),
        )

    def test_other_events_never_take_the_listing(self) -> None:
        gh = self.fake()
        self.assertFalse(read_demotion().active)
        listings = [c[1] for c in gh.calls if c[1].startswith(GREEN_RUNS_PATH)]
        self.assertEqual(listings, [SCHEDULE_RUNS, DISPATCH_RUNS])

    def test_more_than_the_page_bound_stays(self) -> None:
        gh = self.fake()
        full = {"workflow_runs": [green_run()] * 100}
        for page in range(1, policy.GREEN_PAGES + 1):
            gh.rest[green_runs("schedule", page)] = full
        gh.rest[green_runs("schedule", policy.GREEN_PAGES + 1)] = {"workflow_runs": []}
        result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))


class RevertRecord(unittest.TestCase):
    """A `revert` record, which post-merge-file-demotion-issues.yml files when a
    push to main reverts a pull request the lanes App enqueued, holds the
    rung off until a person closes it directly or it lifts (`RecordLift`)."""

    def test_open_holds_the_rung_off(self) -> None:
        demotion_fake(self, body=REVERT_BODY, state="OPEN", timelineItems={"nodes": []})
        result = read_demotion()
        self.assertEqual((result.active, result.reason), (True, "#9 open"))

    def test_a_person_closing_it_re_enables_the_lane(self) -> None:
        demotion_fake(self, body=REVERT_BODY)
        result = read_demotion()
        self.assertFalse(result.active, result.reason)
        self.assertEqual(
            result.cleared_at, policy.datetime.fromisoformat("2026-10-12T12:00:00Z")
        )

    def test_a_close_by_no_person_keeps_it_holding(self) -> None:
        for name, close in (
            ("the identity", {"actor": bot("agent-lanes"), "closer": None}),
            (
                "a pull request's closing keyword",
                {"actor": user(OPERATOR), "closer": {"__typename": "PullRequest"}},
            ),
        ):
            with self.subTest(name):
                demotion_fake(
                    self,
                    body=REVERT_BODY,
                    timelineItems={"nodes": [close | {"createdAt": PR_CREATED}]},
                )
                self.assertTrue(read_demotion().active)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
