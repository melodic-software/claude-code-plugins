# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/surface/schema/*.schema.json plugins/planning/surface/schema.py plugins/planning/surface/question_shape.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs plugins/planning/shared/tests/fixtures/fake-cloudflared.sh automation.json lib/claude_config_dir.py plugins/planning/shared/tests/test_server.py
from __future__ import annotations

import base64
import json
import os
import sys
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
from support import FakeCloudflare, connector, server_log
from test_server_live import ADDRESS, LiveCase, serve_in_thread


class TestSandbox(LiveCase):
    hostname = "proto.sandbox-example.net"
    origin = f"https://{hostname}"

    def setUp(self) -> None:
        super().setUp()
        self.cf = FakeCloudflare(self)
        patch = mock.patch.dict(
            os.environ,
            {"SHARED_CF_API": self.cf.url, "SHARED_LEASE_ORIGIN": self.cf.url},
        )
        patch.start()
        self.addCleanup(patch.stop)
        self.run_file = self.d / "run.token"
        self.api_file = self.d / "api.token"
        token = {"a": "a" * 32, "t": "c0ffee00-0000-4000-8000-000000000001"}
        detached.write_private(
            self.run_file, base64.b64encode(json.dumps(token).encode()).decode()
        )
        detached.write_private(self.api_file, "fake-api-for-tests")
        self.config = self.d / ".shared-live-sandbox.json"
        detached.write_private(
            self.config,
            json.dumps(
                {
                    "hostname": self.hostname,
                    "tokenFile": str(self.run_file),
                    "apiTokenFile": str(self.api_file),
                }
            ),
        )

    def test_folder_routes_the_named_tunnel_and_restarts_on_its_new_port(self) -> None:
        self.app.tunnel_host = "guest.trycloudflare.com"
        watch = self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            lid, rec = self.started()
            self.assertEqual(rec["url"], self.origin)
            self.assertEqual(self.guest_entry(lid)["url"], self.origin)
            self.assertEqual(
                self.runs(),
                [f"tunnel --no-autoupdate run --token-file {self.run_file}"],
            )
            self.assertEqual(
                self.cf.puts[-1][2]["config"]["ingress"][0],
                {
                    "hostname": self.hostname,
                    "service": f"http://127.0.0.1:{rec['server']['port']}",
                },
            )
            srv = rec["server"]
            self.assertTrue(
                detached.stop(srv["pid"], srv["marker"], srv["processStart"])
            )
            watch()
            after = self.record(lid)
            self.assertNotEqual(after["server"]["pid"], rec["server"]["pid"])
            self.assertEqual(self.status(lid)["url"], self.origin)
            self.assertEqual(
                self.cf.puts[-1][2]["config"]["ingress"][0]["service"],
                f"http://127.0.0.1:{after['port']}",
            )
            self.assertEqual(len(self.runs()), 2)

    def test_stopped_connector_can_linger_during_the_next_approval(self) -> None:
        lid, rec = self.started()
        self.assertEqual(self.post("/api/live/stop", {"id": lid}, self.owner)[0], 200)
        self.cf.connections = [connector(rec["connector"])]
        second = self.add_live("Second")
        self.assertEqual(self.approve(second)[0], 200)
        self.assertEqual(self.status(second)["url"], self.origin)
        self.assertNotEqual(self.record(second)["connector"], rec["connector"])

    def test_failed_confirmation_can_be_retried_while_its_connector_lingers(
        self,
    ) -> None:
        lid = self.add()
        with mock.patch.object(self.cf, "raced", {"ingress": []}):
            self.assertEqual(self.approve(lid)[0], 502)
        self.cf.connections = [connector(self.record(lid)["connector"])]
        self.assertEqual(self.approve(lid)[0], 200)
        self.assertEqual(self.status(lid)["url"], self.origin)

    def test_failed_route_preserves_the_previous_connector_for_retry(self) -> None:
        lid = self.add()
        with mock.patch.object(self.cf, "raced", {"ingress": []}):
            self.assertEqual(self.approve(lid)[0], 502)
        previous = self.record(lid)["connector"]
        self.cf.connections = [connector(previous)]
        with mock.patch.object(self.cf, "api_status", 403):
            self.assertEqual(self.approve(lid)[0], 502)
        self.assertEqual(self.record(lid).get("connector"), previous)
        self.assertEqual(self.approve(lid)[0], 200)
        self.assertNotEqual(self.record(lid)["connector"], previous)

    def test_one_origin_cannot_be_claimed_twice(self) -> None:
        lid, rec = self.started()
        second = self.add_live("Second")
        code, _, out = self.approve(second)
        self.assertEqual((code, out.get("error")), (409, "live-busy"))
        self.assertEqual(self.status(second), {"kind": "pending"})
        self.assertEqual(self.status(lid)["url"], self.origin)
        self.assertTrue(tunnel.tunnel_running(rec))
        self.assertEqual(len(self.cf.puts), 1)

    def test_a_second_approval_during_start_cannot_change_ingress(self) -> None:
        first = self.add_live()
        second = self.add_live("Second")
        serve = self.starter.serve
        replies: list[int] = []

        def overlap(entry: dict[str, Any]) -> tuple[int, dict[str, Any] | None]:
            if entry["id"] == first:
                replies.append(self.approve(second)[0])
            return serve(entry)

        with mock.patch.object(self.starter, "serve", side_effect=overlap):
            self.assertEqual(self.approve(first)[0], 200)
        self.assertEqual(replies, [409])
        self.assertEqual(len(self.cf.puts), 1)

    def test_clearing_the_sandbox_closes_its_tunnel_on_watch_or_resume(self) -> None:
        for resume in (False, True):
            with self.subTest(resume=resume):
                config = self.config.read_text(encoding="utf-8")
                lid = self.add_live()
                self.assertEqual(self.approve(lid)[0], 200)
                rec = self.record(lid)
                self.config.unlink()
                if resume:
                    self.starter.resume()
                else:
                    self.starter.watch()
                detached.write_private(self.config, config)
                self.assertEqual(self.status(lid)["kind"], "ended")
                self.assertFalse(tunnel.tunnel_running(rec))

    def check_replaced_token(self, *, resume: bool) -> None:
        config = json.loads(self.config.read_text(encoding="utf-8"))
        other = self.d / "replacement.token"
        detached.write_private(other, self.run_file.read_text(encoding="utf-8"))
        check = self.starter.resume if resume else self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            lid, rec = self.started()
            detached.write_private(
                self.config, json.dumps({**config, "tokenFile": str(other)})
            )
            check()
        self.assertEqual(self.status(lid).get("reason"), "failed")
        self.assertFalse(tunnel.tunnel_running(rec))

    def test_watch_ends_the_connector_when_only_the_token_file_changes(self) -> None:
        self.check_replaced_token(resume=False)

    def test_resume_ends_the_connector_when_only_the_token_file_changes(self) -> None:
        with mock.patch.object(server, "LIVE_RESTARTS", 3):
            self.check_replaced_token(resume=True)

    def test_resume_counts_towards_the_watch_token_failure_limit(self) -> None:
        watch = self.starter.watch
        with (
            mock.patch.object(self.starter, "watch"),
            mock.patch.object(server, "LIVE_RESTARTS", 3),
        ):
            lid, running = self.started()
            self.run_file.unlink()
            for check in (self.starter.resume, watch):
                check()
                self.assertEqual(self.status(lid)["kind"], "running")
                self.assertTrue(tunnel.tunnel_running(running))
                self.assertTrue(tunnel.server_running(running))
            watch()
            self.assertEqual(self.status(lid).get("reason"), "failed")
            self.assertFalse(tunnel.tunnel_running(running))
            self.assertFalse(tunnel.server_running(running))
            self.assertEqual(len(self.runs()), 1)

    def test_resume_ends_on_the_first_unreadable_token_at_limit_one(self) -> None:
        with (
            mock.patch.object(self.starter, "watch"),
            mock.patch.object(server, "LIVE_RESTARTS", 1),
        ):
            lid, running = self.started()
            self.run_file.unlink()
            self.starter.resume()
            self.assertEqual(self.status(lid).get("reason"), "failed")
            self.assertFalse(tunnel.tunnel_running(running))

    def test_watch_counts_only_consecutive_unreadable_token_polls(self) -> None:
        watch = self.starter.watch
        interview = self.d / "interview.token"
        rec = {"url": "https://meet.example.com", "tokenFile": str(interview)}
        ids = {"a": "b" * 32, "t": "c0ffee00-0000-4000-8000-000000000002"}
        detached.write_private(
            interview, base64.b64encode(json.dumps(ids).encode()).decode()
        )
        with (
            mock.patch.object(self.starter, "watch"),
            mock.patch.object(tunnel, "read", return_value=rec),
            mock.patch.object(server, "LIVE_RESTARTS", 3),
        ):
            lid, running = self.started()
            for token in (self.run_file, self.api_file, interview):
                with self.subTest(token=token.name):
                    contents = token.read_text(encoding="utf-8")
                    token.unlink()
                    watch()
                    self.assertEqual(self.status(lid)["kind"], "running")
                    self.assertTrue(tunnel.tunnel_running(running))
                    detached.write_private(token, contents)
                    watch()
            detached.write_private(self.run_file, "")
            for _ in range(2):
                watch()
                self.assertEqual(self.status(lid)["kind"], "running")
            watch()
            self.assertEqual(self.status(lid).get("reason"), "failed")
            self.assertFalse(tunnel.tunnel_running(running))
            self.assertEqual(len(self.runs()), 1)
            self.assertIn("3 of 3", server_log(self.d))

    def test_watch_refuses_proven_conflicts_even_during_a_token_rewrite(self) -> None:
        watch = self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            for conflict in ("site", "tunnel"):
                with self.subTest(conflict=conflict):
                    lid = self.add_live()
                    self.assertEqual(self.approve(lid)[0], 200)
                    running = self.record(lid)
                    self.api_file.unlink()
                    host = self.hostname if conflict == "site" else "meet.example.com"
                    token = self.api_file if conflict == "site" else self.run_file
                    rec = {"url": f"https://{host}", "tokenFile": str(token)}
                    with mock.patch.object(tunnel, "read", return_value=rec):
                        watch()
                    detached.write_private(self.api_file, "fake-api-for-tests")
                    self.assertEqual(self.status(lid).get("reason"), "failed")
                    self.assertFalse(tunnel.tunnel_running(running))

    def test_quick_restart_ignores_a_newly_configured_busy_sandbox(self) -> None:
        config = self.config.read_text(encoding="utf-8")
        self.config.unlink()
        watch = self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            lid, rec = self.started()
            detached.write_private(self.config, config)
            named = self.add_live("Named")
            self.assertEqual(self.approve(named)[0], 200)
            self.assertTrue(
                detached.stop(rec["pid"], rec["marker"], rec["processStart"])
            )
            watch()
            self.assertNotEqual(self.status(lid)["url"], rec["url"])
            self.assertRegex(self.status(lid)["url"], ADDRESS)
            self.assertEqual(self.status(named)["url"], self.origin)
            self.assertEqual(len(self.cf.puts), 1)

    def assert_approval_refused(self, lid: str) -> None:
        code, _, body = self.approve(lid)
        self.assertEqual((code, body.get("error")), (400, "bad-field"))
        self.assertEqual(self.status(lid), {"kind": "pending"})
        self.assertEqual(self.runs(), [])
        self.assertEqual(self.cf.puts, [])

    def test_invalid_config_never_falls_back_to_a_quick_tunnel(self) -> None:
        self.config.write_text("{}", encoding="utf-8")
        self.assert_approval_refused(self.add())

    def test_bad_sandbox_credentials_never_start_a_quick_tunnel(self) -> None:
        lid = self.add()
        for token in (self.api_file, self.run_file):
            with self.subTest(token=token.name):
                contents = token.read_text(encoding="utf-8")
                token.unlink()
                self.assert_approval_refused(lid)
                detached.write_private(token, contents)

    def test_clearing_a_dead_named_connector_cannot_restart_it_as_quick(self) -> None:
        watch = self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            lid, rec = self.started()
            self.assertTrue(
                detached.stop(rec["pid"], rec["marker"], rec["processStart"])
            )
            self.config.unlink()
            watch()
        self.assertEqual(self.status(lid)["kind"], "ended")
        self.assertEqual(len(self.runs()), 1)

    def test_resume_does_not_keep_two_connectors_on_the_same_origin(self) -> None:
        with mock.patch.object(self.starter, "watch"):
            first, rec = self.started()
            second = self.add_live("Second")
            session = self.app.session
            assert isinstance(session, server.session.Session)
            session.approve_live("host", {"id": second})
            session.live_started(second, self.origin)
            tunnel.write_live(self.starter.path(second), {**rec, "id": second})
            self.starter.resume()
        self.assertLessEqual(
            sum(self.status(lid)["kind"] == "running" for lid in (first, second)), 1
        )

    def test_sandbox_cannot_claim_a_retiring_interview_connector(self) -> None:
        rec = {"url": "https://meet.example.com", "tokenFile": str(self.run_file)}
        with mock.patch.object(tunnel, "retired", return_value=rec):
            self.assertEqual(self.approve(self.add())[0], 400)
        self.assertEqual(self.cf.puts, [])

    def test_missing_recorded_interview_token_blocks_approval(self) -> None:
        rec = {"url": "https://meet.example.com", "tokenFile": str(self.d / "missing")}
        with mock.patch.object(tunnel, "read", return_value=rec):
            self.assert_approval_refused(self.add())

    def test_restart_tears_down_the_connector_if_confirmation_raises(self) -> None:
        watch = self.starter.watch
        with mock.patch.object(self.starter, "watch"):
            lid, rec = self.started()
            self.assertTrue(
                detached.stop(rec["pid"], rec["marker"], rec["processStart"])
            )
            with mock.patch.object(
                server.share_cli, "confirm", side_effect=OSError("offline")
            ):
                watch()
            self.assertFalse(tunnel.tunnel_running(self.record(lid)))
            self.assertEqual(len(self.runs()), 2)

    def manual_ingress(self) -> None:
        cfg = json.loads(self.config.read_text(encoding="utf-8"))
        del cfg["apiTokenFile"]
        detached.write_private(self.config, json.dumps(cfg))

    def test_manual_ingress_rejects_a_folder_before_spawning(self) -> None:
        self.manual_ingress()
        lid = self.add()
        code, _, out = self.approve(lid)
        self.assertEqual(
            (code, out.get("error"), out.get("field")), (400, "bad-field", "folder")
        )
        self.assertIn("ephemeral port", out["message"])
        self.assertIn("live_sandbox_api_token_file", out["message"])
        self.assertEqual(self.status(lid), {"kind": "pending"})
        self.assertFalse(self.starter.path(lid).exists())
        self.assertEqual(self.runs(), [])

    def test_manual_ingress_refuses_an_occupied_hostname_before_start(self) -> None:
        self.manual_ingress()
        self.cf.edge = (404, b'{"error":"not-found"}')
        port = serve_in_thread(self, liveserve.Server(self.build)).server_address[1]
        lid = self.add(port=port)
        self.assertEqual(self.approve(lid, attest=True)[0], 502)
        self.assertEqual(self.status(lid), {"kind": "pending"})
        self.assertEqual(self.runs(), [])

    def test_manual_ingress_uses_no_api(self) -> None:
        self.manual_ingress()
        port = serve_in_thread(self, liveserve.Server(self.build)).server_address[1]
        lid, _ = self.started(port=port, attest=True)
        self.assertEqual(self.status(lid)["url"], self.origin)
        self.assertEqual([host for host, _ in self.cf.probes], [self.hostname])
        self.assertEqual(self.cf.api_gets, [])

    def test_attested_port_uses_the_selected_ingress(self) -> None:
        port = serve_in_thread(self, liveserve.Server(self.build)).server_address[1]
        lid, rec = self.started(port=port, attest=True)
        self.assertEqual(self.status(lid)["url"], self.origin)
        self.assertNotIn("server", rec)
        self.assertEqual(
            self.cf.puts[-1][2]["config"]["ingress"][0]["service"],
            f"http://127.0.0.1:{port}",
        )

    def test_wrong_origin_from_named_start_never_reaches_the_session(self) -> None:
        lid = self.add()
        with mock.patch.object(
            tunnel, "_start", return_value={"url": "https://wrong.trycloudflare.com"}
        ):
            self.assertEqual(self.approve(lid)[0], 502)
        self.assertEqual(self.status(lid), {"kind": "pending"})
        self.assertFalse(tunnel.server_running(self.record(lid)))

    def test_same_origin_or_site_as_active_interview_fails_before_routing(self) -> None:
        for host in (self.hostname, "interview.sandbox-example.net"):
            with self.subTest(host=host):
                self.app.tunnel_host = host
                self.assertEqual(self.approve(self.add_live())[0], 400)
                self.assertEqual(self.runs(), [])
                self.assertEqual(self.cf.puts, [])
                self.assertIn("separate site", server_log(self.d))

    def test_configured_interview_tunnel_cannot_be_reused_by_another_name(self) -> None:
        other = self.d / "other.token"
        detached.write_private(other, self.run_file.read_text(encoding="utf-8"))
        rec = {
            "pid": 0,
            "url": "https://meet.example.com",
            "hostname": "meet.example.com",
            "tokenFile": str(other),
        }
        with mock.patch.object(tunnel, "read", return_value=rec):
            self.assertEqual(self.approve(self.add())[0], 400)
        self.assertEqual(self.cf.puts, [])
        self.assertEqual(self.runs(), [])

    def test_route_failure_and_confirmation_race_leave_no_live_process(self) -> None:
        lid = self.add()
        self.cf.api_status = 403
        self.assertEqual(self.approve(lid)[0], 502)
        self.assertEqual(self.runs(), [])
        self.assertIn("its route could not be set", server_log(self.d))
        self.cf.api_status = 200
        with mock.patch.object(self.cf, "raced", {"ingress": []}):
            self.assertEqual(self.approve(lid)[0], 502)
        self.assertIn("its route names nothing", server_log(self.d))
        self.assertEqual(len(self.runs()), 1)
        self.assertFalse(tunnel.tunnel_running(self.record(lid)))
        self.assertFalse(tunnel.server_running(self.record(lid)))
        self.assertEqual(self.status(lid), {"kind": "pending"})

    def test_session_url_policy_is_stricter_than_persisted_state(self) -> None:
        session = self.app.session
        assert isinstance(session, server.session.Session)
        lid = self.add()
        session.approve_live("host", {"id": lid})
        with self.assertRaises(server.DomainError):
            session.live_started(lid, self.origin)
        session.set_live_sandbox_hostname(self.hostname)
        with self.assertRaises(server.DomainError):
            session.live_started(lid, "https://evil.example")
        self.assertTrue(session.live_started(lid, self.origin))
        session.set_live_sandbox_hostname("")
        with self.assertRaises(server.DomainError):
            session.live_moved(lid, self.origin)
        reloaded = server.session.Session.load(self.d / "state.json")
        self.assertEqual(reloaded.state["lives"][0]["status"]["url"], self.origin)
        self.assertTrue(session.live_moved(lid, "https://fresh.trycloudflare.com"))
        self.assertNotIn("tokenFile", json.dumps(session.state))


if __name__ == "__main__":
    unittest.main()
