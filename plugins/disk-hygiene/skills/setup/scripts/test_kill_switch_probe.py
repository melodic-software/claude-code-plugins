#!/usr/bin/env python3
# test-scope: plugins/disk-hygiene/*
from __future__ import annotations

import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

SCRIPT_DIR = Path(__file__).resolve().parent
PLUGIN_ROOT = SCRIPT_DIR.parents[2]
PROBE_RELPATH = Path("skills", "setup", "scripts", "kill_switch_probe.py")
GUARD_RELPATH = Path("skills", "clean", "scripts", "destructive_guard.py")
CONTEXT_RELPATH = Path("skills", "clean", "scripts", "engine_context.py")


def load_module(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, SCRIPT_DIR / filename)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


probe = load_module("kill_switch_probe", "kill_switch_probe.py")


def toggles(values: dict[str, object]) -> dict[str, object]:
    return {
        "pluginConfigs": {
            key: {"options": {"disk_hygiene_enabled": value}}
            for key, value in values.items()
        }
    }


class ProbeTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.settings = Path(self.tmp.name) / "settings.json"
        managed = mock.patch.object(
            probe.killswitch_config,
            "managed_settings_path",
            return_value=Path(self.tmp.name) / "absent-managed.json",
        )
        managed.start()
        self.addCleanup(managed.stop)

    def write_settings(self, payload: object) -> None:
        self.settings.write_text(json.dumps(payload), encoding="utf-8")

    def write_toggle(
        self, value: object, key: str = "disk-hygiene@melodic-software"
    ) -> None:
        self.write_settings(toggles({key: value}))

    def probe_output(self, argv: list[str] | None = None) -> str:
        if argv is None:
            argv = ["--settings-file", str(self.settings)]
        stdout = io.StringIO()
        with redirect_stdout(stdout):
            self.assertEqual(0, probe.main(argv))
        return stdout.getvalue()

    def run_probe(self, argv: list[str] | None = None) -> dict[str, object]:
        return json.loads(self.probe_output(argv))

    def assert_outcome(
        self,
        result: dict[str, object],
        *,
        effective: bool,
        source: str,
        degraded: bool = False,
    ) -> None:
        self.assertEqual(
            {"effective": effective, "source": source, "degraded": degraded},
            {key: result[key] for key in ("effective", "source", "degraded")},
        )

    def test_missing_settings_file_reports_default_not_degraded(self) -> None:
        result = self.run_probe(
            ["--settings-file", str(Path(self.tmp.name) / "absent.json")]
        )
        self.assert_outcome(result, effective=True, source="default")

    def test_configured_false_reported_with_provenance(self) -> None:
        self.write_toggle(False)
        result = self.run_probe()
        self.assert_outcome(result, effective=False, source="configured")
        self.assertEqual(
            ["disk-hygiene@melodic-software"],
            [entry["key"] for entry in result["entries"]],
        )

    def test_configured_true_reported_as_configured(self) -> None:
        self.write_toggle(True)
        result = self.run_probe()
        self.assert_outcome(result, effective=True, source="configured")

    def test_bare_plugin_key_without_marketplace_suffix_matches(self) -> None:
        self.write_toggle(False, key="disk-hygiene")
        result = self.run_probe()
        self.assert_outcome(result, effective=False, source="configured")

    def test_unrelated_plugin_entry_does_not_match(self) -> None:
        self.write_settings(
            toggles({"disk-hygiene-extras@other": False, "other-plugin@m": False})
        )
        result = self.run_probe()
        self.assert_outcome(result, effective=True, source="default")

    def test_matched_entry_without_toggle_reports_default(self) -> None:
        self.write_settings(
            {"pluginConfigs": {"disk-hygiene@melodic-software": {"options": {}}}}
        )
        result = self.run_probe()
        self.assert_outcome(result, effective=True, source="default")

    def test_string_boolean_values_accepted(self) -> None:
        self.write_toggle("False")
        result = self.run_probe()
        self.assert_outcome(result, effective=False, source="configured")

    def test_directory_at_settings_path_degrades(self) -> None:
        directory = Path(self.tmp.name) / "settings-as-dir"
        directory.mkdir()
        result = self.run_probe(["--settings-file", str(directory)])
        self.assert_outcome(
            result, effective=True, source="indeterminate", degraded=True
        )

    def test_uninspectable_settings_path_degrades(self) -> None:
        with mock.patch.object(
            probe.Path, "stat", side_effect=PermissionError("denied")
        ):
            result = self.run_probe()
        self.assert_outcome(
            result, effective=True, source="indeterminate", degraded=True
        )

    def test_non_object_settings_root_degrades_without_crashing(self) -> None:
        self.settings.write_text("[]", encoding="utf-8")
        result = self.run_probe()
        self.assert_outcome(
            result, effective=True, source="indeterminate", degraded=True
        )

    def test_default_reports_name_their_user_settings_only_scope(self) -> None:
        for setup in ("missing", "no-entry"):
            with self.subTest(setup):
                if setup == "missing":
                    argv = [
                        "--settings-file",
                        str(Path(self.tmp.name) / "absent.json"),
                    ]
                else:
                    self.write_settings({"pluginConfigs": {}})
                    argv = None
                result = self.run_probe(argv)
                self.assertEqual("default", result["source"])
                self.assertIn("cannot see", result["detail"])

    def test_unparsable_settings_degrade_honestly(self) -> None:
        self.settings.write_text("{not json", encoding="utf-8")
        result = self.run_probe()
        self.assert_outcome(
            result, effective=True, source="indeterminate", degraded=True
        )
        self.assertIn("assuming", result["detail"].lower())

    def test_invalid_value_type_degrades(self) -> None:
        self.write_toggle(42)
        result = self.run_probe()
        self.assert_outcome(
            result, effective=True, source="indeterminate", degraded=True
        )

    def test_conflicting_entries_degrade_and_fail_safe_to_enabled(self) -> None:
        self.write_settings(toggles({"disk-hygiene@a": False, "disk-hygiene@b": True}))
        result = self.run_probe()
        self.assert_outcome(
            result, effective=True, source="indeterminate", degraded=True
        )
        self.assertEqual(2, len(result["entries"]))

    def test_consistent_duplicate_entries_stay_configured(self) -> None:
        self.write_settings(toggles({"disk-hygiene@a": False, "disk-hygiene@b": False}))
        result = self.run_probe()
        self.assert_outcome(result, effective=False, source="configured")

    def test_default_path_honors_claude_config_dir(self) -> None:
        self.write_toggle(False)
        with mock.patch.dict(
            "os.environ", {"CLAUDE_CONFIG_DIR": self.tmp.name}, clear=False
        ):
            result = self.run_probe([])
        self.assert_outcome(result, effective=False, source="configured")
        self.assertEqual(str(self.settings), result["settings_path"])

    def test_output_is_single_line_json(self) -> None:
        text = self.probe_output()
        self.assertEqual(1, len([line for line in text.splitlines() if line]))
        json.loads(text)

    def test_report_carries_launch_disclosure_beside_kill_switch_fields(self) -> None:
        self.write_toggle(False)
        result = self.run_probe()
        for key in ("effective", "source", "degraded", "detail", "settings_path"):
            self.assertIn(key, result)
        self.assertFalse(result["effective"])
        self.assertEqual(
            os.fspath(Path(sys.executable).resolve()).replace("\\", "/"),
            result["hook_python"],
        )
        self.assertTrue(Path(str(result["hook_python"])).is_absolute())
        self.assertIn("data_root", result)

    def test_managed_settings_disable_overrides_user_enable(self) -> None:
        self.write_toggle(True)
        managed = Path(self.tmp.name) / "managed-settings.json"
        managed.write_text(
            json.dumps(toggles({"disk-hygiene@melodic-software": False})),
            encoding="utf-8",
        )
        with mock.patch.object(
            probe.killswitch_config, "managed_settings_path", return_value=managed
        ):
            result = self.run_probe()
        self.assert_outcome(result, effective=False, source="configured")
        self.assertEqual(str(managed), result["settings_path"])

    def test_cache_install_narrows_probe_by_plugin_id(self) -> None:
        self.write_settings(
            toggles({"disk-hygiene@acme": False, "disk-hygiene@other": True})
        )
        cache_root = (
            Path(self.tmp.name)
            / "plugins"
            / "cache"
            / "acme"
            / "disk-hygiene"
            / "1.0.0"
        )
        with mock.patch.object(probe, "_PLUGIN_ROOT", cache_root):
            result = self.run_probe()
        self.assert_outcome(result, effective=False, source="configured")


