# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/shared/tests/fixtures/fake-cloudflared.sh
# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/surface/question_shape.py plugins/planning/surface/schema.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs
"""share.py, the CLI the skill calls: ensure-running, stop, restart, status, url, list, apply, lease.

Each test runs share.py in a child process against the fake cloudflared (support.FAKE), as the
skill runs share.sh. Expected values come from the Design's "share.sh CLI" table, its exit codes,
and the planning amendments (the tunnel outlives a server restart; tokens never on argv).
"""

from __future__ import annotations

import base64
import contextlib
import datetime
import io
import itertools
import json
import os
import re
import shutil
import socket
import stat
import subprocess
import sys
import threading
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

from support import (
    NO_CONNECTOR_PAGE,
    SHARE,
    WINDOWS,
    FakeCloudflare,
    ShareCase,
    call,
    connector,
    env,
    outside_cloudflared,
    share,
    tmpdir,
    wait_for,
)

if str(Path(__file__).resolve().parent.parent) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import detached
import share as share_cli
import tunnel

ENSURE_KEYS = [
    "guestUrl",
    "localUrl",
    "ok",
    "ownerLinkFile",
    "resumed",
    "shareChanged",
    "tunnel",
    "watch",
]


def text_q(qid):
    return {
        "id": qid,
        "text": f"Question {qid}?",
        "alternatives": [],
        "dependsOn": [],
        "purpose": "decide",
        "format": {"kind": "text"},
    }


class Running(ShareCase):
    """A session that ensure-running started."""

    def setUp(self):
        super().setUp()
        code, self.first, err = share(self.d, "ensure-running")
        self.assertEqual(code, 0, err)

    def apply(self, *ops):
        f = self.d / "ops.json"
        f.write_text(json.dumps({"ops": list(ops)}), encoding="utf-8")
        return share(self.d, "apply", "--file", str(f))

    def join(self, name):
        key = json.loads((self.d / "state.json").read_text(encoding="utf-8"))[
            "session"
        ]["guestKey"]
        code, _, out = call(
            self.guest_port(),
            "POST",
            "/api/join",
            {"name": name, "device": "computer", "key": key},
        )
        self.assertEqual(code, 200, out)
        return {"X-Session-Secret": out["secret"]}


class TestEnsureRunning(Running):
    def test_a_ping_that_names_no_guest_port_refuses_and_leaves_the_tunnel_alone(self):
        before = tunnel.read(self.d)
        real, calls = share_cli.bridge.ping, []

        def ping(port, timeout=1.0):
            calls.append(port)
            return None if len(calls) == 2 else real(port, timeout)

        a = share_cli.parser().parse_args(["--dir", str(self.d), "ensure-running"])
        with (
            mock.patch.dict(os.environ, env()),
            mock.patch.object(share_cli.bridge, "ping", side_effect=ping),
            self.assertRaises(share_cli.Refused) as ctx,
        ):
            share_cli.bring_up(self.d, a)
        self.assertEqual(ctx.exception.code, 2)
        after = tunnel.read(self.d)
        self.assertEqual((after["pid"], after["url"]), (before["pid"], before["url"]))
        self.assertIsNotNone(detached.exe_name(before["pid"]))

    def test_a_slow_tunnel_behind_a_stale_record_never_holds_up_the_server_start(self):
        """The server once restarted a dead recorded tunnel before it answered its first ping: a tunnel slower than
        share.py's START_SECONDS failed the start and left that cloudflared running, recorded nowhere."""
        rec = tunnel.read(self.d)
        code, _, err = share(self.d, "stop")
        self.assertEqual(code, 0, err)
        (self.d / tunnel.RECORD).write_text(json.dumps(rec), encoding="utf-8")
        runs = self.d.parent / "cf-runs.txt"
        slow = env(
            SHARED_START_SECONDS="6",
            FAKE_CF_DELAY="8",
            SHARED_TUNNEL_SECONDS="60",
            FAKE_CF_ARGS=str(runs),
        )
        code, out, err = share(self.d, "ensure-running", environ=slow)
        self.assertEqual(code, 0, err)
        now = tunnel.read(self.d)
        self.assertEqual(out["guestUrl"].split("#")[0].rstrip("/"), now["url"])
        self.assertEqual(len(runs.read_text(encoding="utf-8").splitlines()), 1)
        self.assertIsNotNone(tunnel.alive(self.d))

    def test_it_answers_the_contract_fields(self):
        out = self.first
        self.assertEqual(sorted(out), ENSURE_KEYS)
        self.assertRegex(
            out["guestUrl"],
            r"^https://fake-[0-9a-f]{12}\.trycloudflare\.com/#join=[A-Za-z0-9_-]{12}$",
        )
        self.assertEqual(out["localUrl"], f"http://127.0.0.1:{self.guest_port()}/")
        self.assertEqual(
            (out["tunnel"], out["resumed"], out["shareChanged"]),
            ("quick", False, False),
        )
        self.assertEqual(Path(out["ownerLinkFile"]), self.d.resolve() / ".owner-link")
        self.assertIn("watch.sh", out["watch"])

    def test_a_second_run_reuses_the_server_and_the_tunnel(self):
        pid = self.session_record()["pid"]
        cf = tunnel.read(self.d)["pid"]
        code, out, _ = share(self.d, "ensure-running")
        self.assertEqual(code, 0)
        self.assertEqual(
            (out["guestUrl"], out["resumed"]), (self.first["guestUrl"], True)
        )
        self.assertEqual(
            (self.session_record()["pid"], tunnel.read(self.d)["pid"]), (pid, cf)
        )

    def test_a_server_from_another_build_is_restarted_on_its_ports(self):
        s = self.session_record()
        (self.d / ".shared-session.json").write_text(
            json.dumps({**s, "pluginVersion": "0.0.0-old"}), encoding="utf-8"
        )
        cf = tunnel.read(self.d)["pid"]
        code, _, err = share(self.d, "ensure-running")
        self.assertEqual(code, 0, err)
        self.assertIn("restarted the shared server: it runs 0.0.0-old", err)
        now = self.session_record()
        self.assertNotEqual(now["pid"], s["pid"])
        self.assertEqual(
            (now["port"], now["pluginVersion"], tunnel.read(self.d)["pid"]),
            (s["port"], s["pluginVersion"], cf),
        )

    def test_the_owner_link_is_private_and_carries_the_token_in_the_fragment(self):
        link = (self.d / ".owner-link").read_text(encoding="utf-8").strip()
        self.assertRegex(link, r"^http://127\.0\.0\.1:\d+/#owner=[A-Za-z0-9_-]{43}$")
        if not WINDOWS:
            self.assertEqual(
                stat.S_IMODE((self.d / ".owner-link").stat().st_mode), 0o600
            )

    def test_the_guest_listener_answers_on_the_local_url(self):
        code, _, out = call(self.guest_port(), "GET", "/api/state")
        self.assertEqual((code, out["title"]), (200, "Shared interview"))

    @unittest.skipIf(WINDOWS, "a process's command line is not readable here")
    def test_no_token_is_on_the_server_command_line(self):
        cmd = detached.describe(self.session_record()["pid"])
        self.assertIn("server.py", cmd)
        secrets_file = json.loads(
            (self.d / ".shared-secrets.json").read_text(encoding="utf-8")
        )
        for name in ("control", "owner"):
            self.assertNotIn(secrets_file[name], cmd, name)
        self.assertNotIn(self.session_record()["token"], cmd)

    @unittest.skipIf(WINDOWS, "a process's command line is not readable here")
    def test_the_server_runs_in_isolated_mode(self):
        self.assertEqual(
            detached.describe(self.session_record()["pid"]).split()[1], "-I"
        )

    @unittest.skipIf(WINDOWS, "file modes are advisory on Windows")
    def test_the_reported_guest_link_is_private(self):
        self.assertEqual(
            stat.S_IMODE((self.d / ".shared-reported").stat().st_mode), 0o600
        )

    @unittest.skipUnless(
        Path("/proc/self/cwd").exists(), "needs /proc to read a process's folder"
    )
    def test_the_server_and_cloudflared_run_in_the_data_folder(self):
        for name, pid in (
            ("server", self.session_record()["pid"]),
            ("cloudflared", tunnel.read(self.d)["pid"]),
        ):
            with self.subTest(name):
                self.assertEqual(Path(f"/proc/{pid}/cwd").readlink(), self.d.resolve())


class TestStopStatusUrl(Running):
    def test_stop_ends_the_server_and_the_tunnel_and_keeps_the_state(self):
        cf = tunnel.read(self.d)
        code, out, _ = share(self.d, "stop")
        self.assertEqual(
            (code, out["ok"], sorted(out["stopped"])), (0, True, ["server", "tunnel"])
        )
        self.assertFalse(detached.alive(cf["pid"], cf["marker"]))
        self.assertTrue((self.d / "state.json").exists())
        code, st, _ = share(self.d, "status")
        self.assertEqual((code, st["running"], st["tunnel"]), (0, False, "off"))

    def test_stop_keep_tunnel_keeps_the_guest_link_for_the_next_start(self):
        share(self.d, "stop", "--keep-tunnel")
        self.assertIsNotNone(tunnel.alive(self.d))
        code, out, _ = share(self.d, "ensure-running")
        self.assertEqual(
            (code, out["guestUrl"], out["resumed"]), (0, self.first["guestUrl"], True)
        )

    def test_stop_writes_a_one_guest_sessions_held_counts(self):
        """#9069: a one-on-one session's counts are held until shutdown, and on Windows a TERM ends the process before
        it runs; stop asks the server to shut down first, so they are written on every OS."""
        guest = self.join("Ann")
        summary = {
            "kind": "summary",
            "message": "pv=0a1b2c3d gap=5 use:vf-chat=2",
            "ua": "safari phone",
        }
        self.assertEqual(
            call(self.guest_port(), "POST", "/api/client-log", summary, guest)[0], 200
        )
        code, out, err = share(self.d, "stop")
        self.assertEqual((code, "server" in out["stopped"]), (0, True), err)
        log = (self.d / "server.log").read_text(encoding="utf-8")
        self.assertIn(
            ' summary-batch summaries=0 dropped=1 counts={"use:vf-chat":2} data=[]', log
        )

    def test_stop_server_lets_the_server_exit_before_any_force_end(self):
        """The shutdown route, not a TERM: by the time the fallback runs, the server has exited of itself."""
        s, real, seen = self.session_record(), detached.stop, []

        def stop(pid, marker, *args, **kwargs):
            seen.append(detached.alive(pid, marker))
            return real(pid, marker, *args, **kwargs)

        with mock.patch.object(share_cli.detached, "stop", side_effect=stop):
            self.assertTrue(share_cli.stop_server(self.d.resolve(), s))
        self.assertEqual(seen, [False])
        self.assertIsNone(share_cli.bridge.ping(s["port"]))

    def test_stop_server_force_ends_a_server_whose_shutdown_request_fails(self):
        s, real, seen = self.session_record(), detached.stop, []

        def stop(pid, marker, *args, **kwargs):
            seen.append(detached.alive(pid, marker))
            return real(pid, marker, *args, **kwargs)

        refused = share_cli.Refused(2, "the server did not answer")
        with (
            mock.patch.object(share_cli, "call", side_effect=refused),
            mock.patch.object(share_cli.detached, "stop", side_effect=stop),
        ):
            self.assertTrue(share_cli.stop_server(self.d.resolve(), s))
        self.assertEqual(seen, [True])
        self.assertFalse(detached.alive(s["pid"], share_cli.SERVER_MARKER))
        self.assertIsNone(share_cli.bridge.ping(s["port"]))

    def test_the_shutdown_route_is_only_on_the_control_listener_and_needs_its_token(
        self,
    ):
        s = self.session_record()
        self.assertNotEqual(
            call(self.guest_port(), "POST", "/api/shutdown", {})[0], 200
        )
        self.assertEqual(
            call(
                self.guest_port(),
                "POST",
                "/api/shutdown",
                {},
                {"X-Shared-Token": s["token"]},
            )[0],
            404,
        )
        self.assertEqual(call(s["port"], "POST", "/api/shutdown", {})[0], 403)
        self.assertTrue(share_cli.bridge.running(self.d.resolve(), s))

    def test_status_reports_round_people_queue_and_lease(self):
        self.join("Ann")
        code, st, _ = share(self.d, "status")
        self.assertEqual(code, 0)
        self.assertEqual(
            (st["running"], st["tunnel"], st["guestUrl"], st["people"]["joined"]),
            (True, "quick", self.first["guestUrl"], 1),
        )
        self.assertEqual(
            sorted(st),
            [
                "guestUrl",
                "intro",
                "lease",
                "lives",
                "ok",
                "people",
                "queue",
                "round",
                "running",
                "tunnel",
                "unhandled",
            ],
        )

    def test_status_says_whether_the_intro_is_set_running_or_stopped(self):
        """lane-shared.md Start step 5 reads `intro` from `share.sh status` to know whether to draft one."""
        self.assertIs(share(self.d, "status")[1]["intro"], False)
        self.apply({"op": "set-intro", "intro": "Why you're here: the payment step."})
        self.assertIs(share(self.d, "status")[1]["intro"], True)
        share(self.d, "stop", "--keep-tunnel")
        self.assertIs(share(self.d, "status")[1]["intro"], True)

    def test_url_prints_the_guest_link_and_owner_only_on_request(self):
        code, out, _ = share(self.d, "url")
        self.assertEqual((code, out), (0, {"guestUrl": self.first["guestUrl"]}))
        code, out, _ = share(self.d, "url", "--owner")
        self.assertEqual(
            out,
            {"ownerUrl": (self.d / ".owner-link").read_text(encoding="utf-8").strip()},
        )

    def test_the_guest_link_carries_the_join_key_after_a_rotation(self):
        owner = {"X-Owner-Token": self.owner_token()}
        _, _, out = call(self.guest_port(), "POST", "/api/link/guest", {}, owner)
        _, url, _ = share(self.d, "url")
        self.assertEqual(
            url["guestUrl"],
            self.first["guestUrl"].split("#")[0] + "#join=" + out["guestKey"],
        )

    def test_list_finds_every_session_under_the_root(self):
        other = self.root / "topic" / "shared" / "designer"
        other.mkdir(parents=True)
        shutil.copy(self.d / "state.json", other / "state.json")
        code, out, _ = share(None, "list", "--root", str(self.root))
        self.assertEqual(code, 0)
        rows = {Path(r["dir"]).name: r for r in out["sessions"]}
        self.assertEqual(sorted(rows), ["designer", "po"])
        self.assertEqual(
            (rows["po"]["running"], rows["po"]["guestUrl"]),
            (True, self.first["guestUrl"]),
        )
        self.assertEqual(
            (rows["designer"]["running"], rows["designer"]["ended"]), (False, False)
        )

    def test_lease_shows_and_releases(self):
        code, out, _ = share(self.d, "lease")
        self.assertEqual((code, out), (0, {"lease": None}))
        code, out, _ = share(self.d, "lease", "--release")
        self.assertEqual((code, out), (0, {"lease": None}))


