# test-scope: plugins/harness-ops/skills/inventory/scripts/inventory_lib/*.py plugins/harness-ops/skills/inventory/scripts/fixtures/claude-2.1.340-bun-aot.json plugins/harness-ops/skills/inventory/scripts/fixtures/claude-2.1.337-bun-js.json
"""Regression tests for Bun AOT binary detection and JS regex literal skipping."""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import tempfile
import unittest

import inventory as inv
from inventory_lib.binary_bundle import _is_bun_aot
from inventory_lib.js_literals import _match_close, _split_args

FIXTURES_DIR = pathlib.Path(__file__).resolve().parent / "fixtures"


def _load_fixture_bytes(name: str) -> bytes:
    payload = json.loads((FIXTURES_DIR / name).read_text(encoding="utf-8"))
    return bytes.fromhex(payload["minimized_binary_hex"])


class TestBunAotDetection(unittest.TestCase):
    def test_read_bundle_detects_bun_aot_from_captured_2_1_340_sample(self) -> None:
        raw = _load_fixture_bytes("claude-2.1.340-bun-aot.json")
        self.assertTrue(_is_bun_aot(raw))
        with tempfile.TemporaryDirectory() as tmp:
            binary = pathlib.Path(tmp) / "claude-2.1.340"
            binary.write_bytes(raw)
            src, meta = inv.read_bundle(binary)
            self.assertIsNone(src)
            self.assertEqual(meta.get("container"), "ELF")
            self.assertEqual(meta.get("format"), "bun-aot")
            self.assertIn("BUNAOT01", meta.get("error", ""))

            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = inv.main(["--self-check", "--binary", str(binary)])
            self.assertEqual(code, 1)
            self.assertIn("BUNAOT01", out.getvalue())
            self.assertNotIn("cli None", out.getvalue())

    def test_captured_2_1_337_embedded_js_graph_is_not_flagged_as_bun_aot(
        self,
    ) -> None:
        raw = _load_fixture_bytes("claude-2.1.337-bun-js.json")
        self.assertFalse(_is_bun_aot(raw))
        with tempfile.TemporaryDirectory() as tmp:
            binary = pathlib.Path(tmp) / "claude-2.1.337"
            binary.write_bytes(raw)
            _, meta = inv.read_bundle(binary)
            self.assertEqual(meta.get("container"), "ELF")
            self.assertNotEqual(meta.get("format"), "bun-aot")


class TestRegexBraceSkipping(unittest.TestCase):
    def test_extract_builtin_agents_skips_regex_quantifier_braces(self) -> None:
        src = (
            "const schema={agentType:fJ.string().max(4096).optional(),"
            r"disallowedTools:P(n().regex(/^[\w*-]{1,128}$/)).max(512).optional()};"
            'const a={agentType:"Explore",whenToUse:"Fast search",source:"built-in"};'
        )
        braces = inv.build_brace_map(src)
        agents, _ = inv.extract_builtin_agents(src, braces)
        self.assertIn("Explore", agents)
        self.assertEqual(agents["Explore"]["description"], "Fast search")

    def test_match_close_and_split_args_skip_regex_literals(self) -> None:
        src = r'fn(/^[\w*-]{1,128}$/, "ok")'
        braces = inv.build_brace_map(src)
        open_paren = src.index("(")
        self.assertEqual(_match_close(src, braces, open_paren, len(src)), len(src))
        starts = _split_args(src, braces, open_paren + 1)
        self.assertEqual(len(starts), 2)
        self.assertTrue(src[starts[1] :].startswith('"ok"'))


if __name__ == "__main__":
    unittest.main()
