#!/usr/bin/env python3

from __future__ import annotations

import ctypes
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from typing import Any, ClassVar
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audit_performance as engine


def write_settings(root: Path, payload: dict) -> None:
    root.mkdir(parents=True, exist_ok=True)
    (root / "settings.json").write_text(json.dumps(payload), encoding="utf-8")


class TestReadAllowlist(unittest.TestCase):
    """The engine's content-read allowlist is enforced in code, not only in prose."""

    def test_reading_a_non_allowlisted_file_raises(self):
        with tempfile.TemporaryDirectory() as tmp:
            secret = Path(tmp) / ".credentials.json"
            secret.write_text("{}", encoding="utf-8")
            with self.assertRaises(AssertionError):
                engine.read_json(secret)

    def test_history_and_credentials_are_absent_from_the_allowlist(self):
        for name in (".credentials.json", "history.jsonl", ".claude.json"):
            self.assertNotIn(name, engine.ALLOWLISTED_READS)

    def test_the_widened_allowlist_names_only_non_secret_config(self):
        self.assertEqual(
            set(engine.ALLOWLISTED_READS),
            {"settings.json", ".last-cleanup", "hooks.json", "installed_plugins.json"},
        )


class TestHookClassification(unittest.TestCase):
    """The old engine had zero hook probes. These assert the layer is now visible."""

    def test_per_turn_hooks_are_bucketed_apart_from_per_tool_call_hooks(self):
        entries = [
            {
                "event": "PreToolUse",
                "matcher": "Bash|PowerShell",
                "command": "a.sh",
                "source": "s",
            },
            {
                "event": "PostToolUse",
                "matcher": "Write|Edit",
                "command": "b.sh",
                "source": "s",
            },
            {"event": "Stop", "matcher": None, "command": "c.sh", "source": "s"},
            {
                "event": "UserPromptSubmit",
                "matcher": None,
                "command": "d.sh",
                "source": "s",
            },
            {
                "event": "Notification",
                "matcher": None,
                "command": "e.sh",
                "source": "s",
            },
            {
                "event": "SessionStart",
                "matcher": None,
                "command": "f.sh",
                "source": "s",
            },
        ]
        result = engine.classify_hooks(entries)
        self.assertEqual(result["total"], 6)
        self.assertEqual(result["per_tool_call"]["count"], 2)
        self.assertEqual(
            result["per_turn"]["count"], 3, "Stop/UserPromptSubmit/Notification"
        )
        self.assertEqual(
            result["other"]["count"], 1, "SessionStart is neither per-turn nor per-call"
        )
        self.assertIn("Bash|PowerShell", result["per_tool_call"]["matchers"])

    def test_the_note_refuses_to_present_parallel_hook_cost_as_additive(self):
        note = engine.classify_hooks([])["note"].lower()
        self.assertIn("parallel", note)
        self.assertIn("not the sum", note)

    def test_the_note_states_that_hooks_are_never_executed(self):
        self.assertIn("never executes one", engine.classify_hooks([])["note"])


