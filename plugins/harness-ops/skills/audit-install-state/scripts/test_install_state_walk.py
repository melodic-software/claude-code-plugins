#!/usr/bin/env python3
from __future__ import annotations

import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import install_state as engine


class TestScanSet(unittest.TestCase):
    def test_a_resample_counts_the_files_the_first_walk_listed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for rel in ("settings.json", "history.jsonl", "a/b/1.json", "a/2.json"):
                (root / rel).parent.mkdir(parents=True, exist_ok=True)
                (root / rel).write_text("{}", encoding="utf-8")
            exclude = {"a/2.json", "history.jsonl"}
            rows, errors = engine.walk_tree(root, [], exclude=exclude)
            self.assertEqual(errors, [])
            self.assertEqual({r.relpath for r in rows}, {"settings.json", "a/b/1.json"})
            self.assertEqual(
                engine.count_files(root, exclude=exclude), engine.count_by_entry(rows)
            )


class TestRetentionFindingOrder(unittest.TestCase):
    def test_the_sweep_paused_finding_precedes_the_managed_one(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            managed = root / "managed-settings.json"
            for path in (root / "settings.json", managed):
                path.write_text("{ not json", encoding="utf-8")
            with unittest.mock.patch.object(
                engine, "managed_settings_paths", lambda: [managed]
            ):
                retention = engine.read_retention(root)
            self.assertEqual(
                [f["id"] for f in retention["findings"]],
                [
                    "settings-unparsable-pauses-sweep",
                    "managed-settings-unparsable-refuses-start",
                ],
            )


if __name__ == "__main__":
    unittest.main()
