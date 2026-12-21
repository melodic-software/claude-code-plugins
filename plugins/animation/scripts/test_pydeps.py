# test-scope: plugins/animation/skills/*/SKILL.md plugins/animation/skills/*/scripts/* plugins/animation/scripts/* plugins/animation/hooks/*.sh
"""pydeps.py: the hash-locked on-demand install (first install, no-op rerun, a failed install) and the run launcher.

The lock is a local wheel that provides the numpy and cv2 modules, installed with pip's own PIP_NO_INDEX and
PIP_FIND_LINKS, so no test reaches a package index.
"""

import base64
import contextlib
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from typing import ClassVar
from unittest import mock

HERE = Path(__file__).resolve().parent
PLUGIN = HERE.parent
SCRIPT = HERE / "pydeps.py"
NAME, VERSION = "fakedeps", "1.0"
MODULES = {"numpy/__init__.py": "VALUE = 42\n", "cv2/__init__.py": "VALUE = 7\n"}


def make_wheel(folder):
    """A pure-python wheel providing the numpy and cv2 modules; returns (wheel path, sha256 hex)."""
    dist = f"{NAME}-{VERSION}.dist-info"
    files = {
        **MODULES,
        f"{dist}/METADATA": f"Metadata-Version: 2.1\nName: {NAME}\nVersion: {VERSION}\n",
        f"{dist}/WHEEL": "Wheel-Version: 1.0\nGenerator: test\nRoot-Is-Purelib: true\nTag: py3-none-any\n",
    }
    record = (
        "".join(
            f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(c.encode()).digest()).rstrip(b'=').decode()},{len(c)}\n"
            for p, c in files.items()
        )
        + f"{dist}/RECORD,,\n"
    )
    path = Path(folder) / f"{NAME}-{VERSION}-py3-none-any.whl"
    with zipfile.ZipFile(path, "w") as z:
        for p, c in {**files, f"{dist}/RECORD": record}.items():
            z.writestr(p, c)
    return path, hashlib.sha256(path.read_bytes()).hexdigest()


def lock_text(digest):
    return f"{NAME}=={VERSION} \\\n    --hash=sha256:{digest}\n"


def have_pip():
    return (
        subprocess.run(
            [sys.executable, "-m", "pip", "--version"], capture_output=True
        ).returncode
        == 0
    )


