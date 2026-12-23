# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Shared concern values, file/history readers, checkout config/standards, and cache tests."""

from __future__ import annotations

import contextlib
import io
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from typing import Any, ClassVar
from unittest import mock

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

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
del _leaked_git_var
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_config as policy_config  # noqa: E402
import babysit_merge_policy_config_read as policy_config_read  # noqa: E402
import babysit_merge_policy_gh as policy_gh  # noqa: E402
import babysit_merge_policy_standards as policy_standards  # noqa: E402
import babysit_merge_policy_yaml as policy_yaml  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    IDENTITY,
    MAIN_SHA,
    PIPELINE,
    REPO,
    SHA,
    SOURCE_CONTROL,
    STANDARDS_REPO,
    STANDARDS_SHA,
    TEAM_YAML,
    GhFake,
    config_fake,
    file_payload,
    standards_cleared,
)
from babysit_util import CommandOptions  # noqa: E402


class ConcernValuesAnswers(unittest.TestCase):
    """The shared YAML reader runs once per document and key list in a
    process: `read_config_at` reads the same few config texts at hundreds of
    commits per gate run."""

    def setUp(self) -> None:
        self.argvs: list[list[str]] = []
        self.fail = False
        real = policy_gh.run_command

        def counting(argv: list[str], options: Any) -> Any:
            self.argvs.append(argv)
            if self.fail:
                raise OSError("reader unavailable")
            return real(argv, options)

        patcher = mock.patch.object(policy_gh, "run_command", counting)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_a_document_is_read_once(self) -> None:
        keys = [("merge.rung", False), ("merge.authority", False)]
        text = "merge:\n  rung: off\n  authority: pr-merge\n"
        first = policy._concern_values(text, keys)
        second = policy._concern_values(text, keys)
        self.assertEqual(
            first, {"merge.rung": ["off"], "merge.authority": ["pr-merge"]}
        )
        self.assertEqual(second, first)
        self.assertEqual(len(self.argvs), 1, "one parser run serves every key")
        second["merge.rung"].append("x")
        self.assertEqual(policy._concern_values(text, keys), first)
        policy._concern_values("merge:\n  rung: on\n", keys)
        self.assertEqual(len(self.argvs), 2)

    def test_a_rejected_read_is_read_again(self) -> None:
        keys = [("merge.rung", False)]
        text = "merge:\n  rung: rejected-once\n"
        answers = iter([None, {"merge.rung": ["rejected-once"]}])
        with mock.patch.object(
            policy_yaml, "_read_concern_values", lambda *_: next(answers)
        ):
            self.assertIsNone(policy._concern_values(text, keys))
            self.assertEqual(
                policy._concern_values(text, keys), {"merge.rung": ["rejected-once"]}
            )

    def test_a_failed_read_is_read_again(self) -> None:
        keys = [("merge.rung", False)]
        text = "merge:\n  rung: retried\n"
        self.fail = True
        with self.assertRaises(policy.PolicyReadError):
            policy._concern_values(text, keys)
        self.fail = False
        self.assertEqual(
            policy._concern_values(text, keys), {"merge.rung": ["retried"]}
        )
        self.assertEqual(len(self.argvs), 2)

    def test_a_given_runner_reads_every_time(self) -> None:
        keys = [("merge.rung", False)]
        text = "merge:\n  rung: given\n"
        policy._concern_values(text, keys, run=policy_gh.run_command)
        policy._concern_values(text, keys, run=policy_gh.run_command)
        self.assertEqual(len(self.argvs), 2)


class ConcernValuesMatchTheSharedReader(unittest.TestCase):
    """A pin: `_read_concern_values` parses a document once and selects every
    key, and must answer as `parse-concern-value.sh --strict [--list]` run per
    key does, each run's output read as text: exit 3 or a separator
    character in any value is a rejection (None), any other failure raises."""

    KEYS: ClassVar[list[Any]] = [
        ("a", False),
        ("a.b", False),
        ("l", True),
        ("l.0", False),
        ("s", False),
        ("q", False),
        ("absent", False),
        ("absent", True),
    ]
    DOCUMENTS: ClassVar[dict[str, Any]] = {
        "empty": "",
        "no trailing newline": "a:\n  b: x/\nl:\n  - one/\n  - two//",
        "trailing blank lines": "a:\n  b: x\n\n\n",
        "repeated key": "a:\n  b: 1\n  b: 2\n",
        "unclosed flow sequence": "l: [a, b\n",
        "tab indent": "a:\n\tb: 1\n",
        "crlf": "a:\r\n  b: x\r\nl:\r\n  - one\r\n  - two\r\n",
        "carriage return inside a value": "s: one\rtwo\nq: x\n",
        "tab escape": 's: "x\\ty"\n',
        "next line": "s: a\u0085b\n",
        "line separator": "s: a\u2028b\n",
        "nul": "s: a\x00b\nq: c\n",
        "quoted hash": 'q: "a # b"\ns: c # comment\n',
        "slashes": "s: a/\nq: a//\nl:\n  - /\n  - x/\n",
        "mapping item": "l:\n  - a\n  - name: n\n",
        "empty values": 's: ""\nq:\nl: []\n',
    }

    @staticmethod
    def per_key(text: str, keys: list[tuple[str, bool]]) -> Any:
        bash = policy._shared_bash("reader")
        values: dict[str, list[str]] = {}
        with tempfile.TemporaryDirectory() as tmp:
            document = pathlib.Path(tmp) / "concern.yaml"
            document.write_text(text, encoding="utf-8")
            for key, as_list in keys:
                proc = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
                    [bash, str(policy.PARSER), "--strict"]
                    + (["--list"] if as_list else [])
                    + [str(document), key],
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    check=False,
                )
                if proc.returncode == 3:
                    return None
                if proc.returncode != 0:
                    return f"exit {proc.returncode}"
                found = [line for line in proc.stdout.split("\n") if line]
                if any(policy._SEPARATOR.search(line) for line in found):
                    return None
                values[key] = found
        return values

    def test_one_parse_answers_as_the_reader_run_per_key(self) -> None:
        live = pathlib.Path(__file__).resolve().parents[6] / policy.CONFIG_PATH
        cases = [(name, text, self.KEYS) for name, text in self.DOCUMENTS.items()]
        cases.append(
            (
                "live pipeline config",
                live.read_text(encoding="utf-8"),
                [
                    ("merge.rung", False),
                    ("merge.agent-identity", False),
                    ("merge.check-inputs", True),
                    ("merge.diff-check.denied-paths", True),
                    (policy.ISSUE_HOLDS_KEY, True),
                ],
            )
        )
        outcomes = set()
        for name, text, keys in cases:
            with self.subTest(name):
                expected = self.per_key(text, keys)
                self.assertNotIsInstance(expected, str, "the reader itself failed")
                outcomes.add("rejected" if expected is None else "read")
                self.assertEqual(
                    policy._read_concern_values(text, keys, policy_gh.run_command),
                    expected,
                )
        self.assertEqual(outcomes, {"read", "rejected"})


