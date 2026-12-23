#!/usr/bin/env python3
# test-scope: plugins/session-flow/scripts/plugin_paths.py
"""Tests for stamp_plugin_usage.py."""

from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import stamp_plugin_usage

LEDGER = "---\nsession_id: sid\n---\n\nfindings\n"
STAMPED = '---\nsession_id: sid\nplugin_usage: {"skills": {}}\n---\n\nfindings\n'


class StampTests(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.ledger = self.folder / "x-running-retro-t.md"
        self.ledger.write_text(LEDGER, encoding="utf-8")

    def test_a_briefly_held_ledger_is_still_stamped(self) -> None:
        real_replace = Path.replace
        held = [PermissionError(13, "held"), PermissionError(13, "held")]

        def replace(source: Path, target: Path) -> Path:
            if held:
                raise held.pop()
            return real_replace(source, target)

        with (
            mock.patch.object(Path, "replace", replace),
            mock.patch.object(stamp_plugin_usage.plugin_paths.time, "sleep"),
        ):
            self.assertTrue(stamp_plugin_usage.stamp(self.ledger, {"skills": {}}))
        self.assertEqual([], held)
        self.assertEqual(STAMPED, self.ledger.read_text(encoding="utf-8"))
        self.assertEqual([self.ledger], list(self.folder.iterdir()))

    def test_a_failed_stamp_write_leaves_the_ledger_whole(self) -> None:
        with mock.patch.object(Path, "replace", side_effect=OSError(28, "full")):
            self.assertFalse(stamp_plugin_usage.stamp(self.ledger, {"skills": {}}))
        self.assertEqual(LEDGER, self.ledger.read_text(encoding="utf-8"))
        self.assertEqual([self.ledger], list(self.folder.iterdir()))

    @unittest.skipIf(os.name == "nt", "Windows has no POSIX file modes")
    def test_the_ledger_keeps_its_file_mode(self) -> None:
        self.ledger.chmod(0o640)
        self.assertTrue(stamp_plugin_usage.stamp(self.ledger, {"skills": {}}))
        self.assertEqual(0o640, self.ledger.stat().st_mode & 0o777)


if __name__ == "__main__":
    unittest.main()
