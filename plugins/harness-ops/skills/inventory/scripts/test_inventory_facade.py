#!/usr/bin/env python3
# test-scope: plugins/harness-ops/skills/inventory/scripts/inventory_lib/*.py
"""Characterization tests for the inventory.py CLI and public re-export facade."""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import tempfile
import unittest
from typing import Any, cast
from unittest import mock

import inventory as inv


class TestInventoryFacadeAndCli(unittest.TestCase):
    def test_public_facade_exports_expected_symbols(self) -> None:
        required = (
            "BraceMap",
            "VALIDATED_AGAINST",
            "LANES",
            "SKILL_STATES",
            "build_brace_map",
            "build_const_index",
            "build_report",
            "builtin_plugin_state",
            "candidate_binaries",
            "check_integrity",
            "command_invocability",
            "detect_cli_version",
            "detect_container",
            "discover_registrar",
            "discover_registrar_route",
            "extract_binary",
            "extract_builtin_agents",
            "extract_builtin_commands",
            "extract_builtin_plugins",
            "extract_builtin_tools",
            "extract_bundled_skills",
            "extract_bundled_workflows",
            "extract_plugin_backed",
            "instruction_files",
            "main",
            "managed_policy_dir",
            "pick_binary",
            "read_bundle",
            "read_invocation_fields",
            "resolve_field",
            "resolve_name_ident",
            "resolve_tool_ident",
            "scan_disk",
            "scan_installed",
            "scan_marketplace",
            "scan_plugin",
            "skill_invocability",
            "skills_index",
            "undetermined_fields",
            "use_reader",
        )
        for symbol in required:
            self.assertTrue(hasattr(inv, symbol), f"missing facade symbol: {symbol}")

    def test_cli_flag_validation_exit_codes(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code_exclusive = inv.main(["--binary-only", "--disk-only"])
            code_exclude_only = inv.main(["--exclude", "disabled"])
            code_bad_state = inv.main(["--skills-index", "--exclude", "bogus"])
        self.assertEqual(code_exclusive, 2)
        self.assertEqual(code_exclude_only, 2)
        self.assertEqual(code_bad_state, 2)

    def test_cli_disk_only_json_schema_and_read_only_invariant(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            cfg = root / "config"
            proj = root / "project"
            cfg.mkdir()
            proj.mkdir()
            before_cfg = sorted(p.relative_to(cfg) for p in cfg.rglob("*"))
            before_proj = sorted(p.relative_to(proj) for p in proj.rglob("*"))

            out = io.StringIO()
            with (
                mock.patch.object(inv, "managed_policy_dir", return_value=None),
                contextlib.redirect_stdout(out),
            ):
                code = inv.main(
                    [
                        "--disk-only",
                        "--config-dir",
                        str(cfg),
                        "--project-dir",
                        str(proj),
                    ]
                )
            self.assertEqual(code, 0)
            payload = json.loads(out.getvalue())
            self.assertEqual(payload["schema"], 1)
            self.assertEqual(payload["sources"], {"disk": {"available": True}})
            self.assertIn("disk", payload)
            self.assertIn("project", payload)
            self.assertIn("instruction_files", payload)
            self.assertEqual(
                sorted(p.relative_to(cfg) for p in cfg.rglob("*")), before_cfg
            )
            self.assertEqual(
                sorted(p.relative_to(proj) for p in proj.rglob("*")), before_proj
            )

    def test_cli_self_check_missing_binary_exits_one(self) -> None:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = inv.main(["--self-check", "--binary", "/nonexistent/claude-bin"])
        self.assertEqual(code, 1)
        self.assertTrue(out.getvalue().startswith("BROKEN:"))

    def test_facade_use_reader_syncs_parser_attribute(self) -> None:
        sentinel = cast(Any, object())
        self.assertIsNone(inv._PARSER)
        with inv.use_reader(sentinel):
            self.assertIs(inv._PARSER, sentinel)
        self.assertIsNone(inv._PARSER)


if __name__ == "__main__":
    unittest.main()
