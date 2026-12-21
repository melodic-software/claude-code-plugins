#!/usr/bin/env python3

from __future__ import annotations

import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
SCRIPT = SCRIPT_DIR / "pathglob.py"

_spec = importlib.util.spec_from_file_location("pathglob", SCRIPT)
assert _spec is not None and _spec.loader is not None
pathglob = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(pathglob)


def run(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(  # noqa: S603 - invoking local script under test
        [sys.executable, str(SCRIPT), *args],
        capture_output=True,
        text=True,
        check=False,
    )


class RootRelativeTests(unittest.TestCase):
    def test_a_cwd_relative_path_is_rebased_onto_the_root(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            lib = root / "lib"
            lib.mkdir()
            before = Path.cwd()
            os.chdir(lib)
            try:
                self.assertEqual(
                    pathglob.root_relative("../plugins/a/x.sh", str(root)),
                    "plugins/a/x.sh",
                )
                self.assertEqual(pathglob.root_relative("x.sh", str(root)), "lib/x.sh")
                self.assertEqual(
                    pathglob.root_relative(str(root / "y.sh"), str(root)), "y.sh"
                )
            finally:
                os.chdir(before)

    def test_without_a_root_the_path_is_only_normalized(self) -> None:
        self.assertEqual(pathglob.root_relative("./a\\b.sh", ""), "a/b.sh")


class TranslateTests(unittest.TestCase):
    def test_bare_extension_matches_at_any_depth(self) -> None:
        self.assertTrue(pathglob.matches("*.sh", "a/b/c.sh"))
        self.assertTrue(pathglob.matches("*.sh", "c.sh"))
        self.assertFalse(pathglob.matches("*.sh", "a/b/c.bash"))

    def test_star_never_crosses_a_separator(self) -> None:
        self.assertTrue(pathglob.matches("src/*.ts", "src/a.ts"))
        self.assertFalse(pathglob.matches("src/*.ts", "src/sub/a.ts"))

    def test_double_star_matches_zero_or_more_segments(self) -> None:
        self.assertTrue(pathglob.matches("src/**/*.ts", "src/a.ts"))
        self.assertTrue(pathglob.matches("src/**/*.ts", "src/x/y/a.ts"))
        self.assertFalse(pathglob.matches("src/**/*.ts", "lib/a.ts"))
        self.assertTrue(pathglob.matches("**/vendor/**", "a/vendor/b/c.py"))
        self.assertTrue(pathglob.matches("**/*.sh", "deep/nested/x.sh"))

    def test_anchored_pattern_stays_at_the_root(self) -> None:
        self.assertTrue(pathglob.matches("/scripts/*.py", "scripts/a.py"))
        self.assertFalse(pathglob.matches("/scripts/*.py", "x/scripts/a.py"))

    def test_question_mark_and_classes(self) -> None:
        self.assertTrue(pathglob.matches("a?.go", "ab.go"))
        self.assertFalse(pathglob.matches("a?.go", "abc.go"))
        self.assertTrue(pathglob.matches("*.[ch]", "x/y.c"))
        self.assertFalse(pathglob.matches("*.[!ch]", "x/y.c"))

    def test_windows_separators_and_dot_slash_are_normalized(self) -> None:
        self.assertTrue(pathglob.matches("src/**/*.ts", "src\\a\\b.ts"))
        self.assertTrue(pathglob.matches("src/*.ts", "./src/a.ts"))


class CommandLineTests(unittest.TestCase):
    def test_prints_matching_paths_in_order(self) -> None:
        result = run("*.py", "a.py", "b.sh", "c/d.py")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), ["a.py", "c/d.py"])

    def test_any_mode_exit_codes(self) -> None:
        self.assertEqual(run("--any", "*.py", "a.py", "b.sh").returncode, 0)
        self.assertEqual(run("--any", "*.py", "b.sh").returncode, 1)

    def test_usage_error(self) -> None:
        result = run("*.py")
        self.assertEqual(result.returncode, 2)
        self.assertIn("usage", result.stderr)

    def test_a_trailing_slash_excludes_the_directory_contents(self) -> None:
        result = run(
            "vendor/", "vendor/a.py", "vendor/sub/b.py", "vendor", "vendorish/c.py"
        )
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), ["vendor/a.py", "vendor/sub/b.py"])

    def test_without_a_trailing_slash_a_bare_segment_still_matches_by_basename(
        self,
    ) -> None:
        result = run("vendor", "vendor", "a/vendor", "vendor/a.py")
        self.assertEqual(result.stdout.splitlines(), ["vendor", "a/vendor"])

    def test_an_unusable_glob_is_a_named_error_not_a_traceback(self) -> None:
        result = run("[z-a]", "a.py")
        self.assertEqual(result.returncode, 2)
        self.assertIn("[z-a]", result.stderr)
        self.assertIn("not a usable glob", result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        self.assertEqual(result.stdout, "")

    def test_exclude_from_batches_multiple_globs_in_one_call(self) -> None:
        import json
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            patterns = root / "patterns.txt"
            patterns.write_text(
                "**/vendor/**\n*.min.js\n**/empty/**\n", encoding="utf-8"
            )
            scope_map = root / "scope.tsv"
            scope_map.write_text(
                "src/a.py\t../src/a.py\n"
                "pkg/vendor/x.py\t../pkg/vendor/x.py\n"
                "web/app.min.js\t../web/app.min.js\n"
                "pkg/vendor/lib.min.js\t../pkg/vendor/lib.min.js\n",
                encoding="utf-8",
            )
            kept = root / "kept.txt"
            counts = root / "counts.json"
            result = run(
                "--exclude-from",
                str(patterns),
                "--paths-from",
                str(scope_map),
                "--kept-out",
                str(kept),
                "--counts-out",
                str(counts),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(
                kept.read_text(encoding="utf-8").splitlines(), ["../src/a.py"]
            )
            data = json.loads(counts.read_text(encoding="utf-8"))
            self.assertEqual(data["excluded"], 3)
            self.assertEqual(
                data["rows"],
                [
                    {"pattern": "**/vendor/**", "files": 2},
                    {"pattern": "*.min.js", "files": 2},
                ],
            )

    def test_exclude_from_normalizes_dot_and_parent_segments_at_root(self) -> None:
        import json
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            patterns = root / "patterns.txt"
            patterns.write_text("generated/**\n", encoding="utf-8")
            paths = root / "paths.txt"
            paths.write_text("src/../generated/a.py\nsrc/./ok.py\n", encoding="utf-8")
            kept = root / "kept.txt"
            counts = root / "counts.json"
            result = run(
                "--exclude-from",
                str(patterns),
                "--paths-from",
                str(paths),
                "--kept-out",
                str(kept),
                "--counts-out",
                str(counts),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(
                kept.read_text(encoding="utf-8").splitlines(), ["src/./ok.py"]
            )
            data = json.loads(counts.read_text(encoding="utf-8"))
            self.assertEqual(data["excluded"], 1)


if __name__ == "__main__":
    unittest.main()