class FileContents(unittest.TestCase):
    """The manifest review and the cost hold read each changed manifest or
    workflow once per side, at the pull request's base and head SHAs."""

    PR: ClassVar[dict[str, Any]] = {
        "base": {"sha": "b" * 40},
        "head": {"sha": "c" * 40},
    }

    def setUp(self) -> None:
        policy._TEXT_AT.clear()
        self.addCleanup(policy._TEXT_AT.clear)

    def changed(self, path: str, **kw: Any) -> Any:
        fields = {
            "previous_path": None, "status": "modified", "additions": 1,
            "deletions": 0, "has_patch": True, "mode": "100644", **kw,
        }  # fmt: skip
        return policy.ChangedFile(path=path, **fields)

    def read(self, files, texts):
        calls = []

        def file_at(_owner, _name, path, sha):
            calls.append((path, sha))
            found = texts[(path, sha)]
            if isinstance(found, Exception):
                raise found
            return found

        with mock.patch.object(policy_config_read, "_file_at", side_effect=file_at):
            out = policy.with_contents("o/r", self.PR, tuple(files))
        return out, calls

    def test_each_side_is_read_once_and_cached(self) -> None:
        skill = self.changed("plugins/p/.claude-plugin/plugin.json")
        texts = {
            ("plugins/p/.claude-plugin/plugin.json", "b" * 40): "old",
            ("plugins/p/.claude-plugin/plugin.json", "c" * 40): "new",
        }
        out, calls = self.read([skill, skill, self.changed("docs/x.md")], texts)
        self.assertEqual([f.contents for f in out[:2]], [("old", "new")] * 2)
        self.assertIsNone(out[2].contents)
        self.assertEqual(len(calls), 2)

    def test_the_trusted_actor_list_is_read_on_both_sides(self) -> None:
        path = ".github/standards/trusted-actors/trusted-actors.json"
        texts = {(path, "b" * 40): "old", (path, "c" * 40): "new"}
        out, _ = self.read([self.changed(path)], texts)
        self.assertEqual(out[0].contents, ("old", "new"))

    def test_a_rename_reads_the_base_at_its_previous_path(self) -> None:
        moved = self.changed(
            ".github/workflows/a.yml",
            status="renamed",
            previous_path=".github/workflows/b.yml",
        )
        texts = {
            (".github/workflows/b.yml", "b" * 40): "old",
            (".github/workflows/a.yml", "c" * 40): "new",
        }
        out, _ = self.read([moved], texts)
        self.assertEqual(out[0].contents, ("old", "new"))

    def test_an_added_file_reads_only_its_head(self) -> None:
        added = self.changed(".github/workflows/go.yml", status="added")
        out, calls = self.read([added], {(".github/workflows/go.yml", "c" * 40): "new"})
        self.assertEqual((out[0].contents, len(calls)), ((None, "new"), 1))

    def test_a_path_is_quoted_so_it_cannot_pick_another_ref(self) -> None:
        odd = self.changed(".github/workflows/x?ref=main#.yml")
        quoted = ".github/workflows/x%3Fref%3Dmain%23.yml"
        _out, calls = self.read(
            [odd], {(quoted, "b" * 40): "a", (quoted, "c" * 40): "a"}
        )
        self.assertEqual({path for path, _ in calls}, {quoted})

    def test_any_exception_is_carried_with_its_type(self) -> None:
        skill = self.changed("plugins/p/.claude-plugin/plugin.json")
        texts = {
            ("plugins/p/.claude-plugin/plugin.json", "b" * 40): TypeError("bad payload")
        }
        out, _ = self.read([skill], texts)
        self.assertIsNone(out[0].contents)
        self.assertIn("TypeError", out[0].contents_error)

    def test_a_called_workflow_the_change_leaves_is_read_at_the_base(self) -> None:
        caller: Any = self.changed(
            ".github/workflows/ci.yml",
            contents=(
                "jobs:\n  a:\n    uses: ./.github/workflows/leg.yml\n    with:\n      m: x\n",
                "jobs:\n  a:\n    uses: ./.github/workflows/leg.yml@main\n    with:\n      m: x\n"
                "  b:\n    uses: ./.github/workflows/gone.yml\n    with:\n      m: x\n",
            ),
        )
        texts: dict[tuple[str, str], str | Exception] = {
            (".github/workflows/leg.yml", "b" * 40): "leg",
            (".github/workflows/gone.yml", "b" * 40): TypeError("bad payload"),
        }
        calls: list[tuple[str, str]] = []

        def file_at(_owner: str, _name: str, path: str, sha: str) -> str:
            calls.append((path, sha))
            found = texts[(path, sha)]
            if isinstance(found, Exception):
                raise found
            return found

        policy_mod: Any = policy
        with mock.patch.object(policy_config_read, "_file_at", side_effect=file_at):
            out: Any = policy_mod.called_texts("o/r", self.PR, (caller,))
            no_base: Any = policy_mod.called_texts("o/r", {"base": {}}, (caller,))
        self.assertEqual(
            out,
            (
                (".github/workflows/gone.yml", None),
                (".github/workflows/leg.yml", "leg"),
            ),
        )
        self.assertEqual({sha for _, sha in calls}, {"b" * 40})
        self.assertEqual(
            no_base,
            ((".github/workflows/gone.yml", None), (".github/workflows/leg.yml", None)),
        )

    def test_the_logged_path_cannot_start_a_workflow_command(self) -> None:
        path = ".github/workflows/a\n::set-output name=dispatch::true\nb.yml"
        texts = {(path, "b" * 40): TypeError("bad\n::error::x")}
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.read([self.changed(path)], texts)
        self.assertTrue(err.getvalue())
        self.assertFalse(
            [line for line in err.getvalue().splitlines() if line.startswith("::")]
        )

    def test_a_read_error_is_carried_for_the_scorer(self) -> None:
        skill = self.changed("plugins/p/.claude-plugin/plugin.json")
        texts = {
            ("plugins/p/.claude-plugin/plugin.json", "b" * 40): policy.PolicyReadError(
                "status 502"
            )
        }
        out, _ = self.read([skill], texts)
        self.assertIsNone(out[0].contents)
        self.assertIn("502", out[0].contents_error)


