#!/usr/bin/env python3
# test-scope: plugins/code-metrics/scripts/*.py plugins/code-metrics/scripts/collectors/*.py plugins/code-metrics/skills/*/scripts/*.py
from __future__ import annotations

import os
import re
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

import python_floor

PLUGIN_ROOT = Path(__file__).resolve().parents[1]
CHOOSES_AN_INTERPRETER_OR_STARTS_PROGRAMS = re.compile(
    r"^(?:import (?:shutil|subprocess)|from (?:python_floor|adapter_paths) import)",
    re.MULTILINE,
)
RUN_ON_WINDOWS = """
import concurrent.futures.process, runpy, shutil, subprocess, sys, tempfile
sys.platform, sys.version_info = "win32", (3, int(sys.argv[1]))
sys.argv = [sys.argv[2], "--help"]
sys.path.insert(0, sys.argv[0].rpartition("/")[0])
runpy.run_path(sys.argv[0], run_name="__main__")
"""


def entry_points() -> list[Path]:
    return [
        path
        for path in sorted(PLUGIN_ROOT.rglob("*.py"))
        if not {"harness", "fixtures", "evals"} & set(path.parts)
        and not path.name.startswith(("test_", "conftest"))
        and 'if __name__ == "__main__":' in (text := path.read_text(encoding="utf-8"))
        and CHOOSES_AN_INTERPRETER_OR_STARTS_PROGRAMS.search(text)
    ]


def refusal(script: Path, minor: int) -> str:
    result = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
        [sys.executable, "-c", RUN_ON_WINDOWS, str(minor), script.as_posix()],
        capture_output=True,
        text=True,
        check=False,
    )
    return result.stderr if result.returncode == 2 else ""


class PythonFloorTests(unittest.TestCase):
    def test_every_script_that_starts_programs_needs_python_3_12_on_windows(
        self,
    ) -> None:
        scripts = entry_points()
        self.assertIn("size_commits.py", {script.name for script in scripts})
        for script in scripts:
            with self.subTest(script=script.name):
                self.assertEqual(
                    refusal(script, 11),
                    f"{script.name} needs Python 3.12 or later, not 3.11: install it from "
                    "https://www.python.org/downloads/ and run the script with it\n",
                )
                self.assertNotIn("needs Python", refusal(script, 12))

    def test_the_git_lookup_skips_the_working_directory(self) -> None:
        setting = "NODEFAULTCURRENTDIRECTORYINEXEPATH"

        def which(_name: str) -> str | None:
            return os.environ.get(setting)

        with (
            mock.patch.dict(os.environ),
            mock.patch("shutil.which", side_effect=which),
        ):
            os.environ.pop(setting, None)
            self.assertEqual(python_floor.find_git(), "1")


if __name__ == "__main__":
    unittest.main()
