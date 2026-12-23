"""cfdns.py: the zone listing, the planned record, the confirm-gated write and the connector check, against a fake API.

The fake answers in the shapes Cloudflare's API reference documents (`success`, `errors`, `result`,
`result_info.total_pages`; a connection's `id`, `version`, `run_at` and `conns[].origin_ip`), and the
planned record is the one step 3 of the create-remote-tunnel-api guide shows: a proxied CNAME to
<tunnel-id>.cfargotunnel.com. No test reaches the network or writes real DNS.
"""

from __future__ import annotations

import contextlib
import io
import json
import os
import sys
import unittest
from http.server import BaseHTTPRequestHandler
from pathlib import Path
from typing import Any
from unittest import mock
from urllib.parse import parse_qs, urlsplit

_SHARED = str(Path(__file__).resolve().parents[1])
if _SHARED not in sys.path:
    sys.path.insert(0, _SHARED)

import cfdns  # noqa: E402
from support import QuietHandler, serve_loopback, tmpdir  # noqa: E402

ZONE = "0123456789abcdef0123456789abcdef"
ACCOUNT = "fedcba9876543210fedcba9876543210"
TUNNEL = "c0ffee00-0000-4000-8000-000000000001"
HOST = "interview.example.com"
TOKEN = "fake-api-token-for-tests"  # noqa: S105
PLANNED = {
    "type": "CNAME",
    "name": HOST,
    "content": f"{TUNNEL}.cfargotunnel.com",
    "proxied": True,
}


def record_args(zone: str = ZONE, host: str = HOST, tunnel: str = TUNNEL) -> list[str]:
    return ["--zone-id", zone, "--hostname", host, "--tunnel-id", tunnel]


