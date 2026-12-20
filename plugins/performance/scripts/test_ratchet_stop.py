"""A timed-out counter leaves nothing running, on Linux, macOS and Windows.

The counter's command starts a Python process that starts a long-lived child of
its own.
"""

from __future__ import annotations

import json
import os
import shlex
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

RATCHET = Path(__file__).with_name("ratchet.py")
DRIVER = """import importlib.util, sys
spec = importlib.util.spec_from_file_location("ratchet", sys.argv[1])
ratchet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ratchet)
ratchet.TIMEOUT_SECONDS = ratchet.STOP_GRACE_SECONDS = 2
sys.argv = sys.argv[1:]
raise SystemExit(ratchet.main())
"""
SPAWN = (
    "import os, subprocess, sys, time; "
    "child = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)']{}); "
    "open(sys.argv[1], 'w', encoding='utf-8').write(f'{{os.getpid()}} {{child.pid}}'); "
    "{}"
)
OWN_GROUP = "" if os.name == "nt" else ", preexec_fn=os.setpgrp"


def running(pid: int) -> bool:
    if os.name == "nt":
        listing = subprocess.run(  # noqa: S603 - fixed argv
            ["tasklist", "/FI", f"PID eq {pid}", "/NH"],  # noqa: S607 - ships with Windows
            capture_output=True,
            text=True,
            check=False,
        ).stdout
        return str(pid) in listing.split()
    stat = Path(f"/proc/{pid}/stat")
    if stat.exists():
        return stat.read_text(encoding="utf-8").rsplit(")", 1)[-1].split()[0] != "Z"
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def kill(pid: int) -> None:
    if os.name == "nt":
        subprocess.run(  # noqa: S603 - fixed argv
            ["taskkill", "/F", "/PID", str(pid)],  # noqa: S607 - ships with Windows
            capture_output=True,
            check=False,
        )
    else:
        os.kill(pid, signal.SIGKILL)


def left_after(pids: list[int], seconds: float) -> list[int]:
    deadline = time.monotonic() + seconds
    while (left := [pid for pid in pids if running(pid)]) and (
        time.monotonic() < deadline
    ):
        time.sleep(0.1)
    return left


def check(driver: str, work: str, parent: str) -> subprocess.CompletedProcess[str]:
    argv = [sys.executable, "-c", parent, str(Path(work, "tree.pid"))]
    command = subprocess.list2cmdline(argv) if os.name == "nt" else shlex.join(argv)
    ceilings = Path(work, "ratchets.json")
    counter = {
        "name": "tree",
        "command": command,
        "field": "spawns",
        "ceiling": 1,
        "goal": "g",
    }
    ceilings.write_text(json.dumps({"counters": [counter]}), encoding="utf-8")
    return subprocess.run(  # noqa: S603 - fixed argv
        [sys.executable, "-c", driver, str(RATCHET), "check", "--file", str(ceilings)],
        capture_output=True,
        text=True,
        check=False,
        timeout=50,
    )


class TimedOutCounter(unittest.TestCase):
    def check_nothing_is_left(self, parent: str) -> None:
        with tempfile.TemporaryDirectory() as work:
            started = time.monotonic()
            result = check(DRIVER, work, parent)
            elapsed = time.monotonic() - started
            pids = Path(work, "tree.pid").read_text(encoding="utf-8")
            tree = [int(pid) for pid in pids.split()]
            left_running = left_after(tree, 2)
            for pid in left_running:
                kill(pid)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn(
                "HARNESS FAIL: counter 'tree': the command ran past 2s.", result.stderr
            )
            self.assertLess(elapsed, 30)
            self.assertEqual(len(tree), 2)
            self.assertEqual(left_running, [])

    def test_a_timed_out_counter_leaves_no_process_of_its_tree_running(self) -> None:
        self.check_nothing_is_left(SPAWN.format("", "time.sleep(60)"))

    def test_a_child_that_outlives_its_starter_in_its_own_group_is_stopped(
        self,
    ) -> None:
        self.check_nothing_is_left(SPAWN.format(OWN_GROUP, ""))

    @unittest.skipUnless(os.name == "nt", "job objects are Windows only")
    def test_a_counter_that_cannot_join_a_job_is_refused_before_it_runs(self) -> None:
        refuse = "ratchet.KERNEL32.AssignProcessToJobObject = lambda *_: 0\nraise "
        with tempfile.TemporaryDirectory() as work:
            result = check(DRIVER.replace("raise ", refuse), work, SPAWN.format("", ""))
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn(
                "HARNESS FAIL: cannot put a counter's command in a Windows job object",
                result.stderr,
            )
            self.assertFalse(Path(work, "tree.pid").exists())


if __name__ == "__main__":
    unittest.main()
