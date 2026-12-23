#!/usr/bin/env python3
"""Unit tests for the harness-agnostic destructive guard core and portable CLI."""

from __future__ import annotations

import ast
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import ModuleType
from typing import cast

SCRIPT_DIR = Path(__file__).resolve().parent
PLUGIN_ROOT = SCRIPT_DIR.parents[2]
LIB_DIR = PLUGIN_ROOT / "lib"

for _path in (LIB_DIR, SCRIPT_DIR):
    if str(_path) not in sys.path:
        sys.path.insert(0, str(_path))

import destructive_guard_core as core  # noqa: E402
import guard_powershell_rules  # noqa: E402
import guard_shell_rules  # noqa: E402


def _load_module(name: str, path: Path) -> ModuleType:
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


guard_adapter = _load_module(
    "destructive_guard_adapter", SCRIPT_DIR / "destructive_guard.py"
)

_FORBIDDEN_HARNESS_TOKENS = (
    "hookSpecificOutput",
    "permissionDecision",
    "permissionDecisionReason",
    "hookEventName",
    "systemMessage",
    "CLAUDE_",
)


class CoreIsolationTests(unittest.TestCase):
    """Verify core evaluation modules carry zero Claude Code hook coupling."""

    def test_core_modules_contain_no_claude_hook_envelope_tokens(self) -> None:
        targets = (
            SCRIPT_DIR / "destructive_guard_core.py",
            LIB_DIR / "guard_shell_rules.py",
            LIB_DIR / "guard_powershell_rules.py",
        )
        for path in targets:
            text = path.read_text(encoding="utf-8")
            for token in _FORBIDDEN_HARNESS_TOKENS:
                with self.subTest(file=path.name, token=token):
                    self.assertNotIn(token, text)

    def test_core_modules_do_not_import_claude_hook_adapter_or_telemetry(self) -> None:
        targets = (
            SCRIPT_DIR / "destructive_guard_core.py",
            LIB_DIR / "guard_shell_rules.py",
            LIB_DIR / "guard_powershell_rules.py",
        )
        forbidden_imports = {
            "destructive_guard",
            "hook_telemetry",
            "guard_decision_log",
        }
        for path in targets:
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            imported: set[str] = set()
            for node in ast.walk(tree):
                if isinstance(node, ast.Import):
                    imported.update(alias.name for alias in node.names)
                elif isinstance(node, ast.ImportFrom) and node.module:
                    imported.add(node.module)
            with self.subTest(file=path.name):
                self.assertEqual(set(), imported & forbidden_imports)


class CoreEvaluatorTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name).resolve()
        self.data_root = self.base / "data-root"
        self.data_root.mkdir()
        self.target = self.base / "target"
        self.target.mkdir()
        self.python = Path(sys.executable).resolve().as_posix()
        self.engine = (SCRIPT_DIR / "hygiene.py").resolve().as_posix()
        self.probe = (
            (PLUGIN_ROOT / "skills" / "setup" / "scripts" / "kill_switch_probe.py")
            .resolve()
            .as_posix()
        )

    def _ctx(
        self,
        *,
        mode: str = core.MODE_BELT,
        tool_name: str = "Bash",
        enabled: bool = True,
        cwd: Path | None = None,
        run_open: bool | None = None,
    ) -> core.GuardContext:
        return core.GuardContext(
            mode=mode,
            tool_name=tool_name,
            enabled=enabled,
            authorized_data_root=self.data_root.as_posix(),
            cwd=cwd,
            run_open=run_open,
        )

    def test_exact_engine_scan_is_allowed(self) -> None:
        output_file = (self.data_root / "snapshot.json").as_posix()
        cmd = (
            f'"{self.python}" "{self.engine}" scan '
            f'--target "{self.target.as_posix()}" '
            f'--output "{output_file}" '
            f'--data-root "{self.data_root.as_posix()}"'
        )
        verdict = core.evaluate_command(cmd, self._ctx())
        self.assertEqual("allow", verdict.decision)
        self.assertEqual("exact-engine-scan", verdict.rule)
        self.assertEqual("scan", verdict.command_kind)
        self.assertFalse(verdict.deferred)
        self.assertTrue(verdict.record_run_step)

    def test_exact_engine_apply_asks_when_enabled_and_denies_when_disabled(
        self,
    ) -> None:
        snapshot = self.data_root / "snapshot.json"
        plan = self.data_root / "plan.json"
        report = self.data_root / "report.json"
        snapshot.write_text(
            json.dumps({"target": self.target.as_posix()}), encoding="utf-8"
        )
        plan.write_text(
            json.dumps({"tier": "high", "candidates": [{"path": "stale.tmp"}]}),
            encoding="utf-8",
        )
        cmd = (
            f'"{self.python}" "{self.engine}" apply --execute '
            f'--snapshot "{snapshot.as_posix()}" '
            f'--plan "{plan.as_posix()}" '
            f"--confirm-tier high --approval-token {'a' * 24} "
            f'--report "{report.as_posix()}" '
            f'--data-root "{self.data_root.as_posix()}"'
        )
        verdict_enabled = core.evaluate_command(cmd, self._ctx(enabled=True))
        self.assertEqual("deny", verdict_enabled.decision)
        self.assertEqual("exact-engine-apply", verdict_enabled.rule)
        self.assertIn("stale.tmp", verdict_enabled.reason)
        self.assertTrue(verdict_enabled.reason.endswith(f"with the ! prefix:\n! {cmd}"))
        self.assertTrue(verdict_enabled.record_run_step)

        verdict_disabled = core.evaluate_command(cmd, self._ctx(enabled=False))
        self.assertEqual("deny", verdict_disabled.decision)
        self.assertEqual("kill-switch-disabled-apply", verdict_disabled.rule)
        self.assertFalse(verdict_disabled.record_run_step)

    def test_exact_kill_switch_probe_is_allowed(self) -> None:
        cmd = f'"{self.python}" "{self.probe}"'
        verdict = core.evaluate_command(cmd, self._ctx())
        self.assertEqual("allow", verdict.decision)
        self.assertEqual("kill-switch-probe", verdict.rule)

    def test_arbitrary_destructive_bash_denied_in_belt_and_deferred_in_engine_gate(
        self,
    ) -> None:
        belt_verdict = core.evaluate_command(
            "rm -rf /tmp/example", self._ctx(mode=core.MODE_BELT)
        )
        self.assertEqual("deny", belt_verdict.decision)
        self.assertEqual("not-exact-engine-command", belt_verdict.rule)
        self.assertFalse(belt_verdict.deferred)

        gate_verdict = core.evaluate_command(
            "rm -rf /tmp/example", self._ctx(mode=core.MODE_ENGINE_GATE)
        )
        self.assertEqual("allow", gate_verdict.decision)
        self.assertEqual("engine-gate-irrelevant", gate_verdict.rule)
        self.assertTrue(gate_verdict.deferred)

    def test_find_side_effect_primary_is_denied_while_readonly_find_allowed(
        self,
    ) -> None:
        if os.name == "nt":
            self.skipTest("POSIX /usr/bin/find path check")
        find_bin = Path("/usr/bin/find")
        if not find_bin.is_file():
            self.skipTest("/usr/bin/find not available")
        allowed = core.evaluate_command(
            f"/usr/bin/find {self.target.as_posix()} -maxdepth 1",
            self._ctx(mode=core.MODE_BELT),
        )
        self.assertEqual("allow", allowed.decision)
        self.assertEqual("readonly-supporting-allowlist", allowed.rule)

        denied = core.evaluate_command(
            f"/usr/bin/find {self.target.as_posix()} -delete",
            self._ctx(mode=core.MODE_BELT),
        )
        self.assertEqual("deny", denied.decision)
        self.assertEqual("not-exact-engine-command", denied.rule)

    def test_cwd_resolves_relative_engine_reference_in_engine_gate(self) -> None:
        verdict_from_scripts = core.evaluate_command(
            "python3 ./hygiene.py apply --execute",
            self._ctx(mode=core.MODE_ENGINE_GATE, cwd=SCRIPT_DIR),
        )
        self.assertEqual("deny", verdict_from_scripts.decision)
        self.assertEqual("not-exact-engine-command", verdict_from_scripts.rule)
        self.assertFalse(verdict_from_scripts.deferred)

        consumer_dir = self.base / "consumer"
        consumer_dir.mkdir()
        (consumer_dir / "hygiene.py").write_text("print('other')\n", encoding="utf-8")
        verdict_from_consumer = core.evaluate_command(
            "python3 ./hygiene.py --help",
            self._ctx(mode=core.MODE_ENGINE_GATE, cwd=consumer_dir),
        )
        self.assertEqual("allow", verdict_from_consumer.decision)
        self.assertEqual("engine-gate-irrelevant", verdict_from_consumer.rule)
        self.assertTrue(verdict_from_consumer.deferred)

    def test_powershell_mutation_asks_when_enabled_and_denies_when_disabled(
        self,
    ) -> None:
        cmd = "Remove-Item -Recurse -Force C:/tmp/example"
        owner_verdict = core.evaluate_command(
            cmd, self._ctx(tool_name="PowerShell", enabled=True)
        )
        self.assertEqual("deny", owner_verdict.decision)
        self.assertEqual("powershell-deletion-spelling", owner_verdict.rule)
        self.assertIn("C:/tmp/example", owner_verdict.reason)
        self.assertTrue(owner_verdict.reason.endswith(f"in PowerShell:\n{cmd}"))

        deny_verdict = core.evaluate_command(
            cmd, self._ctx(tool_name="PowerShell", enabled=False)
        )
        self.assertEqual("deny", deny_verdict.decision)
        self.assertEqual("powershell-deletion-spelling", deny_verdict.rule)

        safe_verdict = core.evaluate_command(
            "Get-ChildItem C:/tmp/example",
            self._ctx(tool_name="PowerShell", enabled=True),
        )
        self.assertEqual("allow", safe_verdict.decision)
        self.assertEqual("powershell-no-flagged-spelling", safe_verdict.rule)
        self.assertTrue(safe_verdict.deferred)

    def test_belt_stands_down_when_run_is_closed_and_enabled(self) -> None:
        verdict = core.evaluate_command(
            "echo hello", self._ctx(mode=core.MODE_BELT, enabled=True, run_open=False)
        )
        self.assertEqual("allow", verdict.decision)
        self.assertEqual("belt-no-open-run", verdict.rule)
        self.assertTrue(verdict.deferred)

        audit_verdict = core.evaluate_command(
            "echo hello",
            self._ctx(mode=core.MODE_BELT, enabled=False, run_open=False),
        )
        self.assertEqual("deny", audit_verdict.decision)
        self.assertEqual("not-exact-engine-command", audit_verdict.rule)

    def test_reexported_powershell_helpers_match_module(self) -> None:
        self.assertIs(
            guard_shell_rules.powershell_decision,
            guard_powershell_rules.powershell_decision,
        )

    def test_marker_tokens_pair_with_the_shell_word_that_holds_them(self) -> None:
        for command, pairs in (
            ("", []),
            ("a b", [("a", "a"), ("b", "b")]),
            (
                "py '/x y/hygiene.py'+z",
                [
                    ("py", "py"),
                    ("/x", "/x y/hygiene.py+z"),
                    ("y/hygiene.py", "/x y/hygiene.py+z"),
                    ("z", "/x y/hygiene.py+z"),
                ],
            ),
            ("a\\\nb,c d", [("ab", "ab,c"), ("c", "ab,c"), ("d", "d")]),
            ("a 'b c", [("a", "a"), ("b", "b"), ("c", "c")]),
        ):
            with self.subTest(command=command):
                self.assertEqual(
                    pairs, guard_adapter._marker_tokens_with_words(command)
                )


