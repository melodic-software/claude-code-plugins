# test-scope: plugins/code-tidying/git-hooks/fixtures/*.sh.txt plugins/code-tidying/.claude-plugin/plugin.json
from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "comment-lint.py"
_spec = importlib.util.spec_from_file_location("comment_lint", SCRIPT)
lint = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(lint)
lint._CENSUS._ShellComments.STRICT = True

MESSAGE = (
    "comment outside the {} posture: delete it, move the reason into the code or the commit "
    "message, or link the outside constraint; /code-tidying:remove-comments fixes it"
)
SHA = "3d3c42e5aac5ba805825da76410c181273ba90b1"

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ["GIT_CONFIG_GLOBAL"] = os.devnull
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
HOOK_DIFF = (
    "--no-color",
    "--no-ext-diff",
    "-U0",
    "--text",
    "--diff-filter=ACMR",
    "--src-prefix=a/",
    "--dst-prefix=b/",
    "--inter-hunk-context=0",
)


def flagged(path, text, posture="necessary", added=None, allow=()):
    lines = text.count("\n") + 1
    got = lint.findings(path, text, added or [(1, lines)], posture, list(allow))
    return [int(f.split(":")[1]) for f in got]


class FindingLine(unittest.TestCase):
    def test_necessary_line_is_the_design_text(self):
        got = lint.findings("src/a.sh", "x=1\n# a note\n", [(1, 2)], "necessary", [])
        self.assertEqual(got, ["src/a.sh:2: " + MESSAGE.format("necessary")])

    def test_none_line_names_none(self):
        got = lint.findings("a.py", "x = 1  # a note\n", [(1, 1)], "none", [])
        self.assertEqual(got, ["a.py:1: " + MESSAGE.format("none")])

    def test_no_lexer_returns_none(self):
        self.assertIsNone(
            lint.findings("a.zzzunknown", "# x\n", [(1, 1)], "necessary", [])
        )


class GitDiff:
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        self.git("init", "-q")
        self.git("config", "user.name", "t")
        self.git("config", "user.email", "t@example.invalid")

    def git(self, *args):
        return subprocess.run(
            ["git", "-C", str(self.repo), *args], check=True, capture_output=True
        ).stdout

    def commit(self, files):
        for name, text in files.items():
            (self.repo / name).write_text(text, encoding="utf-8")
        self.git("add", "-A")
        self.git("commit", "-q", "--no-verify", "-m", "c")
        return self.git("rev-parse", "HEAD").decode().strip()

    def staged(self, base, new):
        self.commit(base)
        for name, text in new.items():
            (self.repo / name).write_text(text, encoding="utf-8")
        self.git("add", "-A")
        return self.git(
            "-c", "core.quotePath=false", "diff", "--cached", *HOOK_DIFF, "--"
        )

    def pushed(self, *ranges):
        return b"".join(
            self.git("-c", "core.quotePath=false", "diff", old, new, *HOOK_DIFF, "--")
            for old, new in ranges
        )

    def hunks(self, diff):
        p = self.repo / ".git" / "hook.diff"
        p.write_bytes(diff)
        return lint._hunks(p)

    def lint(self, path, text, hunks):
        got = lint.findings(
            path, text, [(1, text.count("\n"))], "necessary", [], hunks=hunks
        )
        return [int(f.split(":")[1]) for f in got]


class UnchangedTrailingComment(GitDiff, unittest.TestCase):
    def test_diff_hunks_keep_removed_lines(self):
        diff = self.staged(
            {"a.js": "f\nx=1;  // why\n+++ b/z\n"}, {"a.js": "f\nx = 1; // why\n"}
        )
        self.assertEqual(
            self.hunks(diff)["a.js"], [(2, ["x=1;  // why", "+++ b/z"], 2, 1)]
        )

    def test_quoted_path_hunk_content_is_never_a_header(self):
        quoted = 'q"é.py'
        diff = self.staged(
            {"a.py": "x=1\n", quoted: "x\n"}, {"a.py": "x = 1\n", quoted: "++ b/a.py\n"}
        )
        self.assertIn(
            b'+++ "b/q\\"',
            diff,
            "control: git quotes the header of a name holding a double quote",
        )
        self.assertEqual(self.hunks(diff), {"a.py": [(1, ["x=1"], 1, 1)]})

    def test_path_with_a_space_keys_its_hunks_by_name(self):
        diff = self.staged({"a b.py": "x=1  # why\n"}, {"a b.py": "x = 1  # why\n"})
        self.assertEqual(self.hunks(diff), {"a b.py": [(1, ["x=1  # why"], 1, 1)]})

    def test_slash_comment_unchanged_behind_respaced_code_passes(self):
        text = "let x = 1; // why\nlet y = 2; // new\n"
        diff = self.staged({"a.js": "let x=1;  // why\nlet y=2;\n"}, {"a.js": text})
        self.assertEqual(self.lint("a.js", text, self.hunks(diff)["a.js"]), [2])

    def test_path_in_two_pushed_ranges_pairs_nothing(self):
        base = self.commit({"a.py": "x=1  # why\n"})
        one = self.commit({"a.py": "x = 1  # why\n"})
        self.git("checkout", "-q", "-b", "other", base)
        two = self.commit({"a.py": "x  =  1  # why\n"})
        hunks = self.hunks(self.pushed((base, one), (base, two)))["a.py"]
        self.assertIsNone(hunks)
        self.assertEqual(self.lint("a.py", "x = 1  # why\n", hunks), [1])

    def test_diff_of_another_text_pairs_nothing(self):
        head = "a = 0\nb = 0\nc = 0\nd = 0\n"
        diff = self.staged(
            {"a.py": head + "x=1  # why\n"}, {"a.py": head + "x = 1  # why\n"}
        )
        hunks = self.hunks(diff)["a.py"]
        self.assertEqual(
            self.lint("a.py", head + "x = 1  # why\n", hunks),
            [],
            "control: the diff pairs its own text",
        )
        self.assertEqual(self.lint("a.py", "x = 1  # why\n", hunks), [1])


class RewordedComment(GitDiff, unittest.TestCase):
    BASE = "x = 1\n# The step runs even after a failure\n# so the verdict is still read.\ny = 2\n"

    def check(self, new, base=BASE):
        hunks = self.hunks(self.staged({"a.py": base}, {"a.py": new}))["a.py"]
        added = [(c, c + d - 1) for _, _, c, d in hunks if d]

        def judged(pairing):
            got = lint.findings("a.py", new, added, "necessary", [], hunks=pairing)
            return [int(f.split(":")[1]) for f in got]

        self.unpaired = judged(None)
        return judged(hunks)

    def test_multi_line_reword_passes(self):
        new = "x = 1\n# The step runs unless the run was cancelled\n# so chunk 1's verdict is read.\ny = 2\n"
        self.assertEqual(self.check(new), [])
        self.assertEqual(
            self.unpaired, [2, 3], "control: with no diff every added comment is judged"
        )

    def test_reword_of_one_line_in_the_run_passes(self):
        self.assertEqual(self.check(self.BASE.replace("still read", "read anyway")), [])

    def test_reword_that_shortens_the_run_passes(self):
        self.assertEqual(
            self.check("x = 1\n# The step reads the verdict after a failure.\ny = 2\n"),
            [],
        )

    def test_new_prose_comment_fails(self):
        new = "x = 1\n# The step runs even after a failure\n# so the verdict is still read.\n# set up y\ny = 2\n"
        self.assertEqual(self.check(new, "x = 1\ny = 2\n"), [2, 3, 4])

    def test_comment_that_grows_its_run_fails(self):
        new = self.BASE.replace("read.\n", "read.\n# A cancel stops it.\n")
        self.assertEqual(self.check(new), [4])

    def test_reword_that_grows_its_run_fails(self):
        new = "x = 1\n# The step runs unless\n# the run was cancelled,\n# so the verdict is read.\ny = 2\n"
        self.assertEqual(self.check(new), [2, 3, 4])

    def test_hunk_that_splits_a_base_run_and_adds_comment_lines_fails(self):
        base = "# a1\n# a2\n# a3\n# a4\nx = 1\n"
        self.assertEqual(
            self.check("# a1\n# a2\n# a3\nx = 9\n# new 1\n# new 2\ny = 2\n", base),
            [5, 6],
        )

    def test_comment_moved_to_another_hunk_fails(self):
        base = "# a note on x\nx = 1\ny = 2\nz = 3\n"
        self.assertEqual(self.check("x = 1\ny = 2\n# a note on z\nz = 3\n", base), [3])

    def test_comment_replacing_code_fails(self):
        self.assertEqual(self.check("x = 1\n# a note\n", "x = 1\ny = 2\n"), [2])

    def test_one_base_run_split_into_two_fails(self):
        base = "x = 1\n# first half\n# second half\ny = 2\n"
        self.assertEqual(
            self.check("x = 1\n# first part\nz = 3\n# second part\ny = 2\n", base),
            [2, 4],
        )


