#!/usr/bin/env python3
"""Fixture suite for docker-links.py.

Each test builds a temporary HOME whose .docker store holds a directory link
and a file link into a second temporary directory standing in for /mnt/c, the
shape Docker Desktop's WSL integration leaves, plus one plain file. The oracle
for "swapped" is the preflight's own check, `find <store> -mindepth 1 -type l`
printing nothing, and for "restored" the link values the fixture itself wrote.
The real ~/.docker is never touched: every call runs with HOME set to the
fixture.

The suite is executed by docker-links.test.sh, which run-plugin-tests.sh
discovers. Run it directly with: python3 test_docker_links.py
"""

import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "docker-links.py"

LIST_LINKS = 'find "$HOME/.docker" -mindepth 1 -type l > "$HOME/links-during-run"'


@unittest.skipUnless(os.name == "posix", "the swap targets WSL2 and Linux stores")
class DockerLinksTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.home = root / "home"
        self.store = self.home / ".docker"
        self.desktop = root / "mnt-c" / ".docker"
        (self.desktop / "contexts" / "meta").mkdir(parents=True)
        (self.desktop / "contexts" / "meta" / "meta.json").write_text(
            '{"Name": "desktop-linux"}\n', encoding="utf-8"
        )
        (self.desktop / "features.json").write_text('{"a": 1}\n', encoding="utf-8")
        self.store.mkdir(parents=True)
        (self.store / "config.json").write_text('{"auths": {}}\n', encoding="utf-8")
        self.links = {
            "contexts": str(self.desktop / "contexts"),
            "features.json": str(self.desktop / "features.json"),
        }
        for name, target in self.links.items():
            Path(self.store / name).symlink_to(target)
        self.env = dict(os.environ, HOME=str(self.home))
        self.env.pop("DOCKER_CONFIG", None)
        self.manifest = self.home / ".ev" / ".docker-link-swap.json"
        self.legacy_manifest = self.home / ".docker-link-swap.json"
        self.legacy_lock = self.home / ".docker-link-swap.lock"

    def cli(self, *args):
        return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), *args],
            env=self.env,
            capture_output=True,
            text=True,
            timeout=60,
        )

    def wrapped(self, shell_command):
        return self.cli("run", "--", "sh", "-c", shell_command)

    def find_links(self):
        find_exe = shutil.which("find") or "find"
        out = subprocess.run(  # noqa: S603  # trusted find executable resolved via shutil.which
            [find_exe, str(self.store), "-mindepth", "1", "-type", "l"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout
        return sorted(line for line in out.splitlines() if line)

    def assert_restored(self):
        for name, target in self.links.items():
            path = self.store / name
            self.assertTrue(path.is_symlink(), f"{name} is not a link again")
            self.assertEqual(str(path.readlink()), target)
        self.assertEqual(
            (self.store / "config.json").read_text(encoding="utf-8"),
            '{"auths": {}}\n',
        )
        self.assertFalse(self.manifest.exists())
        self.assertFalse(self.legacy_manifest.exists())
        self.assertFalse(self.legacy_lock.exists())

    def links_during_run(self):
        return (self.home / "links-during-run").read_text(encoding="utf-8")

    def test_successful_run_sees_no_links_and_restores_them(self):
        result = self.wrapped(
            LIST_LINKS + ' && cat "$HOME/.docker/contexts/meta/meta.json"'
            ' "$HOME/.docker/features.json"'
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.links_during_run(), "")
        self.assertEqual(result.stdout, '{"Name": "desktop-linux"}\n{"a": 1}\n')
        self.assert_restored()

    def test_tls_under_a_link_target_refuses_with_nothing_changed(self):
        (self.desktop / "contexts" / "tls" / "abc").mkdir(parents=True)
        result = self.wrapped('touch "$HOME/ran"')
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("refused: a link target holds TLS material", result.stderr)
        self.assertIn(str(self.store / "contexts" / "tls"), result.stderr)
        self.assertFalse((self.home / "ran").exists())
        self.assert_restored()

    def test_failed_run_keeps_its_exit_code_and_restores_the_links(self):
        result = self.wrapped(LIST_LINKS + " && exit 3")
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertEqual(self.links_during_run(), "")
        self.assert_restored()

    @unittest.skipUnless(Path("/proc/self/status").exists(), "reads SigIgn from /proc")
    def test_command_starts_with_sigpipe_and_sigxfsz_at_default(self):
        result = self.wrapped('grep "^SigIgn:" /proc/self/status > "$HOME/sigign"')
        self.assertEqual(result.returncode, 0, result.stderr)
        ignored = int((self.home / "sigign").read_text(encoding="utf-8").split()[1], 16)
        for sig in (signal.SIGPIPE, signal.SIGXFSZ):
            self.assertFalse(ignored & (1 << (sig - 1)), f"{sig.name} is ignored")
        self.assert_restored()

    def test_missing_command_exits_127_and_restores_the_links(self):
        result = self.cli("run", "--", "docker-links-no-such-command")
        self.assertEqual(result.returncode, 127, result.stderr)
        self.assertIn("could not start docker-links-no-such-command", result.stderr)
        self.assert_restored()

    def start(self, name):
        """Start a wrapped run whose child records the links it sees, writes its
        pid to started-<name>, and exits once release-<name> exists."""
        child = (
            f'find "$HOME/.docker" -mindepth 1 -type l > "$HOME/links-{name}"'
            f' && echo $$ > "$HOME/started-{name}"'
            f' && while [ ! -e "$HOME/release-{name}" ]; do sleep 0.05; done'
        )
        proc = subprocess.Popen(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), "run", "--", "sh", "-c", child],
            env=self.env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.addCleanup(self.stop, proc, name)
        marker = self.home / f"started-{name}"
        deadline = time.monotonic() + 20
        while not marker.exists() or not marker.read_text(encoding="utf-8"):
            self.assertIsNone(proc.poll(), f"run {name} exited before its child")
            self.assertLess(time.monotonic(), deadline, f"run {name} never started")
            time.sleep(0.05)
        self.assertEqual((self.home / f"links-{name}").read_text(encoding="utf-8"), "")
        return proc

    def stop(self, proc, name):
        (self.home / f"release-{name}").touch()
        if proc.poll() is None:
            proc.kill()
        proc.communicate(timeout=20)

    def release(self, proc, name):
        (self.home / f"release-{name}").touch()
        _, stderr = proc.communicate(timeout=20)
        self.assertEqual(proc.returncode, 0, stderr)

    def kill_run(self, proc, name):
        child = int((self.home / f"started-{name}").read_text(encoding="utf-8"))
        proc.kill()
        os.kill(child, signal.SIGKILL)
        proc.communicate(timeout=20)
        self.assertEqual(self.find_links(), [], "the killed run left no copies")
        self.assertTrue(self.manifest.is_file())

    def test_interrupted_run_restores_the_links(self):
        proc = self.start("a")
        proc.send_signal(signal.SIGTERM)
        _, stderr = proc.communicate(timeout=20)
        self.assertEqual(proc.returncode, 128 + signal.SIGTERM, stderr)
        self.assert_restored()

    def test_next_run_start_restores_what_a_killed_run_left(self):
        self.kill_run(self.start("a"), "a")
        result = self.wrapped(LIST_LINKS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("restored a killed run", result.stderr)
        self.assertEqual(self.links_during_run(), "")
        self.assert_restored()

    def test_restore_command_recovers_a_killed_run(self):
        self.kill_run(self.start("a"), "a")
        restore = self.cli("restore")
        self.assertEqual(restore.returncode, 0, restore.stderr)
        self.assert_restored()

    def test_restore_refuses_while_a_killed_wrappers_command_still_runs(self):
        proc = self.start("a")
        child = int((self.home / "started-a").read_text(encoding="utf-8"))
        proc.kill()
        proc.wait(timeout=20)
        restore = self.cli("restore")
        self.assertEqual(restore.returncode, 2, restore.stderr)
        self.assertEqual(self.find_links(), [], "copies removed under a live command")
        os.kill(child, signal.SIGKILL)
        deadline = time.monotonic() + 20
        while Path(f"/proc/{child}").exists():
            self.assertLess(time.monotonic(), deadline, "the command never exited")
            time.sleep(0.05)
        restore = self.cli("restore")
        self.assertEqual(restore.returncode, 0, restore.stderr)
        self.assert_restored()

    def test_overlapping_runs_keep_the_copies_until_the_last_exits(self):
        first = self.start("a")
        second = self.start("b")
        self.release(first, "a")
        self.assertEqual(self.find_links(), [], "copies removed under a live run")
        self.assertTrue((self.store / "contexts" / "meta" / "meta.json").is_file())
        self.release(second, "b")
        self.assert_restored()

    def test_restore_command_refuses_while_a_run_is_live(self):
        proc = self.start("a")
        restore = self.cli("restore")
        self.assertEqual(restore.returncode, 2)
        self.assertIn(str(proc.pid), restore.stderr)
        self.assertEqual(self.find_links(), [])
        self.release(proc, "a")
        self.assert_restored()

    def test_dangling_link_is_removed_for_the_run_and_recreated_after(self):
        Path(self.desktop / "features.json").unlink()
        result = self.wrapped(
            LIST_LINKS + ' && test ! -e "$HOME/.docker/features.json"'
            ' && cat "$HOME/.docker/contexts/meta/meta.json"'
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.links_during_run(), "")
        self.assertEqual(result.stdout, '{"Name": "desktop-linux"}\n')
        self.assert_restored()
        self.assertFalse((self.store / "features.json").exists(), "still dangling")

    def test_killed_run_with_a_dangling_link_is_recovered(self):
        Path(self.desktop / "features.json").unlink()
        self.kill_run(self.start("a"), "a")
        feature_link = self.store / "features.json"
        self.assertFalse(feature_link.is_symlink() or feature_link.exists())
        self.assertEqual(self.cli("restore").returncode, 0)
        self.assert_restored()

    def test_store_root_that_is_itself_a_link_is_swapped_and_restored(self):
        real_store = self.desktop.parent / "linked-store"
        self.store.rename(real_store)
        Path(self.store).symlink_to(str(real_store))
        result = self.wrapped(
            LIST_LINKS + ' && test ! -L "$HOME/.docker"'
            ' && cat "$HOME/.docker/contexts/meta/meta.json"'
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.links_during_run(), "")
        self.assertEqual(result.stdout, '{"Name": "desktop-linux"}\n')
        self.assertTrue(self.store.is_symlink())
        self.assertEqual(str(self.store.readlink()), str(real_store))
        for name, target in self.links.items():
            self.assertEqual(str((real_store / name).readlink()), target)
        self.assertFalse(self.manifest.exists())

    def test_restore_leaves_a_link_docker_desktop_recreated(self):
        self.kill_run(self.start("a"), "a")
        copy = self.store / "features.json"
        copy.unlink()
        Path(copy).symlink_to(self.links["features.json"])
        self.assertEqual(self.cli("restore").returncode, 0)
        self.assert_restored()

    def test_swap_state_lives_under_a_private_ev_and_not_in_home(self):
        result = self.wrapped(
            'ls -A "$HOME" > "$HOME/home-during-run"'
            ' && ls -A "$HOME/.ev" > "$HOME/ev-during-run"'
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        during = (self.home / "home-during-run").read_text(encoding="utf-8")
        self.assertNotIn(".docker-link-swap", during)
        self.assertEqual(
            (self.home / "ev-during-run").read_text(encoding="utf-8").split(),
            [".docker-link-swap.json", ".docker-link-swap.lock"],
        )
        self.assertEqual(Path(self.home / ".ev").stat().st_mode & 0o777, 0o700)
        self.assert_restored()

    def leave_legacy_state(self):
        """A killed run, its manifest at the earlier version's home-root paths."""
        self.kill_run(self.start("a"), "a")
        Path(self.manifest).replace(self.legacy_manifest)
        self.legacy_lock.write_text("", encoding="utf-8")

    def test_restore_recovers_a_killed_run_from_the_legacy_manifest(self):
        self.leave_legacy_state()
        restore = self.cli("restore")
        self.assertEqual(restore.returncode, 0, restore.stderr)
        self.assert_restored()

    def test_next_run_start_recovers_the_legacy_manifest(self):
        self.leave_legacy_state()
        result = self.wrapped(LIST_LINKS)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("restored a killed run", result.stderr)
        self.assertEqual(self.links_during_run(), "")
        self.assert_restored()

    def test_manifest_at_both_paths_is_refused_with_nothing_changed(self):
        self.leave_legacy_state()
        (self.home / ".ev").mkdir(exist_ok=True)
        self.manifest.write_text('{"links": [], "holders": []}\n', encoding="utf-8")
        for args in (("restore",), ("run", "--", "sh", "-c", 'touch "$HOME/ran"')):
            result = self.cli(*args)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn("refused: both", result.stderr)
        self.assertFalse((self.home / "ran").exists())
        self.assertTrue(self.legacy_manifest.is_file())
        self.assertTrue(self.legacy_lock.exists())
        self.assertEqual(self.find_links(), [], "the killed run's copies were touched")

    def test_a_live_legacy_holder_keeps_its_manifest_in_place(self):
        proc = self.start("a")
        Path(self.manifest).replace(self.legacy_manifest)
        self.legacy_lock.write_text("", encoding="utf-8")
        for args in (("restore",), ("run", "--", "sh", "-c", 'touch "$HOME/ran"')):
            result = self.cli(*args)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn("still holds", result.stderr)
        self.assertFalse((self.home / "ran").exists())
        self.assertTrue(self.legacy_manifest.is_file())
        self.assertTrue(self.legacy_lock.exists())
        Path(self.legacy_manifest).replace(self.manifest)
        self.release(proc, "a")
        self.legacy_lock.unlink()
        self.assert_restored()


if __name__ == "__main__":
    unittest.main(verbosity=2)
