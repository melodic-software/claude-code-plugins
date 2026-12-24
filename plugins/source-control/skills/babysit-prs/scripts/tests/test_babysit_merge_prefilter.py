# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/repo_config_fake.py plugins/source-control/skills/babysit-prs/scripts/babysit_delta.py plugins/source-control/skills/babysit-prs/scripts/babysit_lease.py plugins/source-control/skills/babysit-prs/scripts/guarded_mutation.py plugins/source-control/skills/babysit-prs/scripts/refresh_pr_branch.py

from __future__ import annotations

import io
import json
import pathlib
import subprocess
import sys
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge as merge
import babysit_merge_prefilter as prefilter
import test_babysit_merge as fixtures


def _candidate(
    number: int, *, labels: list[str] | None = None, body: str = ""
) -> dict[str, Any]:
    return {
        "number": number,
        "head": f"{number:040x}",
        "updatedAt": "2026-10-18T00:00:00Z",
        "labels": labels or [],
        "body": body,
    }


def _numbers(kept: list[dict[str, Any]]) -> list[int]:
    return [c["number"] for c in kept]


def _reasons(held: list[dict[str, Any]]) -> list[tuple[int, str]]:
    return [(h["number"], h["reason"]) for h in held]


HOLD_TEXT_BODIES = (
    "Refs: #1\r\n\r\nHold: a human merges this\r\n",
    "Superseded. Do not merge this draft.",
    "Refs: #1\rHold: a bare CR line break",
)
FREE_BODIES = (
    "",
    "Adds the do-not-merge label check to the merge lane.",
    "Threshold: 3 retries",
)


class HeldCandidatesNeverReachTheGate(unittest.TestCase):
    def _run(
        self, candidates: list[dict[str, Any]], argv: list[str] | None = None
    ) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
        """Run the CLI as the workflow does, with every process and gh seam
        refusing, so any API call fails the test."""
        refuse = mock.Mock(side_effect=AssertionError("prefilter made a call"))
        out = io.StringIO()
        with (
            mock.patch.object(subprocess, "run", refuse),
            mock.patch.object(subprocess, "Popen", refuse),
            mock.patch.object(merge, "gh_json", refuse),
            mock.patch.object(merge, "gh_capture", refuse),
            mock.patch.object(sys, "stdin", io.StringIO(json.dumps(candidates))),
            mock.patch.object(sys, "stdout", out),
        ):
            self.assertEqual(prefilter.main(argv or []), 0)
        refuse.assert_not_called()
        result = json.loads(out.getvalue())
        return result["candidates"], result["held"]

    def test_held_candidates_are_dropped_with_no_call(self) -> None:
        candidates = [
            _candidate(1),
            _candidate(2, body=HOLD_TEXT_BODIES[0]),
            _candidate(3, labels=["Do-Not-Merge"], body=HOLD_TEXT_BODIES[0]),
            _candidate(4, labels=["needs-review"], body=FREE_BODIES[1]),
            _candidate(7, labels=["Needs-Human"]),
        ]
        kept, held = self._run(candidates)
        self.assertEqual(_numbers(kept), [1, 2, 4])
        self.assertEqual(
            _reasons(held),
            [(3, "do-not-merge"), (7, "needs-human")],
        )
        self.assertEqual(set(kept[0]), {"number", "head", "updatedAt"})
        self.assertEqual(held[0]["head"], candidates[2]["head"])

    def test_body_text_alone_holds_nothing(self) -> None:
        for body in HOLD_TEXT_BODIES:
            with self.subTest(body=body):
                self.assertIsNone(prefilter.hold(_candidate(1, body=body)))
                self.assertEqual(
                    prefilter.hold(_candidate(1, labels=["do-not-merge"], body=body)),
                    "do-not-merge",
                )

    def test_one_held_candidate_stays_when_every_candidate_is_held(self) -> None:
        kept, held = self._run(
            [
                _candidate(5, labels=["needs-human"]),
                _candidate(6, labels=["do-not-merge"]),
            ]
        )
        self.assertEqual(
            kept, [{k: _candidate(5)[k] for k in ("number", "head", "updatedAt")}]
        )
        self.assertEqual(_reasons(held), [(6, "do-not-merge")])

    def test_a_pr_verify_failed_candidate_is_dropped(self) -> None:
        kept, held = self._run(
            [_candidate(1), _candidate(8, labels=["pr-verify-failed"])]
        )
        self.assertEqual(_numbers(kept), [1])
        self.assertEqual(_reasons(held), [(8, "pr-verify-failed")])

    def test_a_binding_hold_label_drops_only_where_the_caller_passes_it(self) -> None:
        candidates = [_candidate(1), _candidate(2, labels=["On Hold"])]
        kept, held = self._run(candidates, ["--hold-label=on hold"])
        self.assertEqual(_numbers(kept), [1])
        self.assertEqual(_reasons(held), [(2, "on hold")])
        kept, held = self._run(candidates)
        self.assertEqual((_numbers(kept), held), ([1, 2], []))

    def test_no_candidates_stay_none(self) -> None:
        self.assertEqual(self._run([]), ([], []))


class PrefilterDropsOnlyWhatTheGateRefuses(fixtures.TierEvaluateHarness):
    """The gate refuses each dropped input on its own, and passes each kept
    one. The prefilter judges for pr-merge, an autonomous run, so it agrees
    with the autonomous gate (here the autopilot tier); `needs-human` alone
    is lifted for an attended gate (no tier, no unattended policy)."""

    def test_agrees_with_the_gate(self) -> None:
        cases = [
            *({"body": b} for b in HOLD_TEXT_BODIES + FREE_BODIES),
            {"labels": ["do-not-merge"]},
            {"labels": ["needs-review"]},
            {"labels": ["needs-human"]},
        ]
        for case in cases:
            labels = case.get("labels", [])
            body = case.get("body", "")
            dropped = prefilter.hold(_candidate(1, labels=labels, body=body))
            for tier in (fixtures.TIER, None):
                with self.subTest(case=case, tier=tier is not None):
                    gate = self._evaluate(
                        fixtures._pr(body=body, labels=[{"name": n} for n in labels]),
                        tier=tier,
                    )
                    expected = dropped is not None and (
                        tier is not None or labels != ["needs-human"]
                    )
                    self.assertEqual(expected, not gate["ready"], gate["blockers"])


_role_label = fixtures.role_label_stub()


def setUpModule() -> None:
    _role_label.start()


def tearDownModule() -> None:
    _role_label.stop()


if __name__ == "__main__":
    unittest.main()
