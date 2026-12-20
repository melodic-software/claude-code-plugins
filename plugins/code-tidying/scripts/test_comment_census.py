#!/usr/bin/env python3
# test-scope: plugins/code-tidying/skills/remove-comments/scripts/lib/comment_lexer.py
"""Black-box tests for comment-census.py.

The pygments path is exercised whenever pygments is importable (it is pinned
for CI); the scc path skips visibly when scc is not on PATH; the degradation
path always runs.
"""

from __future__ import annotations

import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

SCRIPT = Path(__file__).with_name("comment-census.py")
LEXER = SCRIPT.parent.parent / "skills/remove-comments/scripts/lib/comment_lexer.py"

HEREDOC_SH = """#!/usr/bin/env bash
# real comment one
cat >f <<'EOF'
# NOT a comment: heredoc data
# also not a comment
EOF
x=1  # trailing comment
y="${v#prefix}"
"""

MOD_PY = """# a comment
x = 1
"""

DOCSTRING_ONLY_PY = '''"""Module docstring the census must count."""

def _watchdog_fire():
    """Private function docstring spanning
    a second line of prose.
    """
    x = "ordinary double is not a comment"
    y = 'ordinary single is not a comment'
    z = """assigned triple quote is not a comment"""
    return 1
'''


def _clear_readonly(func, path, _error):
    """Retry a removal that failed because Windows marked the file read-only (git's object store)."""
    Path(path).chmod(stat.S_IWRITE)
    func(path)


def rmtree_force(path: Path) -> None:
    if sys.version_info >= (3, 12):
        shutil.rmtree(path, onexc=_clear_readonly)
    else:
        shutil.rmtree(path, onerror=_clear_readonly)