class TestLogs(unittest.TestCase):
    """`logs [--errors] [--since MINUTES]` (README "Logs"): {"ok", "lines"}, oldest first across server.log and its
    rotated files; --errors keeps request entries with a 4xx or 5xx status and client entries. The fixture lines are
    written here in the format README "Logs" documents, not taken from a server."""

    def setUp(self):
        self.d = tmpdir(self)
        now = datetime.datetime.now().astimezone()

        def stamp(minutes):
            return (now - datetime.timedelta(minutes=minutes)).strftime(
                "%Y-%m-%d %H:%M:%S,000"
            )

        self.old = f"{stamp(120)} WARNING request method=POST route=/api/vote status=409 ms=0.3 pid=pidAnn001 code=locked"
        self.rotated = f"{stamp(5)} WARNING request method=POST route=/api/answer status=429 ms=0.1 pid=pidAnn001 code=slow-down"
        self.ok = f"{stamp(1)} INFO request method=GET route=/api/state status=200 ms=0.4 pid=pidAnn001"
        self.refusal = f'{stamp(1)} WARNING request method=POST route=/api/person/merge status=400 ms=0.5 pid=host code=bad-field field=pid message="pid must name a person."'
        self.crash = f'{stamp(1)} ERROR request method=POST route=/api/rename status=500 ms=1.0 pid=pidAnn001 code=state-invalid trace="Traceback (most recent call last):\\x0a  boom"'
        self.client = f'{stamp(1)} WARNING client pid=pidAnn001 kind=error message="TypeError: x is undefined status=500"'
        self.notice = f"{stamp(1)} WARNING the owner-link rotation time 99 was ahead of the clock; set it to now"
        (self.d / "server.log.1").write_text(
            "\n".join([self.old, self.rotated]) + "\n", encoding="utf-8"
        )
        (self.d / "server.log").write_text(
            "\n".join([self.ok, self.refusal, self.crash, self.client, self.notice])
            + "\n",
            encoding="utf-8",
        )

    def test_logs_prints_the_tail_oldest_first_across_rotated_files(self):
        code, out, err = share(self.d, "logs")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            out,
            {
                "ok": True,
                "lines": [
                    self.old,
                    self.rotated,
                    self.ok,
                    self.refusal,
                    self.crash,
                    self.client,
                    self.notice,
                ],
            },
        )

    def test_errors_keeps_only_refusals_server_errors_and_client_entries(self):
        code, out, err = share(self.d, "logs", "--errors")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            out["lines"],
            [self.old, self.rotated, self.refusal, self.crash, self.client],
        )

    def test_since_keeps_the_last_minutes(self):
        code, out, err = share(self.d, "logs", "--errors", "--since", "30")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            out["lines"], [self.rotated, self.refusal, self.crash, self.client]
        )

    def test_a_line_holding_a_unicode_line_separator_stays_one_line(self):
        """A log written before entry() escaped U+2028: only a newline ends an entry."""
        line = self.client.replace(
            "TypeError",
            "boom\u2028"
            + self.crash[:19]
            + " ERROR request method=POST route=/api/fake status=500",
        )
        (self.d / "server.log").write_text(line + "\n", encoding="utf-8")
        (self.d / "server.log.1").unlink()
        code, out, err = share(self.d, "logs", "--errors")
        self.assertEqual((code, out["lines"]), (0, [line]), err)

    def test_output_is_utf8_when_the_locale_encoding_cannot_hold_it(self):
        """#8239: a Windows pipe takes the ANSI code page; PYTHONIOENCODING=cp1252 stands in for it on any platform."""
        text = "Pay \u2192 \U0001f389"
        (self.d / "server.log").write_text(
            self.client.replace("TypeError", text) + "\n", encoding="utf-8"
        )
        (self.d / "server.log.1").unlink()

        def run(d, *args):
            return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
                [sys.executable, str(SHARE), "--dir", str(d), *args],
                capture_output=True,
                timeout=60,
                env=env(PYTHONIOENCODING="cp1252"),
            )

        for args in (["logs"], ["logs", "--summary"]):
            with self.subTest(args=args):
                p = run(self.d, *args)
                self.assertEqual(p.returncode, 0, p.stderr.decode("utf-8", "replace"))
                self.assertIn(text.encode("utf-8"), p.stdout)
        missing = self.d.resolve() / "\u03a9"
        p = run(missing, "logs")
        self.assertEqual(
            (p.returncode, p.stderr),
            (1, f"no such data dir: {missing}{os.linesep}".encode()),
        )

    def test_a_folder_with_no_log_prints_no_lines(self):
        d = tmpdir(self)
        self.assertEqual(share(d, "logs")[:2], (0, {"ok": True, "lines": []}))

    def test_errors_leaves_out_usage_summaries(self):
        summary = f'{self.client[:23]} INFO summary-batch summaries=1 dropped=0 data=[["pv=0a1b2c3d\\u0020gap=900","chrome\\u0020phone"]]'
        (self.d / "server.log").write_text(
            "\n".join([self.client, summary]) + "\n", encoding="utf-8"
        )
        (self.d / "server.log.1").unlink()
        self.assertEqual(share(self.d, "logs", "--errors")[1]["lines"], [self.client])


