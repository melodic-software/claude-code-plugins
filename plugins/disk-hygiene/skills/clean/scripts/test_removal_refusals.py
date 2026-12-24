# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py
from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import hygiene
from hygiene_lib.handles import process_alive
from hygiene_lib.removal import purge_directory_contents


def nothing_is_protected(_path: Path) -> bool:
    return False


@unittest.skipUnless(hasattr(os, "O_DIRECTORY"), "the purge needs O_DIRECTORY")
class PurgeDeviceBoundaryTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.purged = Path(temporary.name).resolve()
        self.nested_file = self.purged / "nested" / "precious.txt"
        self.nested_file.parent.mkdir()
        self.nested_file.write_text("precious\n", encoding="utf-8")
        self.purged_fd = os.open(self.purged, os.O_RDONLY)
        self.addCleanup(os.close, self.purged_fd)
        self.device = os.fstat(self.purged_fd).st_dev

    def purge(self, device: int) -> None:
        purge_directory_contents(
            self.purged_fd, device, self.purged, nothing_is_protected
        )

    def test_a_directory_on_another_device_is_refused_and_kept(self) -> None:
        with self.assertRaisesRegex(hygiene.HygieneError, "device boundary"):
            self.purge(self.device + 1)
        self.assertTrue(self.nested_file.exists())

    def test_a_directory_on_the_same_device_is_emptied(self) -> None:
        self.purge(self.device)
        self.assertEqual([], list(self.purged.iterdir()))


@unittest.skipIf(os.name == "nt", "os.kill probes a PID on POSIX only")
class ProcessLivenessTests(unittest.TestCase):
    def test_a_process_this_user_may_not_probe_counts_as_alive(self) -> None:
        with mock.patch.object(os, "kill", side_effect=PermissionError):
            self.assertTrue(process_alive(999999))


if __name__ == "__main__":
    unittest.main()
