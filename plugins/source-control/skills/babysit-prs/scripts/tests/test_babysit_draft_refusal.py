from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import test_babysit_delta as delta_fixtures
import test_babysit_merge_base_freshness as merge_fixtures

setUpModule = merge_fixtures.setUpModule
tearDownModule = merge_fixtures.tearDownModule

BLOCKER = "1 failing check(s)"


def _check(name: str, conclusion: str, **over: str) -> dict[str, str]:
    return {
        "__typename": "CheckRun",
        "name": name,
        "workflowName": "PR Require Checks",
        "status": "COMPLETED" if conclusion else "IN_PROGRESS",
        "conclusion": conclusion,
        **over,
    }


REFUSAL = _check("CI Status", "FAILURE")
SETTLED = [
    _check("Select Tests", "SUCCESS"),
    _check("Lint Repo", "SKIPPED"),
    _check("GitGuardian Security Checks", "NEUTRAL", workflowName=""),
]


def _classify(
    rollup: list[dict[str, str]], *, draft: bool = True, prev: Any = None
) -> dict[str, Any]:
    pr = delta_fixtures.make_pr(
        isDraft=draft, mergeStateStatus="BLOCKED", statusCheckRollup=rollup
    )
    return delta_fixtures.classify(pr, prev)


class DraftRefusalTests(unittest.TestCase):
    def test_a_draft_refused_only_by_ci_status_has_no_blocker(self) -> None:
        result = _classify([*SETTLED, REFUSAL])
        self.assertEqual(result["blockers"], [])
        self.assertIs(result["checks"]["draft_refusal"], True)
        self.assertEqual(result["checks"]["failing"], ["CI Status"])
        [finding] = [f for f in result["material_findings"] if "CI Status" in f]
        self.assertIn("marking the finished draft ready", finding)
        self.assertFalse(result["pr_clean_ready_for_direct_gate"])

    def test_the_settled_refusal_dispatches_a_worker(self) -> None:
        pending = {"type": "CheckRun", "name": "CI Status", "workflow_name": "w"}
        prev = delta_fixtures.make_prev(
            is_draft=True, checks_pending_identities=[pending]
        )
        result = _classify([*SETTLED, REFUSAL], prev=prev)
        self.assertTrue(result["needs_worker"])
        self.assertIn("checks_changed", result["needs_worker_reasons"])

    def test_a_ready_pull_request_never_gets_the_exception(self) -> None:
        result = _classify([*SETTLED, REFUSAL], draft=False)
        self.assertEqual(result["blockers"], [BLOCKER])
        self.assertIs(result["checks"]["draft_refusal"], False)

    def test_any_other_failure_on_a_draft_keeps_its_blocker(self) -> None:
        cases = {
            "a failing lane beside it": ([REFUSAL, _check("Lint", "FAILURE")], 2),
            "a cancelled lane beside it": ([REFUSAL, _check("Lint", "CANCELLED")], 2),
            "a held check beside it": ([REFUSAL, _check("Lint", "ACTION_REQUIRED")], 1),
            "a running lane beside it": ([REFUSAL, _check("Lint", "")], 1),
            "a second CI Status": ([REFUSAL, {**REFUSAL, "workflowName": "Other"}], 2),
            "another check alone": ([_check("Lint", "FAILURE")], 1),
            "CI Status timed out": ([_check("CI Status", "TIMED_OUT")], 1),
            "CI Status cancelled": ([_check("CI Status", "CANCELLED")], 1),
            "a commit status of that name": (
                [
                    {
                        "__typename": "StatusContext",
                        "context": "CI Status",
                        "state": "FAILURE",
                    }
                ],
                1,
            ),
        }
        for label, (rollup, count) in cases.items():
            with self.subTest(label):
                result = _classify([*SETTLED, *rollup])
                self.assertIn(f"{count} failing check(s)", result["blockers"])
                self.assertIs(result["checks"]["draft_refusal"], False)


class MergeGateStaysStrictTests(merge_fixtures.BaseFreshnessHarness):
    def test_a_red_ci_status_is_never_ready_to_merge(self) -> None:
        rules = [
            merge_fixtures._status_checks(
                strict=False, checks=[{"context": "CI Status"}]
            )
        ]
        draft_blocker = "PR is a draft -- mark ready first"
        for draft in (True, False):
            for merge_state in ("CLEAN", "HAS_HOOKS", "UNSTABLE", "BLOCKED"):
                with self.subTest(draft=draft, merge_state=merge_state):
                    result = self._evaluate(
                        rules,
                        isDraft=draft,
                        mergeStateStatus=merge_state,
                        statusCheckRollup=[*SETTLED, REFUSAL],
                    )
                    self.assertFalse(result["ready"])
                    self.assertIn("failing checks: CI Status", result["blockers"])
                    self.assertIs(draft_blocker in result["blockers"], draft)

    def test_a_draft_with_a_green_ci_status_is_not_ready_either(self) -> None:
        result = self._evaluate(
            merge_fixtures.LOOSE,
            isDraft=True,
            statusCheckRollup=[_check("ci-status", "SUCCESS")],
        )
        self.assertEqual(result["blockers"], ["PR is a draft -- mark ready first"])


if __name__ == "__main__":
    unittest.main()