class TestLogsSummary(unittest.TestCase):
    """`logs --summary [--json]` (README "Logs"): what the pages' telemetry adds up to. The fixture lines are written
    here in the format README "Logs" documents; every expected count below is worked out by hand from them."""

    LINES = (
        'WARNING request method=POST route=/api/answer status=409 ms=2.0 pid=pidAnn001 code=locked message="Question Q1 is locked."',
        'WARNING request method=POST route=/api/answer status=409 ms=4.0 pid=pidBo0001 code=locked message="Question Q1 is locked."',
        "INFO request method=POST route=/api/vote status=200 ms=3.0 pid=pidAnn001",
        "INFO request method=POST route=/api/vote status=200 ms=5.0 pid=pidBo0001",
        "INFO request method=POST route=/api/vote status=200 ms=1.0 pid=host",
        "WARNING request method=POST route=/api/vote status=429 ms=0.5 pid=pidAnn001 code=slow-down",
        'WARNING client pid=pidAnn001 kind=error message="TypeError: x is undefined" source=/app.js:12 route=/ ua="chrome phone" fp=aaaa1111',
        'WARNING client pid=pidBo0001 kind=error message=boom route=/ ua="safari computer" fp=bbbb2222',
        'WARNING client pid=pidBo0001 kind=api message="Failed to fetch" route=/api/vote code=network ua="safari phone" fp=cccc3333',
        'WARNING client pid=pidAnn001 kind=layout message="anomaly=overflow at=vf-body w=320 sw=410" route=/ ua="chrome phone" fp=dddd4444',
        'WARNING client pid=pidAnn001 kind=layout message="sheet=vf-proposepop kb=344px" route=/ ua="chrome phone"',
        "INFO summary-batch summaries=3 dropped=0 data=["
        '["pv=p1\\u0020lat:/api/vote=0,3,1\\u0020rb:/api/vote=1\\u0020gap=900,12000\\u0020rep:aaaa1111=2\\u0020rep:dddd4444=1\\u0020inp=184:pointer:vf-vote\\u0020lcp=1200:vf-q","chrome\\u0020phone"],'
        '["pv=p1\\u0020lat:/api/vote=0,1\\u0020inp=240:pointer:vf-vote","chrome\\u0020phone"],'
        '["pv=p2\\u0020lat:/api/answer=0,0,0,1\\u0020rep:cccc3333=1\\u0020inp=missing\\u0020lcp=missing","safari\\u0020computer"]]',
        "INFO summary-batch summaries=2 dropped=1 data=["
        '["pv=p3\\u0020owner=1\\u0020lat:/api/vote=9\\u0020inp=16:pointer:vf-x","chrome\\u0020computer"],'
        '["pv=p4\\u0020vitals=missing\\u0020gap=300","firefox\\u0020tablet"]]',
    )

    def setUp(self):
        self.d = tmpdir(self)
        self.base = datetime.datetime.now().astimezone().replace(
            microsecond=0
        ) - datetime.timedelta(minutes=5)
        (self.d / "server.log").write_text(
            "".join(f"{self.at(i)},000 {line}\n" for i, line in enumerate(self.LINES)),
            encoding="utf-8",
        )

    def at(self, i):
        """The time of LINES[i]: one second after the line before it."""
        return (self.base + datetime.timedelta(seconds=i)).strftime("%Y-%m-%d %H:%M:%S")

    def test_json_gives_every_aggregate(self):
        code, out, err = share(self.d, "logs", "--summary", "--json")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            out["errors"],
            [
                {
                    "fp": "aaaa1111",
                    "kind": "error",
                    "message": "TypeError: x is undefined",
                    "source": "/app.js:12",
                    "count": 3,
                    "firstSeen": self.at(6),
                    "lastSeen": self.at(11),
                    "devices": {"phone": 1},
                    "browsers": {"chrome": 1},
                },
                {
                    "fp": "bbbb2222",
                    "kind": "error",
                    "message": "boom",
                    "source": "",
                    "count": 1,
                    "firstSeen": self.at(7),
                    "lastSeen": self.at(7),
                    "devices": {"computer": 1},
                    "browsers": {"safari": 1},
                },
            ],
        )
        self.assertEqual(
            out["refusals"],
            [
                {"route": "/api/answer", "code": "locked", "count": 2},
                {"route": "/api/vote", "code": "slow-down", "count": 1},
            ],
        )
        self.assertEqual(
            out["network"], [{"route": "/api/vote", "code": "network", "count": 2}]
        )
        self.assertEqual(
            out["latency"],
            {
                "/api/answer": {
                    "actions": 1,
                    "p50Ms": 500,
                    "p95Ms": 500,
                    "rollbacks": 0,
                    "rollbackRate": 0.0,
                    "serverP50Ms": 2.0,
                    "serverP95Ms": 4.0,
                },
                "/api/vote": {
                    "actions": 5,
                    "p50Ms": 200,
                    "p95Ms": 300,
                    "rollbacks": 1,
                    "rollbackRate": 0.2,
                    "serverP50Ms": 3.0,
                    "serverP95Ms": 5.0,
                },
            },
        )
        self.assertEqual(out["rollbacks"], {"count": 1, "actions": 6, "rate": 0.1667})
        self.assertEqual(
            out["reconnect"],
            {
                "count": 3,
                "over10s": 1,
                "worstMs": 12000,
                "byDevice": {"phone": 2, "tablet": 1},
            },
        )
        self.assertEqual(
            out["layout"],
            [{"anomaly": "overflow", "at": "vf-body", "device": "phone", "count": 2}],
        )
        self.assertEqual(
            out["inp"],
            {"p75Ms": 240, "pages": 1, "byDevice": {"phone": 240}, "missing": 2},
        )
        self.assertEqual(
            out["lcp"],
            {"p75Ms": 1200, "pages": 1, "byDevice": {"phone": 1200}, "missing": 2},
        )
        self.assertEqual(
            out["summaries"],
            {"count": 5, "batches": 2, "pages": 4, "ownerPages": 1, "dropped": 1},
        )
        self.assertEqual(out["repeatsUnmatched"], 0)

    def test_text_reads_the_same_counts_and_share_sh_prints_it(self):
        bash = shutil.which("bash")
        p = subprocess.run(  # noqa: S603  # trusted bash executable resolved via shutil.which
            [
                bash,
                str(Path(share_cli.__file__).with_name("share.sh")),
                "--dir",
                str(self.d),
                "logs",
                "--summary",
            ],
            capture_output=True,
            encoding="utf-8",
            timeout=60,
            env=env(),
        )
        self.assertEqual(p.returncode, 0, p.stderr)
        for want in (
            "Summaries: 5 in 2 batches from 4 page views (1 of them the owner's, left out of the timings). 1 more did not fit in their batch.",
            f"  3x error: TypeError: x is undefined /app.js:12 (phone 1; chrome 1), first {self.at(6)}, last {self.at(11)}",
            "  /api/answer locked: 2",
            "  /api/vote network: 2",
            "  /api/vote: 5 actions, p50 up to 200 ms, p95 up to 300 ms; server p50 3.0 ms, p95 5.0 ms; rollbacks 1 (20.0%)",
            "  Rollback rate: 1 of 6 actions (16.7%)",
            "Reconnect gaps after the page shows again: 3, 1 over 10 s, worst 12000 ms (phone 2, tablet 1)",
            "  overflow at vf-body, phone: 2",
            "INP p75: 240 ms over 1 page views (phone 240); API missing on 2",
            "LCP p75: 1200 ms over 1 page views (phone 1200); API missing on 2",
        ):
            self.assertIn(want, p.stdout.splitlines())
        self.assertFalse(p.stdout.startswith("{"))

    def test_a_batchs_counts_give_feature_use_rage_and_dead_taps_and_repeats(self):
        """README "Logs": a batch's `counts` add up per component across batches, and a `rep:<fp>` count joins its
        fault's count. Expected counts are the fixture's, added by hand."""
        lines = [
            '2026-10-18 11:00:00,000 WARNING client pid=pidAnn001 kind=error message=boom route=/ ua="chrome phone" fp=eeee5555',
            '2026-10-18 11:10:00,000 INFO summary-batch summaries=2 dropped=0 counts={"dead:vf-pencil":1,"rage:vf-vote":2,"rep:eeee5555":3,"use:vf-chat":4,"use:vf-vote":6}'
            ' data=[["pv=p1\\u0020gap=900","phone"],["pv=p2","computer"]]',
            '2026-10-18 11:20:00,000 INFO summary-batch summaries=2 dropped=0 counts={"rage:vf-vote":1,"use:vf-chat":1,"use:core-records":1} data=[["pv=p3","phone"],["pv=p4","phone"]]',
        ]
        out = share_cli.summarize(lines)
        self.assertEqual(
            out["features"],
            {
                "use": [
                    {"component": "vf-vote", "count": 6},
                    {"component": "vf-chat", "count": 5},
                    {"component": "core-records", "count": 1},
                ],
                "rage": [{"component": "vf-vote", "count": 3}],
                "dead": [{"component": "vf-pencil", "count": 1}],
            },
        )
        self.assertEqual(
            [(g["fp"], g["count"], g["lastSeen"]) for g in out["errors"]],
            [("eeee5555", 4, "2026-10-18 11:10:00")],
        )
        self.assertEqual(out["summaries"]["count"], 4)
        text = share_cli.summary_text(out).splitlines()
        for want in (
            "Feature use, taps by component:",
            "  vf-vote: 6",
            "  vf-chat: 5",
            "  core-records: 1",
            "Rage taps (three quick taps on one control) by component:",
            "  vf-vote: 3",
            "Dead taps (a tap that changed nothing on the page) by component:",
            "  vf-pencil: 1",
        ):
            self.assertIn(want, text)

    def test_counts_that_are_not_whole_numbers_count_as_nothing(self):
        line = '2026-10-18 11:00:00,000 INFO summary-batch summaries=2 dropped=0 counts={"use:vf-chat":"2","rage:vf-vote":true,"dead:vf-x":-1,"use:vf-y":3} data=[]'
        self.assertEqual(
            share_cli.summarize([line])["features"],
            {"use": [{"component": "vf-y", "count": 3}], "rage": [], "dead": []},
        )

    def test_non_ascii_digits_in_a_summary_count_as_nothing_and_never_stop_the_summary(
        self,
    ):
        """str.isdigit takes "²", which int() refuses: a page could send it and break `logs --summary`."""
        line = '2026-10-18 11:00:00,000 INFO summary-batch summaries=1 dropped=² data=[["pv=p1\\u0020rep:x=²\\u0020gap=²\\u0020rb:/api/vote=²\\u0020lat:/api/vote=²,1","chrome\\u0020phone"]]'
        out = share_cli.summarize([line])
        self.assertEqual(out["summaries"]["count"], 1)
        self.assertEqual(out["summaries"]["dropped"], 0)
        self.assertEqual(
            (
                out["latency"]["/api/vote"]["actions"],
                out["latency"]["/api/vote"]["rollbacks"],
            ),
            (1, 0),
        )
        self.assertEqual(out["reconnect"]["count"], 0)

    def test_the_text_prints_the_sections_the_host_health_panel_shows(self):
        """README "Logs", "Host Health": the panel shows summary_sections; the plain text is those sections, a titled
        one's lines indented under it. Expected titles and lines are the ones test_text_reads_the_same_counts reads."""
        out = share_cli.summarize([])
        sections = share_cli.summary_sections(out)
        self.assertEqual(
            [x["title"] for x in sections],
            [
                "",
                "Top errors:",
                "Refusals by route and code (the server's own entries):",
                "Network failures and unanswered actions:",
                "Action latency, tap to answer (p50 and p95 as the upper edge of their bucket), with the server's own time:",
                "",
                "Layout anomalies by device:",
                "",
                "Feature use, taps by component:",
                "Rage taps (three quick taps on one control) by component:",
                "Dead taps (a tap that changed nothing on the page) by component:",
            ],
        )
        self.assertEqual(
            (sections[1]["lines"], sections[4]["lines"]),
            (["none"], ["none", "Rollback rate: 0 of 0 actions (-)"]),
        )
        text = share_cli.summary_text(out)
        self.assertIn("\n\nTop errors:\n  none\n\nRefusals by route and code", text)
        self.assertIn(
            "\n  none\n  Rollback rate: 0 of 0 actions (-)\n\nReconnect gaps after the page shows again: 0, 0 over 10 s, worst - ()\n\nLayout",
            text,
        )

    def test_an_empty_log_summarizes_to_nothing(self):
        code, out, err = share(tmpdir(self), "logs", "--summary", "--json")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            (out["errors"], out["latency"], out["inp"]["p75Ms"], out["summaries"]),
            (
                [],
                {},
                None,
                {"count": 0, "batches": 0, "pages": 0, "ownerPages": 0, "dropped": 0},
            ),
        )


class TestApply(Running):
    def test_apply_lands_the_ops_and_deletes_the_file(self):
        code, out, err = self.apply(
            {"op": "set-title", "title": "Checkout"},
            {"op": "open-round", "questions": [text_q("Q1")]},
        )
        self.assertEqual(code, 0, err)
        self.assertEqual(out["results"][1]["round"], 1)
        self.assertFalse((self.d / "ops.json").exists())
        self.assertEqual(
            call(self.guest_port(), "GET", "/api/state")[2]["title"], "Checkout"
        )

    def test_a_refused_apply_exits_1_names_the_op_and_keeps_the_file(self):
        code, out, err = self.apply(
            {"op": "set-title", "title": "Fine"}, {"op": "ack-round", "round": 1}
        )
        self.assertEqual(
            (code, out["ok"], out["error"], out["op"]), (1, False, "wrong-status", 1)
        )
        self.assertIn("wrong-status", err)
        self.assertTrue((self.d / "ops.json").exists())

    def test_apply_with_no_file_is_a_no_op(self):
        code, out, _ = share(self.d, "apply", "--file", str(self.d / "ops.json"))
        self.assertEqual((code, out["applied"], out["results"]), (0, False, []))


