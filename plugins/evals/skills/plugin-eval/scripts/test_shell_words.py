#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/bash_paths.py
"""Focused unit tests for shell_words.py, bash_reads.py, and bash_paths.py."""

from __future__ import annotations

import unittest

from bash_paths import (
    bash_paths,
    bash_read_paths,
    bash_sequence_reads,
    command_segments,
    find_read_paths,
    find_terms,
    glob_root,
    grep_terms,
    only_reads,
    operand_path,
    search_words,
    segment_read_paths,
    writes_file,
)
from shell_words import (
    assignment,
    expand,
    inline_assignments,
    joined,
    shell_tokens,
    shell_words,
)


class ShellTokensTest(unittest.TestCase):
    def test_quotes_and_escapes(self) -> None:
        self.assertEqual(
            shell_tokens("echo 'a b' \"c\\$d\\\\e\" f\\ g"),
            [
                ("word", [("echo", None)]),
                ("word", [("a b", "'")]),
                ("word", [("c", '"'), ("$", "'"), ("d", '"'), ("\\", "'"), ("e", '"')]),
                ("word", [("f", None), (" ", "'"), ("g", None)]),
            ],
        )

    def test_line_continuation_and_unclosed_inputs(self) -> None:
        self.assertEqual(
            shell_tokens('ab\\\ncd "x\\\ny"'),
            [("word", [("abcd", None)]), ("word", [("xy", '"')])],
        )
        for bad in ("echo 'unclosed", 'echo "unclosed', "echo trailing\\"):
            self.assertIsNone(shell_tokens(bad), bad)

    def test_operators_and_redirect_attachment(self) -> None:
        self.assertEqual(
            shell_tokens("a && b || c; (d | e)\nf"),
            [
                ("word", [("a", None)]),
                ("op", "&&"),
                ("word", [("b", None)]),
                ("op", "||"),
                ("word", [("c", None)]),
                ("op", ";"),
                ("op", "("),
                ("word", [("d", None)]),
                ("op", "|"),
                ("word", [("e", None)]),
                ("op", ")"),
                ("op", "\n"),
                ("word", [("f", None)]),
            ],
        )
        self.assertEqual(
            shell_tokens("cmd 2>&1 &>/dev/null >|/tmp/out <&0"),
            [
                ("word", [("cmd", None)]),
                ("word", [("2>&1", None)]),
                ("word", [("&>/dev/null", None)]),
                ("word", [(">|/tmp/out", None)]),
                ("word", [("<&0", None)]),
            ],
        )


class ShellWordsAndExpansionTest(unittest.TestCase):
    def test_assignment_and_expand_helpers(self) -> None:
        self.assertIsNotNone(assignment([("FOO=/a", None)]))
        self.assertIsNone(assignment([("FOO=/a", "'")]))
        self.assertEqual(
            expand([("$A/", None), ("${B}", '"'), ("/$A", "'")], {"A": "/x", "B": "y"}),
            "/x/y/$A",
        )

    def test_resolves_top_level_assignments_and_tracks_pipe_reader(self) -> None:
        words = shell_words('D=/opt/app; R="$D/bin" && cat ${R}/run | head -n 5')
        self.assertEqual(
            words,
            [
                ("D=/opt/app", True, 0),
                ("R=/opt/app/bin", True, 1),
                ("cat", True, 2),
                ("/opt/app/bin/run", False, 2),
                ("head", True, None),
                ("-n", False, None),
                ("5", False, None),
            ],
        )

    def test_drops_or_skips_unsafe_assignments(self) -> None:
        for cmd, expected_word in (
            ("D=/a; eval true; cat $D", "$D"),
            ("D=/a; read D; cat $D", "$D"),
            ("(D=/a); cat $D", "$D"),
            ("false && D=/a; cat $D", "$D"),
            ("IFS=/; D=/a; cat $D", "$D"),
            ("BASH_ENV=/a; cat $BASH_ENV", "$BASH_ENV"),
            ("PWD=/a; cat $PWD", "$PWD"),
        ):
            words = shell_words(cmd)
            assert words is not None
            self.assertEqual(words[-1][0], expected_word, cmd)


