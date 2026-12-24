#!/usr/bin/env python3
"""Negative-control suite for check-html-rows.py.

PASS is not believed until the known-bad fixtures fail. The fixtures under
fixtures/html-rows/ are synthetic; cases that need no committed file write a
temp digest instead.

Run: python test_check_html_rows.py
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
GATE = str(HERE / "check-html-rows.py")
FIXTURES = HERE / "fixtures" / "html-rows"
SOURCE = str(FIXTURES / "source.html")


def fixture(name: str) -> str:
    return str(FIXTURES / name)


def run(*args: str):
    return subprocess.run(  # noqa: S603  # trusted local gate script via sys.executable
        [sys.executable, GATE, *args],
        capture_output=True,
        encoding="utf-8",
        check=False,
    )


class TempDigest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def digest(self, text: str) -> str:
        path = Path(self.tmp.name) / "digest.md"
        with path.open("w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        return str(path)


class TestGoodRows(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.proc = run(SOURCE, fixture("good-rows.md"))
        cls.lines = cls.proc.stdout.splitlines()

    def test_exits_zero(self):
        self.assertEqual(self.proc.returncode, 0, self.proc.stdout)

    def test_exact_row(self):
        self.assertIn("EXACT good-rows.md F1 (line 3)", self.lines)

    def test_join_row_counts_declared_truncations(self):
        self.assertIn(
            "JOIN good-rows.md F2 (line 9): 7 line(s), each a text node or "
            "attribute value; 2 declared truncation line(s)",
            self.lines,
        )

    def test_summary(self):
        self.assertEqual(self.lines[-1], "2 F row(s) checked, 0 failure(s)")


class TestFigureSection(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.proc = run(SOURCE, fixture("figure-section.md"))
        cls.lines = cls.proc.stdout.splitlines()

    def test_exits_zero(self):
        self.assertEqual(self.proc.returncode, 0, self.proc.stdout)

    def test_title_subtitle_id_and_control_rows_pass(self):
        for num, line in ((1, 17), (2, 23), (3, 29), (4, 35)):
            self.assertIn(f"EXACT figure-section.md F{num} (line {line})", self.lines)

    def test_only_the_f_rows_are_counted(self):
        self.assertEqual(self.lines[-1], "4 F row(s) checked, 0 failure(s)")


class TestBadRows(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.proc = run(SOURCE, fixture("bad-rows.md"))
        cls.lines = cls.proc.stdout.splitlines()

    def test_exits_one(self):
        self.assertEqual(self.proc.returncode, 1, self.proc.stdout)

    def test_fabricated_join_line_fails(self):
        self.assertIn(
            "FAIL bad-rows.md F1 (line 3): 1 line(s) not a text node or "
            "attribute value, first 'This line is not in source.html'",
            self.lines,
        )

    def test_label_with_no_fence_fails(self):
        self.assertIn(
            "FAIL bad-rows.md F2 (line 10): no fence follows the label", self.lines
        )

    def test_trailing_space_line_fails(self):
        self.assertIn(
            "FAIL bad-rows.md F3 (line 14): 1 line(s) not a text node or "
            "attribute value, first 'Readings taken at dawn '",
            self.lines,
        )

    def test_summary(self):
        self.assertEqual(self.lines[-1], "3 F row(s) checked, 3 failure(s)")


class TestZeroRows(TempDigest):
    def test_zero_f_rows_fails(self):
        proc = run(SOURCE, fixture("zero-rows.md"))
        self.assertEqual(proc.returncode, 1)
        self.assertEqual(proc.stdout, "0 F row(s) checked, 0 failure(s)\n")

    def test_empty_digest_fails(self):
        proc = run(SOURCE, self.digest(""))
        self.assertEqual(proc.returncode, 1)
        self.assertEqual(proc.stdout, "0 F row(s) checked, 0 failure(s)\n")


class TestEmptyPayload(TempDigest):
    def assert_empty_fails(self, body: str):
        proc = run(SOURCE, self.digest(f"**F1.** empty\n\n```text\n{body}```\n"))
        self.assertEqual(proc.returncode, 1, proc.stdout)
        self.assertIn(
            "FAIL digest.md F1 (line 1): fence payload is empty or only truncation marks, not a quote",
            proc.stdout,
        )

    def test_immediately_closed_fence_fails(self):
        self.assert_empty_fails("")

    def test_blank_line_fence_fails(self):
        self.assert_empty_fails("\n")

    def test_ellipsis_only_fence_fails(self):
        self.assert_empty_fails("...\n")


class TestFenceShape(TempDigest):
    def test_shorter_backtick_run_does_not_close_the_fence(self):
        text = "**F1.** quoted fence\n\n````text\nNorth\n```\nNot in the page\n````\n"
        proc = run(SOURCE, self.digest(text))
        self.assertEqual(proc.returncode, 1, proc.stdout)
        self.assertIn("FAIL digest.md F1 (line 1): 2 line(s) not", proc.stdout)

    def test_text_after_the_last_tag_is_read(self):
        source = Path(self.tmp.name) / "tail.html"
        with source.open("w", encoding="utf-8") as fh:
            fh.write("<p>North</p>Q&amp;A fish&chips")
        proc = run(
            str(source), self.digest("**F1.** tail\n\n```\nQ&A fish&chips\n```\n")
        )
        self.assertEqual(proc.returncode, 0, proc.stdout)

    def test_indented_fence_is_no_fence(self):
        text = "**F1.** indented\n\n    ```text\n    North\n    ```\n"
        proc = run(SOURCE, self.digest(text))
        self.assertEqual(proc.returncode, 1)
        self.assertIn(
            "FAIL digest.md F1 (line 1): no fence follows the label", proc.stdout
        )

    def test_c_label_stops_the_fence_search(self):
        text = (
            "**F1.** no fence of its own\n\n**C1.** next row\n\n```text\nNorth\n```\n"
        )
        proc = run(SOURCE, self.digest(text))
        self.assertEqual(proc.returncode, 1)
        self.assertIn(
            "FAIL digest.md F1 (line 1): no fence follows the label", proc.stdout
        )


class TestCliSurface(TempDigest):
    def test_help_exits_zero(self):
        proc = run("--help")
        self.assertEqual(proc.returncode, 0)
        self.assertIn("exit codes:", proc.stdout)
        self.assertEqual(proc.stderr, "")

    def test_missing_digest_is_usage_error(self):
        proc = run(SOURCE)
        self.assertEqual(proc.returncode, 2)
        self.assertEqual(proc.stdout, "")

    def test_unreadable_source_exits_two_without_traceback(self):
        proc = run(str(Path(self.tmp.name) / "absent.html"), fixture("good-rows.md"))
        self.assertEqual(proc.returncode, 2)
        self.assertIn("cannot read", proc.stderr)
        self.assertNotIn("Traceback", proc.stderr)

    def test_unreadable_digest_exits_two_without_traceback(self):
        proc = run(SOURCE, str(Path(self.tmp.name) / "absent.md"))
        self.assertEqual(proc.returncode, 2)
        self.assertIn("cannot read", proc.stderr)
        self.assertNotIn("Traceback", proc.stderr)

    def test_non_utf8_digest_exits_two(self):
        path = Path(self.tmp.name) / "latin1.md"
        with path.open("wb") as fh:
            fh.write(b"**F1.** na\xefve\n")
        proc = run(SOURCE, str(path))
        self.assertEqual(proc.returncode, 2)
        self.assertNotIn("Traceback", proc.stderr)


if __name__ == "__main__":
    unittest.main()