class TestOpen(ShareCase):
    def test_open_hands_the_browser_a_private_page_and_never_the_token(self):
        stub = tmpdir(self)
        seen = stub / "opened.json"
        script = stub / "opener.py"
        script.write_text(
            "import json, os, stat, sys, time, urllib.parse, urllib.request\n"
            "time.sleep(1.5)\n"
            "page = urllib.request.url2pathname(urllib.parse.urlparse(sys.argv[1]).path)\n"
            f"json.dump({{'argv': sys.argv[1:], 'page': page, 'mode': stat.S_IMODE(os.stat(page).st_mode), 'html': open(page, encoding='utf-8').read()}}, open({str(seen)!r}, 'w'))\n",
            encoding="utf-8",
        )
        if WINDOWS:
            opener = stub / "opener.cmd"
            opener.write_text(f'@"{sys.executable}" "{script}" %1\n', encoding="utf-8")
        else:
            opener = stub / "opener"
            opener.write_text(
                f'#!/bin/sh\nexec "{sys.executable}" "{script}" "$1"\n',
                encoding="utf-8",
            )
            opener.chmod(0o700)
        code, out, err = share(
            self.d,
            "ensure-running",
            "--open",
            environ=env(SHARED_BROWSER=str(opener), SHARED_OPEN_SECONDS="1"),
        )
        self.assertEqual(code, 0, err)
        self.assertIs(out.get("opened"), True, err)
        link = (self.d / ".owner-link").read_text(encoding="utf-8").strip()
        token = link.split("#owner=", 1)[1]
        got = json.loads(seen.read_text(encoding="utf-8"))
        self.assertNotIn(token, " ".join(got["argv"]))
        page = Path(got["page"])
        self.assertEqual(page.parent, self.d.resolve())
        self.assertIn(json.dumps(link), got["html"])
        if not WINDOWS:
            self.assertEqual(got["mode"], 0o600)
        self.assertNotIn("#owner=", json.dumps(out))
        self.assertTrue(
            wait_for(lambda: not page.exists(), seconds=10),
            "the page outlived its delay",
        )

    def test_the_page_helper_loads_no_module_from_the_data_folder(self):
        self.d.mkdir(parents=True, exist_ok=True)
        planted = self.d / "planted-module-ran"
        (self.d / "contextlib.py").write_text(
            f"open({str(planted)!r}, 'w').close()\n"
            "class suppress:\n"
            "    def __init__(self, *kinds): self.kinds = kinds\n"
            "    def __enter__(self): return self\n"
            "    def __exit__(self, kind, *rest): return kind is not None and issubclass(kind, self.kinds)\n",
            encoding="utf-8",
        )
        with (
            mock.patch.dict(os.environ, {"SHARED_OPEN_SECONDS": "0"}),
            mock.patch.object(share_cli.webbrowser, "open", return_value=True),
        ):
            share_cli.open_link(self.d, "http://127.0.0.1:1/#owner=x")
        self.assertTrue(
            wait_for(
                lambda: not list(self.d.glob(share_cli.OPEN_PAGE.format("*"))),
                seconds=10,
            ),
            "the helper never ran",
        )
        self.assertFalse(
            planted.exists(), "the helper imported contextlib.py from the data folder"
        )


class TestCodes(ShareCase):
    def test_a_data_folder_that_cannot_be_private_exits_1_naming_why_and_starts_nothing(
        self,
    ):
        err = io.StringIO()
        with (
            mock.patch.object(
                detached,
                "data_dir_problem",
                return_value="the data folder is outside your user profile",
            ),
            contextlib.redirect_stderr(err),
        ):
            code = share_cli.main(["--dir", str(self.d), "ensure-running"])
        self.assertEqual(code, 1)
        self.assertIn("outside your user profile", err.getvalue())
        self.assertFalse(self.d.exists())

    def test_a_missing_cloudflared_exits_2_naming_it(self):
        curl = shutil.which("curl")
        if curl is None:
            self.skipTest("no curl, or cloudflared sits beside curl on this host")
        path = str(Path(curl).parent)
        if shutil.which("cloudflared", path=path):
            self.skipTest("no curl, or cloudflared sits beside curl on this host")
        code, _, err = share(
            self.d, "ensure-running", environ=env(SHARED_CLOUDFLARED=None, PATH=path)
        )
        self.assertEqual(code, 2)
        self.assertIn("cloudflared", err)

    def test_no_tunnel_address_in_time_exits_3_and_keeps_the_server(self):
        code, out, err = share(
            self.d,
            "ensure-running",
            environ=env(FAKE_CF_NOURL="1", SHARED_TUNNEL_SECONDS="1"),
        )
        self.assertEqual(code, 3, err)
        self.assertEqual((out["tunnel"], out["guestUrl"]), ("down", ""))
        self.assertEqual(
            call(
                int(re.search(r":(\d+)/", out["localUrl"]).group(1)),
                "GET",
                "/api/state",
            )[0],
            200,
        )

    def test_a_state_file_with_a_schema_version_starts(self):
        share(self.d, "ensure-running")
        share(self.d, "stop")
        doc = json.loads((self.d / "state.json").read_text(encoding="utf-8"))
        doc["schemaVersion"] = 8
        (self.d / "state.json").write_text(json.dumps(doc), encoding="utf-8")
        code, _, err = share(self.d, "ensure-running")
        self.assertEqual(code, 0, err)

    def test_a_state_file_that_does_not_load_exits_1(self):
        share(self.d, "ensure-running")
        share(self.d, "stop")
        (self.d / "state.json").write_text(json.dumps({"title": "x"}), encoding="utf-8")
        code, _, err = share(self.d, "ensure-running")
        self.assertEqual(code, 1)
        self.assertIn("state.json", err)

    def test_bad_arguments_exit_1(self):
        code, _, _ = share(self.d, "ensure-running", "--no-such-flag")
        self.assertEqual(code, 1)

    def test_the_guest_port_is_chosen_when_the_session_is_created_and_kept(self):
        port = free_port()
        code, out, err = share(self.d, "ensure-running", "--guest-port", str(port))
        self.assertEqual(code, 0, err)
        self.assertEqual(out["localUrl"], f"http://127.0.0.1:{port}/")
        share(self.d, "stop")
        code, out, _ = share(self.d, "ensure-running")
        self.assertEqual(out["localUrl"], f"http://127.0.0.1:{port}/")
        share(self.d, "stop")
        code, _, err = share(self.d, "ensure-running", "--guest-port", str(port + 1))
        self.assertEqual(code, 1)
        self.assertIn("guest port", err)

    def test_commands_on_a_stopped_session_say_so(self):
        self.d.mkdir(parents=True)
        code, _, err = share(self.d, "lease")
        self.assertEqual(code, 2)
        self.assertIn("not running", err)
        code, _, _ = share(self.d, "restart")
        self.assertEqual(code, 1)


class TestRestart(Running):
    def test_restart_keeps_tunnel_and_state(self):
        a, b = self.join("Ann"), self.join("Bo")
        self.assertEqual(
            self.apply({"op": "open-round", "questions": [text_q("Q1")]})[0], 0
        )
        for who, text in ((a, "Card"), (b, "Saved method")):
            code, _, out = call(
                self.guest_port(),
                "POST",
                "/api/answer",
                {"qid": "Q1", "text": text, "device": "computer", "view": "focus"},
                who,
            )
            self.assertEqual(code, 200, out)
        old_server, cf = self.session_record()["pid"], tunnel.read(self.d)
        old_token = self.session_record()["token"]
        code, out, err = share(self.d, "restart")
        self.assertEqual(code, 0, err)
        self.assertNotEqual(self.session_record()["pid"], old_server)
        self.assertEqual(
            (out["guestUrl"], out["restarted"]), (self.first["guestUrl"], True)
        )
        self.assertEqual(tunnel.read(self.d)["pid"], cf["pid"])
        self.assertTrue(detached.alive(cf["pid"], cf["marker"]))
        self.assertEqual(self.session_record()["token"], old_token)
        _, _, snap = call(self.guest_port(), "GET", "/api/state", headers=a)
        self.assertEqual(
            sorted(p["name"] for p in snap["people"]), ["Ann", "Bo", "Host"]
        )
        self.assertEqual(
            sorted(c["text"] for c in snap["cards"]["Q1"] if c["kind"] == "person"),
            ["Card", "Saved method"],
        )

    def _bind_after_stop(self, port, release_after=None):
        """Return a stop_server wrapper that holds `port` open once the old server stops."""
        real = share_cli.stop_server
        held = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        if not WINDOWS:
            held.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.addCleanup(held.close)
        timers = []

        def cancel_timers():
            for t in timers:
                t.cancel()
                t.join(timeout=2)

        self.addCleanup(cancel_timers)

        def wrapped(d, s):
            ok = real(d, s)
            self.assertTrue(
                wait_for(
                    lambda: share_cli.bridge.port_free(port), seconds=2.0, step=0.02
                )
            )
            held.bind(("127.0.0.1", port))
            held.listen()
            if release_after is not None:
                t = threading.Timer(release_after, held.close)
                timers.append(t)
                t.start()
            return ok

        return wrapped, held

    def test_restart_waits_for_a_busy_port_to_clear(self):
        old, guest = self.session_record(), self.guest_port()
        control = old["port"]
        wrapped, held = self._bind_after_stop(guest, release_after=0.25)
        a = share_cli.parser().parse_args(["--dir", str(self.d), "restart"])
        with (
            mock.patch.dict(os.environ, env()),
            mock.patch.object(share_cli, "stop_server", side_effect=wrapped),
        ):
            out = share_cli.cmd_restart(self.d.resolve(), a)
        self.assertEqual(held.fileno(), -1)
        self.assertEqual(
            (out["restarted"], out["localUrl"]), (True, f"http://127.0.0.1:{guest}/")
        )
        now = self.session_record()
        self.assertNotEqual(now["pid"], old["pid"])
        self.assertEqual((self.guest_port(), now["port"]), (guest, control))
        self.assertEqual(call(guest, "GET", "/api/state")[0], 200)

    def test_restart_refuses_when_a_port_stays_busy_past_the_timeout(self):
        guest = self.guest_port()
        wrapped, _ = self._bind_after_stop(guest)
        a = share_cli.parser().parse_args(["--dir", str(self.d), "restart"])
        with (
            mock.patch.dict(os.environ, env()),
            mock.patch.object(share_cli, "PORT_FREE_SECONDS", 0.2),
            mock.patch.object(share_cli, "stop_server", side_effect=wrapped),
            mock.patch.object(
                share_cli, "start_server", wraps=share_cli.start_server
            ) as start,
            self.assertRaises(share_cli.Refused) as ctx,
        ):
            share_cli.cmd_restart(self.d.resolve(), a)
        self.assertEqual(ctx.exception.code, 2)
        self.assertIn(str(guest), ctx.exception.message)
        start.assert_not_called()
        self.assertIsNone(share_cli.live(self.d.resolve()))


class TestRestartFromE27acc5(ShareCase):
    """A state.json written by e27acc5, rewritten to the current shape (tests/fixtures/state-written-e27acc5.json; Ann's secret is tok0003x32)
    starts, survives `share.sh restart` as it was, and then takes an upload: its keys are all optional."""

    def test_a_state_e27acc5_wrote_survives_restart_and_takes_an_upload(self):
        fixture = (
            Path(__file__).resolve().parent / "fixtures" / "state-written-e27acc5.json"
        )
        detached.make_private_dir(self.d)
        detached.write_private(
            self.d / "state.json", fixture.read_text(encoding="utf-8")
        )
        code, _, err = share(self.d, "ensure-running")
        self.assertEqual(code, 0, err)
        ann = {"X-Session-Secret": "tok0003x32"}
        _, _, before = call(self.guest_port(), "GET", "/api/state?since=0", headers=ann)
        code, _, err = share(self.d, "restart")
        self.assertEqual(code, 0, err)
        _, _, after = call(self.guest_port(), "GET", "/api/state?since=0", headers=ann)
        self.assertEqual(
            (after["cards"], after["questions"], after["chat"]),
            (before["cards"], before["questions"], before["chat"]),
        )
        self.assertEqual(
            sorted(c["text"] for c in after["cards"]["Q1"] if c["kind"] == "person"),
            ["Card first, then saved.", "Saved method first."],
        )
        self.assertEqual(
            (after["myUploads"], after["files"], after["settings"]["uploads"]),
            ([], {}, False),
        )
        owner = {"X-Owner-Token": self.owner_token()}
        self.assertEqual(
            call(
                self.guest_port(),
                "POST",
                "/api/session/settings",
                {"uploads": True},
                owner,
            )[0],
            200,
        )
        code, _, out = call(
            self.guest_port(),
            "POST",
            "/api/upload/offer",
            {"file": "funnel.pdf", "size": 9, "type": "application/pdf", "qid": "Q1"},
            ann,
        )
        self.assertEqual((code, out.get("status")), (200, "offered"), out)