class HistoryReads(unittest.TestCase):
    def git(self, root: pathlib.Path, *args: str) -> str:
        return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t", *args],
            check=True, capture_output=True, text=True,
        ).stdout.strip()  # fmt: skip

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.src = pathlib.Path(tmp.name) / "src"
        self.git(pathlib.Path(tmp.name), "init", "-q", "-b", "main", str(self.src))
        self.git(self.src, "config", "uploadpack.allowFilter", "true")
        (self.src / "f").write_text("one\n", encoding="utf-8")
        self.git(self.src, "add", "f")
        self.git(self.src, "commit", "-q", "-m", "one")
        self.first = self.git(self.src, "rev-parse", "HEAD")
        (self.src / "f").write_text("two\n", encoding="utf-8")
        self.git(self.src, "commit", "-q", "-am", "two")
        self.head = self.git(self.src, "rev-parse", "HEAD")
        self.partial = pathlib.Path(tmp.name) / "partial"
        self.git(
            pathlib.Path(tmp.name), "clone", "-q", "--no-local", "--no-checkout",
            "--filter=blob:none", self.src.as_uri(), str(self.partial),
        )  # fmt: skip

    def test_a_graft_file_does_not_cut_the_history(self) -> None:
        (self.src / ".git" / "info").mkdir(exist_ok=True)
        (self.src / ".git" / "info" / "grafts").write_text(
            self.head + "\n", encoding="utf-8"
        )
        self.assertEqual(policy._git(self.src, "rev-list", "--count", "HEAD"), "2\n")

    def test_a_missing_blob_is_not_lazily_fetched(self) -> None:
        self.assertIsNone(
            policy._git(self.partial, "cat-file", "blob", f"{self.first}:f")
        )

    def test_a_partial_clone_has_no_full_history_root(self) -> None:
        self.assertIsNone(policy._full_history_root(self.partial))
        self.assertEqual(policy._full_history_root(self.src), self.src.resolve())


class LaneIdentity(unittest.TestCase):
    """`lane_identity` names the lane only when the base and the default branch
    head agree, and never reads the pull request's head (#10763)."""

    def _run(self, base_id, main_id, *, base_error=None, main_raises=False):
        base = policy.PipelineConfig(
            SHA, "C2", None, base_id, None, (), None, base_error
        )
        main = policy.PipelineConfig(MAIN_SHA, "C2", None, main_id, None, (), None)
        with (
            mock.patch.object(policy_config, "config_at", return_value=base) as at,
            mock.patch.object(
                policy_config,
                "_default_branch_config",
                side_effect=policy.PolicyReadError("head unreadable")
                if main_raises
                else None,
                return_value=main,
            ),
        ):
            result = policy.lane_identity("owner/repo", SHA)
        at.assert_called_once_with("owner/repo", SHA)
        return result

    def test_agreeing_base_and_default_branch_name_the_lane(self) -> None:
        identity, source = self._run(IDENTITY, IDENTITY.upper())
        self.assertEqual(identity, IDENTITY)
        self.assertIn(SHA, source)

    def test_unset_on_either_side_names_none(self) -> None:
        self.assertIsNone(self._run(IDENTITY, None)[0])
        self.assertIsNone(self._run(None, IDENTITY)[0])
        self.assertIsNone(self._run(None, None)[0])

    def test_differing_identities_name_none(self) -> None:
        self.assertIsNone(self._run(IDENTITY, "other-lane[bot]")[0])

    def test_a_failed_read_names_none(self) -> None:
        self.assertIsNone(self._run(IDENTITY, IDENTITY, base_error="bad yaml")[0])
        self.assertIsNone(self._run(IDENTITY, IDENTITY, main_raises=True)[0])