class FakeApi:
    """A Cloudflare API stand-in on 127.0.0.1: zone records in pages of the requested size, record creation, connections."""

    def __init__(
        self,
        case: unittest.TestCase,
        records=(),
        connectors=(),
        zone_name="example.com",
        echo_token=False,
    ):
        self.records, self.connectors, self.calls = list(records), list(connectors), []
        self.zone_name, self.echo_token = zone_name, echo_token
        api = self

        class Handler(QuietHandler, BaseHTTPRequestHandler):
            def ok(self, result: Any, **extra: Any) -> None:
                doc = {"success": True, "errors": [], "result": result, **extra}
                self.answer(200, json.dumps(doc).encode())

            def refuse(self, status: int, code: int, message: str) -> None:
                errors = [{"code": code, "message": message}]
                doc = {"success": False, "errors": errors, "result": None}
                self.answer(status, json.dumps(doc).encode())

            def handle_one(self, method):
                url = urlsplit(self.path)
                body = json.loads(
                    self.rfile.read(int(self.headers.get("Content-Length") or 0))
                    or b"null"
                )
                api.calls.append((method, url.path, body))
                if api.echo_token:
                    sent = self.headers.get("Authorization")
                    return self.refuse(400, 6003, f"Invalid header {sent}")
                if self.headers.get("Authorization") != f"Bearer {TOKEN}":
                    return self.refuse(403, 10000, "Authentication error")
                if url.path == f"/zones/{ZONE}" and method == "GET":
                    return self.ok({"id": ZONE, "name": api.zone_name})
                if url.path == f"/zones/{ZONE}/dns_records" and method == "GET":
                    q = {k: int(v[0]) for k, v in parse_qs(url.query).items()}
                    per, page = q["per_page"], q["page"]
                    pages = max(1, -(-len(api.records) // per))
                    return self.ok(
                        api.records[(page - 1) * per : page * per],
                        result_info={
                            "page": page,
                            "per_page": per,
                            "total_pages": pages,
                        },
                    )
                if url.path == f"/zones/{ZONE}/dns_records" and method == "POST":
                    rec = {"id": f"r{len(api.records)}", **body}
                    api.records.append(rec)
                    return self.ok(rec)
                if (
                    url.path == f"/accounts/{ACCOUNT}/cfd_tunnel/{TUNNEL}/connections"
                    and method == "GET"
                ):
                    return self.ok(api.connectors)
                return self.refuse(404, 7003, "No route for that URI")

            def do_GET(self):
                self.handle_one("GET")

            def do_POST(self):
                self.handle_one("POST")

        self.server, self.url = serve_loopback(Handler, case)

    def posts(self):
        return [c for c in self.calls if c[0] == "POST"]


def filler(n):
    return [
        {
            "id": f"f{i}",
            "type": "A",
            "name": f"host{i}.example.com",
            "content": "192.0.2.1",
            "proxied": False,
        }
        for i in range(n)
    ]


class CfdnsCase(unittest.TestCase):
    def setUp(self):
        self.token_file = tmpdir(self) / "api.token"
        self.token_file.write_text(TOKEN + "\n", encoding="utf-8")

    def api(self, **kw):
        return FakeApi(self, **kw)

    def capture(self, environ: dict[str, str], argv: list[str]) -> tuple[int, Any, str]:
        """(exit code, the JSON line on stdout or None, stderr)."""
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, environ),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = cfdns.main(argv)
        self.assertNotIn(TOKEN, out.getvalue() + err.getvalue())
        return (
            code,
            (json.loads(out.getvalue()) if out.getvalue() else None),
            err.getvalue(),
        )

    def run_cli(
        self, fake: FakeApi, *args: str, token_file: Path | None = None
    ) -> tuple[int, Any, str]:
        return self.capture(
            {"SHARED_CF_API": fake.url},
            [*args, "--api-token-file", str(token_file or self.token_file)],
        )

    def plan(
        self, fake: FakeApi, token_file: Path | None = None
    ) -> tuple[int, Any, str]:
        return self.run_cli(fake, "plan", *record_args(), token_file=token_file)

    def write(self, fake: FakeApi, confirm: str = HOST) -> tuple[int, Any, str]:
        return self.run_cli(fake, "write", *record_args(), "--confirm", confirm)


class TestPlan(CfdnsCase):
    def test_it_lists_every_page_and_shows_the_one_planned_record_with_no_clash(self):
        fake = self.api(records=filler(150))
        code, out, err = self.plan(fake)
        self.assertEqual(code, 0, err)
        self.assertEqual(
            (
                out["zoneRecords"],
                out["planned"],
                out["named"],
                out["clash"],
                out["inPlace"],
            ),
            (150, PLANNED, [], False, False),
        )
        self.assertEqual(fake.posts(), [])

    def test_a_record_already_named_the_hostname_is_a_clash(self):
        other = {
            "id": "x",
            "type": "A",
            "name": HOST,
            "content": "192.0.2.9",
            "proxied": True,
        }
        fake = self.api(records=[*filler(120), other])
        code, out, _ = self.plan(fake)
        self.assertEqual(
            (code, out["clash"], [r["id"] for r in out["named"]]), (4, True, ["x"])
        )
        self.assertEqual(fake.posts(), [])

    def test_the_record_already_in_place_is_no_clash(self):
        fake = self.api(records=[{"id": "y", **PLANNED}])
        code, out, _ = self.plan(fake)
        self.assertEqual((code, out["inPlace"], out["clash"]), (0, True, False))

    def test_a_refused_token_is_an_api_error_with_exit_1(self):
        wrong = tmpdir(self) / "wrong.token"
        wrong.write_text("not-the-token", encoding="utf-8")
        code, out, err = self.plan(self.api(), token_file=wrong)
        self.assertEqual((code, out), (1, None))
        self.assertIn("Authentication error", err)

    def test_the_token_comes_only_from_the_token_file(self):
        """A CLOUDFLARE_API_TOKEN in the environment is never read: the token reaches cfdns.py only through --api-token-file."""
        fake = self.api()
        code, _, err = self.capture(
            {"SHARED_CF_API": fake.url, "CLOUDFLARE_API_TOKEN": TOKEN},
            ["plan", *record_args()],
        )
        self.assertEqual(code, 1)
        self.assertIn("--api-token-file", err)
        self.assertEqual(fake.calls, [])

    def test_an_api_error_that_quotes_the_token_prints_it_redacted(self):
        code, out, err = self.plan(self.api(echo_token=True))
        self.assertEqual((code, out), (1, None))
        self.assertIn("Invalid header Bearer [token]", err)

    def test_an_unreadable_token_file_is_refused_without_a_request(self):
        fake = self.api()
        code, _, err = self.plan(fake, token_file=tmpdir(self) / "missing.token")
        self.assertEqual(code, 1)
        self.assertIn("cannot be read", err)
        self.assertEqual(fake.calls, [])

    def test_a_hostname_outside_the_zone_is_refused_before_listing_or_writing(self):
        for host in ("interview.example.org", "badexample.com"):
            fake = self.api()
            with self.subTest(host=host):
                for cmd in (["plan"], ["write", "--confirm", host]):
                    code, _, err = self.run_cli(fake, *cmd, *record_args(host=host))
                    self.assertEqual(code, 1, err)
                    self.assertIn("not in the zone example.com", err)
                self.assertEqual([c[1] for c in fake.calls], [f"/zones/{ZONE}"] * 2)

    def test_the_api_base_must_be_https_or_loopback(self):
        for base in ("http://192.0.2.1:8080", "ftp://127.0.0.1"):
            with (
                self.subTest(base=base),
                mock.patch.dict(os.environ, {"SHARED_CF_API": base}),
                self.assertRaisesRegex(cfdns.Refused, "SHARED_CF_API"),
            ):
                cfdns.api_base()
        for base in (
            "https://api.example.test/client/v4",
            "http://127.0.0.1:9",
            "http://localhost:9",
            "http://[::1]:9",
        ):
            with (
                self.subTest(base=base),
                mock.patch.dict(os.environ, {"SHARED_CF_API": base}),
            ):
                self.assertEqual(cfdns.api_base(), base)

    def test_bad_ids_and_hostnames_are_refused_before_any_request(self):
        fake = self.api()
        for args in (
            record_args(zone="nope"),
            record_args(host=f"https://{HOST}"),
            record_args(tunnel="nope"),
        ):
            with self.subTest(args=args):
                self.assertEqual(self.run_cli(fake, "plan", *args)[0], 1)
        self.assertEqual(fake.calls, [])


class TestWrite(CfdnsCase):
    def test_without_the_hostname_repeated_nothing_is_requested(self):
        fake = self.api()
        code, _, err = self.write(fake, confirm="yes")
        self.assertEqual(code, 1)
        self.assertIn("--confirm must repeat the hostname", err)
        self.assertEqual(fake.calls, [])

    def test_the_confirmed_write_creates_exactly_the_planned_record_once(self):
        fake = self.api(records=filler(3))
        code, out, err = self.write(fake)
        self.assertEqual(code, 0, err)
        self.assertEqual(
            [(p[1], p[2]) for p in fake.posts()],
            [(f"/zones/{ZONE}/dns_records", PLANNED)],
        )
        self.assertEqual(
            (out["written"], out["record"]["name"], out["record"]["content"]),
            (True, HOST, PLANNED["content"]),
        )

    def test_a_clash_writes_nothing(self):
        fake = self.api(
            records=[
                {
                    "id": "x",
                    "type": "CNAME",
                    "name": HOST,
                    "content": "elsewhere.example.net",
                    "proxied": True,
                }
            ]
        )
        code, out, _ = self.write(fake)
        self.assertEqual((code, out["written"]), (4, False))
        self.assertEqual(fake.posts(), [])

    def test_a_record_already_in_place_is_not_written_again(self):
        fake = self.api(records=[{"id": "y", **PLANNED}])
        code, out, _ = self.write(fake)
        self.assertEqual((code, out["written"], out["inPlace"]), (0, False, True))
        self.assertEqual(fake.posts(), [])


class TestConnectors(CfdnsCase):
    def connector(self, cid, ip):
        return {
            "id": cid,
            "version": "2026.10.2",
            "run_at": "2026-10-21T00:00:00Z",
            "conns": [{"origin_ip": ip, "colo_name": "fake01"}],
        }

    def connectors(self, fake):
        return self.run_cli(
            fake, "connectors", "--account-id", ACCOUNT, "--tunnel-id", TUNNEL
        )

    def test_one_machine_is_no_clash(self):
        code, out, err = self.connectors(
            self.api(connectors=[self.connector("a", "192.0.2.1")])
        )
        self.assertEqual(
            (code, out["count"], out["clash"], out["connectors"][0]["originIps"]),
            (0, 1, False, ["192.0.2.1"]),
            err,
        )

    def test_two_machines_running_the_tunnel_are_a_clash(self):
        code, out, _ = self.connectors(
            self.api(
                connectors=[
                    self.connector("a", "192.0.2.1"),
                    self.connector("b", "198.51.100.7"),
                ]
            )
        )
        self.assertEqual((code, out["count"], out["clash"]), (4, 2, True))


if __name__ == "__main__":
    unittest.main()
