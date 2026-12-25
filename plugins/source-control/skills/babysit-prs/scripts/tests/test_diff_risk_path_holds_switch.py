from __future__ import annotations

import dataclasses
import pathlib
import sys
import unittest
from typing import Any

if str(_SCRIPTS_DIR := pathlib.Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))
if str(_TESTS_DIR := pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

import diff_risk
from diff_risk import ChangedFile, LaneEvidence, RiskInput, RiskResult, holds, score
from test_diff_risk import ROWS


def _file(path: str, *, mode: str = "100644") -> ChangedFile:
    return ChangedFile(
        path=path,
        previous_path=None,
        status="modified",
        additions=10,
        deletions=5,
        has_patch=True,
        mode=mode,
        previous_mode="100644",
        patch="",
        contents=("", ""),
    )


def _lane(lane: str, *, bound: bool = True) -> LaneEvidence:
    return LaneEvidence(
        lane=lane,
        bound=bound,
        unbound_reason=None,
        open_findings=0,
    )


def _input(**changes: Any) -> RiskInput:
    base = RiskInput(
        files=(_file("plugins/foo/skills/bar/SKILL.md"),),
        files_complete=True,
        max_changed_lines=200,
        high_paths=(),
        lanes=(_lane("claude-review"), _lane("claude-security-review")),
        floor_rows=ROWS,
    )
    return dataclasses.replace(base, **changes)


def _codes(result: RiskResult) -> tuple[str, ...]:
    return tuple(reason.code for reason in result.reasons)


class PathHoldsSwitchTests(unittest.TestCase):
    GATE = ".github/scripts/pr-merge/carry-run-cache.mjs"
    WORKFLOW = ".github/workflows/on-pull-request-review.yml"
    UNREVIEWED: tuple[LaneEvidence, ...] = (
        _lane("claude-review"),
        _lane("claude-security-review", bound=False),
    )

    def _paths(self, result: RiskResult) -> list[str]:
        return [r.code for r in result.reasons if diff_risk.is_path_hold(r)]

    def test_off_a_gate_script_change_gets_no_path_hold(self) -> None:
        result = score(_input(files=(_file(self.GATE),), path_holds=False))
        self.assertEqual(self._paths(result), [])
        self.assertFalse(holds(result))
        self.assertEqual([r.code for r in result.skipped], [f"high-path:{self.GATE}"])

    def test_on_a_gate_script_change_holds_for_a_person(self) -> None:
        result = score(_input(files=(_file(self.GATE),), path_holds=True))
        self.assertEqual(self._paths(result), [f"high-path:{self.GATE}"])
        self.assertTrue(holds(result))
        self.assertEqual(result.skipped, ())

    def test_off_a_workflow_change_gets_no_path_hold(self) -> None:
        files: tuple[ChangedFile, ...] = (_file(self.WORKFLOW),)
        on = score(_input(files=files, lanes=self.UNREVIEWED))
        self.assertNotEqual(self._paths(on), [])
        off = score(_input(files=files, lanes=self.UNREVIEWED, path_holds=False))
        self.assertEqual(self._paths(off), [])
        self.assertEqual(sorted(r.code for r in off.skipped), sorted(self._paths(on)))

    def test_off_a_cost_path_still_holds(self) -> None:
        result = score(_input(files=(_file("infra/main.tf"),), path_holds=False))
        self.assertIn("cost-review-required", _codes(result))
        self.assertTrue(holds(result))

    def test_off_an_unsafe_path_still_holds(self) -> None:
        result = score(
            _input(files=(_file("docs/a", mode="120000"),), path_holds=False)
        )
        self.assertIn("high-path:**", _codes(result))
        self.assertTrue(holds(result))


if __name__ == "__main__":
    unittest.main()
