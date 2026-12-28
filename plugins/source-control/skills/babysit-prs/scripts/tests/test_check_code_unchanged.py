from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from itertools import pairwise
from typing import ClassVar
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_policy as policy
import babysit_merge_policy_history as policy_history
import babysit_verify_evidence as ve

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


def head_of(root: pathlib.Path) -> str:
    git_bin = shutil.which("git")
    assert git_bin is not None
    return subprocess.run(
        [git_bin, "-C", str(root), "rev-parse", "HEAD"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.strip()


class CheckCodeUnchanged(unittest.TestCase):
    root: ClassVar[pathlib.Path]
    commits: ClassVar[dict[str, str]]

    @classmethod
    def setUpClass(cls) -> None:
        cls.root = pathlib.Path(tempfile.mkdtemp(prefix="check-code-"))
        cls.addClassCleanup(shutil.rmtree, cls.root, ignore_errors=True)
        cls.git("init", "-q")
        cls.git("config", "commit.gpgsign", "false")
        cls.git("config", "core.autocrlf", "false")
        cls.commits = {}
        for name, path in (
            ("init", "plugins/source-control/skills/babysit-prs/scripts/a.py"),
            ("init", "docs/conventions/pr-pipeline.yaml"),
            ("init", "package.json"),
            ("init", "shared-files.json"),
            ("init", "lib/parse-concern-value.sh"),
            ("base", "README.md"),
            ("elsewhere", "README.md"),
            ("scripts", "plugins/source-control/skills/babysit-prs/scripts/a.py"),
            ("config", "docs/conventions/pr-pipeline.yaml"),
            (
                "tests",
                "plugins/source-control/skills/babysit-prs/scripts/tests/test_a.py",
            ),
            ("alias", "package.json"),
            ("parser", "shared-files.json"),
            ("starter", "shared-files.mjs"),
            ("prepare", "scripts/prepare-shared-files.sh"),
            ("linker", "scripts/plugin-bundles/link-library.ts"),
            ("wrapper", "lib/parse-concern-value.sh"),
        ):
            file = cls.root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(f"{name}\n")
            cls.git("add", "-A")
            cls.git("commit", "-q", "-m", name)
            cls.commits[name] = head_of(cls.root)

    @classmethod
    def git(cls, *args: str) -> str:
        git_bin = shutil.which("git")
        assert git_bin is not None
        return subprocess.run(
            [
                git_bin,
                "-C",
                str(cls.root),
                "-c",
                "user.name=t",
                "-c",
                "user.email=t@t",
                *args,
            ],
            check=True,
            capture_output=True,
            text=True,
        ).stdout

    def unchanged(self, kept: str, head: str) -> bool:
        self.git("checkout", "-q", "--detach", self.commits[head])
        return policy.check_code_unchanged(kept, root=self.root)

    def test_the_same_commit_or_a_change_elsewhere_allows_reuse(self) -> None:
        self.assertTrue(self.unchanged(self.commits["config"], "config"))
        self.assertTrue(self.unchanged(self.commits["base"], "elsewhere"))

    def test_a_change_to_the_scripts_tests_alone_allows_reuse(self) -> None:
        self.assertTrue(self.unchanged(self.commits["config"], "tests"))

    def test_a_change_to_the_scripts_or_the_pipeline_config_refuses(self) -> None:
        self.assertFalse(self.unchanged(self.commits["elsewhere"], "scripts"))
        self.assertFalse(self.unchanged(self.commits["scripts"], "config"))

    def test_a_change_to_the_config_parser_refuses(self) -> None:
        steps = ("tests", "alias", "parser", "starter", "prepare", "linker")
        for kept, changed in pairwise(steps):
            with self.subTest(changed):
                self.assertFalse(self.unchanged(self.commits[kept], changed))

    def test_a_change_to_the_config_parser_wrapper_refuses(self) -> None:
        self.assertFalse(self.unchanged(self.commits["linker"], "wrapper"))

    def commit_config(self, text: str) -> str:
        (self.root / "docs/conventions/pr-pipeline.yaml").write_bytes(
            text.encode("utf-8")
        )
        self.git("commit", "-q", "--allow-empty", "-am", "edit")
        return head_of(self.root)

    def test_a_comment_or_blank_line_edit_to_the_pipeline_config_allows_reuse(
        self,
    ) -> None:
        body = 'merge:\n  rung: merge\n  why: a repository\'s flow\n  l: [a, "b: c"]\n'
        kept = self.commit_config("# one\n" + body)
        for edited in (
            "# one, reworded\n#  and a second line\n" + body,
            "# one\n\n" + body.replace("merge:\n", "merge:   \n\n"),
            body.replace("  rung", "    # indented comment\n  rung"),
        ):
            with self.subTest(edited):
                self.commit_config(edited)
                self.assertTrue(policy.check_code_unchanged(kept, root=self.root))

    def test_a_value_indentation_or_inline_comment_edit_refuses(self) -> None:
        kept = self.commit_config("merge:\n  rung: merge\n  x: 1\n")
        for edited in (
            "merge:\n  rung: off\n  x: 1\n",
            "merge:\n  rung: merge\nx: 1\n",
            "merge:\n  rung: merge  # note\n  x: 1\n",
        ):
            with self.subTest(edited):
                self.commit_config(edited)
                self.assertFalse(policy.check_code_unchanged(kept, root=self.root))

    def test_a_change_the_config_parser_reads_differently_refuses(self) -> None:
        body = (
            "merge:\n  rung: autonomous\n  diff-check:\n    denied-paths:\n"
            "      - secrets/**\nred-main:\n  confirm-wait-minutes: 30\n"
        )
        kept = self.commit_config(body)
        for edited in (
            body.replace("secrets/**", "secrets/**\xa0"),
            body.replace("30\n", "30\u2028# x\n"),
            body.replace("autonomous", "autonomous\x0b"),
            body.replace("autonomous\n", "autonomous\r# c\n"),
            body + "\x0c# note\n",
        ):
            with self.subTest(edited):
                self.commit_config(edited)
                self.assertFalse(policy.check_code_unchanged(kept, root=self.root))

    def test_a_crlf_only_change_allows_reuse(self) -> None:
        body = "merge:\n  rung: merge\n  x: 1\n"
        kept = self.commit_config(body)
        self.commit_config(body.replace("\n", "\r\n"))
        self.assertTrue(policy.check_code_unchanged(kept, root=self.root))

    def test_a_hash_line_inside_a_block_or_quoted_scalar_is_content(self) -> None:
        for before, after in (
            ("a: one\n  two\n", "a: one\n\n  two\n"),
            ("a: one\n  two\n", "a: one\n  # x\n  two\n"),
            ("- one\n  two\n", "- one\n\n  two\n"),
            ("a: |\n  text\nb: 1\n", "a: |\n  text\n  # more text\nb: 1\n"),
            ("a: >-\n  text\n", "a: >-\n  text\n  # more\n"),
            ('a: "text\n  more"\n', 'a: "text\n  # x\n  more"\n'),
            ("a: 'text\n  more'\n", "a: 'text\n  # x\n  more'\n"),
        ):
            with self.subTest(after):
                kept = self.commit_config(before)
                self.commit_config(after)
                self.assertFalse(policy.check_code_unchanged(kept, root=self.root))

    def test_the_pipeline_config_unreadable_at_the_kept_commit_refuses(self) -> None:
        self.git("checkout", "-q", "--detach", self.commits["config"])
        with mock.patch.object(
            policy_history, "CHECK_CODE_YAML", ("docs/absent.yaml",)
        ):
            self.assertFalse(
                policy.check_code_unchanged(self.commits["config"], root=self.root)
            )

    def test_a_missing_malformed_or_unknown_commit_refuses(self) -> None:
        for kept in ("", "HEAD", "--output=x", "c" * 39, "f" * 40):
            with self.subTest(kept):
                self.assertFalse(self.unchanged(kept, "config"))

    def test_a_guarded_path_missing_at_head_refuses(self) -> None:
        moved = (*policy.CHECK_CODE_PATHS, "docs/conventions/renamed.yaml")
        with mock.patch.object(policy_history, "CHECK_CODE_PATHS", moved):
            self.assertFalse(self.unchanged(self.commits["config"], "config"))

    def test_the_default_root_is_this_repository(self) -> None:
        for path in policy.CHECK_CODE_PATHS:
            self.assertTrue((policy.CHECK_CODE_ROOT / path).exists(), path)
        here = head_of(policy.CHECK_CODE_ROOT)
        self.assertTrue(policy.check_code_unchanged(here))

    def test_the_check_code_command_exits_0_only_for_unchanged_code(self) -> None:
        here = head_of(policy.CHECK_CODE_ROOT)
        for kept, exit_code in ((here, 0), ("f" * 40, 1), ("", 1)):
            with self.subTest(kept):
                self.assertEqual(ve.main(["check-code", "--code-sha", kept]), exit_code)

    def test_a_git_failure_refuses(self) -> None:
        kept = self.commits["config"]
        self.git("checkout", "-q", "--detach", kept)
        self.assertFalse(
            policy.check_code_unchanged(kept, root=self.root / "no-such-dir")
        )
        with mock.patch.object(
            policy_history.subprocess,
            "run",
            side_effect=subprocess.TimeoutExpired("git", 1),
        ):
            self.assertFalse(policy.check_code_unchanged(kept, root=self.root))


if __name__ == "__main__":
    unittest.main()
