# test-scope: plugins/speech/skills/*/SKILL.md plugins/speech/scripts/* plugins/speech/hooks/*.sh
import base64
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import zipfile
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent


def load_pydeps():
    spec = importlib.util.spec_from_file_location("speech_pydeps", HERE / "pydeps.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


PLUGIN = HERE.parent
SCRIPT = HERE / "pydeps.py"
NAME, VERSION = "fakedeps", "1.0"
MODULES = {
    "numpy/__init__.py": "VALUE = 42\n",
    "onnxruntime/__init__.py": "VALUE = 7\n",
}


def make_wheel(folder):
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
            "SPEECH_PYDEPS_INTERPRETER": sys.executable,
        }

    def pydeps(
        self, action: str, *args: str, env: dict[str, str] | None = None
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603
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
            "import numpy, onnxruntime\nprint(numpy.VALUE, onnxruntime.VALUE)\n",
            encoding="utf-8",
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

    def age(self, path: Path, days: float) -> None:
        when = time.time() - days * 86400
        for p in [*path.rglob("*"), path]:
            os.utime(p, (when, when))

    def test_an_install_removes_sibling_sets_unused_for_over_a_week(self):
        self.pydeps("install", "--data-dir", str(self.data))
        (old,) = self.installs()
        self.age(self.data / "python" / old, 30)
        tag = sys.implementation.cache_tag
        stale = self.data / "python" / f"aaaaaaaaaaaa-{tag}"
        recent = self.data / "python" / f"bbbbbbbbbbbb-{tag}"
        dead_partial = self.data / "python" / f"cccccccccccc-{tag}.partial-1"
        unmarked = self.data / "python" / f"dddddddddddd-{tag}"
        unrelated = self.data / "python" / "notes"
        for d in (stale, recent, dead_partial, unmarked, unrelated):
            (d / "pkg").mkdir(parents=True)
        (stale / ".pydeps-used").touch()
        for d in (stale, dead_partial, unmarked, unrelated):
            self.age(d, 30)
        self.lock.write_text(
            self.lock.read_text(encoding="utf-8") + "# bumped\n", encoding="utf-8"
        )
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "installed"), r.stderr)
        left = set(self.installs())
        self.assertNotIn(old, left, "the set unused for 30 days should be removed")
        self.assertNotIn(stale.name, left, "a stale sibling set should be removed")
        self.assertNotIn(dead_partial.name, left, "a dead partial should be removed")
        self.assertIn(recent.name, left, "a set used within the week should stay")
        self.assertIn(
            unrelated.name, left, "a directory pydeps did not name should stay"
        )
        self.assertIn(
            unmarked.name, left, "a set an older version left unmarked should stay"
        )
        self.assertTrue(
            (unmarked / ".pydeps-used").exists(),
            "an unmarked set should be marked on first sight",
        )
        self.assertEqual(len(left), 4, left)

    def test_a_run_keeps_its_set_from_being_removed(self):
        self.pydeps("install", "--data-dir", str(self.data))
        (old,) = self.installs()
        self.age(self.data / "python" / old, 30)
        script = self.tmp / "use.py"
        script.write_text("import numpy\n", encoding="utf-8")
        r = self.pydeps("run", "--data-dir", str(self.data), "--", str(script))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.lock.write_text(
            self.lock.read_text(encoding="utf-8") + "# bumped\n", encoding="utf-8"
        )
        self.pydeps("install", "--data-dir", str(self.data))
        self.assertIn(old, self.installs(), "a set a run just used should stay")
        self.assertEqual(len(self.installs()), 2)

    def test_a_sibling_set_that_cannot_be_moved_is_left_and_the_install_succeeds(self):
        pydeps = load_pydeps()
        stale = self.data / "python" / f"aaaaaaaaaaaa-{sys.implementation.cache_tag}"
        (stale / "pkg").mkdir(parents=True)
        (stale / ".pydeps-used").touch()
        self.age(stale, 30)
        locked = PermissionError(32, "in use by another process")
        with (
            mock.patch.dict(
                os.environ, {k: self.env[k] for k in ("PIP_NO_INDEX", "PIP_FIND_LINKS")}
            ),
            mock.patch.object(pydeps.os, "rename", side_effect=locked) as rename,
        ):
            self.assertEqual(pydeps.install(self.data, self.lock), "installed")
        self.assertTrue(rename.called, "the stale set reaches the rename")
        self.assertIn(stale.name, self.installs(), "a locked set should be skipped")
        self.assertEqual(len(self.installs()), 2)

    def test_a_wrong_hash_fails_with_the_reason_and_a_repair_line_and_leaves_nothing(
        self,
    ):
        self.lock.write_text(lock_text("0" * 64), encoding="utf-8")
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 1)
        self.assertIn("speech: pip install --require-hashes failed", r.stderr)
        self.assertRegex(
            r.stderr, r"Repair with: .*pydeps\.py.* '?install'? '?--data-dir"
        )
        self.assertEqual(self.installs(), [])

    def test_a_lock_without_hashes_is_refused(self):
        self.lock.write_text(f"{NAME}=={VERSION}\n", encoding="utf-8")
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.installs(), [])

    def test_a_set_that_stops_loading_is_rebuilt(self):
        self.pydeps("install", "--data-dir", str(self.data))
        (installed,) = (self.data / "python").glob("*")
        (installed / "onnxruntime" / "__init__.py").write_text(
            'raise ImportError("broken")\n', encoding="utf-8"
        )
        r = self.pydeps("install", "--data-dir", str(self.data))
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "installed"), r.stderr)

    def test_ambient_packages_do_not_satisfy_the_probe(self):
        self.pydeps("install", "--data-dir", str(self.data))
        (installed,) = (self.data / "python").glob("*")
        shutil.rmtree(installed / "onnxruntime")
        ambient = self.tmp / "ambient"
        for name in ("numpy", "onnxruntime"):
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
        self.assertRegex(r.stderr, r"'?install'? '?--data-dir")
        self.assertEqual(r.stdout, "")
        self.assertEqual(self.installs(), [])

    def test_check_reports_the_install_and_never_installs(self):
        r = self.pydeps("check", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 1)
        self.assertRegex(
            r.stdout,
            r"(?m)^FAIL  Python packages  not installed .*'?install'? '?--data-dir",
        )
        self.assertEqual(self.installs(), [])
        self.pydeps("install", "--data-dir", str(self.data))
        r = self.pydeps("check", "--data-dir", str(self.data))
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertRegex(r.stdout, r"(?m)^PASS  Python packages  ")


