#!/usr/bin/env python3
"""Unit tests for scripts/lint-ratchet.py."""

from __future__ import annotations

import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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


if __name__ == "__main__":
    unittest.main()
