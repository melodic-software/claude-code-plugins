# test-scope: plugins/source-control/scripts/lib/worktree_in_use.py
"""Regression tests for Linux /proc TOCTOU exit races in worktree_in_use."""

from __future__ import annotations

import errno
import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

_MOD_PATH = Path(__file__).resolve().parent / "lib" / "worktree_in_use.py"
_SPEC = importlib.util.spec_from_file_location("worktree_in_use", _MOD_PATH)
assert _SPEC is not None and _SPEC.loader is not None
wiu: Any = importlib.util.module_from_spec(_SPEC)
sys.modules["worktree_in_use"] = wiu
_SPEC.loader.exec_module(wiu)


class WorktreeInUseProcRaceTests(unittest.TestCase):
    def test_scan_proc_fds_ignores_process_vanishing_before_fd_scan(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proc_entry = Path(tmp) / "4242"
            fd_dir = proc_entry / "fd"
            fd_dir.mkdir(parents=True)

            orig_is_dir = Path.is_dir

            def vanish_after_isdir(path_self: Path) -> bool:
                result = orig_is_dir(path_self)
                if path_self == fd_dir and fd_dir.exists():
                    fd_dir.rmdir()
                    proc_entry.rmdir()
                return result

            paths: set[str] = set()
            with mock.patch.object(Path, "is_dir", vanish_after_isdir):
                err = wiu._scan_proc_fds(proc_entry, "/proc", True, paths)

            self.assertIsNone(err)

    def test_scan_proc_fds_ignores_esrch_on_fd_readlink(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proc_entry = Path(tmp) / "4243"
            fd_dir = proc_entry / "fd"
            fd_dir.mkdir(parents=True)
            (fd_dir / "3").symlink_to(tmp)

            def raise_esrch(_self: Path) -> Path:
                raise OSError(errno.ESRCH, "No such process")

            paths: set[str] = set()
            with mock.patch.object(Path, "readlink", raise_esrch):
                err = wiu._scan_proc_fds(proc_entry, "/proc", True, paths)

            self.assertIsNone(err)

    @unittest.skipIf(
        os.name != "posix" or (hasattr(os, "geteuid") and os.geteuid() == 0),
        "requires non-root POSIX permissions",
    )
    def test_scan_proc_fds_fails_closed_on_real_eacces(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proc_entry = Path(tmp) / "4244"
            fd_dir = proc_entry / "fd"
            fd_dir.mkdir(parents=True)
            fd_dir.chmod(0o000)
            try:
                paths: set[str] = set()
                err = wiu._scan_proc_fds(proc_entry, tmp, True, paths)
            finally:
                fd_dir.chmod(0o700)

            self.assertEqual(err, "unreadable fd dir for pid 4244")

    def test_scan_one_proc_ignores_enoent_during_live_proc_cwd_teardown(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proc_entry = Path(tmp) / "4245"
            proc_entry.mkdir()
            (proc_entry / "stat").write_text("4245 (bash) S 1 1 1\n", encoding="utf-8")
            (proc_entry / "environ").write_bytes(b"")
            my_uid = proc_entry.stat().st_uid

            def raise_enoent(_self: Path) -> Path:
                raise FileNotFoundError(errno.ENOENT, "No such file or directory")

            paths: set[str] = set()
            inodes: set[str] = set()
            partial: list[str] = []
            with mock.patch.object(Path, "readlink", raise_enoent):
                read_cwd, err = wiu._scan_one_proc(
                    proc_entry, ("/proc", my_uid, False), paths, inodes, partial
                )

            self.assertFalse(read_cwd)
            self.assertIsNone(err)

    def test_scan_one_proc_still_fails_closed_on_live_proc_cwd_eacces(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proc_entry = Path(tmp) / "4246"
            proc_entry.mkdir()
            (proc_entry / "stat").write_text("4246 (bash) S 1 1 1\n", encoding="utf-8")
            (proc_entry / "environ").write_bytes(b"")
            my_uid = proc_entry.stat().st_uid

            def raise_eacces(_self: Path) -> Path:
                raise PermissionError(errno.EACCES, "Permission denied")

            paths: set[str] = set()
            inodes: set[str] = set()
            partial: list[str] = []
            with mock.patch.object(Path, "readlink", raise_eacces):
                read_cwd, err = wiu._scan_one_proc(
                    proc_entry, ("/proc", my_uid, False), paths, inodes, partial
                )

            self.assertFalse(read_cwd)
            self.assertEqual(err, "unreadable cwd for owned pid 4246")


if __name__ == "__main__":
    unittest.main()
