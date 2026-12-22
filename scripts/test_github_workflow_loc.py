#!/usr/bin/env python3
# test-scope: scripts/github-workflow-loc.py scripts/list-standards-synced-paths.sh

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

SCRIPT = Path(__file__).resolve().parent / "github-workflow-loc.py"


class GithubWorkflowLocTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name) / "repo"
        standards = mock.patch.dict(
            os.environ, {"STANDARDS_DIR": str(Path(self._tmp.name) / "standards")}
        )
        standards.start()
        self.addCleanup(standards.stop)
        self.use_standards(".github/workflows/synced.yml")
        git_bin = shutil.which("git") or "git"
        subprocess.run(  # noqa: S603  # test invokes git init on temp repo
            [git_bin, "init", "-q", str(self.repo)], check=True
        )

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, text: str) -> None:
        path = self.repo / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def stage(self) -> None:
        git_bin = shutil.which("git") or "git"
        subprocess.run(  # noqa: S603  # test invokes git add on temp repo
            [git_bin, "-C", str(self.repo), "add", "-A"], check=True
        )

    def use_standards(self, *synced: str) -> None:
        index = Path(os.environ["STANDARDS_DIR"]) / "distribution/dest-paths.json"
        index.parent.mkdir(parents=True, exist_ok=True)
        targets = {"melodic-software/claude-code-plugins": synced}
        index.write_text(json.dumps({"targets": targets}), encoding="utf-8")

    def run_counter(self) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603  # test invokes local github-workflow-loc.py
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

    def test_a_workflow_the_standards_sync_writes_is_not_counted(self) -> None:
        self.write(".github/workflows/ci.yml", "a: 1\n")
        self.write(".github/workflows/synced.yml", "b: 2\n" * 40)
        self.stage()

        result = self.run_counter()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "workflows=1 actions=0 total=1")

    def test_no_standards_checkout_exits_2(self) -> None:
        self.write(".github/workflows/ci.yml", "a: 1\n")
        self.stage()
        os.environ["STANDARDS_DIR"] = str(self.repo / "absent")

        result = self.run_counter()

        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("set STANDARDS_DIR", result.stderr)

    def test_no_workflows_exits_2(self) -> None:
        self.write(".github/actions/build/action.yml", "name: b\n")
        self.stage()

        result = self.run_counter()

        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("no workflow YAML file in scope", result.stderr)


if __name__ == "__main__":
    unittest.main()
