# test-scope: plugins/source-control/skills/babysit-prs/scripts/*.py plugins/source-control/skills/babysit-prs/scripts/tests/repo_config_fake.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge.py plugins/source-control/scripts/branch-update-method.sh plugins/source-control/scripts/branch-update-method.jq

from __future__ import annotations

import pathlib
import sys
import unittest
from unittest import mock

if str(_SCRIPTS_DIR := pathlib.Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))
if str(_TESTS_DIR := pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

from test_babysit_merge import (
    DEPENDABOT_COMMIT,
    EDITED_MERGE,
    FIX_COMMIT,
    PR_NUMBER,
    STRAY_MERGE,
    RefreshRunHarness,
    refresh,
    setUpModule,
    tearDownModule,
)

__all__ = ("RefreshAsksDependabotToRebase", "setUpModule", "tearDownModule")


class RefreshAsksDependabotToRebase(RefreshRunHarness):
    def test_a_dependabot_head_gets_a_rebase_comment_not_an_update(self) -> None:
        result = self._run()
        self.assertEqual(
            self.writes,
            [["api", "-X", "POST", self.COMMENTS, "-f", f"body={self.BODY}"]],
        )
        self.assertEqual(len(self.leases), 1)
        self.assertEqual(result["rebase"], "@dependabot rebase")
        self.assertEqual(result["held"], "dependabot-rebase-requested")
        self.assertIs(result["eligible"], False)

    def test_a_stray_base_merge_gets_a_recreate(self) -> None:
        result = self._run(commits=(DEPENDABOT_COMMIT, STRAY_MERGE))
        self.assertEqual(
            self.writes,
            [["api", "-X", "POST", self.COMMENTS, "-f", f"body={self.RECREATE}"]],
        )
        self.assertEqual(result["held"], "dependabot-rebase-requested")

    def test_a_real_edit_posts_nothing_and_holds_as_edited(self) -> None:
        for commit in (FIX_COMMIT, EDITED_MERGE):
            with self.subTest(commit=commit["sha"]):
                result = self._run(commits=(DEPENDABOT_COMMIT, commit))
                self.assertEqual(self.writes, [])
                self.assertEqual(self.leases, [])
                self.assertEqual(result["held"], "dependabot-branch-edited")

    def test_the_same_base_tip_is_not_asked_twice(self) -> None:
        for body in (self.BODY, self.RECREATE):
            with self.subTest(body=body):
                result = self._run(
                    comments=[{"id": 1, "body": body, "author_association": "MEMBER"}],
                    commits=(DEPENDABOT_COMMIT, STRAY_MERGE),
                )
                self.assertEqual(self.writes, [])
                self.assertEqual(result["rebase"], "none")

    def test_an_outsiders_marker_does_not_suppress_the_request(self) -> None:
        for comment in (
            {"id": 1, "body": self.BODY, "author_association": "NONE"},
            {
                "id": 2,
                "body": self.BODY,
                "author_association": "COLLABORATOR",
                "user": {"id": 999, "login": "outside-collab"},
            },
        ):
            with self.subTest(comment=comment):
                self.writes = []
                self._run(comments=[comment])
                self.assertEqual(
                    self.writes,
                    [["api", "-X", "POST", self.COMMENTS, "-f", f"body={self.BODY}"]],
                )

    def test_a_live_human_stop_posts_nothing(self) -> None:
        with (
            mock.patch.object(
                refresh, "human_stop_blocks_automation", side_effect=[False, True]
            ),
            self.assertRaisesRegex(
                RuntimeError, "human review stop is active; refusing branch refresh"
            ),
        ):
            self._run()
        self.assertEqual(self.writes, [])
        self.assertEqual(self.leases, [])

    def test_a_dry_run_posts_nothing(self) -> None:
        result = self._run(apply=False)
        self.assertEqual(self.writes, [])
        self.assertEqual(self.leases, [])
        self.assertEqual(result["rebase"], "would-request @dependabot rebase")

    def test_the_lane_apps_own_request_is_not_repeated(self) -> None:
        own = {
            "id": 1,
            "body": self.BODY,
            "author_association": "NONE",
            "user": {"login": "agent-lanes[bot]", "type": "Bot"},
        }
        result = self._run(comments=[own], acting="agent-lanes[bot]")
        self.assertEqual(self.writes, [])
        self.assertEqual(result["rebase"], "none")

    def test_a_conflicting_dependabot_head_is_refused_as_before(self) -> None:
        with self.assertRaisesRegex(
            RuntimeError, "merge conflict; refusing branch refresh"
        ):
            self._run(mergeable="CONFLICTING")
        self.assertEqual(self.writes, [])

    def test_a_dependabot_head_passes_the_refresh_gates_first(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "merge queue"):
            self._run(queue=True)
        self.assertEqual(self.writes, [])

    def test_a_non_dependabot_head_is_still_updated(self) -> None:
        self._run(head_ref="feature/x", author="octocat")
        [update] = self.writes
        self.assertIn(f"repos/{self.REPO}/pulls/{PR_NUMBER}/update-branch", update)


if __name__ == "__main__":
    unittest.main()
