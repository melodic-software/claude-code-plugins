# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/fixtures/postmerge/*.json
"""The settled marker of the post-merge check (`babysit_postmerge`).

Expected values come from the marker contract the module documents: a merge
of the agent identity's whose pull request carries the identity's unedited
`<!-- babysit-merge-settled sha=<merge commit> -->` comment is verified with
none of its runs or records read; a marker anyone else wrote, an edited one,
or one naming another commit is no marker, and the merge is judged on its
runs as before. A merge is listed for a marker (`settle`) only when a
readable check judged it verified with no red run or running canary in its
window and no empty record listing behind it, and a failed post is a
warning. Each fixture states its marker by construction.
"""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import sys
import tempfile
import unittest
from datetime import UTC, datetime
from types import SimpleNamespace
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import babysit_postmerge as pm  # noqa: E402
from test_babysit_postmerge import (  # noqa: E402
    APP_ACTOR,
    HEAD_SHA,
    HUMAN,
    IDENTITY,
    LATER_SHA,
    MERGE_SHA,
    OTHER_SHA,
    REPO,
    SINCE,
    TIP_SHA,
    CheckCase,
    by,
    canary_run,
    dispatch_run,
    failed_job,
    human,
    identity_merge,
    merged_pr,
    schedule_run,
    setUpModule,  # noqa: F401  (run by unittest)
    tearDownModule,  # noqa: F401  (run by unittest)
)
from test_babysit_postmerge import pin as pin_comment  # noqa: E402

LATE = datetime(2026, 11, 21, 10, 0, tzinfo=UTC)
SOON = datetime(2026, 10, 12, 11, 0, tzinfo=UTC)
NUMBER = 7001
BOT = by("github-actions[bot]")


def marker(
    sha: str = MERGE_SHA, *, author: Any = APP_ACTOR, edited: str | None = None
) -> dict[str, Any]:
    return {
        "author": author,
        "body": pm.settled_comment(sha),
        "createdAt": "2026-10-12T11:00:00Z",
        "lastEditedAt": edited,
    }


