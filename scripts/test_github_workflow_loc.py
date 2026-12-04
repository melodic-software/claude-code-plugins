#!/usr/bin/env python3
# test-scope: scripts/github-workflow-loc.py

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

SCRIPT = Path(__file__).resolve().parent / "github-workflow-loc.py"


class GithubWorkflowLocTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name)
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, text: str) -> None:
        path = self.repo / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def stage(self) -> None:
        subprocess.run(["git", "-C", str(self.repo), "add", "-A"], check=True)

    def run_counter(self) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT)],
            cwd=self.repo,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_counts_tracked_workflows_and_actions_only(self) -> None:
        self.write(".github/workflows/ci.yml", "a: 1\nb: 2\nc: 3\n")
        self.write(".github/workflows/deploy.yaml", "x: 1\ny: 2\n")
        self.write(".github/workflows/nested/ignored.yml", "z: 1\n" * 10)
        self.write(
            ".github/actions/build/action.yml",
            "name: b\nruns:\n  using: composite\n  steps: []\n",
        )
        self.write(".github/actions/build/fixtures/sample.yaml", "ignored: true\n" * 20)
        self.stage()
        self.write(".github/workflows/untracked.yml", "u: 1\n" * 50)

        result = self.run_counter()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "workflows=5 actions=4 total=9")

    def test_no_workflows_exits_2(self) -> None:
        self.write(".github/actions/build/action.yml", "name: b\n")
        self.stage()

        result = self.run_counter()

        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("no workflow YAML file in scope", result.stderr)


if __name__ == "__main__":
    unittest.main()