class ConfigFromTheBaseCheckout(unittest.TestCase):
    """`read_config_at` takes the config files from the checkout
    `CONFIG_CHECKOUT_ENV` names when its HEAD is the commit read, as
    ci-status's hold config checkout is in the merge queue; any other commit,
    and a file the checkout cannot answer, read through the contents API."""

    def setUp(self) -> None:
        tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.checkout = tmp / "base-config"
        self.git(tmp, "init", "-q", str(self.checkout))
        self.enterContext(
            mock.patch.dict(
                os.environ, {policy.CONFIG_CHECKOUT_ENV: str(self.checkout)}
            )
        )

    def git(self, root: pathlib.Path, *args: str) -> str:
        return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t",
             "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", *args],
            check=True, capture_output=True, text=True,
            env={**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"},
        ).stdout.strip()  # fmt: skip

    def commit(self, files: dict[str, str]) -> str:
        for path, text in files.items():
            (self.checkout / path).parent.mkdir(parents=True, exist_ok=True)
            (self.checkout / path).write_text(text)
        self.git(self.checkout, "add", "-A")
        self.git(self.checkout, "commit", "-q", "-m", "config")
        return self.git(self.checkout, "rev-parse", "HEAD")

    def test_the_config_reads_from_the_checkout_with_no_contents_read(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE, TEAM_YAML: SOURCE_CONTROL})
        gh = GhFake().install(self)
        config = policy.read_config_at(REPO, sha)
        self.assertEqual(
            (config.base_sha, config.rung, config.agent_identity, config.loop_merge),
            (sha, "C2", IDENTITY, "c2-mechanical"),
        )
        self.assertIsNone(config.error)
        self.assertEqual(gh.calls, [])

    def test_another_commit_reads_the_contents_api(self) -> None:
        self.commit({policy.CONFIG_PATH: "merge:\n  rung: C1\n"})
        gh = config_fake(self, PIPELINE)
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(config.rung, "C2")
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_a_symlink_in_the_checkout_reads_that_file_through_the_api(self) -> None:
        self.commit({policy.CONFIG_PATH: PIPELINE, "elsewhere.yaml": "x\n"})
        link = self.checkout / TEAM_YAML
        link.parent.mkdir(parents=True, exist_ok=True)
        link.symlink_to("../../elsewhere.yaml")
        self.git(self.checkout, "add", "-A")
        self.git(self.checkout, "commit", "-q", "-m", "link")
        sha = self.git(self.checkout, "rev-parse", "HEAD")
        gh = GhFake().install(self)
        endpoint = f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"
        gh.rest[endpoint] = file_payload(SOURCE_CONTROL)
        config = policy.read_config_at(REPO, sha)
        self.assertEqual((config.rung, config.loop_merge), ("C2", "c2-mechanical"))
        self.assertEqual(gh.calls, [["api", endpoint]])

    def test_a_shallow_sparse_partial_clone_reads_only_its_sparse_files(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE, TEAM_YAML: SOURCE_CONTROL})
        self.git(self.checkout, "config", "uploadpack.allowFilter", "true")
        clone = self.checkout.parent / "sparse"
        self.git(
            self.checkout.parent, "clone", "-q", "--depth", "1", "--filter=blob:none",
            "--sparse", f"file://{self.checkout}", str(clone),
        )  # fmt: skip
        self.git(clone, "sparse-checkout", "set", "--no-cone", f"/{policy.CONFIG_PATH}")
        gh = GhFake().install(self)
        endpoint = f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"
        gh.rest[endpoint] = file_payload(SOURCE_CONTROL)
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: str(clone)}):
            config = policy.read_config_at(REPO, sha)
        self.assertEqual((config.rung, config.loop_merge), ("C2", "c2-mechanical"))
        self.assertEqual(gh.calls, [["api", endpoint]])

    def test_a_directory_inside_another_checkout_is_not_taken(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE})
        inner = self.checkout / "docs"
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: str(inner)}):
            self.assertIsNone(policy._config_checkout(sha))
        self.assertEqual(policy._config_checkout(sha), self.checkout.resolve())

    def test_the_listed_checkout_whose_head_is_the_commit_answers(self) -> None:
        older = self.commit({policy.CONFIG_PATH: "merge:\n  rung: C1\n"})
        other = self.checkout.parent / "tip"
        self.git(
            self.checkout.parent, "clone", "-q", f"file://{self.checkout}", str(other)
        )
        tip = self.commit({policy.CONFIG_PATH: PIPELINE})
        self.git(other, "fetch", "-q", "origin")
        self.git(other, "checkout", "-q", "--detach", tip)
        self.git(self.checkout, "checkout", "-q", "--detach", older)
        listed = os.pathsep.join(["", str(self.checkout), str(other)])
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: listed}):
            self.assertEqual(policy._config_checkout(older), self.checkout.resolve())
            self.assertEqual(policy._config_checkout(tip), other.resolve())
            self.assertIsNone(policy._config_checkout(SHA))

    def test_a_checkout_file_reads_at_its_head_and_nothing_else(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: "merge:\n  rung: C2\n"})
        self.assertEqual(
            policy.checkout_file_at(policy.CONFIG_PATH, sha), "merge:\n  rung: C2\n"
        )
        self.assertIsNone(policy.checkout_file_at("absent.json", sha))
        self.assertIsNone(policy.checkout_file_at(policy.CONFIG_PATH, SHA))
        self.assertIsNone(policy.checkout_file_at(policy.CONFIG_PATH, "main"))

    def test_a_checkout_lacks_only_a_path_absent_from_its_head_tree(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE})
        self.assertTrue(policy.checkout_lacks("absent.json", sha))
        self.assertFalse(policy.checkout_lacks(policy.CONFIG_PATH, sha))
        self.assertFalse(policy.checkout_lacks("absent.json", SHA))
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: ""}):
            self.assertFalse(policy.checkout_lacks("absent.json", sha))

    def test_a_sparse_partial_clone_lacks_only_what_its_tree_lacks(self) -> None:
        sha = self.commit({policy.CONFIG_PATH: PIPELINE, TEAM_YAML: SOURCE_CONTROL})
        self.git(self.checkout, "config", "uploadpack.allowFilter", "true")
        clone = self.checkout.parent / "sparse"
        self.git(
            self.checkout.parent, "clone", "-q", "--depth", "1", "--filter=blob:none",
            "--sparse", f"file://{self.checkout}", str(clone),
        )  # fmt: skip
        self.git(clone, "sparse-checkout", "set", "--no-cone", f"/{policy.CONFIG_PATH}")
        with mock.patch.dict(os.environ, {policy.CONFIG_CHECKOUT_ENV: str(clone)}):
            self.assertFalse(policy.checkout_lacks(TEAM_YAML, sha))
            self.assertTrue(policy.checkout_lacks(policy.TRUSTED_ACTORS_PATH, sha))


