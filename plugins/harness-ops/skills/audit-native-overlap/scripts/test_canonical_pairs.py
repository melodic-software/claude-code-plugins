#!/usr/bin/env python3
"""Tests for the shipped reference/canonical-pairs.json."""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import overlap

SKILL_ROOT = Path(overlap.__file__).resolve().parent.parent
CHECKOUT = SKILL_ROOT.parents[3]


class ShippedCanonicalPairs(unittest.TestCase):
    def setUp(self):
        shipped = SKILL_ROOT / "reference" / "canonical-pairs.json"
        self.payload = json.loads(shipped.read_text(encoding="utf-8"))

    def test_validates(self):
        self.assertEqual(overlap.validate_pairs(self.payload), [])

    def test_names_components_that_exist(self):
        if not (CHECKOUT / ".claude-plugin" / "marketplace.json").is_file():
            self.skipTest("not run from a marketplace checkout")
        missing: list[str] = []
        for pair in self.payload["pairs"]:
            component = pair["component"]
            path = overlap.component_path(
                CHECKOUT,
                component["plugin"],
                component["skill"],
                component.get("kind", "skill"),
            )
            if not path.is_file():
                missing.append(str(path.relative_to(CHECKOUT)))
        self.assertEqual(missing, [])


if __name__ == "__main__":
    unittest.main()
