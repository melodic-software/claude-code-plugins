from __future__ import annotations

import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_gh as gh
import babysit_gh_transport as gh_transport


def head(status: int, **headers: str) -> str:
    lines = [f"HTTP/2.0 {status} X", "Content-Type: application/json"]
    lines += [f"{name.replace('_', '-')}: {value}" for name, value in headers.items()]
    return "\r\n".join(lines) + "\r\n\r\n"


class GhTransportCase(unittest.TestCase):
    def setUp(self) -> None:
        gh.reset_rate_guard()
        self.addCleanup(gh.reset_rate_guard)
        self.sent: list[list[str]] = []
        self.timeouts: list[float] = []
        self.answers: list[tuple[int, str, str, float]] = []
        self.now = 1000.0
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.start(mock.patch.object(gh_transport, "run_command", self.run_command))
        self.start(
            mock.patch.dict(
                os.environ,
                {
                    "API_BUDGET_TOKEN": "",
                    "GITHUB_ACTIONS": "true",
                    "RUNNER_TEMP": temp.name,
                },
            )
        )

    def start(self, patcher: Any) -> None:
        patcher.start()
        self.addCleanup(patcher.stop)

    def run_command(
        self, argv: list[str], options: Any
    ) -> subprocess.CompletedProcess[str]:
        self.sent.append(argv)
        self.timeouts.append(options.timeout_seconds)
        code, stdout, stderr, seconds = self.answers.pop(0)
        self.now += seconds
        return subprocess.CompletedProcess(argv, code, stdout, stderr)

    def answer(
        self, code: int, stdout: str, stderr: str = "", seconds: float = 0.0
    ) -> None:
        self.answers.append((code, stdout, stderr, seconds))
