#!/usr/bin/env python3
# test-scope: scripts/github-workflow-loc.py

from __future__ import annotations

import os
import shutil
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
SYNC_BOT = "melodic-standards-sync[bot]"


class GithubWorkflowLocTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name) / "repo"
        self.repo.mkdir()
        self.git("init", "-q")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, text: str) -> None:
        path = self.repo / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def git(self, *args: str) -> None:
        subprocess.run(  # noqa: S603  # test invokes git on temp repo
            [shutil.which("git") or "git", "-C", str(self.repo), *args], check=True
        )

    def stage(self) -> None:
        self.git("add", "-A")

    def commit_as(self, author: str) -> None:
        self.stage()
        identity = ("-c", f"user.name={author}", "-c", "user.email=a@example.invalid")
        self.git(*identity, "commit", "-qm", "c")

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

    def test_a_workflow_the_standards_sync_last_wrote_is_not_counted(self) -> None:
        self.write(".github/workflows/ci.yml", "a: 1\n")
        self.write(".github/workflows/synced.yml", "b: 2\n")
        self.commit_as("someone")
        self.write(".github/workflows/synced.yml", "b: 2\n" * 40)
        self.commit_as(SYNC_BOT)

        result = self.run_counter()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "workflows=1 actions=0 total=1")

    def test_a_synced_workflow_someone_edits_here_is_counted(self) -> None:
        self.write(".github/workflows/synced.yml", "b: 2\n" * 40)
        self.commit_as(SYNC_BOT)
        self.write(".github/workflows/synced.yml", "b: 2\n" * 41)
        self.commit_as("someone")

        result = self.run_counter()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "workflows=41 actions=0 total=41")

    def test_a_shallow_clone_exits_2(self) -> None:
        self.write(".github/workflows/ci.yml", "a: 1\n")
        self.commit_as("someone")
        self.write(".github/workflows/ci.yml", "a: 2\n")
        self.commit_as("someone")
        clone = self.repo.parent / "clone"
        self.git("clone", "-q", "--depth=1", self.repo.as_uri(), str(clone))
        self.repo = clone

        result = self.run_counter()

        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("git fetch --unshallow", result.stderr)

    def test_no_workflows_exits_2(self) -> None:
        self.write(".github/actions/build/action.yml", "name: b\n")
        self.stage()

        result = self.run_counter()

        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("no workflow YAML file in scope", result.stderr)


if __name__ == "__main__":
    unittest.main()
