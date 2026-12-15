"""A timed-out counter leaves nothing running: ratchet.py stops its shell's whole tree.

On POSIX the counter's session is stopped by process group; on Windows,
taskkill /T ends the shell's process tree. The counter's command starts a
Python process that starts a long-lived child of its own.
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
PARENT = (
    "import os, subprocess, sys, time; "
    "child = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)']); "
    "open(sys.argv[1], 'w', encoding='utf-8').write(f'{os.getpid()} {child.pid}'); "
    "time.sleep(60)"
)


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


class TimedOutCounter(unittest.TestCase):
    def test_a_timed_out_counter_leaves_no_process_of_its_tree_running(self) -> None:
        with tempfile.TemporaryDirectory() as work:
            pid_file = Path(work, "tree.pid")
            argv = [sys.executable, "-c", PARENT, str(pid_file)]
            command = (
                subprocess.list2cmdline(argv) if os.name == "nt" else shlex.join(argv)
            )
            ceilings = Path(work, "ratchets.json")
            counter = {
                "name": "tree",
                "command": command,
                "field": "spawns",
                "ceiling": 1,
                "goal": "g",
            }
            ceilings.write_text(json.dumps({"counters": [counter]}), encoding="utf-8")
            started = time.monotonic()
            result = subprocess.run(  # noqa: S603 - fixed argv
                [
                    sys.executable,
                    "-c",
                    DRIVER,
                    str(RATCHET),
                    "check",
                    "--file",
                    str(ceilings),
                ],
                capture_output=True,
                text=True,
                check=False,
                timeout=50,
            )
            elapsed = time.monotonic() - started
            tree = [int(pid) for pid in pid_file.read_text(encoding="utf-8").split()]
            left_running = [pid for pid in tree if running(pid)]
            for pid in left_running:
                kill(pid)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn(
                "HARNESS FAIL: counter 'tree': the command ran past 2s.", result.stderr
            )
            self.assertLess(elapsed, 30)
            self.assertEqual(len(tree), 2)
            self.assertEqual(left_running, [])


if __name__ == "__main__":
    unittest.main()