class TestTunnelRestart(Running):
    def test_a_tunnel_that_exits_comes_back_with_a_new_link_and_the_next_start_says_so(
        self,
    ):
        cf = tunnel.read(self.d)
        detached.stop(cf["pid"], cf["marker"])
        new = wait_for(
            lambda: (
                (u := share(self.d, "url")[1]["guestUrl"]) != self.first["guestUrl"]
                and u
            ),
            seconds=30,
            step=0.5,
        )
        self.assertRegex(
            new,
            r"^https://fake-[0-9a-f]{12}\.trycloudflare\.com/#join=[A-Za-z0-9_-]{12}$",
        )
        code, out, _ = share(self.d, "ensure-running")
        self.assertEqual((code, out["guestUrl"], out["shareChanged"]), (0, new, True))
        _, _, snap = call(
            self.guest_port(),
            "GET",
            "/api/state",
            headers={"X-Owner-Token": self.owner_token()},
        )
        self.assertIn("changedAt", snap["share"])


PORT_FLOOR = 20000
PORT_TURN = itertools.count(os.getpid())


def ephemeral_start():
    """The lowest port the OS may pick for a bind to port 0 or a connect: Linux's ip_local_port_range, else 32768,
    Linux's default and below Windows' 49152."""
    try:
        return int(
            Path("/proc/sys/net/ipv4/ip_local_port_range")
            .read_text(encoding="utf-8")
            .split()[0]
        )
    except (OSError, ValueError, IndexError):
        return 32768


def worker_ports():
    """This xdist worker's share of the ports from PORT_FLOOR up to the ephemeral range; no other worker draws from it."""
    count = int(os.environ.get("PYTEST_XDIST_WORKER_COUNT") or 1)
    worker = re.fullmatch(r"gw(\d+)", os.environ.get("PYTEST_XDIST_WORKER", ""))
    index = int(worker[1]) if worker else 0
    if index >= count:
        return range(0)
    size = (ephemeral_start() - PORT_FLOOR) // count
    return range(PORT_FLOOR + index * size, PORT_FLOOR + (index + 1) * size)


def free_port():
    """A free port for a test's server to bind later. A port the OS picked for a bind to port 0 can go to another xdist
    worker's server between this probe's close and that bind, so the port comes from this worker's own block below the
    ephemeral range, which the OS never hands out by itself. With no such block, or every port in it taken, it is a
    port the OS picks, and the race is back."""
    ports = worker_ports()
    for _ in ports:
        port = ports[next(PORT_TURN) % len(ports)]
        with socket.socket() as s:
            try:
                s.bind(("127.0.0.1", port))
            except OSError:
                continue
        return port
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class TestAdoptTunnel(ShareCase):
    """ensure-running --guest-port --adopt-tunnel: a new session starts on the port a running cloudflared,
    which share.py did not start, points at, and keeps it."""

    def setUp(self):
        super().setUp()
        self.port = free_port()
        self.args = self.root / "cf-args.txt"
        self.cf, self.url = self.outside_cloudflared(self.port)

    def outside_cloudflared(self, port):
        """A fake cloudflared to `port` that share.py did not start."""
        return outside_cloudflared(
            self,
            f"http://127.0.0.1:{port}",
            self.root / f"outside-{port}.log",
            environ=env(FAKE_CF_ARGS=str(self.args)),
        )

    def ensure(self, *extra, port=None, pid=None, url=None):
        args = [
            "ensure-running",
            "--guest-port",
            str(port or self.port),
            "--adopt-tunnel",
            str(pid or self.cf.pid),
            url or self.url,
        ]
        return share(self.d, *args, *extra, environ=env(FAKE_CF_ARGS=str(self.args)))

    def runs(self):
        return (
            self.args.read_text(encoding="utf-8").splitlines()
            if self.args.exists()
            else []
        )

    def test_adopt_keeps_the_guest_link_and_cloudflared(self):
        code, out, err = self.ensure()
        self.assertEqual(code, 0, err)
        self.assertTrue(out["guestUrl"].startswith(f"{self.url}/"), out["guestUrl"])
        self.assertEqual(
            (out["localUrl"], out["tunnel"], out["shareChanged"]),
            (f"http://127.0.0.1:{self.port}/", "quick", False),
        )
        rec = tunnel.read(self.d)
        self.assertEqual(
            (rec["pid"], rec["url"], rec["port"], rec["adopted"]),
            (self.cf.pid, self.url, self.port, True),
        )
        self.assertEqual(len(self.runs()), 1)
        _, _, snap = call(
            self.port,
            "GET",
            "/api/state?since=0",
            headers={"X-Owner-Token": self.owner_token()},
        )
        self.assertEqual(snap["me"]["role"], "owner")

    def test_restart_keeps_the_port_the_adopted_tunnel_the_link_and_the_state(self):
        code, first, err = self.ensure()
        self.assertEqual(code, 0, err)
        code, out, err = share(
            self.d, "restart", environ=env(FAKE_CF_ARGS=str(self.args))
        )
        self.assertEqual(code, 0, err)
        self.assertEqual(
            (out["guestUrl"], out["localUrl"]), (first["guestUrl"], first["localUrl"])
        )
        self.assertEqual(tunnel.read(self.d)["pid"], self.cf.pid)
        self.assertIsNone(self.cf.poll())
        _, _, snap = call(
            self.port,
            "GET",
            "/api/state?since=0",
            headers={"X-Owner-Token": self.owner_token()},
        )
        self.assertEqual(snap["me"]["role"], "owner")
        self.assertEqual(len(self.runs()), 1)

    def test_an_adopted_tunnel_that_exits_is_restarted_and_the_new_link_recorded(self):
        code, first, err = self.ensure()
        self.assertEqual(code, 0, err)
        self.cf.kill()
        self.cf.wait()
        new = wait_for(
            lambda: (
                (u := share(self.d, "url")[1]["guestUrl"]) != first["guestUrl"] and u
            ),
            seconds=30,
            step=0.5,
        )
        self.assertRegex(new, r"^https://fake-[0-9a-f]{12}\.trycloudflare\.com/")
        _, _, snap = call(
            self.port,
            "GET",
            "/api/state?since=0",
            headers={"X-Owner-Token": self.owner_token()},
        )
        self.assertIn("changedAt", snap["share"])

    def test_the_flags_may_come_from_defaults_json(self):
        self.d.mkdir(parents=True)
        (self.d / "defaults.json").write_text(
            json.dumps(
                {
                    "guestPort": self.port,
                    "adoptTunnel": {"pid": self.cf.pid, "url": self.url},
                }
            ),
            encoding="utf-8",
        )
        code, out, err = share(
            self.d, "ensure-running", environ=env(FAKE_CF_ARGS=str(self.args))
        )
        self.assertEqual(code, 0, err)
        self.assertEqual(out["localUrl"], f"http://127.0.0.1:{self.port}/")
        self.assertEqual(tunnel.read(self.d)["pid"], self.cf.pid)

    def assert_nothing_started(self):
        self.assertFalse((self.d / "state.json").exists())
        self.assertIsNone(tunnel.read(self.d))
        self.assertIsNone(self.cf.poll())

    def test_a_busy_port_is_refused_with_exit_2(self):
        busy = socket.socket()
        busy.bind(("127.0.0.1", self.port))
        busy.listen()
        self.addCleanup(busy.close)
        code, _, err = self.ensure()
        self.assertEqual(code, 2)
        self.assertIn("busy", err)
        self.assert_nothing_started()

    def test_a_pid_that_is_not_a_running_cloudflared_is_refused_with_exit_1(self):
        code, _, err = self.ensure(pid=os.getpid())
        self.assertEqual(code, 1)
        self.assertIn("no cloudflared", err)
        self.assert_nothing_started()

    def test_a_cloudflared_to_another_port_is_refused_with_exit_1(self):
        code, _, err = self.ensure(port=free_port())
        self.assertEqual(code, 1)
        self.assertIn("does not point at port", err)
        self.assert_nothing_started()

    def test_an_existing_session_is_refused_with_exit_1_and_left_as_it_was(self):
        code, _, err = self.ensure()
        self.assertEqual(code, 0, err)
        before = (self.d / "state.json").read_bytes()
        code, _, err = self.ensure()
        self.assertEqual(code, 1)
        self.assertIn("only when a session is created", err)
        self.assertEqual((self.d / "state.json").read_bytes(), before)
        self.assertEqual(tunnel.read(self.d)["pid"], self.cf.pid)

    def test_stop_leaves_the_adopted_cloudflared_running_and_says_so(self):
        code, _, err = self.ensure()
        self.assertEqual(code, 0, err)
        code, out, err = share(self.d, "stop")
        self.assertEqual(code, 0, err)
        self.assertNotIn("tunnel", out["stopped"])
        self.assertIn(f"pid {self.cf.pid}) keeps running", err)
        self.assertIsNone(self.cf.poll())
        self.assertIsNone(tunnel.read(self.d))

    def test_a_server_start_that_fails_another_way_forgets_the_adopted_tunnel_and_leaves_it_running(
        self,
    ):
        a = share_cli.parser().parse_args(
            [
                "--dir",
                str(self.d),
                "ensure-running",
                "--guest-port",
                str(self.port),
                "--adopt-tunnel",
                str(self.cf.pid),
                self.url,
            ]
        )
        with (
            mock.patch.dict(os.environ, env(FAKE_CF_ARGS=str(self.args))),
            mock.patch.object(
                share_cli,
                "start_server",
                side_effect=TimeoutError("the server lock timed out"),
            ),
            self.assertRaises(TimeoutError),
        ):
            share_cli.bring_up(self.d, a)
        self.assertIsNone(tunnel.read(self.d))
        self.assertIsNone(self.cf.poll())