@unittest.skipUnless(
    sys.version_info >= (3, 12) and have_pip(), "needs Python 3.12 or later with pip"
)
class OnDemandInstall(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.wheels = self.tmp / "wheels"
        self.wheels.mkdir()
        self.data = self.tmp / "data"
        _, digest = make_wheel(self.wheels)
        self.lock = self.tmp / "requirements.txt"
        self.lock.write_text(lock_text(digest), encoding="utf-8")
        self.env = {
            **os.environ,
            "PIP_NO_INDEX": "1",
            "PIP_FIND_LINKS": str(self.wheels),
            "ANIMATION_PYDEPS_INTERPRETER": sys.executable,
        }

    def pydeps(self, action, *args, env=None):
        return subprocess.run(  # noqa: S603  # invokes pydeps.py under test with sys.executable
            [
                sys.executable,
                str(SCRIPT),
                action,
                "--requirements",
                str(self.lock),
                *args,
            ],
            capture_output=True,
            text=True,
            env=env or self.env,
        )

    def installs(self):
        return (
            sorted(p.name for p in (self.data / "python").glob("*"))
            if (self.data / "python").is_dir()
            else []
        )

    def test_first_install_then_run_against_it(self):
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "installed"), r.stderr)
        self.assertEqual(len(self.installs()), 1)
        script = self.tmp / "use.py"
        script.write_text(
            "import numpy, cv2\nprint(numpy.VALUE, cv2.VALUE)\n", encoding="utf-8"
        )
        r = self.pydeps(
            "run",
            "--data-dir",
            str(self.data),
            "--",
            str(script),
            env={**self.env, "PYTHONPATH": ""},
        )
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "42 7"), r.stderr)

    def test_second_session_is_a_no_op(self):
        self.assertEqual(
            self.pydeps("install", "--data-dir", str(self.data)).stdout.strip(),
            "installed",
        )
        before = self.installs()
        empty = self.tmp / "empty"
        empty.mkdir()
        r = self.pydeps(
            "install",
            "--data-dir",
            str(self.data),
            env={**self.env, "PIP_FIND_LINKS": str(empty)},
        )
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "ready"), r.stderr)
        self.assertEqual(self.installs(), before)

    def test_changed_lock_installs_beside_the_old_set(self):
        self.pydeps("install", "--data-dir", str(self.data))
        self.lock.write_text(
            self.lock.read_text(encoding="utf-8") + "# bumped\n", encoding="utf-8"
        )
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual(r.stdout.strip(), "installed", r.stderr)
        self.assertEqual(len(self.installs()), 2)

    def test_a_wrong_hash_fails_with_the_reason_and_a_repair_line_and_leaves_nothing(
        self,
    ):
        self.lock.write_text(lock_text("0" * 64), encoding="utf-8")
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 1)
        self.assertIn("animation: pip install --require-hashes failed", r.stderr)
        self.assertRegex(r.stderr, r"Repair with: .*pydeps\.py.* install --data-dir")
        self.assertEqual(self.installs(), [])

    def test_a_lock_without_hashes_is_refused(self):
        self.lock.write_text(f"{NAME}=={VERSION}\n", encoding="utf-8")
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.installs(), [])

    def test_a_set_that_stops_loading_is_rebuilt(self):
        self.pydeps("install", "--data-dir", str(self.data))
        (installed,) = (self.data / "python").glob("*")
        (installed / "cv2" / "__init__.py").write_text(
            'raise ImportError("broken")\n', encoding="utf-8"
        )
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "installed"), r.stderr)

    def test_ambient_packages_do_not_satisfy_the_probe(self):
        self.pydeps("install", "--data-dir", str(self.data))
        (installed,) = (self.data / "python").glob("*")
        shutil.rmtree(installed / "cv2")
        ambient = self.tmp / "ambient"
        for name in ("numpy", "cv2"):
            (ambient / name).mkdir(parents=True)
            (ambient / name / "__init__.py").write_text("", encoding="utf-8")
        r = self.pydeps(
            "install",
            "--data-dir",
            str(self.data),
            env={**self.env, "PYTHONPATH": str(ambient)},
        )
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "installed"), r.stderr)

    def test_run_never_installs(self):
        script = self.tmp / "use.py"
        script.write_text('print("ran")\n', encoding="utf-8")
        r = self.pydeps("run", "--data-dir", str(self.data), "--", str(script))
        self.assertEqual(r.returncode, 2)
        self.assertIn("install_python_deps_enabled", r.stderr)
        self.assertIn("install --data-dir", r.stderr)
        self.assertEqual(r.stdout, "")
        self.assertEqual(self.installs(), [])

    def test_check_reports_the_install_and_never_installs(self):
        r = self.pydeps("check", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 1)
        self.assertRegex(
            r.stdout, r"(?m)^FAIL  Python packages  not installed .*install --data-dir"
        )
        self.assertEqual(self.installs(), [])
        self.pydeps("install", "--data-dir", str(self.data))
        r = self.pydeps("check", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertRegex(r.stdout, r"(?m)^PASS  Python packages  ")


class DataDir(unittest.TestCase):
    def test_resolution_order(self):
        sys.path.insert(0, str(HERE))
        try:
            import pydeps
        finally:
            sys.path.remove(str(HERE))
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp)
            (config / "plugins/data/animation-market").mkdir(parents=True)
            env = {
                "CLAUDE_CONFIG_DIR": str(config),
                "CLAUDE_PLUGIN_DATA": str(config / "plugins/data/other-market"),
            }
            old = {k: os.environ.get(k) for k in env}
            os.environ.update(env)
            try:
                self.assertEqual(pydeps.data_dir("/explicit"), Path("/explicit"))
                self.assertEqual(
                    pydeps.data_dir("${CLAUDE_PLUGIN_DATA}"),
                    config / "plugins/data/animation-market",
                )
                os.environ["CLAUDE_PLUGIN_DATA"] = str(
                    config / "plugins/data/animation-elsewhere"
                )
                self.assertEqual(
                    pydeps.data_dir(None), config / "plugins/data/animation-elsewhere"
                )
            finally:
                for k, v in old.items():
                    os.environ.pop(k, None) if v is None else os.environ.__setitem__(
                        k, v
                    )