class StandardsFromTheJobCheckout(unittest.TestCase):
    """`standards_file` reads the standards file from the job's standards
    checkout (`STANDARDS_CHECKOUT_ENV`) only when its HEAD is the commit the
    API read would use (`standards_sha`); a file the checkout lacks, another
    commit or no checkout reads through the contents API as before."""

    LISTED = '{"version": 1, "actors": [{"id": 7, "login": "octo", "kind": "user"}]}\n'
    CRLF_PATH = "crlf.json"
    CRLF = '{"version": 1,\r\n "actors": []}\r\n'

    def setUp(self) -> None:
        standards_cleared(self)
        tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.checkout = tmp / "standards"
        listed = self.checkout / policy.STANDARDS_TRUSTED_ACTORS
        listed.parent.mkdir(parents=True)
        listed.write_text(self.LISTED)
        (self.checkout / self.CRLF_PATH).write_bytes(self.CRLF.encode())
        env = {
            **os.environ,
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
        }
        for args in (["init", "-q"], ["add", "-A"],
                     ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false",
                      "commit", "-q", "-m", "standards"]):  # fmt: skip
            subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
                [shutil.which("git") or "git", "-C", str(self.checkout), *args],
                check=True,
                env=env,
            )
        self.sha = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(self.checkout), "rev-parse", "HEAD"],
            check=True, capture_output=True, text=True, env=env,
        ).stdout.strip()  # fmt: skip
        self.enterContext(
            mock.patch.dict(
                os.environ,
                {
                    policy.STANDARDS_CHECKOUT_ENV: str(self.checkout),
                    policy.CONFIG_CHECKOUT_ENV: "",
                },
            )
        )
        self.gh = GhFake().install(self)

    def contents(self, path: str, sha: str) -> str:
        return f"repos/{STANDARDS_REPO}/contents/{path}?ref={sha}"

    def test_the_list_at_the_checkout_head_reads_no_contents(self) -> None:
        policy_standards._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        text = policy.standards_file(STANDARDS_REPO, policy.STANDARDS_TRUSTED_ACTORS)
        self.assertEqual(text, self.LISTED)
        self.assertEqual(self.gh.calls, [])

    def test_a_crlf_file_reads_byte_for_byte_as_the_contents_api_reads_it(self) -> None:
        policy_standards._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        local = policy.standards_file(STANDARDS_REPO, self.CRLF_PATH)
        self.assertEqual(self.gh.calls, [])
        endpoint = self.contents(self.CRLF_PATH, self.sha)
        self.gh.rest[endpoint] = file_payload(self.CRLF)
        api = policy._file_at(*STANDARDS_REPO.split("/"), self.CRLF_PATH, self.sha)
        self.assertEqual((local, api), (self.CRLF, self.CRLF))
        blob = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(self.checkout), "hash-object", "--stdin"],
            input=local.encode(), check=True, capture_output=True,
        ).stdout.decode().strip()  # fmt: skip
        committed = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(self.checkout), "rev-parse", f"HEAD:{self.CRLF_PATH}"],
            check=True, capture_output=True, text=True,
        ).stdout.strip()  # fmt: skip
        self.assertEqual(blob, committed)

    def test_a_file_the_checkout_lacks_reads_the_contents_api(self) -> None:
        policy_standards._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        endpoint = self.contents("components/other.json", self.sha)
        self.gh.rest[endpoint] = file_payload("{}\n")
        self.assertEqual(
            policy.standards_file(STANDARDS_REPO, "components/other.json"), "{}\n"
        )
        self.assertEqual(self.gh.calls, [["api", endpoint]])

    def test_another_standards_commit_reads_the_contents_api(self) -> None:
        policy_standards._STANDARDS_SHA[STANDARDS_REPO] = STANDARDS_SHA
        endpoint = self.contents(policy.STANDARDS_TRUSTED_ACTORS, STANDARDS_SHA)
        self.gh.rest[endpoint] = file_payload('{"version": 1, "actors": []}\n')
        text = policy.standards_file(STANDARDS_REPO, policy.STANDARDS_TRUSTED_ACTORS)
        self.assertEqual(text, '{"version": 1, "actors": []}\n')
        self.assertEqual(self.gh.calls, [["api", endpoint]])

    def test_no_standards_checkout_reads_the_contents_api(self) -> None:
        policy_standards._STANDARDS_SHA[STANDARDS_REPO] = self.sha
        endpoint = self.contents(policy.STANDARDS_TRUSTED_ACTORS, self.sha)
        self.gh.rest[endpoint] = file_payload(self.LISTED)
        with mock.patch.dict(os.environ, {policy.STANDARDS_CHECKOUT_ENV: ""}):
            text = policy.standards_file(
                STANDARDS_REPO, policy.STANDARDS_TRUSTED_ACTORS
            )
        self.assertEqual(text, self.LISTED)
        self.assertEqual(self.gh.calls, [["api", endpoint]])


