# test-scope: plugins/planning/shared/schema/*.schema.json
from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path
from typing import Any

SHARED = Path(__file__).resolve().parents[1]
if str(SHARED) not in sys.path:
    sys.path.insert(0, str(SHARED))

HOST = "proto.sandbox-example.net"
ORIGIN = f"https://{HOST}"
QUICK = "https://blue-fox.trycloudflare.com"
INVALID = (
    "http://proto.sandbox-example.net",
    ORIGIN + "/",
    ORIGIN + "?x",
    ORIGIN + "#x",
    ORIGIN + ":443",
    "https://user@" + HOST,
    "https://127.0.0.1",
    "https://[::1]",
    "https://localhost",
    "https://-bad.example",
    "https://bad-.example",
    "https://" + "a" * 64 + ".example",
)


class TestLiveOrigins(unittest.TestCase):
    def test_schema_patterns_cover_dns_origins_only(self) -> None:
        def definition(name: str, key: str) -> dict[str, Any]:
            path = SHARED / "schema" / f"{name}.schema.json"
            return json.loads(path.read_text(encoding="utf-8"))["$defs"][key]

        state = definition("state", "liveEntry")["properties"]["status"]
        wire = definition("wire", "live")
        for name, schema in (("state", state), ("wire", wire)):
            with self.subTest(schema=name):
                running = next(s for s in schema["oneOf"] if "url" in s["required"])
                pattern = running["properties"]["url"]["pattern"]
                for url in (ORIGIN, QUICK):
                    self.assertRegex(url, pattern)
                for url in INVALID:
                    self.assertNotRegex(url, pattern)

    def test_quick_default_and_exact_opt_in(self) -> None:
        import live_sandbox as policy

        self.assertTrue(policy.is_quick_live_url(QUICK))
        self.assertTrue(policy.is_allowed_live_url(QUICK, HOST))
        self.assertTrue(policy.is_valid_live_origin(ORIGIN))
        self.assertFalse(policy.is_allowed_live_url(ORIGIN))
        self.assertTrue(policy.is_allowed_live_url(ORIGIN, HOST))
        for url in (
            "https://evil.example",
            ORIGIN + ".evil.example",
            "https://a.b.trycloudflare.com",
        ):
            self.assertFalse(policy.is_allowed_live_url(url, HOST))
        for url in (
            *INVALID,
            "https://api.trycloudflare.com",
            "https://" + "abc." * 80 + "net",
            None,
        ):
            with self.subTest(url=url):
                self.assertFalse(policy.is_valid_live_origin(url))
                self.assertFalse(policy.is_allowed_live_url(url, HOST))

    def test_interview_and_sandbox_must_be_separate_sites(self) -> None:
        from live_sandbox import site_isolation_problem

        for a, b in (
            ("EXAMPLE.COM.", "example.com"),
            ("example.com", "sub.example.com"),
            ("sandbox.example.com", "interview.example.com"),
            ("sandbox.amazonaws.com", "interview.amazonaws.com"),
            ("a.example.co.uk", "b.example.co.uk"),
            ("a.foo.pages.dev", "b.foo.pages.dev"),
            ("bad", HOST),
            ("trycloudflare.com", HOST),
            ("a.trycloudflare.com", HOST),
        ):
            with self.subTest(a=a, b=b):
                self.assertTrue(site_isolation_problem(a, b))
                self.assertTrue(site_isolation_problem(b, a))
        self.assertIsNone(site_isolation_problem("a.foo.pages.dev", "b.bar.pages.dev"))
        self.assertIsNone(site_isolation_problem(HOST, "interview.example.com"))