class AddedLinesOnly(unittest.TestCase):
    def test_comment_on_unchanged_line_never_fails(self):
        self.assertEqual(flagged("a.sh", "# old note\nx=1\n", added=[(2, 2)]), [])

    def test_comment_on_added_line_fails(self):
        self.assertEqual(
            flagged("a.sh", "# old note\n# new note\n", added=[(2, 2)]), [2]
        )


class Shape1ShebangAndCookie(unittest.TestCase):
    def test_shebang_passes(self):
        self.assertEqual(flagged("a.sh", "#!/bin/sh\nx=1\n"), [])

    def test_shebang_shaped_comment_past_line_one_fails(self):
        self.assertEqual(flagged("a.sh", "x=1\ny=2\n#!/bin/sh\n"), [3])

    def test_encoding_cookie_passes(self):
        self.assertEqual(
            flagged("a.py", "#!/usr/bin/env python3\n# -*- coding: utf-8 -*-\nx = 1\n"),
            [],
        )

    def test_cookie_shape_past_line_two_fails(self):
        self.assertEqual(flagged("a.py", "x = 1\ny = 2\n# coding: utf-8\n"), [3])


class Shape2ToolDirective(unittest.TestCase):
    def test_directives_pass(self):
        cases = {
            "a.py": "x = 1  # noqa: E501\ny = 2  # type: ignore[attr-defined]\nz = 3  # pragma: no cover\n",
            "a.sh": "# shellcheck disable=SC2086\nx=$y\n",
            "a.js": "// eslint-disable-next-line no-console\nconsole.log(1);\n// @ts-expect-error\nf();\n",
            "b.py": "# vim: set ts=4 sw=4:\nx = 1\n",
            "a.cs": "// region Helpers\nint x;\n// endregion\n",
            "a.go": "//go:build linux\npackage a\n",
            "c.py": "# fmt: off\nx = 1\n# fmt: on\n",
        }
        for path, text in cases.items():
            with self.subTest(path=path):
                self.assertEqual(flagged(path, text), [])

    def test_plain_comment_fails(self):
        self.assertEqual(flagged("a.sh", "# set up the cache\nx=1\n"), [1])

    def test_actionlint_directives_pass(self):
        workflow = (
            "jobs:\n"
            "  a:\n"
            "    # actionlint:ignore-next-line cache-call-unrestricted -- skipped on issues by this job's if\n"
            "    uses: ./.github/workflows/b.yml\n"
            "  c:\n"
            "    # actionlint-ignore-next-line expression\n"
            "    runs-on: ubuntu-latest\n"
            "    steps:\n"
            "      - run: echo ok # actionlint:ignore expression,shellcheck\n"
            "      - run: echo ok # actionlint-ignore shellcheck\n"
        )
        self.assertEqual(flagged("w.yml", workflow), [])

    def test_comment_naming_actionlint_fails(self):
        workflow = (
            "jobs:\n"
            "  a:\n"
            "    # actionlint reports this, so keep it\n"
            "    runs-on: ubuntu-latest\n"
            "    # actionlint:ignored by hand earlier\n"
            "    steps: []\n"
        )
        self.assertEqual(flagged("w.yml", workflow), [3, 5])


class Shape3License(unittest.TestCase):
    def test_license_run_passes_whole(self):
        text = "# Copyright 2026 Example Ltd.\n# Use of this file is governed by the terms below.\nx=1\n"
        self.assertEqual(flagged("a.sh", text), [])

    def test_spdx_passes(self):
        self.assertEqual(
            flagged("a.js", "// SPDX-License-Identifier: MIT\nlet x;\n"), []
        )

    def test_run_without_cue_fails(self):
        self.assertEqual(
            flagged("a.sh", "# governed by the terms below\n# more\nx=1\n"), [1, 2]
        )


class Shape4Todo(unittest.TestCase):
    def test_todo_with_issue_passes(self):
        self.assertEqual(flagged("a.py", "x = 1  # TODO(#123): drop once fixed\n"), [])

    def test_todo_without_issue_fails(self):
        self.assertEqual(
            flagged("a.py", "x = 1  # TODO: drop this\ny = 2  # TODO(123): x\n"), [1, 2]
        )


class Shape5VersionPin(unittest.TestCase):
    def test_trailing_comment_on_sha_pinned_uses_passes(self):
        text = f"steps:\n  - uses: actions/checkout@{SHA} # v7.0.1\n"
        self.assertEqual(flagged("w.yml", text), [])

    def test_trailing_comment_on_tag_pinned_uses_fails(self):
        self.assertEqual(
            flagged("w.yml", "steps:\n  - uses: actions/checkout@v4 # v4\n"), [2]
        )

    def test_trailing_comment_on_sha_pinned_checkout_ref_passes(self):
        text = f"with:\n  ref: {SHA} # v0.75.0\n"
        self.assertEqual(flagged("w.yml", text), [])

    def test_trailing_comment_on_branch_ref_fails(self):
        self.assertEqual(flagged("w.yml", "with:\n  ref: main # v0.75.0\n"), [2])

    def test_full_line_comment_above_pinned_uses_fails(self):
        text = f"steps:\n  # v7.0.1\n  - uses: actions/checkout@{SHA}\n"
        self.assertEqual(flagged("w.yml", text), [2])


class Shape6IgnoreMarker(unittest.TestCase):
    def test_marker_line_passes(self):
        self.assertEqual(
            flagged("a.sh", "x=1 # keep this wording remove-comments-ignore\n"), []
        )

    def test_same_line_without_marker_fails(self):
        self.assertEqual(flagged("a.sh", "x=1 # keep this wording\n"), [1])


class Shape7DocComment(unittest.TestCase):
    def test_python_docstring_passes(self):
        self.assertEqual(
            flagged("a.py", 'def f():\n    """Return one."""\n    return 1\n'), []
        )

    def test_triple_slash_passes(self):
        self.assertEqual(
            flagged("a.cs", "/// <summary>Adds.</summary>\npublic int Add() => 1;\n"),
            [],
        )

    def test_jsdoc_block_passes(self):
        self.assertEqual(
            flagged(
                "a.js", "/**\n * Adds.\n * @returns {number}\n */\nfunction add() {}\n"
            ),
            [],
        )

    def test_plain_block_comment_fails(self):
        self.assertEqual(
            flagged("a.js", "/*\n * Adds.\n */\nfunction add() {}\n"), [1, 2, 3]
        )

    def test_powershell_help_passes(self):
        text = "function Get-X {\n<#\n.SYNOPSIS\nGets X.\n.PARAMETER Name\nThe name.\n#>\nparam($Name)\n}\n"
        self.assertEqual(flagged("a.ps1", text), [])

    def test_go_doc_on_exported_declaration_passes(self):
        self.assertEqual(
            flagged(
                "a.go",
                "package a\n\n// Foo returns one.\nfunc Foo() int { return 1 }\n",
            ),
            [],
        )

    def test_go_comment_on_unexported_declaration_fails(self):
        self.assertEqual(
            flagged(
                "a.go",
                "package a\n\n// foo returns one.\nfunc foo() int { return 1 }\n",
            ),
            [3],
        )

    def test_script_header_fails(self):
        self.assertEqual(flagged("a.sh", "#!/bin/sh\n# Usage: a.sh <dir>\nx=1\n"), [2])


