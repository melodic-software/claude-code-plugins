#!/usr/bin/env python3
# test-scope: plugins/harness-ops/.claude-plugin/plugin.json
from __future__ import annotations

import json
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path
from typing import Any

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


class TestReportFromOddInputs(unittest.TestCase):
    def scan(self, files: dict[str, bytes]) -> dict[str, Any]:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for rel, data in files.items():
                (root / rel).parent.mkdir(parents=True, exist_ok=True)
                (root / rel).write_bytes(data)
            with unittest.mock.patch.object(
                engine, "managed_settings_paths", lambda: [root / "absent.json"]
            ):
                return engine.scan(root, engine.ScanOptions(env={}))

    def test_a_file_that_could_not_be_read_is_not_listed_as_read(self) -> None:
        report = self.scan(
            {
                "settings.json": b"\xff",
                ".last-cleanup": b"\xff",
                "plugins/.last_inuse_sweep": b"2026-09-11T00:00:00Z",
            }
        )
        read = [p for e in report["entries"] for p in e["content_read_paths"]]
        self.assertEqual(read, ["plugins/.last_inuse_sweep"])
        self.assertEqual(
            {rel: s["content_read"] for rel, s in report["sentinels"].items()},
            {".last-cleanup": False, "plugins/.last_inuse_sweep": True},
        )

    def test_a_cleanup_stamp_with_no_offset_is_reported_unreadable(self) -> None:
        report = self.scan({".last-cleanup": b"2026-09-11T00:00:00"})
        self.assertEqual(report["retention"]["last_cleanup"], "unreadable")

    def test_a_window_longer_than_the_calendar_leaves_nothing_older(self) -> None:
        for days in (1_000_000, 10**12):
            settings = json.dumps({"cleanupPeriodDays": days}).encode()
            report = self.scan({"settings.json": settings})
            self.assertEqual(report["retention"]["effective_days"], days)
            self.assertEqual(
                [e["older_than_retention"] for e in report["entries"]], [0]
            )


if __name__ == "__main__":
    unittest.main()