class SettledCase(CheckCase):
    """One lane merge (the identity enqueued it), pinned at its head."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.merged = [identity_merge()]
        self.gh.pin_comments = [pin_comment(HEAD_SHA)]

    def identity_dispatch(self, *, with_dispatch: bool = True) -> None:
        """A green full run dispatched by the agent identity and a green canary."""
        if with_dispatch:
            self.gh.add_runs(
                "pr-require-checks.yml",
                "workflow_dispatch",
                dispatch_run(11),
            )
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def settled_check(self, now: datetime = LATE) -> pm.PostMergeVerdict:
        reader = pm.pin_reader(REPO, IDENTITY)
        return pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=now,
            pinned_sha=reader,
            lane_merges_only=True,
            settled=reader.settled,
        )

    def joined(self) -> list[str]:
        return [" ".join(c) for c in self.gh.calls]

    def window_reads(self) -> int:
        """Reads that judge a merge's window: its canary listing, a read by
        head SHA, a run or its artifacts."""
        return sum(
            pm.CANARY_WORKFLOW in c
            or "head_sha=" in c
            or "actions/artifacts" in c
            or "/actions/runs/" in c
            for c in self.joined()
        )


class AMarkerSettlesTheMerge(SettledCase):
    def test_a_marker_keeps_the_merge_verified_without_a_dispatch_run(
        self,
    ) -> None:
        self.identity_dispatch(with_dispatch=False)
        unsettled = self.settled_check()
        self.assertTrue(unsettled.readable)
        self.assertFalse(unsettled.ok)

        self.gh.calls.clear()
        self.gh.pin_comments = [pin_comment(HEAD_SHA), marker()]
        verdict = self.settled_check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertIsNone(verdict.hold)
        self.assertEqual(verdict.failures, ())
        self.assertTrue(verdict.is_verified(verdict.merges[0].merge))
        self.assertTrue(verdict.merges[0].settled)
        self.assertFalse(verdict.needs_dispatch)
        self.assertEqual(self.window_reads(), 0)
        self.assertEqual(verdict.report()["settle"], [])
        self.assertEqual(self.gh.writes(), [])

    def test_a_marker_with_no_dispatch_run_does_not_fail_as_dispatch(self) -> None:
        self.gh.pin_comments = [marker()]
        verdict = self.settled_check()
        self.assertTrue(verdict.ok, verdict.reason)
        self.assertTrue(verdict.merges[0].verified)

    def test_the_marker_is_read_with_the_pins_in_one_batch(self) -> None:
        self.gh.pin_comments = [pin_comment(HEAD_SHA), marker()]
        self.settled_check()
        reads = [
            c for c in self.joined() if "PostMergeHeadPins" in c or "PostMergePin(" in c
        ]
        self.assertEqual(len(reads), 1)

    def test_only_the_settled_merge_skips_its_runs(self) -> None:
        later = identity_merge(
            number=7002,
            url=f"https://github.com/{REPO}/pull/7002",
            mergeCommit={"oid": LATER_SHA},
            mergedAt="2026-10-12T10:04:00Z",
            updatedAt="2026-10-12T10:04:05Z",
        )
        self.gh.merged = [identity_merge(), later]
        self.gh.pin_comments = [pin_comment(HEAD_SHA), marker()]
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(21, head_sha=LATER_SHA, created_at="2026-10-12T10:04:30Z"),
        )
        verdict = self.settled_check(now=SOON)
        states = {s.merge.number: s for s in verdict.merges}
        self.assertTrue(states[NUMBER].settled)
        self.assertFalse(states[7002].settled)
        self.assertTrue(states[7002].verified, states[7002].pending)
        self.assertEqual(
            verdict.report()["settle"], [{"number": 7002, "mergeCommit": LATER_SHA}]
        )


class NoMarkerStands(SettledCase):
    """A marker that does not stand leaves the merge judged on its runs."""

    def test_a_marker_by_anyone_else_is_judged_by_its_runs(self) -> None:
        for author in (HUMAN, {"__typename": "User", "login": "agent-lanes"}, BOT):
            with self.subTest(author=author):
                self.gh.calls.clear()
                self.gh.runs.clear()
                self.identity_dispatch()
                self.gh.pin_comments = [pin_comment(HEAD_SHA), marker(author=author)]
                verdict = self.settled_check(now=SOON)
                self.assertTrue(verdict.merges[0].verified, verdict.reason)
                self.assertFalse(verdict.merges[0].settled)
                self.assertGreaterEqual(self.window_reads(), 1)

    def test_an_unsettled_merge_with_no_dispatch_run_is_not_verified(self) -> None:
        for comments in (
            [pin_comment(HEAD_SHA)],
            [pin_comment(HEAD_SHA), marker(edited="2026-10-13T09:00:00Z")],
            [pin_comment(HEAD_SHA), marker(OTHER_SHA)],
            [pin_comment(HEAD_SHA), marker(author=HUMAN)],
        ):
            with self.subTest(comments=comments):
                self.gh.runs.clear()
                self.identity_dispatch(with_dispatch=False)
                self.gh.pin_comments = comments
                verdict = self.settled_check()
                self.assertFalse(verdict.ok)
                self.assertFalse(verdict.is_verified(SimpleNamespace(number=NUMBER)))
                self.assertEqual(verdict.report()["settle"], [])

    def test_no_settled_callable_reads_no_marker(self) -> None:
        self.gh.pin_comments = [pin_comment(HEAD_SHA), marker()]
        self.identity_dispatch(with_dispatch=False)
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=LATE,
            pinned_sha=pm.pin_reader(REPO, IDENTITY),
            lane_merges_only=True,
        )
        self.assertFalse(verdict.ok)


class WhatGetsSettled(SettledCase):
    def test_a_merge_verified_from_a_complete_read_is_listed(self) -> None:
        self.identity_dispatch()
        verdict = self.settled_check(now=SOON)
        self.assertTrue(verdict.merges[0].verified)
        self.assertEqual(
            verdict.report()["settle"], [{"number": NUMBER, "mergeCommit": MERGE_SHA}]
        )
        self.assertEqual(self.gh.writes(), [])

    def test_a_merge_with_a_canary_still_running_is_not_listed(self) -> None:
        self.identity_dispatch()
        self.gh.add_runs(
            "post-merge-detect-silent-revert.yml",
            "push",
            canary_run(22, conclusion=None, status="in_progress"),
        )
        verdict = self.settled_check(now=SOON)
        self.assertTrue(verdict.merges[0].verified)
        self.assertFalse(verdict.merges[0].settleable)
        self.assertEqual(verdict.report()["settle"], [])

    def test_a_pending_merge_is_not_listed(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))
        verdict = self.settled_check(now=SOON)
        self.assertFalse(verdict.merges[0].verified)
        self.assertEqual(verdict.report()["settle"], [])

    def green_canary(self) -> None:
        self.gh.add_runs("post-merge-detect-silent-revert.yml", "push", canary_run(21))

    def test_a_pre_existing_red_run_in_the_window_is_not_listed(self) -> None:
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))
        self.green_canary()
        self.gh.add_runs(
            "pr-require-checks.yml",
            "schedule",
            schedule_run(30, head_sha=HEAD_SHA, created_at="2026-10-12T09:30:00Z"),
            schedule_run(
                31,
                run_attempt=2,
                triggering_actor=by(IDENTITY),
                created_at="2026-10-12T10:02:00Z",
            ),
        )
        self.gh.attempts[(31, 1)] = schedule_run(31, created_at="2026-10-12T10:02:00Z")
        self.gh.jobs[(30, 1)] = [failed_job(301, "Test Bash", "Run the bash tests")]
        self.gh.jobs[(31, 2)] = [failed_job(312, "Test Bash", "Run the bash tests")]
        verdict = self.settled_check(now=SOON)
        self.assertEqual(verdict.failures, ())
        self.assertTrue(verdict.unattributed)
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(verdict.report()["settle"], [])

    def test_a_superseded_red_run_in_the_window_is_not_listed(self) -> None:
        self.gh.descendants.add(TIP_SHA)
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, "failure"),
            dispatch_run(12, head_sha=TIP_SHA, created_at="2026-10-12T10:10:00Z"),
        )
        self.green_canary()
        verdict = self.settled_check(now=SOON)
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(verdict.reruns, ())
        self.assertEqual(verdict.report()["settle"], [])

    def test_a_flake_in_the_window_is_not_listed(self) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, run_attempt=2),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        self.green_canary()
        verdict = self.settled_check(now=SOON)
        self.assertEqual(
            verdict.flakes, (f"https://github.com/{REPO}/actions/runs/11",)
        )
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(verdict.report()["settle"], [])

    def flake_on_rerun(self) -> None:
        """Dispatch run 11 (created 2026-10-12T10:05Z): attempt 1 red, the
        identity's one re-run green."""
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, run_attempt=2),
        )
        self.gh.attempts[(11, 1)] = dispatch_run(11, "failure")
        self.green_canary()

    def test_a_flake_inside_its_quarantine_window_is_not_listed(self) -> None:
        self.flake_on_rerun()
        verdict = self.settled_check(now=datetime(2026, 10, 18, 11, 0, tzinfo=UTC))
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(verdict.report()["settle"], [])

    def test_a_flake_past_its_quarantine_window_with_no_demotion_is_listed(
        self,
    ) -> None:
        self.flake_on_rerun()
        verdict = self.settled_check(now=datetime(2026, 10, 20, 11, 0, tzinfo=UTC))
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(
            [e["number"] for e in verdict.report()["settle"]],
            [NUMBER],
            "a flake past its quarantine with no demotion record is final",
        )

    def test_a_demoted_flake_past_its_quarantine_window_is_not_listed(self) -> None:
        self.flake_on_rerun()
        self.gh.issues = [
            {
                "number": 8001,
                "state": "open",
                "user": {"login": "github-actions[bot]"},
                "title": "post-merge demotion",
                "created_at": "2026-10-12T10:40:00Z",
                "body": "\n".join(
                    [
                        pm.demotion_marker(LATER_SHA, "dispatch"),
                        "",
                        f"- Failing run: https://github.com/{REPO}/actions/runs/11/attempts/1",
                    ]
                ),
            }
        ]
        verdict = self.settled_check(now=datetime(2026, 10, 20, 11, 0, tzinfo=UTC))
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(
            verdict.report()["settle"], [], "an open demotion record keeps it unsettled"
        )

    def test_a_flake_whose_demotion_read_fails_is_not_listed_and_stays_readable(
        self,
    ) -> None:
        self.flake_on_rerun()
        self.gh.fail_reads.add("issues?state=open")
        verdict = self.settled_check(now=datetime(2026, 10, 20, 11, 0, tzinfo=UTC))
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertTrue(verdict.merges[0].verified, verdict.merges[0].pending)
        self.assertEqual(
            verdict.report()["settle"], [], "a failed demotion read is not final"
        )

    def test_a_superseded_flake_past_the_quarantine_window_is_not_listed(
        self,
    ) -> None:
        self.gh.add_runs(
            "pr-require-checks.yml",
            "workflow_dispatch",
            dispatch_run(11, "failure"),
            dispatch_run(12, created_at="2026-10-12T10:10:00Z"),
        )
        self.green_canary()
        verdict = self.settled_check(now=datetime(2026, 10, 20, 11, 0, tzinfo=UTC))
        self.assertTrue(verdict.flakes, "run 11 reads as a superseded flake")
        self.assertEqual(verdict.report()["settle"], [])

    def test_a_merge_another_app_enqueued_is_neither_listed_nor_settled(
        self,
    ) -> None:
        self.gh.merged = [merged_pr()]
        self.gh.pin_comments = [marker()]
        self.identity_dispatch()
        reader = pm.pin_reader(REPO, IDENTITY)
        verdict = pm.check(
            REPO,
            agent_identity=IDENTITY,
            is_human=human,
            merged_since=SINCE,
            now=SOON,
            pinned_sha=reader,
            settled=reader.settled,
        )
        self.assertTrue(verdict.merges[0].verified)
        self.assertFalse(verdict.merges[0].settled)
        self.assertEqual(verdict.report()["settle"], [])


