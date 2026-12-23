#!/usr/bin/env python3
"""Tests for the shipped reference/canonical-pairs.json."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import native_lanes
import overlap

SKILL_ROOT = Path(overlap.__file__).resolve().parent.parent
CHECKOUT = SKILL_ROOT.parents[3]


class ShippedCanonicalPairs(unittest.TestCase):
    def setUp(self):
        shipped = SKILL_ROOT / "reference" / "canonical-pairs.json"
        self.payload = json.loads(shipped.read_text(encoding="utf-8"))

    def test_validates(self):
        self.assertEqual(overlap.validate_pairs(self.payload), [])

    def test_a_builtin_mod_is_reported_as_unobservable_not_absent(self):
        lanes: dict[str, dict[str, str]] = {
            lane: {} for lane in native_lanes.LANE_ORDER
        }
        with tempfile.TemporaryDirectory() as tmp:
            inventory, out = Path(tmp) / "inventory.json", Path(tmp) / "out.json"
            inventory.write_text(
                json.dumps(
                    {
                        "schema": overlap.INVENTORY_SCHEMA,
                        "integrity": {"status": "ok"},
                        **lanes,
                    }
                ),
                encoding="utf-8",
            )
            args = ["detect", "--repo", tmp, "--inventory", str(inventory)]
            self.assertEqual(overlap.main([*args, "--out", str(out)]), 0)
            candidates = json.loads(out.read_text(encoding="utf-8"))["candidates"]
        seeds = [c for c in candidates if c["native"]["name"].startswith("cc-plugin-")]
        self.assertTrue(seeds)
        for seed in seeds:
            self.assertIsNone(seed["re_derivable"])
            self.assertIn("is a built-in mod", seed["evidence"][0])
        skills = [c for c in candidates if c["native"]["class"] == "bundled-skill"]
        self.assertTrue(skills)
        self.assertTrue(all(c["re_derivable"] is True for c in skills))

    def test_a_plugin_backed_command_is_looked_up_in_the_lanes_the_docs_use(self):
        self.assertEqual(
            native_lanes.lanes_of_surface("security-review", "plugin-backed-builtin"),
            {"builtin_commands", "bundled_skills"},
        )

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