class DefaultBranchFromTheEvent(unittest.TestCase):
    """`DEFAULT_BRANCH_ENV` answers `_default_branch` for the run's own
    repository with no read; any other repository, or a name that is not a
    plain branch name, reads `repos/{repo}`."""

    def read(self, env: dict[str, str]) -> tuple[str, list[list[str]]]:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}"] = {"default_branch": "trunk"}
        with mock.patch.dict(os.environ, env):
            return policy._default_branch(REPO), gh.calls

    def test_the_event_names_the_branch_with_no_read(self) -> None:
        env = {policy.DEFAULT_BRANCH_ENV: "main", "GITHUB_REPOSITORY": REPO.upper()}
        self.assertEqual(self.read(env), ("main", []))

    def test_another_repository_or_a_bad_name_reads_the_api(self) -> None:
        for env in (
            {policy.DEFAULT_BRANCH_ENV: "main", "GITHUB_REPOSITORY": "owner/other"},
            {policy.DEFAULT_BRANCH_ENV: "", "GITHUB_REPOSITORY": REPO},
            {policy.DEFAULT_BRANCH_ENV: "-main", "GITHUB_REPOSITORY": REPO},
            {policy.DEFAULT_BRANCH_ENV: "a..b", "GITHUB_REPOSITORY": REPO},
            {policy.DEFAULT_BRANCH_ENV: "a b", "GITHUB_REPOSITORY": REPO},
        ):
            with self.subTest(env):
                self.assertEqual(self.read(env), ("trunk", [["api", f"repos/{REPO}"]]))


class BaseTipsRemembered(unittest.TestCase):
    """Inside `base_tips_remembered` a branch's tip is read once; outside it
    `remembered_base_tip` reads every time, as `base_tip` does."""

    def setUp(self) -> None:
        self.gh = GhFake().install(self)
        self.endpoint = f"repos/{REPO}/git/ref/heads/main"
        self.gh.rest[self.endpoint] = {"object": {"sha": SHA}}

    def reads(self) -> int:
        return self.gh.calls.count(["api", self.endpoint])

    def test_inside_the_block_the_tip_is_read_once(self) -> None:
        with policy.base_tips_remembered():
            self.assertEqual(policy.base_tip("owner", "repo", "main"), SHA)
            self.assertEqual(policy.remembered_base_tip("owner", "repo", "main"), SHA)
            self.assertEqual(policy.remembered_base_tip("owner", "repo", "main"), SHA)
        self.assertEqual(self.reads(), 1)

    def test_outside_the_block_every_call_reads(self) -> None:
        with policy.base_tips_remembered():
            policy.base_tip("owner", "repo", "main")
        policy.remembered_base_tip("owner", "repo", "main")
        policy.remembered_base_tip("owner", "repo", "main")
        self.assertEqual(self.reads(), 3)


