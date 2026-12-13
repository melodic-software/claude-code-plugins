"""Private repository fixtures for the opt-in Linux inventory."""

import json
import os
from pathlib import Path
import runpy
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

PROGRAM = Path(__file__).with_name("worktree-inventory.py").resolve()


class Contract(unittest.TestCase):
    def test_refuses_other_platforms_before_discovery(self):
        with (
            patch.object(sys, "platform", "win32"),
            self.assertRaises(SystemExit) as refused,
        ):
            runpy.run_path(str(PROGRAM), run_name="__main__")
        self.assertEqual(refused.exception.code, 2)


@unittest.skipUnless(sys.platform == "linux", "Linux/WSL inventory")
class InventoryTest(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.dict(os.environ))
        for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
            os.environ.pop(name, None)
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.root = self.home / "work trees"
        self.main = self.home / "main"
        self.link = self.root / "group" / "unpublished"
        self.state = self.home / "state"
        self.report = self.state / "worktree-reap/inventory/latest.json"
        self.env = dict(
            HOME=str(self.home),
            PATH=os.defpath,
            GIT_CONFIG_NOSYSTEM="1",
            GIT_CONFIG_GLOBAL=str(self.home / ".gitconfig"),
            GIT_ALLOW_PROTOCOL="",
            XDG_STATE_HOME=str(self.state),
        )
        self.git("config", "--global", "worktreeroot.path", self.root)
        self.git("init", "-q", "-b", "main", self.main)
        self.git(
            "-C",
            self.main,
            "-c",
            "user.name=test",
            "-c",
            "user.email=test@example.invalid",
            "commit",
            "-q",
            "--allow-empty",
            "-m",
            "test",
        )
        self.add_link(self.link)

    def git(self, *args: str | Path) -> bytes:
        return subprocess.check_output(["git", *args], cwd=self.home, env=self.env)

    def add_link(self, path: Path) -> None:
        self.git("-C", self.main, "worktree", "add", "-q", "--detach", path)

    def invoke(
        self, status: int = 0, args: tuple[str, ...] = ("--report-only",)
    ) -> None:
        result = subprocess.run(
            [sys.executable, "-I", "-B", PROGRAM, *args],
            env=self.env,
            cwd=self.home,
            capture_output=True,
            timeout=15,
        )
        self.assertNotIn(bytes(self.home), result.stdout + result.stderr)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)

    def read(self, complete: bool = True):
        data = json.loads(self.report.read_bytes())
        self.assertIs(data["complete"], complete)
        self.assertEqual(bool(data["issues"]), not complete)
        self.assertEqual((data["removed"], data["would"]), (0, 0))
        return data

    def test_private_snapshot_and_read_only_metadata(self):
        self.git(
            "-C", self.main, "worktree", "lock", "--reason", "private reason", self.link
        )
        self.add_link(self.home / "outside")
        self.add_link(self.root / ".hidden")
        before = self.git("-C", self.main, "worktree", "list", "--porcelain", "-z")
        edits = self.link / "ignored.md"
        edits.write_text("keep this")
        for _ in range(2):
            self.invoke()
            data = self.read()
            rows = {r["path"]: r for r in data["rows"]}
            self.assertEqual(set(rows), {str(self.link), str(self.root / ".hidden")})
            self.assertTrue(rows[str(self.link)]["locked"])
            self.assertTrue(rows[str(self.link)]["detached"])
            self.assertEqual(data["outside"], 1)
            self.assertEqual(data["stores"], 1)
        self.assertEqual(list(self.report.parent.iterdir()), [self.report])
        self.assertEqual(stat.S_IMODE(self.report.parent.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(self.report.stat().st_mode), 0o600)
        self.assertNotIn("private reason", self.report.read_text())
        self.assertEqual(
            before, self.git("-C", self.main, "worktree", "list", "--porcelain", "-z")
        )
        self.assertEqual(edits.read_text(), "keep this")

    def test_includes_and_missing_second_root(self):
        other = self.home / "other"
        include = self.home / "conditional"
        self.git("config", "--file", include, "worktreeroot.path", other)
        self.git("config", "--global", "includeIf.gitdir:/no-match/.path", include)
        self.invoke(4)
        self.assertEqual(len(self.read(False)["rows"]), 1)
        self.add_link(other / "second")
        self.invoke()
        self.assertEqual(len(self.read()["rows"]), 2)
        include.unlink()
        self.invoke(4)
        self.read(False)

    def test_old_or_extra_modes_never_start(self):
        for args in [(), ("--cleanup-only",), ("--report-only", "--root", "/")]:
            self.invoke(2, args)
        self.env["WORKTREE_REAP_SCRIPTS"] = str(self.main)
        self.invoke(2)
        self.assertFalse(self.report.exists())

    def test_incomplete_listing_never_reuses_success(self):
        self.invoke()
        shim = self.home / "git"
        self.env["PATH"] = str(self.home) + ":" + os.defpath
        for change in (
            "exit 9",
            "exit 0",
            "git-original | head -c -1",
            "git-original | sed -z '1s|worktree .*|worktree /wrong|'",
            "git-original | sed -z 's/^HEAD .*/HEAD/'",
            "git-original | sed -z 's/^HEAD .*/bare/'",
            "git-original | sed -z '/^$/q'",
        ):
            shim.write_text(
                "#!/bin/bash\nif [[ \" $* \" == *' worktree list '* ]]; then\n"
                + change.replace("git-original", '/usr/bin/git "$@"')
                + '\nelse exec /usr/bin/git "$@"\nfi\n'
            )
            shim.chmod(0o700)
            self.invoke(4)
            self.read(False)

    def test_unsafe_state_preserves_existing_file(self):
        victim = self.home / "original"
        victim.write_text("keep")
        self.report.parent.mkdir(parents=True, mode=0o700)
        self.report.symlink_to(victim)
        self.invoke(4)
        self.assertTrue(self.report.is_symlink())
        self.assertEqual(victim.read_text(), "keep")
        self.report.unlink()
        self.report.write_text("keep")
        self.report.chmod(0o600)
        self.invoke(4)
        self.assertEqual(self.report.read_text(), "keep")

    def test_no_report_under_worktree_or_link(self):
        alias = self.home / "alias"
        alias.symlink_to(self.main, target_is_directory=True)
        for target in (self.main, self.link, alias, self.main / ".git"):
            dest = target / "new-state"
            self.env["XDG_STATE_HOME"] = str(dest)
            self.invoke(4)
            self.assertFalse(dest.exists())

    def test_broken_metadata_visible(self):
        self.invoke()
        for broken in (b"broken", b"gitdir: invalid\x00path\n"):
            (self.link / ".git").write_bytes(broken)
            self.invoke(4)
            self.read(False)

    def test_refuse_missing_environment(self):
        for key in ("PATH", "HOME"):
            with patch.dict(self.env):
                del self.env[key]
                self.invoke(2)
        self.assertFalse(self.report.exists())

    def test_concurrent_writer_does_not_replace_report(self):
        if sys.platform != "linux":
            self.skipTest("requires directory locks")
        import fcntl

        self.invoke()
        before = self.report.read_bytes()
        fd = os.open(self.report.parent, os.O_DIRECTORY)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX)
            self.invoke(4)
            self.assertEqual(before, self.report.read_bytes())
        finally:
            os.close(fd)
        self.invoke()

    def test_oversized_report_is_explicitly_incomplete(self):
        api = runpy.run_path(str(PROGRAM))
        model = api["Inventory"]()
        model.rows = [{"path": "x" * api["REPORT_BYTES"]}]
        with patch.dict(os.environ, self.env, clear=True):
            api["publish"](model)
        data = self.read(False)
        self.assertEqual(data["issues"], ["report-limit"])
        self.assertLess(self.report.stat().st_size, api["REPORT_BYTES"])

    def test_interrupted_report_and_foreign_pending_file(self):
        self.invoke()
        pending = self.report.with_name(".pending")
        pending.write_bytes(self.report.read_bytes()[:50])
        pending.chmod(0o600)
        self.invoke()
        self.assertFalse(pending.exists())
        pending.write_bytes(b"unrelated")
        pending.chmod(0o600)
        self.invoke(4)
        self.assertEqual(pending.read_bytes(), b"unrelated")

    def test_missing_root_still_protects_main(self):
        self.git("config", "--global", "worktreeroot.path", self.home / "missing")
        self.env["XDG_STATE_HOME"] = str(self.main)
        self.invoke(4)
        self.assertFalse((self.main / "worktree-reap").exists())


if __name__ == "__main__":
    unittest.main()
