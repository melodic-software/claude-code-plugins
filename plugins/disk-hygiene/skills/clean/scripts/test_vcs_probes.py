# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py
"""Repository discovery and remote-head checks, under replaced and system probes."""

from __future__ import annotations

import dataclasses
import importlib
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

from hygiene_lib import vcs_probes
from hygiene_lib.platform_probes import PlatformProbes

hygiene: Any = importlib.import_module("hygiene")

QUIET = PlatformProbes(
    is_linkish=lambda _path: False,
    linux_mount_points=lambda: (set(), None),
    mount_state=lambda _path, _mounts: (False, None),
)


def unreadable_mounts() -> tuple[set[Path], str | None]:
    return set(), "mount table unreadable"


def unreadable_state(_path: Path, _known: set[Path] | None) -> tuple[bool, str | None]:
    return False, "mount state unreadable"


def listed_as_mounted(path: Path, known: set[Path] | None) -> tuple[bool, str | None]:
    return path in (known or set()), None


class PlatformProbeTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.target = (Path(temporary.name) / "target").resolve()
        self.vendored = self.target / "vendored"
        self.nested = self.vendored / "project"
        (self.nested / ".hg").mkdir(parents=True)

    def nested_found(self, probes: PlatformProbes) -> bool:
        repositories, _ = vcs_probes.discover_current_repositories(
            self.target, self.target, probes
        )
        return self.nested in repositories

    def test_an_ordinary_tree_is_walked_to_the_nested_marker(self) -> None:
        self.assertTrue(self.nested_found(QUIET))
        self.assertEqual(
            "vcs-state-unverified",
            vcs_probes.tracked_blocker(self.target, self.target, QUIET),
        )

    def test_a_linked_candidate_or_child_is_not_entered(self) -> None:
        for linked in (self.target, self.vendored):
            with self.subTest(linked=linked.name):
                probes = dataclasses.replace(QUIET, is_linkish=linked.__eq__)
                self.assertFalse(self.nested_found(probes))

    def test_a_mounted_child_is_not_entered_and_sees_the_probed_mounts(self) -> None:
        mounts = {self.vendored}
        probes = dataclasses.replace(
            QUIET,
            linux_mount_points=lambda: (mounts, None),
            mount_state=listed_as_mounted,
        )
        self.assertFalse(self.nested_found(probes))

    def test_an_unreadable_mount_table_blocks(self) -> None:
        plain = self.target / "plain"
        plain.mkdir()
        self.assertIsNone(vcs_probes.tracked_blocker(plain, self.target, QUIET))
        probes = dataclasses.replace(QUIET, linux_mount_points=unreadable_mounts)
        self.assertEqual(
            "vcs-state-unverified",
            vcs_probes.tracked_blocker(plain, self.target, probes),
        )

    def test_an_unreadable_child_mount_state_blocks(self) -> None:
        plain = self.target / "plain"
        (plain / "child").mkdir(parents=True)
        probes = dataclasses.replace(QUIET, mount_state=unreadable_state)
        self.assertIsNone(vcs_probes.tracked_blocker(plain, self.target, QUIET))
        self.assertEqual(
            "vcs-state-unverified",
            vcs_probes.tracked_blocker(plain, self.target, probes),
        )

    def test_a_linked_git_marker_counts_as_an_enclosing_repository(self) -> None:
        marker = self.target / ".git"
        self.assertEqual(
            ([], []), vcs_probes.discover_enclosing_git(self.target, QUIET)
        )
        probes = dataclasses.replace(QUIET, is_linkish=marker.__eq__)
        repositories, errors = vcs_probes.discover_enclosing_git(self.target, probes)
        self.assertEqual([self.target], repositories)
        self.assertEqual(1, len(errors))


class SystemProbeTests(unittest.TestCase):
    def test_nested_non_git_vcs_marker_is_flagged_and_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            target = (Path(temporary) / "target").resolve()
            nested = target / "vendored"
            (nested / ".hg").mkdir(parents=True)
            repositories, errors = vcs_probes.discover_current_repositories(
                target, target
            )
            self.assertIn(nested, repositories)
            self.assertIn(
                f"{nested}: non-Git VCS state is not independently verified", errors
            )
            self.assertEqual(
                "vcs-state-unverified", hygiene.tracked_blocker(target, target)
            )

    def test_enclosing_non_git_vcs_marker_is_flagged(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = (Path(temporary) / "checkout").resolve()
            inner = root / "inner"
            (root / ".svn").mkdir(parents=True)
            inner.mkdir()
            _, errors = vcs_probes.discover_current_repositories(root, inner)
            self.assertIn(
                f"{root}: non-Git VCS state is not independently verified", errors
            )

    def test_casefolded_non_git_marker_is_still_flagged(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            target = (Path(temporary) / "target").resolve()
            nested = target / "vendored"
            (nested / ".SVN").mkdir(parents=True)
            repositories, errors = vcs_probes.discover_current_repositories(
                target, target
            )
            self.assertIn(nested, repositories)
            self.assertIn(
                f"{nested}: non-Git VCS state is not independently verified", errors
            )

    def test_remote_head_uses_declared_url_before_git_rewrites(self) -> None:
        sha = "a" * 40
        declared = subprocess.CompletedProcess(
            [], 0, "https://github.com/example/project.git\n", ""
        )
        confirmed = subprocess.CompletedProcess([], 0, f"{sha}\n", "")
        with (
            mock.patch.object(vcs_probes, "run_git", return_value=declared) as run_git,
            mock.patch.object(vcs_probes.shutil, "which", return_value="/usr/bin/gh"),
            mock.patch.object(vcs_probes.subprocess, "run", return_value=confirmed),
        ):
            result, _detail = hygiene.verify_github_remote_head(
                Path("/checkout"), "origin", sha
            )

        self.assertTrue(result)
        run_git.assert_called_once_with(
            Path("/checkout"), "config", "--get", "remote.origin.url"
        )


if __name__ == "__main__":
    unittest.main()
