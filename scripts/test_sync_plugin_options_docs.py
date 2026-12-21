#!/usr/bin/env python3
"""Behavioral tests for the table-cell escaping in sync-plugin-options-docs.py."""

from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent

_spec = importlib.util.spec_from_file_location(
    "sync_plugin_options_docs", SCRIPT_DIR / "sync-plugin-options-docs.py"
)
if _spec is None or _spec.loader is None:
    raise RuntimeError("could not load sync-plugin-options-docs.py")
sync = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(sync)


class EscapeCellTest(unittest.TestCase):
    def test_placeholder_goes_into_a_code_span(self):
        self.assertEqual(
            sync.escape_cell("A --profile <name> argument"),
            "A --profile `<name>` argument",
        )

    def test_joined_placeholders_and_spaced_names_share_one_span(self):
        self.assertEqual(
            sync.escape_cell("as <root>/<owner>-<repo>-<slug>, a path"),
            "as `<root>/<owner>-<repo>-<slug>`, a path",
        )
        self.assertEqual(
            sync.escape_cell("Comma-separated <app slug>:<check name> pairs"),
            "Comma-separated `<app slug>:<check name>` pairs",
        )

    def test_trailing_punctuation_and_enclosing_brackets_stay_outside(self):
        self.assertEqual(
            sync.escape_cell("login (<slug>[bot]) whose"),
            "login (`<slug>[bot]`) whose",
        )
        self.assertEqual(
            sync.escape_cell("routine-issue-<N>) convention."),
            "`routine-issue-<N>`) convention.",
        )

    def test_brackets_and_dollars_escape_outside_code_spans_only(self):
        self.assertEqual(
            sync.escape_cell("Must match ^[a-z]$ or `[x]$`."),
            "Must match ^\\[a-z\\]\\$ or `[x]$`.",
        )

    def test_a_dollar_cannot_open_math_that_swallows_a_code_span(self):
        self.assertEqual(
            sync.escape_cell("under $HOME; uses ${DATA}/<slug>."),
            "under \\$HOME; uses `${DATA}/<slug>`.",
        )

    def test_pipe_escapes_everywhere(self):
        self.assertEqual(sync.escape_cell("a|b `c|d`"), "a\\|b `c\\|d`")

    def test_existing_code_span_and_autolink_are_left_alone(self):
        text = "See `<name>` and <https://example.com/x#y>."
        self.assertEqual(sync.escape_cell(text), text)

    def test_render_wraps_placeholders_in_the_description_cell(self):
        block = sync.render(
            "alpha",
            "<marketplace>",
            {"dir": {"type": "string", "description": "Writes <dir>/out.json."}},
        )
        self.assertIn("| `dir` | string | *(none)* | Writes `<dir>/out.json`. |", block)


if __name__ == "__main__":
    unittest.main()
