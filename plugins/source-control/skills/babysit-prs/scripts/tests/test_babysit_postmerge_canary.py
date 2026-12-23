# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/fixtures/postmerge/*.json
"""The post-merge check in a repository without a silent-revert canary.

Expected values come from GitHub's Actions API: a workflow that never existed
answers 404, and a deleted one keeps its runs, answers 200 and has the state
`deleted`.
"""

from __future__ import annotations

import contextlib
import io
import pathlib
import sys
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import babysit_postmerge
import test_babysit_postmerge as postmerge
from babysit_postmerge_cli import main
from babysit_postmerge_constants import (
    CANARY_PATH,
    CANARY_WORKFLOW,
    FULL_RUN_WORKFLOW,
)
from test_babysit_postmerge import (
    IDENTITY,
    REPO,
    SINCE,
    CheckCase,
    canary_run,
    dispatch_run,
    human,
    merged_pr,
)

setUpModule = postmerge.setUpModule
tearDownModule = postmerge.tearDownModule


class NoCanaryWorkflow(CheckCase):
    """A repository without the canary workflow (#14059: the sandbox's canary
    listing answered `gh: Not Found (HTTP 404)` and every merge was refused as
    unreadable). A 404 with the file absent on the default branch is no
    canary signal; any other failed canary read stays unreadable, and the
    full-run reads are unchanged. The listing of a deleted workflow with old
    runs answers 200, so a merge with no canary run also asks whether the
    workflow is still there and active."""

    def setUp(self) -> None:
        super().setUp()
        self.gh.files.clear()
        self.gh.add_runs("pr-require-checks.yml", "workflow_dispatch", dispatch_run(11))

    def assert_unreadable(self, *reasons: str) -> None:
        verdict = self.check()
        self.assertFalse(verdict.readable)
        self.assertFalse(verdict.ok)
        for reason in reasons:
            self.assertIn(reason, verdict.reason or "")

    def test_a_canary_404_with_no_workflow_file_verifies_on_the_dispatch_run(
        self,
    ) -> None:
        self.gh.workflow_status[CANARY_WORKFLOW] = 404
        verdict = self.check()
        self.assertTrue(verdict.readable, verdict.reason)
        self.assertTrue(verdict.ok)
        self.assertTrue(verdict.merges[0].verified)
        self.assertNotIn("canary-run-pending", verdict.merges[0].pending)

    def test_an_active_canary_without_runs_still_holds_the_merge(self) -> None:
        self.gh.files[(CANARY_PATH, "")] = "on: push\n"
        verdict = self.check()
        self.assertTrue(verdict.readable)
        self.assertFalse(verdict.merges[0].verified)
        self.assertIn("canary-run-pending", verdict.merges[0].pending)

    def test_a_deleted_canary_with_old_runs_verifies_on_the_dispatch_run(self) -> None:
        self.gh.add_runs(
            CANARY_WORKFLOW, "push", canary_run(5, created_at="2026-10-01T10:00:00Z")
        )
        self.gh.workflow_states[CANARY_WORKFLOW] = "deleted"
        verdict = self.check()
        self.assertTrue(verdict.ok, verdict.reason)
        self.assertTrue(verdict.merges[0].verified)
        self.assertEqual(verdict.merges[0].pending, ())

    def test_a_disabled_canary_verifies_on_the_dispatch_run(self) -> None:
        self.gh.files[(CANARY_PATH, "")] = "on: push\n"
        self.gh.workflow_states[CANARY_WORKFLOW] = "disabled_manually"
        verdict = self.check()
        self.assertTrue(verdict.merges[0].verified)

    def test_a_removed_canary_still_fails_the_merge_its_run_was_red_on(self) -> None:
        self.gh.add_runs(CANARY_WORKFLOW, "push", canary_run(21, "failure"))
        verdict = self.check()
        self.assertEqual([f.signal for f in verdict.failures], ["canary"])
        self.assertFalse(verdict.merges[0].verified)

    def test_a_removed_canary_with_a_run_still_queued_holds_the_merge(self) -> None:
        self.gh.add_runs(CANARY_WORKFLOW, "push", canary_run(21, "", status="queued"))
        verdict = self.check()
        self.assertEqual(verdict.failures, ())
        self.assertEqual(verdict.merges[0].pending, ("canary-run-pending",))

    def test_a_canary_without_a_state_is_unreadable(self) -> None:
        self.gh.files[(CANARY_PATH, "")] = "on: push\n"
        self.gh.workflow_states[CANARY_WORKFLOW] = ""
        self.assert_unreadable("no state")

    def test_a_failed_workflow_file_read_is_unreadable(self) -> None:
        self.gh.fail_reads.add(f"contents/{CANARY_PATH}")
        self.assert_unreadable("HTTP 502")

    def test_the_canary_is_looked_up_once_per_check(self) -> None:
        self.gh.merged = [merged_pr(), merged_pr(number=102)]
        self.check()
        lookups = [c for c in self.gh.calls if CANARY_PATH in " ".join(c)]
        self.assertEqual(len(lookups), 1)

    def test_a_canary_404_with_the_workflow_file_present_is_unreadable(
        self,
    ) -> None:
        self.gh.workflow_status[CANARY_WORKFLOW] = 404
        self.gh.files[(CANARY_PATH, "")] = "on: push\n"
        self.assert_unreadable("HTTP 404")

    def test_other_canary_read_failures_are_unreadable(self) -> None:
        for status in (403, 502):
            with self.subTest(status=status):
                self.gh.workflow_status[CANARY_WORKFLOW] = status
                self.assert_unreadable(f"HTTP {status}")

    def test_a_failed_workflow_file_read_after_a_canary_404_is_unreadable(
        self,
    ) -> None:
        self.gh.workflow_status[CANARY_WORKFLOW] = 404
        self.gh.fail_reads.add(f"contents/{CANARY_PATH}")
        self.assert_unreadable("HTTP 502")

    def test_a_full_run_404_is_still_unreadable(self) -> None:
        self.gh.workflow_status[FULL_RUN_WORKFLOW] = 404
        self.assert_unreadable(f"{FULL_RUN_WORKFLOW}", "HTTP 404")

    def test_a_canary_404_under_remediate_files_nothing(self) -> None:
        self.gh.workflow_status[CANARY_WORKFLOW] = 404
        out = io.StringIO()
        with (
            contextlib.redirect_stdout(out),
            mock.patch.object(
                babysit_postmerge, "_default_is_human", return_value=human
            ),
        ):
            code = main(
                [
                    "--repo",
                    REPO,
                    "--agent-identity",
                    IDENTITY,
                    "--since",
                    SINCE.isoformat(),
                    "--remediate",
                ]
            )
        self.assertEqual(code, 0, out.getvalue())
        self.assertEqual(self.gh.writes(), [])


if __name__ == "__main__":
    unittest.main()
