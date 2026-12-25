# test-scope: scripts/sync-hold-floor.py scripts/eval_grader_bundle_map.py scripts/lib/plugin_bundle_manifests.py scripts/plugin-bundles.d/* scripts/*-parts.txt scripts/upstream-drift-vendored-report.sh
# test-scope: config/* docs/upstream/* lib/cdn-pins/* lib/publish-gate.mjs automation.json .github/*.json .github/actions/log-api-budget/* .github/scripts/*
# test-scope: plugins/architecture/* plugins/improvement/scripts/* plugins/work-items/scripts/charge-words.json plugins/source-control/lib/* plugins/source-control/skills/babysit-prs/scripts/* plugins/source-control/.claude-plugin/plugin.json .github/workflows/*

from __future__ import annotations

import contextlib
import importlib.util
import io
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts/sync-hold-floor.py"

_SPEC = importlib.util.spec_from_file_location("sync_hold_floor", SCRIPT)
assert _SPEC and _SPEC.loader
sync = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(sync)

COPY = "plugins/demo/lib/key.sh"
SOURCE = "lib/key.sh"


class ARowHoldsAFileThatExists(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.write(sync.LIFECYCLE_MAP, "")
        self.write("scripts/plugin-bundles.d/lib-shell.txt", f"{SOURCE} {COPY}\n")
        self.write(SOURCE, "")

    def write(self, path: str, text: str) -> None:
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8")

    def check(self, *rows: tuple[str, str]) -> tuple[int, str]:
        output = io.StringIO()
        nothing: dict[str, str] = {}
        configured = tuple((glob, kind, True) for glob, kind in rows)
        with (
            mock.patch.object(sync, "ROOT", self.root),
            mock.patch.object(sync, "WORKFLOWS", self.root / ".github/workflows"),
            mock.patch.object(sync, "BLOCKS", nothing),
            mock.patch.object(sync, "WHOLE_FILES", nothing),
            mock.patch.object(sync, "config_rows", return_value=configured),
            contextlib.redirect_stdout(output),
        ):
            return sync.main(["--check"]), output.getvalue()

    def assert_fails(
        self,
        row: tuple[str, str],
        *words: str,
        others: tuple[tuple[str, str], ...] = (),
    ) -> None:
        code, output = self.check(row, *others)
        self.assertEqual(code, 1, output)
        for word in (row[0], "Fix: ", "Not a fix: ", *words):
            self.assertIn(word, output)

    def test_a_row_for_a_missing_file_fails_until_it_names_the_moved_file(self) -> None:
        self.write("lib/moved.mjs", "")
        self.assert_fails(("lib/gone.mjs", "gate"), "does not exist", "class gate")
        self.assertEqual(self.check(("lib/moved.mjs", "gate")), (0, ""))

    def test_a_row_for_a_file_this_script_writes_passes_before_it_exists(self) -> None:
        self.assertIn(sync.HOLD_PATH_CLASSES_JSON, sync.WHOLE_FILES)
        with (
            mock.patch.object(sync, "ROOT", self.root),
            mock.patch.object(
                sync,
                "config_rows",
                return_value=((sync.HOLD_PATH_CLASSES_JSON, "trust", True),),
            ),
        ):
            self.assertEqual(sync.unheld_rows(), [])

    def test_a_row_for_a_bundled_file_fails_until_its_source_has_a_row(self) -> None:
        self.assert_fails(
            (COPY, "enforcement"), f"add a row for {SOURCE} with class enforcement"
        )
        self.assertEqual(self.check((SOURCE, "enforcement")), (0, ""))
        self.assertEqual(
            self.check((COPY, "enforcement"), (SOURCE, "enforcement")), (0, "")
        )

    def test_a_source_with_a_weaker_class_does_not_stand_in_for_the_copy(self) -> None:
        copies = "plugins/demo/lib/*.sh"
        for kind, weaker in (("trust", "gate"), ("gate", "enforcement")):
            with self.subTest(kind=kind):
                self.assert_fails((copies, kind), SOURCE, others=((SOURCE, weaker),))
                self.assertEqual(self.check((copies, kind), (SOURCE, kind)), (0, ""))
        self.assertEqual(self.check((copies, "gate"), (SOURCE, "trust")), (0, ""))

    def test_a_row_must_be_a_path_from_the_repository_root(self) -> None:
        for glob in (
            f"./{SOURCE}",
            "lib//key.sh",
            "lib/../lib/key.sh",
            f"/{SOURCE}",
            "./lib/**",
            "lib/",
        ):
            with self.subTest(glob=glob):
                self.assert_fails((glob, "gate"), "git ls-files")
        self.assertEqual(self.check((SOURCE, "gate"), ("lib/**", "gate")), (0, ""))

    def test_a_tracked_copy_does_not_stand_in_for_the_source(self) -> None:
        self.write(COPY, "")
        self.assert_fails((COPY, "trust"), SOURCE)

    def test_a_part_of_a_bundled_file_needs_a_row_too(self) -> None:
        self.write("lib/key-part.sh", "#!/bin/sh\n")
        self.write("scripts/plugin-bundle-parts.txt", f"{SOURCE} lib/key-part.sh\n")
        self.assert_fails(
            ("plugins/demo/lib/key-part.sh", "gate"),
            "is bundled from lib/key-part.sh",
        )
        self.assertEqual(
            self.check(
                ("plugins/demo/lib/key-part.sh", "gate"), ("lib/key-part.sh", "gate")
            ),
            (0, ""),
        )

    def test_a_folder_row_fails_only_while_a_bundled_source_is_unheld(self) -> None:
        folder = ("plugins/demo/**", "gate")
        self.assert_fails(folder, COPY, SOURCE)
        self.assertEqual(self.check(folder, (SOURCE, "gate")), (0, ""))
        self.assertEqual(self.check(("docs/later/**", "gate")), (0, ""))


class ThisRepository(unittest.TestCase):
    def test_every_row_holds(self) -> None:
        proc = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), "--check"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)


if __name__ == "__main__":
    unittest.main()
