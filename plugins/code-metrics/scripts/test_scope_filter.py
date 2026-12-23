#!/usr/bin/env python3

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
SCRIPT = SCRIPT_DIR / "scope-filter.py"


def run(listing: str, cwd: Path) -> subprocess.CompletedProcess:
    paths = cwd / "paths.txt"
    paths.write_text(listing, encoding="utf-8")
    return subprocess.run(  # noqa: S603 - invoking local script under test
        [sys.executable, str(SCRIPT), "--paths-from", str(paths)],
        capture_output=True,
        text=True,
        cwd=cwd,
        check=False,
    )


class ScopeFilterTests(unittest.TestCase):
    def test_normalizes_dedupes_and_keeps_regular_text_files_in_order(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "src").mkdir()
            (root / "src" / "a.py").write_text("print(1)\n", encoding="utf-8")
            (root / "b.sh").write_text("echo\n", encoding="utf-8")
            (root / "img.png").write_bytes(b"\x89PNG\0\0binary")
            listing = (
                "./src/a.py\r\nsrc\\a.py\nb.sh\nsrc\nmissing.py\nimg.png\n\nb.sh\n"
            )
            result = run(listing, root)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.split("\n"), ["src/a.py", "b.sh", ""])

    def test_a_dangling_symlink_is_dropped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            try:
                (root / "link.py").symlink_to(root / "gone.py")
            except (OSError, NotImplementedError):
                self.skipTest("symlinks are not available here")
            result = run("link.py\n", root)
            self.assertEqual(result.stdout, "")

    @unittest.skipIf(
        os.name != "posix" or os.geteuid() == 0, "needs a non-root POSIX user"
    )
    def test_an_unreadable_file_is_dropped_and_named_on_stderr(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "open.md").write_text("x\n", encoding="utf-8")
            locked = root / "locked.md"
            locked.write_text("x\n", encoding="utf-8")
            locked.chmod(0)
            try:
                result = run("open.md\nlocked.md\n", root)
            finally:
                locked.chmod(0o644)
            self.assertEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "open.md\n")
            self.assertIn("cannot read: locked.md", result.stderr)

    def test_usage_error_exits_2(self) -> None:
        result = subprocess.run(  # noqa: S603 - invoking local script under test
            [sys.executable, str(SCRIPT)], capture_output=True, text=True, check=False
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("usage", result.stderr)

    @unittest.skipIf(
        os.name != "posix" or os.geteuid() == 0, "needs a non-root POSIX user"
    )
    def test_git_tracked_still_drops_unreadable_and_dangling_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ok.py").write_text("x = 1\n", encoding="utf-8")
            locked = root / "locked.py"
            locked.write_text("x = 2\n", encoding="utf-8")
            locked.chmod(0)
            (root / "broken.py").symlink_to(root / "gone.py")
            paths = root / "paths.txt"
            tracked = root / "tracked.txt"
            listing = "ok.py\nlocked.py\nbroken.py\n"
            paths.write_text(listing, encoding="utf-8")
            tracked.write_text(listing, encoding="utf-8")
            try:
                result = subprocess.run(  # noqa: S603 - invoking local script under test
                    [
                        sys.executable,
                        str(SCRIPT),
                        "--paths-from",
                        str(paths),
                        "--git-tracked",
                        str(tracked),
                    ],
                    capture_output=True,
                    text=True,
                    cwd=root,
                    check=False,
                )
            finally:
                locked.chmod(0o644)
            self.assertEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "ok.py\n")
            self.assertIn("cannot read: locked.py", result.stderr)


if __name__ == "__main__":
    unittest.main()
