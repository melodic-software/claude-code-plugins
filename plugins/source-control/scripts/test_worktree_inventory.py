# test-scope: plugins/source-control/scripts/worktree-root-legacy.sh
# test-scope: plugins/source-control/scripts/worktree-root-resolve.sh
"""Private repository fixtures for report-only worktree inventory."""

import hashlib
import json
import os
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

PROGRAM = Path(__file__).with_name("worktree-inventory.py").resolve()


class Contract(unittest.TestCase):
    def test_refuses_other_platforms_before_discovery(self):
        with (
            patch.object(sys, "platform", "darwin"),
            self.assertRaises(SystemExit) as refused,
        ):
            runpy.run_path(str(PROGRAM), run_name="__main__")
        self.assertEqual(refused.exception.code, 2)


class Fixture(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.dict(os.environ))
        for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
            os.environ.pop(name, None)
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name).resolve()
        self.root = self.home / "work trees"
        self.main = self.home / "main"
        self.link = self.root / "group" / "unpublished"
        self.state = self.home / "state"
        self.report = self.state / "worktree-reap/inventory/latest.json"
        self.env = {
            "HOME": str(self.home),
            "PATH": os.defpath,
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": str(self.home / ".gitconfig"),
            "GIT_ALLOW_PROTOCOL": "",
            "XDG_STATE_HOME": str(self.state),
        }
        if sys.platform == "win32":
            self.env.update(
                SYSTEMROOT=os.environ["SYSTEMROOT"],
                USERPROFILE=str(self.home),
                PATH=os.environ["PATH"],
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
        git_bin = shutil.which("git") or "git"
        return subprocess.check_output(  # noqa: S603 -- test fixture runs git with controlled args
            [git_bin, *args], cwd=self.home, env=self.env
        )

    def add_link(self, path: Path) -> None:
        self.git("-C", self.main, "worktree", "add", "-q", "--detach", path)

    def enclose_link(self) -> Path:
        self.add_link(self.root / "sibling")
        self.git("-C", self.main, "worktree", "lock", "--reason", "private", self.link)
        self.git("init", "-q", "-b", "main", self.link.parent)
        extra = self.link.parent / "ignored"
        extra.mkdir()
        (extra / ".git").write_text("invalid")
        marker = self.link / ".git"
        return Path(marker.read_text().strip().removeprefix("gitdir: "))


class DiscoveryTest(Fixture):
    def test_discovery_budget_spans_roots_beyond_32768_directories(self):
        api = runpy.run_path(str(PROGRAM))
        scan = api["Inventory"]()
        scan.visited.update(self.home / str(i) for i in range(32768))
        scan.visit(self.link)
        self.assertEqual(scan.checkouts, {self.link})
        self.assertEqual(scan.issues, [])
        with patch.dict(api["Inventory"].visit.__globals__, SCAN_LIMIT=32769):
            scan.visit(self.link)
            with self.assertRaisesRegex(api["IncompleteError"], "scan-limit"):
                scan.visit(self.main)

    def test_full_pending_list_only_blocks_another_directory(self):
        api = runpy.run_path(str(PROGRAM))
        scan = api["Inventory"]()
        folder = self.home / "plain"
        folder.mkdir()
        (folder / "file").touch()
        pending = [self.link]
        with patch.dict(api["Inventory"].visit.__globals__, PENDING_LIMIT=1):
            scan.visit_one(folder, pending)
            (folder / "child").mkdir()
            with self.assertRaisesRegex(api["IncompleteError"], "pending-limit"):
                scan.visit_one(folder, pending)
        self.assertEqual(pending, [self.link])

    def test_deadline_applies_inside_the_final_directory(self):
        api = runpy.run_path(str(PROGRAM))
        scan = api["Inventory"]()
        folder = self.home / "plain"
        folder.mkdir()
        (folder / "file").touch()
        with patch.dict(
            api["Inventory"].visit.__globals__,
            monotonic=iter([0, scan.deadline]).__next__,
        ):
            scan.visit(folder)
        self.assertEqual(scan.issues, ["time-limit"])


@unittest.skipUnless(sys.platform == "win32", "Native Windows inventory")
class WindowsInventoryTest(Fixture):
    def setUp(self):
        super().setUp()
        git = shutil.which("git")
        if git is None:
            self.fail("Git for Windows is required")
        candidates = [p / "bin/bash.exe" for p in Path(git).resolve().parents]
        candidates.append(Path(os.environ["PROGRAMFILES"]) / "Git/bin/bash.exe")
        valid = (
            p for p in candidates if p.is_file() and p.with_name("git.exe").is_file()
        )
        bash = next(valid, None)
        if bash is None:
            self.fail("Git for Windows bash.exe not found")
        self.bash = bash
        self.args = ["--report-only", "--git-bash", str(self.bash)]

    def preview(
        self, status: int = 0, args: list[str] | None = None
    ) -> dict[str, str | int | bool]:
        proc = subprocess.run(  # noqa: S603 -- test fixture runs PROGRAM with controlled args
            [
                sys.executable,
                "-I",
                "-B",
                PROGRAM,
                *(self.args if args is None else args),
            ],
            cwd=self.home,
            env=self.env,
            timeout=20,
            capture_output=True,
        )
        self.assertEqual(proc.returncode, status, proc.stdout + proc.stderr)
        self.assertFalse(self.state.exists())
        if status:
            self.assertEqual(proc.stdout, b"")
            if status == 2:
                self.assertIn(b"--report-only", proc.stderr)
                self.assertNotIn(bytes(self.home), proc.stderr)
            return {}
        self.assertEqual(proc.stderr, b"")
        self.assertEqual(len(proc.stdout.splitlines()), 1)
        result = json.loads(proc.stdout)
        self.assertEqual(
            set(result),
            {
                "schema",
                "time",
                "mode",
                "complete",
                "roots",
                "observed",
                "locked",
                "outside",
                "stores",
                "issues",
                "removed",
                "would",
            },
        )
        self.assertEqual(result["schema"], "worktree-inventory/1")
        self.assertEqual(result["mode"], "report-only")
        self.assertIs(result["complete"], True)
        self.assertEqual([result[k] for k in ("issues", "removed", "would")], [0, 0, 0])
        self.assertNotIn(b"unpublished", proc.stdout)
        self.assertNotIn(b"private", proc.stdout)
        return result

    def test_locked_private_and_conditional_root(self):
        other = self.home / "another root"
        other.mkdir()
        include = self.home / "conditional.inc"
        self.git("config", "--file", include, "worktreeroot.path", other.as_posix())
        self.git(
            "config", "--global", "includeIf.gitdir:/other/.path", include.as_posix()
        )
        (self.home / ".config/git").mkdir(parents=True)
        self.git("config", "--global", "include.path", "~/.config/git/maintenance.inc")
        self.git("-C", self.main, "worktree", "lock", "--reason", "private", self.link)
        self.add_link(self.home / "outside")
        marker = self.link / "private"
        marker.write_bytes(b"keep")
        before = self.git("-C", self.main, "worktree", "list", "--porcelain", "-z")
        result = self.preview()
        self.assertEqual(
            [result[k] for k in ("roots", "stores", "observed", "locked", "outside")],
            [2, 1, 1, 1, 1],
        )
        self.assertEqual(
            before, self.git("-C", self.main, "worktree", "list", "--porcelain", "-z")
        )
        self.assertEqual(marker.read_bytes(), b"keep")
        include.unlink()
        self.preview(4)

    def test_nested_registration_must_match(self):
        self.enclose_link()
        result = self.preview()
        self.assertEqual(
            [result[k] for k in ("stores", "observed", "locked")], [2, 3, 1]
        )
        with (self.link / ".git").open("r+b") as marker:
            marker.write(b"broken")
            marker.truncate()
        self.preview(4)

    def test_empty_and_unavailable_roots_differ(self):
        root = self.home / "empty"
        root.mkdir()
        self.git("config", "--global", "worktreeroot.path", root)
        self.assertEqual(self.preview()["observed"], 0)
        root.rmdir()
        self.preview(4)
        self.git("config", "--global", "worktreeroot.path", self.home.anchor)
        self.preview(4)

    def test_missing_registration_fails(self):
        with (self.link / ".git").open("r+b") as marker:
            marker.write(b"gitdir: nowhere\n")
            marker.truncate()
        self.preview(4)

    def test_directory_junction_is_not_traversed(self):
        junction = self.root / "jump"
        self.make_junction(junction, self.home)
        self.preview(4)

    def make_junction(self, junction: Path, target: Path) -> None:
        subprocess.run(  # noqa: S603 -- test fixture invokes COMSPEC mklink with temp Paths
            [os.environ["COMSPEC"], "/d", "/c", "mklink", "/j", junction, target],
            check=True,
            capture_output=True,
            timeout=10,
        )
        self.addCleanup(junction.rmdir)

    def test_corrupt_outside_checkout_is_incomplete(self):
        outside = self.home / "sibling"
        self.add_link(outside)
        with (outside / ".git").open("r+b") as marker:
            marker.write((self.link / ".git").read_bytes())
            marker.truncate()
        self.preview(4)

    def test_registration_through_an_outside_junction_is_incomplete(self):
        other = self.home / "other"
        other.mkdir()
        self.add_link(other / "checkout")
        junction = self.home / "alias"
        self.make_junction(junction, other)
        admin = self.main / ".git/worktrees/checkout"
        (admin / "gitdir").write_bytes(
            (junction / "checkout/.git").as_posix().encode() + b"\n"
        )
        self.preview(4)

    def test_no_default_git_bash_or_cleanup(self):
        for args in (
            [],
            ["--report-only"],
            [*self.args, "--apply"],
            [*self.args[:-1], "bash"],
        ):
            self.preview(2, args)
        self.env["WORKTREE_REAP_SCRIPTS"] = str(self.home)
        self.preview(2)


@unittest.skipUnless(sys.platform == "linux", "Linux/WSL inventory")
class InventoryTest(Fixture):
    def invoke(
        self, status: int = 0, args: tuple[str, ...] = ("--report-only",)
    ) -> None:
        result = subprocess.run(  # noqa: S603 -- test fixture runs PROGRAM with controlled args
            [sys.executable, "-I", "-B", PROGRAM, *args],
            env=self.env,
            cwd=self.home,
            capture_output=True,
            timeout=15,
        )
        self.assertNotIn(bytes(self.home), result.stdout + result.stderr)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        if status == 0:
            digest = hashlib.sha256(self.report.read_bytes()).hexdigest()
            self.assertEqual(result.stdout.split()[-1], f"sha256={digest}".encode())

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

    def test_grouping_directories_have_a_separate_budget(self):
        group = self.root / ".scratch"
        group.mkdir()
        for index in range(4097):
            (group / str(index)).mkdir()
        self.invoke()
        self.assertEqual([r["path"] for r in self.read()["rows"]], [str(self.link)])
        api = runpy.run_path(str(PROGRAM))
        with patch.dict(
            api["Inventory"].visit.__globals__, SCAN_LIMIT=3, PENDING_LIMIT=3
        ):
            scan = api["Inventory"]()
            with self.assertRaisesRegex(api["IncompleteError"], "scan-limit"):
                scan.visit(group)
            self.assertIn("pending-limit", scan.issues)

    def test_internal_file_links_do_not_hide_checkouts(self):
        packages = self.root / ".npm-seed" / "node_modules"
        commands = packages / ".bin"
        commands.mkdir(parents=True)
        (packages / "tool").write_text("untouched")
        alias = commands / "tool"
        alias.symlink_to("../tool")
        self.invoke()
        self.assertEqual(len(self.read()["rows"]), 1)
        self.assertEqual((packages / "tool").read_text(), "untouched")
        (self.home / "outside").write_text("untouched")
        for target in (
            "../missing",
            "../missing/tool",
            "../.bin",
            "../tool/",
            "../tool/.",
            f"{'../' * 4}outside",
        ):
            alias.unlink()
            alias.symlink_to(target)
            self.invoke(4)
            self.assertIn("symlink-skipped", self.read(False)["issues"])

    def test_only_the_optional_maintenance_include_may_be_absent(self):
        folder = self.home / ".config/git"
        folder.mkdir(parents=True)
        maintenance = folder / "maintenance.inc"
        self.git("config", "--global", "include.path", "~/.config/git/maintenance.inc")
        self.invoke()
        self.assertEqual(len(self.read()["rows"]), 1)
        self.git(
            "config", "--file", maintenance, "worktreeroot.path", self.home / "absent"
        )
        self.invoke(4)
        self.read(False)
        maintenance.unlink()
        self.git("config", "--global", "include.path", "~/.config/git/other.inc")
        self.invoke(4)
        self.assertIn("invalid-root-or-include", self.read(False)["issues"])
        (folder / "other.inc").write_text(
            "[include]\npath = ~/.config/git/maintenance.inc\n"
        )
        self.invoke(4)
        self.assertIn("invalid-root-or-include", self.read(False)["issues"])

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

    def test_bare_store_with_linked_checkout(self):
        store = self.root / "archive.git"
        linked = self.root / "sibling"
        self.git("init", "--bare", "-q", store)
        self.git(
            "-C", store, "worktree", "add", "-q", "--orphan", "-b", "topic", linked
        )
        before = self.git("-C", store, "worktree", "list", "--porcelain", "-z")
        self.invoke()
        rows = self.read()["rows"]
        self.assertEqual({r["path"] for r in rows}, {str(self.link), str(linked)})
        self.assertTrue(all(r["linked"] for r in rows))
        self.assertEqual(
            before, self.git("-C", store, "worktree", "list", "--porcelain", "-z")
        )

    def test_incomplete_child_keeps_healthy_siblings(self):
        target = self.home / "private"
        target.write_text("unrelated")
        (self.root / "alias").symlink_to(target)
        broken = self.root / "broken"
        broken.mkdir()
        (broken / ".git").write_text("broken")
        self.invoke(4)
        data = self.read(False)
        self.assertIn("symlink-skipped", data["issues"])
        self.assertIn("incomplete-metadata", data["issues"])
        self.assertEqual([row["path"] for row in data["rows"]], [str(self.link)])
        self.assertEqual(target.read_text(), "unrelated")

    def test_snapshot_interruption_before_sync(self):
        self.invoke()
        old = self.report.read_bytes()
        api = runpy.run_path(str(PROGRAM))
        with (
            patch.dict(os.environ, self.env, clear=True),
            patch.object(os, "fsync", side_effect=OSError("write interrupted")),
            patch.object(os, "unlink", side_effect=AssertionError("named stage")),
            self.assertRaises(OSError),
        ):
            api["publish"](api["Inventory"]())
        self.assertFalse(self.report.with_name(".pending").exists())
        self.assertEqual(self.report.read_bytes(), old)
        self.invoke()

    def test_nested_registration_without_walking_checkout_contents(self):
        self.enclose_link()
        sentinel = self.link / "untracked"
        sentinel.write_bytes(b"keep")
        before = self.git("-C", self.main, "worktree", "list", "--porcelain", "-z")
        self.invoke()
        data = self.read()
        self.assertEqual(len(data["rows"]), 3)
        self.assertEqual(sum(row["locked"] for row in data["rows"]), 1)
        self.assertEqual(
            [row["path"] for row in data["rows"] if row["locked"]], [str(self.link)]
        )
        self.assertNotIn("private", self.report.read_text())
        self.assertEqual(
            before, self.git("-C", self.main, "worktree", "list", "--porcelain", "-z")
        )
        self.assertEqual(sentinel.read_bytes(), b"keep")

    def test_nested_alias_or_bad_pair_stays_incomplete(self):
        admin = self.enclose_link()
        marker = self.link / ".git"
        alias = self.home / "alias"
        alias.symlink_to(admin)
        for target, text in (
            (marker, f"gitdir: {alias}\n"),
            (marker, f"gitdir: {admin}/../{admin.name}\n"),
            (admin / "gitdir", f"{self.link}/../{self.link.name}/.git\n"),
            (admin / "commondir", "bad\n"),
        ):
            original = target.read_bytes()
            target.write_text(text)
            self.invoke(4)
            data = self.read(False)
            paths = [row["path"] for row in data["rows"]]
            self.assertNotIn(str(self.link), paths)
            self.assertIn(str(self.link.parent), paths)
            if target == admin / "gitdir":
                self.assertIn("partial-list", data["issues"])
            else:
                self.assertIn("unpaired-path", data["issues"])
                self.assertIn(str(self.root / "sibling"), paths)
            target.write_bytes(original)

    def test_unpaired_link_keeps_healthy_checkout_in_same_store(self):
        broken = self.root / "aa-incomplete"
        self.add_link(broken)
        (broken / ".git").write_text("broken")
        self.invoke(4)
        data = self.read(False)
        self.assertIn("unpaired-path", data["issues"])
        self.assertEqual([row["path"] for row in data["rows"]], [str(self.link)])
        self.assertEqual((broken / ".git").read_text(), "broken")

    def test_unsupported_staging_preserves_last_report(self):
        self.invoke()
        old = self.report.read_bytes()
        api = runpy.run_path(str(PROGRAM))
        real_open = os.open

        def unsupported(
            name: str, flags: int, mode: int = 0o777, *, dir_fd: int | None = None
        ) -> int:
            if name == "." and flags & os.O_WRONLY:
                raise OSError("anonymous file unsupported")
            return real_open(name, flags, mode, dir_fd=dir_fd)

        with (
            patch.dict(os.environ, self.env, clear=True),
            patch.object(sys, "argv", [str(PROGRAM), "--report-only"]),
            patch.object(os, "umask", return_value=0o077),
        ):
            for cause in (
                patch.object(os, "O_TMPFILE", 0, create=True),
                patch.object(os, "open", side_effect=unsupported),
                patch.object(os, "link", side_effect=OSError("link unavailable")),
            ):
                with cause:
                    self.assertEqual(api["main"](), 4)
                self.assertEqual(self.report.read_bytes(), old)
                self.assertFalse(self.report.with_name(".pending").exists())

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
