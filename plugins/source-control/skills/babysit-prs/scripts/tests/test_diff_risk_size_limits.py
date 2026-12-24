# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/test_diff_risk.py
from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import diff_risk
from babysit_merge_escalation_text import risk_comment_body

from tests import test_diff_risk

_base: Any = test_diff_risk


def _score(**changes: Any) -> diff_risk.RiskResult:
    return diff_risk.score(_base._input(**changes))


class SizeLimitTests(unittest.TestCase):
    def test_an_unreadable_limit_holds_and_names_the_setting_and_the_fix(self) -> None:
        for field, setting in (
            ("max_changed_lines", "merge.diff-check.max-changed-lines"),
            ("max_changed_files", "merge.diff-check.max-changed-files"),
        ):
            for value in ("lots", -5, True, 10**10):
                with self.subTest(field=field, value=value):
                    result = _score(**{field: value, "lines_optional": True})
                    self.assertTrue(diff_risk.holds(result), result.reasons)
                    (reason,) = result.reasons
                    self.assertEqual(reason.code, "limit-unreadable")
                    self.assertIn(setting, reason.detail)
                    self.assertIn("docs/conventions/pr-pipeline.yaml", reason.detail)
                    self.assertIn("on the default branch", reason.detail)

    def test_the_comment_says_that_no_lane_clears_an_unreadable_limit(self) -> None:
        result = _score(max_changed_lines=10**10)
        self.assertEqual(diff_risk.person_reasons(result.reasons), [])
        body = risk_comment_body(result, "abc")
        self.assertIn("No lane clears `limit-unreadable`", body)
        self.assertIn("in a separate pull request", body)
        self.assertNotIn("The lanes clear its holding reasons", body)

    def test_a_required_line_limit_that_is_not_set_holds(self) -> None:
        result = _score(max_changed_lines=None)
        self.assertTrue(diff_risk.holds(result), result.reasons)
        self.assertIn(
            "merge.diff-check.max-changed-lines is not set", result.reasons[0].detail
        )

    def test_two_unreadable_limits_share_one_reason(self) -> None:
        result = _score(max_changed_lines="lots", max_changed_files="few")
        self.assertEqual(_base._codes(result), ("limit-unreadable",))
        self.assertIn("max-changed-lines is 'lots'", result.reasons[0].detail)
        self.assertIn("max-changed-files is 'few'", result.reasons[0].detail)

    def test_an_optional_limit_that_is_not_set_is_no_limit(self) -> None:
        result = _score(
            max_changed_lines=None, max_changed_files=None, lines_optional=True
        )
        self.assertEqual(result.reasons, ())

    def test_the_highest_count_the_message_allows_does_not_hold(self) -> None:
        for limit in (1, diff_risk.MAX_COUNT):
            with self.subTest(limit=limit):
                result = _score(max_changed_lines=limit, max_changed_files=limit)
                self.assertFalse(diff_risk.holds(result), result.reasons)


if __name__ == "__main__":
    unittest.main()