class Shape8LinkOrRfc(unittest.TestCase):
    def test_url_run_passes_under_necessary(self):
        text = "# The gateway closes idle sockets at 60s,\n# https://example.com/docs/idle\nx=45\n"
        self.assertEqual(flagged("a.sh", text), [])

    def test_rfc_passes_under_necessary(self):
        self.assertEqual(
            flagged("a.py", "x = 1  # header order is fixed by RFC 9110 section 5.3\n"),
            [],
        )

    def test_link_fails_under_none(self):
        self.assertEqual(
            flagged(
                "a.sh", "# see https://example.com/docs/idle\nx=45\n", posture="none"
            ),
            [1],
        )

    def test_unlinked_outside_constraint_note_fails(self):
        self.assertEqual(
            flagged("a.sh", "# The gateway closes idle sockets at 60s\nx=45\n"), [1]
        )

    def test_unlinked_note_passes_with_ignore_marker(self):
        text = "# The gateway closes idle sockets at 60s remove-comments-ignore\nx=45\n"
        self.assertEqual(flagged("a.sh", text), [])

    def test_link_passes_only_its_own_paragraph_of_a_header(self):
        text = (
            "#!/bin/sh\n# Usage: a.sh <dir>\n# Runs the suites.\n#\n"
            "# Timeouts follow https://example.com/docs/idle\n#\n# More narrative.\nx=1\n"
        )
        self.assertEqual(flagged("a.sh", text), [2, 3, 7])

    def test_two_line_link_paragraph_below_narrative_passes(self):
        text = (
            "# narrative\n#\n# The gateway closes idle sockets at 60s,\n"
            "# https://example.com/docs/idle\nx=45\n"
        )
        self.assertEqual(flagged("a.sh", text), [1])

    def test_link_paragraph_over_the_line_budget_fails_whole(self):
        text = "# a\n# b\n# c\n# d\n# https://example.com/docs/idle\nx=45\n"
        self.assertEqual(flagged("a.sh", text), [1, 2, 3, 4, 5])

    def test_line_budget_is_the_class_c_max_lines_value(self):
        five = "# a\n# b\n# c\n# d\n# https://example.com/docs/idle\nx=45\n"
        two = "# The gateway closes idle sockets at 60s,\n# https://example.com/docs/idle\nx=45\n"
        for text, budget, want in ((five, 5, []), (two, 1, [1, 2])):
            with self.subTest(budget=budget):
                got = lint.findings(
                    "a.sh", text, [(1, 6)], "necessary", [], max_lines=budget
                )
                self.assertEqual([int(f.split(":")[1]) for f in got], want)

    def test_punctuation_line_below_a_linked_paragraph_fails(self):
        cases = [
            (
                "a.js",
                "// The gateway closes idle sockets at 60s,\n// https://example.com/docs/idle\n//\n// ----\nconst x = 45;\n",
                [4],
            ),
            (
                "a.lua",
                "-- The gateway closes idle sockets at 60s,\n-- https://example.com/docs/idle\n-- ====\nlocal x = 45\n",
                [3],
            ),
            (
                "a.js",
                "// https://example.com/docs/idle\n// +--+--+\nconst x = 45;\n",
                [2],
            ),
        ]
        for path, text, want in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged(path, text), want)

    def test_lines_passing_by_their_own_shape_take_no_line_budget(self):
        linked = "# Header order is fixed by RFC 9110 section 5.3,\n# so the proxy writes Host first.\n"
        cases = [
            ("a.sh", "#!/bin/sh\n" + linked + "x=1\n"),
            ("a.py", "#!/usr/bin/env python3\n" + linked + "x = 1\n"),
            ("a.py", "# -*- coding: utf-8 -*-\n" + linked + "x = 1\n"),
            ("a.sh", "x=1\n# shellcheck disable=SC2086\n" + linked + "y=1\n"),
        ]
        for path, text in cases:
            with self.subTest(path=path, text=text):
                self.assertEqual(flagged(path, text), [])

    def test_default_line_budget_is_the_userconfig_default(self):
        manifest = json.loads(
            (HERE.parent / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8")
        )
        self.assertEqual(
            lint.CLASS_C_MAX_LINES,
            manifest["userConfig"]["class_c_max_lines"]["default"],
        )


class AdrPointer(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        (self.repo / "docs" / "adr").mkdir(parents=True)
        (self.repo / "docs" / "adr" / "0042-use-postgres.md").write_text("# 42\n")
        (self.repo / "src" / "deep").mkdir(parents=True)

    def lines(self, text, path="src/deep/a.py", posture="necessary"):
        count = text.count("\n") + 1
        got = lint.findings(path, text, [(1, count)], posture, [], self.repo)
        return [int(f.split(":")[1]) for f in got]

    def test_existing_id_passes(self):
        for text in (
            "# ADR-0042\nx = 1\n",
            "# See ADR 42\nx = 1\n",
            "x = 1  # adr0042\n",
        ):
            with self.subTest(text=text):
                self.assertEqual(self.lines(text), [])

    def test_existing_path_passes(self):
        for pointer in (
            "docs/adr/0042-use-postgres.md",
            "See docs/adr/0042",
            "../../docs/adr/0042-use-postgres.md",
        ):
            with self.subTest(pointer=pointer):
                self.assertEqual(self.lines(f"# {pointer}\nx = 1\n"), [])

    def test_block_comment_pointer_passes(self):
        self.assertEqual(self.lines("/* See ADR-0042 */\nint x;\n", path="a.c"), [])

    def test_missing_record_fails(self):
        for text in ("# ADR-0043\nx = 1\n", "# See docs/adr/0043\nx = 1\n"):
            with self.subTest(text=text):
                self.assertEqual(self.lines(text), [1])

    def test_path_outside_the_adr_folder_fails(self):
        (self.repo / "src" / "deep" / "b.py").write_text("")
        self.assertEqual(self.lines("# See src/deep/b.py\nx = 1\n"), [1])

    def test_pointer_with_reason_fails(self):
        self.assertEqual(
            self.lines("# See ADR-0042: Postgres for the primary store\nx = 1\n"), [1]
        )

    def test_pointer_inside_a_longer_comment_fails(self):
        self.assertEqual(
            self.lines("# Postgres holds the primary store.\n# ADR-0042\nx = 1\n"),
            [1, 2],
        )

    def test_pointer_fails_under_none(self):
        self.assertEqual(self.lines("# ADR-0042\nx = 1\n", posture="none"), [1])

    def test_configured_folder_holds_the_records(self):
        (self.repo / "docs" / "decisions").mkdir()
        (self.repo / "docs" / "decisions" / "0007-x.md").write_text("# 7\n")
        text = (
            "# ADR-0007\nx = 1\n# See docs/decisions/0007\ny = 1\n# ADR-0042\nz = 1\n"
        )
        got = lint.findings(
            "a.py", text, [(1, 6)], "necessary", [], self.repo, "docs/decisions"
        )
        self.assertEqual([int(f.split(":")[1]) for f in got], [5])

    def test_folder_outside_the_repository_falls_back_to_the_default(self):
        for adr_dir in ("../elsewhere", "/tmp", "."):
            with self.subTest(adr_dir=adr_dir):
                got = lint.findings(
                    "a.py",
                    "# ADR-0042\nx = 1\n",
                    [(1, 2)],
                    "necessary",
                    [],
                    self.repo,
                    adr_dir,
                )
                self.assertEqual(got, [])

    def test_pointer_fails_without_a_repository(self):
        self.assertEqual(flagged("a.py", "# ADR-0042\nx = 1\n"), [1])


class Shape9FloorRest(unittest.TestCase):
    def test_line_after_ignore_marker_passes(self):
        for marker in ("remove-comments-ignore", "dissolve-comments-ignore"):
            with self.subTest(marker=marker):
                self.assertEqual(
                    flagged("a.sh", f"# {marker}\n# kept wording\nx=1\n"), []
                )

    def test_second_line_after_marker_fails(self):
        self.assertEqual(
            flagged("a.sh", "# remove-comments-ignore\n# kept\n# not kept\n"), [3]
        )

    def test_fixme_with_issue_passes(self):
        self.assertEqual(
            flagged("a.py", "x = 1  # FIXME(#9): wrong rounding\ny = 2  # FIXME: z\n"),
            [2],
        )

    def test_requires_and_signature_block_pass(self):
        text = "#Requires -Version 7\nWrite-Output 1\n# SIG # Begin signature block\n# MIIFAbc\n# SIG # End signature block\n"
        self.assertEqual(flagged("a.ps1", text), [])

    def test_reason_on_line_before_waiver_passes(self):
        text = "# the glob must split here\n# shellcheck disable=SC2086\nls $x\n"
        self.assertEqual(flagged("a.sh", text), [])

    def test_reason_on_waiver_line_passes(self):
        text = 'class A {\n  @SuppressWarnings("unchecked") // safe: the list holds only strings\n  void f() {}\n}\n'
        self.assertEqual(flagged("A.java", text), [])

    def test_reason_two_lines_before_waiver_fails(self):
        text = "# the glob must split here\nx=1\n# shellcheck disable=SC2086\nls $x\n"
        self.assertEqual(flagged("a.sh", text), [1])


EXIT_HEADER = (
    "#!/bin/sh\n"
    "# Exit codes:\n"
    "#   0  the scan ran\n"
    "#   2  a usage error: an unknown flag\n"
    "#      or a missing option value\n"
    "x=1\n"
)


class Shape10ExitCodes(unittest.TestCase):
    def test_header_exit_codes_pass_under_necessary(self):
        self.assertEqual(flagged("a.sh", EXIT_HEADER), [])

    def test_header_without_shebang_passes(self):
        self.assertEqual(flagged("a.sh", "# Exits:\n#   0 ok\n#   2 usage\nx=1\n"), [])

    def test_inline_entries_on_heading_pass(self):
        self.assertEqual(flagged("a.py", "# Exit: 0 judged; 2 usage\nx = 1\n"), [])

    def test_continuation_of_inline_entry_passes(self):
        text = "# Exit 2: the default branch could not be read;\n#         never the working copy.\nx=1\n"
        self.assertEqual(flagged("a.sh", text), [])

    def test_shallow_line_after_inline_entry_fails(self):
        text = "# Exit 2: the default branch could not be read;\n# never the working copy.\nx=1\n"
        self.assertEqual(flagged("a.sh", text), [2])

    def test_rest_of_header_still_fails(self):
        text = "#!/bin/sh\n# Scans a tree.\n# Exit codes:\n#   2  usage\n# The scan never fails.\nx=1\n"
        self.assertEqual(flagged("a.sh", text), [2, 5])

    def test_same_text_after_code_fails(self):
        text = "x=1\n" + EXIT_HEADER.split("\n", 1)[1]
        self.assertEqual(flagged("a.sh", text), [2, 3, 4, 5])

    def test_header_exit_codes_fail_under_none(self):
        self.assertEqual(flagged("a.sh", EXIT_HEADER, posture="none"), [2, 3, 4, 5])


class AllowPatterns(unittest.TestCase):
    def test_allow_pattern_passes_repository_marker(self):
        text = "# silent-skip-ok: output discarded\nx=1\n"
        self.assertEqual(flagged("a.sh", text, allow=["silent-skip-ok:"]), [])

    def test_without_allow_pattern_marker_fails(self):
        self.assertEqual(
            flagged("a.sh", "# silent-skip-ok: output discarded\nx=1\n"), [1]
        )

    def test_allow_pattern_is_extended_regex(self):
        text = "# test-scope: a b\nx=1\n"
        self.assertEqual(flagged("a.sh", text, allow=["^# (test|case)-scope:"]), [])


SCAFFOLD = (
    "#!/usr/bin/env bash\n"
    "set -euo pipefail\n"
    "\n"
    "# Seeds a repository with one planted defect.\n"
    "#\n"
    "# Leaves the defect unstaged.\n"
    'here=$(dirname "$0")\n'
    "# a later note\n"
)


def kept(text, path="a.sh", keep=True):
    got = lint.findings(
        path, text, [(1, text.count("\n") + 1)], "necessary", [], keep_opening=keep
    )
    return [int(f.split(":")[1]) for f in got]


class KeepOpening(unittest.TestCase):
    def test_opening_block_after_shebang_set_and_blank_passes_and_a_later_comment_fails(
        self,
    ):
        self.assertEqual(kept(SCAFFOLD), [8])

    def test_without_the_setting_the_opening_block_fails(self):
        self.assertEqual(kept(SCAFFOLD, keep=False), [4, 5, 6, 8])

    def test_block_without_shebang_passes(self):
        self.assertEqual(kept("# summary\n# more\nx=1\n"), [])

    def test_blank_line_ends_the_block(self):
        self.assertEqual(kept("#!/bin/sh\n# summary\n\n# second paragraph\nx=1\n"), [4])

    def test_set_line_after_the_block_ends_it(self):
        self.assertEqual(kept("# summary\nset -e\n# after set\nx=1\n"), [3])

    def test_code_before_any_comment_keeps_nothing(self):
        self.assertEqual(kept("x=1\n# note\n"), [2])

    def test_trailing_comment_on_the_first_code_line_fails(self):
        self.assertEqual(kept("# summary\nx=1  # note\n"), [2])

    def test_other_set_commands_end_the_skip(self):
        self.assertEqual(kept("set +x\n# summary\nx=1\n"), [2])


class StayQuiet(unittest.TestCase):
    def test_code_the_old_heuristic_misread(self):
        cases = {
            "a.sh": "run --flag value\necho ${#name}\necho 'a # b' \"c # d\"\ncat <<EOF\n# heredoc body\nEOF\n",
            "a.c": "#include <stdio.h>\nint x;\n",
            "a.yml": "url: http://x.example/a#frag\nname: 'a # b'\n",
            "a.py": "s = '# not a comment'\nt = \"#also not\"\n",
        }
        for path, text in cases.items():
            with self.subTest(path=path):
                self.assertEqual(flagged(path, text), [])


class Cli(unittest.TestCase):
    def test_cli_reads_root_ranges_and_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp, "root")
            (root / "sub").mkdir(parents=True)
            (root / "sub" / "a.sh").write_text("x=1\n# note\n", encoding="utf-8")
            (root / "b.zzzunknown").write_text("# x\n", encoding="utf-8")
            ranges = Path(tmp, "ranges")
            ranges.write_text("sub/a.sh\t1\t2\nb.zzzunknown\t1\t1\n", encoding="utf-8")
            allow = Path(tmp, "allow")
            allow.write_text("", encoding="utf-8")
            proc = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--posture",
                    "necessary",
                    "--root",
                    str(root),
                    "--ranges",
                    str(ranges),
                    "--allow",
                    str(allow),
                ],
                input=b"sub/a.sh\0b.zzzunknown\0",
                capture_output=True,
                check=False,
                env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"},
            )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(
            proc.stdout.decode(), "sub/a.sh:2: " + MESSAGE.format("necessary") + "\n"
        )
        self.assertEqual(
            proc.stderr.decode(),
            "comment-lint: b.zzzunknown: no pygments lexer for this name, skipped\n",
        )

    def test_cli_keeps_the_opening_block_of_listed_paths_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp, "root")
            root.mkdir()
            for name in ("kept.sh", "judged.sh"):
                (root / name).write_text("# summary\nx=1\n", encoding="utf-8")
            Path(tmp, "ranges").write_text(
                "kept.sh\t1\t2\njudged.sh\t1\t2\n", encoding="utf-8"
            )
            Path(tmp, "keep").write_bytes(b"kept.sh\0")
            proc = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--posture",
                    "necessary",
                    "--root",
                    str(root),
                    "--ranges",
                    str(Path(tmp, "ranges")),
                    "--keep-opening",
                    str(Path(tmp, "keep")),
                ],
                input=b"kept.sh\0judged.sh\0",
                capture_output=True,
                check=False,
            )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(
            proc.stdout.decode(), "judged.sh:1: " + MESSAGE.format("necessary") + "\n"
        )

    def test_cli_rejects_bad_allow_pattern(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp, "root")
            root.mkdir()
            (root / "a.sh").write_text("# note\n", encoding="utf-8")
            Path(tmp, "ranges").write_text("a.sh\t1\t1\n", encoding="utf-8")
            Path(tmp, "allow").write_text("a[\n", encoding="utf-8")
            proc = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--posture",
                    "necessary",
                    "--root",
                    str(root),
                    "--ranges",
                    str(Path(tmp, "ranges")),
                    "--allow",
                    str(Path(tmp, "allow")),
                ],
                input=b"a.sh\0",
                capture_output=True,
                check=False,
            )
        self.assertEqual(proc.returncode, 4)
        self.assertIn("comment_lint_allow", proc.stderr.decode())


