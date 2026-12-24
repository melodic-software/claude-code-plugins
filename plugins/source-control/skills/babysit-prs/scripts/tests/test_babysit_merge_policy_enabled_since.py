# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Post-merge floor enabling commit (`enabled_since`) API, local clone, and lane tests."""

from __future__ import annotations

import dataclasses
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime
from typing import Any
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
import babysit_merge_policy_config_read as policy_config_read  # noqa: E402
import babysit_merge_policy_history as policy_history  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    IDENTITY,
    LANE_PIPELINE,
    PIPELINE,
    REPO,
    SHA,
    SOURCE_CONTROL,
    TEAM_YAML,
    GhFake,
    file_payload,
)

DISABLED = "merge:\n  rung: C2\n"
ENABLED = policy.PipelineConfig(SHA, "C2", "local-babysit", IDENTITY, 200, (), None)


class _EnabledSinceMixin:
    HISTORY = (
        f"repos/{REPO}/commits?sha={SHA}"
        "&path=docs%2Fconventions%2Fpr-pipeline.yaml&per_page=100&page=1"
    )

    def commit(self, sha: str, date: str) -> dict[str, Any]:
        return {"sha": sha, "commit": {"committer": {"date": date}}}

    def fake(
        self,
        history: list[dict[str, Any]],
        configs: dict[str, str],
        base: str = SHA,
        clones: tuple[pathlib.Path, ...] = (),
    ) -> GhFake:
        """The commits and contents APIs answering for `base`; `clones` are
        the local clones `enabled_since` may read instead (none by default)."""
        checkouts = mock.patch.object(
            policy_history, "_history_checkouts", return_value=list(clones)
        )
        checkouts.start()
        self.addCleanup(checkouts.stop)
        gh = GhFake().install(self)
        gh.rest[self.HISTORY.replace(SHA, base)] = history
        for sha, text in configs.items():
            gh.rest[f"repos/{REPO}/contents?ref={sha}"] = []
            gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={sha}"] = (
                file_payload(text)
            )
            gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"] = file_payload(
                SOURCE_CONTROL
            )
        return gh


class EnabledSince(_EnabledSinceMixin, unittest.TestCase):
    """The post-merge floor's enabling commit: the oldest commit in the run of
    pipeline-file commits that enable the path."""

    def test_a_later_edit_that_keeps_it_enabled_does_not_move_the_floor(self) -> None:
        older, oldest = "b" * 40, "c" * 40
        self.fake(
            [
                self.commit(SHA, "2026-10-12T00:00:00Z"),
                self.commit(older, "2026-10-11T00:00:00Z"),
                self.commit(oldest, "2026-10-01T00:00:00Z"),
            ],
            {SHA: PIPELINE, older: PIPELINE, oldest: DISABLED},
        )
        self.assertEqual(
            policy.enabled_since(REPO, SHA),
            datetime.fromisoformat("2026-10-11T00:00:00Z"),
        )

    def test_a_base_that_does_not_enable_the_path_has_no_floor(self) -> None:
        self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")], {SHA: DISABLED})
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA)

    def page(self, n: int) -> str:
        return self.HISTORY.replace("&page=1", f"&page={n}")

    def test_an_enabled_run_longer_than_a_page_reads_the_next_page(self) -> None:
        gh = self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")] * 100, {})
        oldest, disabled = "b" * 40, "c" * 40
        gh.rest[self.page(2)] = [
            self.commit(SHA, "2026-10-11T00:00:00Z"),
            self.commit(oldest, "2026-10-02T00:00:00Z"),
            self.commit(disabled, "2026-10-01T00:00:00Z"),
        ]
        off = dataclasses.replace(ENABLED, authority=None, agent_identity=None)
        configs = {SHA: ENABLED, oldest: ENABLED, disabled: off}
        with mock.patch.object(
            policy_config_read,
            "read_config_at",
            side_effect=lambda _, sha: configs[sha],
        ):
            self.assertEqual(
                policy.enabled_since(REPO, SHA),
                datetime.fromisoformat("2026-10-02T00:00:00Z"),
            )

    def test_a_run_ending_on_the_first_page_reads_no_second(self) -> None:
        older, oldest = "b" * 40, "c" * 40
        history = [self.commit(SHA, "2026-10-12T00:00:00Z")] * 98 + [
            self.commit(older, "2026-10-11T00:00:00Z"),
            self.commit(oldest, "2026-10-01T00:00:00Z"),
        ]
        gh = self.fake(history, {SHA: PIPELINE, older: PIPELINE, oldest: DISABLED})
        self.assertEqual(
            policy.enabled_since(REPO, SHA),
            datetime.fromisoformat("2026-10-11T00:00:00Z"),
        )
        self.assertNotIn(self.page(2), [call[1] for call in gh.calls])

    def test_an_enabled_run_longer_than_every_page_has_no_floor(self) -> None:
        gh = self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")] * 100, {})
        for n in range(2, policy.CONFIG_HISTORY_PAGES + 1):
            gh.rest[self.page(n)] = gh.rest[self.HISTORY]
        with (
            mock.patch.object(
                policy_config_read, "read_config_at", return_value=ENABLED
            ),
            self.assertRaisesRegex(policy.PolicyReadError, "more than 5000"),
        ):
            policy.enabled_since(REPO, SHA)
        last = self.page(policy.CONFIG_HISTORY_PAGES)
        self.assertIn(last, [call[1] for call in gh.calls])

    def test_an_unreadable_later_page_has_no_floor(self) -> None:
        gh = self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")] * 100, {})
        gh.rest[self.page(2)] = 502
        with (
            mock.patch.object(
                policy_config_read, "read_config_at", return_value=ENABLED
            ),
            self.assertRaisesRegex(policy.PolicyReadError, "could not be read"),
        ):
            policy.enabled_since(REPO, SHA)

    def test_an_unreadable_history_has_no_floor(self) -> None:
        self.fake(502, {})  # type: ignore[arg-type]
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA)


