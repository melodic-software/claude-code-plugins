# test-scope: plugins/harness-ops/skills/inventory/scripts/inventory_lib/*.py
"""Regression tests for Bun AOT binary detection and JS regex literal skipping."""

from __future__ import annotations

import contextlib
import io
import pathlib
import struct
import tempfile
import unittest

import inventory as inv
from inventory_lib.js_literals import _match_close, _split_args


def _build_bun_aot_binary(runtime_prefix: bytes) -> bytes:
    """Build a synthetic ELF binary with a BUNAOT01 standalone module graph."""
    name = b"/$bunfs/root/cli"
    payload = b"\x00" * 64 + b"BUNAOT01" + b"\x00" * 512
    name_at = len(payload)
    body_at = name_at + len(name)
    table_at = body_at
    rec = struct.pack(
        "<13I", name_at, len(name), body_at, 0, 0, 0, 0, 0, 0, 0, 0, 0, 65793
    )
    graph = payload + name + rec
    offsets = struct.pack("<QIIIIII", len(graph), table_at, len(rec), 0, 0, 0, 0x417F)
    return runtime_prefix + graph + offsets + inv._GRAPH_TRAILER


class TestBunAotDetection(unittest.TestCase):
    def test_read_bundle_detects_bun_aot_without_scraping_runtime_strings(self) -> None:
        runtime_prefix = (
            b"\x7fELF" + b"\x00" * 16 + b"// @bun\n" + b"a" * 1_100_000 + b"\x00" * 16
        )
        with tempfile.TemporaryDirectory() as tmp:
            binary = pathlib.Path(tmp) / "claude"
            binary.write_bytes(_build_bun_aot_binary(runtime_prefix))
            src, meta = inv.read_bundle(binary)
            self.assertIsNone(src)
            self.assertEqual(meta.get("format"), "bun-aot")
            self.assertIn("BUNAOT01", meta.get("error", ""))

            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = inv.main(["--self-check", "--binary", str(binary)])
            self.assertEqual(code, 1)
            self.assertIn("BUNAOT01", out.getvalue())
            self.assertNotIn("cli None", out.getvalue())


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
