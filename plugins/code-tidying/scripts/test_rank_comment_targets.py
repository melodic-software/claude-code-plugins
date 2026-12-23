#!/usr/bin/env python3
"""Black-box tests for rank-comment-targets.py on a synthetic repository.

Asserts the gates (administrative, generated, size floor, bot commits,
byte-identical copies), the ordering the formula is meant to produce, the
shallow-clone degradation notice, and the bounded drift column.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

SCRIPT = Path(__file__).with_name("rank-comment-targets.py")
GIT = shutil.which("git") or "git"


def load_script():
    """The hyphenated subject loaded as a module, for its internal helpers."""
    import importlib.util

    spec = importlib.util.spec_from_file_location("rank_targets", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def pygments_present() -> bool:
    try:
        import pygments  # noqa: F401
    except ImportError:
        return False
    return True


def git(repo: Path, *args: str, env: dict | None = None) -> str:
    e = {k: v for k, v in os.environ.items() if not k.startswith("GIT_CONFIG")}
    e.update(
        {
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "dev",
            "GIT_AUTHOR_EMAIL": "d@x",
            "GIT_COMMITTER_NAME": "dev",
            "GIT_COMMITTER_EMAIL": "d@x",
        }
    )
    if env:
        e.update(env)
    return subprocess.run(  # noqa: S603
        [GIT, "-C", str(repo), *args],
        capture_output=True,
        text=True,
        check=True,
        env=e,
    ).stdout


def commit(repo: Path, msg: str, author: str = "dev", days_ago: int = 1) -> None:
    ts = str(int(time.time()) - days_ago * 86400)
    git(repo, "add", "-A")
    git(
        repo,
        "commit",
        "-q",
        "-m",
        msg,
        env={
            "GIT_AUTHOR_NAME": author,
            "GIT_COMMITTER_NAME": author,
            "GIT_AUTHOR_DATE": ts,
            "GIT_COMMITTER_DATE": ts,
        },
    )


def commented(n_lines: int, comments: int) -> str:
    body = ["x=1" for _ in range(n_lines - comments)]
    return (
        "#!/usr/bin/env bash\n"
        + "\n".join(f"# comment {i}" for i in range(comments))
        + "\n"
        + "\n".join(body)
        + "\n"
    )


def build(repo: Path) -> None:
    git(repo, "init", "-q", "-b", "main")
    (repo / ".gitattributes").write_text("gen.sh linguist-generated\n")
    (repo / "hot.sh").write_text(commented(40, 12))
    (repo / "cold.sh").write_text(commented(40, 12))
    (repo / "plain.sh").write_text(commented(40, 0))
    (repo / "tiny.sh").write_text(commented(5, 3))
    (repo / "gen.sh").write_text(commented(40, 12))
    (repo / "CHANGELOG.md").write_text("# log\n")
    (repo / ".claude" / "hooks").mkdir(parents=True)
    (repo / ".claude" / "hooks" / "guard.sh").write_text(
        commented(40, 11) + "# guard\n"
    )
    (repo / ".claude" / "hooks" / "other.sh").write_text(
        commented(40, 10) + "# other\n"
    )
    (repo / "copy-a.sh").write_text(commented(40, 6))
    (repo / "copy-b.sh").write_text(commented(40, 6))
    (repo / "user.sh").write_text(
        "#!/usr/bin/env bash\nsource hot.sh\nsource hot.sh\n" + "x=1\n" * 30
    )
    commit(repo, "init", days_ago=400)
    for i in range(4):
        (repo / "hot.sh").write_text(commented(40, 12).replace("x=1", f"x={i}", 5))
        (repo / "plain.sh").write_text(commented(40, 0).replace("x=1", f"x={i}", 5))
        commit(repo, f"churn {i}", days_ago=10 * (i + 1))
    (repo / "hot.sh").write_text(commented(40, 12).replace("x=1", "x=9", 20))
    commit(repo, "bot sweep", author="dependabot[bot]", days_ago=2)


@unittest.skipUnless(pygments_present(), "pygments not installed")
class Ranking(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp())
        cls.addClassCleanup(shutil.rmtree, cls.tmp)
        cls.repo = cls.tmp / "repo"
        cls.repo.mkdir()
        build(cls.repo)
        stub = cls.tmp / "no-scc"
        stub.mkdir()
        (stub / "scc").write_text("#!/bin/sh\nexit 1\n")
        (stub / "scc").chmod(0o755)
        cls.env = {**os.environ, "PATH": f"{stub}{os.pathsep}{os.environ['PATH']}"}

    def run_rank(
        self, *args: str, cwd: Path | None = None
    ) -> subprocess.CompletedProcess:
        return subprocess.run(  # noqa: S603
            [sys.executable, str(SCRIPT), "--json", "--drift-top", "2", *args],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(cwd or self.repo),
            env=self.env,
        )

    def test_gates_and_collapse(self):
        p = self.run_rank()
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        paths = [r["path"] for r in rep["rows"]]
        self.assertNotIn("gen.sh", paths)
        self.assertNotIn("tiny.sh", paths)
        self.assertNotIn("CHANGELOG.md", paths)
        self.assertNotIn("copy-b.sh", paths)
        copy = next(r for r in rep["rows"] if r["path"] == "copy-a.sh")
        self.assertEqual(copy["instances"], 2)
        self.assertEqual(rep["gated"]["byte-identical copies collapsed"], 1)
        self.assertGreaterEqual(rep["gated"]["generated"], 1)

    def test_override_exclusions_lifts_only_the_administrative_gate(self):
        admin = str(Path(".claude/hooks/guard.sh"))
        default_paths = [r["path"] for r in json.loads(self.run_rank().stdout)["rows"]]
        self.assertNotIn(admin, default_paths)

        rep = json.loads(self.run_rank("--override-exclusions").stdout)
        lifted_paths = [r["path"] for r in rep["rows"]]
        self.assertIn(admin, lifted_paths)
        self.assertNotIn("gen.sh", lifted_paths)
        self.assertNotIn("tiny.sh", lifted_paths)
        self.assertNotIn("CHANGELOG.md", lifted_paths)

    def test_allow_path_lifts_only_named_admin_files(self):
        guard = str(Path(".claude/hooks/guard.sh"))
        other = str(Path(".claude/hooks/other.sh"))
        default_paths = [r["path"] for r in json.loads(self.run_rank().stdout)["rows"]]
        self.assertNotIn(guard, default_paths)
        self.assertNotIn(other, default_paths)

        named = [
            r["path"]
            for r in json.loads(self.run_rank("--allow-path", guard).stdout)["rows"]
        ]
        self.assertIn(guard, named)
        self.assertNotIn(other, named)
        self.assertNotIn("gen.sh", named)

    def test_allow_path_keeps_the_leading_dot(self):
        lifted = load_script().admin_gate_lifted
        self.assertFalse(lifted(".claude/a.sh", ["claude/**"], False))
        self.assertTrue(lifted(".claude/a.sh", ["./.claude/**"], False))

    def test_churn_counts_a_non_ascii_path(self):
        mod = load_script()
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        git(tmp, "init", "-q", "-b", "main")
        (tmp / "été.sh").write_text("x=1\n", encoding="utf-8")
        commit(tmp, "init")
        old = Path.cwd()
        os.chdir(tmp)
        try:
            _, raw, _ = mod.churn_inputs(24, 90.0, time.time())
        finally:
            os.chdir(old)
        self.assertEqual(raw, {"été.sh": 1.0})

    def test_ordering_needs_both_exposure_and_payload(self):
        rep = json.loads(self.run_rank().stdout)
        score = {r["path"]: r["score"] for r in rep["rows"]}
        self.assertGreater(score["hot.sh"], score["cold.sh"], score)
        self.assertEqual(score["plain.sh"], 0.0, score)
        self.assertEqual(rep["rows"][0]["path"], "hot.sh", rep["rows"][:3])

    def test_bot_commits_do_not_count_as_churn(self):
        rep = json.loads(self.run_rank().stdout)
        hot = next(r for r in rep["rows"] if r["path"] == "hot.sh")
        self.assertEqual(hot["raw_churn"], 81, hot)

    def test_fan_in_counts_other_files_references(self):
        rep = json.loads(self.run_rank().stdout)
        hot = next(r for r in rep["rows"] if r["path"] == "hot.sh")
        self.assertGreaterEqual(hot["fan_in"], 2, hot)

    def test_fan_in_matches_word_boundaries_with_punctuation_and_hyphens(self):
        mod = load_script()
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        git(tmp, "init", "-q", "-b", "main")
        (tmp / "hot.sh").write_text("#!/usr/bin/env bash\necho ok\n")
        (tmp / "doc.md").write_text(
            "See hot.sh. Also hot.sh-based and --hot.sh, but not my_hot.sh, hot.sh2, or hot.sh_x.\n"
        )
        commit(tmp, "init")
        old = Path.cwd()
        os.chdir(tmp)
        try:
            got = mod.fan_in(["hot.sh"], (set(), set(), []))
        finally:
            os.chdir(old)
        self.assertEqual(got["hot.sh"], 3, got)

    def test_drift_column_is_bounded_to_top_rows(self):
        rep = json.loads(self.run_rank().stdout)
        with_drift = [r for r in rep["rows"] if "comment_age_vs_code_days" in r]
        self.assertEqual(len(with_drift), 2, [r["path"] for r in with_drift])
        self.assertTrue(rep["reading_order_not_evidence"])

    def test_shallow_clone_degrades_with_notice(self):
        shallow = self.tmp / "shallow"
        subprocess.run(  # noqa: S603
            [GIT, "clone", "-q", "--depth", "1", f"file://{self.repo}", str(shallow)],
            check=True,
            capture_output=True,
            env={
                **{
                    k: v
                    for k, v in os.environ.items()
                    if not k.startswith("GIT_CONFIG")
                },
                "GIT_CONFIG_GLOBAL": os.devnull,
                "GIT_CONFIG_NOSYSTEM": "1",
            },
        )
        p = self.run_rank(cwd=shallow)
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertTrue(rep["shallow_clone"])
        text = subprocess.run(  # noqa: S603
            [sys.executable, str(SCRIPT), "--drift-top", "0"],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(shallow),
        ).stdout
        self.assertIn("shallow clone", text)
        self.assertIn("READING ORDER, NOT EVIDENCE", text)

    def test_outside_git_exits_1(self):
        p = self.run_rank(cwd=self.tmp)
        self.assertEqual(p.returncode, 1, p.stderr)

    def test_repo_flag_ranks_target_directory_from_outside(self):
        p = self.run_rank("--repo", str(self.repo), cwd=self.tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertEqual(rep["rows"][0]["path"], "hot.sh", rep["rows"][:3])

    def test_repo_flag_non_directory_exits_2(self):
        p = self.run_rank("--repo", str(self.tmp / "does-not-exist"), cwd=self.tmp)
        self.assertEqual(p.returncode, 2, p.stderr)
        self.assertIn("--repo", p.stderr)

    def test_repo_flag_non_git_directory_exits_1(self):
        plain = self.tmp / "not-a-repo"
        plain.mkdir(exist_ok=True)
        p = self.run_rank("--repo", str(plain), cwd=self.repo)
        self.assertEqual(p.returncode, 1, p.stderr)

    @unittest.skipUnless(shutil.which("scc"), "scc not installed")
    def test_defaults_to_scc_layer_when_scc_is_installed(self):
        p = subprocess.run(  # noqa: S603
            [
                sys.executable,
                str(SCRIPT),
                "--repo",
                str(self.repo),
                "--json",
                "--drift-top",
                "0",
            ],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(self.tmp),
        )
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertEqual(rep["sources"]["lines"], "scc", rep["sources"])
        self.assertIsNone(rep["sources"]["bytes"], rep["sources"])

    def test_falls_back_to_pygments_when_scc_fails_or_is_absent(self):
        p = self.run_rank("--repo", str(self.repo), cwd=self.tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        rep = json.loads(p.stdout)
        self.assertEqual(rep["sources"]["lines"], "pygments", rep["sources"])

        from unittest import mock

        mod = load_script()
        old = Path.cwd()
        os.chdir(self.repo)
        try:
            with mock.patch.object(mod.shutil, "which", return_value=None):
                _, sources = mod.census_records()
        finally:
            os.chdir(old)
        self.assertEqual(sources["bytes"], "pygments", sources)

    @unittest.skipIf(shutil.which("scc"), "scc on PATH supplies the count layer")
    def test_no_layer_relays_the_census_install_hint(self):
        """Exit 3 must say why. It used to exit with stdout AND stderr empty.

        The census names the missing analyzer and the install command on stderr;
        the no-layer branch here dropped it, leaving a caller unable to tell a
        missing layer from a tree with nothing to rank.
        """
        blocked = self.tmp / "blocked"
        blocked.mkdir(exist_ok=True)
        (blocked / "pygments.py").write_text(
            'raise ImportError("blocked so the no-layer path is reachable")\n',
            encoding="utf-8",
        )
        env = dict(os.environ)
        env["PYTHONPATH"] = str(blocked) + os.pathsep + env.get("PYTHONPATH", "")
        p = subprocess.run(  # noqa: S603
            [sys.executable, str(SCRIPT)],
            capture_output=True,
            text=True,
            check=False,
            cwd=str(self.repo),
            env=env,
        )
        self.assertEqual(p.returncode, 3, p.stderr)
        self.assertNotEqual(p.stderr.strip(), "", "exit 3 must not be silent")
        self.assertIn("pygments", p.stderr)


class RankNormalization(unittest.TestCase):
    """Ties share one rank, so path spelling never moves a score."""

    @staticmethod
    def rank_norm():
        return load_script().rank_norm

    def test_all_equal_values_share_the_midpoint(self):
        self.assertEqual(
            self.rank_norm()({"a": 1.0, "b": 1.0, "c": 1.0}),
            {"a": 0.5, "b": 0.5, "c": 0.5},
        )

    def test_partial_tie_takes_the_mean_rank(self):
        self.assertEqual(
            self.rank_norm()({"b": 1.0, "a": 1.0, "c": 2.0}),
            {"a": 0.25, "b": 0.25, "c": 1.0},
        )

    def test_distinct_values_span_zero_to_one(self):
        self.assertEqual(
            self.rank_norm()({"a": 3.0, "b": 1.0, "c": 2.0}),
            {"b": 0.0, "c": 0.5, "a": 1.0},
        )


class CommentLineNumbers(unittest.TestCase):
    """Drift extraction must use the census comment predicate, including String.Doc."""

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_docstring_lines_count_ordinary_strings_do_not(self):
        mod = load_script()
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        src = tmp / "mixed.py"
        src.write_text(
            'x = "not a comment"\n"""doc line"""\ndef f():\n    pass\n',
            encoding="utf-8",
        )
        lines = mod.comment_line_numbers(str(src))
        self.assertIn(2, lines)
        self.assertNotIn(1, lines)
        self.assertNotIn(3, lines)

    @unittest.skipUnless(pygments_present(), "pygments not installed")
    def test_files_are_read_by_the_census_lexer_choice(self):
        mod = load_script()
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        cases = {
            "dot_x.sh.tmpl": (
                "{{ if .a }}\n#if not cheetah\n{{ end }}\nx=1 # a\n",
                {2, 4},
            ),
            "a.cs": ("// a\nint x;\n", {1}),
            "a.csproj": ("<Project>\n<!-- a -->\n</Project>\n", {2}),
        }
        for name, (text, want) in cases.items():
            with self.subTest(name=name):
                (tmp / name).write_text(text, encoding="utf-8")
                self.assertEqual(mod.comment_line_numbers(str(tmp / name)), want)


if __name__ == "__main__":
    unittest.main(verbosity=2)