class GoDocInsideGroups(unittest.TestCase):
    def test_doc_on_exported_const_in_a_group_passes(self):
        text = "package p\n\nconst (\n\t// Foo is the answer.\n\tFoo = 1\n)\n"
        self.assertEqual(flagged("a.go", text), [])

    def test_doc_on_exported_struct_field_passes(self):
        text = (
            "package p\n\ntype T struct {\n\t// Name is the name.\n\tName string\n}\n"
        )
        self.assertEqual(flagged("a.go", text), [])

    def test_comment_on_unexported_group_member_fails(self):
        text = "package p\n\nconst (\n\t// foo is the answer.\n\tfoo = 1\n)\n"
        self.assertEqual(flagged("a.go", text), [4])

    def test_comment_above_a_statement_in_a_function_fails(self):
        text = "package p\n\nfunc F() {\n\t// call it\n\tPrintln()\n}\n"
        self.assertEqual(flagged("a.go", text), [4])


class MoreDirectives(unittest.TestCase):
    def test_floor_directives_pass(self):
        cases = [
            ("d.c", "// clang-format off\nint x;\n// clang-format on\n"),
            ("d.c", "// cppcheck-suppress nullPointer\nint x;\n"),
            ("d.lua", "-- luacheck: ignore 212\nlocal x = 1\n"),
            ("d.lua", "-- stylua: ignore\nlocal x = 1\n"),
            ("d.lua", "---@diagnostic disable-next-line: undefined-global\nx = 1\n"),
            ("d.py", 'KEY = "x"  # pragma: allowlist secret\n'),
            ("d.py", "y = 1  # pyre-ignore[16]\n"),
            ("d.rb", "# typed: strict\nx = 1\n"),
            ("d.toml", "#:schema ./s.json\nx = 1\n"),
        ]
        for path, text in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged(path, text), [])

    def test_triple_slash_reference_is_a_directive_with_or_without_a_space(self):
        for text in ('/// <reference path="a.d.ts" />', '///<reference path="a"/>'):
            with self.subTest(text=text):
                self.assertIsNotNone(lint.DIRECTIVE.search(text))

    def test_spellchecker_ignore_next_line_passes(self):
        text = "# spellchecker:ignore-next-line\nx = 'Win32_SignedDriver'\n"
        self.assertEqual(flagged("t.py", text), [])

    def test_portability_ok_passes(self):
        text = '#!/usr/bin/env bash\n# portability-ok: GNU stat only, Linux-only script\nsize=$(stat -c %s "$1")\necho "$size"\n'
        self.assertEqual(flagged("t.sh", text), [])

    def test_portability_ok_on_the_hit_line_passes(self):
        self.assertEqual(
            flagged(
                "t.sh", "date -d tomorrow # portability-ok: Linux CI runner only\n"
            ),
            [],
        )

    def test_portability_scope_passes(self):
        text = "#!/usr/bin/env bash\n# portability-scope: fixture corpus of the portability gate\nx=1\n"
        self.assertEqual(flagged("t.sh", text), [])

    def test_portability_scope_mid_sentence_fails(self):
        self.assertEqual(
            flagged("t.sh", "x=1\n# the gate honors portability-scope: lines\n"), [2]
        )

    def test_prose_that_resembles_a_directive_fails(self):
        cases = [
            ("a.sh", "x=1\n# the global config\n"),
            ("a.sh", "x=1\n# see ex: the parser\n"),
            ("t.sh", "x=1\n# GNU stat only\n"),
        ]
        for path, text in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged(path, text), [2])

    def test_real_region_modeline_and_global_still_pass(self):
        cases = [
            ("a.cs", "class C {\n#region Fields\nint x;\n#endregion\n}\n"),
            ("a.ts", "// #region helpers\nconst x = 1;\n// #endregion\n"),
            ("a.sh", "x=1\n# vim: set ts=2 sw=2:\n"),
            ("a.js", "/* global window */\nconst x = 1;\n"),
        ]
        for path, text in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged(path, text), [])


