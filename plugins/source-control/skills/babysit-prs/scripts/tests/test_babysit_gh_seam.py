# test-scope: plugins/source-control/skills/babysit-prs/scripts/*.py
"""Agent-side babysit reads go through lib/gh-reads.sh, the seam gh.sh uses.

Expected values come from lib/gh.sh (the seam runs for every call outside CI;
GHX_BIN names the CLI), lib/gh-reads.sh (exit 75 and its `until epoch <n>`
message) and ADR 0143 (CI keeps its own stop file, so a job with RUNNER_TEMP
never runs the seam).
"""

from __future__ import annotations

import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_gh as gh
import babysit_gh_seam as gh_seam  # noqa: E402
import babysit_gh_transport as gh_transport  # noqa: E402
from babysit_util import CommandOptions  # noqa: E402

READ = ["api", "repos/acme/widgets/pulls/7"]
SEAM = pathlib.Path(__file__).resolve().parents[4] / "lib" / "gh-reads.sh"
_HEAD, _BODY = (
    (pathlib.Path(__file__).resolve().parents[6] / "lib/fixtures/gh-reads/200.txt")
    .read_text(encoding="utf-8")
    .split("\n\n", 1)
)
_STATUS, *_HEADERS = _HEAD.split("\n")
OK = (
    f"{_STATUS}\n" + "".join(f"{h}\r\n" for h in _HEADERS) + "\r\n" + _BODY.rstrip("\n")
)


class SeamCase(unittest.TestCase):
    def setUp(self) -> None:
        gh.reset_rate_guard()
        self.addCleanup(gh.reset_rate_guard)
        self.calls: list[tuple[list[str], CommandOptions]] = []
        self.answers: list[tuple[int, str, str]] = []

        def fake(
            argv: list[str], options: CommandOptions
        ) -> subprocess.CompletedProcess[str]:
            self.calls.append((argv, options))
            code, stdout, stderr = self.answers.pop(0) if self.answers else (0, OK, "")
            return subprocess.CompletedProcess(argv, code, stdout, stderr)

        env = {
            k: v
            for k, v in os.environ.items()
            if k not in {"RUNNER_TEMP", "GHX_BIN", "GHX_TAG"}
        }
        for patcher in (
            mock.patch.object(gh_transport, "run_command", fake),
            mock.patch.dict(os.environ, env, clear=True),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)