def git_env(**extra: str) -> dict:
    """A fixture environment carrying no ambient git config, plus an identity."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_CONFIG")}
    env.update(
        {
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "t",
            "GIT_AUTHOR_EMAIL": "t@x",
            "GIT_COMMITTER_NAME": "t",
            "GIT_COMMITTER_EMAIL": "t@x",
        }
    )
    env.update(extra)
    return env


def fixture(tmp: Path) -> None:
    (tmp / "a.sh").write_text(HEREDOC_SH)
    (tmp / "m.py").write_text(MOD_PY)
    (tmp / "copy1.py").write_text(MOD_PY)
    (tmp / "copy2.py").write_text(MOD_PY)
    (tmp / "README.md").write_text("# markdown heading, never counted\n")


def run(
    *args: str, cwd: Path, python_flags: tuple[str, ...] = ()
) -> subprocess.CompletedProcess:
    return subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
        [sys.executable, *python_flags, str(SCRIPT), *args],
        capture_output=True,
        text=True,
        check=False,
        cwd=str(cwd),
    )


def pygments_present() -> bool:
    try:
        import pygments  # noqa: F401
    except ImportError:
        return False
    return True


@unittest.skipUnless(pygments_present(), "pygments not installed")
class PygmentsLayer(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, self.tmp)
        fixture(self.tmp)

    def report(self, *extra: str) -> dict:
        p = run(".", "--json", "--layer", "pygments", *extra, cwd=self.tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_heredoc_bodies_and_param_expansion_are_not_comments(self):
        rep = self.report()
        sh = next(r for r in rep["files"] if r["path"].endswith("a.sh"))
        self.assertEqual(sh["comment_lines"], 2, sh)
        self.assertGreater(sh["comment_bytes"], 0)

    def test_heredoc_naming_its_delimiter_in_the_body_keeps_later_quotes_data(self):
        (self.tmp / "b.sh").write_text(
            'cat >stub <<\'STUB\'\necho "$STUB_LOG" "it\'s"\nSTUB\n'
            "printf '#!/bin/bash\\n' >a.sh\nx=1 # the one comment\n"
        )
        sh = next(r for r in self.report()["files"] if r["path"].endswith("b.sh"))
        self.assertEqual(sh["comment_lines"], 1, sh)

    def test_a_file_the_shell_reader_fails_on_is_named_and_left_unlexed(self):
        import contextlib
        import importlib.util
        import io
        from unittest import mock

        spec = importlib.util.spec_from_file_location("comment_census", SCRIPT)
        census = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(census)
        path = self.tmp / "a.sh"
        err = io.StringIO()
        with (
            mock.patch.object(
                census._ShellComments, "tokens", side_effect=RuntimeError("boom")
            ),
            contextlib.redirect_stderr(err),
        ):
            got = census.pygments_counts(path)
        self.assertFalse(got["lexed"], got)
        self.assertIn(
            f"{path}: not counted, the comment reader failed: boom", err.getvalue()
        )

    def test_hash_comment_in_python_is_still_counted(self):
        rep = self.report()
        py = next(r for r in rep["files"] if r["path"].endswith("m.py"))
        self.assertEqual(py["comment_lines"], 1, py)

    def test_python_docstring_only_file_is_counted(self):
        (self.tmp / "docs_only.py").write_text(DOCSTRING_ONLY_PY)
        py = next(
            r for r in self.report()["files"] if r["path"].endswith("docs_only.py")
        )
        self.assertEqual(py["comment_lines"], 4, py)
        self.assertGreater(py["comment_bytes"], 0)

    def test_markdown_is_never_counted(self):
        rep = self.report()
        self.assertFalse(any(r["path"].endswith(".md") for r in rep["files"]))

    def test_byte_identical_copies_collapse_in_deduped_totals_only(self):
        rep = self.report()
        self.assertEqual(rep["raw"]["files"], 4)
        self.assertEqual(rep["deduped"]["files"], 2)
        self.assertEqual(rep["deduped"]["duplicate_copies_collapsed"], 2)
        self.assertEqual(
            rep["raw"]["comment_lines"], rep["deduped"]["comment_lines"] + 2
        )

    def test_token_estimate_is_bytes_over_four_and_labeled(self):
        rep = self.report()
        self.assertEqual(
            rep["deduped"]["approx_tokens"], rep["deduped"]["comment_bytes"] // 4
        )
        self.assertEqual(rep["token_estimate"], "comment_bytes / 4")
        text = run(".", "--layer", "pygments", cwd=self.tmp).stdout
        self.assertIn("tokens are an estimate", text)
        self.assertIn("bytes=pygments", text)

    def test_baseline_delta_reports_movement(self):
        base = self.report()
        (self.tmp / "base.json").write_text(json.dumps(base))
        (self.tmp / "m.py").write_text("x = 1\n")
        (self.tmp / "copy1.py").write_text("x = 1\n")
        (self.tmp / "copy2.py").write_text("x = 1\n")
        after = self.report("--baseline", "base.json")
        self.assertEqual(after["delta"]["comment_lines"], -1, after["delta"])
        self.assertLess(after["delta"]["comment_bytes"], 0)
        text = run(
            ".", "--layer", "pygments", "--baseline", "base.json", cwd=self.tmp
        ).stdout
        self.assertIn("delta vs baseline", text)

    def test_output_is_deterministic(self):
        a = run(".", "--layer", "pygments", cwd=self.tmp).stdout
        b = run(".", "--layer", "pygments", cwd=self.tmp).stdout
        self.assertEqual(a, b)


FAKE_SCC = """#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_SCC_ARGV"], "w") as fh:
    json.dump(sys.argv[1:], fh)
files = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
print(json.dumps([{"Name": "Python", "Files": [
    {"Location": f, "Comment": 1, "Code": 1, "Lines": 2, "Complexity": 0} for f in files
]}]))
"""


class SccArgv(unittest.TestCase):
    """The scc argv contract, checked against a recording shim so it runs without scc.

    A tracked file named like a flag (`-o=evil.py`) must reach scc as a path,
    never as an option (CWE-88): every file follows a `--` terminator and none
    is spelled with a leading hyphen.
    """

    def test_flag_shaped_filename_is_passed_as_a_path(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        fixture(tmp)
        (tmp / "-o=evil.py").write_text(MOD_PY)
        shim_dir = tmp / "bin"
        shim_dir.mkdir()
        if sys.platform == "win32":
            recorder = shim_dir / "scc_recorder.py"
            recorder.write_text(FAKE_SCC)
            (shim_dir / "scc.cmd").write_text(
                f'@"{sys.executable}" "{recorder}" %*\r\n'
            )
        else:
            shim = shim_dir / "scc"
            shim.write_text(FAKE_SCC)
            shim.chmod(0o755)
        argv_file = tmp / "argv.json"
        env = {
            **os.environ,
            "PATH": f"{shim_dir}{os.pathsep}{os.environ.get('PATH', '')}",
            "FAKE_SCC_ARGV": str(argv_file),
        }
        p = subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
            [sys.executable, str(SCRIPT), ".", "--json", "--layer", "scc"],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(tmp),
            env=env,
        )
        self.assertEqual(p.returncode, 0, p.stderr)
        argv = json.loads(argv_file.read_text())
        self.assertIn("--", argv)
        paths = argv[argv.index("--") + 1 :]
        self.assertTrue(paths, "no files reached scc")
        self.assertTrue(
            all(Path(a).is_absolute() or a.startswith("." + os.sep) for a in paths),
            paths,
        )
        self.assertIn(f".{os.sep}-o=evil.py", paths)
        self.assertNotIn("-o=evil.py", argv[: argv.index("--")])
        self.assertFalse((tmp / "evil.py").exists())


@unittest.skipUnless(shutil.which("scc"), "scc not on PATH")
class SccLayer(unittest.TestCase):
    def test_flag_shaped_filename_is_scanned_not_parsed(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        fixture(tmp)
        (tmp / "-o=evil.py").write_text(MOD_PY)
        p = run(".", "--json", "--layer", "scc", cwd=tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertFalse(
            (tmp / "evil.py").exists(), "scc parsed a filename as its output flag"
        )
        self.assertTrue(
            any(r["path"].endswith("-o=evil.py") for r in rep["files"]),
            rep["files"],
        )

    def test_scc_supplies_lines_and_complexity(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        fixture(tmp)
        p = run(".", "--json", "--layer", "scc", cwd=tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertEqual(rep["sources"]["lines"], "scc")
        self.assertEqual(rep["sources"]["complexity"], "scc")
        sh = next(r for r in rep["files"] if r["path"].endswith("a.sh"))
        self.assertIn("complexity", sh)


class Degradation(unittest.TestCase):
    def test_no_layer_exits_3_with_install_hint(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        fixture(tmp)
        env = {**os.environ, "PATH": str(tmp), "PYTHONPATH": str(tmp)}
        p = subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
            [sys.executable, "-S", str(SCRIPT), ".", "--layer", "pygments"],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(tmp),
            env=env,
        )
        self.assertEqual(p.returncode, 3, p.stderr)
        self.assertIn("UNAVAILABLE", p.stderr)
        self.assertIn("pygments", p.stderr)

    def test_empty_scope_with_scc_installed_is_not_reported_as_no_layer(self):
        """An empty scope must not be diagnosed as a missing analyzer.

        `scc_counts` returns None both when the binary is absent AND when the
        file list is empty, so using its result as the availability proxy makes
        an installed scc read as "neither scc nor pygments is available" on an
        empty scope. SKILL.md step 4 treats exit 3 as a hard stop, so that
        aborts a run on a false diagnosis. Stub scc onto PATH and block pygments
        so only the availability probe, never the record count, can decide.
        """
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        bin_dir = tmp / "stub-bin"
        bin_dir.mkdir()
        scc_stub = bin_dir / "scc"
        scc_stub.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        scc_stub.chmod(0o755)
        blocked = tmp / "blocked"
        blocked.mkdir()
        (blocked / "pygments.py").write_text(
            'raise ImportError("blocked so only the probe decides")\n',
            encoding="utf-8",
        )
        repo = tmp / "repo"
        repo.mkdir()
        git = shutil.which("git")
        assert git is not None
        env = git_env()
        subprocess.run([git, "init", "-q", str(repo)], check=True, env=env)  # noqa: S603  # temp test repo git init
        (repo / "README.md").write_text("# no code file here\n")
        subprocess.run([git, "-C", str(repo), "add", "-A"], check=True, env=env)  # noqa: S603  # temp test repo git add
        subprocess.run(  # noqa: S603  # temp test repo git commit
            [git, "-C", str(repo), "commit", "-q", "-m", "init"],
            check=True,
            env=env,
        )
        env["PATH"] = f"{bin_dir}{os.pathsep}{env.get('PATH', '')}"
        env["PYTHONPATH"] = f"{blocked}{os.pathsep}{env.get('PYTHONPATH', '')}"
        p = subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
            [sys.executable, str(SCRIPT), ".", "--json"],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(repo),
            env=env,
        )
        self.assertNotEqual(
            p.returncode, 3, f"empty scope misreported as no-layer: {p.stderr}"
        )
        self.assertNotIn("UNAVAILABLE", p.stderr)

    def test_empty_scope_with_no_layer_exits_3(self):
        """The other half of the empty-vs-unavailable split: no layer is still a stop."""
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        repo = tmp / "repo"
        repo.mkdir()
        git = shutil.which("git")
        assert git is not None
        env = git_env(
            PATH=f"{tmp}{os.pathsep}{Path(git).parent}",
            PYTHONPATH=str(tmp),
        )
        subprocess.run([git, "init", "-q", str(repo)], check=True, env=env)  # noqa: S603  # temp test repo git init
        (repo / "README.md").write_text("# no code file here\n")
        subprocess.run([git, "-C", str(repo), "add", "-A"], check=True, env=env)  # noqa: S603  # temp test repo git add
        subprocess.run(  # noqa: S603  # temp test repo git commit
            [git, "-C", str(repo), "commit", "-q", "-m", "init"],
            check=True,
            env=env,
        )
        p = subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
            [sys.executable, "-S", str(SCRIPT), ".", "--json"],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(repo),
            env=env,
        )
        self.assertEqual(p.returncode, 3, p.stderr)
        self.assertIn("UNAVAILABLE", p.stderr)

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_tracked_subdirectory_target_lists_its_files(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        git = shutil.which("git")
        assert git is not None
        env = git_env()
        subprocess.run([git, "init", "-q", str(tmp)], check=True, env=env)  # noqa: S603  # temp test repo git init
        sub = tmp / "plugins" / "thing"
        sub.mkdir(parents=True)
        (sub / "m.py").write_text(MOD_PY)
        (tmp / "top.py").write_text(MOD_PY)
        subprocess.run([git, "-C", str(tmp), "add", "-A"], check=True, env=env)  # noqa: S603  # temp test repo git add
        subprocess.run(  # noqa: S603  # temp test repo git commit
            [git, "-C", str(tmp), "commit", "-q", "-m", "init"],
            check=True,
            env=env,
        )
        p = run("plugins/thing", "--json", "--layer", "pygments", cwd=tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertEqual(
            [r["path"] for r in rep["files"]],
            [str(Path("plugins") / "thing" / "m.py")],
            rep["files"],
        )

    def test_missing_path_is_usage_error(self):
        p = run("/definitely/not/here", cwd=Path.cwd())
        self.assertEqual(p.returncode, 2)


UNION = [
    "cs",
    "ts",
    "tsx",
    "mts",
    "cts",
    "js",
    "jsx",
    "mjs",
    "cjs",
    "py",
    "pyi",
    "sh",
    "bash",
    "ps1",
    "psm1",
    "go",
    "rs",
    "java",
    "rb",
    "lua",
    "sql",
    "c",
    "h",
    "cpp",
    "hpp",
    "yaml",
    "yml",
    "toml",
    "awk",
    "css",
    "scss",
    "html",
    "htm",
    "xml",
    "jsonc",
    "psd1",
    "kt",
    "cc",
    "csproj",
    "props",
    "targets",
    "tmpl",
]


def load_census():
    import importlib.util

    spec = importlib.util.spec_from_file_location("_census_under_test", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class SharedExtensionList(unittest.TestCase):
    def test_one_file_per_listed_extension_is_selected_and_txt_is_not(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        for ext in UNION:
            (tmp / f"f.{ext}").write_text("x\n")
        (tmp / "notes.txt").write_text("x\n")
        census = load_census()
        found = census.tracked_files([tmp])
        self.assertEqual(sorted(p.name for p in found), sorted(f"f.{e}" for e in UNION))

    def test_dotfile_upper_case_and_shebang_scripts_are_selected(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        files = {
            ".editorconfig": "root = true\n",
            "UPPER.CSS": "a { }\n",
            "tool": "#!/usr/bin/env bash\n",
            "run": "#!/usr/bin/env -S node --no-warnings\n",
            "gen": "#!/usr/bin/python3\n",
            "dsh": "#!/bin/dash\n",
            "old": "#!/usr/bin/perl\n",
            "NOTES": "x\n",
            "tool.bak": "#!/bin/sh\n",
        }
        for name, text in files.items():
            (tmp / name).write_text(text)
        found = load_census().tracked_files([tmp])
        self.assertEqual(
            sorted(p.name for p in found),
            [".editorconfig", "UPPER.CSS", "dsh", "gen", "run", "tool"],
        )

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_a_shebang_script_is_counted_with_its_interpreters_lexer(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        census = load_census()
        cases = {
            "tool": ("#!/bin/sh\nx=1 # a\n[[ $x =~ ^(#|a) ]]\n", "Bash", 1),
            "run": (
                "#!/usr/bin/env node\nconst r = (p) => /a\\/b/.test(p); // a\n",
                "JavaScript",
                1,
            ),
            "gen": ("#!/usr/bin/env python3\nx = 1  # a\n", "Python", 1),
        }
        for name, (text, language, comments) in cases.items():
            with self.subTest(name=name):
                (tmp / name).write_text(text)
                counts = census.pygments_counts(tmp / name)
                self.assertEqual(
                    (counts["language"], counts["comment_lines"]), (language, comments)
                )

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_msbuild_files_are_read_as_xml(self):
        census = load_census()
        for name in ("a.csproj", "Directory.Packages.props", "Directory.Build.targets"):
            with self.subTest(name=name):
                self.assertEqual(census.lexer_for(name, "<Project />\n").name, "XML")

    def test_a_template_target_drops_the_suffix_and_maps_chezmoi_prefixes(self):
        census = load_census()
        cases = {
            "dot_zshrc.tmpl": ".zshrc",
            "a.yaml.tmpl": "a.yaml",
            "private_executable_dot_x.sh.tmpl": ".x.sh",
            "readonly_empty_dot_y.tmpl": ".y",
            "modify_private_dot_bashrc.tmpl": ".bashrc",
            "run_once_before_install.sh.tmpl": "install.sh",
            "run_onchange_after_z.tmpl": "z",
            "dot_run_me.tmpl": ".run_me",
            "create_dot_foo.tmpl": ".foo",
            "encrypted_private_dot_k.tmpl": ".k",
            "literal_run_x.tmpl": "run_x",
            "executable_literal_dot_y.tmpl": "dot_y",
        }
        for source, target in cases.items():
            with self.subTest(source=source):
                self.assertEqual(census.template_target(source), target)

    def test_blanked_actions_keep_every_other_character_in_place(self):
        census = load_census()
        text = (
            'a {{ "}}" }} b\n{{- if\n .x -}}\nc {{/* }} */}} d {{ `}}` }}e\nf {{ open'
        )
        want = (
            "a "
            + " " * 10
            + " b\n"
            + " " * 6
            + "\n"
            + " " * 7
            + "\nc "
            + " " * 12
            + " d "
            + " " * 9
            + "_e\nf "
            + " " * 7
        )
        self.assertEqual(census.blank_actions(text), want)

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_a_template_is_counted_as_its_target_never_as_cheetah(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        census = load_census()
        cases = {
            "private_dot_x.sh.tmpl": (
                '{{ if eq .chezmoi.os "darwin" }}\n# a\n{{- /* # b */ -}}\nx={{ .x }} # c\n{{ end }}\n',
                "Bash",
                2,
            ),
            "a.yaml.tmpl": ("k: {{ .v }} # a\n", "YAML", 1),
            "run_once_setup.tmpl": (
                "#!/usr/bin/env python3\nx = {{ .n }}  # a\n",
                "Python",
                1,
            ),
        }
        for name, (text, language, comments) in cases.items():
            with self.subTest(name=name):
                (tmp / name).write_text(text)
                counts = census.pygments_counts(tmp / name)
                self.assertEqual(
                    (counts["language"], counts["comment_lines"]), (language, comments)
                )
        for name in ("notes.tmpl", "x.tmpl.tmpl"):
            with self.subTest(name=name):
                self.assertIsNone(census.lexer_for(name, "#if x\n"))

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_a_template_shebang_on_its_first_rendered_line_is_no_comment(self):
        import importlib.util

        spec = importlib.util.spec_from_file_location("_lexer_under_test", LEXER)
        lexer = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(lexer)
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, tmp)
        census = load_census()
        cases = {
            "run_x.sh.tmpl": (
                '{{ if ne .chezmoi.os "windows" -}}\n#!/bin/bash\nx=1 # a\n{{ end -}}\n',
                "Bash",
                {3},
            ),
            "executable_x.tmpl": (
                "{{- /* doc */ -}}\n{{ $v := 1 -}}\n#!/usr/bin/env python3\nx = 1  # a\n",
                "Python",
                {4},
            ),
            "dot_x.sh.tmpl": ("{{ .a }}\nx=1\n#!/bin/bash\n", "Bash", {3}),
            "executable_y.tmpl": (
                "{{- if .w -}}\n#!/bin/sh\nexec x\n{{- else -}}\n#!/usr/bin/env bash\nx=1 # a\n{{ end }}\n",
                "Bash",
                {6},
            ),
            "run_z.sh.tmpl": (
                "#!/bin/bash\necho a\n{{ if .a }}\necho b\n{{ else }}\n#! c\n{{ end }}\n",
                "Bash",
                {6},
            ),
            "executable_w.tmpl": (
                "{{- if .a -}}\n#!/bin/sh\n{{- if .b }}\nx\n{{- else }}\n#! c\n{{ end }}\n"
                "{{- else -}}\n#!/bin/bash\n{{ end }}\n",
                "Bash",
                {6},
            ),
            "run_v.sh.tmpl": (
                "{{ if .a }}#!/bin/sh{{ else }}#!/bin/bash{{ end }}\nx=1 # a\n",
                "Bash",
                {2},
            ),
            "modify_dot_c.json.tmpl": ("#!/bin/sh\nx=1 # a\n", "Bash", {2}),
        }
        for name, (text, language, comment_lines) in cases.items():
            with self.subTest(name=name):
                (tmp / name).write_text(text)
                counts = census.pygments_counts(tmp / name)
                self.assertEqual(
                    (counts["language"], counts["comment_lines"]),
                    (language, len(comment_lines)),
                )
                found, _ = lexer.extract_pygments_comments(
                    name, text, text.count("\n") + 1
                )
                self.assertEqual(set(found), comment_lines)
        crlf = "x = 1\r\n# a\r\ny = 2  # b\r\n"
        found, only = lexer.extract_pygments_comments("a.py", crlf, 4)
        self.assertEqual((found, only), ({2: " a", 3: " b"}, {2}))
        for name, text in (
            ("modify_dot_c.json.tmpl", '{\n  // a\n  "k": 1\n}\n'),
            ("symlink_dot_x.sh.tmpl", "# a\n"),
        ):
            with self.subTest(name=name):
                self.assertIsNone(census.lexer_for(name, text))

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_a_template_rendering_to_a_file_outside_the_list_is_not_read(self):
        census = load_census()
        cases = {
            "README.md.tmpl": "# T\n\n```bash\nx=1 # a note\n```\n",
            "config.json.tmpl": '{\n  // a note\n  "a": {{ .a }}\n}\n',
            "x.ini.tmpl": "; a note\n",
            "dot_zshrc.tmpl": "x=1 # a note\n",
            "x.tmpl.tmpl": "#!/bin/sh\nx=1 # a note\n",
            "run_once_setup.tmpl": "x=1 # a note\n",
        }
        for name, text in cases.items():
            with self.subTest(name=name):
                self.assertIsNone(census.lexer_for(name, text))

    def test_missing_extension_list_exits_4_naming_its_path(self):
        lone = Path(tempfile.mkdtemp())
        self.addCleanup(rmtree_force, lone)
        shutil.copy(SCRIPT, lone / "comment-census.py")
        (lone / "m.py").write_text(MOD_PY)
        p = subprocess.run(  # noqa: S603  # invokes script under test with sys.executable
            [sys.executable, str(lone / "comment-census.py"), str(lone)],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(p.returncode, 4, p.stderr)
        self.assertIn(str(lone / "code-extensions.txt"), p.stderr)
        self.assertEqual(p.stdout, "")


if __name__ == "__main__":
    unittest.main(verbosity=2)
