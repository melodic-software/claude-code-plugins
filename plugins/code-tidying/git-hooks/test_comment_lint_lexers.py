# test-scope: plugins/code-tidying/git-hooks/fixtures/*.sh.txt plugins/code-tidying/.claude-plugin/plugin.json
from __future__ import annotations

import contextlib
import importlib.util
import io
import os
import shutil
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
    "comment outside the {} posture: delete it and hold its rule in a name, a type or a test, "
    "or cite the outside source that forces this code; /code-tidying:remove-comments fixes it"
)

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ["GIT_CONFIG_GLOBAL"] = os.devnull
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


def flagged(path, text, posture="necessary", added=None, allow=()):
    lines = text.count("\n") + 1
    got = lint.findings(
        path, text, added or [(1, lines)], posture, lint.LintOptions(allow=list(allow))
    )
    return [int(f.split(":")[1]) for f in got]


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
                self.assertIsNone(lint.findings(path, text, [(1, 1)], "necessary"))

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
                self.assertIsNone(lint.findings(path, text, lines, "necessary"))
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
                    lint.findings("bin/tool", text, [(1, 2)], "necessary")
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
        grep_bin = shutil.which("grep") or "grep"
        return (
            subprocess.run(  # noqa: S603  # test invokes grep against fixed marker regex file
                [grep_bin, "-qiE", "-f", str(self.MARKER)],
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
                grep_bin = shutil.which("grep") or "grep"
                rc = subprocess.run(  # noqa: S603  # test invokes grep against fixed marker regex file
                    [grep_bin, "-qiE", "-f", str(marker)],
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
    texts.extend(
        (path.name, path.read_text(encoding="utf-8"))
        for path in sorted((HERE / "fixtures").glob("*.sh.txt"))
    )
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