class RepairLine(unittest.TestCase):
    def test_on_windows_it_is_a_powershell_5_1_command(self):
        sys.path.insert(0, str(HERE))
        try:
            import pydeps
        finally:
            sys.path.remove(str(HERE))
        real = sys.platform
        sys.platform = "win32"
        try:
            line = pydeps.repair_line("D:\\data\\o'brien\\data")
        finally:
            sys.platform = real
        self.assertTrue(line.startswith("& '"), line)
        self.assertTrue(line.endswith("'--data-dir' 'D:\\data\\o''brien\\data'"), line)
        self.assertNotIn("&&", line)


@unittest.skipUnless(os.name == "posix", "fake interpreters are shell scripts")
class Launcher(unittest.TestCase):
    def test_an_older_python3_hands_over_to_the_interpreter_the_hook_chose(self):
        with tempfile.TemporaryDirectory() as tmp:
            fake, log = Path(tmp) / "bin", Path(tmp) / "log"
            fake.mkdir()
            (fake / "python3").write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
            (fake / "python").write_text(
                f'#!/bin/sh\n[ "$1" = -I ] && exit 0\necho "$@" > {log}\n',
                encoding="utf-8",
            )
            for f in fake.iterdir():
                f.chmod(0o755)
            code = 'import sys, pydeps; pydeps.MIN_PYTHON = (99, 0); sys.exit(pydeps.main(["run", "--", "x.py"]))'
            env = {**os.environ, "PATH": f"{fake}{os.pathsep}/usr/bin{os.pathsep}/bin"}
            r = subprocess.run(  # noqa: S603  # invokes sys.executable in test handover probe
                [sys.executable, "-c", code],
                cwd=HERE,
                env=env,
                capture_output=True,
                text=True,
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(
                log.read_text(encoding="utf-8").split(),
                [str(SCRIPT), "run", "--", "x.py"],
            )

    def test_a_python_below_the_floor_with_none_to_hand_over_to_says_which_it_needs(
        self,
    ):
        code = (
            "import sys, pydeps; pydeps.MIN_PYTHON = (99, 0); pydeps.interpreter = lambda: None; "
            'sys.exit(pydeps.main(["install", "--data-dir", "/nowhere"]))'
        )
        r = subprocess.run(  # noqa: S603  # invokes sys.executable in test floor check
            [sys.executable, "-c", code],
            cwd=HERE,
            capture_output=True,
            text=True,
            env={
                k: v
                for k, v in os.environ.items()
                if k != "ANIMATION_PYDEPS_INTERPRETER"
            },
        )
        self.assertEqual(r.returncode, 1)
        self.assertIn("animation: Python 99.0 or later is required", r.stderr)


def import_pydeps():
    sys.path.insert(0, str(HERE))
    try:
        import pydeps
    finally:
        sys.path.remove(str(HERE))
    return pydeps


class UntrustedWorkingDirectory(unittest.TestCase):
    """The hook and the skills run in the user's project, whose files are not the plugin's."""

    def test_wheels_only_covers_every_package_when_none_may_build_from_source(self):
        pydeps = import_pydeps()
        calls = []

        def fake_run(args, **_kwargs):
            calls.append(args)
            return subprocess.CompletedProcess(args, 1, "", "refused")

        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(pydeps.subprocess, "run", fake_run),
        ):
            lock = Path(tmp) / "requirements.txt"
            lock.write_text(
                "foo[bar]==1.0 \\\n    --hash=sha256:aa\n", encoding="utf-8"
            )
            with self.assertRaises(pydeps.Broken):
                pydeps.install(Path(tmp) / "data", lock)
        self.assertEqual(calls[0][calls[0].index("--only-binary") + 1], ":all:")

    def test_the_version_probe_imports_nothing_from_the_working_directory(self):
        pydeps = import_pydeps()
        with tempfile.TemporaryDirectory() as tmp:
            marker = Path(tmp) / "ran"
            (Path(tmp) / "sysconfig.py").write_text(
                f'open({str(marker)!r}, "w").close()\n', encoding="utf-8"
            )
            old = Path.cwd()
            os.chdir(tmp)
            try:
                pydeps._runs_supported(sys.executable)
            finally:
                os.chdir(old)
            self.assertFalse(marker.exists())

    def test_on_windows_the_interpreter_search_skips_the_working_directory(self):
        pydeps = import_pydeps()
        real = sys.platform
        sys.platform = "win32"
        try:
            with (
                mock.patch.dict(os.environ),
                mock.patch.object(pydeps.shutil, "which", return_value=None),
            ):
                os.environ.pop("NoDefaultCurrentDirectoryInExePath", None)
                pydeps.interpreter()
                self.assertEqual(
                    os.environ.get("NoDefaultCurrentDirectoryInExePath"),  # noqa: SIM112  # exact Windows mixed-case env var asserted on POSIX
                    "1",
                )
        finally:
            sys.platform = real


