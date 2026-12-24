#!/usr/bin/env python3
# test-scope: biome.json package-lock.json lib/ratchet.py .github/scripts/pr-require-checks/install-ci-requirements.sh
# test-scope: scripts/pre-pr-check.sh scripts/lib/gate-entry.sh scripts/lib/standards-cache.sh scripts/lib/pre-pr-parity.sh scripts/lib/shell-portability-scope.sh scripts/lib/changed-files.sh
"""Unit tests for scripts/lint-ratchet.py."""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_leaked_git_var, None)
os.environ["GIT_CONFIG_GLOBAL"] = os.devnull
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

REPO_ROOT = Path(__file__).resolve().parent.parent
MODULE_PATH = Path(__file__).resolve().parent / "lint-ratchet.py"
SPEC = importlib.util.spec_from_file_location("lint_ratchet", MODULE_PATH)
assert SPEC and SPEC.loader
lint_ratchet = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(lint_ratchet)


class LintRatchetTest(unittest.TestCase):
    def test_rel_posix_preserves_dot_prefix_and_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self.assertEqual(
                lint_ratchet.rel_posix(".github/x.py", root), ".github/x.py"
            )
            self.assertEqual(
                lint_ratchet.rel_posix("./.github/x.py", root), ".github/x.py"
            )
            target = root / "real.py"
            target.write_text("x = 1\n", encoding="utf-8")
            link = root / "linked.py"
            link.symlink_to(target)
            self.assertEqual(lint_ratchet.rel_posix(str(link), root), "linked.py")

    def test_measure_biome_counts_baselined_and_fails_on_config_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            payload = (
                '{"diagnostics": ['
                '{"category": "lint/style/useTemplate", "severity": "information", "location": {"path": "lib/a.mjs"}},'
                '{"category": "lint/style/useNumberNamespace", "severity": "information", "location": {"path": "lib/a.mjs"}},'
                '{"category": "lint/correctness/noUnusedVariables", "severity": "error", "location": {"path": "lib/a.mjs"}},'
                '{"category": "lint/suspicious/noAssignInExpressions", "severity": "warning", "location": {"path": "scripts/b.mjs"}}'
                "]}"
            )
            ok = subprocess.CompletedProcess([], 1, stdout=payload, stderr="")
            with (
                mock.patch.object(
                    lint_ratchet, "resolve_biome", return_value="/usr/bin/biome"
                ),
                mock.patch.object(lint_ratchet, "run_tool", return_value=ok),
            ):
                counts = lint_ratchet.measure_biome(root)
            self.assertEqual(counts, {"lib/a.mjs": 2, "scripts/b.mjs": 1})

            cfg_err = subprocess.CompletedProcess(
                [],
                1,
                stdout='{"diagnostics": [{"category": "configuration", "severity": "error", "description": "bad"}]}',
                stderr="",
            )
            with (
                mock.patch.object(
                    lint_ratchet, "resolve_biome", return_value="/usr/bin/biome"
                ),
                mock.patch.object(lint_ratchet, "run_tool", return_value=cfg_err),
                self.assertRaises(SystemExit) as ctx,
            ):
                lint_ratchet.measure_biome(root)
            self.assertEqual(ctx.exception.code, 2)

    def test_pyright_diagnostics_leave_out_missing_imports_and_count_lines_from_1(
        self,
    ) -> None:
        payload = json.dumps(
            {
                "generalDiagnostics": [
                    {"file": "/tree/scripts/x.py", "rule": "reportMissingImports"},
                    {
                        "file": "/tree/scripts/x.py",
                        "rule": "reportCallIssue",
                        "message": "wrong call",
                        "range": {"start": {"line": 4, "character": 0}},
                    },
                    {"file": "/tree/lib/y.py", "severity": "error"},
                ],
                "summary": {"filesAnalyzed": 2},
            }
        )
        self.assertEqual(
            lint_ratchet.parse_pyright_output(payload, Path("/tree")),
            (
                [
                    ("scripts/x.py", 5, "reportCallIssue", "wrong call"),
                    ("lib/y.py", None, "error", ""),
                ],
                2,
            ),
        )

    @unittest.skipIf(os.name == "nt", "Windows has no SIGTERM to catch")
    def test_a_stopped_pyright_run_leaves_no_environment_behind(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bin_dir, temp_dir = Path(tmp) / "bin", Path(tmp) / "tmp"
            bin_dir.mkdir()
            temp_dir.mkdir()
            started = Path(tmp) / "started"
            pyright = bin_dir / "pyright"
            pyright.write_text(
                "#!/bin/sh\n"
                f'[ "$1" != --version ] || {{ echo "pyright {lint_ratchet.pinned_pyright_version()}"; exit 0; }}\n'
                f': >"{started}"\n'
                "exec sleep 60\n",
                encoding="utf-8",
            )
            pyright.chmod(0o755)
            env = {
                **os.environ,
                "PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
                "TMPDIR": str(temp_dir),
            }
            process = subprocess.Popen(  # noqa: S603  # runs the script under test
                [sys.executable, str(MODULE_PATH), "pyright", "--root", tmp], env=env
            )
            try:
                deadline = time.monotonic() + 30
                while not started.exists() and time.monotonic() < deadline:
                    time.sleep(0.05)
                self.assertTrue(started.exists())
                self.assertNotEqual(list(temp_dir.iterdir()), [])
                process.send_signal(signal.SIGTERM)
                self.assertEqual(process.wait(timeout=10), 128 + signal.SIGTERM)
            finally:
                process.kill()
                process.wait()
            self.assertEqual(list(temp_dir.iterdir()), [])

    @unittest.skipIf(os.name == "nt", "Windows environments copy the interpreter")
    def test_pyright_gets_a_linked_and_working_interpreter(self) -> None:
        with (
            mock.patch.object(
                lint_ratchet, "resolve_pyright", return_value=(["pyright"], {})
            ),
            lint_ratchet.pinned_pyright() as pyright,
        ):
            command = pyright.command
            python = Path(command[command.index("--pythonpath") + 1])
            self.assertTrue(python.is_symlink())
            result = lint_ratchet.run_tool([str(python), "-c", "import json"], Path())
            self.assertEqual(result.returncode, 0, result.stderr)


FAKE_PYRIGHT = """#!{python}
import json, pathlib, re, sys

def minor(version):
    return int(version.split(".")[1])

if sys.argv[1:] == ["--version"]:
    print("pyright {version}")
    raise SystemExit
try:
    text = pathlib.Path("pyrightconfig.json").read_text()
    config = json.loads(re.sub("//.*", "", text))
except ValueError:
    raise SystemExit(3)
named = sys.argv[sys.argv.index("--outputjson") + 1 :]
floor = config.get("pythonVersion", "3.14")
if named[:1] == ["--pythonversion"]:
    floor, named = named[1], named[2:]
files = [
    file
    for file in named or map(str, pathlib.Path().rglob("*.py"))
    if not re.search(r"(^|/)(\\.|fixtures/)", file)
]
found = [
    {{
        "file": str(pathlib.Path(file).resolve()),
        "rule": rule,
        "message": message,
        "range": {{"start": {{"line": number}}}},
    }}
    for file in files
    for number, line in enumerate(pathlib.Path(file).read_text().splitlines())
    for rule, message in re.findall(r"(report\\w+|syntax) (\\w+)", line)
    if rule not in config["off"]
    and not (rule == "reportSince" and minor(floor) >= int(message))
]
print(json.dumps({{"generalDiagnostics": found, "summary": {{"filesAnalyzed": len(files)}}}}))
raise SystemExit(1 if found else 0)
"""


@unittest.skipIf(os.name == "nt", "the fake pyright is a script with a shebang")
class PyrightAgainstBaseTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve() / "repo"
        binaries = Path(tmp.name) / "bin"
        binaries.mkdir()
        fake = binaries / "pyright"
        fake.write_text(
            FAKE_PYRIGHT.format(
                python=sys.executable, version=lint_ratchet.pinned_pyright_version()
            ),
            encoding="utf-8",
        )
        fake.chmod(0o755)
        self.path = f"{binaries}{os.pathsep}{os.environ['PATH']}"
        self.write("pyrightconfig.json", '{"off": []}')
        self.write("lib/a.py", "one = 1  # reportA first\ntwo = 2  # reportB second\n")
        self.command("git", "init", "-q", "-b", "main")
        self.commit()
        self.command("git", "switch", "-q", "-c", "change")

    def command(self, *command: str) -> str:
        result = self.run_in_repo(*command)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def run_in_repo(
        self, *command: str, **env: str
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603  # runs git and the script under test
            command,
            cwd=self.root,
            env={**os.environ, "PATH": self.path, **env},
            capture_output=True,
            text=True,
            check=False,
        )

    def commit(self) -> None:
        self.command("git", "add", "-A")
        self.command(
            "git",
            "-c",
            "user.name=test",
            "-c",
            "user.email=test@example.com",
            "-c",
            "commit.gpgsign=false",
            "commit",
            "-q",
            "-m",
            "x",
        )

    def write(self, path: str, text: str) -> None:
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def pyright(self, *args: str) -> tuple[int, str]:
        result = self.run_in_repo(sys.executable, str(MODULE_PATH), "pyright", *args)
        return result.returncode, result.stdout + result.stderr

    def assert_passes(self) -> None:
        code, out = self.pyright("--base-ref", "main")
        self.assertEqual(code, 0, out)

    def assert_rises(self, *wanted: str) -> str:
        code, out = self.pyright("--base-ref", "main")
        self.assertEqual(code, 1, out)
        for text in wanted:
            self.assertIn(text, out)
        return out

    def test_a_raised_count_names_the_new_place_and_its_fix_clears_it(self) -> None:
        self.write(
            "lib/a.py",
            "new = 0  # reportA added\none = 1  # reportA first\ntwo = 2  # reportB second\n",
        )
        out = self.assert_rises(
            "ABOVE  pyright: lib/a.py reportA: 2 > 1 at the merge base",
            "  lib/a.py:1 reportA: added",
            "A type: ignore or # pyright: comment",
            "lint-ratchet.py pyright --base-ref main\n",
            "is not a fix",
        )
        self.assertNotIn("lib/a.py:2", out)
        self.write("lib/a.py", "one = 1  # reportA first\ntwo = 2  # reportB second\n")
        self.assert_passes()

    def test_a_drop_in_one_rule_does_not_pay_for_another(self) -> None:
        self.write("lib/a.py", "one = 1  # reportA first\ntwo = 2  # reportA second\n")
        self.assert_rises("lib/a.py reportA: 2 > 1 at the merge base")

    def test_a_renamed_file_keeps_its_count(self) -> None:
        self.command("git", "mv", "lib/a.py", "lib/b.py")
        self.commit()
        self.assert_passes()
        text = (self.root / "lib/b.py").read_text(encoding="utf-8")
        self.write("lib/b.py", text + "three = 3  # reportA third\n")
        self.assert_rises("lib/b.py reportA: 2 > 1 at the merge base")

    def test_a_split_passes_until_it_adds_a_finding(self) -> None:
        self.write("lib/a.py", "one = 1  # reportA first\n")
        self.write("lib/part.py", "two = 2  # reportB second\n")
        self.assert_passes()
        self.write("lib/more.py", "two = 2  # reportB third\n")
        out = self.assert_rises(
            "reportB: 2 in new files > 1 that the other changed files gave up",
            "  lib/more.py:1 reportB: third",
        )
        self.assertNotIn("lib/part.py:1", out)

    def test_a_new_file_starts_at_zero(self) -> None:
        self.write("lib/new.py", "one = 1\n")
        self.assert_passes()
        self.write("lib/new.py", "one = 1  # reportA first\n")
        self.assert_rises(
            "reportA: 1 in new files > 0 that the other changed files gave up",
            "  lib/new.py:1 reportA: first",
        )

    def test_a_deleted_file_passes(self) -> None:
        self.command("git", "rm", "-q", "lib/a.py")
        self.assert_passes()

    def test_a_looser_configuration_does_not_help_the_change_that_makes_it(
        self,
    ) -> None:
        self.write("pyrightconfig.json", '{"off": ["reportA"]}')
        self.write("lib/new.py", "one = 1  # reportA first\n")
        self.assert_rises(
            "NOTE   pyrightconfig.json changed", "reportA: 1 in new files"
        )
        self.write("lib/new.py", "one = 1\n")
        self.assert_passes()

    def test_a_configuration_pyright_cannot_read_exits_2(self) -> None:
        self.write("pyrightconfig.json", "{")
        code, out = self.pyright("--base-ref", "main")
        self.assertEqual(code, 2, out)
        self.assertIn("pyright exited 3", out)

    def test_a_configuration_the_ratchet_cannot_read_names_its_fix(self) -> None:
        for config, wanted in (
            (
                '{\n"off": [], // note\n"executionEnvironments": []}',
                "pyrightconfig.json:2 ",
            ),
            ('{"off": [], "executionEnvironments": [{}]}', "has no root"),
        ):
            with self.subTest(config=config):
                self.write("pyrightconfig.json", config)
                code, out = self.pyright("--base-ref", "main")
                self.assertEqual(code, 2, out)
                self.assertIn(wanted, out)
                self.assertIn("Fix: ", out)
        self.write("pyrightconfig.json", '{"off": [], "executionEnvironments": []}')
        self.assert_passes()

    def test_a_name_newer_than_the_floor_of_its_folder_is_a_finding(self) -> None:
        self.command("git", "switch", "-q", "main")
        environments = [
            {"root": "lib/newer"},
            {"root": "lib", "pythonVersion": "3.10"},
        ]
        self.write(
            "pyrightconfig.json",
            json.dumps(
                {
                    "off": [],
                    "pythonVersion": "3.12",
                    "executionEnvironments": environments,
                }
            ),
        )
        self.commit()
        self.command("git", "switch", "-q", "-C", "change")
        newer_name = "one = 1  # reportSince 12\n"
        for path in ("lib/newer/b.py", "scripts/c.py"):
            self.write(path, newer_name)
        self.assert_passes()
        self.write("lib/planted.py", newer_name)
        self.assert_rises("  lib/planted.py:1 reportSince: 12")
        self.write("lib/planted.py", "one = 1\n")
        self.assert_passes()

    def test_without_a_base_it_prints_the_total_and_passes(self) -> None:
        self.write("lib/new.py", "one = 1  # reportA first\n")
        code, out = self.pyright()
        self.assertEqual(code, 0, out)
        self.assertIn("3 findings in 2 files", out)

    def test_a_hidden_folder_is_checked_under_its_own_name(self) -> None:
        self.write(".github/tool.py", "one = 1  # reportA first\n")
        self.assert_rises("  .github/tool.py:1 reportA: first")
        self.write(".github/tool.py", "one = 1\n")
        self.assert_passes()

    def test_an_excluded_file_is_named_and_pays_for_nothing(self) -> None:
        text = (self.root / "lib/a.py").read_text(encoding="utf-8")
        self.write("lib/fixtures/keep.py", "one = 1\n")
        self.command("git", "mv", "lib/a.py", "lib/fixtures/a.py")
        self.commit()
        code, out = self.pyright("--base-ref", "main")
        self.assertEqual(code, 0, out)
        self.assertIn("excludes lib/fixtures/a.py: not checked", out)
        self.assertIn("no rule rose in 0 changed Python file(s)", out)
        self.write("lib/copy.py", text)
        self.assert_rises("reportA: 1 in new files > 0")

    def test_a_file_that_leaves_an_excluded_folder_starts_at_zero(self) -> None:
        self.write("lib/fixtures/f.py", "one = 1  # reportA first\n")
        self.commit()
        self.command("git", "branch", "-f", "main")
        self.command("git", "mv", "lib/fixtures/f.py", "lib/f.py")
        self.assert_rises("reportA: 1 in new files > 0")

    def test_a_comment_that_turns_checks_off_is_a_finding(self) -> None:
        text = (self.root / "lib/a.py").read_text(encoding="utf-8")
        for comment in (
            "# pyright: basic",
            "#pyright:standard",
            "# pyright: strict, reportUnusedImport=false",
            "# pyright: reportPrivateUsage = none",
        ):
            with self.subTest(comment):
                self.write("lib/a.py", f"{comment}\n{text}")
                self.assert_rises(
                    "lib/a.py pyrightComment: 1 > 0 at the merge base",
                    f"lib/a.py:1 pyrightComment: this comment turns checks off: {comment}",
                )
        for harmless in ("# pyright: strict\n", 'NOTE = """\n# pyright: basic\n"""\n'):
            with self.subTest(harmless):
                self.write("lib/a.py", harmless + text)
                self.assert_passes()

    def test_a_base_that_cannot_be_compared_exits_2_and_says_why(self) -> None:
        self.command("git", "switch", "-q", "--orphan", "alone")
        self.write("lib/a.py", "one = 1\n")
        self.commit()
        for base, reason in (
            ("no-such-ref", "cannot resolve --base-ref no-such-ref"),
            ("", "is empty, so nothing would be compared"),
            ("main", "main and HEAD have no common commit in this clone. Fetch"),
        ):
            with self.subTest(base):
                code, out = self.pyright("--base-ref", base)
                self.assertEqual(code, 2, out)
                self.assertIn(reason, out)

    def copy_scripts(self, *paths: str) -> None:
        for path in (
            "lib/ratchet.py",
            "scripts/lint-ratchet.py",
            lint_ratchet.PYRIGHT_INSTALLER.relative_to(REPO_ROOT).as_posix(),
            *paths,
        ):
            (self.root / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(REPO_ROOT / path, self.root / path)
        counter = {"name": "n", "command": "echo n=1", "field": "n", "goal": "g"}
        data = {"counters": [counter | {"ceiling": 1}]}
        self.write(".github/lint-ratchets.json", json.dumps(data))
        self.commit()
        self.command("git", "branch", "-f", "main")

    def test_the_local_check_before_a_pull_request_runs_pyright(self) -> None:
        self.copy_scripts(
            "scripts/pre-pr-check.sh",
            "scripts/lib/changed-files.sh",
            "scripts/lib/gate-entry.sh",
            "scripts/lib/standards-cache.sh",
            "scripts/lib/pre-pr-parity.sh",
            "scripts/lib/shell-portability-scope.sh",
        )
        self.write("lib/new.py", "one = 1  # reportA first\n")
        for mode in (("--base", "main"), ("--staged",)):
            with self.subTest(mode):
                self.command("git", "add", "-A")
                result = self.run_in_repo("bash", "scripts/pre-pr-check.sh", *mode)
                self.assertRegex(result.stderr, r"FAIL +lint-ratchets")
                self.assertIn("ABOVE  pyright: reportA: 1 in new files", result.stderr)


class BiomeCeilingsTest(unittest.TestCase):
    def _write_ratchets(self, root: Path, ceilings: dict[str, int]) -> Path:
        ratchet_path = root / ".github" / "lint-ratchets.json"
        ratchet_path.parent.mkdir(parents=True, exist_ok=True)
        counter = {
            "name": "biome-violations",
            "command": "python3 scripts/lint-ratchet.py biome",
            "field": "violations",
            "goal": "biome goal",
            "ceilings": ceilings,
        }
        ratchet_path.write_text(json.dumps({"counters": [counter]}), encoding="utf-8")
        return ratchet_path

    def _setup_biome_workspace(self, root: Path) -> None:
        (root / "scripts").mkdir(parents=True, exist_ok=True)
        cfg = json.loads((REPO_ROOT / "biome.json").read_text(encoding="utf-8"))
        cfg["vcs"]["enabled"] = False
        (root / "biome.json").write_text(json.dumps(cfg), encoding="utf-8")
        shutil.copy2(REPO_ROOT / "package-lock.json", root / "package-lock.json")
        repo_node_modules = REPO_ROOT / "node_modules"
        if repo_node_modules.is_dir():
            (root / "node_modules").symlink_to(repo_node_modules)

    def _write_biome_violations(self, path: Path, count: int) -> None:
        if count == 0:
            content = "const value = 1;\nexport const out = value;\n"
        else:
            decls = [f"let v{i} = {i};" for i in range(count)]
            expr = " + ".join(f"v{i}" for i in range(count))
            content = "\n".join([*decls, f"export const out = {expr};"]) + "\n"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    def _run_main(
        self,
        argv: list[str],
        stdin_bytes: bytes | None = None,
    ) -> tuple[int, str, str]:
        stdout = io.StringIO()
        stderr = io.StringIO()
        with (
            contextlib.redirect_stdout(stdout),
            contextlib.redirect_stderr(stderr),
        ):
            if stdin_bytes is not None:
                fake_stdin = io.TextIOWrapper(io.BytesIO(stdin_bytes), encoding="utf-8")
                with mock.patch("sys.stdin", fake_stdin):
                    try:
                        rc = lint_ratchet.main(argv)
                    except SystemExit as exc:
                        rc = exc.code if isinstance(exc.code, int) else 1
            else:
                try:
                    rc = lint_ratchet.main(argv)
                except SystemExit as exc:
                    rc = exc.code if isinstance(exc.code, int) else 1
        return rc, stdout.getvalue(), stderr.getvalue()

    def test_check_ratchet_biome_new_baselined_excluded_and_skipped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._setup_biome_workspace(root)
            ratchet_path = self._write_ratchets(root, {"scripts/legacy.mjs": 2})
            fresh = root / "scripts" / "fresh.mjs"
            legacy = root / "scripts" / "legacy.mjs"

            self._write_biome_violations(fresh, 0)
            fresh_argv = [
                "biome",
                "--root",
                str(root),
                "--check-ratchet",
                str(ratchet_path),
                "--files",
                "scripts/fresh.mjs",
            ]
            rc, out, err = self._run_main(fresh_argv)
            self.assertEqual((rc, out, err), (0, "", ""))

            self._write_biome_violations(fresh, 1)
            rc, out, err = self._run_main(fresh_argv)
            self.assertEqual(rc, 1)
            self.assertEqual(out, "")
            self.assertIn(
                "ABOVE  biome-violations: scripts/fresh.mjs violations=1 > ceiling 0",
                err,
            )
            self.assertIn("scripts/fresh.mjs:1 style/useConst:", err)

            excluded = root / "plugins" / "demo" / "ignored.mjs"
            self._write_biome_violations(excluded, 1)
            rc, out, err = self._run_main(
                [
                    "biome",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--files",
                    "plugins/demo/ignored.mjs",
                ]
            )
            self.assertEqual((rc, out, err), (0, "", ""))

            legacy_argv = [
                "biome",
                "--root",
                str(root),
                "--check-ratchet",
                str(ratchet_path),
                "--files",
                "scripts/legacy.mjs",
            ]
            for count, want_rc in ((2, 0), (1, 0), (3, 1)):
                self._write_biome_violations(legacy, count)
                rc, _, err = self._run_main(legacy_argv)
                self.assertEqual(rc, want_rc, err)
            self.assertIn(
                "ABOVE  biome-violations: scripts/legacy.mjs violations=3 > ceiling 2",
                err,
            )
            self.assertIn("scripts/legacy.mjs:1 style/useConst:", err)
            self.assertIn("scripts/legacy.mjs:2 style/useConst:", err)
            self.assertIn("scripts/legacy.mjs:3 style/useConst:", err)

            with (
                mock.patch.object(lint_ratchet, "resolve_biome") as resolve,
                mock.patch.object(lint_ratchet, "run_tool") as run,
            ):
                rc, out, err = self._run_main(
                    [
                        "biome",
                        "--root",
                        str(root),
                        "--check-ratchet",
                        str(ratchet_path),
                        "--files",
                        "scripts/deleted.mjs",
                        "scripts/other.py",
                    ]
                )
            self.assertEqual((rc, out, err), (0, "", ""))
            resolve.assert_not_called()
            run.assert_not_called()

    def test_files_from_null_reads_paths_from_stdin(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._setup_biome_workspace(root)
            ratchet_path = self._write_ratchets(root, {})
            self._write_biome_violations(root / "scripts" / "nul_target.mjs", 1)
            rc, _, err = self._run_main(
                [
                    "biome",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--files-from-null",
                ],
                stdin_bytes=b"scripts/deleted.mjs\0scripts/nul_target.mjs\0README.md\0",
            )
            self.assertEqual(rc, 1)
            self.assertIn("scripts/nul_target.mjs:1 style/useConst:", err)

    def test_wrong_options_and_a_missing_ceilings_file_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._write_biome_violations(root / "a.mjs", 1)
            files = ["--root", str(root), "--check-ratchet", "gone.json", "--files"]
            for argv in (
                ["biome", *files, "a.mjs"],
                ["pyright", *files, "a.mjs"],
                ["biome", "--files", "a.mjs"],
                ["biome", "--base-ref", "main"],
            ):
                with self.subTest(argv):
                    rc, _, err = self._run_main(argv)
                    self.assertEqual(rc, 2)
                    self.assertIn("lint-ratchet:", err)


if __name__ == "__main__":
    unittest.main()
