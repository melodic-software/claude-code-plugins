# test-scope: plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_history.py plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py
from __future__ import annotations

import importlib
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parents[1]
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

policy = importlib.import_module("babysit_merge_policy_history")

for _git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


class TestOptionalLegacyCopyCheckCodeUnchanged(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="babysit-legacy-copy-"))
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        self._git("init", "-q")
        self._git("config", "commit.gpgsign", "false")
        self._git("config", "core.autocrlf", "false")
        for rel in (
            "plugins/source-control/skills/babysit-prs/scripts/a.py",
            "docs/conventions/pr-pipeline.yaml",
            "lib/yaml-subset.awk",
            "lib/parse-concern-value.sh",
        ):
            target = self.root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("init\n", encoding="utf-8")
        self._git("add", "-A")
        self._git("commit", "-q", "-m", "init")

    def _git(self, *args: str) -> str:
        git_bin = shutil.which("git")
        assert git_bin is not None
        res = subprocess.run(
            [
                git_bin,
                "-C",
                str(self.root),
                "-c",
                "user.name=t",
                "-c",
                "user.email=t@t",
                *args,
            ],
            check=True,
            capture_output=True,
            text=True,
        )
        return res.stdout.strip()

    def test_optional_legacy_plugin_copy_change_refuses_and_absence_passes(
        self,
    ) -> None:
        base_sha = self._git("rev-parse", "HEAD")
        self.assertTrue(policy.check_code_unchanged(base_sha, root=self.root))

        legacy = self.root / "plugins/source-control/lib/yaml-subset.awk"
        legacy.parent.mkdir(parents=True, exist_ok=True)
        legacy.write_text("legacy-v1\n", encoding="utf-8")
        self._git("add", "-A")
        self._git("commit", "-q", "-m", "legacy-copy")
        self.assertFalse(policy.check_code_unchanged(base_sha, root=self.root))


if __name__ == "__main__":
    unittest.main()
