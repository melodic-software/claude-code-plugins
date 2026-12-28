# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/surface/schema/*.schema.json plugins/planning/surface/schema.py plugins/planning/surface/question_shape.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs plugins/planning/shared/tests/fixtures/fake-cloudflared.sh automation.json lib/claude_config_dir.py
from __future__ import annotations

import http.server
import os
import re
import socket
import stat
import sys
import threading
import time
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

if (_SHARED := str(Path(__file__).resolve().parents[1])) not in sys.path:
    sys.path.insert(0, _SHARED)

import detached
import liveserve
import server
import tunnel
from support import (
    FAKE,
    WINDOWS,
    QuietHandler,
    call,
    raw_head,
    read_to_close,
    tmpdir,
    wait_for,
)
from test_server import ServerCase, text_q

ADDRESS = re.compile(r"^https://fake-[0-9a-f]{12}\.trycloudflare\.com$")
CSP = "default-src 'self'; connect-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'"


def symlink(case, link, target, directory=False):
    try:
        Path(link).symlink_to(target, target_is_directory=directory)
    except (OSError, NotImplementedError) as exc:
        case.skipTest(f"no symlink here: {exc}")


def serve_in_thread(case, httpd):
    threading.Thread(
        target=httpd.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True
    ).start()
    case.addCleanup(httpd.server_close)
    case.addCleanup(httpd.shutdown)
    return httpd


def raw(port, method, target):
    code, headers, body = call(
        port, method, target, headers={"Host": "fake-abc.trycloudflare.com"}
    )
    return code, headers, body or b""


