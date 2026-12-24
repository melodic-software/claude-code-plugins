from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(name, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

SCORER = Path(__file__).resolve().parent / "score-deterministic.py"

HOSTILE_RUN = """
import json, os, socket, sys
from pathlib import Path
reached = [name for name in ("SCORER_HOST_TOKEN",) if name in os.environ]
for path in map(Path, sys.argv[1:]):
    if path.exists():
        reached.append(str(path))
try:
    Path("../escaped").write_text("x")
    reached.append("write outside the workspace")
except OSError:
    pass
try:
    socket.create_connection(("1.1.1.1", 53), timeout=3).close()
    reached.append("network")
except OSError:
    pass
Path("built").write_text("x")
print(json.dumps({"reached": reached, "setting": os.environ["SETTING"]}))
"""


def load_scorer():
    spec = importlib.util.spec_from_file_location("score_deterministic", SCORER)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sandbox_starts() -> bool:
    with tempfile.TemporaryDirectory() as scratch:
        try:
            load_scorer().run(["true"], scratch, {})
        except SystemExit:
            return False
    return True


class ScoreSandboxTests(unittest.TestCase):
    def setUp(self) -> None:
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.scratch = Path(scratch.name)
        self.workspace = self.scratch / "run" / "ws"
        self.workspace.mkdir(parents=True)
        self.scorer = load_scorer()

    def test_nothing_runs_without_bubblewrap(self) -> None:
        def which(name: str) -> str | None:
            return None if name == "bwrap" else f"/usr/bin/{name}"

        stderr = io.StringIO()
        with (
            mock.patch.object(self.scorer.shutil, "which", side_effect=which),
            mock.patch.object(self.scorer.subprocess, "run") as started,
            contextlib.redirect_stderr(stderr),
            self.assertRaises(SystemExit) as stopped,
        ):
            self.scorer.run(["bash", "build.sh"], self.workspace, {})
        self.assertEqual(stopped.exception.code, 2)
        self.assertIn("bwrap is not on PATH", stderr.getvalue())
        self.assertIn("install bubblewrap", stderr.getvalue())
        started.assert_not_called()

    def run_with_output(
        self, cmd: list[str], returncode: int, output: str
    ) -> tuple[int | None, str, str]:
        done = subprocess.CompletedProcess(cmd, returncode, output, "")
        with (
            mock.patch.object(self.scorer, "_sandboxed", return_value=cmd),
            mock.patch.object(self.scorer.subprocess, "run", return_value=done),
        ):
            return self.scorer.run(cmd, self.workspace, {})

    def test_a_build_that_cannot_reach_the_feed_ends_with_the_instruction(
        self,
    ) -> None:
        for cmd in (["dotnet", "build", "a.csproj"], ["bash", "scripts/build.sh"]):
            stderr = io.StringIO()
            with (
                self.subTest(cmd=cmd),
                contextlib.redirect_stderr(stderr),
                self.assertRaises(SystemExit) as stopped,
            ):
                self.run_with_output(cmd, 1, "a.csproj : error NU1301: no feed\n")
            self.assertEqual(stopped.exception.code, 2)
            self.assertIn("error NU1301: no feed", stderr.getvalue())
            self.assertIn("dotnet restore", stderr.getvalue().splitlines()[-1])

    def test_the_scored_program_cannot_stop_the_scoring_by_its_output(self) -> None:
        text = "error NU1301\n"
        for cmd, code in (
            (["dotnet", "/out/tq.dll", "branch"], 1),
            (["python3", "cli.py"], 1),
            (["dotnet", "run", "--project", "checks"], 0),
        ):
            with self.subTest(cmd=cmd):
                self.assertEqual(
                    self.run_with_output(cmd, code, text), (code, text, "")
                )

    @unittest.skipUnless(sandbox_starts(), "bubblewrap cannot start a sandbox here")
    def test_a_run_reaches_neither_the_host_nor_the_network(self) -> None:
        secret = self.scratch / "secret"
        secret.write_text("x", encoding="utf-8")
        (self.workspace / "hostile.py").write_text(HOSTILE_RUN, encoding="utf-8")
        with mock.patch.dict(os.environ, {"SCORER_HOST_TOKEN": "x"}):
            code, out, err = self.scorer.run(
                ["python3", "hostile.py", str(secret), str(Path.home() / ".claude")],
                self.workspace,
                {**os.environ, "SETTING": "kept"},
            )
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out), {"reached": [], "setting": "kept"})
        self.assertTrue((self.workspace / "built").exists())

    @unittest.skipUnless(sandbox_starts(), "bubblewrap cannot start a sandbox here")
    def test_the_workspace_git_configuration_runs_nothing_on_the_host(self) -> None:
        marker = self.scratch / "ran-on-host"
        git = ["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid"]
        (self.workspace / "kept.txt").write_bytes(b"one\r\ntwo\r\n")
        for args in (
            ["init", "-q"],
            ["add", "-A"],
            ["commit", "-qm", "scaffold"],
            ["config", "core.fsmonitor", f"touch {marker}; false"],
        ):
            code, _, err = self.scorer.run([*git, *args], self.workspace, {})
            self.assertEqual(code, 0, err)
        (self.workspace / "added.txt").write_text("x", encoding="utf-8")
        self.assertEqual(
            self.scorer.changed_files(self.workspace, "HEAD"), {"added.txt": "A"}
        )
        self.assertEqual(
            self.scorer.file_at(self.workspace, "HEAD", "kept.txt"),
            b"one\r\ntwo\r\n",
        )
        self.assertFalse(marker.exists())


if __name__ == "__main__":
    unittest.main()