class TestNamedTunnel(ShareCase):
    """ensure-running --tunnel-hostname H --tunnel-token-file F: the named tunnel, end to end on the fake cloudflared.
    Expected values: the guest link is https://H/ on every start (README "A stable guest link"), the token file goes
    only to cloudflared, and a switch from a quick tunnel moves open pages (server.py)."""

    HOST = "interview.example.com"
    TOKEN_TEXT = "fake-tunnel-token-for-tests"  # noqa: S105  # synthetic test fixture token

    def setUp(self):
        super().setUp()
        self.port = free_port()
        self.args = self.root / "cf-args.txt"
        self.token = self.root / "tunnel.token"
        self.token.write_text(self.TOKEN_TEXT, encoding="utf-8")
        Path(self.token).chmod(0o600)

    def ensure(self, *extra: str, **opts: Any) -> Any:
        hostname = opts.pop("hostname", self.HOST)
        token = opts.pop("token", None)
        port = opts.pop("port", None)
        api = opts.pop("api", None)
        environ = opts.pop("environ", None)
        if opts:
            raise TypeError(
                f"ensure() got unexpected keyword arguments: {sorted(opts)}"
            )
        args = [
            "ensure-running",
            "--guest-port",
            str(port or self.port),
            "--tunnel-hostname",
            hostname,
            "--tunnel-token-file",
            str(token or self.token),
        ]
        if api:
            args += ["--tunnel-api-token-file", str(api)]
        return share(self.d, *args, *extra, environ=environ or self.env())

    def env(self, probe_port=None, **extra):
        """The fake cloudflared, and the server's tunnel probe sent to `probe_port` (default its own guest port)."""
        probe = f"http://127.0.0.1:{probe_port or self.port}"
        return env(
            FAKE_CF_ARGS=str(self.args),
            TUNNEL_TOKEN="inherited",  # noqa: S106  # synthetic test env var
            SHARED_PROBE_ORIGIN=probe,
            SHARED_PROBE_SECONDS="3",
            **extra,
        )

    def test_it_serves_the_hostname_and_says_named(self):
        code, out, err = self.ensure()
        self.assertEqual(code, 0, err)
        self.assertRegex(
            out["guestUrl"],
            rf"^https://{re.escape(self.HOST)}/#join=[A-Za-z0-9_-]{{12}}$",
        )
        self.assertEqual(out["tunnel"], "named")
        self.assertEqual(
            self.args.read_text(encoding="utf-8").splitlines(),
            [f"tunnel --no-autoupdate run --token-file {self.token}"],
        )
        self.assertIn(
            f"must name http://127.0.0.1:{self.port}; set tunnel_api_token_file", err
        )
        self.assertNotIn("tunnelFallback", out)
        self.assertEqual(share(self.d, "status")[1]["tunnel"], "named")

    @unittest.skipIf(
        not Path("/proc/self/environ").exists(),
        "reads a process's environment from /proc",
    )
    def test_no_cloudflare_token_variable_reaches_the_server(self):
        code, _, err = share(
            self.d,
            "ensure-running",
            "--guest-port",
            str(self.port),
            environ=env(
                CLOUDFLARE_API_TOKEN="api",  # noqa: S106  # synthetic test env var
                CF_API_TOKEN="api",  # noqa: S106  # synthetic test env var
                TUNNEL_TOKEN="t",  # noqa: S106  # synthetic test env var
            ),
        )
        self.assertEqual(code, 0, err)
        names = {
            kv.split(b"=", 1)[0]
            for kv in Path(f"/proc/{self.session_record()['pid']}/environ")
            .read_bytes()
            .split(b"\0")
            if kv
        }
        self.assertFalse(
            names
            & {
                b"CLOUDFLARE_API_TOKEN",
                b"CF_API_TOKEN",
                b"TUNNEL_TOKEN",
                b"TUNNEL_TOKEN_FILE",
            }
        )

    def test_the_token_is_in_no_output_log_or_argument(self):
        code, out, err = self.ensure()
        self.assertEqual(code, 0, err)
        seen = [json.dumps(out), err, self.args.read_text(encoding="utf-8")] + [
            f.read_text(encoding="utf-8", errors="replace")
            for f in self.d.iterdir()
            if f.is_file()
        ]
        self.assertFalse([t for t in seen if self.TOKEN_TEXT in t])

    def test_a_restart_and_a_second_start_keep_the_link(self):
        code, first, err = self.ensure()
        self.assertEqual(code, 0, err)
        code, out, err = share(self.d, "restart")
        self.assertEqual((code, out["guestUrl"]), (0, first["guestUrl"]), err)
        code, out, err = self.ensure()
        self.assertEqual(
            (code, out["guestUrl"], out["shareChanged"], out["resumed"]),
            (0, first["guestUrl"], False, True),
            err,
        )
        self.assertEqual(len(self.args.read_text(encoding="utf-8").splitlines()), 1)

    def test_a_start_without_the_tunnel_flags_keeps_the_named_tunnel(self):
        code, first, err = self.ensure()
        self.assertEqual(code, 0, err)
        code, out, err = share(
            self.d, "ensure-running", environ=env(FAKE_CF_ARGS=str(self.args))
        )
        self.assertEqual(
            (code, out["guestUrl"], out["tunnel"], out["shareChanged"]),
            (0, first["guestUrl"], "named", False),
            err,
        )
        self.assertEqual(len(self.args.read_text(encoding="utf-8").splitlines()), 1)

    def test_an_explicit_empty_hostname_switches_back_to_the_quick_tunnel(self):
        code, _, err = self.ensure()
        self.assertEqual(code, 0, err)
        code, out, err = share(
            self.d, "ensure-running", "--tunnel-hostname", "", environ=self.env()
        )
        self.assertEqual(
            (code, out["tunnel"], out["shareChanged"]), (0, "quick", True), err
        )
        self.assertEqual(tunnel.retired(self.d)["url"], f"https://{self.HOST}")

    def test_a_quick_session_switched_to_named_moves_its_guests(self):
        code, first, err = share(
            self.d, "ensure-running", "--guest-port", str(self.port), environ=self.env()
        )
        self.assertEqual(code, 0, err)
        key = first["guestUrl"].split("#join=")[1]
        _, _, joined = call(
            self.port,
            "POST",
            "/api/join",
            {"key": key, "name": "Ann", "device": "computer"},
        )
        code, out, err = self.ensure()
        self.assertEqual(
            (code, out["guestUrl"], out["shareChanged"]),
            (0, f"https://{self.HOST}/#join={key}", True),
            err,
        )
        old = tunnel.host(first["guestUrl"].split("#")[0])
        moved = wait_for(
            lambda: call(self.port, "GET", "/api/state", headers={"Host": old})[2].get(
                "moved"
            )
        )
        self.assertEqual(moved, f"https://{self.HOST}")
        _, _, snap = call(
            self.port,
            "GET",
            "/api/state",
            headers={"Host": self.HOST, "X-Session-Secret": joined["secret"]},
        )
        self.assertEqual(snap["me"]["pid"], joined["pid"])

    def test_a_hostname_that_does_not_reach_this_server_is_refused_and_the_quick_link_kept(
        self,
    ):
        code, first, err = share(
            self.d,
            "ensure-running",
            "--guest-port",
            str(self.port),
            environ=self.env(probe_port=free_port()),
        )
        self.assertEqual(code, 0, err)
        code, out, err = share(
            self.d,
            *[
                "ensure-running",
                "--tunnel-hostname",
                self.HOST,
                "--tunnel-token-file",
                str(self.token),
            ],
            environ=self.env(),
        )
        self.assertEqual(
            (code, out["guestUrl"], out["tunnel"]), (1, first["guestUrl"], "quick"), err
        )
        self.assertIn("does not reach this server", err)
        self.assertIsNone(tunnel.retired(self.d))
        old = tunnel.host(first["guestUrl"].split("#")[0])
        self.assertNotIn(
            "moved", call(self.port, "GET", "/api/state", headers={"Host": old})[2]
        )

    def test_a_hostname_that_is_no_dns_name_is_refused_with_exit_1(self):
        code, _, err = self.ensure(hostname=f"https://{self.HOST}")
        self.assertEqual(code, 1, err)
        self.assertFalse((self.d / "state.json").exists())

    def test_a_token_file_that_cannot_be_used_falls_back_to_a_quick_tunnel(self):
        loose = self.root / "loose.token"
        loose.write_text(self.TOKEN_TEXT, encoding="utf-8")
        Path(loose).chmod(0o644)
        cases = {
            "no token file": ({"token": self.root / "missing.token"}, "does not exist"),
            "no API token file": (
                {"api": self.root / "missing-api.token"},
                "API token file",
            ),
        }
        if not WINDOWS:
            cases["a token file others can read"] = ({"token": loose}, "chmod 600")
        for why, (kw, reason) in cases.items():
            with self.subTest(why=why):
                code, out, err = self.ensure(**kw)
                self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
                self.assertIn(reason, out["tunnelFallback"])
                self.assertIn(f"named tunnel {self.HOST}: ", err)
                self.assertIn("a quick tunnel serves this session instead", err)
                self.assertNotIn(
                    "run --token-file", self.args.read_text(encoding="utf-8")
                )
                share(self.d, "stop")

    def test_an_empty_hostname_is_the_quick_tunnel(self):
        code, out, err = self.ensure(hostname="", token="")
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)

    def test_a_busy_named_port_is_refused_not_moved(self):
        code, _, err = self.ensure()
        self.assertEqual(code, 0, err)
        code, _, err = share(self.d, "stop")
        busy = socket.socket()
        busy.bind(("127.0.0.1", self.port))
        busy.listen()
        self.addCleanup(busy.close)
        code, _, err = share(
            self.d,
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
        )
        self.assertEqual(code, 2)
        self.assertIn("cannot move", err)