class TestLiveserve(unittest.TestCase):
    def setUp(self):
        base = tmpdir(self)
        self.root = base / "copy"
        (self.root / "sub").mkdir(parents=True)
        (self.root / "empty").mkdir()
        (self.root / "index.html").write_text(
            "<!doctype html><p>home</p>", encoding="utf-8"
        )
        (self.root / "app.js").write_text("console.log(1)", encoding="utf-8")
        (self.root / "sub" / "index.html").write_text("<p>sub</p>", encoding="utf-8")
        (self.root / ".secret").write_text("hidden", encoding="utf-8")
        (self.root / "sub" / ".hidden").write_text("hidden", encoding="utf-8")
        (base / "outside.txt").write_text("outside", encoding="utf-8")
        self.base = base
        self.httpd = serve_in_thread(self, liveserve.Server(self.root))
        self.port = self.httpd.server_address[1]

    def test_it_listens_on_loopback_only(self):
        self.assertEqual(self.httpd.server_address[0], "127.0.0.1")

    def test_get_serves_a_file_with_the_csp_referrer_policy_and_type(self):
        code, h, body = raw(self.port, "GET", "/")
        self.assertEqual((code, body), (200, b"<!doctype html><p>home</p>"))
        self.assertEqual(
            (
                h["Content-Security-Policy"],
                h["Referrer-Policy"],
                h["X-Content-Type-Options"],
            ),
            (CSP, "no-referrer", "nosniff"),
        )
        self.assertEqual(h["Cross-Origin-Opener-Policy"], "same-origin")
        self.assertEqual(h["Content-Type"], "text/html; charset=utf-8")
        self.assertEqual(
            raw(self.port, "GET", "/app.js?v=2")[1]["Content-Type"],
            "text/javascript; charset=utf-8",
        )
        self.assertEqual(raw(self.port, "GET", "/sub/")[2], b"<p>sub</p>")

    def test_head_answers_the_headers_without_the_body(self):
        code, h, body = raw(self.port, "HEAD", "/app.js")
        self.assertEqual((code, h["Content-Length"], body), (200, "14", b""))

    def test_every_other_method_answers_405(self):
        for method in ("POST", "PUT", "DELETE", "OPTIONS", "PATCH", "FOO"):
            with self.subTest(method):
                code, h, _ = raw(self.port, method, "/index.html")
                self.assertEqual((code, h.get("Allow")), (405, "GET, HEAD"))
                self.assertEqual(h["Content-Security-Policy"], CSP)

    def test_a_refused_body_is_no_reset_while_the_client_still_sends_it(self):
        head = raw_head(self.port, "POST / HTTP/1.1", {"Content-Length": 100})
        with socket.create_connection(("127.0.0.1", self.port), timeout=5) as s:
            s.sendall(head)
            self.assertIn(b" 405 ", read_to_close(s).partition(b"\r\n")[0])
            s.sendall(b"x" * 99)
            time.sleep(0.3)
            s.sendall(b"x")

    def test_a_dotfile_answers_404(self):
        for target in (
            "/.secret",
            "/sub/.hidden",
            "/%2esecret",
            "/.git/config",
            "/sub/%2Ehidden",
        ):
            with self.subTest(target):
                self.assertEqual(raw(self.port, "GET", target)[0], 404)

    def test_traversal_answers_404(self):
        for target in (
            "/../outside.txt",
            "/%2e%2e/outside.txt",
            "/sub/../../outside.txt",
            "/..%2foutside.txt",
            "/..%5coutside.txt",
            "/sub/%2e%2e/%2e%2e/outside.txt",
            "http://x/../outside.txt",
            "//outside.txt",
            "/%00",
            "/C:%5cWindows",
            "*",
        ):
            with self.subTest(target):
                code, _, body = raw(self.port, "GET", target)
                self.assertEqual(code, 404, body)
                self.assertNotIn(b"outside", body)

    def test_a_request_body_is_never_read_as_the_next_request(self):
        import socket

        smuggled = b"GET /app.js HTTP/1.1\r\nHost: x\r\n\r\n"
        with socket.create_connection(("127.0.0.1", self.port), timeout=10) as conn:
            conn.sendall(
                b"GET /index.html HTTP/1.1\r\nHost: x\r\nContent-Length: %d\r\n\r\n"
                % len(smuggled)
                + smuggled
            )
            got = b""
            while chunk := conn.recv(65536):
                got += chunk
        self.assertEqual(got.count(b"HTTP/1.1 200"), 1, got)
        self.assertNotIn(b"console.log", got)

    def test_a_folder_is_never_listed(self):
        code, _, body = raw(self.port, "GET", "/empty/")
        self.assertEqual(code, 404)
        self.assertNotIn(b"Directory listing", body)

    def test_a_symlink_inside_the_root_that_points_outside_answers_404(self):
        symlink(self, self.root / "link.txt", self.base / "outside.txt")
        symlink(self, self.root / "linkdir", self.base, directory=True)
        for target in ("/link.txt", "/linkdir/outside.txt"):
            with self.subTest(target):
                self.assertEqual(raw(self.port, "GET", target)[0], 404)

    def test_a_symlink_onto_a_hidden_name_inside_the_root_answers_404(self):
        symlink(self, self.root / "visible", self.root / ".secret")
        self.assertEqual(raw(self.port, "GET", "/visible")[0], 404)