class DataDir(unittest.TestCase):
    def test_resolution_order(self):
        pydeps = load_pydeps()
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp)
            (config / "plugins/data/speech-market").mkdir(parents=True)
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
                    config / "plugins/data/speech-market",
                )
                os.environ["CLAUDE_PLUGIN_DATA"] = str(
                    config / "plugins/data/speech-elsewhere"
                )
                self.assertEqual(
                    pydeps.data_dir(None), config / "plugins/data/speech-elsewhere"
                )
            finally:
                for k, v in old.items():
                    os.environ.pop(k, None) if v is None else os.environ.__setitem__(
                        k, v
                    )


class RepairLine(unittest.TestCase):
    def test_on_windows_it_is_a_powershell_5_1_command(self):
        pydeps = load_pydeps()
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
            r = subprocess.run(  # noqa: S603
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


class NoRuntimeFetch(unittest.TestCase):
    """Nothing the skills or scripts run fetches a package; the install hook, through pydeps.py, is the only fetch."""

    FETCH = re.compile(
        r"\buv\s+(run|pip|tool|sync)\b|\buvx\b|\bpip3?\s+install\b|-m\s+pip\b|--with-requirements"
    )
    OWNERS = frozenset({"pydeps.py", "test_speech_pydeps.py"})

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
        self.pydeps = load_pydeps()

    def install_as(self, chosen):
        """pydeps.py install in the plugin copy, as the child handed over to `chosen`, with only self.bin on PATH."""
        r = subprocess.run(  # noqa: S603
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
                "SPEECH_PYDEPS_INTERPRETER": str(chosen),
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