class OwnerRunTailTests(unittest.TestCase):
    UNSAFE_NOTE = "holds characters that cannot be shown safely"

    def test_a_plain_command_is_handed_to_the_owner(self) -> None:
        tail = core.owner_run_tail("git clean -fdx\tx", "Bash")
        self.assertTrue(tail.endswith("with the ! prefix:\n! git clean -fdx\tx"))

    def test_a_command_that_can_display_differently_is_not_repeated(self) -> None:
        for command in ("Remove-Item a\u202eb", "Remove-Item a\x1b[2Kb"):
            for tool in ("Bash", "PowerShell"):
                with self.subTest(command=command, tool=tool):
                    tail = core.owner_run_tail(command, tool)
                    self.assertIn(self.UNSAFE_NOTE, tail)
                    self.assertNotIn("Remove-Item", tail)


class PortableCliAndParityTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name).resolve()
        self.data_root = self.base / "data-root"
        self.data_root.mkdir()
        self.target = self.base / "target"
        self.target.mkdir()
        self.python = Path(sys.executable).resolve().as_posix()
        self.engine = (SCRIPT_DIR / "hygiene.py").resolve().as_posix()
        self.core_cli = str(SCRIPT_DIR / "destructive_guard_core.py")
        self.claude_cli = str(SCRIPT_DIR / "destructive_guard.py")

    def _run_core_cli(
        self, *args: str, stdin_text: str | None = None
    ) -> dict[str, object]:
        completed = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, self.core_cli, *args],
            input=stdin_text,
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertEqual("", completed.stderr)
        payload = cast(dict[str, object], json.loads(completed.stdout))
        self.assertIn(payload["decision"], {"allow", "deny"})
        self.assertIsInstance(payload["reason"], str)
        self.assertTrue(cast(str, payload["reason"]))
        self.assertNotIn("hookSpecificOutput", payload)
        self.assertNotIn("permissionDecision", payload)
        return payload

    def _run_claude_adapter(
        self,
        command: str,
        *,
        tool_name: str = "Bash",
        mode: str = "belt",
    ) -> dict[str, object] | None:
        argv = [
            sys.executable,
            self.claude_cli,
            "--mode",
            mode,
            "--authorized-data-root",
            self.data_root.as_posix(),
        ]
        completed = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            argv,
            input=json.dumps(
                {"tool_name": tool_name, "tool_input": {"command": command}}
            ),
            capture_output=True,
            text=True,
            check=True,
        )
        if not completed.stdout.strip():
            return None
        return cast(dict[str, object], json.loads(completed.stdout))

    def test_cli_command_and_stdin_modes(self) -> None:
        denied = self._run_core_cli(
            "--command",
            "rm -rf /tmp/foo",
            "--mode",
            "belt",
            "--authorized-data-root",
            self.data_root.as_posix(),
        )
        self.assertEqual("deny", denied["decision"])
        self.assertEqual("not-exact-engine-command", denied["rule"])

        stdin_denied = self._run_core_cli(
            "--command-stdin",
            "--mode",
            "belt",
            "--authorized-data-root",
            self.data_root.as_posix(),
            stdin_text="rm -rf /tmp/foo",
        )
        self.assertEqual(denied, stdin_denied)

    def test_cli_cwd_flag_resolves_relative_engine_script(self) -> None:
        denied = self._run_core_cli(
            "--command",
            "python3 ./hygiene.py apply --execute",
            "--mode",
            "engine-gate",
            "--cwd",
            str(SCRIPT_DIR),
        )
        self.assertEqual("deny", denied["decision"])
        self.assertFalse(denied["deferred"])

    def test_cli_cwd_flag_resolves_relative_data_root(self) -> None:
        job_dir = self.base / "job"
        job_data = job_dir / "data"
        job_data.mkdir(parents=True)
        other_dir = self.base / "other"
        other_dir.mkdir()
        output_file = (job_data / "snapshot.json").as_posix()

        valid_cmd = (
            f'"{self.python}" "{self.engine}" scan '
            f'--target "{self.target.as_posix()}" '
            f'--output "{output_file}" '
            "--data-root data"
        )
        allowed = self._run_core_cli(
            "--command",
            valid_cmd,
            "--mode",
            "belt",
            "--cwd",
            job_dir.as_posix(),
            "--authorized-data-root",
            job_data.as_posix(),
        )
        self.assertEqual("allow", allowed["decision"])
        self.assertEqual("exact-engine-scan", allowed["rule"])
        self.assertFalse(allowed["deferred"])

        escaping_cmd = (
            f'"{self.python}" "{self.engine}" scan '
            f'--target "{self.target.as_posix()}" '
            f'--output "{output_file}" '
            "--data-root ../other"
        )
        denied = self._run_core_cli(
            "--command",
            escaping_cmd,
            "--mode",
            "belt",
            "--cwd",
            job_dir.as_posix(),
            "--authorized-data-root",
            job_data.as_posix(),
        )
        self.assertEqual("deny", denied["decision"])
        self.assertEqual("not-exact-engine-command", denied["rule"])
        self.assertFalse(denied["deferred"])

    def test_cli_disabled_flag_blocks_mutating_engine_apply(self) -> None:
        snapshot = (self.data_root / "snap.json").as_posix()
        plan = (self.data_root / "plan.json").as_posix()
        report = (self.data_root / "report.json").as_posix()
        cmd = (
            f'"{self.python}" "{self.engine}" apply --execute '
            f'--snapshot "{snapshot}" --plan "{plan}" '
            f"--confirm-tier high --approval-token {'b' * 24} "
            f'--report "{report}" '
            f'--data-root "{self.data_root.as_posix()}"'
        )
        owner_payload = self._run_core_cli(
            "--command",
            cmd,
            "--mode",
            "belt",
            "--authorized-data-root",
            self.data_root.as_posix(),
        )
        self.assertEqual("deny", owner_payload["decision"])
        self.assertEqual("exact-engine-apply", owner_payload["rule"])
        self.assertTrue(str(owner_payload["reason"]).endswith(f"\n! {cmd}"))

        deny_payload = self._run_core_cli(
            "--command",
            cmd,
            "--mode",
            "belt",
            "--authorized-data-root",
            self.data_root.as_posix(),
            "--disabled",
        )
        self.assertEqual("deny", deny_payload["decision"])
        self.assertEqual("kill-switch-disabled-apply", deny_payload["rule"])

    def test_parity_between_portable_cli_and_claude_hook_adapter(self) -> None:
        scan_out = (self.data_root / "scan.json").as_posix()
        snapshot = (self.data_root / "snap.json").as_posix()
        plan = (self.data_root / "plan.json").as_posix()
        report = (self.data_root / "report.json").as_posix()
        cases = (
            (
                f'"{self.python}" "{self.engine}" scan '
                f'--target "{self.target.as_posix()}" --output "{scan_out}" '
                f'--data-root "{self.data_root.as_posix()}"',
                "Bash",
                "belt",
                "allow",
                False,
            ),
            (
                f'"{self.python}" "{self.engine}" apply --execute '
                f'--snapshot "{snapshot}" --plan "{plan}" '
                f"--confirm-tier high --approval-token {'c' * 24} "
                f'--report "{report}" '
                f'--data-root "{self.data_root.as_posix()}"',
                "Bash",
                "belt",
                "deny",
                False,
            ),
            ("rm -rf /tmp/example", "Bash", "belt", "deny", False),
            ("echo unrelated", "Bash", "engine-gate", "allow", True),
            (
                "Remove-Item -Force C:/tmp/example",
                "PowerShell",
                "belt",
                "deny",
                False,
            ),
            ("Get-ChildItem C:/tmp", "PowerShell", "belt", "allow", True),
        )
        for command, tool_name, mode, expected_decision, expected_deferred in cases:
            with self.subTest(command=command, tool=tool_name, mode=mode):
                portable = self._run_core_cli(
                    "--command",
                    command,
                    "--tool",
                    tool_name,
                    "--mode",
                    mode,
                    "--authorized-data-root",
                    self.data_root.as_posix(),
                )
                claude = self._run_claude_adapter(
                    command, tool_name=tool_name, mode=mode
                )
                self.assertEqual(expected_decision, portable["decision"])
                self.assertEqual(expected_deferred, portable["deferred"])
                if expected_deferred:
                    self.assertIsNone(claude)
                else:
                    assert claude is not None
                    hook_out = cast(dict[str, object], claude["hookSpecificOutput"])
                    self.assertEqual(
                        portable["decision"], hook_out["permissionDecision"]
                    )
                    self.assertEqual(
                        portable["reason"], hook_out["permissionDecisionReason"]
                    )

    def test_adapter_exposes_core_module_symbols(self) -> None:
        self.assertIs(
            guard_adapter._ALLOWED_ENGINE_SUBCOMMANDS,
            core.ALLOWED_ENGINE_SUBCOMMANDS,
        )

    def test_default_cache_family_root_denies_sibling_cached_engine_in_engine_gate(
        self,
    ) -> None:
        cache_family = self.base / "plugins" / "cache" / "mkt" / "disk-hygiene"
        v1_scripts = cache_family / "1.0.0" / "skills" / "clean" / "scripts"
        v2_scripts = cache_family / "2.0.0" / "skills" / "clean" / "scripts"
        v1_scripts.mkdir(parents=True)
        v2_scripts.mkdir(parents=True)
        v1_engine = v1_scripts / "hygiene.py"
        v2_engine = v2_scripts / "hygiene.py"
        v1_engine.write_text("# v1\n", encoding="utf-8")
        v2_engine.write_text("# v2\n", encoding="utf-8")

        verdict = core.evaluate_command(
            f'"{self.python}" "{v2_engine.as_posix()}" scan --json',
            core.GuardContext(
                mode=core.MODE_ENGINE_GATE,
                enabled=False,
                engine_script=v1_engine,
                python_executable=self.python,
            ),
        )
        self.assertEqual("deny", verdict.decision)
        self.assertFalse(verdict.deferred)
        self.assertIn("newer installed version", verdict.reason)

        cli_verdict = self._run_core_cli(
            "--mode",
            "engine-gate",
            "--disabled",
            "--engine-script",
            v1_engine.as_posix(),
            "--command",
            f'"{self.python}" "{v2_engine.as_posix()}" scan --json',
        )
        self.assertEqual("deny", cli_verdict["decision"])
        self.assertFalse(cli_verdict["deferred"])
        self.assertIn("newer installed version", cast(str, cli_verdict["reason"]))


if __name__ == "__main__":
    unittest.main()