class NoRuntimeFetch(unittest.TestCase):
    """Nothing the skills or scripts run fetches a package; the install hook, through pydeps.py, is the only fetch."""

    FETCH = re.compile(
        r"\buv\s+(run|pip|tool|sync)\b|\buvx\b|\bpip3?\s+install\b|-m\s+pip\b|--with-requirements"
    )
    OWNERS: ClassVar[set[str]] = {"pydeps.py", "test_pydeps.py"}

    def test_no_skill_or_script_fetches_a_package(self):
        runnable = [
            *PLUGIN.glob("skills/**/SKILL.md"),
            *PLUGIN.glob("skills/**/scripts/*"),
            *PLUGIN.glob("scripts/*"),
            *PLUGIN.glob("hooks/*.sh"),
        ]
        found = [
            f"{p.relative_to(PLUGIN)}: {m.group(0)}"
            for p in runnable
            if p.is_file()
            and p.name not in self.OWNERS
            and not p.name.endswith(".test.sh")
            for m in self.FETCH.finditer(
                p.read_text(encoding="utf-8", errors="replace")
            )
        ]
        self.assertEqual(found, [])


@unittest.skipUnless(
    os.name == "posix" and sys.version_info >= (3, 12) and have_pip(),
    "needs a POSIX Python 3.12 or later with pip: the PATH candidate is a symlink",
)
class ReadyStamp(unittest.TestCase):
    """The ready stamp lets the SessionStart hook skip starting Python. Only an install through an interpreter the
    hook can see on PATH writes it; a run or check that finds the set broken drops it."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.root = self.tmp / "plugin"
        (self.root / "scripts").mkdir(parents=True)
        for name in ("pydeps.py", "pydeps.json", "claude_config_dir.py"):
            shutil.copy(HERE / name, self.root / "scripts" / name)
        wheels = self.tmp / "wheels"
        wheels.mkdir()
        _, digest = make_wheel(wheels)
        self.lock = self.root / "requirements.txt"
        self.lock.write_text(lock_text(digest), encoding="utf-8")
        self.pip = {"PIP_NO_INDEX": "1", "PIP_FIND_LINKS": str(wheels)}
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.data = self.tmp / "data"
        self.stamp = self.data / "python" / ".hook-ready"
        self.pydeps = import_pydeps()

    def install_as(self, chosen):
        """pydeps.py install in the plugin copy, as the child handed over to `chosen`, with only self.bin on PATH."""
        r = subprocess.run(  # noqa: S603  # invokes pydeps.py under test with sys.executable
            [
                sys.executable,
                str(self.root / "scripts" / "pydeps.py"),
                "install",
                "--data-dir",
                str(self.data),
            ],
            capture_output=True,
            text=True,
            cwd=self.root / "scripts",
            env={
                **os.environ,
                **self.pip,
                "PATH": str(self.bin),
                "ANIMATION_PYDEPS_INTERPRETER": str(chosen),
            },
        )
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "installed"), r.stderr)

    def install_here(self):
        with mock.patch.dict(os.environ, self.pip):
            self.pydeps.install(self.data, self.lock)

    def stamped(self):
        self.stamp.parent.mkdir(parents=True, exist_ok=True)
        self.stamp.write_text("pydeps-hook-ready 1\n", encoding="utf-8")

    def test_an_install_through_a_candidate_on_path_writes_the_stamp_the_hook_reads(
        self,
    ):
        python3 = self.bin / "python3"
        python3.symlink_to(sys.executable)
        self.install_as(python3)
        (target,) = [p for p in (self.data / "python").iterdir() if p.is_dir()]
        self.assertEqual(
            self.stamp.read_text(encoding="utf-8").splitlines(),
            [
                "pydeps-hook-ready 1",
                str(self.root.resolve()),
                str(target),
                "python3.13=",
                "python3.12=",
                f"python3={python3}",
                "python=",
            ],
        )

    def test_an_interpreter_only_the_launcher_listed_writes_no_stamp(self):
        self.install_as(sys.executable)
        self.assertEqual(
            len([p for p in (self.data / "python").iterdir() if p.is_dir()]), 1
        )
        self.assertFalse(self.stamp.exists())

    def test_an_interpreter_named_outside_the_hooks_candidates_writes_no_stamp(self):
        config_path = self.root / "scripts" / "pydeps.json"
        config = json.loads(config_path.read_text(encoding="utf-8"))
        config.pop("python_min", None)
        config["pythons"] = sorted(
            {f"{sys.version_info[0]}.{sys.version_info[1]}", "3.14"}
        )
        config_path.write_text(json.dumps(config), encoding="utf-8")
        python314 = self.bin / "python3.14"
        python314.symlink_to(sys.executable)
        self.install_as(python314)
        self.assertEqual(
            len([p for p in (self.data / "python").iterdir() if p.is_dir()]), 1
        )
        self.assertFalse(self.stamp.exists())

    def test_run_drops_the_stamp_when_the_set_is_missing_or_the_script_fails(self):
        script = self.tmp / "exit.py"
        script.write_text("import sys\nsys.exit(int(sys.argv[1]))\n", encoding="utf-8")
        self.stamped()
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(
                self.pydeps.run(self.data, [str(script), "0"], self.lock), 2
            )
            self.assertFalse(self.stamp.exists())
            self.assertEqual(
                self.pydeps.run(self.data, [str(script), "0"], self.lock), 2
            )
        self.install_here()
        self.stamped()
        self.assertEqual(self.pydeps.run(self.data, [str(script), "0"], self.lock), 0)
        self.assertTrue(self.stamp.exists())
        self.assertEqual(self.pydeps.run(self.data, [str(script), "3"], self.lock), 3)
        self.assertFalse(self.stamp.exists())

    def test_a_failed_run_with_a_stamp_prints_the_repair_line(self):
        script = self.tmp / "fail.py"
        script.write_text("import sys\nsys.exit(1)\n", encoding="utf-8")
        self.install_here()
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(self.pydeps.run(self.data, [str(script)], self.lock), 1)
        self.assertEqual(err.getvalue(), "")
        self.stamped()
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(self.pydeps.run(self.data, [str(script)], self.lock), 1)
        self.assertIn(self.pydeps.repair_line(self.data), err.getvalue())
        self.assertFalse(self.stamp.exists())

    def test_check_drops_the_stamp_when_a_row_fails(self):
        self.stamped()
        with (
            contextlib.redirect_stdout(io.StringIO()),
            mock.patch.object(self.pydeps, "CHECK_TOOLS", {}),
        ):
            self.assertEqual(self.pydeps.check(self.data, self.lock), 1)
            self.assertFalse(self.stamp.exists())
            self.install_here()
            self.stamped()
            self.assertEqual(self.pydeps.check(self.data, self.lock), 0)
            self.assertTrue(self.stamp.exists())


if __name__ == "__main__":
    unittest.main()