class ListedBaseTip(unittest.TestCase):
    """`base_tip` lists the branch with one unauthenticated `git ls-remote`
    of github.com first, by pr-require-checks.yml's ls-remote rule (one
    refs/heads/<base> line of 40 hex, no tag of the same name); anything else
    reads `git/ref/heads/<base>` over REST as before."""

    OTHER = "b" * 40

    @classmethod
    def setUpClass(cls) -> None:
        """Real `git ls-remote` listings of a throwaway repository: main
        alone, then beside a branch whose name ends in refs/heads/main and an
        annotated tag named main."""
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        src = pathlib.Path(tmp.name) / "src"
        cls.git(pathlib.Path(tmp.name), "init", "-q", "-b", "main", str(src))
        cls.git(src, "commit", "-q", "--allow-empty", "-m", "one")
        cls.sha = cls.git(src, "rev-parse", "HEAD")
        cls.only_main = cls.listing(src, "refs/heads/main", "refs/tags/main")
        cls.none_listed = cls.listing(src, "refs/heads/trunk", "refs/tags/trunk")
        cls.git(src, "branch", "main-next")
        cls.near_name = cls.listing(src, "refs/heads/main-next")
        cls.git(src, "branch", "x/refs/heads/main")
        cls.tail_match = cls.listing(src, "refs/heads/main", "refs/tags/main")
        cls.git(src, "branch", "-D", "x/refs/heads/main")
        cls.git(src, "tag", "-a", "main", "-m", "tag")
        cls.tagged = cls.listing(src, "refs/heads/main", "refs/tags/main")
        cls.peeled = cls.only_main + "".join(
            f"{line}\n"
            for line in subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
                [shutil.which("git") or "git", "ls-remote", "--tags", str(src)],
                check=True, capture_output=True, text=True,
            ).stdout.splitlines()
            if line.endswith("^{}")
        )  # fmt: skip

    @staticmethod
    def git(root: pathlib.Path, *args: str) -> str:
        return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t", *args],
            check=True, capture_output=True, text=True,
        ).stdout.strip()  # fmt: skip

    @staticmethod
    def listing(src: pathlib.Path, *patterns: str) -> str:
        return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "ls-remote", str(src), *patterns],
            check=True, capture_output=True, text=True,
        ).stdout  # fmt: skip

    def setUp(self) -> None:
        self.gh = GhFake().install(self)
        self.endpoint = f"repos/{REPO}/git/ref/heads/main"
        self.gh.rest[self.endpoint] = {"object": {"sha": self.OTHER}}
        self.enterContext(mock.patch.dict(os.environ, {"GH_HOST": "github.com"}))
        self.runs: list[tuple[list[str], CommandOptions]] = []
        self.answer: Any = subprocess.CompletedProcess([], 0, self.only_main, "")

    def test_the_fixtures_are_the_listings_they_name(self) -> None:
        self.assertEqual(self.only_main, f"{self.sha}\trefs/heads/main\n")
        self.assertEqual(self.none_listed, "")
        self.assertEqual(len(self.tail_match.splitlines()), 2)
        self.assertEqual(
            sorted(line.split("\t")[1] for line in self.tagged.splitlines()),
            ["refs/heads/main", "refs/tags/main"],
        )
        self.assertEqual(
            [line.split("\t")[1] for line in self.peeled.splitlines()],
            ["refs/heads/main", "refs/tags/main^{}"],
        )

    def test_a_branch_whose_name_ends_in_the_base_does_not_hide_it(self) -> None:
        self.answer = subprocess.CompletedProcess([], 0, self.tail_match, "")
        self.assertEqual(self.tip(), self.sha)
        self.assertEqual(self.reads(), 0)

    def run_git(
        self, argv: list[str], options: CommandOptions
    ) -> subprocess.CompletedProcess[str]:
        self.runs.append((argv, options))
        if isinstance(self.answer, BaseException):
            raise self.answer
        return self.answer

    def tip(self, base: str = "main") -> str:
        with mock.patch.object(policy_gh, "run_command", self.run_git):
            return policy.base_tip("owner", "repo", base)

    def reads(self) -> int:
        return self.gh.calls.count(["api", self.endpoint])

    def test_a_listed_tip_answers_with_no_rest_read(self) -> None:
        self.assertEqual(self.tip(), self.sha)
        self.assertEqual(self.reads(), 0)
        [(argv, options)] = self.runs
        self.assertEqual(
            argv,
            [
                "git",
                "-c",
                "credential.helper=",
                "ls-remote",
                f"https://github.com/{REPO}",
                "refs/heads/main",
                "refs/tags/main",
            ],
        )
        self.assertEqual(options.allowed_executables, ("git",))
        self.assertEqual(options.env_overrides, {"GIT_TERMINAL_PROMPT": "0"})
        self.assertFalse(options.check)
        self.assertGreater(options.timeout_seconds, 0)

    def test_a_failed_listing_reads_over_rest(self) -> None:
        for answer in (
            subprocess.CompletedProcess([], 128, "", "fatal: could not read Username"),
            RuntimeError("git ls-remote timed out after 30s"),
            RuntimeError("git executable not found on PATH"),
            OSError("exec format error"),
        ):
            with self.subTest(answer=answer):
                self.answer = answer
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.reads(), 4)

    def test_a_listing_with_no_single_hex_head_reads_over_rest(self) -> None:
        sha = self.sha
        for stdout in (
            self.none_listed,
            self.near_name,
            self.only_main + self.only_main.replace(sha, self.OTHER),
            self.only_main.replace(sha, sha.upper()),
            self.only_main.replace(sha, sha[:39]),
        ):
            with self.subTest(stdout=stdout):
                self.answer = subprocess.CompletedProcess([], 0, stdout, "")
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.reads(), 5)

    def test_a_tag_named_like_the_branch_reads_over_rest(self) -> None:
        for stdout in (self.tagged, self.peeled):
            with self.subTest(stdout=stdout):
                self.answer = subprocess.CompletedProcess([], 0, stdout, "")
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.reads(), 2)

    def test_another_gh_host_reads_over_rest_with_no_listing(self) -> None:
        for host in ("ghe.example.com", "github.test"):
            with (
                self.subTest(host=host),
                mock.patch.dict(os.environ, {"GH_HOST": host}),
            ):
                self.assertEqual(self.tip(), self.OTHER)
        self.assertEqual(self.runs, [])
        self.assertEqual(self.reads(), 2)

    def test_an_unset_gh_host_lists_github_com(self) -> None:
        del os.environ["GH_HOST"]
        self.assertEqual(self.tip(), self.sha)
        self.assertEqual(self.reads(), 0)

    def test_a_failed_listing_and_rest_read_fail_closed(self) -> None:
        self.answer = RuntimeError("git ls-remote timed out after 30s")
        self.gh.rest[self.endpoint] = 404
        with self.assertRaises(policy.PolicyReadError):
            self.tip()

    def test_a_listed_tip_is_remembered(self) -> None:
        with policy.base_tips_remembered():
            self.assertEqual(self.tip(), self.sha)
            self.assertEqual(
                policy.remembered_base_tip("owner", "repo", "main"), self.sha
            )
        self.assertEqual(len(self.runs), 1)
        self.assertEqual(self.reads(), 0)