class InlineAssignmentsAndSegmentsTest(unittest.TestCase):
    def test_inline_assignments_and_drop_stderr(self) -> None:
        parsed = inline_assignments(
            "D=/tmp/a && cat $D/f 2>/dev/null 2> /dev/null 2>&1",
            drop_stderr=True,
        )
        self.assertEqual(
            parsed,
            ({"D": "/tmp/a"}, [("word", "cat"), ("word", "/tmp/a/f")]),
        )
        assert parsed is not None
        self.assertEqual(joined(parsed[1]), "cat /tmp/a/f")

    def test_inline_assignments_rejects_redirects_globs_and_bare_names(self) -> None:
        self.assertIsNone(inline_assignments("X=foo; cat /tmp/$X"))
        parsed_bare = inline_assignments("X=foo; cat /tmp/$X", bare_names=True)
        self.assertEqual(
            parsed_bare,
            ({"X": "foo"}, [("word", "cat"), ("word", "/tmp/foo")]),
        )
        for bad in (
            "cat /tmp/a >/tmp/b",
            "cat /tmp/a 2>/tmp/err",
            "cat /tmp/*.txt",
            'cat "$UNKNOWN"',
            "cat /tmp/a 2>",
        ):
            self.assertIsNone(inline_assignments(bad, drop_stderr=True), bad)

    def test_command_segments_and_writes_file(self) -> None:
        segs = command_segments("A=/p && cd /p && cat /p/f | head -5")
        self.assertEqual(
            segs,
            [
                (("A=/p",), True, False),
                (("cd", "/p"), False, False),
                (("cat", "/p/f", None, "head", "-5"), False, False),
            ],
        )
        self.assertIsNone(command_segments("(cat /a)"))
        self.assertIsNone(command_segments("cat $(pwd)/a"))
        self.assertIsNone(command_segments("cat `pwd`/a"))
        self.assertFalse(writes_file(("cat", "/a", "2>&1", "2>", "/dev/null")))
        self.assertFalse(writes_file(("cat", "/a", ">/dev/null", "2>&-")))
        self.assertTrue(writes_file(("cat", "/a", ">/tmp/out")))
        self.assertTrue(writes_file(("cat", "/a", ">", "/tmp/out")))


class BashPathsAndReadsTest(unittest.TestCase):
    def test_bash_paths_variables_redirects_and_unresolved(self) -> None:
        self.assertEqual(
            bash_paths("D=/opt/p; cat $D/x 2>/dev/null | head -5"),
            ("/opt/p", "/opt/p/x"),
        )
        self.assertEqual(bash_paths("cat /opt/a >/tmp/b"), ("/opt/a", "/tmp/b"))
        self.assertEqual(
            bash_paths("cat /proc/self/cmdline"), ("/proc/self/cmdline", None)
        )
        self.assertEqual(bash_paths("ls /opt/p; ls"), ("/opt/p", None))
        self.assertEqual(bash_paths("cat 'unclosed"), (None,))

    def test_bash_sequence_reads_and_only_reads(self) -> None:
        self.assertEqual(
            bash_sequence_reads("cd /s/proj && grep -n foo a.txt | head -5"),
            ("/s/proj", "/s/proj", "/s/proj/a.txt"),
        )
        self.assertEqual(
            bash_sequence_reads(
                "ls -la && find . -name '*.md' 2>/dev/null || true",
                cwd="/s/config",
                wide=True,
            ),
            ("/s/config", "/s/config/."),
        )
        self.assertEqual(
            bash_sequence_reads("find -name '*.md'", cwd="/s/config", wide=True),
            ("/s/config",),
        )
        self.assertIsNone(
            bash_sequence_reads("cd /s/config; ls", cwd="/s/config", wide=True)
        )
        self.assertIsNone(
            bash_sequence_reads("cat ../escape", cwd="/s/config", wide=True)
        )
        self.assertIsNone(bash_sequence_reads("PATH=/bin; cat /s/a"))
        self.assertTrue(only_reads("cat /s/a; sed -n '1,5p' /s/b | wc -l"))
        self.assertFalse(only_reads("cat /s/a; sed -i 's/a/b/' /s/b"))
        self.assertFalse(only_reads("cat /s/a >/tmp/out"))

    def test_segment_find_operand_glob_and_search_helpers(self) -> None:
        self.assertEqual(
            bash_read_paths("grep -E --file=/s/p.txt -- /s/a.txt"),
            ("/s/p.txt", "/s/a.txt"),
        )
        self.assertEqual(
            segment_read_paths(["sed", "-n", "1,10p", "/s/a.txt"]),
            ["/s/a.txt"],
        )
        self.assertIsNone(segment_read_paths(["sed", "1,10p", "/s/a.txt"]))
        self.assertEqual(
            find_read_paths(["find", "-L", "/s/a", "-type", "f"], "/c"), ["/s/a"]
        )
        self.assertIsNone(find_read_paths(["find", "/s/a", "-delete"], "/c"))
        self.assertEqual(operand_path("sub/f", "/s/cfg", wide=True), "/s/cfg/sub/f")
        self.assertIsNone(operand_path("../f", "/s/cfg", wide=True))
        self.assertEqual(glob_root("/p/plug*/*.md"), "/p")
        self.assertEqual(glob_root("/p/exact.md"), "/p/exact.md")
        self.assertIsNone(glob_root(123))
        self.assertEqual(
            search_words("grep -rn foo /s/dir 2>/dev/null | head -20"),
            ["grep", "-rn", "foo", "/s/dir"],
        )
        self.assertEqual(
            find_terms(["find", "/s", "-name", "*myplug*", "-type", "f"]),
            ["*myplug*"],
        )
        self.assertEqual(
            grep_terms(["grep", "-rn", "-e", "alpha", "-e", "beta", "/s"]),
            ["alpha", "beta"],
        )


if __name__ == "__main__":
    unittest.main()
