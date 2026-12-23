"""Unit tests for the standalone `babysit_workflow_yaml` workflow-text scanner."""

from __future__ import annotations

import ast
import pathlib
import sys
import time
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_workflow_yaml as workflow_yaml
import diff_risk


class ModuleBoundaryTests(unittest.TestCase):
    def test_imports_nothing_from_diff_risk(self) -> None:
        src = pathlib.Path(workflow_yaml.__file__).read_text(encoding="utf-8")
        tree = ast.parse(src)
        imported: set[str] = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported.update(alias.name for alias in node.names)
            elif isinstance(node, ast.ImportFrom) and node.module:
                imported.add(node.module)
        self.assertNotIn("diff_risk", imported)

    def test_diff_risk_defines_no_extracted_readers(self) -> None:
        src = pathlib.Path(diff_risk.__file__).read_text(encoding="utf-8")
        defined = {
            node.name
            for node in ast.parse(src).body
            if isinstance(node, ast.FunctionDef)
        }
        extracted = {
            "_join_flow",
            "_yaml_entries",
            "_block_text",
            "_flow_value",
            "_scan_quoted",
            "_scan_expr",
            "_step_bracket",
            "_scan_flow_value",
            "_flow_pairs",
            "_opens_block_scalar",
            "_node_properties_start",
            "_rstripped_end",
            "_uncommented",
            "_quote_can_open",
            "_scalar_parent",
            "_code_lines",
            "_text_code_lines",
            "_yaml",
            "_strict_mapping",
            "_load_strict_workflow",
        }
        self.assertEqual(defined & extracted, set())


class ScannerBehaviorTests(unittest.TestCase):
    def test_yaml_entries_reads_nested_block_and_flow_mappings(self) -> None:
        text = (
            "jobs:\n"
            "  build:\n"
            '    with: {runner: "big-runner", nested: {os: ubuntu-24.04}}\n'
            "    run: |\n"
            "      echo hello\n"
            "      echo world\n"
        )
        entries = dict(workflow_yaml.yaml_entries(text, scalars=True))
        self.assertEqual(
            entries[("jobs", "build", "with", "runner")],
            "big-runner",
        )
        self.assertEqual(
            entries[("jobs", "build", "with", "nested", "os")],
            "ubuntu-24.04",
        )
        self.assertEqual(
            entries[("jobs", "build", "run")],
            "echo hello echo world",
        )

    def test_flow_pairs_handles_quotes_expressions_and_brackets(self) -> None:
        text = (
            "{a: \"x, y\", b: 'it''s', c: ${{ matrix.os }}, "
            "d: [ubuntu-24.04, big-runner], e: {k: v}}"
        )
        pairs = dict(workflow_yaml.flow_pairs(("root",), text))
        self.assertEqual(pairs[("root", "a")], "x, y")
        self.assertEqual(pairs[("root", "b")], "it's")
        self.assertEqual(pairs[("root", "c")], "${{ matrix.os }}")
        self.assertEqual(pairs[("root", "d")], "[ubuntu-24.04, big-runner]")
        self.assertEqual(pairs[("root", "e", "k")], "v")

    def test_code_lines_preserves_block_scalar_and_strips_comments(self) -> None:
        lines = [
            "# leading comment",
            "jobs:",
            "  a: # inline comment",
            "    run: |",
            "      # inside block scalar stays",
            "      echo ok",
            "    name: 'still # inside quote'",
        ]
        code = workflow_yaml.code_lines(lines)
        self.assertNotIn("# leading comment", code)
        self.assertIn("  a:", code)
        self.assertIn("      # inside block scalar stays", code)
        self.assertIn("    name: 'still # inside quote'", code)
        self.assertEqual(
            workflow_yaml.text_code_lines("\n".join(lines)),
            tuple(code),
        )

    def test_load_strict_workflow_handles_absent_pyyaml(self) -> None:
        with mock.patch.object(workflow_yaml, "yaml_module", return_value=None):
            self.assertIs(
                workflow_yaml.load_strict_workflow("on: push\n"),
                workflow_yaml.UNREADABLE_YAML,
            )

    @unittest.skipUnless(workflow_yaml.yaml_module(), "PyYAML not installed")
    def test_load_strict_workflow_rejects_duplicate_keys_and_aliases(self) -> None:
        self.assertEqual(
            workflow_yaml.load_strict_workflow("on: push\npermissions: {}\n"),
            {True: "push", "permissions": {}},
        )
        self.assertIs(
            workflow_yaml.load_strict_workflow("a: 1\nA: 2\n"),
            workflow_yaml.UNREADABLE_YAML,
        )
        self.assertIs(
            workflow_yaml.load_strict_workflow("a: &x 1\nb: *x\n"),
            workflow_yaml.UNREADABLE_YAML,
        )


class NodePropertyReadingIsLinear(unittest.TestCase):
    """The raw-text workflow reading strips anchors and tags and finds block
    scalar openers in one pass, so a long line of them is read in linear time."""

    def test_node_properties_are_stripped_from_the_end_only(self) -> None:
        def strip(text: str) -> str:
            return text[: workflow_yaml.node_properties_start(text, len(text))]

        self.assertEqual(strip("key: &a !!str "), "key: ")
        self.assertEqual(strip("- !t"), "- ")
        self.assertEqual(strip("key: &a value "), "key: &a value ")
        self.assertEqual(strip("&a"), "&a")
        self.assertEqual(strip("key:!t "), "key:!t ")

    def test_block_scalar_openers(self) -> None:
        opens = workflow_yaml.opens_block_scalar
        for line in (
            "key: |",
            "- >-",
            "key: &a |",
            "  run: !t &a |2+  ",
            "x !a- |",
            " |",
        ):
            self.assertTrue(opens(line), line)
        for line in ("key: a |", "key:|", "|", "key: &a", "key: | x", "&a |"):
            self.assertFalse(opens(line), line)

    def test_long_runs_of_properties_read_in_linear_time(self) -> None:
        lines = (
            " " + "! " * 20000 + "'x",
            "a" + " !-" * 20000 + " x",
            "a:" + " &a" * 20000 + " |",
        )
        start = time.perf_counter()
        for line in lines:
            workflow_yaml.uncommented(line, "")
            workflow_yaml.opens_block_scalar(line)
        self.assertLess(time.perf_counter() - start, 1)


if __name__ == "__main__":
    unittest.main()
