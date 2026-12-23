# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py
from __future__ import annotations

import shutil
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

import hygiene
from hygiene_lib import vcs_evidence, vcs_probes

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
            mock.patch.object(hygiene, "run_git", return_value=clean),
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


if __name__ == "__main__":
    unittest.main()
