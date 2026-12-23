#!/usr/bin/env python3

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

for _leaked_git_var in (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_COMMON_DIR",
    "GIT_PREFIX",
    "GIT_OBJECT_DIRECTORY",
    "GIT_CONFIG",
):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

GATE = Path(__file__).resolve().parent / "check-line-citations.py"
TEN_LINES = "".join(f"line {n}\n" for n in range(1, 11))
RATCHET_BASELINE = "scripts/line-citation-baseline.txt"
RATCHET_EXEMPT = "scripts/line-citation-exempt.txt"


def run_gate(citing: str, citing_path: str = "notes/guide.md", extra=None):
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "scripts").mkdir()
        shutil.copy(GATE, root / "scripts" / GATE.name)
        (root / "src").mkdir()
        (root / "src" / "ten.py").write_text(TEN_LINES)
        for rel, body in (extra or {}).items():
            (root / rel).parent.mkdir(parents=True, exist_ok=True)
            (root / rel).write_text(body)
        doc = root / citing_path
        doc.parent.mkdir(parents=True, exist_ok=True)
        doc.write_text(citing)
        git = shutil.which("git")
        assert git is not None
        subprocess.run([git, "init", "-q"], cwd=root, check=True)  # noqa: S603  # temp test repo git init
        subprocess.run([git, "add", "-A"], cwd=root, check=True)  # noqa: S603  # temp test repo git add
        result = subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
            [sys.executable, str(root / "scripts" / GATE.name)],
            cwd=root,
            capture_output=True,
            text=True,
        )
        return result.returncode, result.stdout


class Fires(unittest.TestCase):
    def assert_fires(self, citing: str, citing_path: str = "notes/guide.md"):
        code, out = run_gate(citing, citing_path)
        self.assertEqual(code, 1, out)
        self.assertIn("has 10 lines", out)

    def test_line_past_end(self):
        self.assert_fires("See `src/ten.py:11` for the loop.\n")

    def test_range_end_past_end(self):
        self.assert_fires("See src/ten.py:8-12 for the loop.\n")

    def test_later_item_of_a_list_past_end(self):
        self.assert_fires("See `src/ten.py:2-3,9-40`.\n")

    def test_eval_file_outside_samples(self):
        self.assert_fires("`src/ten.py:99`\n", "plugins/x/evals/cases/one.md")

    def test_path_relative_to_citing_file(self):
        self.assert_fires("See `../ten.py:99`.\n", "src/docs/guide.md")

    def test_past_end_of_every_candidate_names_the_longest(self):
        code, out = run_gate(
            "See `ten.py:11`.\n", extra={"ten.py": "a\nb\n", "notes/ten.py": TEN_LINES}
        )
        self.assertEqual(code, 1, out)
        self.assertIn("but notes/ten.py has 10 lines", out)

    def test_sentence_end_punctuation(self):
        self.assert_fires("The loop is at src/ten.py:11.\n")


