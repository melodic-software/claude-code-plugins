# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/surface/schema/*.schema.json plugins/planning/shared/schema/*.schema.json
# test-scope: plugins/planning/scripts/check-open-questions.sh plugins/planning/scripts/lib/check-sweep.sh
"""Ledger, plan and page file writes when another process holds the target or the write fails."""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import stat
import sys
import tempfile
import unittest
from collections.abc import Callable, Generator
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import interview_server  # noqa: E402
import round_ledger  # noqa: E402
import round_store  # noqa: E402

LEDGER = (
    "# Interview ledger\n\n## Open-question register\n\n"
    "- Q1 | open | round 1 | Question Q1? |\n\n## Notes\n\nkept as written\n"
)
PLAN = "# Plan\n\n## Brief\n\n- a stale Brief\n\n## Plan\n\n1. First step.\n"
QUESTION = {
    "id": "Q2",
    "short": "Second",
    "title": "Question Q2?",
    "round": 2,
    "recommendation": "Yes.",
    "alternatives": [{"key": "a", "text": "No"}, {"key": "b", "text": "Later"}],
}


@contextlib.contextmanager
def held_open(target: Path, refusals: int) -> Generator[list[str], None, None]:
    """Refuse the first `refusals` replaces of target, as Windows does while a reader holds it.

    Yields the temp file name each attempt used.
    """
    real = Path.replace
    sources: list[str] = []

    def replace(self: Path, dest: str | Path) -> Path:
        if Path(dest) != target:
            return real(self, dest)
        sources.append(self.name)
        if len(sources) <= refusals:
            raise PermissionError(13, "held open by a reader", str(dest))
        return real(self, dest)

    with mock.patch.object(Path, "replace", replace), mock.patch("time.sleep"):
        yield sources