class RunsAndLexers(unittest.TestCase):
    def test_blank_line_separates_two_runs(self):
        text = "# See https://example.com/x\n\n# narrative\nx=1\n"
        self.assertEqual(flagged("a.sh", text), [3])

    def test_blank_line_inside_a_block_comment_ends_the_link(self):
        text = "/*\n * See https://example.com/x\n\n * narrative\n */\nconst x = 1;\n"
        self.assertEqual(flagged("a.js", text), [4])

    def test_bare_star_line_inside_a_block_comment_ends_the_link(self):
        text = "/*\n * See https://example.com/x\n *\n * narrative\n */\nconst x = 1;\n"
        self.assertEqual(flagged("a.js", text), [4])

    def test_link_passes_its_own_block_comment_paragraph(self):
        text = "/*\n * The limit follows\n * https://example.com/x\n */\nconst x = 1;\n"
        self.assertEqual(flagged("a.js", text), [])

    def test_license_header_in_blank_separated_paragraphs_passes_whole(self):
        text = (
            "#!/bin/sh\n# Copyright 2026 Example Corp.\n\n"
            "# Provided as is, without warranty of any kind.\n\nx=1\n"
        )
        self.assertEqual(flagged("a.sh", text), [])

    def test_comment_two_blank_lines_below_a_license_fails(self):
        text = "# Copyright 2026 Example Corp.\n\n\n# narrative\nx=1\n"
        self.assertEqual(flagged("a.sh", text), [4])

    def test_mts_and_cts_are_judged_as_typescript(self):
        for path in ("a.mts", "a.cts"):
            with self.subTest(path=path):
                self.assertEqual(flagged(path, "const x = 1; // a note\n"), [1])

    def test_powershell_hash_inside_a_word_is_no_comment(self):
        self.assertEqual(flagged("n.ps1", "dotnet new console -lang C#\n"), [])

    def test_powershell_comment_after_whitespace_still_fails(self):
        self.assertEqual(flagged("n.ps1", "$x = 1 # a note\n"), [1])