class StaysQuiet(unittest.TestCase):
    def assert_quiet(
        self, citing: str, citing_path: str = "notes/guide.md", extra=None
    ):
        code, out = run_gate(citing, citing_path, extra)
        self.assertEqual(code, 0, out)

    def test_valid_line_and_range(self):
        self.assert_quiet("See `src/ten.py:10` and src/ten.py:1-10.\n")

    def test_nonexistent_path(self):
        self.assert_quiet("See `src/gone.py:500` and `ten.py:500`.\n")

    def test_url_with_port(self):
        self.assert_quiet(
            "Open http://localhost:8080/src/ten.py:99 or localhost:8080.\n"
        )

    def test_external_repo_citation(self):
        self.assert_quiet("See melodic-software/standards:src/ten.py:99.\n")

    def test_time_of_day(self):
        self.assert_quiet("The run starts at 10:30 and ends at 11:45-12:00.\n")

    def test_line_and_column(self):
        self.assert_quiet("Reported at src/ten.py:99:4 by the linter.\n")

    def test_fenced_example(self):
        self.assert_quiet("```text\n| 1 | src/ten.py:42 | sample row |\n```\n")

    def test_fence_in_block_quote_or_list_item(self):
        self.assert_quiet("> ```text\n> src/ten.py:42\n> ```\n")
        self.assert_quiet("- ```text\n  src/ten.py:42\n  ```\n")

    def test_point_in_time_record(self):
        held = {RATCHET_BASELINE: "docs/upstream/cut.md 1\ndocs/upstream/x.md 1\n"}
        self.assert_quiet(
            "Cut `src/ten.py:13-30`.\n",
            "docs/upstream/cut.md",
            {**held, "docs/upstream/x.md": "`src/ten.py:1`\n"},
        )
        self.assert_quiet("- Fixed `src/ten.py:99`.\n", "plugins/x/CHANGELOG.md")
        self.assert_quiet(
            "Cut `src/ten.py:99`.\n",
            "docs/upstream/x.md",
            {**held, "docs/upstream/cut.md": "`src/ten.py:1`\n"},
        )
        self.assert_quiet("- Fixed `src/ten.py:99`.\n", ".changes/testing/x.md")

    def test_recorded_eval_sample(self):
        self.assert_quiet(
            "| Load | `src/ten.py:1-40` |\n",
            "plugins/x/evals/labels/T4/samples/run1.md",
        )

    def test_line_inside_the_longer_of_two_candidates(self):
        code, out = run_gate(
            "See `ten.py:9`.\n", extra={"ten.py": "a\nb\n", "notes/ten.py": TEN_LINES}
        )
        self.assertEqual(code, 0, out)

    def test_citation_after_a_closed_fence_still_fires(self):
        code, out = run_gate("```\nsrc/ten.py:99\n```\n\nSee `src/ten.py:99`.\n")
        self.assertEqual(code, 1, out)
        self.assertIn("notes/guide.md:5:", out)


