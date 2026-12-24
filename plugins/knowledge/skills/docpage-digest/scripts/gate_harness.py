from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent

KEEP = "keep me "


def gate_path(name: str) -> str:
    return str(HERE / name)


def write(dirpath: str, name: str, text: str) -> str:
    path = Path(dirpath) / name
    with path.open("w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    return str(path)


class GateTestCase(unittest.TestCase):
    gate = ""
    source_text = ""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.source = write(self.dir, "source.md", self.source_text)

    def invoke_argv(self, *args: str):
        return subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            [sys.executable, self.gate, *args],
            capture_output=True,
        )

    def invoke(self, source: str, digest: str):
        return self.invoke_argv("--source", source, "--digest", digest)

    def run_gate(self, digest_text: str, expect_code: int):
        digest = write(self.dir, "digest.md", digest_text)
        proc = self.invoke(self.source, digest)
        if proc.returncode != expect_code:
            raise AssertionError(
                f"exit {proc.returncode}, expected {expect_code}; "
                f"stdout={proc.stdout!r} stderr={proc.stderr!r}"
            )
        return proc