class AddedTypes(unittest.TestCase):
    def test_a_comment_in_each_added_type_fails(self):
        cases = [
            ("a.awk", '{ print "# not" } # a note\n', [1]),
            ("a.css", 'a::before { content: "/* not */"; } /* a note */\n', [1]),
            ("a.scss", "$x: 1;\n// a note\n", [2]),
            ("a.html", '<a title="<!-- not -->">x</a>\n<!-- a note -->\n', [2]),
            ("a.htm", "<p>x</p>\n<!-- a note -->\n", [2]),
            (
                "a.xml",
                '<?xml version="1.0"?>\n<a><![CDATA[<!-- not -->]]>\n<!-- a note -->\n</a>\n',
                [3],
            ),
            (".editorconfig", "root = true\n# a note\n", [2]),
            ("x/.editorconfig", "root = true\n; a note\n", [2]),
            ("a.jsonc", '{\n  // a note\n  "a": "// not"\n}\n', [2]),
            ("a.psd1", "@{\n  # a note\n  RootModule = 'x # not'\n}\n", [2]),
            (
                "a.csproj",
                '<Project Sdk="Microsoft.NET.Sdk">\n  <!-- a note -->\n</Project>\n',
                [2],
            ),
            (
                "Directory.Packages.props",
                "<Project>\n  <!-- a note -->\n</Project>\n",
                [2],
            ),
            (
                "Directory.Build.targets",
                "<Project>\n<!-- a note -->\n</Project>\n",
                [2],
            ),
        ]
        for path, text, want in cases:
            with self.subTest(path=path):
                self.assertEqual(flagged(path, text), want)

    def test_a_template_is_judged_as_the_file_it_renders_to(self):
        cases = [
            (
                "home/dot_y.sh.tmpl",
                '{{ if eq .chezmoi.os "darwin" }}\n# a note\n{{ end }}\n',
                [2],
            ),
            (
                "private_dot_config/private_executable_dot_x.sh.tmpl",
                "x={{ .x }} # a note\n",
                [1],
            ),
            (
                "run_once_before_install.tmpl",
                "#!/usr/bin/env bash\n{{ .y }}\n# a note\n",
                [3],
            ),
            ("modify_dot_x.json.tmpl", "#!/bin/sh\nx=1\n# a note\n", [3]),
            ("a.yaml.tmpl", "k: {{ .v }} # a note\n", [1]),
            (
                "dot_x.sh.tmpl",
                '{{- /* # not a shell comment */ -}}\nx={{ "}} # not" }}\n',
                [],
            ),
            (
                "dot_x.sh.tmpl",
                "{{ if .a\n  # not a shell comment\n}}\nx=1 # a note\n",
                [4],
            ),
            ("x.sh.tmpl", 'value={{ "abc" }}#suffix\n', []),
            ("a.rs", "#![forbid(unsafe_code)] // a note\nfn main() {}\n", [1]),
            ("x.sh.tmpl", "x=1\n{{ if .a }}# a note\n{{ end }}\n", [2]),
            ("x.sh.tmpl", "x=1 {{- /* c */}}# a note\n", [1]),
        ]
        for path, text, want in cases:
            with self.subTest(path=path, text=text):
                self.assertEqual(flagged(path, text), want)

    def test_a_template_shebang_counts_on_its_first_rendered_line_only(self):
        cases = [
            (
                "run_x.sh.tmpl",
                '{{ if ne .chezmoi.os "windows" -}}\n#!/bin/bash\nx=1\n{{ end -}}\n',
                [],
            ),
            ("a.yaml.tmpl", "{{- /* doc */ -}}\n#!/bin/sh\nk: v\n", []),
            ("run_x.sh.tmpl", "{{ .a }}\nx=1\n#!/bin/bash\n", [3]),
            (
                "executable_tool.tmpl",
                '{{- if eq .chezmoi.os "windows" -}}\n#!/bin/sh\nexec x\n'
                "{{- else -}}\n#!/usr/bin/env bash\nx=1 # a note\n{{- end }}\n",
                [6],
            ),
            ("run_x.sh.tmpl", "{{ if .a }}{{ else }}#!/bin/sh\nx=1\n{{ end }}\n", []),
            (
                "executable_x.tmpl",
                '{{ if eq .chezmoi.os "linux" -}}\n#!/bin/bash\necho l\n{{ end -}}\n'
                '{{ if eq .chezmoi.os "darwin" -}}\n#!/bin/zsh\necho d # a note\n{{ end -}}\n',
                [7],
            ),
            (
                "run_x.sh.tmpl",
                "{{ if .a -}}\n#!/bin/sh\n{{ end -}}\nx=1\n{{ if .b -}}\n#! not first\n{{ end -}}\n",
                [6],
            ),
            (
                "run_x.sh.tmpl",
                '{{- if .a -}}\n{{- if not .b }}{{ fail "no b" }}{{ end -}}\n'
                "#!/usr/bin/env bash\nx=1\n{{- end }}\n",
                [],
            ),
            (
                "run_x.sh.tmpl",
                "{{ if .a -}}\n#!/bin/bash\n\n# Exits:\n#   0 ok\nx=1\n",
                [],
            ),
            (
                "x.sh.tmpl",
                "#!/bin/sh\ncat <<EOF\n{{ if .a }}\n#!/bin/sh\n{{ else }}\n#!/bin/bash\n"
                "# inside heredoc\n{{ end }}\nEOF\nx=1\n",
                [],
            ),
            (
                "x.py.tmpl",
                '#!/usr/bin/env python3\ns = """\n{{ if .a }}\n{{ else }}\n#!/bin/sh\n# data\n"""\n',
                [],
            ),
            (
                "run_x.sh.tmpl",
                "{{ if .a }}#!/bin/sh{{ else }}#!/bin/bash{{ end }}\nx=1 # a\n",
                [2],
            ),
            (
                "x.sh.tmpl",
                "{{ if .a -}}\n#!/bin/sh\ny=1\n{{ else -}}\n#!/bin/bash\n# Exits:\n#   0 ok\nx=1\n{{ end -}}\n",
                [],
            ),
        ]
        for path, text, want in cases:
            with self.subTest(path=path, text=text):
                self.assertEqual(flagged(path, text), want)

    def test_an_extensionless_template_is_judged_by_its_first_rendered_line(self):
        cases = [
            (
                "executable_tool.tmpl",
                "{{- /* doc */ -}}\n{{ $x := 1 -}}\n#!/usr/bin/env bash\nx=1\n# a note\n",
                [5],
            ),
            (
                "executable_tool.tmpl",
                "{{ if .a -}}\n#!/usr/bin/env python3\nx = 1  # a note\n{{ end }}\n",
                [3],
            ),
        ]
        for path, text, want in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged(path, text), want)

    def test_a_template_with_no_lexer_for_its_target_is_not_read(self):
        for path, text in (
            ("notes.tmpl", "# a note\n"),
            ("x.tmpl.tmpl", "# a note\n"),
            ("dot_gitconfig.tmpl", "# a note\n"),
            ("modify_dot_config.json.tmpl", '{\n  // a note\n  "a": 1\n}\n'),
            ("symlink_dot_x.sh.tmpl", "# a note\n"),
        ):
            with self.subTest(path=path):
                self.assertIsNone(lint.findings(path, text, [(1, 1)], "necessary", []))

    def test_a_template_rendering_to_a_file_the_lint_never_judges_is_not_read(self):
        readme = "# Title\n\nText.\n\n```bash\nx=1 # a note\n```\n"
        for path, text in (
            ("README.md.tmpl", readme),
            ("config.json.tmpl", '{\n  // a note\n  "a": {{ .a }}\n}\n'),
            ("x.ini.tmpl", "; a note\nk = {{ .v }}\n"),
            ("dot_zshrc.tmpl", "x=1 # a note\n"),
            ("run_once_setup.tmpl", "x=1 # a note\n"),
        ):
            with self.subTest(path=path):
                lines = [(1, text.count("\n"))]
                self.assertIsNone(lint.findings(path, text, lines, "necessary", []))
                self.assertIsNone(lint._CENSUS.lexer_for(path, text))

    def test_a_directive_in_each_added_type_passes(self):
        cases = [
            ("a.awk", "# cspell:disable\n{ print $1 }\n"),
            (
                "a.css",
                "/* stylelint-disable-next-line color-named */\na { color: red; }\n",
            ),
            ("a.css", "a { color: red; }\n/*# sourceMappingURL=a.css.map */\n"),
            (
                "a.scss",
                "$x: 1; // stylelint-disable-line scss/dollar-variable-pattern\n",
            ),
            ("a.html", "<!-- prettier-ignore -->\n<p>x</p>\n"),
            ("a.htm", "<p>x</p>\n<!-- cspell:disable -->\n"),
            ("a.xml", "<a>\n<!-- prettier-ignore -->\n</a>\n"),
            (".editorconfig", "# cspell:disable\nroot = true\n"),
            ("a.jsonc", '{\n  // cspell:disable\n  "a": 1\n}\n'),
            ("a.psd1", "@{\n  # cspell:disable\n  RootModule = 'x.psm1'\n}\n"),
            ("a.csproj", "<Project>\n  <!-- cspell:disable -->\n</Project>\n"),
            ("dot_x.sh.tmpl", "{{ .x }}\n# shellcheck disable=SC2034\nx=1\n"),
            ("a.js", "const x = 1;\n//# sourceMappingURL=a.js.map\n"),
            ("a.js", "const x = 1;\n//# sourceURL=a.js\n"),
            (
                "a.css",
                "/* stylelint-disable color-named */\na { color: red; }\n/* stylelint-enable color-named */\n",
            ),
        ]
        for path, text in cases:
            with self.subTest(path=path, text=text):
                self.assertEqual(flagged(path, text), [])

    def test_an_upper_case_extension_is_judged(self):
        for path in ("A.CSS", "B.PY", "c.Sh"):
            with self.subTest(path=path):
                self.assertEqual(
                    flagged(
                        path,
                        "x\n# a note\n" if path != "A.CSS" else "a { }\n/* a note */\n",
                    ),
                    [2],
                )

    def test_an_extensionless_script_is_judged_by_its_shebang(self):
        cases = [
            ("bin/tool", "#!/usr/bin/env bash\nx=1\n# a note\n", [3]),
            ("bin/tool", "#!/bin/sh\nx=1\n# a note\n", [3]),
            ("bin/tool", "#!/usr/bin/zsh\nx=1\n# a note\n", [3]),
            ("bin/tool", "#!/bin/dash\nx=1\n# a note\n", [3]),
            (
                "bin/tool",
                "#!/usr/bin/env -S node --no-warnings\nconst x = 1; // a note\n",
                [2],
            ),
            ("bin/tool", '#!/usr/bin/env python3\n"""Doc."""\nx = 1  # a note\n', [3]),
            ("bin/tool", "#!/usr/bin/env bash\r\nx=1\r\n# a note\r\n", [3]),
        ]
        for path, text, want in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged(path, text), want)

    def test_an_extensionless_file_without_a_known_shebang_is_not_read(self):
        for text in (
            "#!/usr/bin/perl\n# a note\n",
            "# a note\n",
            "#!/usr/bin/python3.11\n# a note\n",
        ):
            with self.subTest(text=text):
                self.assertIsNone(
                    lint.findings("bin/tool", text, [(1, 2)], "necessary", [])
                )


