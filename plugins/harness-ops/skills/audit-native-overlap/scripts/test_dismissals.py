#!/usr/bin/env python3
"""Tests for dismissals.py: fingerprints, drift and the resurfaced line.

Run: python3 test_dismissals.py
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))

import dismissals
import overlap


def dismissal(**extra: object) -> dict[str, Any]:
    return {
        "native": {"name": "commit", "class": "bundled-skill"},
        "component": {"plugin": "source-control", "skill": "commit", "kind": "skill"},
        "reason": "shared word only",
        "as_of": "2.1.284",
        "date": "2026-09-29",
        "fingerprint": {
            "native": dismissals.fingerprint("Create a commit"),
            "component": dismissals.fingerprint("Commit well"),
        },
        **extra,
    }


class DriftTest(unittest.TestCase):
    def test_only_a_changed_and_observed_side_drifts(self) -> None:
        for native, component, want in (
            ("Create  a\ncommit", "Commit well", []),
            ("Sign a commit", "Commit well", ["native"]),
            ("Create a commit", "Commit badly", ["component"]),
            (None, None, []),
        ):
            with self.subTest(native=native, component=component):
                current = {
                    "native": dismissals.fingerprint(native),
                    "component": dismissals.fingerprint(component),
                }
                self.assertEqual(dismissals.dismissal_drift(dismissal(), current), want)


class RebaselinedTest(unittest.TestCase):
    def line(self, **extra: object) -> str:
        [line] = dismissals.resurfaced_evidence(
            {"sides": ["native"], "dismissed": dismissal(**extra)}
        )
        return line

    def test_the_resurfaced_line_says_the_native_text_was_not_re_ruled(self) -> None:
        self.assertIn(
            "against 2.1.284 (native text recorded again from the docs on "
            "2026-12-22, not re-ruled): shared word only",
            self.line(native_rebaselined="2026-12-22"),
        )

    def test_a_ruling_never_rebaselined_says_nothing_of_it(self) -> None:
        self.assertIn("against 2.1.284: shared word only", self.line())

    def test_the_field_must_be_a_date(self) -> None:
        good = dismissal(native_rebaselined="2026-12-22")
        self.assertEqual(overlap.validate_dismissal(good, 0), [])
        [problem] = overlap.validate_dismissal(dismissal(native_rebaselined="docs"), 0)
        self.assertIn("`native_rebaselined`", problem)


if __name__ == "__main__":
    unittest.main()
