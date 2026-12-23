#!/usr/bin/env python3
# test-scope: scripts/run-ruff.sh ruff.toml biome.json package-lock.json .github/requirements-ci.txt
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

    def test_measure_ruff_uses_wrapper_and_fails_on_error_exit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            wrapper = root / "scripts" / "run-ruff.sh"
            wrapper.parent.mkdir(parents=True)
            wrapper.write_text("#!/usr/bin/env bash\n", encoding="utf-8")
            payload = (
                f'[{{"filename": "{root}/scripts/a.py", "code": "C901"}},'
                f' {{"filename": "scripts/a.py", "code": "B905"}},'
                f' {{"filename": "lib/b.py", "code": "N802"}}]'
            )
            ok = subprocess.CompletedProcess([], 1, stdout=payload, stderr="")
            with mock.patch.object(lint_ratchet, "run_tool", return_value=ok) as run:
                counts = lint_ratchet.measure_ruff(root)
            self.assertEqual(counts, {"scripts/a.py": 2, "lib/b.py": 1})
            self.assertEqual(run.call_args.args[0][0:2], ["bash", str(wrapper)])

            crash = subprocess.CompletedProcess([], 2, stdout="", stderr="bad toml")
            with (
                mock.patch.object(lint_ratchet, "run_tool", return_value=crash),
                self.assertRaises(SystemExit) as ctx,
            ):
                lint_ratchet.measure_ruff(root)
            self.assertEqual(ctx.exception.code, 2)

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

    def test_measure_pyright_filters_missing_imports_and_pins_venv(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            payload = (
                '{"generalDiagnostics": ['
                f'{{"file": "{root}/scripts/x.py", "rule": "reportMissingImports"}},'
                f'{{"file": "{root}/scripts/x.py", "rule": "reportUnknownMemberType"}},'
                f'{{"file": "{root}/scripts/x.py", "rule": "reportCallIssue"}},'
                f'{{"file": "{root}/lib/y.py", "rule": "reportArgumentType"}}'
                "]}"
            )
            ok = subprocess.CompletedProcess([], 1, stdout=payload, stderr="")
            with (
                mock.patch.object(
                    lint_ratchet, "resolve_pyright", return_value=(["pyright"], {})
                ),
                mock.patch.object(lint_ratchet, "run_tool", return_value=ok) as run,
            ):
                counts = lint_ratchet.measure_pyright(root)
            self.assertEqual(counts, {"scripts/x.py": 2, "lib/y.py": 1})
            self.assertIn("--pythonpath", run.call_args.args[0])

    @unittest.skipIf(os.name == "nt", "lib/ratchet.py sends no SIGTERM on Windows")
    def test_a_stopped_pyright_run_leaves_no_environment_behind(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bin_dir, temp_dir = Path(tmp) / "bin", Path(tmp) / "tmp"
            bin_dir.mkdir()
            temp_dir.mkdir()
            started = Path(tmp) / "started"
            pyright = bin_dir / "pyright"
            pyright.write_text(
                "#!/bin/sh\n"
                f'[ "$1" != --version ] || {{ echo "pyright {lint_ratchet.PYRIGHT_VERSION}"; exit 0; }}\n'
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
    def test_measure_pyright_links_to_a_working_interpreter(self) -> None:
        def run_tool(
            cmd: list[str], _root: Path, _env: dict[str, str]
        ) -> subprocess.CompletedProcess[str]:
            python = Path(cmd[cmd.index("--pythonpath") + 1])
            self.assertTrue(python.is_symlink())
            subprocess.run([str(python), "-c", "import json"], check=True)  # noqa: S603  # runs the interpreter under test
            return subprocess.CompletedProcess(
                cmd, 0, stdout='{"generalDiagnostics": []}', stderr=""
            )

        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(
                lint_ratchet, "resolve_pyright", return_value=(["pyright"], {})
            ),
            mock.patch.object(lint_ratchet, "run_tool", side_effect=run_tool) as run,
        ):
            self.assertEqual(lint_ratchet.measure_pyright(Path(tmp)), {})
        run.assert_called_once()


class CheckRatchetTest(unittest.TestCase):
    def _write_ratchets(
        self,
        root: Path,
        ruff_ceilings: dict[str, int] | None = None,
        biome_ceilings: dict[str, int] | None = None,
    ) -> Path:
        ratchet_path = root / ".github" / "lint-ratchets.json"
        ratchet_path.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            "break_glass": False,
            "counters": [
                {
                    "name": "ruff-violations",
                    "command": "python3 scripts/lint-ratchet.py ruff",
                    "field": "violations",
                    "goal": "ruff goal",
                    "ceilings": ruff_ceilings or {},
                },
                {
                    "name": "biome-violations",
                    "command": "python3 scripts/lint-ratchet.py biome",
                    "field": "violations",
                    "goal": "biome goal",
                    "ceilings": biome_ceilings or {},
                },
            ],
        }
        ratchet_path.write_text(json.dumps(payload), encoding="utf-8")
        return ratchet_path

    def _setup_ruff_workspace(self, root: Path) -> None:
        (root / "scripts").mkdir(parents=True, exist_ok=True)
        (root / ".github").mkdir(parents=True, exist_ok=True)
        shutil.copy2(
            REPO_ROOT / "scripts" / "run-ruff.sh", root / "scripts" / "run-ruff.sh"
        )
        shutil.copy2(
            REPO_ROOT / ".github" / "requirements-ci.txt",
            root / ".github" / "requirements-ci.txt",
        )
        shutil.copy2(REPO_ROOT / "ruff.toml", root / "ruff.toml")

    def _setup_biome_workspace(self, root: Path) -> None:
        (root / "scripts").mkdir(parents=True, exist_ok=True)
        cfg = json.loads((REPO_ROOT / "biome.json").read_text(encoding="utf-8"))
        cfg["vcs"]["enabled"] = False
        (root / "biome.json").write_text(json.dumps(cfg), encoding="utf-8")
        shutil.copy2(REPO_ROOT / "package-lock.json", root / "package-lock.json")
        repo_node_modules = REPO_ROOT / "node_modules"
        if repo_node_modules.is_dir():
            (root / "node_modules").symlink_to(repo_node_modules)

    def _write_ruff_violations(self, path: Path, count: int) -> None:
        lines = [
            "import subprocess",
            "",
            "",
            "def run_all() -> None:",
        ]
        if count == 0:
            lines.append("    return")
        else:
            lines.extend(
                f'    subprocess.run(["echo", "{i}"], check=False)'
                for i in range(count)
            )
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")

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

    def test_check_ratchet_ruff_new_file_clean_violating_and_excluded(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._setup_ruff_workspace(root)
            ratchet_path = self._write_ratchets(root)
            target = root / "scripts" / "fresh.py"
            target.write_text(
                "def add(a: int, b: int) -> int:\n    return a + b\n", encoding="utf-8"
            )

            argv = [
                "ruff",
                "--root",
                str(root),
                "--check-ratchet",
                str(ratchet_path),
                "--files",
                "scripts/fresh.py",
            ]
            rc, out, err = self._run_main(argv)
            self.assertEqual((rc, out, err), (0, "", ""))

            self._write_ruff_violations(target, 1)
            rc, out, err = self._run_main(argv)
            self.assertEqual(rc, 1)
            self.assertEqual(out, "")
            self.assertIn(
                "ABOVE  ruff-violations: scripts/fresh.py violations=1 > ceiling 0", err
            )
            self.assertIn("scripts/fresh.py:5 S607:", err)

            excluded_rel = "plugins/code-tidying/skills/remove-comments/evals/fixtures/residue-snippet.py"
            excluded = root / excluded_rel
            excluded.parent.mkdir(parents=True, exist_ok=True)
            excluded.write_text("undefined_symbol()\n", encoding="utf-8")
            rc, out, err = self._run_main(
                [
                    "ruff",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--files",
                    excluded_rel,
                ]
            )
            self.assertEqual((rc, out, err), (0, "", ""))

    def test_check_ratchet_ruff_baselined_ceilings(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._setup_ruff_workspace(root)
            ratchet_path = self._write_ratchets(
                root, ruff_ceilings={"scripts/legacy.py": 2}
            )
            target = root / "scripts" / "legacy.py"
            argv = [
                "ruff",
                "--root",
                str(root),
                "--check-ratchet",
                str(ratchet_path),
                "--files",
                "scripts/legacy.py",
            ]

            self._write_ruff_violations(target, 2)
            rc, _, err = self._run_main(argv)
            self.assertEqual((rc, err), (0, ""))

            self._write_ruff_violations(target, 1)
            rc, _, err = self._run_main(argv)
            self.assertEqual((rc, err), (0, ""))

            self._write_ruff_violations(target, 3)
            rc, _, err = self._run_main(argv)
            self.assertEqual(rc, 1)
            self.assertIn(
                "ABOVE  ruff-violations: scripts/legacy.py violations=3 > ceiling 2",
                err,
            )
            self.assertIn("scripts/legacy.py:5 S607:", err)
            self.assertIn("scripts/legacy.py:6 S607:", err)
            self.assertIn("scripts/legacy.py:7 S607:", err)

    def test_check_ratchet_ruff_skips_deleted_and_non_matching(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            ratchet_path = self._write_ratchets(root)
            readme = root / "README.md"
            readme.write_text("# hi\n", encoding="utf-8")
            with mock.patch.object(lint_ratchet, "run_tool") as run:
                rc, out, err = self._run_main(
                    [
                        "ruff",
                        "--root",
                        str(root),
                        "--check-ratchet",
                        str(ratchet_path),
                        "--files",
                        "README.md",
                        "scripts/deleted.py",
                        "scripts/app.mjs",
                    ]
                )
            self.assertEqual((rc, out, err), (0, "", ""))
            run.assert_not_called()

    def test_check_ratchet_ruff_files_from_null(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._setup_ruff_workspace(root)
            ratchet_path = self._write_ratchets(root)
            target = root / "scripts" / "nul_target.py"
            self._write_ruff_violations(target, 1)
            rc, _, err = self._run_main(
                [
                    "ruff",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--files-from-null",
                ],
                stdin_bytes=b"scripts/deleted.py\0scripts/nul_target.py\0README.md\0",
            )
            self.assertEqual(rc, 1)
            self.assertIn("scripts/nul_target.py:5 S607:", err)

    def test_check_ratchet_biome_new_baselined_excluded_and_skipped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            self._setup_biome_workspace(root)
            ratchet_path = self._write_ratchets(
                root, biome_ceilings={"scripts/legacy.mjs": 2}
            )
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

    def test_check_ratchet_config_and_tool_errors_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            (root / "scripts").mkdir(parents=True, exist_ok=True)
            (root / "scripts" / "a.py").write_text("x = 1\n", encoding="utf-8")
            rc, _, err = self._run_main(
                [
                    "ruff",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(root / "missing.json"),
                    "--files",
                    "scripts/a.py",
                ]
            )
            self.assertEqual(rc, 2)
            self.assertIn("lint-ratchet:", err)

            ratchet_path = self._write_ratchets(root)
            rc, _, err = self._run_main(
                [
                    "pyright",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--files",
                    "scripts/a.py",
                ]
            )
            self.assertEqual(rc, 2)
            self.assertIn("lint-ratchet:", err)

            self._setup_ruff_workspace(root)
            (root / "ruff.toml").write_text("not valid toml = [\n", encoding="utf-8")
            rc, _, err = self._run_main(
                [
                    "ruff",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--files",
                    "scripts/a.py",
                ]
            )
            self.assertEqual(rc, 2)
            self.assertIn("lint-ratchet:", err)

    def test_allow_missing_counter_defaults_to_zero_ceiling(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._setup_ruff_workspace(root)
            ratchet_path = root / ".github" / "lint-ratchets.json"
            ratchet_path.parent.mkdir(parents=True, exist_ok=True)
            ratchet_path.write_text('{"counters": []}\n', encoding="utf-8")
            (root / "scripts" / "dirty.py").write_text("import os\n", encoding="utf-8")
            rc, _, err = self._run_main(
                [
                    "ruff",
                    "--root",
                    str(root),
                    "--check-ratchet",
                    str(ratchet_path),
                    "--allow-missing-counter",
                    "--files",
                    "scripts/dirty.py",
                ]
            )
            self.assertEqual(rc, 1)
            self.assertIn(
                "ABOVE  ruff-violations: scripts/dirty.py violations=1 > ceiling 0",
                err,
            )


if __name__ == "__main__":
    unittest.main()