class WriteCase(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory(prefix="iv-replace-")
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name) / "data"
        self.docs = Path(tmp.name) / "docs"
        self.dir.mkdir()
        self.docs.mkdir()
        (self.dir / "questions.json").write_text(
            json.dumps({"questions": [QUESTION]}), encoding="utf-8"
        )
        self.ledger = self.docs / "interview-checklist.md"
        self.plan = self.docs / "PLAN.md"

    def put(self, path: Path, text: str) -> bytes:
        path.write_bytes(text.encode("utf-8"))
        return path.read_bytes()

    def docs_files(self) -> list[str]:
        return sorted(p.name for p in self.docs.iterdir())

    def sync(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            round_ledger.cmd_sync_ledger(
                self.dir, argparse.Namespace(ledger=str(self.ledger))
            )

    def merge(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            round_ledger.cmd_export(
                self.dir,
                argparse.Namespace(what="brief", ledger=None, into=str(self.plan)),
            )

    def edit(self) -> None:
        def reword(text: str, _where: str) -> str:
            return text.replace("kept as written", "reworded")

        with contextlib.redirect_stdout(io.StringIO()):
            round_ledger.edit_ledger(
                argparse.Namespace(ledger=str(self.ledger), qid="Q1"), reword
            )


class TestTargetHeldByAReader(WriteCase):
    def test_a_ledger_sync_succeeds_after_refused_replaces(self) -> None:
        self.put(self.ledger, LEDGER)
        with held_open(self.ledger, refusals=3) as sources:
            self.sync()
        self.assertEqual(len(sources), 4)
        self.assertIn(
            "- Q2 | open | round 2 | Question Q2? |",
            self.ledger.read_text(encoding="utf-8").splitlines(),
        )
        self.assertEqual(self.docs_files(), [self.ledger.name])

    def test_a_ledger_edit_succeeds_after_refused_replaces(self) -> None:
        self.put(self.ledger, LEDGER)
        with held_open(self.ledger, refusals=3):
            self.edit()
        self.assertIn("reworded", self.ledger.read_text(encoding="utf-8"))

    def test_a_brief_merge_succeeds_after_refused_replaces(self) -> None:
        self.put(self.plan, PLAN)
        with held_open(self.plan, refusals=3):
            self.merge()
        self.assertIn("### TLDR", self.plan.read_text(encoding="utf-8"))
        self.assertEqual(self.docs_files(), [self.plan.name])


class TestReplaceThatNeverSucceeds(WriteCase):
    def assert_untouched(self, path: Path, write: Callable[[], None]) -> None:
        before = path.read_bytes()
        kept = self.docs_files()
        with (
            held_open(path, refusals=sys.maxsize),
            self.assertRaisesRegex(OSError, "could not replace"),
        ):
            write()
        self.assertEqual(path.read_bytes(), before)
        left = [n for n in self.docs_files() if not n.endswith(".bak")]
        self.assertEqual(left, kept)

    def test_a_ledger_sync_leaves_the_ledger_and_no_temp_file(self) -> None:
        self.put(self.ledger, LEDGER)
        self.assert_untouched(self.ledger, self.sync)

    def test_a_ledger_edit_leaves_the_ledger_and_no_temp_file(self) -> None:
        self.put(self.ledger, LEDGER)
        self.assert_untouched(self.ledger, self.edit)

    def test_a_brief_merge_leaves_the_plan_and_no_temp_file(self) -> None:
        self.put(self.plan, PLAN)
        self.assert_untouched(self.plan, self.merge)

    def test_text_that_cannot_be_encoded_leaves_no_temp_file(self) -> None:
        before = self.put(self.ledger, LEDGER)
        with self.assertRaises(UnicodeEncodeError):
            round_store.replace_text(self.ledger, "\ud800")
        self.assertEqual(self.ledger.read_bytes(), before)
        self.assertEqual(self.docs_files(), [self.ledger.name])


class TestWrittenFile(WriteCase):
    def test_each_write_uses_its_own_temp_file_in_the_target_folder(self) -> None:
        self.put(self.ledger, LEDGER)
        with held_open(self.ledger, refusals=0) as sources:
            self.sync()
            self.sync()
        self.assertEqual(len(set(sources)), 2, sources)

    def test_a_ledger_sync_keeps_the_line_endings(self) -> None:
        for name, nl in (("lf", "\n"), ("crlf", "\r\n")):
            with self.subTest(name):
                self.put(self.ledger, LEDGER.replace("\n", nl))
                self.sync()
                raw = self.ledger.read_bytes()
                self.assertEqual(raw.count(b"\n"), raw.count(nl.encode()))
                self.assertIn(("kept as written" + nl).encode(), raw)

    def test_a_brief_merge_keeps_the_line_endings(self) -> None:
        for name, nl in (("lf", "\n"), ("crlf", "\r\n")):
            with self.subTest(name):
                self.put(self.plan, PLAN.replace("\n", nl))
                self.merge()
                raw = self.plan.read_bytes()
                self.assertEqual(raw.count(b"\n"), raw.count(nl.encode()))
                self.assertTrue(raw.endswith(("1. First step." + nl).encode()), raw)

    def test_mixed_line_endings_are_written_as_given(self) -> None:
        text = "one\r\ntwo\nthree\rfour"
        self.put(self.ledger, LEDGER)
        round_store.replace_text(self.ledger, text)
        self.assertEqual(self.ledger.read_bytes(), text.encode())

    @unittest.skipUnless(os.name == "posix", "POSIX file modes")
    def test_documents_follow_the_umask_and_page_files_stay_private(self) -> None:
        self.put(self.ledger, LEDGER)
        old = os.umask(0o022)
        try:
            self.sync()
        finally:
            os.umask(old)
        self.assertEqual(stat.S_IMODE(self.ledger.stat().st_mode), 0o644)
        page = self.dir / "questions.json"
        self.assertEqual(stat.S_IMODE(page.stat().st_mode), 0o600)

    def test_page_json_is_indented_utf8_with_lf_endings(self) -> None:
        path = self.dir / "responses.json"
        interview_server.save_json(path, {"text": "\u00e9t\u00e9\nnext"})
        self.assertEqual(
            path.read_bytes(), '{\n  "text": "\u00e9t\u00e9\\nnext"\n}\n'.encode()
        )


if __name__ == "__main__":
    unittest.main()
