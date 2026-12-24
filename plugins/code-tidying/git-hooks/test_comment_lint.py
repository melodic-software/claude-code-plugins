# test-scope: plugins/code-tidying/git-hooks/fixtures/*.sh.txt plugins/code-tidying/.claude-plugin/plugin.json
from __future__ import annotations

import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "comment-lint.py"
_spec = importlib.util.spec_from_file_location("comment_lint", SCRIPT)
lint = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(lint)
lint._CENSUS._ShellComments.STRICT = True

MESSAGE = (
    "comment outside the {} posture: delete it and hold its rule in a name, a type or a test, "
    "or cite the outside source that forces this code; /code-tidying:remove-comments fixes it"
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
    got = lint.findings(
        path, text, added or [(1, lines)], posture, lint.LintOptions(allow=list(allow))
    )
    return [int(f.split(":")[1]) for f in got]


class FindingLine(unittest.TestCase):
    def test_necessary_line_is_the_design_text(self):
        got = lint.findings("src/a.sh", "x=1\n# a note\n", [(1, 2)], "necessary")
        self.assertEqual(got, ["src/a.sh:2: " + MESSAGE.format("necessary")])

    def test_none_line_names_none(self):
        got = lint.findings("a.py", "x = 1  # a note\n", [(1, 1)], "none")
        self.assertEqual(got, ["a.py:1: " + MESSAGE.format("none")])

    def test_no_lexer_returns_none(self):
        self.assertIsNone(lint.findings("a.zzzunknown", "# x\n", [(1, 1)], "necessary"))


class GitDiff:
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        self.git("init", "-q")
        self.git("config", "user.name", "t")
        self.git("config", "user.email", "t@example.invalid")

    def git(self, *args):
        git_bin = shutil.which("git") or "git"
        return subprocess.run(  # noqa: S603  # test invokes git against temp repo
            [git_bin, "-C", str(self.repo), *args], check=True, capture_output=True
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
            path,
            text,
            [(1, text.count("\n"))],
            "necessary",
            lint.LintOptions(hunks=hunks),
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
            got = lint.findings(
                "a.py", new, added, "necessary", lint.LintOptions(hunks=pairing)
            )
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
                    "a.sh",
                    text,
                    [(1, 6)],
                    "necessary",
                    lint.LintOptions(max_lines=budget),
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
        got = lint.findings(
            path, text, [(1, count)], posture, lint.LintOptions(repo=self.repo)
        )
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
            "a.py",
            text,
            [(1, 6)],
            "necessary",
            lint.LintOptions(repo=self.repo, adr_dir="docs/decisions"),
        )
        self.assertEqual([int(f.split(":")[1]) for f in got], [5])

    def test_folder_outside_the_repository_falls_back_to_the_default(self):
        for adr_dir in ("../elsewhere", "/outside/repo", "."):
            with self.subTest(adr_dir=adr_dir):
                got = lint.findings(
                    "a.py",
                    "# ADR-0042\nx = 1\n",
                    [(1, 2)],
                    "necessary",
                    lint.LintOptions(repo=self.repo, adr_dir=adr_dir),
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
        path,
        text,
        [(1, text.count("\n") + 1)],
        "necessary",
        lint.LintOptions(keep_opening=keep),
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
            proc = subprocess.run(  # noqa: S603  # test invokes local comment-lint.py CLI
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
            proc = subprocess.run(  # noqa: S603  # test invokes local comment-lint.py CLI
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
            proc = subprocess.run(  # noqa: S603  # test invokes local comment-lint.py CLI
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


if __name__ == "__main__":
    unittest.main()