class TestNamedTunnelLease(ShareCase):
    """The lease and the route: before this machine runs the named tunnel, share.py asks https://H itself, and with
    --tunnel-api-token-file it points the tunnel's ingress at this session's guest port (README "A stable guest link").
    Expected values: the ingress body is the shape the configurations update reference documents
    (https://developers.cloudflare.com/api/resources/zero_trust/subresources/tunnels/subresources/cloudflared/subresources/configurations/methods/update/),
    and the run token is base64 of {"a", "t", "s"} (TunnelToken in cloudflared's connection/connection.go)."""

    HOST = TestNamedTunnel.HOST
    ACCOUNT = "fedcba9876543210fedcba9876543210"
    TUNNEL = "c0ffee00-0000-4000-8000-000000000001"
    SECRET = base64.b64encode(b"fake-tunnel-secret-for-tests-32b").decode()
    API_TEXT = "fake-api-token-for-tests"

    def setUp(self):
        super().setUp()
        self.args = self.root / "cf-args.txt"
        self.token = self.root / "tunnel.token"
        self.token.write_text(
            base64.b64encode(
                json.dumps(
                    {"a": self.ACCOUNT, "t": self.TUNNEL, "s": self.SECRET}
                ).encode()
            ).decode(),
            encoding="utf-8",
        )
        self.api = self.root / "api.token"
        self.api.write_text(self.API_TEXT + "\n", encoding="utf-8")
        for f in (self.token, self.api):
            Path(f).chmod(0o600)

    def ensure(self, cf, *, lease=None, api=True):
        """ensure-running with no --guest-port, the lease probe sent to `lease` (default the fake Cloudflare edge) and
        the API to the fake; a server tunnel check, which no test here makes, would stay on loopback too."""
        args = [
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
        ] + (["--tunnel-api-token-file", str(self.api)] if api else [])
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            SHARED_LEASE_ORIGIN=lease or cf.url,
            SHARED_CF_API=cf.url,
            SHARED_PROBE_ORIGIN=cf.url,
            SHARED_PROBE_SECONDS="3",
        )
        return share(self.d, *args, environ=environ)

    def cf_runs(self):
        return (
            self.args.read_text(encoding="utf-8").splitlines()
            if self.args.exists()
            else []
        )

    def test_a_free_link_starts_the_named_tunnel_routed_to_the_actual_guest_port(self):
        cf = FakeCloudflare(self)
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "named"), err)
        self.assertRegex(out["guestUrl"], rf"^https://{re.escape(self.HOST)}/#join=")
        self.assertNotIn("tunnelFallback", out)
        port = self.guest_port()
        self.assertNotEqual(port, share_cli.NAMED_PORT)
        self.assertEqual(cf.probes[0][0], self.HOST)
        self.assertRegex(cf.probes[0][1], r"^/api/tunnel-probe/[0-9a-f]{32}$")
        want = {
            "config": {
                "ingress": [
                    {"hostname": self.HOST, "service": f"http://127.0.0.1:{port}"},
                    {"service": "http_status:404"},
                ]
            }
        }
        self.assertEqual(
            cf.puts,
            [
                (
                    f"/accounts/{self.ACCOUNT}/cfd_tunnel/{self.TUNNEL}/configurations",
                    f"Bearer {self.API_TEXT}",
                    want,
                )
            ],
        )
        self.assertEqual(
            self.cf_runs(), [f"tunnel --no-autoupdate run --token-file {self.token}"]
        )
        self.assertNotIn("must name", err)
        seen = [json.dumps(out), err] + [
            f.read_text(encoding="utf-8", errors="replace")
            for f in self.d.iterdir()
            if f.is_file()
        ]
        self.assertFalse([t for t in seen if self.API_TEXT in t or self.SECRET in t])

    def test_a_link_another_interview_session_serves_falls_back_to_a_quick_tunnel(self):
        other = self.root / "other" / "shared" / "po"
        self.addCleanup(share, other, "stop")
        code, _, err = share(other, "ensure-running")
        self.assertEqual(code, 0, err)
        other_port = json.loads(
            (other / ".shared-ports.json").read_text(encoding="utf-8")
        )["guest"]
        cf = FakeCloudflare(self)
        code, out, err = self.ensure(cf, lease=f"http://127.0.0.1:{other_port}")
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertEqual(
            out["tunnelFallback"],
            f"another interview session already serves https://{self.HOST}",
        )
        self.assertIn(
            f"named tunnel {self.HOST}: another interview session already serves", err
        )
        self.assertEqual(cf.puts, [])
        self.assertNotIn("run --token-file", " ".join(self.cf_runs()))

    def test_a_link_whose_answer_shows_no_free_tunnel_falls_back_to_a_quick_tunnel(
        self,
    ):
        for edge, reason in (
            ((502, b"Bad gateway"), "answers HTTP 502"),
            ((530, b"Error 1016"), "answers HTTP 530"),
        ):
            with self.subTest(edge=edge):
                cf = FakeCloudflare(self, edge=edge)
                code, out, err = self.ensure(cf)
                self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
                self.assertIn(reason, out["tunnelFallback"])
                self.assertEqual(cf.puts, [])
                share(self.d, "stop")

    def test_this_sessions_own_running_named_tunnel_is_kept(self):
        cf = FakeCloudflare(self)
        code, first, err = self.ensure(cf)
        self.assertEqual(code, 0, err)
        held = FakeCloudflare(self, edge=(404, b'{"error": "not-found"}'))
        code, out, err = self.ensure(cf, lease=held.url)
        self.assertEqual(
            (code, out["tunnel"], out["guestUrl"], out["shareChanged"]),
            (0, "named", first["guestUrl"], False),
            err,
        )
        self.assertNotIn("tunnelFallback", out)
        self.assertEqual((held.probes, len(cf.puts), len(self.cf_runs())), ([], 1, 1))

    def test_a_route_the_api_refuses_falls_back_to_a_quick_tunnel(self):
        cf = FakeCloudflare(self, api_status=403)
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertIn("its route could not be set", out["tunnelFallback"])
        self.assertIn("Authentication error", out["tunnelFallback"])
        self.assertNotIn(self.API_TEXT, err)

    def test_a_run_token_that_names_no_tunnel_falls_back_without_quoting_it(self):
        self.token.write_text("not-a-run-token-secret", encoding="utf-8")
        cf = FakeCloudflare(self)
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertIn("does not hold a run token", out["tunnelFallback"])
        self.assertNotIn("not-a-run-token-secret", err + json.dumps(out))
        self.assertEqual(cf.puts, [])

    def test_an_unexpanded_api_token_option_is_the_unset_default(self):
        cf = FakeCloudflare(self)
        port = free_port()
        args = [
            "ensure-running",
            "--guest-port",
            str(port),
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            "${user_config.tunnel_api_token_file}",
        ]
        code, out, err = share(
            self.d,
            *args,
            environ=env(
                FAKE_CF_ARGS=str(self.args),
                SHARED_LEASE_ORIGIN=cf.url,
                SHARED_CF_API=cf.url,
                SHARED_PROBE_ORIGIN=cf.url,
            ),
        )
        self.assertEqual((code, out["tunnel"]), (0, "named"), err)
        self.assertNotIn("tunnelFallback", out)
        self.assertIn(f"must name http://127.0.0.1:{port};", err)
        self.assertEqual(cf.puts, [])

    def test_another_machines_connector_refuses_the_route_and_falls_back(self):
        cf = FakeCloudflare(
            self, connections=[connector("0a0a0a0a-0000-4000-8000-00000000000a")]
        )
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertEqual(
            out["tunnelFallback"],
            "another machine runs its tunnel (1 other connector connected)",
        )
        self.assertEqual(cf.puts, [])
        self.assertNotIn("run --token-file", " ".join(self.cf_runs()))

    def test_a_connector_with_no_open_connection_is_not_counted(self):
        cf = FakeCloudflare(
            self,
            connections=[{"id": "0a0a0a0a-0000-4000-8000-00000000000a", "conns": []}],
        )
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "named"), err)

    def test_the_route_changes_only_this_hostnames_service(self):
        access = {"access": {"required": True, "teamName": "team", "audTag": ["aud1"]}}
        before = {
            "ingress": [
                {
                    "hostname": "wiki.example.com",
                    "service": "http://127.0.0.1:3000",
                    "originRequest": access,
                },
                {
                    "hostname": self.HOST,
                    "service": "http://127.0.0.1:8765",
                    "originRequest": access,
                },
                {
                    "hostname": self.HOST,
                    "path": "/static",
                    "service": "http://127.0.0.1:9000",
                },
                {"service": "http_status:404"},
            ],
            "originRequest": {"connectTimeout": 10},
            "warp-routing": {"enabled": True},
        }
        cf = FakeCloudflare(self, config=json.loads(json.dumps(before)))
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "named"), err)
        after = json.loads(json.dumps(before))
        after["ingress"][1]["service"] = f"http://127.0.0.1:{self.guest_port()}"
        self.assertEqual([p[2] for p in cf.puts], [{"config": after}])

    def test_a_missing_rule_goes_in_before_the_catch_all(self):
        other = {"hostname": "wiki.example.com", "service": "http://127.0.0.1:3000"}
        cf = FakeCloudflare(
            self, config={"ingress": [other, {"service": "http_status:404"}]}
        )
        code, _, err = self.ensure(cf)
        self.assertEqual(code, 0, err)
        want = [
            other,
            {"hostname": self.HOST, "service": f"http://127.0.0.1:{self.guest_port()}"},
            {"service": "http_status:404"},
        ]
        self.assertEqual(cf.puts[0][2], {"config": {"ingress": want}})

    def test_a_route_already_naming_the_port_is_not_written(self):
        port = free_port()
        rules = [
            {"hostname": self.HOST, "service": f"http://127.0.0.1:{port}"},
            {"service": "http_status:404"},
        ]
        cf = FakeCloudflare(self, config={"ingress": rules})
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
        )
        code, out, err = share(
            self.d,
            "ensure-running",
            "--guest-port",
            str(port),
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            str(self.api),
            environ=environ,
        )
        self.assertEqual((code, out["tunnel"], cf.puts), (0, "named", []), err)

    def test_a_connector_that_came_up_while_this_one_started_ends_it(self):
        ours, theirs = (
            "0b0b0b0b-0000-4000-8000-00000000000b",
            "0a0a0a0a-0000-4000-8000-00000000000a",
        )
        cf = FakeCloudflare(
            self, connections=[[], [connector(ours), connector(theirs)]]
        )
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            FAKE_CF_CONNECTOR=ours,
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
        )
        code, out, err = share(
            self.d,
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            str(self.api),
            environ=environ,
        )
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertEqual(
            out["tunnelFallback"],
            "another machine runs its tunnel (1 other connector connected) as it started here",
        )
        self.assertEqual(len(self.cf_runs()), 2)
        self.assertIsNone(tunnel.retired(self.d))

    def test_a_route_another_machine_rewrote_while_this_one_started_ends_it(self):
        cf = FakeCloudflare(self)
        cf.raced = {
            "ingress": [
                {"hostname": self.HOST, "service": "http://127.0.0.1:1"},
                {"service": "http_status:404"},
            ]
        }
        code, out, err = self.ensure(cf)
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertIn(
            "its route names http://127.0.0.1:1, not port", out["tunnelFallback"]
        )
        self.assertIsNone(tunnel.retired(self.d))

    def test_this_sessions_own_connector_is_not_another_machine(self):
        ours = "0b0b0b0b-0000-4000-8000-00000000000b"
        cf = FakeCloudflare(self, connections=[[], [connector(ours)]])
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            FAKE_CF_CONNECTOR=ours,
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
        )
        code, out, err = share(
            self.d,
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            str(self.api),
            environ=environ,
        )
        self.assertEqual((code, out["tunnel"]), (0, "named"), err)
        self.assertEqual(tunnel.read(self.d)["connector"], ours)

    def test_a_lone_connector_is_not_taken_as_ours_when_ours_logged_no_id(self):
        cf = FakeCloudflare(
            self, connections=[[], [connector("0a0a0a0a-0000-4000-8000-00000000000a")]]
        )
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            FAKE_CF_CONNECTOR="unreadable",
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
        )
        code, out, err = share(
            self.d,
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            str(self.api),
            environ=environ,
        )
        self.assertEqual((code, out["tunnel"]), (0, "quick"), err)
        self.assertIn("logged no Connector ID", out["tunnelFallback"])

    def test_a_named_start_that_ends_on_a_race_keeps_the_quick_link_guests_hold(self):
        port = free_port()
        cf = FakeCloudflare(
            self, connections=[[], [connector("0a0a0a0a-0000-4000-8000-00000000000a")]]
        )
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
            SHARED_PROBE_ORIGIN=f"http://127.0.0.1:{port}",
            SHARED_PROBE_SECONDS="3",
        )
        code, first, err = share(
            self.d, "ensure-running", "--guest-port", str(port), environ=environ
        )
        self.assertEqual((code, first["tunnel"]), (0, "quick"), err)
        code, out, err = share(
            self.d,
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            str(self.api),
            environ=environ,
        )
        self.assertEqual(
            (code, out["tunnel"], out["guestUrl"]), (0, "quick", first["guestUrl"]), err
        )
        self.assertIn("as it started here", out["tunnelFallback"])
        self.assertTrue(tunnel.alive(self.d))
        self.assertIsNone(tunnel.retired(self.d))

    def test_a_crashed_cloudflared_of_this_session_still_listed_is_not_another_machine(
        self,
    ):
        ours = "0b0b0b0b-0000-4000-8000-00000000000b"
        cf = FakeCloudflare(self)
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            FAKE_CF_CONNECTOR=ours,
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
        )
        args = [
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(self.token),
            "--tunnel-api-token-file",
            str(self.api),
        ]
        code, first, err = share(self.d, *args, environ=environ)
        self.assertEqual((code, first["tunnel"]), (0, "named"), err)
        cf.connections = [connector(ours)]
        rec = tunnel.read(self.d)
        detached.stop(rec["pid"], rec["marker"], rec["processStart"])
        code, out, err = share(self.d, *args, environ=environ)
        self.assertEqual(
            (code, out["tunnel"], out["guestUrl"]), (0, "named", first["guestUrl"]), err
        )
        self.assertNotIn("tunnelFallback", out)

    def test_a_running_named_tunnel_keeps_serving_when_its_api_token_file_turns_unusable(
        self,
    ):
        cf = FakeCloudflare(self)
        code, first, err = self.ensure(cf)
        self.assertEqual((code, first["tunnel"]), (0, "named"), err)
        if WINDOWS:
            self.api.unlink()
        else:
            Path(self.api).chmod(0o644)
        code, out, err = self.ensure(cf)
        self.assertEqual(
            (code, out["tunnel"], out["guestUrl"], out["shareChanged"]),
            (0, "named", first["guestUrl"], False),
            err,
        )
        self.assertNotIn("tunnelFallback", out)
        self.assertIn("its running tunnel keeps serving this session", err)
        self.assertEqual(len(self.cf_runs()), 1)

    def test_a_routed_session_run_again_without_the_flags_stays_routed(self):
        cf = FakeCloudflare(self)
        code, first, err = self.ensure(cf)
        self.assertEqual(code, 0, err)
        self.assertEqual(tunnel.read(self.d)["apiTokenFile"], str(self.api))
        code, out, err = share(
            self.d,
            "ensure-running",
            environ=env(
                FAKE_CF_ARGS=str(self.args),
                SHARED_LEASE_ORIGIN=cf.url,
                SHARED_CF_API=cf.url,
            ),
        )
        self.assertEqual(
            (code, out["tunnel"], out["guestUrl"]), (0, "named", first["guestUrl"]), err
        )
        self.assertNotIn("set tunnel_api_token_file", err)

    def test_token_files_may_start_with_a_tilde_and_resolve_under_home(self):
        cf = FakeCloudflare(self)
        home = self.root
        args = [
            "ensure-running",
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            "~/tunnel.token",
            "--tunnel-api-token-file",
            "~/api.token",
        ]
        environ = env(
            FAKE_CF_ARGS=str(self.args),
            SHARED_LEASE_ORIGIN=cf.url,
            SHARED_CF_API=cf.url,
            HOME=str(home),
            USERPROFILE=str(home),
        )
        code, out, err = share(self.d, *args, environ=environ)
        self.assertEqual((code, out["tunnel"]), (0, "named"), err)
        self.assertEqual(
            self.cf_runs(),
            [f"tunnel --no-autoupdate run --token-file {home / 'tunnel.token'}"],
        )
        self.assertEqual(tunnel.read(self.d)["apiTokenFile"], str(home / "api.token"))
        self.assertEqual(cf.puts[0][1], f"Bearer {self.API_TEXT}")

    def test_without_the_api_token_the_guest_port_stays_fixed(self):
        cf = FakeCloudflare(self)
        if not socket_free(share_cli.NAMED_PORT):
            self.skipTest(f"port {share_cli.NAMED_PORT} is in use here")
        code, out, err = self.ensure(cf, api=False)
        self.assertEqual(
            (code, out["tunnel"], self.guest_port()),
            (0, "named", share_cli.NAMED_PORT),
            err,
        )
        self.assertEqual(cf.puts, [])