class Settle(SettledCase):
    """`settle` and `--settle-from`: the only writes."""

    def comment_posts(self) -> list[list[str]]:
        return [
            c for c in self.gh.writes() if f"issues/{NUMBER}/comments" in " ".join(c)
        ]

    def test_settle_posts_the_marker_the_check_reads_back(self) -> None:
        posted, warnings = pm.settle(
            REPO, [{"number": NUMBER, "mergeCommit": MERGE_SHA}], IDENTITY
        )
        self.assertEqual((posted, warnings), ([NUMBER], []))
        body = next(a for a in self.comment_posts()[0] if a.startswith("body="))
        self.assertEqual(body, f"body={pm.settled_comment(MERGE_SHA)}")
        self.assertEqual(pm._settled_shas(IDENTITY, [marker()]), frozenset({MERGE_SHA}))

    def test_a_failed_post_is_a_warning(self) -> None:
        self.gh.fail_reads = {f"issues/{NUMBER}/comments"}
        posted, warnings = pm.settle(
            REPO, [{"number": NUMBER, "mergeCommit": MERGE_SHA}], IDENTITY
        )
        self.assertEqual(posted, [])
        self.assertEqual(len(warnings), 1)
        self.assertTrue(warnings[0].startswith("settle-unposted:"), warnings)

    def test_an_entry_of_another_shape_posts_nothing(self) -> None:
        posted, warnings = pm.settle(
            REPO,
            [{"number": "7001", "mergeCommit": MERGE_SHA}, {"number": 7001}],
            IDENTITY,
        )
        self.assertEqual((posted, len(warnings)), ([], 2))
        self.assertEqual(self.gh.writes(), [])

    def test_a_merge_already_marked_is_not_marked_again(self) -> None:
        for comments, expected in (
            ([marker()], []),
            ([marker(author=HUMAN)], [NUMBER]),
            ([marker(edited="2026-10-13T09:00:00Z")], [NUMBER]),
            ([marker(OTHER_SHA)], [NUMBER]),
        ):
            with self.subTest(comments=comments):
                self.gh.calls.clear()
                self.gh.pin_comments = comments
                posted, warnings = pm.settle(
                    REPO, [{"number": NUMBER, "mergeCommit": MERGE_SHA}], IDENTITY
                )
                self.assertEqual((posted, warnings), (expected, []))
                self.assertEqual(len(self.comment_posts()), len(expected))

    def test_an_unread_thread_posts_nothing(self) -> None:
        self.gh.fail_reads = {"PostMergeHeadPins"}
        posted, warnings = pm.settle(
            REPO, [{"number": NUMBER, "mergeCommit": MERGE_SHA}], IDENTITY
        )
        self.assertEqual((posted, len(warnings)), ([], 1))
        self.assertEqual(self.gh.writes(), [])

    def run_settle_from(self, report: Any) -> tuple[int, dict[str, Any]]:
        with tempfile.TemporaryDirectory(prefix="settle-") as tmp:
            path = pathlib.Path(tmp) / "post-merge.json"
            path.write_text(json.dumps(report), encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = pm.main(
                    [
                        "--repo",
                        REPO,
                        "--agent-identity",
                        IDENTITY,
                        "--since",
                        SINCE.isoformat(),
                        "--lane-merges-only",
                        "--settle-from",
                        str(path),
                    ]
                )
        return code, json.loads(out.getvalue())

    def test_settle_from_posts_each_listed_merge_and_exits_0(self) -> None:
        self.identity_dispatch()
        report = self.settled_check(now=SOON).report()
        code, out = self.run_settle_from(report)
        self.assertEqual((code, out["settled"], out["warnings"]), (0, [NUMBER], []))
        self.assertEqual(len(self.comment_posts()), 1)

    def test_settle_from_warns_and_exits_0_when_the_post_fails(self) -> None:
        self.identity_dispatch()
        self.gh.fail_reads = {f"issues/{NUMBER}/comments"}
        code, out = self.run_settle_from(
            {"readable": True, "settle": [{"number": NUMBER, "mergeCommit": MERGE_SHA}]}
        )
        self.assertEqual((code, out["settled"]), (0, []))
        self.assertTrue(out["warnings"][0].startswith("settle-unposted:"))

    def test_settle_from_refuses_unverified_or_mismatched_report_entries(self) -> None:
        code, out = self.run_settle_from(
            {"readable": True, "settle": [{"number": NUMBER, "mergeCommit": MERGE_SHA}]}
        )
        self.assertEqual((code, out["settled"]), (0, []))
        self.assertTrue(out["warnings"][0].startswith("settle-unverified:"))
        self.assertEqual(self.gh.writes(), [])

        self.identity_dispatch()
        code, out = self.run_settle_from(
            {"readable": True, "settle": [{"number": NUMBER, "mergeCommit": OTHER_SHA}]}
        )
        self.assertEqual((code, out["settled"]), (0, []))
        self.assertTrue(out["warnings"][0].startswith("settle-unverified:"))
        self.assertEqual(self.gh.writes(), [])

    def test_settle_from_an_unreadable_report_posts_nothing(self) -> None:
        code, out = self.run_settle_from(
            {
                "readable": False,
                "settle": [{"number": NUMBER, "mergeCommit": MERGE_SHA}],
            }
        )
        self.assertEqual((code, out["settled"], len(out["warnings"])), (0, [], 1))
        self.assertEqual(self.gh.writes(), [])

    def test_settle_from_under_another_login_is_refused(self) -> None:
        self.gh.viewer = "maintainer"
        code, out = self.run_settle_from(
            {"readable": True, "settle": [{"number": NUMBER, "mergeCommit": MERGE_SHA}]}
        )
        self.assertEqual((code, out["ok"]), (2, False))
        self.assertEqual(self.gh.writes(), [])


if __name__ == "__main__":
    unittest.main()
