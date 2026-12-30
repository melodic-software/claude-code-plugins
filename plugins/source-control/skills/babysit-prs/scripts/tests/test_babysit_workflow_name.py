# test-scope: .github/workflows/*.yml
from __future__ import annotations

import pathlib
import re
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

from babysit_workflow_yaml import workflow_display_name

WORKFLOWS = pathlib.Path(__file__).resolve().parents[6] / ".github/workflows"


class WorkflowNameTests(unittest.TestCase):
    def test_the_file_name_gives_the_name_in_every_workflow_here(self) -> None:
        files = sorted(WORKFLOWS.glob("[a-z0-9]*.yml"))
        self.assertTrue(files)
        for file in files:
            with self.subTest(file.name):
                name = re.search(
                    r"^name: (.+)$", file.read_text(encoding="utf-8"), re.MULTILINE
                )
                self.assertEqual(workflow_display_name(file.stem), name and name[1])


if __name__ == "__main__":
    unittest.main()
