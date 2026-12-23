#!/usr/bin/env python3
from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))

import overlap


class MalformedStoreRowTests(unittest.TestCase):
    def test_a_malformed_row_is_skipped_beside_a_valid_one(self) -> None:
        native = {"name": "commit", "class": "bundled-skill"}
        component = {"plugin": "source-control", "skill": "commit"}
        store = {
            "schema": 1,
            "rows": [
                {"native": native, "component": component, "verdict": "complementary"},
                {
                    "native": native,
                    "component": {"skill": "commit"},
                    "verdict": "defer",
                },
                {"native": native, "component": "commit"},
                {"native": None},
                7,
            ],
        }
        inventory = {
            "schema": 1,
            "builtin_commands": {},
            "bundled_skills": {
                "commit": {"name": "commit", "description": "Create a git commit"}
            },
            "plugin_backed": {},
            "integrity": {"status": "ok"},
        }
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            skill = repo / "plugins/source-control/skills/commit/SKILL.md"
            skill.parent.mkdir(parents=True)
            skill.write_text(
                "---\ndescription: Create a git commit.\n---\n", encoding="utf-8"
            )
            args = ["detect", "--repo", tmp, "--out", str(repo / "out.json")]
            inputs: dict[str, Any] = {
                "store": store,
                "inventory": inventory,
                "pairs": {"schema": 1, "pairs": []},
            }
            for name, data in inputs.items():
                path = repo / f"{name}.json"
                path.write_text(json.dumps(data), encoding="utf-8")
                args += [f"--{name}", str(path)]
            self.assertEqual(overlap.main(args), 0)
            report = json.loads((repo / "out.json").read_text(encoding="utf-8"))
        self.assertEqual(report["target_scan"], {"skills": 1, "agents": 0})
        [existing] = report["discovery"]["existing"]
        self.assertEqual(existing["store_verdict"], "complementary")
        self.assertEqual(existing["component"], {**component, "kind": "skill"})


if __name__ == "__main__":
    unittest.main()