class LiteralsAreNoComments(unittest.TestCase):
    def test_a_regex_literal_after_an_arrow_is_no_comment(self):
        lines = [
            "assert.ok(!api.calls.some((p) => /runs\\/8[12356]\\/jobs|check-runs\\/840\\//.test(p)));",
            'assert.deepEqual(posts(w.calls).map((call) => /issues\\/(\\d+)\\//.exec(call)[1]), ["9"]);',
            "const isWorkflow = (path) => /^\\.github\\/workflows\\//i.test(path) || ACTION.test(path);",
            "const fs = [...(e.clipboardData?.files || [])].filter(x => /^image\\//.test(x.type));",
            "k.srcs.replaceChildren(...(x.sources || []).filter(s2 => /^https?:\\/\\//i.test(s2.url)));",
            'ok("x", await until(owner, () => /^data:image\\//.test(src || ""), null, 10000));',
        ]
        after = (
            'const digest = { number: 1, body: "<!-- lane-sweep-digest -->\\nx" };\n'
            'for (const path of paths) assert.equal(new URL(path, "https://x").searchParams.get("c"), "b");\n'
            "const y = 2; // a note\n"
        )
        for path in ("a.mjs", "a.js", "a.ts", "a.jsx", "a.tsx"):
            for line in lines:
                with self.subTest(path=path, line=line):
                    self.assertEqual(flagged(path, line + "\n" + after), [4])

    def test_division_after_an_arrow_still_reads_a_comment(self):
        self.assertEqual(
            flagged("a.js", "const g = (a) => a / 2 / 3; // a note\n"), [1]
        )

    def test_a_bash_match_pattern_is_no_comment(self):
        lines = [
            '[[ "$1" =~ ^[[:space:]]*(#|//|/\\*|\\*|--) ]]',
            'if [[ "$line" =~ ^(#{1,6})[[:space:]]+(.*)$ ]]; then :; fi',
            '[[ "$1" =~ ^(https://github\\.com/[A-Za-z0-9._/-]+(#[A-Za-z0-9_-]+)?|[0-9a-f]{7,40}|#[0-9]+)$ ]] || exit 1',
            '[[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue',
            "[[ $x =~ (a b) ]]",
        ]
        for line in lines:
            with self.subTest(line=line):
                self.assertEqual(flagged("a.sh", line + "\nx=1 # a note\n"), [2])

    def test_a_comment_after_a_bash_match_still_fails(self):
        self.assertEqual(flagged("a.sh", "[[ $x =~ ^a$ ]] # a note\n"), [1])

    def test_a_quoted_yaml_value_is_no_comment_and_a_plain_scalar_hash_is(self):
        self.assertEqual(
            flagged("s.yaml", "action: 'expect text \"Order #1001\"'\n"), []
        )
        self.assertEqual(flagged("s.yaml", 'action: "Order #1001"\n'), [])
        self.assertEqual(flagged("s.yaml", 'action: expect text "Order #1001"\n'), [1])


class GeneratedMarker(unittest.TestCase):
    MARKER = HERE.parent / "scripts" / "generated-marker.ere"

    def matches(self, line):
        return (
            subprocess.run(
                ["grep", "-qiE", "-f", str(self.MARKER)],
                input=line + "\n",
                text=True,
                check=False,
            ).returncode
            == 0
        )

    def test_a_marker_on_a_comment_line_matches(self):
        for line in (
            "# GENERATED from lib/x.sh by scripts/sync-shared-copies.sh. Do not edit this copy:",
            "// Code generated by protoc-gen-go. DO NOT EDIT.",
            "<!-- GENERATED from a.md by s.sh. Do not edit this copy: -->",
            "/* GENERATED from a.css by s.sh. Do not edit this copy:",
            "  // @generated from lights.glsl by glsl2dsl.mjs.",
            "# SYNC-MANAGED FILE: DO NOT EDIT IN THE CONSUMING REPOSITORY.",
            "-- @generated",
            "<!-- firecrawl update state: do not edit by hand. -->",
            "@generated by mypy-protobuf.  Do not edit manually!",
            "  This file is generated. Do not edit.",
            "sync-managed: from lib/x.sh",
        ):
            with self.subTest(line=line):
                self.assertTrue(self.matches(line))

    def test_a_docstring_or_block_comment_header_skips_the_file(self):
        marker = HERE.parent / "scripts" / "generated-marker.ere"
        for text in (
            '"""\n@generated by mypy-protobuf.  Do not edit manually!\nisort:skip_file\n"""\n',
            "/*\n  This file is generated. Do not edit.\n*/\nint x;\n",
        ):
            with self.subTest(text=text):
                head = "".join(text.splitlines(keepends=True)[:10])
                rc = subprocess.run(
                    ["grep", "-qiE", "-f", str(marker)],
                    input=head,
                    text=True,
                    check=False,
                ).returncode
                self.assertEqual(rc, 0)

    def test_a_marker_outside_a_comment_line_does_not_match(self):
        for line in (
            "description: still counts a finding in an @generated file",
            '"answer": "#!/usr/bin/env bash\\n# GENERATED by x. DO NOT EDIT: changes are overwritten"',
            'x = "Code generated by protoc-gen-js. DO NOT EDIT."',
            'x: "// Code generated by protoc-gen-js. DO NOT EDIT."',
            "^[[:blank:]]*(#|//)sync-managed",
        ):
            with self.subTest(line=line):
                self.assertFalse(self.matches(line))


DESYNC = 'cat >stub <<\'STUB\'\necho "$STUB_LOG" "it\'s"\nSTUB\n'