class LocalEnabledSince(_EnabledSinceMixin, unittest.TestCase):
    """`enabled_since` read from a real local clone holding the base SHA:
    the floor the contents API gives for the same history, with no gh call
    and no 100-commit limit. A clone that is shallow or lacks the base SHA
    leaves the read to the API."""

    commit_record = _EnabledSinceMixin.commit

    def setUp(self) -> None:
        self.tmp = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.clone = self.tmp / "clone"
        self.git(self.tmp, "init", "-q", str(self.clone))
        self.scripts = self.clone / "scripts"
        self.scripts.mkdir()

    def git(
        self, root: pathlib.Path, *args: str, date: str = "", stdin: str | None = None
    ) -> str:
        env = {"GIT_COMMITTER_DATE": date, "GIT_AUTHOR_DATE": date} if date else {}
        return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("git") or "git", "-C", str(root), "-c", "user.name=t", "-c", "user.email=t@t",
             "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", *args],
            check=True, capture_output=True, text=True, input=stdin, env={**os.environ, **env},
        ).stdout.strip()  # fmt: skip

    def commit(self, path: str, text: str | None, date: str) -> str:
        """Commit `text` at `path` (None deletes it) with this committer date."""
        if text is None:
            self.git(self.clone, "rm", "-q", path)
        else:
            (self.clone / path).parent.mkdir(parents=True, exist_ok=True)
            (self.clone / path).write_text(text)
            self.git(self.clone, "add", path)
        self.git(self.clone, "commit", "-q", "-m", date, date=date)
        return self.git(self.clone, "rev-parse", "HEAD")

    def pipeline(self, text: str | None, date: str) -> str:
        return self.commit(policy.CONFIG_PATH, text, date)

    def pipelines(self, series: list[tuple[str, str]]) -> list[str]:
        """The commits `pipeline` makes of each (text, UTC date), oldest first,
        made by one git process and never checked out."""
        ref = self.git(self.clone, "symbolic-ref", "HEAD")
        stream = "".join(
            f"commit {ref}\n"
            f"committer t <t@t> {datetime.fromisoformat(date).timestamp():.0f} +0000\n"
            f"data {len(date) + 1}\n{date}\n\n"
            f"M 100644 inline {policy.CONFIG_PATH}\n"
            f"data {len(text.encode())}\n{text}\n"
            for text, date in series
        )
        self.git(self.clone, "fast-import", "--quiet", stdin=stream)
        return self.git(self.clone, "rev-list", "--reverse", "HEAD").splitlines()

    def local(self) -> GhFake:
        """No API answers: any gh call fails the test."""
        return self.fake(
            [], {}, base="0" * 40, clones=(self.tmp / "none", self.scripts)
        )

    def test_the_floor_matches_the_contents_api_for_the_same_history(self) -> None:
        oldest = self.pipeline(DISABLED, "2026-10-01T00:00:00Z")
        older = self.pipeline(PIPELINE, "2026-10-11T02:00:00+02:00")
        self.commit("README.md", "unrelated", "2026-10-11T12:00:00Z")
        newest = self.pipeline(PIPELINE + "# edit\n", "2026-10-12T00:00:00Z")
        base = self.commit("README.md", "unrelated too", "2026-10-13T00:00:00Z")
        expected = datetime.fromisoformat("2026-10-11T00:00:00Z")
        gh = self.local()
        self.assertEqual(policy.enabled_since(REPO, base), expected)
        self.assertEqual(policy.enabled_since(REPO, base, "local-babysit"), expected)
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, base, "pr-merge")
        self.assertEqual(gh.calls, [])
        self.fake(
            [
                self.commit_record(newest, "2026-10-12T00:00:00Z"),
                self.commit_record(older, "2026-10-11T00:00:00Z"),
                self.commit_record(oldest, "2026-10-01T00:00:00Z"),
            ],
            {newest: PIPELINE + "# edit\n", older: PIPELINE, oldest: DISABLED},
            base=base,
        )
        self.assertEqual(policy.enabled_since(REPO, base), expected)

    def test_a_run_longer_than_a_page_matches_the_paged_api(self) -> None:
        limit = policy.CONFIG_HISTORY_LIMIT
        series = [(DISABLED, "2026-09-01T00:00:00Z")] + [
            (PIPELINE + f"# {n}\n", f"2026-10-01T{n // 60:02}:{n % 60:02}:00Z")
            for n in range(limit + 5)
        ]
        configs = dict(zip(self.pipelines(series), series, strict=True))
        base = next(reversed(configs))
        expected = datetime.fromisoformat("2026-10-01T00:00:00Z")
        gh = self.local()
        self.assertEqual(policy.enabled_since(REPO, base), expected)
        self.assertEqual(gh.calls, [])
        records = [self.commit_record(sha, date) for sha, (_, date) in configs.items()]
        records.reverse()
        texts = {sha: text for sha, (text, _) in configs.items()}
        gh = self.fake(records[:limit], texts, base=base)
        second = self.HISTORY.replace(SHA, base).replace("&page=1", "&page=2")
        gh.rest[second] = records[limit:]
        self.assertEqual(policy.enabled_since(REPO, base), expected)

    def test_the_newest_config_commit_comes_from_the_same_clone(self) -> None:
        self.pipeline(PIPELINE, "2026-10-11T00:00:00Z")
        newest = self.pipeline(PIPELINE + "# edit\n", "2026-10-12T00:00:00Z")
        base = self.commit("README.md", "unrelated", "2026-10-13T00:00:00Z")
        gh = self.local()
        self.assertEqual(policy.newest_config_commit(REPO, base), newest)
        self.assertEqual(gh.calls, [])

    def test_a_deleted_pipeline_file_ends_the_enabled_run(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        self.pipeline(None, "2026-10-05T00:00:00Z")
        base = self.pipeline(PIPELINE, "2026-10-09T00:00:00Z")
        self.local()
        self.assertEqual(
            policy.enabled_since(REPO, base),
            datetime.fromisoformat("2026-10-09T00:00:00Z"),
        )

    def test_more_than_100_enabled_commits_still_have_a_floor(self) -> None:
        *_, base = self.pipelines(
            [
                (
                    f"{PIPELINE}# {n % 2}\n",
                    f"2026-02-01T00:{n // 60:02d}:{n % 60:02d}Z",
                )
                for n in range(101)
            ]
        )
        gh = self.local()
        self.assertEqual(
            policy.enabled_since(REPO, base),
            datetime.fromisoformat("2026-02-01T00:00:00Z"),
        )
        self.assertEqual(gh.calls, [])

    def test_a_shallow_clone_falls_back_to_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        base = self.pipeline(PIPELINE + "# edit\n", "2026-10-11T00:00:00Z")
        shallow = self.tmp / "shallow"
        self.git(
            self.tmp, "clone", "-q", "--depth", "1", self.clone.as_uri(), str(shallow)
        )
        self.fake(
            [self.commit_record(base, "2026-09-01T00:00:00Z")],
            {base: PIPELINE},
            base=base,
            clones=(shallow,),
        )
        self.assertEqual(
            policy.enabled_since(REPO, base),
            datetime.fromisoformat("2026-09-01T00:00:00Z"),
        )

    def test_a_partial_clone_falls_back_to_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        base = self.pipeline(PIPELINE + "# edit\n", "2026-10-11T00:00:00Z")
        self.git(self.clone, "config", "uploadpack.allowFilter", "true")
        partial = self.tmp / "partial"
        self.git(
            self.tmp,
            "clone",
            "-q",
            "--no-checkout",
            "--filter=blob:none",
            self.clone.as_uri(),
            str(partial),
        )
        self.fake(
            [self.commit_record(base, "2026-09-01T00:00:00Z")],
            {base: PIPELINE},
            base=base,
            clones=(partial,),
        )
        self.assertEqual(
            policy.enabled_since(REPO, base),
            datetime.fromisoformat("2026-09-01T00:00:00Z"),
        )

    def cut_history(self) -> tuple[str, Any]:
        """Three pipeline commits and a base; returns the middle commit and
        `_local_history` of the base before anything cuts the history."""
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        middle = self.pipeline(PIPELINE + "# a\n", "2026-10-11T00:00:00Z")
        self.pipeline(PIPELINE + "# b\n", "2026-10-12T00:00:00Z")
        self.base = self.commit("README.md", "unrelated", "2026-10-13T00:00:00Z")
        self.local()
        whole = policy._local_history(self.base)
        assert whole is not None and len(whole[1]) == 3
        return middle, whole

    def test_a_graft_file_does_not_cut_the_history(self) -> None:
        middle, whole = self.cut_history()
        (self.clone / ".git" / "info").mkdir(exist_ok=True)
        (self.clone / ".git" / "info" / "grafts").write_text(f"{middle}\n")
        self.assertEqual(policy._local_history(self.base), whole)

    def test_a_replace_ref_does_not_cut_the_history(self) -> None:
        middle, whole = self.cut_history()
        self.git(self.clone, "replace", "--graft", middle)
        self.assertEqual(policy._local_history(self.base), whole)

    def test_the_base_config_comes_from_the_clone(self) -> None:
        self.commit(TEAM_YAML, SOURCE_CONTROL, "2026-10-01T00:00:00Z")
        base = self.pipeline(PIPELINE, "2026-10-02T00:00:00Z")
        gh = self.local()
        config = policy.read_config_at(REPO, base)
        self.assertEqual(
            (config.authority, config.agent_identity, config.loop_merge),
            ("local-babysit", IDENTITY, "c2-mechanical"),
        )
        self.assertEqual(gh.calls, [])

    def test_a_symlinked_config_reads_the_api_as_before(self) -> None:
        self.commit("docs/source-control.yaml", SOURCE_CONTROL, "2026-10-01T00:00:00Z")
        (self.clone / TEAM_YAML).parent.mkdir(parents=True, exist_ok=True)
        (self.clone / TEAM_YAML).symlink_to("../source-control.yaml")
        self.git(self.clone, "add", TEAM_YAML)
        base = self.pipeline(PIPELINE, "2026-10-02T00:00:00Z")
        gh = self.local()
        api = f"repos/{REPO}/contents/{TEAM_YAML}?ref={base}"
        gh.rest[api] = file_payload(SOURCE_CONTROL)
        config = policy.read_config_at(REPO, base)
        self.assertEqual(config.loop_merge, "c2-mechanical")
        self.assertEqual(gh.calls, [["api", api]])

    def test_a_base_missing_from_the_clone_reads_the_api_not_no_config(
        self,
    ) -> None:
        self.pipeline(DISABLED, "2026-10-01T00:00:00Z")
        gh = self.fake([], {SHA: PIPELINE}, clones=(self.scripts,))
        config = policy.read_config_at(REPO, SHA)
        self.assertEqual(
            (config.authority, config.agent_identity), ("local-babysit", IDENTITY)
        )
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_changed_file_modes_come_from_the_clone(self) -> None:
        base = self.commit("tool.sh", "echo\n", "2026-10-01T00:00:00Z")
        (self.clone / "tool.sh").chmod(0o755)
        self.git(self.clone, "update-index", "--chmod=+x", "tool.sh")
        self.git(self.clone, "commit", "-q", "-m", "x", date="2026-10-02T00:00:00Z")
        head = self.git(self.clone, "rev-parse", "HEAD")
        gh = self.local()
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {
                "filename": "tool.sh",
                "status": "modified",
                "additions": 0,
                "deletions": 0,
            }
        ]
        pr = {
            "number": 7,
            "changed_files": 1,
            "head": {"sha": head},
            "base": {"sha": base},
        }
        files, complete = policy.changed_files(REPO, pr)
        self.assertTrue(complete)
        self.assertEqual(
            [(f.path, f.mode, f.previous_mode) for f in files],
            [("tool.sh", "100755", "100644")],
        )
        blob = self.git(self.clone, "rev-parse", f"{head}:tool.sh")
        self.assertEqual([(f.blob, f.previous_blob) for f in files], [(blob, blob)])
        self.assertEqual([f.diff_read for f in files], [False])
        self.assertEqual(
            gh.calls,
            [
                [
                    "api",
                    f"repos/{REPO}/pulls/7/files?per_page=100",
                    "--paginate",
                    "--slurp",
                ]
            ],
        )

    def test_a_no_patch_file_is_read_from_the_clone_diff_only_as_text(self) -> None:
        base = self.commit("docs/big.md", "old\n", "2026-10-01T00:00:00Z")
        self.commit("docs/big.md", "x" * 4000 + "\n", "2026-10-02T00:00:00Z")
        (self.clone / "tool.bin").write_bytes(b"\0binary\n")
        self.git(self.clone, "add", "tool.bin")
        self.git(self.clone, "commit", "-q", "-m", "y", date="2026-10-03T00:00:00Z")
        head = self.git(self.clone, "rev-parse", "HEAD")
        gh = self.local()
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {"filename": "docs/big.md", "status": "modified", "additions": 1, "deletions": 1},
            {"filename": "tool.bin", "status": "added", "additions": 0, "deletions": 0},
            {
                "filename": "docs/small.md",
                "status": "added",
                "additions": 1,
                "deletions": 0,
                "patch": "@@",
            },
        ]  # fmt: skip
        pr = {
            "number": 7,
            "changed_files": 3,
            "head": {"sha": head},
            "base": {"sha": base},
        }
        files, _ = policy.changed_files(REPO, pr)
        self.assertEqual(
            [(f.path, f.diff_read) for f in files],
            [("docs/big.md", True), ("tool.bin", False), ("docs/small.md", False)],
        )
        self.assertFalse(policy._diff_read("0" * 40, head, "docs/big.md"))

    def test_a_tree_missing_from_the_clone_reads_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        gh = self.fake([], {}, clones=(self.scripts,))
        gh.rest[f"repos/{REPO}/git/trees/{SHA}?recursive=1"] = {
            "truncated": False,
            "tree": [{"path": "docs/a.md", "mode": "100644"}],
        }
        self.assertEqual(
            policy._tree_modes("owner", "repo", SHA), {"docs/a.md": "100644"}
        )

    def test_a_clone_without_the_base_falls_back_to_the_api(self) -> None:
        self.pipeline(PIPELINE, "2026-10-01T00:00:00Z")
        self.fake(
            [self.commit_record(SHA, "2026-09-02T00:00:00Z")],
            {SHA: PIPELINE},
            clones=(self.clone,),
        )
        self.assertEqual(
            policy.enabled_since(REPO, SHA),
            datetime.fromisoformat("2026-09-02T00:00:00Z"),
        )


