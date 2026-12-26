# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py lib/claude_config_dir.py
from __future__ import annotations

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

import hygiene
from hygiene_lib import handles, scanner, vcs_evidence, vcs_probes

ENGINE: Any = hygiene
HEAD = {"name": "main", "sha": "a" * 40}


class VcsFailurePathTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.target = Path(temporary.name).resolve()
        self.checkout = self.target / "checkout"
        (self.checkout / ".git").mkdir(parents=True)

    @unittest.skipUnless(shutil.which("git"), "git is required for the probe")
    def test_marker_without_a_worktree_is_reported_as_unverified(self) -> None:
        self.assertEqual(
            ([self.checkout], [f"{self.checkout}: git-state-unverified"]),
            vcs_probes.discover_enclosing_git(self.checkout),
        )
        self.assertEqual(
            ([self.checkout], ["git-worktree-state-unverified"]),
            vcs_probes.discover_current_repositories(self.target, self.checkout),
        )

    def verify(
        self,
        heads: tuple[list[dict[str, str]], str | None],
        stashes: tuple[list[str], str | None],
        **config: Any,
    ) -> dict[str, Any]:
        clean = mock.Mock(returncode=0, stdout="")
        with (
            mock.patch.object(
                vcs_evidence, "_verify_repo_boundary", return_value=self.checkout
            ),
            mock.patch.object(vcs_probes, "run_git", return_value=clean),
            mock.patch.object(vcs_evidence, "local_head_shas", return_value=heads),
            mock.patch.object(vcs_evidence, "stash_shas", return_value=stashes),
        ):
            return vcs_evidence.verify_vcs_checkout_evidence(
                self.target,
                self.checkout,
                {"checkout/.git"},
                {"checkout": {"remote": None, "stash_copies": [], **config}},
                ["checkout"],
            )

    def assert_failed(self, result: dict[str, Any], gate: str, blocker: str) -> None:
        self.assertEqual([blocker], result["blockers"])
        self.assertEqual(
            [gate],
            [
                name
                for name, row in result["gates"].items()
                if row["status"] == "failed"
            ],
        )

    def test_each_head_or_stash_failure_fails_only_its_own_gate(self) -> None:
        self.assertEqual("verified", self.verify(([], None), ([], None))["status"])
        self.assert_failed(
            self.verify(([], "local-heads-unverified"), ([], None)),
            "all-local-heads-on-remote",
            "vcs-evidence-local-heads-unverified",
        )
        self.assert_failed(
            self.verify(([HEAD], None), ([], None)),
            "all-local-heads-on-remote",
            "vcs-evidence-remote-not-declared",
        )
        self.assert_failed(
            self.verify(([], None), ([], "stashes-unverified")),
            "all-stashes-duplicated",
            "vcs-evidence-stashes-unverified",
        )
        self.assert_failed(
            self.verify(([], None), ([], None), stash_copies=["absent"]),
            "all-stashes-duplicated",
            "vcs-evidence-stash-copy-unverified",
        )

    def test_directory_whose_only_child_failed_is_not_empty(self) -> None:
        (self.target / "holder" / "unread").mkdir(parents=True)
        (self.target / "bare").mkdir()
        policy = ENGINE.load_policy(None)
        stat_child = vars(scanner)["_stat_child"]

        def fail_unread(state: Any, child: Any, *rest: Any) -> Any:
            if child.name == "unread":
                raise OSError(5, "input/output error")
            return stat_child(state, child, *rest)

        with mock.patch.object(scanner, "_stat_child", fail_unread):
            for sizes_only in (False, True):
                snapshot = ENGINE.scan_tree(self.target, policy, sizes_only=sizes_only)
                self.assertNotIn("holder", snapshot["empty_directory_paths"])
                self.assertIn("bare", snapshot["empty_directory_paths"])

    def test_preview_blocks_only_the_candidate_whose_probes_failed(self) -> None:
        for name in ("a.tmp", "b.tmp"):
            (self.target / name).write_text("x", encoding="utf-8")
        text = "abandoned staging file with a proven owner"
        candidates = [
            {
                "path": name,
                "tier": "high",
                "provenance": text,
                "reason": text,
                "evidence": [text],
                "why_not_work_product": text,
                "risk": text,
                "owner": "unmanaged",
            }
            for name in ("a.tmp", "b.tmp")
        ]
        snapshot = ENGINE.scan_tree(self.target, ENGINE.load_policy(None))
        failed = subprocess.TimeoutExpired("probe", 20)
        with (
            mock.patch.object(handles, "execution_blockers", return_value=[]),
            mock.patch.object(
                vcs_probes, "tracked_blocker", side_effect=[failed, None]
            ),
            mock.patch.object(
                handles, "candidate_handle_state", side_effect=[failed, ("clear", None)]
            ),
        ):
            result = ENGINE.preview(
                snapshot, {"version": 1, "tier": "high", "candidates": candidates}
            )
        self.assertEqual(
            [["handle-state-unverified", "vcs-state-unverified"], []],
            [row["blockers"] for row in result["candidates"]],
        )
        self.assertIsNone(result["approval_token"])


if __name__ == "__main__":
    unittest.main()