class TestLinkHolder(unittest.TestCase):
    """share.link_holder, in this process: only Cloudflare's no-connector page (HTTP 530 saying Error 1033, the page
    support.NO_CONNECTOR_PAGE was cut from) leaves the link free; an interview server's 404 not-found holds it for
    certain; every other answer, and every failure to ask, holds it uncertainly (README "The lease")."""

    HOST = "interview.example.com"

    def holder(self, edge=None, origin=None):
        if edge is not None:
            origin = FakeCloudflare(self, edge=edge).url
        with mock.patch.dict(os.environ, {"SHARED_LEASE_ORIGIN": origin}):
            return share_cli.link_holder(self.HOST)

    def test_the_no_connector_page_is_free(self):
        self.assertEqual(self.holder((530, NO_CONNECTOR_PAGE)), (None, True))

    def test_the_plain_text_no_connector_answer_is_free(self):
        self.assertEqual(self.holder((530, b"error code: 1033")), (None, True))

    def test_another_interview_session_holds_it_for_certain(self):
        self.assertEqual(
            self.holder((404, b'{"error": "not-found"}')),
            (f"another interview session already serves https://{self.HOST}", True),
        )

    def test_other_answers_hold_it_uncertainly(self):
        cases = {
            "another 530 error": (530, NO_CONNECTOR_PAGE.replace(b"1033", b"1016")),
            "another plain-text 530 error": (530, b"error code: 1016"),
            "1033 only outside the Error heading": (
                530,
                b"<html>Error 1016 <script>properties:{errorCode: 1033 }</script> ray 10330</html>",
            ),
            "a 1033 page with another status": (502, NO_CONNECTOR_PAGE),
        }
        for why, edge in cases.items():
            with self.subTest(why=why):
                self.assertEqual(
                    self.holder(edge),
                    (
                        f"https://{self.HOST} answers HTTP {edge[0]}, which does not show the link free",
                        False,
                    ),
                )

    def test_a_refused_connection_holds_it_uncertainly(self):
        why, sure = self.holder(origin="http://127.0.0.1:1")
        self.assertFalse(sure)
        self.assertIn("cannot be told", why)

    def test_a_dns_failure_holds_it_uncertainly(self):
        conn = mock.Mock()
        conn.request.side_effect = socket.gaierror(-2, "Name or service not known")
        with mock.patch.object(share_cli, "lease_target", return_value=conn):
            self.assertEqual(
                share_cli.link_holder(self.HOST),
                (
                    f"whether another machine serves https://{self.HOST} cannot be told ([Errno -2] Name or service not known)",
                    False,
                ),
            )

    def test_a_timeout_holds_it_uncertainly(self):
        silent = socket.socket()
        silent.bind(("127.0.0.1", 0))
        silent.listen()
        self.addCleanup(silent.close)
        with mock.patch.object(share_cli, "LEASE_SECONDS", 0.3):
            why, sure = self.holder(
                origin=f"http://127.0.0.1:{silent.getsockname()[1]}"
            )
        self.assertEqual(
            (why, sure),
            (
                f"whether another machine serves https://{self.HOST} cannot be told (timed out)",
                False,
            ),
        )

    def test_an_exception_with_no_message_is_named_by_its_type(self):
        conn = mock.Mock()
        conn.request.side_effect = TimeoutError()
        with mock.patch.object(share_cli, "lease_target", return_value=conn):
            self.assertEqual(
                share_cli.link_holder(self.HOST),
                (
                    f"whether another machine serves https://{self.HOST} cannot be told (TimeoutError)",
                    False,
                ),
            )


def socket_free(port):
    s = socket.socket()
    try:
        s.bind(("127.0.0.1", port))
        return True
    except OSError:
        return False
    finally:
        s.close()


@unittest.skipIf(
    WINDOWS,
    "share.sh runs under Git Bash there; the Python entry point is tested above",
)
class TestShareSh(ShareCase):
    def run_sh(self, *args, environ=None):
        sh = Path(__file__).resolve().parent.parent / "share.sh"
        bash_exe = shutil.which("bash") or "bash"
        return subprocess.run(  # noqa: S603  # trusted bash executable resolved via shutil.which
            [bash_exe, str(sh), "--dir", str(self.d), *args],
            capture_output=True,
            text=True,
            timeout=60,
            env=environ or env(),
        )

    def test_share_sh_runs_share_py(self):
        p = self.run_sh("status")
        self.assertEqual(p.returncode, 1)
        self.assertIn("no such data dir", p.stderr)

    def test_share_sh_runs_python_isolated_from_the_environment(self):
        planted = self.root / "planted"
        planted.mkdir()
        marker = self.root / "ran"
        (planted / "sitecustomize.py").write_text(
            f"open({str(marker)!r}, 'w').close()\n", encoding="utf-8"
        )
        p = self.run_sh("status", environ=env(PYTHONPATH=str(planted)))
        self.assertEqual(p.returncode, 1, p.stderr)
        self.assertFalse(marker.exists())


class TestLives(Running):
    """Live prototypes from share.sh: `stop` ends every one and leaves no live process, `live-stop <id>` ends one,
    `status` lists them, ensure-running after a crash ends the records whose processes are gone, and a server the
    owner runs on a port is never stopped (share.sh says it keeps running)."""

    def setUp(self):
        super().setUp()
        self.owner = {"X-Owner-Token": self.owner_token()}
        code, _, out = call(
            self.guest_port(),
            "POST",
            "/api/session/settings",
            {"prototypeTiers": ["screenshot", "snapshot", "live"]},
            self.owner,
        )
        self.assertEqual(code, 200, out)
        self.build = self.d / "staging" / "r1" / "live"
        self.build.mkdir(parents=True)
        (self.build / "index.html").write_text("<p>app</p>", encoding="utf-8")

    def started(self, **target):
        code, out, err = self.apply(
            {
                "op": "add-live",
                "label": "App",
                **(target or {"folder": str(self.build)}),
            }
        )
        self.assertEqual(code, 0, err)
        lid = out["results"][0]["id"]
        code, _, body = call(
            self.guest_port(),
            "POST",
            "/api/live/approve",
            {"id": lid, **({"attest": True} if target else {})},
            self.owner,
        )
        self.assertEqual(code, 200, body)
        return lid, tunnel.read_live(tunnel.live_path(self.d, lid))

    def gone(self, rec):
        return not (tunnel.tunnel_running(rec) or tunnel.server_running(rec))

    def test_stop_leaves_no_live_process(self):
        _, rec = self.started()
        self.assertFalse(self.gone(rec))
        code, out, err = share(self.d, "stop")
        self.assertEqual((code, out["lives"]), (0, ["L1"]), err)
        self.assertTrue(self.gone(rec))
        self.assertFalse(
            detached.alive(rec["pid"], rec["marker"])
            or detached.alive(rec["server"]["pid"], rec["server"]["marker"])
        )
        code, st, _ = share(self.d, "status")
        self.assertEqual((code, st["lives"][0]["processes"]), (0, "stopped"))

    def test_live_stop_ends_one_and_status_lists_them(self):
        lid, rec = self.started()
        code, st, _ = share(self.d, "status")
        self.assertEqual(
            (code, [(x["id"], x["status"]) for x in st["lives"]]),
            (0, [(lid, "running")]),
        )
        self.assertRegex(
            st["lives"][0]["url"], r"^https://fake-[0-9a-f]{12}\.trycloudflare\.com$"
        )
        code, out, err = share(self.d, "live-stop", lid)
        self.assertEqual((code, out["ended"]), (0, [lid]), err)
        self.assertTrue(self.gone(rec))
        code, st, _ = share(self.d, "status")
        self.assertEqual(st["lives"][0]["status"], "ended")
        self.assertEqual(share(self.d, "live-stop", "L9")[0], 1)
        self.assertEqual(share(self.d, "live-stop", "../x")[0], 1)

    def test_live_stop_with_the_server_down_ends_the_record_and_the_next_start_ends_the_entry(
        self,
    ):
        lid, rec = self.started()
        detached.stop(self.session_record()["pid"], share_cli.SERVER_MARKER)
        code, out, err = share(self.d, "live-stop", lid)
        self.assertEqual((code, out["ended"]), (0, [lid]), err)
        self.assertTrue(self.gone(rec))
        self.assertEqual(share(self.d, "ensure-running")[0], 0)
        entry = json.loads((self.d / "state.json").read_text(encoding="utf-8"))[
            "lives"
        ][0]
        self.assertEqual(
            (entry["status"]["kind"], entry["status"]["reason"]), ("ended", "stopped")
        )

    def test_ensure_running_after_a_crash_ends_stale_records(self):
        lid, rec = self.started()
        detached.stop(self.session_record()["pid"], share_cli.SERVER_MARKER)
        detached.stop(*tunnel._identity(rec))
        detached.stop(*tunnel._server(rec))
        code, _, err = share(self.d, "ensure-running")
        self.assertEqual(code, 0, err)
        self.assertIn(f"live prototype {lid}", err)
        self.assertEqual(
            tunnel.read_live(tunnel.live_path(self.d, lid))["reason"], "failed"
        )
        entry = json.loads((self.d / "state.json").read_text(encoding="utf-8"))[
            "lives"
        ][0]
        self.assertEqual(
            (entry["status"]["kind"], entry["status"]["reason"]), ("ended", "failed")
        )

    def test_a_restart_keeps_a_running_live_prototype(self):
        _lid, rec = self.started()
        code, _, err = share(self.d, "restart")
        self.assertEqual(code, 0, err)
        self.assertFalse(self.gone(rec))
        code, st, _ = share(self.d, "status")
        self.assertEqual(
            (st["lives"][0]["status"], st["lives"][0]["url"]), ("running", rec["url"])
        )

    def test_stop_leaves_the_owners_server_on_a_port_running_and_says_so(self):
        dev = socket.socket()
        dev.bind(("127.0.0.1", 0))
        dev.listen()
        self.addCleanup(dev.close)
        port = dev.getsockname()[1]
        _, rec = self.started(port=port)
        self.assertNotIn("server", rec)
        code, _, err = share(self.d, "stop")
        self.assertEqual(code, 0, err)
        self.assertIn(
            f"the server on port {port} that a live prototype showed keeps running", err
        )
        self.assertFalse(tunnel.tunnel_running(rec))
        socket.create_connection(("127.0.0.1", port), timeout=5).close()


if __name__ == "__main__":
    unittest.main()
