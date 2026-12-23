# test-scope: plugins/disk-hygiene/skills/clean/scripts/inventory_classifiers.py
from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from inventory_classifiers import (
    InMemoryLivenessAdapter,
    ProcLivenessAdapter,
    SupersededVersionClassifier,
    VersionUse,
    WalkContext,
)


class _UnreadableVersion(InMemoryLivenessAdapter):
    def __init__(self, unreadable: Path) -> None:
        super().__init__()
        self._unreadable = unreadable

    def version_use(self, version_path: Path) -> VersionUse:
        if version_path == self._unreadable:
            raise PermissionError(version_path)
        return super().version_use(version_path)


class VersionLivenessTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.version = self.root / "versions" / "2.1.10"
        self.version.mkdir(parents=True)

    def test_in_use_marker_counts_only_while_its_process_is_live(self) -> None:
        marker = self.version / ".in_use" / "100"
        marker.parent.mkdir()
        marker.touch()
        proc = self.root / "proc"
        proc.mkdir()
        idle = ProcLivenessAdapter(proc_root=proc)
        self.assertEqual("not-in-use", idle.version_use(self.version).status)
        (proc / "100").mkdir()
        use = ProcLivenessAdapter(proc_root=proc).version_use(self.version)
        self.assertEqual(("in_use_pid", str(marker)), (use.kind, use.detail))

    def test_lock_file_open_in_a_running_process_is_held(self) -> None:
        lock_file = self.root / "versions" / "2.1.10.lock"
        lock_file.touch()
        live = ProcLivenessAdapter(
            proc_root=self.root / "absent", running=[str(lock_file)]
        )
        use = live.version_use(self.version)
        self.assertEqual(("lock", str(lock_file)), (use.kind, use.detail))

    def test_unreadable_newest_version_stops_the_whole_group(self) -> None:
        newest = self.root / "versions" / "2.1.11"
        newest.mkdir()
        classifier = SupersededVersionClassifier(launcher_dirs=())
        classifier.prepare(
            WalkContext(
                target=self.root,
                home=self.root,
                tmp_dir=self.root / "tmp",
                claude_dir=None,
                now=0.0,
                liveness=_UnreadableVersion(newest),
            )
        )
        with self.assertRaises(PermissionError):
            classifier.classify_parent(newest.parent)


if __name__ == "__main__":
    unittest.main()