class TestInvocationShape(unittest.TestCase):
    """The 3-deep bash chain costs extra spawns per hook and must be named."""

    def test_git_bin_bash_wrapper_is_flagged(self):
        entry = {
            "command": "C:/Program Files/Git/bin/bash.EXE",
            "args": ["C:/fixture/.claude/hooks/guard.sh"],
        }
        self.assertIn(
            "git-bin-bash-wrapper-costs-an-extra-spawn", engine.invocation_shape(entry)
        )

    def test_git_usr_bin_bash_is_not_flagged_as_the_wrapper(self):
        entry = {
            "command": "C:/Program Files/Git/usr/bin/bash.exe",
            "args": ["guard.sh"],
        }
        self.assertNotIn(
            "git-bin-bash-wrapper-costs-an-extra-spawn", engine.invocation_shape(entry)
        )

    def test_nested_shell_invocation_is_flagged(self):
        entry = {"command": "/usr/bin/bash", "args": ["-c", "bash script.sh"]}
        self.assertIn("nested-shell-invocation", engine.invocation_shape(entry))

    def test_a_plain_script_invocation_names_a_second_shell_but_is_not_nested(self):
        """A token ending in `.sh` is a script, not a shell; a suffix match got this wrong.

        The command still spells a shell of its own inside the shell the harness already
        wrapped the string in, which is the shape the nested-shell rule cannot see.
        """
        entry = {
            "command": 'bash "C:/fixture/.claude/statusline/entrypoint.sh"',
            "args": [],
        }
        findings = engine.invocation_shape(entry)
        self.assertNotIn("nested-shell-invocation", findings)
        self.assertIn("shell-form-hook-names-a-second-shell", findings)

    def test_a_shell_form_command_naming_a_shell_names_a_second_shell(self):
        entry = {"command": 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/guard.sh"', "args": []}
        self.assertIn(
            "shell-form-hook-names-a-second-shell", engine.invocation_shape(entry)
        )

    def test_exec_form_names_no_second_shell(self):
        """`args` present is exec form, which upstream documents as having no shell."""
        entry = {"command": "bash", "args": ["-c", "echo hi"]}
        self.assertNotIn(
            "shell-form-hook-names-a-second-shell", engine.invocation_shape(entry)
        )

    def test_a_shell_form_script_naming_no_shell_reports_nothing(self):
        entry = {"command": "/opt/hooks/prompt.sh", "args": []}
        self.assertEqual(engine.invocation_shape(entry), [])

    def test_a_shell_token_in_argument_position_is_not_a_second_shell(self):
        for command in ("node run.js cmd", "make sh"):
            with self.subTest(command=command):
                self.assertEqual(
                    engine.invocation_shape({"command": command, "args": []}), []
                )

    def test_exec_and_operator_positions_are_command_positions(self):
        for command in ("exec bash x.sh", "./a.sh && bash b.sh"):
            with self.subTest(command=command):
                self.assertIn(
                    "shell-form-hook-names-a-second-shell",
                    engine.invocation_shape({"command": command, "args": []}),
                )

    def test_an_all_in_command_chain_emits_every_shape_finding_in_order(self):
        """The two legacy names stay first; the new one is appended last.

        This is the legacy-parity pin. Both legacy findings read their own naive
        quote-flattened token list, so a change to how the command-position rule
        tokenizes must leave this exact list untouched.
        """
        entry = {
            "command": '"C:/Program Files/Git/bin/bash.exe" -c "bash x.sh"',
            "args": [],
        }
        self.assertEqual(
            engine.invocation_shape(entry),
            [
                "git-bin-bash-wrapper-costs-an-extra-spawn",
                "nested-shell-invocation",
                "shell-form-hook-names-a-second-shell",
            ],
        )

    def test_operators_count_without_surrounding_whitespace(self):
        for command in (
            "./a.sh; bash b.sh",
            "./a.sh&&bash b.sh",
            "./a.sh||bash b.sh",
            "cat x|sh",
        ):
            with self.subTest(command=command):
                self.assertIn(
                    "shell-form-hook-names-a-second-shell",
                    engine.invocation_shape({"command": command, "args": []}),
                )

    def test_the_legacy_rules_are_blind_to_the_operator_padding(self):
        entry = {"command": 'sh -c "x&&bash y"', "args": []}
        self.assertEqual(
            engine.invocation_shape(entry), ["shell-form-hook-names-a-second-shell"]
        )

    def test_the_c_flag_grants_command_position_only_after_a_shell(self):
        for command in ("grep -c sh file.txt", "tar -c sh"):
            with self.subTest(command=command):
                self.assertEqual(
                    engine.invocation_shape({"command": command, "args": []}), []
                )
        self.assertIn(
            "shell-form-hook-names-a-second-shell",
            engine.invocation_shape({"command": 'bash -c "bash x.sh"', "args": []}),
        )

    def test_a_wrapping_command_hands_the_next_token_the_command_slot(self):
        for command in ("env bash x.sh", "sudo bash x.sh", "nohup bash x.sh"):
            with self.subTest(command=command):
                self.assertIn(
                    "shell-form-hook-names-a-second-shell",
                    engine.invocation_shape({"command": command, "args": []}),
                )

    def test_an_explicit_empty_args_array_is_exec_form(self):
        """The `args` KEY's presence decides the shape, not the list's truthiness."""
        entry = {"command": "bash", "args": [], "exec_form": True}
        self.assertNotIn(
            "shell-form-hook-names-a-second-shell", engine.invocation_shape(entry)
        )

    def test_without_the_exec_form_key_an_empty_args_list_stays_shell_form(self):
        """The statusline passes `args: []` and no key, and has no exec form at all."""
        entry = {"command": "bash x.sh", "args": []}
        self.assertIn(
            "shell-form-hook-names-a-second-shell", engine.invocation_shape(entry)
        )

    def test_a_quoted_executable_containing_spaces_is_one_token(self):
        entry = {
            "command": '"C:/Program Files/PowerShell/7/pwsh.exe" -File hook.ps1',
            "args": [],
        }
        self.assertIn(
            "shell-form-hook-names-a-second-shell", engine.invocation_shape(entry)
        )

    def test_an_operator_inside_quotes_is_not_a_delimiter(self):
        entry = {"command": "grep -e 'a|sh' f", "args": []}
        self.assertEqual(engine.invocation_shape(entry), [])

    def test_a_quoted_path_with_spaces_that_names_no_shell_reports_nothing(self):
        entry = {"command": '"C:/Program Files/app/run.exe" x', "args": []}
        self.assertEqual(engine.invocation_shape(entry), [])

    def test_the_wrapper_note_names_every_shell_that_can_do_the_wrapping(self):
        note = engine.HARNESS_WRAPPER_NOTE
        self.assertIn("`shell` field", note)
        self.assertIn('"powershell"', note)


class TestHookInventoryOverATree(unittest.TestCase):
    """End to end over a synthetic install root: settings hooks plus enabled-plugin hooks."""

    def build(self, tmp: Path) -> Path:
        root = tmp / ".claude"
        plugin_dir = tmp / "cache" / "noisy" / "1.0.0"
        (plugin_dir / "hooks").mkdir(parents=True)
        (plugin_dir / "hooks" / "hooks.json").write_text(
            json.dumps(
                {
                    "hooks": {
                        "PreToolUse": [
                            {
                                "matcher": "Bash|PowerShell",
                                "hooks": [
                                    {
                                        "type": "command",
                                        "command": "C:/Program Files/Git/bin/bash.EXE",
                                        "args": ["-c", "bash /plugin/hooks/check.sh"],
                                    }
                                ],
                            }
                        ],
                        "Stop": [
                            {
                                "hooks": [
                                    {
                                        "type": "command",
                                        "command": "bash /plugin/hooks/stop.sh",
                                    }
                                ]
                            }
                        ],
                    }
                }
            ),
            encoding="utf-8",
        )
        write_settings(
            root,
            {
                "enabledPlugins": {"noisy@market": True, "quiet@market": False},
                "hooks": {
                    "UserPromptSubmit": [
                        {
                            "hooks": [
                                {"type": "command", "command": "/opt/hooks/prompt.sh"}
                            ]
                        }
                    ]
                },
            },
        )
        (root / "plugins").mkdir()
        (root / "plugins" / "installed_plugins.json").write_text(
            json.dumps(
                {
                    "version": 2,
                    "plugins": {
                        "noisy@market": [
                            {"scope": "user", "installPath": str(plugin_dir)}
                        ],
                        "quiet@market": [
                            {"scope": "user", "installPath": str(plugin_dir)}
                        ],
                    },
                }
            ),
            encoding="utf-8",
        )
        return root

    def test_enabled_plugin_hooks_are_counted_and_disabled_ones_are_not(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.build(Path(tmp))
            inventory = engine.hook_inventory(root)
            self.assertEqual(
                inventory["total"], 3, "2 from the enabled plugin, 1 from settings"
            )
            self.assertEqual(inventory["plugins_contributing_hooks"], 1)
            self.assertEqual(inventory["per_tool_call"]["count"], 1)
            self.assertEqual(
                inventory["per_turn"]["count"], 2, "Stop plus UserPromptSubmit"
            )

    def test_the_three_deep_chain_is_surfaced_as_a_shape_finding(self):
        with tempfile.TemporaryDirectory() as tmp:
            inventory = engine.hook_inventory(self.build(Path(tmp)))
            findings = [
                f
                for row in inventory["invocation_shape_findings"]
                for f in row["findings"]
            ]
            self.assertIn("git-bin-bash-wrapper-costs-an-extra-spawn", findings)
            self.assertIn("nested-shell-invocation", findings)

    def test_a_manifest_row_spelling_an_empty_args_array_is_exec_form(self):
        """End to end: `"args": []` in a manifest reaches the shape rule as exec form.

        Its own tree, because `build`'s totals are asserted row for row elsewhere.
        """
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(
                root,
                {
                    "hooks": {
                        "Stop": [
                            {
                                "hooks": [
                                    {"type": "command", "command": "bash", "args": []}
                                ]
                            }
                        ]
                    },
                },
            )
            inventory = engine.hook_inventory(root)
            self.assertEqual(inventory["total"], 1)
            self.assertEqual(inventory["invocation_shape_findings"], [])

    def test_a_plugin_installed_at_two_scopes_is_counted_once(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.build(Path(tmp))
            manifest = json.loads(
                (root / "plugins" / "installed_plugins.json").read_text()
            )
            entry = manifest["plugins"]["noisy@market"][0]
            manifest["plugins"]["noisy@market"] = [
                dict(entry, scope="user"),
                dict(entry, scope="project"),
            ]
            (root / "plugins" / "installed_plugins.json").write_text(
                json.dumps(manifest)
            )
            self.assertEqual(
                engine.hook_inventory(root)["plugins_contributing_hooks"], 1
            )

    def test_scope_precedence_prefers_the_most_specific_install(self):
        installs = [
            {"scope": "user", "installPath": "/u"},
            {"scope": "local", "installPath": "/l"},
            {"scope": "project", "installPath": "/p"},
        ]
        self.assertEqual(engine.winning_install_path(installs), "/l")


class TestMatcherSemantics(unittest.TestCase):
    """A matcher is a character class first and a regex only as the fallback."""

    def test_star_empty_and_absent_all_match_every_tool(self):
        for matcher in ("*", "", None):
            self.assertEqual(engine.matcher_kind(matcher), "all", matcher)
            self.assertTrue(engine.matcher_matches(matcher, "Bash"), matcher)

    def test_an_exact_list_tolerates_spaces_and_commas(self):
        matcher = "Write, Edit | NotebookEdit"
        self.assertEqual(engine.matcher_kind(matcher), "exact")
        for tool in ("Write", "Edit", "NotebookEdit"):
            self.assertTrue(engine.matcher_matches(matcher, tool), tool)
        self.assertFalse(engine.matcher_matches(matcher, "Bash"))

    def test_a_regex_matcher_is_unanchored_so_edit_star_catches_notebookedit(self):
        self.assertEqual(engine.matcher_kind("Edit.*"), "regex")
        self.assertTrue(engine.matcher_matches("Edit.*", "NotebookEdit"))

    def test_a_bare_mcp_server_name_is_an_exact_string_and_matches_nothing(self):
        """`mcp__memory` has no regex character, so it is compared whole and never matches."""
        self.assertEqual(engine.matcher_kind("mcp__memory"), "exact")
        self.assertFalse(engine.matcher_matches("mcp__memory", "mcp__memory__create"))
        self.assertTrue(engine.matcher_matches("mcp__memory.*", "mcp__memory__create"))

    def test_a_matcher_python_cannot_compile_selects_every_tool_and_says_why(self):
        """A JavaScript-only construct is an unknown selection, so it stays counted."""
        matcher = "(?<prefix>Edit).*"
        self.assertEqual(engine.matcher_kind(matcher), "regex")
        error = engine.matcher_compile_error(matcher)
        self.assertIsNotNone(error)
        self.assertIn("not a Python-compilable", error)
        for tool in ("Edit", "Bash", "mcp__memory__create"):
            self.assertTrue(engine.matcher_matches(matcher, tool), tool)

    def test_a_compilable_regex_and_an_exact_matcher_report_no_compile_error(self):
        self.assertIsNone(engine.matcher_compile_error("Edit.*"))
        self.assertIsNone(engine.matcher_compile_error("Write|Edit"))
        self.assertIsNone(engine.matcher_compile_error(None))


class TestIfGateClassification(unittest.TestCase):
    """Exactly one `if` shape is decidable here; everything else says why it is not."""

    def test_a_bare_single_extension_edit_rule_is_classified(self):
        gate = engine.classify_if_gate("Edit(*.md)")
        self.assertEqual(gate["kind"], "extension")
        self.assertEqual(gate["extension"], ".md")

    def test_a_mixed_case_extension_folds_into_its_lowercase_file_kind(self):
        """A `.MD` gate must land in the `.md` row and over-count, never vanish from all rows."""
        gate = engine.classify_if_gate("Edit(*.MD)")
        self.assertEqual(gate["kind"], "extension")
        self.assertEqual(gate["extension"], ".md")
        self.assertIn(gate["extension"], engine.PROJECTION_FILE_KINDS)

    def test_an_absent_rule_is_absent_not_unclassified(self):
        self.assertEqual(engine.classify_if_gate(None)["kind"], "absent")

    def test_a_double_star_directory_gate_is_decided_by_its_extension(self):
        gate = engine.classify_if_gate("Edit(**/.github/workflows/*.yml)")
        self.assertEqual(gate["kind"], "extension")
        self.assertEqual(gate["extension"], ".yml")
        self.assertTrue(gate["narrowed"])

    def test_a_bare_double_star_extension_gate_is_not_narrowed(self):
        gate = engine.classify_if_gate("Edit(**/*.ts)")
        self.assertEqual(gate["kind"], "extension")
        self.assertFalse(gate["narrowed"])

    def test_a_multi_dot_suffix_is_decided_by_its_last_extension_and_narrowed(self):
        gate = engine.classify_if_gate("Write(*.Tests.ps1)")
        self.assertEqual(gate["kind"], "extension")
        self.assertEqual(gate["extension"], ".ps1")
        self.assertTrue(gate["narrowed"])

    def test_a_double_star_gate_with_alternation_stays_unclassified(self):
        gate = engine.classify_if_gate("Edit(**/*.{md,mdc})")
        self.assertEqual(gate["kind"], "unclassified")

    def test_a_bash_rule_is_unclassified_and_names_the_tool(self):
        gate = engine.classify_if_gate("Bash(git *)")
        self.assertEqual(gate["kind"], "unclassified")
        self.assertIn("Bash", gate["reason"])

    def test_a_write_rule_is_classified_like_an_edit_rule(self):
        gate = engine.classify_if_gate("Write(*.ts)")
        self.assertEqual(gate["kind"], "extension")
        self.assertEqual(gate["extension"], ".ts")
        self.assertEqual(gate["rule_tool"], "Write")
        self.assertFalse(gate["narrowed"])

    def test_a_brace_alternation_is_unclassified(self):
        gate = engine.classify_if_gate("Edit(*.{md,mdc})")
        self.assertEqual(gate["kind"], "unclassified")
        self.assertIn("alternation", gate["reason"])


class TestPerToolCallEventSet(unittest.TestCase):
    """`if` is evaluated on five tool events, so five events are per tool call."""

    def test_the_set_is_the_five_events_that_accept_if(self):
        self.assertEqual(
            set(engine.PER_TOOL_CALL_EVENTS),
            {
                "PreToolUse",
                "PostToolUse",
                "PostToolUseFailure",
                "PermissionRequest",
                "PermissionDenied",
            },
        )

    def test_handlers_on_the_three_added_events_are_not_bucketed_as_other(self):
        entries = [
            {"event": event, "matcher": None, "command": f"{event}.sh", "source": "s"}
            for event in ("PermissionDenied", "PostToolUseFailure", "PermissionRequest")
        ]
        result = engine.classify_hooks(entries)
        self.assertEqual(result["per_tool_call"]["count"], 3)
        self.assertEqual(result["other"]["count"], 0)


class TestFanOutProjection(unittest.TestCase):
    """A registered-row count cannot say what one tool call actually spawns."""

    ENTRIES: ClassVar[list[dict[str, Any]]] = [
        {
            "event": "PostToolUse",
            "matcher": "Write|Edit|NotebookEdit",
            "command": "dispatch.sh",
            "args": ["md"],
            "if": "Edit(*.md)",
            "source": "formatter",
        },
        {
            "event": "PostToolUse",
            "matcher": "Write|Edit|NotebookEdit",
            "command": "dispatch.sh",
            "args": ["py"],
            "if": "Edit(*.py)",
            "source": "formatter",
        },
        {
            "event": "PostToolUse",
            "matcher": "Write|Edit|NotebookEdit",
            "command": "dispatch.sh",
            "args": ["ts"],
            "if": "Edit(*.ts)",
            "source": "formatter",
        },
        {
            "event": "PostToolUse",
            "matcher": "Edit.*",
            "command": "log.sh",
            "args": [],
            "if": None,
            "source": "logger",
        },
        {
            "event": "PreToolUse",
            "matcher": "Bash",
            "command": "guard.sh",
            "args": [],
            "if": "Bash(git *)",
            "source": "guardrails",
        },
        {
            "event": "PermissionDenied",
            "matcher": None,
            "command": "deny.sh",
            "args": [],
            "if": None,
            "source": "audit",
        },
        {
            "event": "Stop",
            "matcher": None,
            "command": "stop.sh",
            "args": [],
            "if": "Edit(*.md)",
            "source": "stopper",
        },
        {
            "event": "PostToolUse",
            "matcher": "*",
            "command": "wide.sh",
            "args": [],
            "if": "Edit(*.md)",
            "source": "wide",
        },
    ]

    def rows(self, projection: dict) -> dict:
        return {(r["event"], r["tool"], r["file_kind"]): r for r in projection["rows"]}

    def test_a_markdown_edit_fires_only_its_own_gated_row_plus_the_ungated_one(self):
        rows = self.rows(engine.project_fan_out(self.ENTRIES))
        markdown = rows[("PostToolUse", "Edit", ".md")]
        self.assertEqual(
            markdown["fires"], 3, "the .md gate, the ungated logger, the match-all gate"
        )
        self.assertEqual(markdown["distinct_commands"], 3)
        self.assertEqual(markdown["fire_always_unclassified"], 0)

    def test_an_unmodeled_file_kind_fires_only_the_ungated_row(self):
        rows = self.rows(engine.project_fan_out(self.ENTRIES))
        self.assertEqual(rows[("PostToolUse", "Edit", "other")]["fires"], 1)

    def test_a_regex_matcher_reaches_notebookedit_and_an_exact_list_reaches_it_too(
        self,
    ):
        rows = self.rows(engine.project_fan_out(self.ENTRIES))
        self.assertEqual(rows[("PostToolUse", "NotebookEdit", ".py")]["fires"], 2)

    def test_bash_gets_a_tool_only_row_and_no_file_kind(self):
        rows = self.rows(engine.project_fan_out(self.ENTRIES))
        bash = rows[("PreToolUse", "Bash", None)]
        self.assertIsNone(bash["file_kind"])
        self.assertEqual(bash["fires"], 1)
        self.assertEqual(bash["fire_always_unclassified"], 1)

    def test_an_edit_extension_gate_never_fires_for_a_bash_call(self):
        """The match-all matcher reaches Bash; the `Edit(*.md)` gate on that row does not."""
        rows = self.rows(engine.project_fan_out(self.ENTRIES))
        self.assertEqual(rows[("PostToolUse", "Bash", None)]["fires"], 0)

    def test_a_permissiondenied_handler_is_projected_as_per_tool_call(self):
        rows = self.rows(engine.project_fan_out(self.ENTRIES))
        self.assertEqual(rows[("PermissionDenied", "Edit", ".md")]["fires"], 1)

    def test_an_if_on_a_per_turn_event_is_reported_as_never_firing(self):
        projection = engine.project_fan_out(self.ENTRIES)
        never = projection["if_on_non_tool_event"]
        self.assertEqual([r["event"] for r in never], ["Stop"])
        self.assertIn("never runs", never[0]["reason"])
        self.assertNotIn("Stop", [r["event"] for r in projection["unclassified_rows"]])
        self.assertNotIn("Stop", [r["event"] for r in projection["rows"]])

    def test_an_unclassified_row_carries_every_field_an_operator_needs(self):
        row = engine.project_fan_out(self.ENTRIES)["unclassified_rows"][0]
        self.assertEqual(set(row), {"event", "matcher", "source", "if", "reason"})
        self.assertEqual(row["if"], "Bash(git *)")
        self.assertEqual(row["source"], "guardrails")

    def test_double_star_and_write_gates_do_not_fire_for_a_markdown_edit(self):
        entries = [
            {
                "event": "PostToolUse",
                "matcher": "Write|Edit",
                "command": "yaml.sh",
                "args": [],
                "if": "Edit(**/.github/workflows/*.yml)",
                "source": "ci",
            },
            {
                "event": "PostToolUse",
                "matcher": "Write|Edit",
                "command": "pester.sh",
                "args": [],
                "if": "Write(*.Tests.ps1)",
                "source": "ps",
            },
            {
                "event": "PostToolUse",
                "matcher": "Write|Edit",
                "command": "md.sh",
                "args": [],
                "if": "Edit(*.md)",
                "source": "docs",
            },
        ]
        rows = self.rows(engine.project_fan_out(entries))
        markdown = rows[("PostToolUse", "Edit", ".md")]
        self.assertEqual(markdown["fires"], 1)
        self.assertEqual(markdown["fire_always_unclassified"], 0)
        yml = rows[("PostToolUse", "Edit", ".yml")]
        self.assertEqual(yml["fires"], 1)
        self.assertEqual(yml["fire_always_unclassified"], 1)

    def test_a_write_gate_is_known_to_fire_only_on_the_write_tool(self):
        entries = [
            {
                "event": "PostToolUse",
                "matcher": "Write|Edit",
                "command": "ts.sh",
                "args": [],
                "if": "Write(*.ts)",
                "source": "ts",
            }
        ]
        rows = self.rows(engine.project_fan_out(entries))
        self.assertEqual(rows[("PostToolUse", "Write", ".ts")]["floor"], 1)
        self.assertEqual(rows[("PostToolUse", "Edit", ".ts")]["floor"], 0)
        self.assertEqual(rows[("PostToolUse", "Edit", ".ts")]["ceiling"], 1)
        listed = engine.project_fan_out(entries)["unclassified_rows"]
        self.assertEqual([r["if"] for r in listed], ["Write(*.ts)"])

    def test_every_row_carries_a_floor_and_a_ceiling_spanning_its_unclassified_count(
        self,
    ):
        for row in engine.project_fan_out(self.ENTRIES)["rows"]:
            self.assertEqual(row["ceiling"], row["fires"])
            self.assertEqual(
                row["ceiling"] - row["floor"],
                row["fire_always_unclassified"],
                row,
            )
        bash = self.rows(engine.project_fan_out(self.ENTRIES))[
            ("PreToolUse", "Bash", None)
        ]
        self.assertEqual((bash["floor"], bash["ceiling"]), (0, 1))

    def settings_pair(self, second_command: str, second_source: str) -> dict:
        def handler(command: str, source: str) -> dict:
            return {
                "event": "PostToolUse",
                "matcher": "Edit",
                "command": command,
                "args": [],
                "if": None,
                "source": source,
            }

        return engine.project_fan_out(
            [handler("fmt.sh", "settings.json"), handler(second_command, second_source)]
        )

    def test_one_handler_in_two_settings_files_counts_once_toward_the_floor(self):
        projection = self.settings_pair("fmt.sh", "project settings.json")
        row = self.rows(projection)[("PostToolUse", "Edit", ".md")]
        self.assertEqual((row["floor"], row["ceiling"]), (1, 2))
        self.assertEqual(row["ceiling"] - row["floor"], row["fire_always_unclassified"])
        listed = projection["unclassified_rows"]
        self.assertEqual(len(listed), 1)
        self.assertEqual(listed[0]["source"], "project settings.json")
        self.assertIn("duplicate settings handler", listed[0]["reason"])

    def test_two_different_settings_handlers_both_count_toward_the_floor(self):
        projection = self.settings_pair("lint.sh", "project settings.json")
        row = self.rows(projection)[("PostToolUse", "Edit", ".md")]
        self.assertEqual((row["floor"], row["ceiling"]), (2, 2))
        self.assertEqual(projection["unclassified_rows"], [])

    def test_a_plugin_copy_of_a_settings_handler_stays_on_the_floor(self):
        projection = self.settings_pair("fmt.sh", "formatter")
        row = self.rows(projection)[("PostToolUse", "Edit", ".md")]
        self.assertEqual((row["floor"], row["ceiling"]), (2, 2))

    def test_a_gate_whose_suffix_case_differs_counts_toward_the_ceiling_only(self):
        upper = {
            "event": "PostToolUse",
            "matcher": "Edit",
            "command": "up.sh",
            "args": [],
            "if": "Edit(*.MD)",
            "source": "up",
        }
        projection = engine.project_fan_out([upper])
        row = self.rows(projection)[("PostToolUse", "Edit", ".md")]
        self.assertEqual((row["floor"], row["ceiling"]), (0, 1))
        listed = projection["unclassified_rows"]
        self.assertEqual(len(listed), 1)
        self.assertIn("letter case", listed[0]["reason"])

    def test_the_projection_note_names_the_regex_stand_in(self):
        note = engine.project_fan_out([])["note"]
        self.assertIn("re.search", note)
        self.assertIn("RegExp.prototype.test", note)

    def test_the_baseline_kinds_are_projected_with_other_last_when_no_gate_adds_one(
        self,
    ):
        projection = engine.project_fan_out(self.ENTRIES)
        self.assertEqual(projection["file_kinds"], list(engine.PROJECTION_FILE_KINDS))
        self.assertEqual(projection["file_kinds"][-1], "other")
        self.assertEqual(projection["discovered_file_kinds"], [])

    def test_a_gate_on_a_kind_outside_the_baseline_gets_its_own_row(self):
        """A `.go` gate must fire on a `.go` write, never vanish into no kind at all."""
        go_gate = {
            "event": "PostToolUse",
            "matcher": "Write|Edit|NotebookEdit",
            "command": "dispatch.sh",
            "args": ["go"],
            "if": "Edit(*.go)",
            "source": "formatter",
        }
        projection = engine.project_fan_out([*self.ENTRIES, go_gate])
        self.assertNotIn(".go", engine.PROJECTION_FILE_KINDS)
        self.assertEqual(projection["discovered_file_kinds"], [".go"])
        self.assertEqual(
            projection["file_kinds"],
            [k for k in engine.PROJECTION_FILE_KINDS if k != "other"]
            + [".go", "other"],
            "baseline order kept, the discovered kind appended, `other` last",
        )
        rows = self.rows(projection)
        self.assertEqual(
            rows[("PostToolUse", "Edit", ".go")]["fires"],
            2,
            "the .go gate and the ungated logger; the match-all row is gated to .md",
        )
        self.assertEqual(
            rows[("PostToolUse", "Write", ".go")]["fires"],
            1,
            "only the .go gate; `Edit.*` does not select Write",
        )
        self.assertEqual(rows[("PostToolUse", "Edit", "other")]["fires"], 1)
        self.assertEqual(rows[("PostToolUse", "Edit", ".md")]["fires"], 3)

    def test_a_matcher_python_cannot_compile_counts_as_firing_and_is_listed(self):
        """An unknown selection over-counts where an operator can see it."""
        odd = {
            "event": "PostToolUse",
            "matcher": "(?<prefix>Edit).*",
            "command": "odd.sh",
            "args": [],
            "if": None,
            "source": "odd",
        }
        projection = engine.project_fan_out([*self.ENTRIES, odd])
        rows = self.rows(projection)
        self.assertEqual(rows[("PostToolUse", "Bash", None)]["fires"], 1)
        self.assertEqual(
            rows[("PostToolUse", "Bash", None)]["fire_always_unclassified"], 1
        )
        self.assertEqual(rows[("PostToolUse", "Edit", ".md")]["fires"], 4)
        self.assertEqual(
            rows[("PostToolUse", "Edit", ".md")]["fire_always_unclassified"], 1
        )
        listed = [r for r in projection["unclassified_rows"] if r["source"] == "odd"]
        self.assertEqual(len(listed), 1)
        self.assertEqual(set(listed[0]), {"event", "matcher", "source", "if", "reason"})
        self.assertIn("not a Python-compilable", listed[0]["reason"])

    def test_an_uncompilable_matcher_with_an_unclassified_if_is_listed_once(self):
        both = {
            "event": "PreToolUse",
            "matcher": "(?<prefix>Bash)",
            "command": "both.sh",
            "args": [],
            "if": "Bash(git *)",
            "source": "both",
        }
        projection = engine.project_fan_out([both])
        self.assertEqual(len(projection["unclassified_rows"]), 1)
        bash = self.rows(projection)[("PreToolUse", "Bash", None)]
        self.assertEqual(bash["fires"], 1)
        self.assertEqual(bash["fire_always_unclassified"], 1)

    def test_an_uncompilable_matcher_on_a_narrowed_gate_keeps_its_compile_error(self):
        narrowed = {
            "event": "PostToolUse",
            "matcher": "(",
            "command": "n.sh",
            "args": [],
            "if": "Edit(**/docs/*.md)",
            "source": "narrowed",
        }
        listed = engine.project_fan_out([narrowed])["unclassified_rows"]
        self.assertEqual(len(listed), 1)
        self.assertEqual(set(listed[0]), {"event", "matcher", "source", "if", "reason"})
        self.assertIn("decided by extension only", listed[0]["reason"])
        self.assertIn("not a Python-compilable", listed[0]["reason"])

    def test_an_uncompilable_matcher_on_a_write_gate_keeps_its_compile_error(self):
        write = {
            "event": "PostToolUse",
            "matcher": "Write|(",
            "command": "w.sh",
            "args": [],
            "if": "Write(*.ts)",
            "source": "write",
        }
        listed = engine.project_fan_out([write])["unclassified_rows"]
        self.assertEqual(len(listed), 1)
        self.assertIn("decided by extension only", listed[0]["reason"])
        self.assertIn("not a Python-compilable", listed[0]["reason"])


class TestByMatcherAndBucketCounters(unittest.TestCase):
    """The ceiling and the gate count ship side by side, never one without the other."""

    def test_by_matcher_separates_rows_from_distinct_commands_and_gated_rows(self):
        block = engine.classify_hooks(TestFanOutProjection.ENTRIES)
        row = next(
            r
            for r in block["by_matcher"]
            if r["event"] == "PostToolUse" and r["matcher"] == "Write|Edit|NotebookEdit"
        )
        self.assertEqual(row["rows"], 3)
        self.assertEqual(row["distinct_commands"], 3, "same script, different args")
        self.assertEqual(row["if_gated_rows"], 3)
        self.assertEqual(row["sources"], ["formatter"])

    def test_per_tool_call_reports_the_ceiling_beside_its_gated_rows(self):
        block = engine.classify_hooks(TestFanOutProjection.ENTRIES)
        self.assertEqual(block["per_tool_call"]["count"], 7, "registered rows")
        self.assertEqual(block["per_tool_call"]["if_gated_rows"], 5)
        self.assertEqual(block["per_tool_call"]["distinct_commands"], 7)

    def test_the_notes_state_the_anchor_and_dedup_limits_and_keep_the_parallel_note(
        self,
    ):
        notes = engine.classify_hooks([])["notes"]
        joined = " ".join(notes)
        self.assertIn("outside the project directory", joined)
        self.assertIn("count once toward the floor", joined)
        self.assertIn("parallel", joined)
        self.assertIn(engine.classify_hooks([])["note"], notes)

    def test_flatten_carries_the_if_field_and_defaults_it_to_none(self):
        entries = engine.flatten_hook_block(
            {
                "PostToolUse": [
                    {
                        "matcher": "Edit",
                        "hooks": [
                            {"command": "a.sh", "if": "Edit(*.md)"},
                            {"command": "b.sh"},
                        ],
                    }
                ]
            },
            "fixture",
        )
        self.assertEqual([e["if"] for e in entries], ["Edit(*.md)", None])


class TestConfigLiveness(unittest.TestCase):
    """Finding 3: config read off disk does not describe what running sessions loaded."""

    def test_a_session_started_before_the_settings_write_is_reported_as_stale(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {"enabledPlugins": {"guardrails@m": False}})
            mtime = (root / "settings.json").stat().st_mtime
            records = [
                {
                    "pid": 10,
                    "ppid": 1,
                    "name": "claude.exe",
                    "started_epoch": mtime - 600,
                },
                {
                    "pid": 11,
                    "ppid": 1,
                    "name": "claude.exe",
                    "started_epoch": mtime + 600,
                },
                {
                    "pid": 12,
                    "ppid": 1,
                    "name": "explorer.exe",
                    "started_epoch": mtime - 600,
                },
            ]
            result = engine.config_liveness(root, records)
            self.assertEqual(
                result["candidate_sessions"], 2, "explorer.exe is not a session"
            )
            self.assertEqual(result["sessions_predating_settings"], 1)
            self.assertIn("have NOT picked up the change", result["advisory"])
            self.assertIn("/reload-plugins", result["advisory"])
            self.assertIn("restart", result["advisory"])

    def test_stale_advisory_limits_the_pending_claim_to_plugin_enablement(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {})
            mtime = (root / "settings.json").stat().st_mtime
            records = [
                {"pid": 10, "ppid": 1, "name": "claude", "started_epoch": mtime - 600}
            ]
            advisory = engine.config_liveness(root, records)["advisory"]
            self.assertIn("permissions", advisory)
            self.assertIn("hooks", advisory)
            self.assertIn("If this edit enabled or disabled a plugin", advisory)
            self.assertLess(
                advisory.index("If this edit enabled or disabled a plugin"),
                advisory.index("have NOT picked up the change"),
            )

    def test_no_stale_session_yields_a_consistent_advisory_not_a_warning(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {})
            mtime = (root / "settings.json").stat().st_mtime
            records = [
                {"pid": 10, "ppid": 1, "name": "claude", "started_epoch": mtime + 60}
            ]
            result = engine.config_liveness(root, records)
            self.assertEqual(result["sessions_predating_settings"], 0)
            # Same source as the stale case: with nothing stale, no reload is owed.
            # https://code.claude.com/docs/en/plugins/cli-reference#reload-plugins
            self.assertNotIn("/reload-plugins", result["advisory"])

    def test_the_session_heuristic_is_labeled_rather_than_asserted(
        self,
    ):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {})
            result = engine.config_liveness(root, [])
            self.assertIn("heuristic", result["session_identification"])

    def test_runtimes_and_claude_named_tools_are_not_sessions(self):
        """MCP and language servers run on Node, one set per session, so counting Node as a
        session counted every server a session started."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {})
            started = (root / "settings.json").stat().st_mtime - 600
            records = [
                {"pid": 1, "ppid": 0, "name": "claude", "started_epoch": started},
                {"pid": 2, "ppid": 1, "name": "node.exe", "started_epoch": started},
                {"pid": 3, "ppid": 1, "name": "node", "started_epoch": started},
                {
                    "pid": 4,
                    "ppid": 1,
                    "name": "MainThread",
                    "exe": "/opt/node/24.21.0/bin/node",
                    "started_epoch": started,
                },
                {
                    "pid": 5,
                    "ppid": 0,
                    "name": "claude-code-acc",
                    "exe": "/usr/local/bin/claude-code-account-rotation",
                    "started_epoch": started,
                },
            ]
            result = engine.config_liveness(root, records)
            self.assertEqual(result["candidate_sessions"], 1)
            self.assertEqual(result["sessions_predating_settings"], 1)


class TestProcessIdentification(unittest.TestCase):
    """Node 24 names its main thread `MainThread` and Node 26 `node-MainThread`, and `npm exec`
    rewrites its title, so on Linux the comm name no longer says the process is Node. The
    executable link does."""

    def table(self) -> list[dict]:
        node = "/opt/node/24.21.0/bin/node"
        claude = "/opt/claude/versions/2.1.9"
        return [
            {"pid": 1, "ppid": 0, "name": "claude", "exe": claude},
            {"pid": 2, "ppid": 0, "name": "2.1.9", "exe": claude},
            {"pid": 3, "ppid": 1, "name": "MainThread", "exe": node},
            {"pid": 4, "ppid": 1, "name": "node-MainThread", "exe": node},
            {"pid": 5, "ppid": 1, "name": "npm exec @perpl", "exe": node},
            {"pid": 6, "ppid": 1, "name": "python3", "exe": "/usr/bin/python3.12"},
            {
                "pid": 7,
                "ppid": 0,
                "name": "claude-code-acc",
                "exe": "/usr/local/bin/claude-code-account-rotation",
            },
        ]

    def test_node_is_identified_by_its_executable_not_its_thread_name(self):
        census = engine.process_census(self.table())
        self.assertEqual(census["node_or_bun"], 3)

    def test_sessions_include_a_versioned_binary_and_exclude_claude_named_tools(self):
        census = engine.process_census(self.table())
        self.assertEqual(census["claude_processes"], 2)
        self.assertEqual({r["pid"] for r in census["claude_sample"]}, {1, 2})

    def test_a_table_without_executable_links_falls_back_to_the_name(self):
        """Windows names the image, and macOS `ps` comm is the full executable path."""
        records = [
            {"pid": 1, "ppid": 0, "name": "claude.exe"},
            {"pid": 2, "ppid": 1, "name": "node.exe"},
            {"pid": 3, "ppid": 1, "name": "/usr/local/bin/node"},
            {"pid": 4, "ppid": 1, "name": "bun"},
            {
                "pid": 5,
                "ppid": 1,
                "name": "/opt/claude/versions/2.1.9",
            },
        ]
        census = engine.process_census(records)
        self.assertEqual(census["claude_processes"], 2)
        self.assertEqual(census["node_or_bun"], 3)

    def test_a_long_lived_node_with_a_dead_parent_is_an_orphan_candidate(self):
        now = 1_700_000_000.0
        records = [
            {
                "pid": 3,
                "ppid": 999,
                "name": "MainThread",
                "exe": "/opt/node/24.21.0/bin/node",
                "started_epoch": now - 2 * 86400,
            }
        ]
        result = engine.attribute_orphans(records, now)
        self.assertEqual(result["orphan_count"], 1)


class TestProcLinkRead(unittest.TestCase):
    def test_the_link_allowlist_names_only_the_executable(self):
        self.assertEqual(set(engine.PROC_LINK_READS), {"exe"})

    def test_reading_a_non_allowlisted_link_raises(self):
        with tempfile.TemporaryDirectory() as tmp, self.assertRaises(AssertionError):
            engine.read_proc_link(1, "cwd", Path(tmp))

    @unittest.skipIf(sys.platform == "win32", "/proc links exist only on Linux")
    def test_the_executable_link_target_is_returned_without_the_deleted_marker(self):
        with tempfile.TemporaryDirectory() as tmp:
            proc = Path(tmp) / "1"
            proc.mkdir()
            (proc / "exe").symlink_to("/opt/node/bin/node (deleted)")
            self.assertEqual(
                engine.read_proc_link(1, "exe", Path(tmp)), "/opt/node/bin/node"
            )

    def test_an_unreadable_link_is_none(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIsNone(engine.read_proc_link(1, "exe", Path(tmp)))


class TestConcurrencyCeilings(unittest.TestCase):
    """Finding 4: ceilings reported against documented defaults, with the "0" trap."""

    def ceilings(self, tmp: Path, env: dict) -> dict:
        root = tmp / ".claude"
        write_settings(root, {"env": env})
        return engine.concurrency_ceilings(root, process_env={})

    def test_an_above_default_spawn_depth_is_flagged(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(
                Path(tmp), {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "5"}
            )
            record = result["variables"]["CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"]
            self.assertTrue(record["above_documented_default"])
            self.assertEqual(record["documented_default"], 3)
            self.assertEqual(result["effective"]["max_subagent_spawn_depth"], 5)

    def test_an_unset_ceiling_reports_the_documented_default_as_effective(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(Path(tmp), {})
            self.assertEqual(
                result["effective"]["max_concurrent_subagents_per_session"], 20
            )
            self.assertIsNone(
                result["variables"]["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"]["value"]
            )

    def test_an_undocumented_but_live_variable_is_reported_as_such(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(
                Path(tmp), {"CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS": "1"}
            )
            self.assertIn(
                "CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS: set but undocumented upstream",
                result["findings"],
            )

    def test_zero_on_a_truthiness_gated_flag_is_reported_as_not_a_disable(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(
                Path(tmp), {"CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS": "0"}
            )
            record = result["variables"]["CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS"]
            self.assertTrue(record["zero_is_not_a_disable"])
            self.assertTrue(any("TRUTHY" in f for f in result["findings"]))

    def test_the_trap_never_advises_setting_a_flag_to_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            trap = self.ceilings(Path(tmp), {})["trap"]
            self.assertIn("only removing the variable disables it", trap)
            self.assertIn("Never advise setting it to 0", trap)

    def test_settings_env_wins_over_the_engines_own_environment(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {"env": {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "7"}})
            result = engine.concurrency_ceilings(
                root, process_env={"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "2"}
            )
            record = result["variables"]["CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"]
            self.assertEqual(record["value"], "7")
            self.assertEqual(record["source"], "settings.json env")


class TestOrphanAttribution(unittest.TestCase):
    """Finding 5: parent liveness, never age. Age alone convicted 12 working processes."""

    def records(self, now: float) -> list[dict]:
        day = 86400
        return [
            {"pid": 1, "ppid": 0, "name": "razer.exe", "started_epoch": now - 3 * day},
            {
                "pid": 2,
                "ppid": 1,
                "name": "conhost.exe",
                "started_epoch": now - 2 * day,
            },
            {
                "pid": 3,
                "ppid": 999,
                "name": "conhost.exe",
                "started_epoch": now - 2 * day,
            },
            {"pid": 4, "ppid": 1, "name": "conhost.exe", "started_epoch": now - 60},
        ]

    def test_a_top_level_application_is_not_an_orphan_candidate(self):
        """Sweeping every process would report a dead parent as a defect hundreds of times."""
        now = 1_700_000_000.0
        records = [
            {
                "pid": 20,
                "ppid": 999,
                "name": "ArmouryCrate.exe",
                "started_epoch": now - 5 * 86400,
            }
        ]
        result = engine.attribute_orphans(records, now)
        self.assertEqual(result["orphan_count"], 0)

    def test_a_parent_pid_of_zero_means_no_parent_recorded_not_a_dead_one(self):
        now = 1_700_000_000.0
        records = [
            {"pid": 21, "ppid": 0, "name": "node.exe", "started_epoch": now - 5 * 86400}
        ]
        self.assertEqual(engine.attribute_orphans(records, now)["orphan_count"], 0)

    def test_a_live_parent_means_the_child_is_not_an_orphan(self):
        now = 1_700_000_000.0
        result = engine.attribute_orphans(self.records(now), now)
        orphan_pids = {o["pid"] for o in result["orphans"]}
        self.assertNotIn(
            2, orphan_pids, "pid 2's parent is alive; killing it breaks live software"
        )
        self.assertEqual(result["live_parent_count"], 1)

    def test_only_a_dead_parent_makes_an_orphan(self):
        now = 1_700_000_000.0
        result = engine.attribute_orphans(self.records(now), now)
        self.assertEqual(result["orphan_count"], 1)
        self.assertEqual(result["orphans"][0]["pid"], 3)
        self.assertFalse(result["orphans"][0]["parent_alive"])

    def test_a_young_process_is_never_a_candidate_however_dead_its_parent(self):
        now = 1_700_000_000.0
        records = [
            {"pid": 5, "ppid": 998, "name": "bash.exe", "started_epoch": now - 60}
        ]
        self.assertEqual(engine.attribute_orphans(records, now)["orphan_count"], 0)

    def test_a_recycled_parent_pid_does_not_launder_an_orphan(self):
        now = 1_700_000_000.0
        records = [
            {"pid": 7, "ppid": 8, "name": "bash.exe", "started_epoch": now - 5 * 86400},
            {"pid": 8, "ppid": 1, "name": "unrelated.exe", "started_epoch": now - 60},
        ]
        result = engine.attribute_orphans(records, now)
        self.assertEqual(result["orphan_count"], 1)
        self.assertIn("recycled", result["orphans"][0]["reason"])

    def test_an_unreadable_parent_start_time_is_unknown_rather_than_a_verdict(self):
        now = 1_700_000_000.0
        records = [
            {"pid": 7, "ppid": 8, "name": "bash.exe", "started_epoch": now - 5 * 86400},
            {"pid": 8, "ppid": 1, "name": "protected.exe", "started_epoch": None},
        ]
        result = engine.attribute_orphans(records, now)
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(result["unknown_count"], 1)
        self.assertIsNone(result["unknown_sample"][0]["parent_alive"])


class TestDeadParentAnyAgeCensus(unittest.TestCase):
    """Dead-parent fan-out debris at any age. A census, not a kill list.

    Synthetic process tables only. The orphan verdict, its 24-hour floor, and its
    candidate set stay as they are.
    """

    NOW = 1_700_000_000.0

    def attribute(self, records: list[dict], now: float) -> dict:
        return engine.attribute_orphans(records, now, platform="win32")

    def test_a_sixty_second_tail_exe_with_an_absent_parent_is_census_not_an_orphan(
        self,
    ):
        now = self.NOW
        orphan = {
            "pid": 3,
            "ppid": 999,
            "name": "conhost.exe",
            "started_epoch": now - 2 * 86400,
        }
        tail = {
            "pid": 50,
            "ppid": 998,
            "name": "tail.exe",
            "started_epoch": now - 60,
        }
        before = self.attribute([orphan], now)
        result = self.attribute([orphan, tail], now)
        self.assertEqual(result["orphan_count"], before["orphan_count"])
        self.assertEqual(result["orphan_count"], 1)
        self.assertEqual(result["orphans"][0]["pid"], 3)
        rows = {row["name"]: row for row in result["dead_parent_any_age"]}
        self.assertEqual(rows["tail.exe"]["count"], 1)
        self.assertIn("conhost.exe", rows)
        self.assertIn("not a kill list", result["dead_parent_any_age_note"])

    def test_a_young_verdict_name_is_in_the_census_and_not_an_orphan(self):
        now = self.NOW
        records = [
            {"pid": 5, "ppid": 998, "name": "bash.exe", "started_epoch": now - 60}
        ]
        result = self.attribute(records, now)
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(
            result["dead_parent_any_age"],
            [
                {
                    "name": "bash.exe",
                    "count": 1,
                    "youngest_h": 0.0,
                    "oldest_h": 0.0,
                    "cpu_seconds": None,
                }
            ],
        )

    def test_a_name_outside_the_census_set_appears_in_neither(self):
        now = self.NOW
        records = [
            {
                "pid": 9,
                "ppid": 999,
                "name": "dotnet.exe",
                "started_epoch": now - 5 * 86400,
            },
            {"pid": 10, "ppid": 999, "name": "find.exe", "started_epoch": now - 60},
        ]
        result = self.attribute(records, now)
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(result["orphans"], [])
        self.assertEqual(result["dead_parent_any_age"], [])
        self.assertNotIn("dotnet.exe", engine.ORPHAN_CANDIDATE_NAMES)
        self.assertNotIn("find", engine.DEAD_PARENT_CENSUS_EXTRA_NAMES)
        self.assertNotIn("find.exe", engine.DEAD_PARENT_CENSUS_EXTRA_NAMES)
        self.assertNotIn("find.exe", engine.ORPHAN_CANDIDATE_NAMES)

    def test_a_recycled_parent_pid_is_counted_and_an_unreadable_start_is_not(self):
        now = self.NOW
        records = [
            {"pid": 11, "ppid": 12, "name": "grep.exe", "started_epoch": now - 3600},
            {"pid": 12, "ppid": 1, "name": "unrelated.exe", "started_epoch": now - 10},
            {"pid": 13, "ppid": 14, "name": "cat.exe", "started_epoch": now - 3600},
            {"pid": 14, "ppid": 1, "name": "protected.exe", "started_epoch": None},
        ]
        result = self.attribute(records, now)
        rows = {row["name"]: row for row in result["dead_parent_any_age"]}
        self.assertEqual(rows["grep.exe"]["count"], 1)
        self.assertNotIn("cat.exe", rows)
        self.assertEqual(result["dead_parent_any_age_unknown_count"], 1)
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(result["unknown_count"], 0)
        self.assertEqual(result["unknown_sample"], [])

    def test_census_only_unknowns_stay_out_of_the_verdict_unknowns(self):
        now = self.NOW
        records = [
            {"pid": 20, "ppid": 1, "name": "protected.exe", "started_epoch": None},
            {
                "pid": 21,
                "ppid": 20,
                "name": "bash.exe",
                "started_epoch": now - 2 * 86400,
            },
            {"pid": 22, "ppid": 20, "name": "bash.exe", "started_epoch": now - 60},
            {"pid": 23, "ppid": 20, "name": "tail.exe", "started_epoch": now - 60},
        ]
        result = self.attribute(records, now)
        expected = [
            {
                "name": "bash.exe",
                "pid": 21,
                "ppid": 20,
                "age_hours": 48.0,
                "parent_alive": None,
                "reason": "parent start time unreadable; PID reuse cannot be excluded",
            }
        ]
        self.assertEqual(result["unknown_count"], 1)
        self.assertEqual(result["unknown_sample"], expected)
        self.assertEqual(result["dead_parent_any_age_unknown_count"], 3)
        self.assertEqual(result["dead_parent_any_age"], [])
        verdict_only = engine.attribute_orphans(records, now, platform="linux")
        self.assertIsNone(verdict_only["dead_parent_any_age_unknown_count"])
        for key in (
            "unknown_count",
            "unknown_sample",
            "orphan_count",
            "live_parent_count",
        ):
            self.assertEqual(result[key], verdict_only[key], key)

    def test_more_than_twenty_of_one_name_are_counted_before_any_truncation(self):
        now = self.NOW
        records = [
            {
                "pid": 1000,
                "ppid": 9,
                "name": "tail.exe",
                "started_epoch": now - 30 * 3600,
            }
        ]
        records += [
            {
                "pid": 1000 + i,
                "ppid": 9,
                "name": "tail.exe",
                "started_epoch": now - 60,
            }
            for i in range(1, 20)
        ]
        records.append(
            {
                "pid": 1020,
                "ppid": 9,
                "name": "tail.exe",
                "started_epoch": now - 2 * 3600,
            }
        )
        result = self.attribute(records, now)
        self.assertEqual(len(records), 21)
        self.assertEqual(len(result["dead_parent_any_age"]), 1)
        row = result["dead_parent_any_age"][0]
        self.assertEqual(row["name"], "tail.exe")
        self.assertEqual(row["count"], 21)
        self.assertGreater(row["count"], 20)
        self.assertEqual(row["youngest_h"], 0.0)
        self.assertEqual(row["oldest_h"], 30.0)
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(result["orphans"], [])

    def test_coreutils_names_stay_out_of_the_verdict_set(self):
        self.assertEqual(engine.ORPHAN_MIN_AGE_HOURS, 24.0)
        self.assertEqual(len(engine.ORPHAN_CANDIDATE_NAMES), 18)
        extras = {"tail.exe", "grep.exe", "sleep.exe", "cat.exe", "rm.exe", "du.exe"}
        self.assertEqual(extras, engine.DEAD_PARENT_CENSUS_EXTRA_NAMES)
        self.assertTrue(extras.isdisjoint(engine.ORPHAN_CANDIDATE_NAMES))
        result = self.attribute([], self.NOW)
        self.assertIn("platform-agnostic", result["candidate_names_note"])
        self.assertIn("inert on POSIX", result["candidate_names_note"])
        self.assertIn("WSL", result["candidate_names_note"])
        for name in extras:
            self.assertNotIn(name, result["candidate_names"])
        tail = self.attribute(
            [{"pid": 1, "ppid": 9, "name": "tail.exe", "started_epoch": self.NOW - 60}],
            self.NOW,
        )
        self.assertEqual(tail["orphan_count"], 0)
        self.assertEqual(tail["dead_parent_any_age"][0]["name"], "tail.exe")
        self.assertEqual(tail["dead_parent_any_age"][0]["count"], 1)

    def test_a_process_inside_the_teardown_guard_is_absent(self):
        now = self.NOW
        records = [
            {"pid": 1, "ppid": 9, "name": "tail.exe", "started_epoch": now - 5.0},
            {"pid": 2, "ppid": 9, "name": "grep.exe", "started_epoch": now - 4.0},
            {"pid": 3, "ppid": 9, "name": "sleep.exe", "started_epoch": now - 6.0},
        ]
        result = self.attribute(records, now)
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(result["unknown_count"], 0)
        self.assertEqual(
            result["dead_parent_any_age"],
            [
                {
                    "name": "sleep.exe",
                    "count": 1,
                    "youngest_h": 0.0,
                    "oldest_h": 0.0,
                    "cpu_seconds": None,
                }
            ],
        )

    def test_a_live_parent_keeps_a_census_name_out_of_the_census(self):
        now = self.NOW
        records = [
            {"pid": 1, "ppid": 0, "name": "bash.exe", "started_epoch": now - 86400},
            {"pid": 2, "ppid": 1, "name": "tail.exe", "started_epoch": now - 3600},
        ]
        result = self.attribute(records, now)
        self.assertEqual(result["dead_parent_any_age"], [])
        self.assertEqual(result["orphan_count"], 0)
        self.assertEqual(result["live_parent_count"], 0)

    def test_the_engine_never_kills_or_signals_a_process(self):
        source = Path(engine.__file__).read_text(encoding="utf-8")
        for token in (
            "os.kill",
            "os.killpg",
            "signal.SIG",
            "taskkill",
            "TerminateProcess",
        ):
            self.assertNotIn(token, source)
        result = self.attribute([], self.NOW)
        self.assertIn("never kills", result["note"])
        self.assertIn("not a kill list", result["dead_parent_any_age_note"])


class TestDeadParentByCpu(unittest.TestCase):
    """Every dead-parent process, any name, ranked by CPU seconds. Not a kill list."""

    NOW = 1_700_000_000.0

    def attribute(self, records: list[dict], platform: str = "win32") -> dict:
        return engine.attribute_orphans(records, self.NOW, platform=platform)

    def proc(self, pid: int, name: str, age: float | None, cpu: float | None) -> dict:
        started = None if age is None else self.NOW - age
        return {
            "pid": pid,
            "ppid": 999,
            "name": name,
            "started_epoch": started,
            "cpu_seconds": cpu,
        }

    def table(self) -> list[dict]:
        now = self.NOW
        return [
            {
                "pid": 40,
                "ppid": 900,
                "name": "rm.exe",
                "started_epoch": now - 60_000,
                "cpu_seconds": 30_000.0,
            },
            {
                "pid": 41,
                "ppid": 901,
                "name": "dotnet.exe",
                "started_epoch": now - 5 * 86400,
                "cpu_seconds": 1.0,
            },
            {
                "pid": 42,
                "ppid": 902,
                "name": "du.exe",
                "started_epoch": now - 7_200,
                "cpu_seconds": 3_600.0,
            },
            {
                "pid": 43,
                "ppid": 0,
                "name": "code.exe",
                "started_epoch": now - 86400,
                "cpu_seconds": 90_000.0,
            },
            {
                "pid": 44,
                "ppid": 43,
                "name": "busy.exe",
                "started_epoch": now - 3600,
                "cpu_seconds": 80_000.0,
            },
        ]

    def test_a_cpu_heavy_dead_parent_rm_ranks_first_over_an_idle_dotnet(self):
        ranked = self.attribute(self.table())["dead_parent_by_cpu"]
        names = [row["name"] for row in ranked]
        self.assertEqual(names, ["rm.exe", "du.exe", "dotnet.exe"])
        self.assertEqual(
            ranked[0],
            {
                "name": "rm.exe",
                "pid": 40,
                "age_h": 16.7,
                "cpu_seconds": 30_000.0,
                "cpu_share": 0.5,
            },
        )

    def test_the_idle_dotnet_stays_out_of_the_verdict_and_the_census(self):
        result = self.attribute(self.table())
        self.assertNotIn(41, {row["pid"] for row in result["orphans"]})
        self.assertNotIn(
            "dotnet.exe", {row["name"] for row in result["dead_parent_any_age"]}
        )

    def test_dead_parent_rm_and_du_are_counted_in_the_census_with_cpu(self):
        census = self.attribute(self.table())["dead_parent_any_age"]
        rows = {row["name"]: row for row in census}
        self.assertEqual(rows["rm.exe"]["count"], 1)
        self.assertEqual(rows["rm.exe"]["cpu_seconds"], 30_000.0)
        self.assertEqual(rows["du.exe"]["count"], 1)
        self.assertEqual(rows["du.exe"]["cpu_seconds"], 3_600.0)

    def test_census_cpu_sums_per_name_and_an_unreadable_member_makes_it_unknown(self):
        records = [
            self.proc(1, "rm.exe", 60, 2.0),
            self.proc(2, "rm.exe", 60, 3.5),
            self.proc(3, "du.exe", 60, 4.0),
            self.proc(4, "du.exe", 60, None),
        ]
        census = self.attribute(records)["dead_parent_any_age"]
        rows = {row["name"]: row for row in census}
        self.assertEqual(rows["rm.exe"]["cpu_seconds"], 5.5)
        self.assertIsNone(rows["du.exe"]["cpu_seconds"])

    def test_a_live_parent_process_never_appears_in_the_ranking(self):
        ranked = self.attribute(self.table())["dead_parent_by_cpu"]
        pids = {row["pid"] for row in ranked}
        self.assertNotIn(43, pids)
        self.assertNotIn(44, pids)

    def test_unreadable_cpu_ranks_last_as_unknown_not_zero(self):
        records = [self.proc(1, "a.exe", 60, None), self.proc(2, "b.exe", 60, 0.0)]
        ranked = self.attribute(records)["dead_parent_by_cpu"]
        self.assertEqual([row["pid"] for row in ranked], [2, 1])
        self.assertIsNone(ranked[1]["cpu_seconds"])
        self.assertIsNone(ranked[1]["cpu_share"])

    def test_teardown_guard_and_unreadable_start_keep_a_process_out(self):
        no_parent = self.proc(3, "c.exe", 60, 9.0)
        no_parent["ppid"] = 0
        records = [
            self.proc(1, "a.exe", 5.0, 4.0),
            self.proc(2, "b.exe", None, 9.0),
            no_parent,
        ]
        self.assertEqual(self.attribute(records)["dead_parent_by_cpu"], [])

    def test_the_ranking_keeps_the_top_ten(self):
        records = [self.proc(i, f"p{i}.exe", 3600, float(i)) for i in range(1, 13)]
        ranked = self.attribute(records)["dead_parent_by_cpu"]
        pids = [row["pid"] for row in ranked]
        self.assertEqual(pids, [12, 11, 10, 9, 8, 7, 6, 5, 4, 3])

    def test_on_a_posix_table_the_ranking_is_not_measured(self):
        result = self.attribute(self.table(), platform="linux")
        self.assertIsNone(result["dead_parent_by_cpu"])
        self.assertIn("not measured", result["dead_parent_by_cpu_note"])
        windows = self.attribute(self.table())
        self.assertIn("not a kill list", windows["dead_parent_by_cpu_note"])
        self.assertEqual(self.attribute([])["dead_parent_by_cpu"], [])

    @unittest.skipUnless(
        sys.platform == "win32", "reads the live Windows process table"
    )
    def test_the_windows_table_reads_this_process_cpu_time(self):
        floor = time.process_time()
        records, error = engine.process_table()
        self.assertIsNone(error)
        mine = next(r for r in records if r["pid"] == os.getpid())
        self.assertIsNotNone(mine["cpu_seconds"])
        self.assertGreaterEqual(mine["cpu_seconds"] + 0.05, floor)


class TestDeadParentCensusNeedsCreatorParentPids(unittest.TestCase):
    """POSIX reparents an orphan, so its ppid names a live adopter, never the dead creator.

    A census over that table would read zero debris on every Linux, macOS, and WSL host.
    It is reported as not measured there instead of as an empty census.
    """

    NOW = 1_700_000_000.0

    def adopted_table(self, init_name: str) -> list[dict]:
        now = self.NOW
        return [
            {"pid": 1, "ppid": 0, "name": init_name, "started_epoch": now - 9e5},
            {"pid": 700, "ppid": 1, "name": "systemd", "started_epoch": now - 8e5},
            {"pid": 501, "ppid": 1, "name": "tail", "started_epoch": now - 3600},
            {"pid": 502, "ppid": 700, "name": "sleep", "started_epoch": now - 3600},
            {"pid": 503, "ppid": 4242, "name": "grep", "started_epoch": now - 60},
            {"pid": 504, "ppid": 4243, "name": "bash", "started_epoch": now - 60},
        ]

    def test_a_posix_table_reports_the_census_as_not_measured(self):
        for platform, init_name in (
            ("linux", "systemd"),
            ("darwin", "launchd"),
        ):
            with self.subTest(platform=platform):
                result = engine.attribute_orphans(
                    self.adopted_table(init_name), self.NOW, platform=platform
                )
                self.assertIsNone(result["dead_parent_any_age"])
                self.assertIsNone(result["dead_parent_any_age_unknown_count"])
                note = result["dead_parent_any_age_note"]
                self.assertIn("not measured", note)
                self.assertIn("subreaper", note)
                self.assertEqual(result["unknown_count"], 0)
                self.assertEqual(result["orphan_count"], 0)

    def test_off_windows_the_verdict_says_it_cannot_see_an_adopted_orphan(self):
        def with_adopted_shell(init_name: str) -> list[dict]:
            return [
                *self.adopted_table(init_name),
                {
                    "pid": 505,
                    "ppid": 1,
                    "name": "bash",
                    "started_epoch": self.NOW - 2 * 86400,
                },
            ]

        for platform, init_name in (
            ("linux", "systemd"),
            ("darwin", "launchd"),
        ):
            with self.subTest(platform=platform):
                records = with_adopted_shell(init_name)
                result = engine.attribute_orphans(records, self.NOW, platform=platform)
                self.assertEqual(result["orphan_count"], 0)
                self.assertEqual(result["orphans"], [])
                adopted = {row["pid"]: row for row in result["live_parent_sample"]}
                self.assertIn(505, adopted)
                self.assertIs(adopted[505]["parent_alive"], True)
                self.assertEqual(adopted[505]["parent_name"], init_name)
                self.assertIn("subreaper", result["orphans_note"])
                self.assertIn("not a kill candidate", result["orphans_note"])
                windows = engine.attribute_orphans(records, self.NOW, platform="win32")
                for key in (
                    "orphans",
                    "orphan_count",
                    "live_parent_count",
                    "live_parent_sample",
                ):
                    self.assertEqual(windows[key], result[key], key)
                self.assertIsNone(windows["orphans_note"])

    def test_the_live_census_reads_the_host_platform(self):
        with mock.patch.object(engine.sys, "platform", "linux"):
            census = engine.process_census(self.adopted_table("systemd"))
        self.assertIsNone(census["orphan_attribution"]["dead_parent_any_age"])
        self.assertIn("subreaper", census["orphan_attribution"]["orphans_note"])
        with mock.patch.object(engine.sys, "platform", "win32"):
            census = engine.process_census(
                [
                    {
                        "pid": 50,
                        "ppid": 998,
                        "name": "tail.exe",
                        "started_epoch": engine.utc_now().timestamp() - 60,
                    }
                ]
            )
        self.assertEqual(
            census["orphan_attribution"]["dead_parent_any_age"][0]["name"], "tail.exe"
        )
        self.assertIsNone(census["orphan_attribution"]["orphans_note"])


class TestPopulationTrend(unittest.TestCase):
    """Churn and accumulation look identical in one sample and mean opposite things.

    Every verdict case pins `platform`, because the fixtures carry synthetic pids and an
    unpinned run on a Linux host would classify them against that host's real `/proc`.
    """

    def test_a_rising_count_with_nothing_exiting_is_accumulation(self):
        first = [{"pid": 1, "name": "conhost.exe"}, {"pid": 2, "name": "conhost.exe"}]
        second = [*first, {"pid": 3, "name": "conhost.exe"}]
        result = engine.population_trend(
            first, second, 3.0, engine.KernelFilterOptions(platform="darwin")
        )
        row = result["most_active"][0]
        self.assertEqual(row["verdict"], "accumulating")
        self.assertEqual(row["exited"], 0)

    def test_a_flat_count_with_replaced_pids_is_churn(self):
        first = [{"pid": 1, "name": "bash.exe"}, {"pid": 2, "name": "bash.exe"}]
        second = [{"pid": 3, "name": "bash.exe"}, {"pid": 4, "name": "bash.exe"}]
        result = engine.population_trend(
            first, second, 3.0, engine.KernelFilterOptions(platform="darwin")
        )
        row = result["most_active"][0]
        self.assertEqual(row["verdict"], "churn")
        self.assertEqual(row["delta"], 0)
        self.assertEqual(row["exited"], 2)
        self.assertEqual(row["started"], 2)

    def test_an_unchanged_population_is_steady(self):
        sample = [{"pid": 1, "name": "node.exe"}]
        result = engine.population_trend(
            sample, sample, 3.0, engine.KernelFilterOptions(platform="darwin")
        )
        self.assertEqual(result["most_active"][0]["verdict"], "steady")

    def test_a_name_absent_from_the_first_sample_appeared_rather_than_accumulated(self):
        """One arrival of a name nothing was running seconds ago is not a leak."""
        first = [{"pid": 1, "name": "bash"}]
        second = [*first, {"pid": 9, "name": "kworker/u64:3"}]
        rows = engine.population_trend(
            first, second, 3.0, engine.KernelFilterOptions(platform="darwin")
        )["most_active"]
        arrived = next(r for r in rows if r["name"] == "kworker/u64:3")
        self.assertEqual(arrived["count_first"], 0)
        self.assertEqual(arrived["verdict"], "appeared")

    def test_accumulation_still_requires_a_nonzero_first_sample(self):
        first = [{"pid": 1, "name": "conhost.exe"}, {"pid": 2, "name": "conhost.exe"}]
        second = [*first, {"pid": 3, "name": "conhost.exe"}]
        row = engine.population_trend(
            first, second, 3.0, engine.KernelFilterOptions(platform="darwin")
        )["most_active"][0]
        self.assertEqual(row["verdict"], "accumulating")
        self.assertGreater(row["count_first"], 0)

    def test_the_note_explains_the_appeared_verdict(self):
        note = engine.population_trend(
            [], [], 3.0, engine.KernelFilterOptions(platform="darwin")
        )["note"]
        self.assertIn("appeared", note)


class TestKernelThreadExclusion(unittest.TestCase):
    """`ps -e` lists the kernel's own threads, and a kworker renames its comm across queues,
    so the same worker reads as a new name arriving every few seconds."""

    def samples(self):
        first = [{"pid": 10, "name": "node"}]
        second = [
            *first,
            {"pid": 101, "name": "kworker/0:2"},
            {"pid": 102, "name": "kworker/0:2"},
        ]
        return first, second

    def test_a_row_whose_every_process_is_a_kernel_thread_is_dropped(self):
        first, second = self.samples()
        result = engine.population_trend(
            first,
            second,
            3.0,
            engine.KernelFilterOptions(
                platform="linux",
                classify=lambda pid, _proc_root=None: pid >= 100,
            ),
        )
        self.assertNotIn("kworker/0:2", [r["name"] for r in result["most_active"]])
        self.assertEqual(result["kernel_threads_excluded"], 1)
        self.assertEqual(result["kernel_thread_reads"], 3)

    def test_a_user_space_row_survives_classification(self):
        first, second = self.samples()
        result = engine.population_trend(
            first,
            second,
            3.0,
            engine.KernelFilterOptions(
                platform="linux",
                classify=lambda _pid, _proc_root=None: False,
            ),
        )
        self.assertIn("node", [r["name"] for r in result["most_active"]])
        self.assertEqual(result["kernel_threads_excluded"], 0)

    def test_an_unclassifiable_process_keeps_its_row(self):
        """Under-exclusion is an investigable false alarm; over-exclusion hides a real leak."""
        first, second = self.samples()
        result = engine.population_trend(
            first,
            second,
            3.0,
            engine.KernelFilterOptions(
                platform="linux",
                classify=lambda pid, _proc_root=None: True if pid == 101 else None,
            ),
        )
        self.assertIn("kworker/0:2", [r["name"] for r in result["most_active"]])
        self.assertEqual(result["kernel_threads_excluded"], 0)

    def test_the_read_cap_bounds_the_per_pid_reads(self):
        rows = [{"name": "kworker/0:2"}, {"name": "kworker/1:0"}]
        pids = {"kworker/0:2": {1, 2, 3}, "kworker/1:0": {4, 5}}
        seen: list[int] = []

        def classify(pid, _proc_root=None):
            seen.append(pid)
            return True

        result = engine.exclude_kernel_threads(
            rows,
            pids,
            engine.KernelFilterOptions(
                platform="linux", classify=classify, classify_cap=2
            ),
        )
        self.assertEqual(len(seen), 2)
        self.assertEqual(result["reads"], 2)

    def test_a_row_the_cap_leaves_unclassified_is_kept(self):
        rows = [{"name": "kworker/0:2"}, {"name": "kworker/1:0"}]
        pids = {"kworker/0:2": {1, 2}, "kworker/1:0": {4}}
        result = engine.exclude_kernel_threads(
            rows,
            pids,
            engine.KernelFilterOptions(
                platform="linux",
                classify=lambda _pid, _proc_root=None: True,
                classify_cap=2,
            ),
        )
        self.assertEqual([r["name"] for r in result["rows"]], ["kworker/1:0"])
        self.assertEqual(result["excluded"], 1)

    def test_a_row_partially_examined_at_the_cap_is_kept(self):
        """The cap cutting a row mid-way must never convict it on the examined prefix."""
        rows = [{"name": "kworker/0:2"}]
        pids = {"kworker/0:2": {1, 2, 3}}
        result = engine.exclude_kernel_threads(
            rows,
            pids,
            engine.KernelFilterOptions(
                platform="linux",
                classify=lambda _pid, _proc_root=None: True,
                classify_cap=2,
            ),
        )
        self.assertEqual([r["name"] for r in result["rows"]], ["kworker/0:2"])
        self.assertEqual(result["excluded"], 0)
        self.assertEqual(result["reads"], 2)

    def test_kernel_rows_at_the_top_do_not_crowd_out_user_rows(self):
        """Ranked rows are walked until `keep` non-kernel rows survive."""
        kernel = [{"name": f"kworker/{i}:0"} for i in range(3)]
        user = [{"name": f"user-{i}"} for i in range(11)]
        pids = {row["name"]: {index} for index, row in enumerate(kernel + user)}
        result = engine.exclude_kernel_threads(
            kernel + user,
            pids,
            engine.KernelFilterOptions(
                platform="linux",
                classify=lambda pid, _proc_root=None: pid < 3,
                classify_cap=50,
                keep=10,
            ),
        )
        self.assertEqual(
            [r["name"] for r in result["rows"]], [r["name"] for r in user[:10]]
        )
        self.assertEqual(result["excluded"], 3)
        self.assertEqual(result["reads"], 13)

    def test_off_linux_the_shortlist_is_still_capped(self):
        rows = [{"name": f"proc-{i}"} for i in range(12)]
        result = engine.exclude_kernel_threads(
            rows, {}, engine.KernelFilterOptions(platform="win32", keep=10)
        )
        self.assertEqual(len(result["rows"]), 10)

    def test_off_linux_the_exclusion_is_null_with_a_reason_rather_than_zero(self):
        result = engine.population_trend(
            [], [], 3.0, engine.KernelFilterOptions(platform="win32")
        )
        self.assertIsNone(result["kernel_threads_excluded"])
        self.assertIn("Linux-only", result["kernel_thread_note"])
        self.assertEqual(result["kernel_thread_read_cap"], engine.KTHREAD_CLASSIFY_CAP)


class TestProcReadAllowlist(unittest.TestCase):
    """The second allowlist is enforced in code, like the JSON one, so the SKILL.md prose
    and the reader cannot drift apart."""

    def test_the_proc_allowlist_names_only_kernel_generated_text(self):
        self.assertEqual(set(engine.PROC_TEXT_READS), {"status", "stat"})

    def test_cmdline_is_absent_because_it_is_process_supplied_text(self):
        self.assertNotIn("cmdline", engine.PROC_TEXT_READS)

    def test_reading_a_non_allowlisted_proc_file_raises(self):
        with tempfile.TemporaryDirectory() as tmp:
            proc = Path(tmp) / "1"
            proc.mkdir()
            (proc / "cmdline").write_text("x", encoding="utf-8")
            with self.assertRaises(AssertionError):
                engine.read_proc_text(1, "cmdline", Path(tmp))


class TestIsKernelThread(unittest.TestCase):
    """PF_KTHREAD is the kernel's own predicate. Neither ppid 2 nor an empty cmdline is one:
    the kernel reparents user-space helpers onto kthreadd, and a process can rewrite its own
    cmdline."""

    def proc(
        self, tmp: Path, pid: int, status: str | None = None, stat: str | None = None
    ):
        entry = tmp / str(pid)
        entry.mkdir(parents=True, exist_ok=True)
        if status is not None:
            (entry / "status").write_text(status, encoding="utf-8")
        if stat is not None:
            (entry / "stat").write_text(stat, encoding="utf-8")
        return entry

    def test_the_status_kthread_line_is_authoritative_when_present(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.proc(root, 2, status="Name:\tkthreadd\nKthread:\t1\n")
            self.assertIs(engine.is_kernel_thread(2, root), True)

    def test_a_zero_kthread_line_is_a_user_process(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.proc(root, 1, status="Name:\tsystemd\nKthread:\t0\n")
            self.assertIs(engine.is_kernel_thread(1, root), False)

    def test_a_status_without_the_line_falls_back_to_the_stat_flags_word(self):
        """Field 2 of stat is parenthesized and may hold spaces and `)`, so the split runs
        from the LAST `)`; indexing from the first reads the wrong field entirely."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            flags = engine.PF_KTHREAD | 0x40
            self.proc(
                root,
                7,
                status="Name:\tweird\nState:\tS\n",
                stat=f"7 (weird ) name) S 2 0 0 0 -1 {flags} 0 0 0 0 0 0\n",
            )
            self.assertIs(engine.is_kernel_thread(7, root), True)

    def test_the_stat_fallback_reports_a_user_process_when_the_bit_is_clear(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            flags = 0x400100
            self.assertFalse(flags & engine.PF_KTHREAD)
            self.proc(
                root,
                8,
                status="Name:\t(sh)\n",
                stat=f"8 ((sh) run) S 1 0 0 0 -1 {flags} 0 0 0 0 0 0\n",
            )
            self.assertIs(engine.is_kernel_thread(8, root), False)

    def test_an_unparsable_stat_classifies_as_user_space_rather_than_guessing(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.proc(root, 9, status="Name:\tx\n", stat="9 (x) S not-a-number\n")
            self.assertIsNone(engine.is_kernel_thread(9, root))

    def test_a_process_that_vanished_mid_read_classifies_as_unknown(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertIsNone(engine.is_kernel_thread(4242, Path(tmp)))


class TestCliProbeProvenance(unittest.TestCase):
    """A version with no probed path is unfalsifiable: it cannot be checked against the binary
    the operator's own shell runs."""

    def test_the_native_versions_tree_is_the_documented_native_layout(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            versions = home / ".local" / "share" / "claude" / "versions" / "2.1.211"
            versions.mkdir(parents=True)
            binary = versions / "claude"
            binary.write_text("", encoding="utf-8")
            self.assertEqual(
                engine.cli_layout(str(binary), str(binary), home), "documented-native"
            )

    def test_the_native_launcher_path_is_native_even_before_resolution(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            launcher = home / ".local" / "bin" / "claude"
            self.assertEqual(
                engine.cli_layout(str(launcher), "/elsewhere/claude", home),
                "documented-native",
            )

    def test_the_legacy_local_npm_tree_is_named_as_such(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            legacy = home / ".claude" / "local" / "node_modules" / ".bin"
            legacy.mkdir(parents=True)
            binary = legacy / "claude"
            binary.write_text("", encoding="utf-8")
            self.assertEqual(
                engine.cli_layout(str(binary), str(binary), home), "legacy-local-npm"
            )

    def test_an_unrecognized_path_is_unclassified_not_unsupported(
        self,
    ):
        """Homebrew, WinGet, apt and direct-download installs are supported and land anywhere."""
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            self.assertEqual(
                engine.cli_layout(
                    "/usr/local/bin/claude", "/usr/local/bin/claude", home
                ),
                "unclassified",
            )
            block = engine.cli_probe_provenance(
                "/usr/local/bin/claude", home=home, cwd=home, path_value=""
            )
            self.assertEqual(block["layout"], "unclassified")
            self.assertIn("native installer", block["layout_note"])

    def test_a_binary_inside_the_containment_base_is_reported_as_project_local(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "repo"
            (project / "bin").mkdir(parents=True)
            binary = project / "bin" / "claude"
            binary.write_text("", encoding="utf-8")
            block = engine.cli_probe_provenance(
                str(binary), project_dir=project, home=Path(tmp) / "home", path_value=""
            )
            self.assertIn(
                "cli-probe-project-local", [f["finding"] for f in block["findings"]]
            )
            self.assertEqual(block["containment_base_source"], "project-dir")
            self.assertEqual(block["containment_base"], str(project))

    def test_a_node_modules_segment_is_project_local_wherever_it_sits(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            block = engine.cli_probe_provenance(
                "/opt/tool/node_modules/.bin/claude",
                project_dir=Path(tmp) / "elsewhere",
                home=home,
                path_value="",
            )
            self.assertIn(
                "cli-probe-project-local", [f["finding"] for f in block["findings"]]
            )

    def test_without_a_project_dir_the_containment_base_is_cwd_and_says_so(self):
        with tempfile.TemporaryDirectory() as tmp:
            block = engine.cli_probe_provenance(
                "/usr/local/bin/claude", home=Path(tmp), cwd=Path(tmp), path_value=""
            )
            self.assertEqual(block["containment_base_source"], "cwd")
            self.assertEqual(block["containment_base"], tmp)

    def test_more_than_one_claude_on_path_is_a_finding_with_the_doctor_route(self):
        with tempfile.TemporaryDirectory() as tmp:
            first, second = Path(tmp) / "a", Path(tmp) / "b"
            for entry, name in ((first, "claude"), (second, "claude.exe")):
                entry.mkdir()
                (entry / name).write_text("", encoding="utf-8")
            block = engine.cli_probe_provenance(
                str(first / "claude"),
                project_dir=Path(tmp) / "elsewhere",
                home=Path(tmp) / "home",
                path_value=os.pathsep.join([str(first), str(second)]),
            )
            multiple = [
                f for f in block["findings"] if f["finding"] == "cli-multiple-on-path"
            ]
            self.assertEqual(len(multiple), 1)
            self.assertEqual(multiple[0]["route"], engine.DOCTOR_ROUTE)
            self.assertEqual(len(block["on_path"]), 2)

    def test_a_single_install_on_path_raises_no_multiple_finding(self):
        with tempfile.TemporaryDirectory() as tmp:
            only = Path(tmp) / "a"
            only.mkdir()
            (only / "claude").write_text("", encoding="utf-8")
            block = engine.cli_probe_provenance(
                str(only / "claude"),
                project_dir=Path(tmp) / "elsewhere",
                home=Path(tmp) / "home",
                path_value=str(only),
            )
            self.assertNotIn(
                "cli-multiple-on-path", [f["finding"] for f in block["findings"]]
            )

    def test_the_block_states_whose_path_was_searched(self):
        with tempfile.TemporaryDirectory() as tmp:
            block = engine.cli_probe_provenance(
                "/usr/local/bin/claude", home=Path(tmp), cwd=Path(tmp), path_value=""
            )
            self.assertIn("engine process PATH", block["path_searched"])
            self.assertEqual(block["exe"], block["probe_path"])


class TestOperatorContext(unittest.TestCase):
    """The engine sees the machine, never the intent. An absent paragraph is a reportable
    fact, not a clean bill of health."""

    def test_no_notes_reads_absent_with_an_empty_list(self):
        block = engine.operator_context(None)
        self.assertEqual(block["status"], "absent")
        self.assertEqual(block["notes"], [])
        self.assertEqual(block["source"], "unspecified")

    def test_repeated_notes_are_kept_in_order(self):
        block = engine.operator_context(
            ["typing lagged", "four terminals open"], "operator"
        )
        self.assertEqual(block["status"], "present")
        self.assertEqual(block["notes"], ["typing lagged", "four terminals open"])
        self.assertEqual(block["source"], "operator")

    def test_the_declared_source_is_recorded_as_unverifiable(self):
        block = engine.operator_context(["a note"], "assistant")
        self.assertEqual(block["source"], "assistant")
        self.assertIn("cannot verify origin", block["note"])

    def test_the_flag_is_repeatable_and_defaults_to_no_notes(self):
        """`default=None` rather than `default=[]`: a list default is PREPENDED to appends."""
        parser = engine.build_parser()
        self.assertIsNone(parser.parse_args([]).note)
        self.assertEqual(
            parser.parse_args(["--note", "a", "--note", "b"]).note, ["a", "b"]
        )

    def test_the_note_source_choices_are_closed(self):
        parser = engine.build_parser()
        self.assertEqual(parser.parse_args([]).note_source, "unspecified")
        self.assertEqual(
            parser.parse_args(["--note-source", "operator"]).note_source, "operator"
        )
        with (
            self.assertRaises(SystemExit),
            mock.patch.object(sys, "stderr", io.StringIO()),
        ):
            parser.parse_args(["--note-source", "anonymous"])


class TestOrphanCandidateNames(unittest.TestCase):
    def test_the_platform_agnostic_set_carries_its_own_note(self):
        result = engine.attribute_orphans([], 1_700_000_000.0)
        self.assertIn("platform-agnostic", result["candidate_names_note"])
        self.assertIn("WSL", result["candidate_names_note"])

    def test_the_candidate_set_is_unchanged(self):
        self.assertIn("bash.exe", engine.ORPHAN_CANDIDATE_NAMES)
        self.assertIn("bash", engine.ORPHAN_CANDIDATE_NAMES)
        self.assertEqual(len(engine.ORPHAN_CANDIDATE_NAMES), 18)


class TestSpawnCostSummary(unittest.TestCase):
    """Finding 1: the floor moves with load, so no number ships without its load label."""

    def test_every_summary_carries_the_concurrent_load_at_sample_time(self):
        result = engine.summarize_spawn_samples([120.0, 130.0, 125.0], 0, 412)
        self.assertEqual(result["concurrent_processes_at_sample"], 412)
        self.assertEqual(result["state_label"], "as-sampled")

    def test_a_fast_machine_with_a_wide_ratio_is_not_called_bimodal(self):
        """A cold first spawn against warm ones clears 3x while every sample is still fast."""
        result = engine.summarize_spawn_samples([18.0, 120.0, 140.0], 0, 300)
        self.assertGreaterEqual(result["spread_ratio"], engine.BIMODAL_SPREAD_RATIO)
        self.assertNotIn("bimodal-spawn-latency", result["findings"])

    def test_the_storm_signature_is_a_wide_spread_whose_slow_mode_is_slow(self):
        result = engine.summarize_spawn_samples([180.0, 210.0, 1150.0, 1180.0], 0, 900)
        self.assertIn("bimodal-spawn-latency", result["findings"])

    def test_a_raised_floor_is_reported_even_without_a_wide_spread(self):
        result = engine.summarize_spawn_samples([1100.0, 1150.0, 1180.0], 0, 900)
        self.assertIn("slow-spawn-floor", result["findings"])
        self.assertNotIn("bimodal-spawn-latency", result["findings"])

    def test_a_timeout_is_recorded_as_a_finding_rather_than_dropped(self):
        result = engine.summarize_spawn_samples([20000.0], 1, 1200)
        self.assertEqual(result["timeouts"], 1)
        self.assertIn("spawn-probe-timed-out", result["findings"])

    def test_no_samples_is_stated_rather_than_silently_empty(self):
        result = engine.summarize_spawn_samples([], 0, None)
        self.assertIn("no-spawn-samples-captured", result["findings"])
        self.assertNotIn("min_ms", result)


class TestStatuslineIsReportedNeverRendered(unittest.TestCase):
    def test_the_configured_statusline_is_reported_with_its_refresh_interval(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(
                root,
                {
                    "statusLine": {
                        "type": "command",
                        "command": "bash s.sh",
                        "refreshInterval": 2,
                    }
                },
            )
            result = engine.statusline_config(root)
            self.assertTrue(result["configured"])
            self.assertEqual(result["refresh_interval_seconds"], 2)
            self.assertIn("Not executed by this engine", result["note"])

    def test_refresh_interval_units_are_stated_because_seconds_versus_ms_inverts_the_reading(
        self,
    ):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {"statusLine": {"command": "x"}})
            self.assertIn("SECONDS", engine.statusline_config(root)["note"])

    def test_the_statusline_names_a_second_shell_because_it_has_no_exec_form(self):
        """statusline.md documents a command string run in a shell, and nothing else."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(
                root, {"statusLine": {"type": "command", "command": "bash line.sh"}}
            )
            self.assertIn(
                "shell-form-hook-names-a-second-shell",
                engine.statusline_config(root)["invocation_shape_findings"],
            )

    def test_an_absent_statusline_is_reported_as_unconfigured(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {})
            self.assertFalse(engine.statusline_config(root)["configured"])


class TestEtimeParsing(unittest.TestCase):
    def test_the_posix_elapsed_time_forms_all_parse(self):
        for text, expected in (
            ("05:10", 310),
            ("01:00:00", 3600),
            ("2-03:00:00", 183600),
        ):
            with self.subTest(etime=text):
                self.assertEqual(engine.parse_etime(text), expected)

    def test_an_unparsable_field_raises_rather_than_returning_a_wrong_age(self):
        with self.assertRaises(ValueError):
            engine.parse_etime("not-a-time")


class TestKernelObjectCensus(unittest.TestCase):
    """The host-level floor: a Token-object leak none of the four suspects can see."""

    @staticmethod
    def build_block(entries: list[tuple[str, int, int, int, int]]):
        """Lay out an x64 OBJECT_TYPES_INFORMATION block the way the kernel does: a count,
        then per entry the 0x68-byte struct followed by its UTF-16LE name buffer padded to 8."""
        block = ctypes.create_string_buffer(4096)
        base = ctypes.addressof(block)
        struct.pack_into("<I", block, 0, len(entries))
        offset = engine._OBJECT_TYPES_HEADER_BYTES
        for name, objects, handles, high_water_objects, high_water_handles in entries:
            encoded = name.encode("utf-16-le")
            maximum = len(encoded) + 2
            name_offset = offset + engine._OBJECT_TYPE_INFORMATION_BYTES
            struct.pack_into(
                "<HH", block, offset + engine._OTI_NAME_LENGTH, len(encoded), maximum
            )
            struct.pack_into(
                "<Q", block, offset + engine._OTI_NAME_BUFFER, base + name_offset
            )
            struct.pack_into(
                "<II", block, offset + engine._OTI_TOTAL_OBJECTS, objects, handles
            )
            struct.pack_into(
                "<II",
                block,
                offset + engine._OTI_HIGH_WATER_OBJECTS,
                high_water_objects,
                high_water_handles,
            )
            block[name_offset : name_offset + len(encoded)] = encoded
            offset = name_offset + ((maximum + 7) & ~7)
        return block

    def test_parser_walks_the_x64_layout_with_padded_names(self):
        block = self.build_block(
            [
                (
                    "Token",
                    3_811_482,
                    1_739,
                    3_811_482,
                    2_000,
                ),
                ("Key", 189_005, 189_011, 189_595, 190_000),
                ("EtwRegistration", 50_926, 50_926, 50_926, 50_926),
            ]
        )
        table = engine.parse_object_types(ctypes.addressof(block))
        self.assertEqual(list(table), ["Token", "Key", "EtwRegistration"])
        self.assertEqual(
            table["Token"],
            {
                "objects": 3_811_482,
                "handles": 1_739,
                "high_water_objects": 3_811_482,
                "high_water_handles": 2_000,
            },
        )
        self.assertEqual(table["Key"]["objects"], 189_005)
        self.assertEqual(table["EtwRegistration"]["high_water_handles"], 50_926)

    def test_a_leaking_host_is_labeled_from_count_and_pool(
        self,
    ):
        summary = engine.summarize_kernel_objects(
            {
                "Token": {
                    "objects": 3_811_482,
                    "handles": 1_739,
                    "high_water_objects": 3_811_482,
                    "high_water_handles": 2_000,
                }
            },
            {
                "paged_pool_mb": 9_894,
                "nonpaged_pool_mb": 2_452,
                "handles": 400_000,
                "processes": 900,
                "threads": 12_000,
                "uptime_s": 2 * 86_400 + 55 * 60,
            },
        )
        self.assertEqual(summary["state_label"], "token-leak")
        self.assertEqual(
            summary["findings"], ["token-objects-leaked", "paged-pool-high"]
        )
        self.assertEqual(summary["token"]["handleless_objects"], 3_811_482 - 1_739)
        self.assertAlmostEqual(
            summary["token"]["objects_per_uptime_second"], 21.64, places=2
        )
        self.assertIsNone(summary["token"]["hours_to_leak_threshold_at_uptime_ratio"])
        self.assertEqual(summary["pool"], {"paged_mb": 9_894, "nonpaged_mb": 2_452})

    def test_high_pool_alone_is_reported_but_is_not_a_token_leak_verdict(self):
        """GetPerformanceInfo cannot say what charged the pool, so pool alone never convicts Token."""
        summary = engine.summarize_kernel_objects(
            {
                "Token": {
                    "objects": 12_000,
                    "handles": 1_100,
                    "high_water_objects": 12_050,
                    "high_water_handles": 1_400,
                }
            },
            {"paged_pool_mb": 6_144, "nonpaged_pool_mb": 1_500, "uptime_s": 36_000},
        )
        self.assertEqual(summary["findings"], ["paged-pool-high"])
        self.assertEqual(summary["state_label"], "paged-pool-high")
        self.assertNotIn("token-objects-leaked", summary["findings"])

    def test_a_fresh_boot_is_nominal_but_projects_the_threshold(self):
        summary = engine.summarize_kernel_objects(
            {
                "Token": {
                    "objects": 25_623,
                    "handles": 1_373,
                    "high_water_objects": 25_674,
                    "high_water_handles": 1_809,
                },
                "Process": {
                    "objects": 391,
                    "handles": 3_915,
                    "high_water_objects": 499,
                    "high_water_handles": 4_442,
                },
                "Mutant": {
                    "objects": 1,
                    "handles": 1,
                    "high_water_objects": 1,
                    "high_water_handles": 1,
                },
            },
            {
                "paged_pool_mb": 1_092,
                "nonpaged_pool_mb": 1_532,
                "handles": 164_058,
                "processes": 367,
                "threads": 7_181,
                "uptime_s": 7_016,
            },
        )
        self.assertEqual(summary["state_label"], "nominal")
        self.assertEqual(summary["findings"], [])
        self.assertAlmostEqual(
            summary["token"]["objects_per_uptime_second"], 3.65, places=2
        )
        self.assertAlmostEqual(
            summary["token"]["hours_to_leak_threshold_at_uptime_ratio"], 17.1, places=1
        )
        self.assertIn(
            "boot population", summary["token"]["basis"], "the ratio names its own bias"
        )
        self.assertEqual(
            list(summary["types"]),
            ["Token", "Process"],
            "only the catalogued types ship",
        )
        self.assertEqual(
            summary["thresholds"]["token_leak_objects"], engine.TOKEN_LEAK_OBJECTS
        )

    def test_zero_uptime_reports_no_rate_rather_than_dividing(self):
        summary = engine.summarize_kernel_objects(
            {"Token": {"objects": 5, "handles": 5}}, {"uptime_s": 0}
        )
        self.assertIsNone(summary["token"]["objects_per_uptime_second"])
        self.assertIsNone(summary["token"]["hours_to_leak_threshold_at_uptime_ratio"])
        self.assertEqual(summary["state_label"], "nominal")

    def test_off_windows_the_census_says_why_rather_than_vanishing(self):
        with mock.patch.object(engine.sys, "platform", "linux"):
            result = engine.kernel_objects()
        self.assertFalse(result["supported"])
        self.assertIn("Windows-only", result["reason"])

    def test_a_live_census_carries_the_contract_keys(self):
        result = engine.kernel_objects()
        self.assertIn("supported", result)
        if result["supported"]:
            self.assertIn("Token", result["types"])
            self.assertIn(
                result["state_label"], {"nominal", "paged-pool-high", "token-leak"}
            )
            self.assertGreater(result["uptime_hours"], 0)
        else:
            self.assertIn("reason", result)


class TestShellResolution(unittest.TestCase):
    """Which bash the harness would pick is configuration the report never carried."""

    def resolve(self, tmp: Path, settings_env: dict, process_env: dict) -> dict:
        root = tmp / ".claude"
        write_settings(root, {"env": settings_env})
        return engine.shell_resolution(root, process_env=process_env)

    def test_an_unset_variable_reports_the_documented_two_step_search(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.resolve(Path(tmp), {}, {})
            self.assertFalse(result["set"])
            self.assertIsNone(result["source"])
            self.assertEqual(result["resolves_to"], "unset")
            self.assertTrue(
                any("default install locations" in f for f in result["findings"])
            )

    def test_settings_env_names_the_git_bin_launcher(self):
        with tempfile.TemporaryDirectory() as tmp:
            launcher = Path(tmp) / "Git" / "bin" / "bash.exe"
            launcher.parent.mkdir(parents=True)
            launcher.write_text("", encoding="utf-8")
            result = self.resolve(
                Path(tmp), {engine.GIT_BASH_PATH_ENV: str(launcher)}, {}
            )
            self.assertEqual(result["source"], "settings.json env")
            self.assertEqual(result["resolves_to"], "git-bin-launcher")
            self.assertTrue(result["exists"])
            self.assertTrue(result["name_accepted"])
            self.assertEqual(result["findings"], [])

    def test_the_process_environment_is_the_second_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            direct = Path(tmp) / "Git" / "usr" / "bin" / "bash.exe"
            direct.parent.mkdir(parents=True)
            direct.write_text("", encoding="utf-8")
            result = self.resolve(
                Path(tmp), {}, {engine.GIT_BASH_PATH_ENV: str(direct)}
            )
            self.assertEqual(result["source"], "engine process environment")
            self.assertEqual(result["resolves_to"], "git-usr-bin")

    def test_a_rejected_filename_is_reported_as_ignored_by_the_harness(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.resolve(
                Path(tmp),
                {engine.GIT_BASH_PATH_ENV: "C:/Program Files/Git/git-bash.exe"},
                {},
            )
            self.assertFalse(result["name_accepted"])
            self.assertTrue(any("git-bash.exe" in f for f in result["findings"]))

    def test_a_correctly_named_path_that_does_not_exist_gets_the_same_fallback(self):
        with tempfile.TemporaryDirectory() as tmp:
            missing = str(Path(tmp) / "nowhere" / "bash.exe")
            result = self.resolve(Path(tmp), {engine.GIT_BASH_PATH_ENV: missing}, {})
            self.assertTrue(result["name_accepted"])
            self.assertFalse(result["exists"])
            self.assertTrue(any("does not exist" in f for f in result["findings"]))

    def test_an_absent_settings_file_still_resolves(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = engine.shell_resolution(Path(tmp) / ".claude", process_env={})
            self.assertFalse(result["set"])
            self.assertEqual(result["variable"], engine.GIT_BASH_PATH_ENV)

    def test_the_launcher_re_exec_is_carried_as_a_one_host_observation(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.resolve(Path(tmp), {}, {})
            self.assertIn("observed on one", result["observation"])
            self.assertIn("never executes", result["note"])

    def test_the_unset_finding_is_qualified_to_windows(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = self.resolve(Path(tmp), {}, {})
            self.assertTrue(result["findings"][0].startswith("On Windows,"))

    def test_settings_env_outranks_the_process_environment(self):
        with tempfile.TemporaryDirectory() as tmp:
            chosen = Path(tmp) / "Git" / "bin" / "bash.exe"
            chosen.parent.mkdir(parents=True)
            chosen.write_text("", encoding="utf-8")
            result = self.resolve(
                Path(tmp),
                {engine.GIT_BASH_PATH_ENV: str(chosen)},
                {engine.GIT_BASH_PATH_ENV: "C:/elsewhere/bash.exe"},
            )
            self.assertEqual(result["source"], "settings.json env")
            self.assertEqual(result["value"], str(chosen))

    def test_the_note_bounds_the_answer_to_what_the_block_actually_read(self):
        with tempfile.TemporaryDirectory() as tmp:
            note = self.resolve(Path(tmp), {}, {})["note"]
            self.assertIn("settings-reference", note)
            self.assertIn("install-root", note)
            self.assertIn('"powershell"', note)


class TestFanOutIsWiredIntoTheReport(unittest.TestCase):
    """The regression guard: a report without a fan_out section under-reports by a layer."""

    def test_the_fan_out_layer_carries_all_six_probes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            write_settings(root, {})
            result = engine.fan_out_layer(root, [], None, spawn_samples=1, timeout_s=10)
            self.assertEqual(
                set(result),
                {
                    "spawn_cost",
                    "hooks",
                    "statusline",
                    "config_liveness",
                    "concurrency_ceilings",
                    "shell_resolution",
                },
            )


class CollectionHeaderTest(unittest.TestCase):
    """The resolver-backed root and the report header's lookup gap, with invented hosts."""

    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp(prefix="header-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        (self.tmp / "wsl" / "projects").mkdir(parents=True)
        (self.tmp / "windows").mkdir()
        (self.tmp / "windows" / "projects").write_text(
            "not a directory", encoding="utf-8"
        )
        self.sources = self.tmp / "sources.json"
        self.sources.write_text(
            json.dumps(
                {
                    "schema": "transcript-sources/v1",
                    "sources": [
                        {
                            "name": "host-b-wsl",
                            "host": "host-b",
                            "platform": "wsl",
                            "config_dir": "/srv/user-b/.claude",
                            "via": ["ssh", "host-b"],
                        },
                        {
                            "name": "host-a-wsl",
                            "host": "host-a",
                            "platform": "wsl",
                            "config_dir": str(self.tmp / "wsl"),
                        },
                        {
                            "name": "host-a-windows",
                            "host": "host-a",
                            "platform": "windows",
                            "config_dir": str(self.tmp / "windows"),
                        },
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.argv = [
            "--sources-file",
            str(self.sources),
            "--diagnostics-dir",
            str(self.tmp / "diag"),
        ]

    def expected_header(self) -> list[str]:
        (record,) = (self.tmp / "diag").glob("*.json")
        script = Path(engine.__file__).resolve()
        retry = " ".join(
            ["--skip-processes", "--skip-fan-out", "--population-gap", "0", *self.argv]
        )
        return [
            "Gap: host-a-windows unreadable: its projects directory could not be listed (NotADirectoryError). "
            f"Retry: python3 {script} {retry}",
            f"Diagnostics: {record}",
        ]

    def run_engine(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603
            [
                sys.executable,
                engine.__file__,
                "--skip-processes",
                "--skip-fan-out",
                "--population-gap",
                "0",
                *args,
            ],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=120,
        )

    def test_header_lookup_gap(self) -> None:
        done = self.run_engine(*self.argv)
        self.assertEqual(done.returncode, 0, done.stderr)
        report = json.loads(done.stdout)
        self.assertEqual(report["root"], str((self.tmp / "wsl").resolve()))
        self.assertEqual(report["header"], self.expected_header())

    def test_a_missing_sources_file_warns_on_stderr_and_reads_the_default(self) -> None:
        done = self.run_engine(
            "--sources-file",
            str(self.tmp / "absent.json"),
            "--root",
            str(self.tmp / "wsl"),
        )
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(done.stderr.count("not found"), 1, done.stderr)
        self.assertEqual(json.loads(done.stdout)["header"], [])


class TestUnattendedRepoAndHandoff(unittest.TestCase):
    def _run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(  # noqa: S603
            [
                sys.executable,
                str(Path(engine.__file__).resolve()),
                "--skip-processes",
                "--population-gap",
                "0",
                *args,
            ],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=120,
            check=False,
        )

    def test_parser_accepts_unattended_json_and_repo_alias(self) -> None:
        parser = engine.build_parser()
        parsed = parser.parse_args(
            ["--unattended", "--json", "--repo", "/tmp/example-repo"]  # noqa: S108
        )
        self.assertTrue(parsed.unattended)
        self.assertTrue(parsed.json)
        self.assertEqual(parsed.project_dir, Path("/tmp/example-repo"))  # noqa: S108

    def test_assess_config_root_detects_missing_empty_and_populated(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            missing_empty, missing_gaps = engine.assess_config_root(base / "absent")
            self.assertTrue(missing_empty)
            self.assertEqual(missing_gaps[0]["code"], "config-root-missing")

            empty_dir = base / "empty"
            empty_dir.mkdir()
            is_empty, empty_gaps = engine.assess_config_root(empty_dir)
            self.assertTrue(is_empty)
            self.assertEqual(empty_gaps[0]["code"], "config-root-empty")

            populated = base / "populated"
            write_settings(populated, {"cleanupPeriodDays": 30})
            pop_empty, pop_gaps = engine.assess_config_root(populated)
            self.assertFalse(pop_empty)
            self.assertEqual(pop_gaps, [])

    def test_unattended_json_flags_empty_root_as_gap_and_exits_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            empty_root = base / "empty-claude"
            empty_root.mkdir()
            repo = base / "repo"
            repo.mkdir()
            done = self._run_cli(
                "--unattended",
                "--repo",
                str(repo),
                "--root",
                str(empty_root),
                "--skip-fan-out",
                "--json",
            )
            self.assertEqual(done.returncode, 0, done.stderr)
            envelope: dict[str, Any] = json.loads(done.stdout)
            self.assertEqual(envelope["schema_version"], "candidate-handoff/v1")
            self.assertEqual(envelope["producer"]["plugin"], "harness-ops")
            self.assertEqual(envelope["producer"]["skill"], "audit-performance")
            self.assertEqual(envelope["status"], "gap")
            self.assertEqual(envelope["candidates"], [])
            gap_codes: list[str] = [str(g["code"]) for g in envelope["gaps"]]
            self.assertIn("config-root-empty", gap_codes)

    def test_unattended_json_flags_missing_root_as_gap_and_exits_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            repo = base / "repo"
            repo.mkdir()
            done = self._run_cli(
                "--unattended",
                "--repo",
                str(repo),
                "--root",
                str(base / "no-such-root"),
                "--skip-fan-out",
                "--json",
            )
            self.assertEqual(done.returncode, 0, done.stderr)
            envelope: dict[str, Any] = json.loads(done.stdout)
            self.assertEqual(envelope["schema_version"], "candidate-handoff/v1")
            self.assertEqual(envelope["status"], "gap")
            self.assertEqual(envelope["candidates"], [])
            gap_codes: list[str] = [str(g["code"]) for g in envelope["gaps"]]
            self.assertIn("config-root-missing", gap_codes)

    def test_plain_json_reports_empty_root_flag_and_gap(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            empty_root = base / "empty-claude"
            empty_root.mkdir()
            repo = base / "repo"
            repo.mkdir()
            done = self._run_cli(
                "--repo",
                str(repo),
                "--root",
                str(empty_root),
                "--skip-fan-out",
                "--json",
            )
            self.assertEqual(done.returncode, 0, done.stderr)
            report: dict[str, Any] = json.loads(done.stdout)
            self.assertTrue(report["empty_root"])
            self.assertEqual(report["tree_census"]["total_files"], 0)
            gap_codes: list[str] = [str(g["code"]) for g in report["gaps"]]
            self.assertIn("config-root-empty", gap_codes)

    def test_unattended_is_read_only_and_emits_hook_candidates(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            root = base / "claude"
            write_settings(
                root,
                {
                    "hooks": {
                        "Stop": [
                            {"hooks": [{"type": "command", "command": "bash stop.sh"}]}
                        ]
                    }
                },
            )
            repo = base / "repo"
            repo.mkdir()
            diag = base / "diag"
            done = self._run_cli(
                "--unattended",
                "--repo",
                str(repo),
                "--root",
                str(root),
                "--diagnostics-dir",
                str(diag),
                "--spawn-samples",
                "1",
                "--json",
            )
            self.assertEqual(done.returncode, 0, done.stderr)
            self.assertFalse(diag.exists())
            envelope: dict[str, Any] = json.loads(done.stdout)
            self.assertEqual(envelope["schema_version"], "candidate-handoff/v1")
            dimensions: list[str] = [
                str(c["dimension"]) for c in envelope["candidates"]
            ]
            self.assertIn("hook-invocation-shape", dimensions)

    def test_unreadable_repo_exits_nonzero_with_stderr(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            done = self._run_cli(
                "--unattended",
                "--repo",
                str(base / "no-such-repo"),
                "--root",
                str(base),
                "--skip-fan-out",
                "--json",
            )
            self.assertEqual(done.returncode, 2)
            self.assertEqual(done.stdout.strip(), "")
            self.assertIn("not a readable directory", done.stderr)

    def test_unattended_json_reports_sources_lookup_gap_when_projects_is_a_file(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            root = base / "claude"
            write_settings(root, {"cleanupPeriodDays": 30})
            (root / "projects").write_text("not a directory", encoding="utf-8")
            repo = base / "repo"
            repo.mkdir()
            sources = base / "sources.json"
            sources.write_text(
                json.dumps(
                    {
                        "schema": "transcript-sources/v1",
                        "sources": [
                            {
                                "name": "local-broken",
                                "host": "local",
                                "platform": "linux",
                                "config_dir": str(root),
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            done = self._run_cli(
                "--unattended",
                "--repo",
                str(repo),
                "--root",
                str(root),
                "--sources-file",
                str(sources),
                "--skip-fan-out",
                "--json",
            )
            self.assertEqual(done.returncode, 0, done.stderr)
            envelope: dict[str, Any] = json.loads(done.stdout)
            self.assertEqual(envelope["schema_version"], "candidate-handoff/v1")
            self.assertEqual(envelope["status"], "partial")
            gap_codes: list[str] = [str(g["code"]) for g in envelope["gaps"]]
            self.assertIn("sources-lookup-gap", gap_codes)
            list_header_gaps = engine.build_handoff_gaps(
                {"header": ["Gap: local-broken unreadable: projects is not a dir"]}
            )
            self.assertEqual(list_header_gaps[0]["code"], "sources-lookup-gap")

    def test_distinct_hooks_with_same_event_and_finding_get_distinct_candidate_ids(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            root = base / "claude"
            write_settings(
                root,
                {
                    "hooks": {
                        "Stop": [
                            {
                                "hooks": [
                                    {"type": "command", "command": "bash first.sh"},
                                    {"type": "command", "command": "bash third.sh"},
                                ]
                            }
                        ]
                    }
                },
            )
            repo = base / "repo"
            write_settings(
                repo / ".claude",
                {
                    "hooks": {
                        "Stop": [
                            {
                                "hooks": [
                                    {"type": "command", "command": "bash second.sh"}
                                ]
                            }
                        ]
                    }
                },
            )
            first_run = self._run_cli(
                "--unattended",
                "--repo",
                str(repo),
                "--root",
                str(root),
                "--spawn-samples",
                "1",
                "--json",
            )
            second_run = self._run_cli(
                "--unattended",
                "--repo",
                str(repo),
                "--root",
                str(root),
                "--spawn-samples",
                "1",
                "--json",
            )
            self.assertEqual(first_run.returncode, 0, first_run.stderr)
            self.assertEqual(second_run.returncode, 0, second_run.stderr)
            first_ids: list[str] = [
                str(c["id"])
                for c in json.loads(first_run.stdout)["candidates"]
                if c["dimension"] == "hook-invocation-shape"
            ]
            second_ids: list[str] = [
                str(c["id"])
                for c in json.loads(second_run.stdout)["candidates"]
                if c["dimension"] == "hook-invocation-shape"
            ]
            self.assertEqual(len(first_ids), 3)
            self.assertEqual(len(set(first_ids)), 3)
            self.assertEqual(sorted(first_ids), sorted(second_ids))


if __name__ == "__main__":
    unittest.main()