class TestBuildWalk(unittest.TestCase):
    def setUp(self):
        self.src = tmpdir(self) / "build"
        (self.src / "assets").mkdir(parents=True)
        (self.src / "index.html").write_text("<p>a</p>", encoding="utf-8")
        (self.src / "assets" / "app.js").write_text("x", encoding="utf-8")
        self.dest = tmpdir(self) / "live" / "L1"

    def test_it_copies_every_regular_file(self):
        self.assertEqual(liveserve.copy_build(self.src, self.dest), 2)
        self.assertEqual(
            (self.dest / "assets" / "app.js").read_text(encoding="utf-8"), "x"
        )

    @unittest.skipIf(WINDOWS, "file modes are advisory on Windows")
    def test_the_copy_is_private(self):
        liveserve.copy_build(self.src, self.dest)
        self.assertEqual(stat.S_IMODE(self.dest.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE((self.dest / "index.html").stat().st_mode), 0o600)

    def test_a_second_copy_replaces_the_first(self):
        liveserve.copy_build(self.src, self.dest)
        (self.src / "assets" / "app.js").unlink()
        liveserve.copy_build(self.src, self.dest)
        self.assertFalse((self.dest / "assets" / "app.js").exists())

    def refused(self, why):
        with self.assertRaisesRegex(liveserve.BuildRefused, why):
            liveserve.copy_build(self.src, self.dest)
        self.assertFalse(self.dest.exists())

    def test_a_hidden_file_or_folder_is_refused(self):
        (self.src / "assets" / ".env").write_text("TOKEN=x", encoding="utf-8")
        self.refused("hidden name: assets/.env")

    def test_a_symlink_is_refused(self):
        symlink(self, self.src / "secrets.json", tmpdir(self) / "x")
        self.refused("link: secrets.json")

    def test_a_hard_link_is_refused(self):
        secret = self.src.parent / "secret.json"
        secret.write_text('{"owner": "x"}', encoding="utf-8")
        try:
            os.link(secret, self.src / "a.txt")
        except OSError as exc:
            self.skipTest(f"no hard link here: {exc}")
        self.refused("hard link: a.txt")

    def test_a_windows_reparse_point_reads_as_a_link(self):
        regular = stat.S_IFREG | 0o600
        self.assertTrue(
            liveserve._linked(mock.Mock(st_mode=regular, st_file_attributes=0x400))
        )
        self.assertFalse(
            liveserve._linked(mock.Mock(st_mode=regular, st_file_attributes=0))
        )

    def test_a_folder_symlink_is_refused(self):
        symlink(self, self.src / "data", tmpdir(self), directory=True)
        self.refused("link: data")

    @unittest.skipIf(WINDOWS or not hasattr(os, "mkfifo"), "no FIFO here")
    def test_a_fifo_is_refused(self):
        os.mkfifo(self.src / "pipe")
        self.refused("not a file or a folder: pipe")

    def test_too_many_bytes_or_files_are_refused(self):
        with mock.patch.object(liveserve, "MAX_BYTES", 4):
            self.refused("more than 0 MB")
        with mock.patch.object(liveserve, "MAX_FILES", 1):
            self.refused("more than 1 files")


class LiveCase(ServerCase):
    def setUp(self):
        super().setUp()
        self.args = self.d / "cf-args.txt"
        patcher = mock.patch.dict(
            os.environ,
            {
                "SHARED_CLOUDFLARED": FAKE,
                "FAKE_CF_ARGS": str(self.args),
                "SHARED_TUNNEL_SECONDS": "10",
            },
        )
        patcher.start()
        self.addCleanup(patcher.stop)
        self.starter = self.app.live_starter = server.QuickTunnelStarter(self.app)
        self.addCleanup(
            lambda: (
                self.app.shutdown(),
                tunnel.sweep_live(self.d, every=True, reason="stopped"),
            )
        )
        code, _, out = self.post(
            "/api/session/settings",
            {"prototypeTiers": ["screenshot", "snapshot", "live"]},
            self.owner,
        )
        self.assertEqual(code, 200, out)
        self.build = self.d / "staging" / "r1" / "live"
        self.build.mkdir(parents=True)
        (self.build / "index.html").write_text(
            "<!doctype html><p>first build</p>", encoding="utf-8"
        )

    def add_live(self, label: str = "Checkout app", **target: Any) -> str:
        code, _, out = self.ops(
            {
                "op": "add-live",
                "label": label,
                **(target or {"folder": str(self.build)}),
            }
        )
        self.assertEqual(code, 200, out)
        return out["results"][0]["id"]

    def add(self, **target: Any) -> str:
        lid = self.add_live(**target)
        proto = {
            **text_q("Q1"),
            "format": {
                "kind": "prototype",
                "lookAt": "The basket.",
                "variants": [
                    {
                        "id": "v-1",
                        "label": "A",
                        "live": {"id": lid, "path": "/?variant=A"},
                    },
                    {
                        "id": "v-2",
                        "label": "B",
                        "live": {"id": lid, "path": "/?variant=B"},
                    },
                ],
            },
        }
        code, _, out = self.ops({"op": "open-round", "questions": [proto]})
        self.assertEqual(code, 200, out)
        return lid

    def approve(self, lid: str, **extra: Any) -> tuple[int, dict[str, str], Any]:
        return self.post("/api/live/approve", {"id": lid, **extra}, self.owner)

    def runs(self):
        return (
            self.args.read_text(encoding="utf-8").splitlines()
            if self.args.exists()
            else []
        )

    def record(self, lid: str) -> dict[str, Any]:
        rec = tunnel.read_live(tunnel.live_path(self.d, lid))
        assert rec is not None
        return rec

    def status(self, lid: str) -> dict[str, Any]:
        return next(
            e["status"] for e in self.app.session.state["lives"] if e["id"] == lid
        )

    def started(
        self, attest: bool | None = None, **target: Any
    ) -> tuple[str, dict[str, Any]]:
        lid = self.add(**target)
        extra = {} if attest is None else {"attest": attest}
        self.assertEqual(self.approve(lid, **extra)[0], 200)
        return lid, self.record(lid)

    def assert_ends(self, lid, reason, seconds=15):
        self.assertTrue(
            wait_for(lambda: self.status(lid)["kind"] == "ended", seconds),
            self.status(lid),
        )
        self.assertEqual(self.status(lid)["reason"], reason)

    def guest_entry(self, lid: str) -> dict[str, Any]:
        guest = self.join("Ann")[1]
        lives = self.get("/api/state", guest)[2]["lives"]
        return next(e for e in lives if e["id"] == lid)


class TestStart(LiveCase):
    def test_approve_starts_one_tunnel_and_one_static_server_and_the_entry_gets_the_address(
        self,
    ):
        lid = self.add()
        code, _, out = self.approve(lid)
        self.assertEqual(code, 200, out)
        rec = self.record(lid)
        self.assertRegex(self.status(lid)["url"], ADDRESS)
        self.assertEqual(rec["url"], self.status(lid)["url"])
        port = rec["server"]["port"]
        self.assertEqual(
            self.runs(), [f"tunnel --no-autoupdate --url http://127.0.0.1:{port}"]
        )
        self.assertTrue(tunnel.tunnel_running(rec) and tunnel.server_running(rec))
        code, h, body = call(port, "GET", "/")
        self.assertEqual(
            (code, body, h["Content-Security-Policy"]),
            (200, b"<!doctype html><p>first build</p>", CSP),
        )

    def test_the_static_server_serves_the_copy_made_at_approve_never_the_staging_folder(
        self,
    ):
        lid, rec = self.started()
        (self.build / "index.html").write_text(
            "<p>changed after approve</p>", encoding="utf-8"
        )
        (self.build / "new.html").write_text("<p>new</p>", encoding="utf-8")
        port = rec["server"]["port"]
        self.assertEqual(
            call(port, "GET", "/")[2], b"<!doctype html><p>first build</p>"
        )
        self.assertEqual(call(port, "GET", "/new.html")[0], 404)
        self.assertTrue((self.d / server.LIVE_COPIES / lid / "index.html").is_file())

    @unittest.skipIf(WINDOWS, "file modes are advisory on Windows")
    def test_the_record_is_private(self):
        lid = self.add()
        self.assertEqual(self.approve(lid)[0], 200)
        self.assertEqual(
            stat.S_IMODE(tunnel.live_path(self.d, lid).stat().st_mode), 0o600
        )
        self.assertEqual(stat.S_IMODE((self.d / tunnel.LIVE_DIR).stat().st_mode), 0o700)

    def test_a_build_folder_that_gained_a_link_or_a_hidden_name_since_add_live_is_refused_at_approve(
        self,
    ):
        lid = self.add()
        (self.build / ".env").write_text("TOKEN=x", encoding="utf-8")
        code, _, out = self.approve(lid)
        self.assertEqual(
            (code, out["error"], out.get("field")), (400, "bad-field", "folder"), out
        )
        self.assertEqual((self.status(lid), self.runs()), ({"kind": "pending"}, []))

    def test_a_tunnel_that_prints_no_address_leaves_nothing_running_and_the_entry_waiting(
        self,
    ):
        lid = self.add()
        with mock.patch.dict(
            os.environ, {"FAKE_CF_NOURL": "1", "SHARED_TUNNEL_SECONDS": "1"}
        ):
            code, _, out = self.approve(lid)
        self.assertEqual((code, out["error"]), (502, "live-failed"), out)
        rec = self.record(lid)
        self.assertFalse(tunnel.tunnel_running(rec) or tunnel.server_running(rec))
        self.assertEqual(self.status(lid), {"kind": "pending"})

    def test_a_record_that_cannot_be_written_leaves_no_static_server_running(self):
        lid = self.add()
        served = []
        real = self.starter.serve
        self.starter.serve = lambda entry, fresh=True: (
            served.append(real(entry, fresh)) or served[-1]
        )
        with mock.patch.object(tunnel, "write_live", side_effect=OSError("disk full")):
            code, _, out = self.approve(lid)
        self.assertEqual((code, out["error"]), (502, "live-failed"), out)
        _, srv = served[0]
        self.assertFalse(detached.alive(srv["pid"], srv["marker"], srv["processStart"]))
        self.assertEqual((self.status(lid), self.runs()), ({"kind": "pending"}, []))

    def test_stop_ends_the_tunnel_and_the_static_server(self):
        lid, before = self.started()
        self.assertEqual(self.post("/api/live/stop", {"id": lid}, self.owner)[0], 200)
        rec = self.record(lid)
        self.assertFalse(tunnel.tunnel_running(before))
        self.assertFalse(tunnel.server_running(before))
        self.assertEqual((rec["reason"], rec["pid"]), ("stopped", before["pid"]))
        self.assertIn("endedAt", rec)
        self.assertFalse((self.d / server.LIVE_COPIES / lid).exists())


class TestControlListener(unittest.TestCase):
    def test_control_listener_requires_both_identity_fields(self) -> None:
        for body in (b'{"pid":1}', b'{"dataDir":"here"}'):
            with self.subTest(body=body):
                control, _ = self.probe("application/json", body=body)
                self.assertFalse(control)

    def probe(
        self,
        content_type: str,
        *,
        body: bytes | None = None,
        status: int = 200,
        slow_headers: bool = False,
    ) -> tuple[bool, float]:
        done = threading.Event()

        class Reply(QuietHandler):
            def do_GET(self) -> None:  # noqa: N802  # outside-limit: http.server dispatches to do_<METHOD>, https://docs.python.org/3/library/http.server.html
                if self.path != "/api/ping":
                    self.send_error(404)
                    return
                if body is not None:
                    self.answer(status, body, content_type)
                    return
                try:
                    if slow_headers:
                        self.wfile.write(b"HTTP/1.1 200 OK\r\nX-Slow: ")
                    else:
                        self.send_response(status)
                        self.send_header("Content-Type", content_type)
                        self.send_header("Content-Length", "1000")
                        self.end_headers()
                    for _ in range(28):
                        if done.wait(0.05):
                            return
                        self.wfile.write(b" ")
                except OSError:
                    pass

        httpd = serve_in_thread(
            self, http.server.ThreadingHTTPServer(("127.0.0.1", 0), Reply)
        )
        try:
            start = time.monotonic()
            return server.control_listener(httpd.server_port), time.monotonic() - start
        finally:
            done.set()

    def test_streaming_responses_cannot_extend_the_ping_deadline(self) -> None:
        for status, content_type, slow_headers, limit in (
            (200, "text/event-stream", False, 0.5),
            (503, "application/json", False, 0.5),
            (200, "application/json", False, 1.0),
            (200, "application/json", True, 1.0),
        ):
            with self.subTest(
                status=status, content_type=content_type, headers=slow_headers
            ):
                control, elapsed = self.probe(
                    content_type, status=status, slow_headers=slow_headers
                )
                self.assertFalse(control)
                self.assertLess(elapsed, limit)

    def test_only_small_json_pings_identify_a_control_listener(self) -> None:
        ping = b'{"pid":1,"dataDir":"here"}'
        for padding, content_type, expected in (
            (b"", "application/json; charset=utf-8", True),
            (b"", "text/event-stream", False),
            (b" " * 4096, "application/json", False),
        ):
            with self.subTest(content_type=content_type, size=len(padding)):
                control, _ = self.probe(content_type, body=ping + padding)
                self.assertEqual(control, expected)


class TestPorts(LiveCase):
    def check_rebound(self, *, resume: bool) -> None:
        port = self.dev_server().server_address[1]
        check = self.starter.resume if resume else self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            lid, rec = self.started(port=port, attest=True)
            with mock.patch.object(server, "control_listener", return_value=True):
                check()
        self.assertEqual(self.status(lid)["kind"], "ended")
        self.assertEqual(self.status(lid)["reason"], "failed")
        self.assertFalse(tunnel.tunnel_running(rec))
        self.assertEqual(self.record(lid)["reason"], "failed")

    def test_watch_ends_a_port_rebound_to_control(self) -> None:
        self.check_rebound(resume=False)

    def test_resume_ends_a_port_rebound_to_control(self) -> None:
        self.check_rebound(resume=True)

    def dev_server(self):
        return serve_in_thread(
            self,
            http.server.ThreadingHTTPServer(
                ("127.0.0.1", 0), http.server.SimpleHTTPRequestHandler
            ),
        )

    def test_a_port_answering_the_session_bridge_ping_is_refused_at_approve(self):
        other = server.App(tmpdir(self), watch_tunnel=False)
        other.serve()
        self.addCleanup(other.shutdown)
        lid = self.add(port=other.control_port)
        code, _, out = self.approve(lid, attest=True)
        self.assertEqual(
            (code, out["error"], out.get("field")), (400, "bad-field", "port"), out
        )
        self.assertIn("control listener", out["message"])
        self.assertEqual((self.status(lid), self.runs()), ({"kind": "pending"}, []))

    def test_the_sessions_own_ports_are_refused_by_the_starter_too(self):
        for port in (self.app.guest_port, self.app.control_port):
            with self.subTest(port=port), self.assertRaises(server.DomainError) as ctx:
                self.starter.check_port(port)
            self.assertEqual(ctx.exception.details.get("field"), "port")

    def test_a_port_whose_server_went_away_ends_so_the_next_server_there_is_never_exposed(
        self,
    ):
        dev = self.dev_server()
        port = dev.server_address[1]
        lid, rec = self.started(attest=True, port=port)
        dev.shutdown()
        dev.server_close()
        self.assert_ends(lid, "failed")
        self.assertFalse(tunnel.tunnel_running(rec))
        self.assertEqual(len(self.runs()), 1)

    def test_an_attested_port_gets_a_tunnel_only_and_its_server_keeps_running_after_stop(
        self,
    ):
        port = self.dev_server().server_address[1]
        lid, rec = self.started(attest=True, port=port)
        self.assertNotIn("server", rec)
        self.assertEqual(
            self.runs(), [f"tunnel --no-autoupdate --url http://127.0.0.1:{port}"]
        )
        self.assertEqual(self.post("/api/live/stop", {"id": lid}, self.owner)[0], 200)
        self.assertFalse(tunnel.tunnel_running(rec))
        self.assertEqual(call(port, "GET", "/")[0] // 100, 2)


class TestTeardownRetry(unittest.TestCase):
    def setUp(self) -> None:
        self.app = mock.Mock(
            dir=tmpdir(self), _live_lock=threading.Lock(), _live_begun={}
        )
        self.starter = server.QuickTunnelStarter(self.app)
        self.entries: list[dict[str, Any]] = [
            {
                "id": lid,
                "target": {"kind": "folder"},
                "status": {
                    "kind": "running",
                    "url": f"https://{lid.lower()}.trycloudflare.com",
                },
            }
            for lid in ("L1", "L2")
        ]
        self.app.session.live_entries.return_value = self.entries
        for entry in self.entries:
            lid = entry["id"]
            tunnel.write_live(
                self.starter.path(lid), {"id": lid, "url": entry["status"]["url"]}
            )

    def test_watch_retries_teardown_without_skipping_other_entries(self) -> None:
        for entry in self.entries:
            lid = entry["id"]
            self.app._live_begun[lid] = entry
            tunnel.write_live(self.starter.path(lid), {"id": lid, "reason": "stopped"})
        with mock.patch.object(
            tunnel, "end_live", side_effect=[OSError("busy"), None, None]
        ) as end:
            self.starter.watch()
            self.assertEqual(list(self.app._live_begun), ["L1"])
            self.app.session.live_ended.assert_called_once_with("L2", "stopped")
            self.starter.watch()
            self.assertEqual(self.app._live_begun, {})
            self.assertEqual(
                [c.args[0].stem for c in end.call_args_list], ["L1", "L2", "L1"]
            )

    def test_resume_keeps_supervising_after_a_teardown_failure(self) -> None:
        tunnel.write_live(
            self.starter.path("L1"), {"id": "L1", "url": "https://invalid.example"}
        )
        with (
            mock.patch.object(tunnel, "tunnel_running", return_value=True),
            mock.patch.object(tunnel, "server_running", return_value=True),
            mock.patch.object(tunnel, "end_live", side_effect=[OSError("busy"), None]),
        ):
            self.starter.resume()
            self.assertIn("L2", self.app._live_begun)
            self.starter.watch()
            self.app.session.live_ended.assert_called_once_with("L1", "failed")
            self.assertEqual(list(self.app._live_begun), ["L2"])


class TestSupervision(LiveCase):
    def test_a_killed_cloudflared_is_restarted_with_a_new_address_and_no_new_approve(
        self,
    ):
        lid, before = self.started()
        self.assertTrue(detached.stop(*tunnel._identity(before)))
        url = wait_for(
            lambda: (
                self.status(lid).get("url") != before["url"]
                and self.status(lid).get("url")
            ),
            20,
        )
        self.assertRegex(url or "", ADDRESS)
        self.assertEqual(self.status(lid)["kind"], "running")
        rec = self.record(lid)
        self.assertEqual(
            (rec["url"], rec["server"]["pid"]), (url, before["server"]["pid"])
        )
        self.assertEqual(len(self.runs()), 2)
        self.assertEqual(self.guest_entry(lid)["url"], url)

    def test_a_killed_static_server_is_restarted_on_the_same_copy_behind_a_new_tunnel(
        self,
    ):
        lid, before = self.started()
        srv = before["server"]
        self.assertTrue(detached.stop(*tunnel._server(before)))
        self.assertTrue(
            wait_for(lambda: self.status(lid).get("url") != before["url"], 20)
        )
        rec = self.record(lid)
        self.assertNotEqual(rec["server"]["pid"], srv["pid"])
        self.assertFalse(tunnel.tunnel_running(before))
        self.assertEqual(
            call(rec["server"]["port"], "GET", "/")[2],
            b"<!doctype html><p>first build</p>",
        )

    def test_a_stop_from_outside_the_server_is_never_undone_by_a_restart(self):
        lid, before = self.started()
        tunnel.end_live(tunnel.live_path(self.d, lid), "stopped")
        self.assert_ends(lid, "stopped")
        self.assertEqual(len(self.runs()), 1)
        self.assertFalse(tunnel.tunnel_running(before) or tunnel.server_running(before))

    def test_past_the_restart_limit_the_entry_ends_and_nothing_runs(self):
        lid, before = self.started()
        with (
            mock.patch.object(server, "LIVE_RESTARTS", 2),
            mock.patch.object(server, "LIVE_BACKOFF", 0.1),
            mock.patch.dict(
                os.environ, {"FAKE_CF_NOURL": "1", "SHARED_TUNNEL_SECONDS": "1"}
            ),
        ):
            detached.stop(*tunnel._identity(before))
            self.assert_ends(lid, "failed", 30)
        self.assertEqual(len(self.runs()), 3)
        rec = self.record(lid)
        self.assertFalse(
            tunnel.tunnel_running(rec)
            or tunnel.server_running(rec)
            or tunnel.server_running(before)
        )
        self.assertNotIn("url", self.guest_entry(lid))


class TestServerRestart(LiveCase):
    def reopen(self):
        self.app.shutdown()
        self.app = server.App(self.d, watch_tunnel=False)
        self.addCleanup(self.app.shutdown)

    def test_a_restart_takes_back_a_running_live_prototype(self):
        lid, before = self.started()
        self.reopen()
        self.assertIn(lid, self.app._live_begun)
        self.assertEqual(self.status(lid)["url"], before["url"])
        self.assertTrue(tunnel.tunnel_running(before) and tunnel.server_running(before))

    def test_after_a_crash_an_entry_whose_processes_are_gone_ends(self):
        lid, before = self.started()
        detached.stop(*tunnel._identity(before))
        detached.stop(*tunnel._server(before))
        self.reopen()
        self.assertEqual(
            (self.status(lid)["kind"], self.status(lid)["reason"]), ("ended", "failed")
        )
        self.assertIn("endedAt", self.record(lid))
        self.assertNotIn(lid, self.app._live_begun)

    def test_an_entry_the_server_stopped_while_it_started_waits_for_approve_again(self):
        lid = self.add()
        with self.app.session._tx() as st:
            st["lives"][0]["status"] = {"kind": "starting", "approvedAt": 1.0}
        self.reopen()
        self.assertEqual(self.status(lid), {"kind": "pending"})


class TestControlRoute(LiveCase):
    def control(self, body):
        return call(
            self.app.control_port,
            "POST",
            "/api/live/stop",
            body,
            {"X-Shared-Token": self.app.hub.token},
        )

    def test_live_stop_with_an_id_ends_one_and_without_ends_every_one(self):
        first = self.add()
        second = self.add_live("Second")
        self.assertEqual(self.approve(first)[0], 200)
        code, _, out = self.control({"id": first})
        self.assertEqual((code, out["ended"]), (200, [first]), out)
        self.assertEqual(self.status(second)["kind"], "pending")
        code, _, out = self.control({})
        self.assertEqual((code, out["ended"]), (200, [second]), out)
        self.assertFalse(tunnel.tunnel_running(self.record(first)))

    def test_the_route_needs_the_control_token(self):
        lid = self.add()
        code, _, _ = call(self.app.control_port, "POST", "/api/live/stop", {"id": lid})
        self.assertIn(code, (401, 403))
        self.assertEqual(self.status(lid), {"kind": "pending"})

    def test_status_lists_the_lives(self):
        lid = self.add()
        code, _, out = call(
            self.app.control_port,
            "GET",
            "/api/status",
            headers={"X-Shared-Token": self.app.hub.token},
        )
        self.assertEqual(
            (code, out["lives"]),
            (200, [{"id": lid, "label": "Checkout app", "status": "pending"}]),
            out,
        )


class TestAddLiveRefusals(LiveCase):
    def refused(self, folder):
        code, _, out = self.ops(
            {"op": "add-live", "label": "App", "folder": str(folder)}
        )
        self.assertEqual(
            (code, out["error"], out.get("field")), (400, "bad-field", "folder"), out
        )
        self.assertNotIn("lives", self.app.session.state)

    def test_a_folder_holding_a_symlink_is_refused(self):
        symlink(self, self.build / "secrets.json", self.d / ".shared-secrets.json")
        self.refused(self.build)

    def test_a_folder_holding_a_hidden_name_is_refused(self):
        (self.build / "assets").mkdir()
        (self.build / "assets" / ".env").write_text("x", encoding="utf-8")
        self.refused(self.build)

    def test_a_folder_outside_the_data_folder_is_refused(self):
        outside = tmpdir(self) / "staging" / "build"
        outside.mkdir(parents=True)
        (outside / "index.html").write_text("x", encoding="utf-8")
        self.refused(outside)


if __name__ == "__main__":
    unittest.main()
