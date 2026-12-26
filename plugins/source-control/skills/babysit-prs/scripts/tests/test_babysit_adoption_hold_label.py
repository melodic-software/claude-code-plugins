from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any
from unittest import mock

if str(_SCRIPTS_DIR := pathlib.Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

import babysit_merge as merge
import babysit_merge_policy as policy
import babysit_postmerge as postmerge


def _passthrough_score(*args: Any) -> Any:
    return args[2]


class AdoptionHoldLabel(unittest.TestCase):
    def run_assess(self, authority: str, label: Any) -> mock.Mock:
        assess = mock.Mock(return_value="policy")
        with (
            mock.patch.object(merge.merge_policy, "assess", assess),
            mock.patch.object(merge, "human_gated_label", label),
            mock.patch.object(merge, "score_unattended", _passthrough_score),
        ):
            merge.assess_unattended(
                "o/r", 7, self_logins=frozenset(), authority=authority
            )
        return assess

    def test_the_lane_passes_the_resolved_label(self) -> None:
        assess = self.run_assess(policy.PR_MERGE, mock.Mock(return_value="awaiting"))
        self.assertEqual(assess.call_args.kwargs["human_gated"], "awaiting")

    def test_an_unreadable_label_adopts_nothing(self) -> None:
        unreadable = mock.Mock(side_effect=postmerge.PostMergeReadError("x"))
        assess = self.run_assess(policy.PR_MERGE, unreadable)
        self.assertIsNone(assess.call_args.kwargs["human_gated"])

    def test_the_local_lane_reads_no_label(self) -> None:
        label = mock.Mock(side_effect=AssertionError)
        assess = self.run_assess(policy.LOCAL_BABYSIT, label)
        self.assertIsNone(assess.call_args.kwargs["human_gated"])

    def test_the_policy_proves_unchanged_runs_with_the_post_merge_reader(
        self,
    ) -> None:
        assess = self.run_assess(policy.PR_MERGE, mock.Mock(return_value=None))
        runs_unchanged = assess.call_args.kwargs["runs_unchanged"]
        with mock.patch.object(
            postmerge, "pending_runs_unchanged", return_value=True
        ) as proof:
            self.assertTrue(runs_unchanged(mock.sentinel.answer, "main"))
        proof.assert_called_once_with("o/r", mock.sentinel.answer, "main")


if __name__ == "__main__":
    unittest.main()