class PassedMainTip(unittest.TestCase):
    """main's tip the workflow step resolved with git ls-remote (MAIN_TIP_SHA)
    answers `_GreenMain.main_tip` and the approval and decision carries'
    tip with no REST read, for its own repository (GITHUB_REPOSITORY) and
    main only; anything else reads `git/ref/heads/<branch>` as before."""

    OTHER = "b" * 40

    def setUp(self) -> None:
        self.gh = GhFake().install(self)
        for branch in ("main", "release"):
            self.gh.rest[f"repos/{REPO}/git/ref/heads/{branch}"] = {
                "object": {"sha": self.OTHER}
            }

    def env(self, **values: str) -> None:
        patcher = mock.patch.dict(os.environ, values)
        patcher.start()
        self.addCleanup(patcher.stop)

    def reads(self) -> list[list[str]]:
        return [c for c in self.gh.calls if "/git/ref/" in c[-1]]

    def test_the_passed_tip_answers_with_no_read(self) -> None:
        self.env(MAIN_TIP_SHA=SHA, GITHUB_REPOSITORY=REPO)
        self.assertEqual(policy._GreenMain("owner", "repo").main_tip(), SHA)
        self.assertEqual(policy.carry_base_tip("owner", "repo", "main"), SHA)
        self.assertEqual(self.reads(), [])

    def test_one_judgment_sees_one_tip_of_main(self) -> None:
        self.env(MAIN_TIP_SHA=SHA, GITHUB_REPOSITORY=REPO)
        with policy.base_tips_remembered():
            self.assertEqual(policy.carry_base_tip("owner", "repo", "main"), SHA)
            self.assertEqual(policy.remembered_base_tip("owner", "repo", "main"), SHA)
        self.assertEqual(self.reads(), [])
        with policy.base_tips_remembered():
            self.assertEqual(
                policy.remembered_base_tip("owner", "repo", "main"), self.OTHER
            )
            self.assertEqual(policy.carry_base_tip("owner", "repo", "main"), self.OTHER)
        self.assertEqual(len(self.reads()), 1)

    def test_another_branch_repository_or_value_reads_the_ref(self) -> None:
        for branch, values in (
            ("release", {"MAIN_TIP_SHA": SHA, "GITHUB_REPOSITORY": REPO}),
            ("main", {"MAIN_TIP_SHA": SHA, "GITHUB_REPOSITORY": "owner/other"}),
            ("main", {"MAIN_TIP_SHA": "main", "GITHUB_REPOSITORY": REPO}),
            ("main", {"MAIN_TIP_SHA": "", "GITHUB_REPOSITORY": REPO}),
        ):
            with self.subTest(branch=branch, values=values):
                self.gh.calls.clear()
                with mock.patch.dict(os.environ, values):
                    self.assertEqual(
                        policy.carry_base_tip("owner", "repo", branch), self.OTHER
                    )
                    if branch == "main":
                        self.assertEqual(
                            policy._GreenMain("owner", "repo").main_tip(), self.OTHER
                        )
                self.assertEqual(len(self.reads()), 2 if branch == "main" else 1)


class CachedPullRequest(unittest.TestCase):
    """`cached_pull_request` serves a record the caller already read only for
    the same repository, number and head; anything else is None, so the
    caller reads it live."""

    def setUp(self) -> None:
        self.path = pathlib.Path(
            self.enterContext(tempfile.TemporaryDirectory()), "pull.json"
        )
        self.record = {
            "number": 7,
            "commits": 2,
            "base": {"ref": "main", "sha": SHA, "repo": {"full_name": REPO}},
            "head": {"ref": "feat/x", "sha": "b" * 40},
        }

    def cached(self, record: Any, head: str = "b" * 40) -> Any:
        self.path.write_text(
            json.dumps(record) if not isinstance(record, str) else record
        )
        return policy.cached_pull_request(str(self.path), REPO.upper(), 7, head)

    def test_the_same_number_and_head_serve_the_record(self) -> None:
        self.assertEqual(self.cached(self.record), self.record)

    def test_any_other_record_reads_live(self) -> None:
        other_repo = {"ref": "main", "sha": SHA, "repo": {"full_name": "owner/other"}}
        for record, head in (
            (self.record, "c" * 40),
            (self.record | {"number": 8}, "b" * 40),
            (self.record | {"number": "7"}, "b" * 40),
            (self.record | {"base": other_repo}, "b" * 40),
            (self.record | {"head": {"sha": "b" * 40}}, "b" * 40),
            ("{not json", "b" * 40),
            ([], "b" * 40),
        ):
            with self.subTest(record=record, head=head):
                self.assertIsNone(self.cached(record, head))
        self.assertIsNone(policy.cached_pull_request(None, REPO, 7, "b" * 40))
        self.assertIsNone(
            policy.cached_pull_request(str(self.path) + ".gone", REPO, 7, "b" * 40)
        )


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
