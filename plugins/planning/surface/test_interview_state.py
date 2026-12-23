# test-scope: plugins/planning/surface/schema.py plugins/planning/surface/schema/*.schema.json plugins/planning/shared/schema/*.schema.json plugins/planning/surface/round_*.py plugins/planning/surface/interview_server.py plugins/planning/surface/question_shape.py plugins/planning/surface/yaml_subset.py
"""The page's state and storage load without the HTTP server, its transport or the branding helper."""

from __future__ import annotations

import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent

LOADED = """
import importlib, sys
opened = []
sys.addaudithook(lambda event, args: event == "open" and opened.append(str(args[0])))
sys.path.insert(0, sys.argv[1])
importlib.import_module(sys.argv[2])
found = {"interview_server", "session_bridge", "http.server"} & set(sys.modules)
if any("branding_helper" in path for path in opened):
    found.add("branding_helper")
print(*sorted(found))
"""


def server_modules_loaded_by(module: str) -> str:
    """The server-side modules a fresh process loads when it imports module."""
    p = subprocess.run(  # noqa: S603
        [sys.executable, "-c", LOADED, str(HERE), module],
        capture_output=True,
        text=True,
        check=False,
    )
    return (p.stdout + p.stderr).strip()


class TestImportsWithoutTheServer(unittest.TestCase):
    def test_importing_exporters_does_not_load_the_server(self) -> None:
        self.assertEqual(server_modules_loaded_by("exporters"), "")

    def test_the_round_modules_do_not_load_the_server(self) -> None:
        for name in ("round_store", "round_inspect", "round_validate", "round_ledger"):
            with self.subTest(name):
                self.assertEqual(server_modules_loaded_by(name), "")

    def test_the_state_and_storage_modules_do_not_load_the_server(self) -> None:
        for name in ("interview_store", "interview_responses", "interview_state"):
            with self.subTest(name):
                self.assertEqual(server_modules_loaded_by(name), "")

    def test_the_probe_names_what_the_server_loads(self) -> None:
        self.assertEqual(
            server_modules_loaded_by("interview_server"),
            "branding_helper http.server interview_server session_bridge",
        )


if __name__ == "__main__":
    unittest.main()
