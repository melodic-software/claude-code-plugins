#!/usr/bin/env python3
# test-scope: plugins/harness-ops/skills/inventory/scripts/docs_crosscheck.py

from __future__ import annotations

import pathlib
import tempfile
import unittest

import docs_crosscheck

COMMANDS = """## All commands

| Command | Purpose |
| :- | :- |
| `/clear` | Start over. Alias: `/reset` |
| `/old` | Removed in v2.1.300 |
"""
TOOLS = "| Tool | Description |\n| :- | :- |\n| `Bash` | Runs a \\| b |\n"


class TestDocsWithoutBinary(unittest.TestCase):
    def test_the_documented_names_are_listed_as_a_floor(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            commands = pathlib.Path(d) / "commands.md"
            commands.write_text(COMMANDS, encoding="utf-8")
            tools = pathlib.Path(d) / "tools-reference.md"
            tools.write_text(TOOLS, encoding="utf-8")
            block = docs_crosscheck.build_crosscheck(
                {"sources": {"binary": {"available": False}}},
                docs_file=str(commands),
                changelog_file=str(commands),
                tools_file=str(tools),
            )
        self.assertEqual(block["status"], "degraded")
        self.assertIn("the binary was not read", block["advisories"][0])
        self.assertEqual(
            {name: entry["status"] for name, entry in block["names"].items()},
            {"clear": "docs_only", "reset": "docs_only", "old": "removed_in_docs"},
        )
        self.assertEqual(block["tools"]["status"], "degraded")
        self.assertEqual(block["tools"]["counts"]["docs_only"], 1)

    def test_a_tools_table_without_the_permission_column_parses(self) -> None:
        self.assertEqual(
            docs_crosscheck.parse_tools_table(TOOLS),
            {"Bash": {"summary": "Runs a \\| b", "permission_required": None}},
        )


if __name__ == "__main__":
    unittest.main()