class Ratchet(unittest.TestCase):
    THREE = (
        "See plugins/x/SKILL.md:277 first.\n"
        "Then `implement/SKILL.md:12-14` and lib/foo.sh:3,9.\n"
        "The hint `:42` names a line.\n"
    )

    CITED = dict.fromkeys(
        (
            "plugins/x/SKILL.md",
            "plugins/x/ref.md",
            "plugins/y/ref.md",
            "plugins/implementation/skills/implement/SKILL.md",
            "plugins/a/dup/SKILL.md",
            "plugins/b/dup/SKILL.md",
            "lib/foo.sh",
        ),
        "x\n" * 300,
    )

    def gate(self, doc: str, extra=None, path: str = "docs/a.md"):
        return run_gate(doc, path, {**self.CITED, **(extra or {})})

    def test_made_up_example_paths_are_not_counted(self):
        code, out = self.gate(
            "Format: `/cite src/retry.ts:12`, `docs/b.md:12`, `.github/workflows/ci.yml:42`.\n"
        )
        self.assertEqual(code, 0, out)

    def test_hint_counts_only_when_its_path_resolves(self):
        code, out = self.gate(
            "The course's `emil-ask-lapse/AGENTS.md` says so at `:126`.\n"
        )
        self.assertEqual(code, 0, out)
        code, out = self.gate("Our `lib/foo.sh` says so at `:126`.\n")
        self.assertEqual(code, 1, out)
        self.assertIn("docs/a.md:1: bare line citation ``:126``", out)

    def test_unique_suffix_counts_and_ambiguous_suffix_does_not(self):
        code, out = self.gate("See `implement/SKILL.md:12`.\n")
        self.assertEqual(code, 1, out)
        self.assertIn("docs/a.md: 1 line(s) carry a bare line citation", out)
        code, out = self.gate("See `dup/SKILL.md:3`.\n")
        self.assertEqual(code, 0, out)

    def test_short_path_resolves_beside_a_file_the_doc_cited(self):
        code, out = self.gate("See `ref.md:3`.\n")
        self.assertEqual(code, 0, out)
        code, out = self.gate("See plugins/x/SKILL.md:1.\nThen `ref.md:3`.\n")
        self.assertEqual(code, 1, out)
        self.assertIn("docs/a.md:2: bare line citation `ref.md:3`", out)

    def test_file_with_no_row_fails_per_line(self):
        code, out = self.gate(self.THREE)
        self.assertEqual(code, 1, out)
        self.assertIn("docs/a.md:1: bare line citation `plugins/x/SKILL.md:277`", out)
        self.assertIn("docs/a.md:2: bare line citation `implement/SKILL.md:12-14`", out)
        self.assertIn("docs/a.md:3: bare line citation ``:42``", out)
        self.assertIn(
            "docs/a.md: 3 line(s) carry a bare line citation, over its ceiling of 0",
            out,
        )

    def test_rise_above_row_fails(self):
        code, out = self.gate(self.THREE, {RATCHET_BASELINE: "docs/a.md 2\n"})
        self.assertEqual(code, 1, out)
        self.assertIn(
            "docs/a.md: 3 line(s) carry a bare line citation, over its ceiling of 2",
            out,
        )

    def test_count_equal_to_row_passes(self):
        code, out = self.gate(self.THREE, {RATCHET_BASELINE: "docs/a.md 3\n"})
        self.assertEqual(code, 0, out)

    def test_drop_without_lowering_the_row_fails(self):
        code, out = self.gate(self.THREE, {RATCHET_BASELINE: "docs/a.md 4\n"})
        self.assertEqual(code, 1, out)
        self.assertIn(
            "stale row for docs/a.md: 3 line(s) carry a bare line citation, not 4; lower the row to 3",
            out,
        )

    def test_row_for_a_gone_file_fails(self):
        code, out = self.gate("No citation.\n", {RATCHET_BASELINE: "docs/gone.md 2\n"})
        self.assertEqual(code, 1, out)
        self.assertIn("stale row for docs/gone.md", out)
        self.assertIn("remove the row", out)

    def test_malformed_row_fails(self):
        code, out = self.gate("No citation.\n", {RATCHET_BASELINE: "docs/a.md zero\n"})
        self.assertEqual(code, 1, out)
        self.assertIn("malformed row", out)

    def test_url_permalink_is_not_counted(self):
        code, out = self.gate(
            "[pin](https://github.com/o/r/blob/0123abc/lib/foo.sh#L3) and "
            "https://host.example/x.md:12 and <https://host.example/view?file=y.md:7>.\n"
        )
        self.assertEqual(code, 0, out)

    def test_plain_view_markdown_permalink_is_not_counted(self):
        code, out = self.gate(
            "[`plugins/x/SKILL.md`](https://github.com/o/r/blob/0123abc/plugins/x/SKILL.md?plain=1#L12)"
            " and https://github.com/o/r/blob/0123abc/plugins/x/ref.md?plain=1#L3-L5.\n"
        )
        self.assertEqual(code, 0, out)

    def test_fenced_sample_is_not_counted(self):
        code, out = self.gate("```text\nsrc/app.cs:42: warning\n```\n")
        self.assertEqual(code, 0, out)

    def test_exempt_path_is_not_counted(self):
        exempt = {RATCHET_EXEMPT: "docs/audits/**  # owner-keep: dated snapshot\n"}
        code, out = self.gate(self.THREE, exempt, "docs/audits/one.md")
        self.assertEqual(code, 0, out)
        code, out = self.gate(
            self.THREE, {**exempt, "docs/audits/two.md": "x\n"}, "docs/b.md"
        )
        self.assertEqual(code, 1, out)
        self.assertIn("docs/b.md: 3 line(s)", out)

    def test_exempt_entry_needs_a_reason_and_a_match(self):
        code, out = self.gate("No citation.\n", {RATCHET_EXEMPT: "docs/audits/**\n"})
        self.assertEqual(code, 1, out)
        self.assertIn("malformed entry", out)
        code, out = self.gate(
            "No citation.\n", {RATCHET_EXEMPT: "docs/gone/**  # owner-keep: x\n"}
        )
        self.assertEqual(code, 1, out)
        self.assertIn("stale entry docs/gone/**", out)

    def test_outside_docs_is_not_counted(self):
        code, out = self.gate(self.THREE, path="plugins/x/README.md")
        self.assertEqual(code, 0, out)


if __name__ == "__main__":
    unittest.main()
