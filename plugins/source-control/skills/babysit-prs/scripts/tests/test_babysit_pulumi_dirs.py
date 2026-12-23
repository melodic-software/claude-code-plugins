"""`pulumi_dirs_at`: the directories of a pull request's base tree that hold a Pulumi project."""

from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any, ClassVar
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_policy as policy
import babysit_merge_policy_files as policy_files

REPO = "owner/repo"


class PulumiDirs(unittest.TestCase):
    PR: ClassVar[dict[str, Any]] = {"base": {"sha": "a" * 40}}

    def test_each_directory_holding_a_pulumi_yaml(self) -> None:
        tree = {
            "Pulumi.yaml": "100644",
            "infra/x/pulumi.YAML": "100644",
            "stack/Pulumi.yml": "100644",
            "web/Pulumi.json": "100644",
            "a.md": "100644",
            "b/Pulumi.prod.yml": "100644",
        }
        with mock.patch.object(policy_files, "_tree_modes", return_value=tree):
            self.assertEqual(
                policy.pulumi_dirs_at(REPO, self.PR), ("", "infra/x", "stack", "web")
            )

    def test_an_unlisted_tree_is_unknown(self) -> None:
        with mock.patch.object(policy_files, "_tree_modes", return_value=None):
            self.assertIsNone(policy.pulumi_dirs_at(REPO, self.PR))
        self.assertIsNone(policy.pulumi_dirs_at(REPO, {"base": {}}))


if __name__ == "__main__":
    unittest.main()