class SeamPath(SeamCase):
    def test_runs_seam_path_agent_side(self) -> None:
        gh.gh_capture(READ)
        argv, options = self.calls[0]
        self.assertEqual(argv[1], str(SEAM))
        self.assertEqual(argv[2:4], ["api", "-i"])
        self.assertEqual(tuple(options.allowed_executables), (argv[0],))
        assert options.env_overrides is not None
        self.assertEqual(options.env_overrides["GHX_TAG"], "babysit")

    def test_seam_gets_ghx_bin_resolved_against_the_starting_directory(self) -> None:
        with mock.patch.dict(os.environ, {"GHX_BIN": "tools/ghx"}):
            gh.gh_capture(READ)
        env_overrides = self.calls[0][1].env_overrides
        assert env_overrides is not None
        self.assertTrue(env_overrides["GHX_BIN"].startswith(str(pathlib.Path.cwd())))

    def test_ghx_bin_follows_gh_sh(self) -> None:
        """A bare name or a rooted path stays as given; a relative path gets the
        starting directory; on Windows a drive-less rooted path gets its drive."""
        cases = {
            False: {
                "ghx-cli": "ghx-cli",
                "/opt/current/../bin/ghx": "/opt/current/../bin/ghx",
                "tools/ghx": "/w/tools/ghx",
            },
            True: {
                "C:\\tools\\ghx.exe": "C:\\tools\\ghx.exe",
                "/c/tools/ghx": "/c/tools/ghx",
                "\\\\host\\share\\ghx.exe": "\\\\host\\share\\ghx.exe",
                "tools\\ghx.exe": "D:\\w\\tools\\ghx.exe",
                "\\tools\\ghx.exe": "D:\\tools\\ghx.exe",
            },
        }
        with (
            mock.patch.object(gh_seam, "_WINDOWS", True),
            mock.patch.dict(os.environ, {"GHX_BIN": "\\tools\\ghx.exe"}),
        ):
            self.assertEqual(
                gh._ghx_bin("\\\\host\\share\\w"), "\\\\host\\share\\tools\\ghx.exe"
            )
        for windows, table in cases.items():
            cwd = "D:\\w" if windows else "/w"
            for given, want in table.items():
                with (
                    self.subTest(windows=windows, given=given),
                    mock.patch.object(gh_seam, "_WINDOWS", windows),
                    mock.patch.dict(os.environ, {"GHX_BIN": given}),
                ):
                    self.assertEqual(gh._ghx_bin(cwd), want)

    def test_ci_runs_the_named_binary(self) -> None:
        with (
            tempfile.TemporaryDirectory() as temp,
            mock.patch.dict(os.environ, {"RUNNER_TEMP": temp, "GHX_BIN": "ghx-cli"}),
        ):
            gh.gh_capture(READ)
        self.assertEqual(self.calls[0][0][:2], ["ghx-cli", "api"])

    def test_ci_unchanged_with_runner_temp(self) -> None:
        with (
            tempfile.TemporaryDirectory() as temp,
            mock.patch.dict(os.environ, {"RUNNER_TEMP": temp}),
        ):
            gh.gh_capture(READ)
        argv, options = self.calls[0]
        self.assertEqual(argv[:2], ["gh", "api"])
        self.assertEqual(tuple(options.allowed_executables), ("gh",))


class SeamCoolDown(SeamCase):
    def test_exit_75_is_rate_limited(self) -> None:
        self.answers.append(
            (
                75,
                "",
                "gh-reads: GitHub rate limit cool-down for 30s more (until epoch 4102444800, /s/cooldown-core); not called\n",
            )
        )
        with self.assertRaises(gh.RateLimitExhausted) as caught:
            gh.gh_capture(READ)
        self.assertEqual(caught.exception.reset, 4102444800)
        self.assertIn("cool-down", caught.exception.reason)
        with self.assertRaises(gh.RateLimitExhausted):
            gh.gh_capture(READ)
        self.assertEqual(len(self.calls), 1)


class SeamBash(SeamCase):
    def test_windows_bash_resolution(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp, "Git")
            (root / "cmd").mkdir(parents=True)
            (root / "bin").mkdir()
            git = root / "cmd" / "git.exe"
            bash = root / "bin" / "bash.exe"
            git.touch()
            bash.touch()
            which = {"git": str(git), "bash": r"C:\Windows\System32\bash.exe"}
            with (
                mock.patch.object(gh_seam, "_WINDOWS", True),
                mock.patch.object(gh_seam, "shutil", SimpleNamespace(which=which.get)),
            ):
                gh.gh_capture(READ)
                self.assertEqual(self.calls[-1][0][0], str(bash))
                bash.unlink()
                gh.gh_capture(READ)
                self.assertEqual(self.calls[-1][0][0], "gh")

    def test_windows_seam_paths_use_forward_slashes(self) -> None:
        """Git Bash splits a path only at `/`, so the seam and GHX_BIN reach it that way."""
        with (
            mock.patch.object(gh_seam, "_WINDOWS", True),
            mock.patch.object(gh_seam, "_seam_bash", return_value="bash.exe"),
            mock.patch.dict(os.environ, {"GHX_BIN": "tools\\ghx.exe"}),
        ):
            gh.gh_capture(READ)
        argv, options = self.calls[-1]
        assert options.env_overrides is not None
        bin_ = options.env_overrides["GHX_BIN"]
        self.assertNotIn("\\", argv[1])
        self.assertTrue(bin_.endswith("/tools/ghx.exe") and "\\" not in bin_, bin_)


if __name__ == "__main__":
    unittest.main()
