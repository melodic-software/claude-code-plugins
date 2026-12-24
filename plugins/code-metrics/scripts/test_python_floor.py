#!/usr/bin/env python3
# test-scope: plugins/code-metrics/scripts/*.py plugins/code-metrics/scripts/collectors/*.py plugins/code-metrics/skills/*/scripts/*.py
from __future__ import annotations

import contextlib
import importlib
import io
import os
import re
import runpy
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
OWN_MODULES = ("python_floor", "adapter_paths")
STANDARD_MODULES_THAT_READ_THE_PLATFORM = (
    "concurrent.futures.process",
    "subprocess",
    "tempfile",
)


def entry_points() -> list[Path]:
    return [
        path
        for path in sorted(PLUGIN_ROOT.rglob("*.py"))
        if not {"harness", "fixtures", "evals"} & set(path.parts)
        and not path.name.startswith(("test_", "conftest"))
        and 'if __name__ == "__main__":' in (text := path.read_text(encoding="utf-8"))
        and CHOOSES_AN_INTERPRETER_OR_STARTS_PROGRAMS.search(text)
    ]


def errors_on_windows(script: Path, minor: int) -> str:
    errors = io.StringIO()
    with (
        mock.patch.object(sys, "platform", "win32"),
        mock.patch.object(sys, "version_info", (3, minor)),
        mock.patch.object(sys, "argv", [str(script), "--help"]),
        mock.patch.object(sys, "path", [str(script.parent), *sys.path]),
        mock.patch.dict(sys.modules),
        mock.patch.dict(os.environ),
        contextlib.redirect_stdout(io.StringIO()),
        contextlib.redirect_stderr(errors),
        contextlib.suppress(SystemExit),
    ):
        for name in OWN_MODULES:
            sys.modules.pop(name, None)
        runpy.run_path(str(script), run_name="__main__")
    return errors.getvalue()


class PythonFloorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        for name in STANDARD_MODULES_THAT_READ_THE_PLATFORM:
            importlib.import_module(name)

    def test_every_script_that_starts_programs_needs_python_3_12_on_windows(
        self,
    ) -> None:
        scripts = entry_points()
        self.assertIn("size_commits.py", {script.name for script in scripts})
        for script in scripts:
            with self.subTest(script=script.name):
                self.assertEqual(
                    errors_on_windows(script, 11),
                    f"{script.name} needs Python 3.12 or later, not 3.11: install it from "
                    "https://www.python.org/downloads/ and run the script with it\n",
                )
                self.assertNotIn("needs Python", errors_on_windows(script, 12))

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
