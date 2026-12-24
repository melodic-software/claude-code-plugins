#!/usr/bin/env python3
import importlib.util
import json
import os
import platform
import pty
import shutil
import subprocess
import sys
import time
import unittest
from pathlib import Path
from unittest import mock

SCRIPT = Path(__file__).resolve().parent / "check-child-input-wait.py"

spec = importlib.util.spec_from_file_location("check_child_input_wait", SCRIPT)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


def run_checker(pid):
    proc = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [sys.executable, str(SCRIPT), str(pid)], capture_output=True, text=True
    )
    return proc.returncode, proc.stdout, proc.stderr


def _proc_syscall_readable():
    try:
        with Path("/proc/self/syscall").open(encoding="utf-8") as fh:
            return fh.read().split()[:1] not in ([], ["running"])
    except OSError:
        return False


class ExitCodeTests(unittest.TestCase):
    def test_missing_root_exits_2(self):
        code, _, err = run_checker(2**22 + 12345)
        self.assertEqual(code, 2)
        self.assertIn("not running", err)

    def test_bad_argument_exits_2(self):
        code, _, _ = run_checker("abc")
        self.assertEqual(code, 2)


@unittest.skipUnless(platform.system() == "Linux", "Linux /proc signal")
class LinuxTreeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not _proc_syscall_readable():
            if os.environ.get("CI"):
                raise AssertionError("this CI host hides /proc/<pid>/syscall")
            raise unittest.SkipTest("this host hides /proc/<pid>/syscall")

    def spawn(self, script):
        bash = shutil.which("bash")
        if bash is None:
            self.fail("bash not found on PATH")
        return subprocess.Popen(  # noqa: S603  # false-positive: the shell script is a literal in this file, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            [bash, "-c", script],
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    def verdict_of(self, root, needle, want):
        deadline = time.time() + 10
        verdict = None
        while time.time() < deadline:
            table = mod._linux_table()
            for pid, depth in mod.descendants(table, root.pid):
                if depth > 0 and needle in table[pid][1]:
                    verdict = mod._linux_verdict(pid)
            if verdict == want:
                break
            time.sleep(0.2)
        return verdict

    def test_child_blocked_on_stdin_is_flagged(self):
        root = self.spawn("bash -c 'read x'; true")
        try:
            self.assertEqual(self.verdict_of(root, "read x", "yes"), "yes")
        finally:
            root.kill()
            root.wait()

    def wchan_only_verdict(self, root, needle):
        real_open = Path.open

        def no_syscall(path, *a, **k):
            if str(path).endswith("/syscall"):
                raise PermissionError(path)
            return real_open(path, *a, **k)

        deadline = time.time() + 10
        verdict = None
        while time.time() < deadline:
            table = mod._linux_table()
            for pid, depth in mod.descendants(table, root.pid):
                if depth > 0 and needle in table[pid][1]:
                    with Path(f"/proc/{pid}/stat").open(encoding="utf-8") as fh:
                        sleeping = fh.read().rsplit(")", 1)[1].split()[0] == "S"
                    if sleeping:
                        with mock.patch.object(Path, "open", no_syscall):
                            verdict = mod._linux_verdict(pid)
            if verdict is not None:
                break
            time.sleep(0.2)
        return verdict

    def test_wchan_fallback_never_flags_a_pipe_read(self):
        root = self.spawn("bash -c 'read x'; true")
        try:
            self.assertEqual(self.wchan_only_verdict(root, "read x"), "unknown")
        finally:
            root.kill()
            root.wait()

    def test_wchan_fallback_on_a_tty_read_is_not_no(self):
        primary, secondary = pty.openpty()
        bash = shutil.which("bash")
        if bash is None:
            self.fail("bash not found on PATH")
        root = subprocess.Popen(  # noqa: S603  # false-positive: the shell script is a literal in this file, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            [bash, "-c", "bash -c 'read x'; true"],
            stdin=secondary,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        try:
            self.assertIn(self.wchan_only_verdict(root, "read x"), ("yes", "unknown"))
        finally:
            root.kill()
            root.wait()
            os.close(primary)
            os.close(secondary)

    def test_cli_as_non_ancestor_on_blocked_child(self):
        root = self.spawn("bash -c 'read x'; true")
        try:
            deadline = time.time() + 10
            child = None
            while child is None and time.time() < deadline:
                table = mod._linux_table()
                child = next(
                    (
                        p
                        for p, d in mod.descendants(table, root.pid)
                        if d > 0 and "read x" in table[p][1]
                    ),
                    None,
                )
                time.sleep(0.2)
            self.assertIsNotNone(child)
            probe = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
                [sys.executable, "-c", f"open('/proc/{child}/syscall').read()"],
                capture_output=True,
            )
            want, field = (1, "waiting") if probe.returncode == 0 else (4, "unknown")
            code = out = None
            while time.time() < deadline:
                code, out, _ = run_checker(root.pid)
                if code == want:
                    break
                time.sleep(0.2)
            self.assertEqual(code, want, out)
            self.assertIn(child, json.loads(out)[field])
            row = next(p for p in json.loads(out)["processes"] if p["pid"] == child)
            self.assertRegex(row["stdin"], r"^pipe:\[\d+\]$")
        finally:
            root.kill()
            root.wait()

    def test_sleeping_child_is_not_flagged(self):
        root = self.spawn("sleep 30; true")
        try:
            self.assertEqual(self.verdict_of(root, "sleep 30", "no"), "no")
        finally:
            pkill = shutil.which("pkill")
            if pkill:
                subprocess.run([pkill, "-P", str(root.pid)])  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            root.kill()
            root.wait()


class VerdictTests(unittest.TestCase):
    def wchan_verdict(self, wchan):
        def fake_open(path, *_a, **_k):
            if str(path).endswith("/stat"):
                return mock.mock_open(read_data=b"1 (x) S 0 0")()
            if str(path).endswith("/wchan"):
                return mock.mock_open(read_data=wchan)()
            raise PermissionError

        with mock.patch.object(Path, "open", fake_open):
            return mod._linux_verdict(1)

    def test_wchan_tty_read_is_flagged(self):
        self.assertEqual(self.wchan_verdict("n_tty_read"), "yes")

    def test_wchan_nanosleep_is_unknown(self):
        self.assertEqual(self.wchan_verdict("hrtimer_nanosleep"), "unknown")

    def test_wchan_pipe_and_generic_waits_are_unknown(self):
        for wchan in ("pipe_read", "anon_pipe_read", "pipe_wait", "wait_woken"):
            with self.subTest(wchan=wchan):
                self.assertEqual(self.wchan_verdict(wchan), "unknown")

    def test_linux_table_survives_exit_between_reads(self):
        def fake_open(path, *_a, **_k):
            if str(path).endswith("/stat"):
                return mock.mock_open(read_data=b"4242 (x) Z 1 0")()
            if str(path).endswith("/cmdline"):
                return mock.mock_open(read_data=b"")()
            raise FileNotFoundError

        with (
            mock.patch.object(Path, "iterdir", return_value=[Path("/proc/4242")]),
            mock.patch.object(Path, "open", fake_open),
        ):
            self.assertEqual(mod._linux_table(), {})

    def test_uninspectable_process_is_unknown(self):
        with mock.patch.object(Path, "open", side_effect=PermissionError):
            self.assertEqual(mod._linux_verdict(1), "unknown")

    def test_unreadable_syscall_and_wchan_is_unknown(self):
        def fake_open(path, *_a, **_k):
            if str(path).endswith("/stat"):
                return mock.mock_open(read_data=b"1 (x) S 0 0")()
            raise PermissionError

        with mock.patch.object(Path, "open", fake_open):
            self.assertEqual(mod._linux_verdict(1), "unknown")

    def test_descendants_walks_tree(self):
        table = {1: (0, "a"), 2: (1, "b"), 3: (2, "c"), 4: (9, "d")}
        self.assertEqual(mod.descendants(table, 1), [(1, 0), (2, 1), (3, 2)])


if __name__ == "__main__":
    unittest.main()