class ShellTokenRecognition(unittest.TestCase):
    """A '#' starts a shell comment only where POSIX token recognition says so."""

    def test_hash_inside_quotes_after_a_heredoc_is_no_comment(self):
        for line in (
            "printf '#!/bin/bash\\necho m\\n' >a.sh",
            "x='a\\n# stub: finding'",
            'y="b # no"',
            "z=$'c\\n# no'",
        ):
            with self.subTest(line=line):
                self.assertEqual(flagged("a.sh", DESYNC + line + "\n"), [])

    def test_heredoc_bodies_are_no_comments(self):
        cases = (
            'cat <<"EOF"\n# body\nEOF\n',
            "cat <<\\EOF\n# body\nEOF\n",
            "cat <<-'EOF'\n\t# body $EOF_X\n\tEOF\necho '# no'\n",
            "cat <<A <<'B'\n# a\nA\n# b\nB\n",
            "x=$(cat <<EOF\n# body\nEOF\n)\n",
        )
        for text in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged("a.sh", text), [])

    def test_hash_inside_a_word_is_no_comment(self):
        for line in (
            "url=$base#frag",
            'echo "${x}"#tail',
            "echo 'a'#b",
            "echo $(id)#x",
        ):
            with self.subTest(line=line):
                self.assertEqual(flagged("a.sh", line + "\n"), [])

    def test_parameter_hash_forms_are_no_comments(self):
        for line in ("n=$#", "m=${#x}", 'p="${x#*/}"', "q=$((16#ff))", "(( 1 << 2 ))"):
            with self.subTest(line=line):
                self.assertEqual(flagged("a.sh", DESYNC + line + "\necho '# no'\n"), [])

    def test_real_comments_still_fail(self):
        cases = (
            (DESYNC + "echo done # trailing\n", [4]),
            ("echo a;# after an operator\n", [1]),
            ("x=$(echo a # inside a substitution\n)\n", [1]),
            ("cat <<EOF\nbody\nEOF\n# after the body\n", [4]),
            ("a=(1 # in an array\n2)\n", [1]),
            ('grep -q x <<<"$1"\n# after a here-string\n', [2]),
            ("[[ $x =~ ((a)+)$ ]] && y=${x:-{\\}}\n# after a regex\n", [2]),
            ("done < <(((${#a[@]})) && printf '%s\\n' x)\n# after <(\n", [2]),
            ('x="$(echo case)"\n# after an argument named case\n', [2]),
            ("x=$(case a in a) echo;; esac)\n# after a case command\n", [2]),
            (
                "x=$(if true; then case a in (a) :;; esac; fi)\n# after a nested case\n",
                [2],
            ),
            ("cat <<$'EOF'\nbody\nEOF\n# after an ANSI-C delimiter\n", [4]),
            ("cat <<$'E\\x4fF'\n# body\nEOF\n# after an escaped delimiter\n", [4]),
            ('cat <<$"EOF"\n# body\nEOF\n# after a locale delimiter\n', [4]),
        )
        for text, want in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged("a.sh", text), want)

    def test_an_unparsed_construct_never_hides_later_comments(self):
        cases = (
            ("echo 'unterminated\n# a\necho b # c\n", [2, 3]),
            ('echo "unterminated\n# a\n', [2]),
            ("x=$(echo\n# a\n", [2]),
            ("y=${x\n# a\n", [2]),
            ("(( a ) )\n# a\n", [2]),
            ("cat <<EOF\n# body\nno delimiter\n", [2]),
            ("cat <<'EOF\n# a\n", [2]),
            ('cat <<"EOF\n# a\n', [2]),
            ("cat <<$'EOF\n# a\n", [2]),
        )
        for text, want in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged("a.sh", text), want)

    def test_a_construct_lost_on_a_last_line_without_newline_ends_cleanly(self):
        cases = (
            ("# a\necho 'x", [1]),
            ('# a\necho "x', [1]),
            ("# a\ny=${x", [1]),
            ("# a\necho $(a", [1]),
            ("# a\n$(((a)) && b)", [1]),
        )
        for text, want in cases:
            with self.subTest(text=text):
                self.assertEqual(flagged("a.sh", text), want)


SWEEP_SHELL = (
    "#!/usr/bin/env bash\n"
    + DESYNC
    + "printf '#!/bin/bash\\necho m\\n' >a.sh # one\n"
    + 'y="b # no $(echo case) ${x#*/} ${#x} $#"; z=$\'c\\n# no\'; w=$"d"\n'
    + "cat <<'A' <<\"B\" <<$'C\\x44' <<-\\E <<$\"F\" <<G\n# a\nA\n# b\nB\n# c\nCD\n\t# e\n\tE\n# f\nF\n$g\nG\n"
    + "x=$(case a in (a) echo ')';; b) :;; esac) `echo b # in ticks`\n"
    + "(( 1 << 2 )) && q=$((16#ff)) && [[ $x =~ ((a)+)$ ]] && r=${x:-{\\}}\n"
    + "done < <(((${#a[@]})) && printf '%s\\n' x) # two\n"
    + 'grep -q x <<<"$1" # three\nurl=$base#frag; echo "${x}"#tail \\\n  # four\n'
)


def _sweep_texts():
    texts = [("composite", SWEEP_SHELL)]
    for path in sorted((HERE / "fixtures").glob("*.sh.txt")):
        texts.append((path.name, path.read_text(encoding="utf-8")))
    return texts


class ShellTruncationSweep(unittest.TestCase):
    """Cut every shell text at every offset: the scan always finishes, and a comment added after the cut is found."""

    def test_every_prefix_scans_and_a_comment_after_it_is_found(self):
        from pygments.lexers import get_lexer_by_name

        lexer = get_lexer_by_name("bash", stripnl=False)
        cuts = 0
        for name, text in _sweep_texts():
            for cut in range(len(text) + 1):
                cuts += 1
                bare = text[:cut]
                got = lint._CENSUS.tokens(bare, lexer)
                if "".join(value for _, value in got) != bare:
                    self.fail(f"{name} cut at {cut}: the tokens do not cover {bare!r}")
                probe = bare + "\n\n# z\n"
                got = [
                    value
                    for tok, value in lint._CENSUS.tokens(probe, lexer)
                    if lint._CENSUS.is_comment_token(tok)
                ]
                if "# z" not in got:
                    self.fail(f"{name} cut at {cut}: '# z' not found in {probe!r}")
        self.assertGreater(cuts, 1000)


class ScannerFailure(unittest.TestCase):
    def test_strict_scan_is_on_under_test(self):
        self.assertTrue(lint._CENSUS._ShellComments.STRICT)

    def test_a_scan_that_stops_short_falls_back_to_line_comments(self):
        scanner = lint._CENSUS._ShellComments
        real = scanner._command

        def stop_short(self, close, start):
            real(self, close, start)
            self.i = start

        with (
            mock.patch.object(scanner, "STRICT", False),
            mock.patch.object(scanner, "_command", stop_short),
        ):
            self.assertEqual(flagged("a.sh", "x='a\n# b'\n  # c\n"), [2, 3])

    def test_a_file_the_reader_fails_on_is_named_and_the_others_still_judged(self):
        real = lint.findings

        def boom(path, *args):
            if path == "bad.sh":
                raise RuntimeError("boom")
            return real(path, *args)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp, "root")
            root.mkdir()
            (root / "bad.sh").write_text("y=1\n", encoding="utf-8")
            (root / "ok.sh").write_text("x=1\n# note\n", encoding="utf-8")
            ranges = Path(tmp, "ranges")
            ranges.write_text("bad.sh\t1\t1\nok.sh\t1\t2\n", encoding="utf-8")
            out, err = io.StringIO(), io.StringIO()
            stdin = mock.Mock()
            stdin.buffer.read.return_value = b"bad.sh\0ok.sh\0"
            with (
                mock.patch.object(lint, "findings", boom),
                mock.patch.object(sys, "stdin", stdin),
                contextlib.redirect_stdout(out),
                contextlib.redirect_stderr(err),
            ):
                rc = lint.main(
                    [
                        "--posture",
                        "necessary",
                        "--root",
                        str(root),
                        "--ranges",
                        str(ranges),
                    ]
                )
        self.assertEqual(rc, 5)
        self.assertEqual(
            out.getvalue(), "ok.sh:2: " + MESSAGE.format("necessary") + "\n"
        )
        self.assertIn(
            "comment-lint: bad.sh: not judged, the comment reader failed: boom",
            err.getvalue(),
        )


if __name__ == "__main__":
    unittest.main()