class LaunchDisclosureParityTests(unittest.TestCase):
    _GUARD_INTERPRETER = re.compile(r'the interpreter must be "([^"]+)"')
    _NOTE_DATA_ROOT = re.compile(r'^data_root: (?:"([^"]+)"|none\b)', re.MULTILINE)

    def setUp(self) -> None:
        self.environment = {
            key: value
            for key, value in os.environ.items()
            if key != "CLAUDE_PLUGIN_DATA"
        }

    def run_script(self, script: Path, *args: str, stdin: str = "") -> str:
        return subprocess.run(
            [sys.executable, os.fspath(script), *args],
            input=stdin,
            capture_output=True,
            text=True,
            env=self.environment,
            check=True,
        ).stdout

    def run_hook(self, plugin_root: Path, script: Path, stdin: str) -> dict[str, str]:
        stdout = self.run_script(
            plugin_root / script, "--plugin-root", os.fspath(plugin_root), stdin=stdin
        )
        return json.loads(stdout)["hookSpecificOutput"]

    def run_belt_denial(self, plugin_root: Path) -> str:
        command = f'python "{(plugin_root / PROBE_RELPATH).as_posix()}"'
        output = self.run_hook(
            plugin_root,
            GUARD_RELPATH,
            json.dumps({"tool_name": "Bash", "tool_input": {"command": command}}),
        )
        self.assertEqual("deny", output["permissionDecision"])
        return output["permissionDecisionReason"]

    def assert_parity(self, plugin_root: Path) -> dict[str, object]:
        reported = json.loads(self.run_script(plugin_root / PROBE_RELPATH))
        reason = self.run_belt_denial(plugin_root)
        interpreter = self._GUARD_INTERPRETER.search(reason)
        self.assertIsNotNone(interpreter, reason)
        self.assertEqual(interpreter.group(1), reported["hook_python"])
        note = self.run_hook(plugin_root, CONTEXT_RELPATH, "{}")["additionalContext"]
        data_root = self._NOTE_DATA_ROOT.search(note)
        self.assertIsNotNone(data_root, note)
        self.assertEqual(data_root.group(1), reported["data_root"])
        return reported

    def test_marketplace_cache_install_reports_the_denial_values(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            plugins = Path(temporary).resolve() / "plugins"
            plugin_root = plugins / "cache" / "acme" / "disk-hygiene" / "0.4.8"
            shutil.copytree(
                PLUGIN_ROOT,
                plugin_root,
                ignore=shutil.ignore_patterns(
                    "__pycache__", ".*_cache", ".venv", "node_modules", ".work"
                ),
            )
            reported = self.assert_parity(plugin_root)
            self.assertEqual(
                (plugins / "data" / "disk-hygiene-acme").as_posix(),
                reported["data_root"],
            )

    def test_checkout_install_reports_the_denial_values(self) -> None:
        self.assert_parity(PLUGIN_ROOT)


if __name__ == "__main__":
    unittest.main()