class LaneEnabledSince(_EnabledSinceMixin, unittest.TestCase):
    """Authority pr-merge reads its own enabled run (plan Design "Lane mode")."""

    def test_authority_pr_merge_reads_its_own_enabled_since(self) -> None:
        older, oldest = "b" * 40, "c" * 40
        self.fake(
            [
                self.commit(SHA, "2026-10-12T00:00:00Z"),
                self.commit(older, "2026-10-11T00:00:00Z"),
                self.commit(oldest, "2026-10-01T00:00:00Z"),
            ],
            {SHA: LANE_PIPELINE, older: LANE_PIPELINE, oldest: PIPELINE},
        )
        expected = datetime.fromisoformat("2026-10-11T00:00:00Z")
        self.assertEqual(policy.enabled_since(REPO, SHA, "pr-merge"), expected)
        self.assertEqual(policy.enabled_since(REPO, SHA), expected)
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA, "local-babysit")

    def test_pr_merge_without_an_identity_does_not_enable(self) -> None:
        inert = "merge:\n  rung: C2\n  authority: pr-merge\n"
        self.fake([self.commit(SHA, "2026-10-12T00:00:00Z")], {SHA: inert})
        with self.assertRaises(policy.PolicyReadError):
            policy.enabled_since(REPO, SHA, "pr-merge")


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
