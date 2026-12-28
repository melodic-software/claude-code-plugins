# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/shared/tests/fixtures/fake-cloudflared.sh lib/claude_config_dir.py
# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/surface/question_shape.py plugins/planning/surface/schema.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs

from __future__ import annotations

import base64
import json
import stat
import sys
import unittest
from pathlib import Path

if (_SHARED := str(Path(__file__).resolve().parents[1])) not in sys.path:
    sys.path.insert(0, _SHARED)

import detached
import tunnel
from support import WINDOWS, FakeCloudflare, NamedTunnelLeaseCase, call, env, share
from test_share import LiveShareCase


class TestSandboxConfig(NamedTunnelLeaseCase):
    def test_live_sandbox_is_private_preserved_on_omission_and_clearable(self) -> None:
        cfg = self.d / ".shared-live-sandbox.json"
        args = [
            "--live-sandbox-hostname",
            "Demo.Sample.NET.",
            "--live-sandbox-token-file",
            "~/tunnel.token",
            "--live-sandbox-api-token-file",
            "~/api.token",
        ]
        home = str(self.root)
        code, out, err = share(
            self.d, "ensure-running", *args, environ=env(HOME=home, USERPROFILE=home)
        )
        self.assertEqual(code, 0, err)
        assert out is not None
        self.assertEqual(out["tunnel"], "quick")
        if not WINDOWS:
            self.assertEqual(stat.S_IMODE(cfg.stat().st_mode), 0o600)
        before = cfg.read_text(encoding="utf-8")
        self.assertEqual(
            json.loads(before),
            {
                "hostname": "demo.sample.net",
                "tokenFile": str(self.token),
                "apiTokenFile": str(self.api),
            },
        )
        self.assertNotIn(
            str(self.token), (self.d / "state.json").read_text(encoding="utf-8")
        )
        self.assertEqual(share(self.d, "ensure-running")[0], 0)
        self.assertEqual(cfg.read_text(encoding="utf-8"), before)
        self.assertEqual(
            share(self.d, "ensure-running", "--live-sandbox-hostname", "")[0], 0
        )
        self.assertFalse(cfg.exists())
        self.assertEqual(
            share(
                self.d,
                "ensure-running",
                "--live-sandbox-hostname",
                "${user_config.live_sandbox_hostname}",
            )[0],
            0,
        )
        self.assertFalse(cfg.exists())

    def test_missing_interview_token_still_requires_a_separate_site(self) -> None:
        def args(host: str) -> list[str]:
            return self.argv(
                "--live-sandbox-hostname",
                host,
                "--live-sandbox-token-file",
                str(self.token),
                run_file=str(self.root / "missing.token"),
            )

        for host in ("demo.example.com", self.HOST):
            with self.subTest(host=host):
                code, _, err = share(self.d, *args(host))
                self.assertEqual(code, 1, err)
                self.assertIn("separate site", err)
                self.assertFalse((self.d / ".shared-live-sandbox.json").exists())
        code, out, err = share(self.d, *args("proto.sandbox-example.net"))
        self.assertEqual(code, 0, err)
        assert out is not None
        self.assertEqual(out["tunnel"], "quick")
        self.assertIn("does not exist", out["tunnelFallback"])
        self.assertTrue((self.d / ".shared-live-sandbox.json").exists())

    def test_missing_recorded_interview_token_warns_on_sandbox_resume(self) -> None:
        cf = FakeCloudflare(self)
        environ = self.cf_env(cf, SHARED_PROBE_ORIGIN=cf.url)
        token = self.root / "sandbox.token"
        ids = {"a": self.ACCOUNT, "t": "c0ffee00-0000-4000-8000-000000000002"}
        detached.write_private(
            token, base64.b64encode(json.dumps(ids).encode()).decode()
        )
        flags = [
            "--live-sandbox-hostname",
            "demo.sample.net",
            "--live-sandbox-token-file",
            str(token),
        ]
        code, first, err = share(self.d, *self.argv(*flags), environ=environ)
        self.assertEqual(code, 0, err)
        assert first is not None
        self.token.unlink()
        for args in ([], flags):
            with self.subTest(saved=not args):
                code, out, err = share(self.d, "ensure-running", *args, environ=environ)
                self.assertEqual(code, 0, err)
                assert out is not None
                self.assertTrue(out["resumed"])
                self.assertEqual(out["guestUrl"], first["guestUrl"])
                self.assertIn("warning", err.lower())
                self.assertIn("live sandbox", err)
        code, _, err = share(self.d, *self.argv(run_file=str(token)), environ=environ)
        self.assertEqual(code, 1, err)
        self.assertIn("separate named tunnel", err)

    def test_malformed_saved_sandbox_config_warns_on_resume(self) -> None:
        self.assertEqual(share(self.d, "ensure-running")[0], 0)
        config = self.d / ".shared-live-sandbox.json"
        for contents in ("{", "{}"):
            with self.subTest(contents=contents):
                detached.write_private(config, contents)
                code, out, err = share(self.d, "ensure-running")
                self.assertEqual(code, 0, err)
                assert out is not None
                self.assertTrue(out["resumed"])
                self.assertIn("warning", err.lower())
                self.assertIn("live sandbox", err)
                self.assertEqual(config.read_text(encoding="utf-8"), contents)

    def test_malformed_saved_sandbox_token_does_not_block_a_named_interview(
        self,
    ) -> None:
        self.d.mkdir(parents=True)
        token = self.root / "sandbox.token"
        detached.write_private(token, "malformed-sandbox-token")
        detached.write_private(
            self.d / ".shared-live-sandbox.json",
            json.dumps({"hostname": "demo.sample.net", "tokenFile": str(token)}),
        )
        code, out, err = self.ensure(FakeCloudflare(self))
        self.assertEqual(code, 0, err)
        assert out is not None
        self.assertEqual(out["tunnel"], "named")
        self.assertIn("warning", err.lower())
        self.assertIn("live sandbox", err)
        self.assertNotIn("malformed-sandbox-token", err)

    def test_live_sandbox_rejects_the_interviews_site_or_run_token(self) -> None:
        other = self.root / "copy.token"
        detached.write_private(other, self.token.read_text(encoding="utf-8"))
        for host, why in ((self.HOST, "site"), ("demo.sample.net", "tunnel")):
            with self.subTest(host=host):
                args = self.argv(
                    "--live-sandbox-hostname",
                    host,
                    "--live-sandbox-token-file",
                    str(other),
                )
                code, _, err = share(self.d, *args)
                self.assertEqual(code, 1, err)
                self.assertIn(why, err)
                self.assertFalse((self.d / ".shared-live-sandbox.json").exists())
                self.assertFalse((self.d / "state.json").exists())

    def test_bad_files_do_not_mask_invalid_hosts_or_isolation_conflicts(self) -> None:
        missing = str(self.root / "missing.token")
        for host, token, why in (
            ("bad", missing, "DNS name"),
            ("demo.example.com", missing, "separate site"),
            ("demo.sample.net", str(self.token), "separate named tunnel"),
        ):
            with self.subTest(host=host):
                args = self.argv(
                    "--live-sandbox-hostname",
                    host,
                    "--live-sandbox-token-file",
                    token,
                    "--live-sandbox-api-token-file",
                    missing,
                )
                code, _, err = share(self.d, *args)
                self.assertEqual(code, 1, err)
                self.assertIn(why, err)
                self.assertFalse((self.d / ".shared-live-sandbox.json").exists())

    @unittest.skipIf(WINDOWS, "file modes are advisory on Windows")
    def test_nonprivate_sandbox_files_warn_without_blocking_the_interview(self) -> None:
        for token in (self.token, self.api):
            with self.subTest(token=token):
                token.chmod(0o644)
                code, _, err = share(
                    self.d,
                    "ensure-running",
                    "--live-sandbox-hostname",
                    "demo.sample.net",
                    "--live-sandbox-token-file",
                    str(self.token),
                    "--live-sandbox-api-token-file",
                    str(self.api),
                )
                token.chmod(0o600)
                self.assertEqual(code, 0, err)
                self.assertIn("warning", err.lower())
                self.assertIn("chmod 600", err)
                self.assertTrue((self.d / ".shared-live-sandbox.json").exists())


class TestLiveSandbox(LiveShareCase):
    def sandbox_token(self) -> Path:
        token = self.root / "sandbox.token"
        ids = {"a": "a" * 32, "t": "c0ffee00-0000-4000-8000-000000000002"}
        detached.write_private(
            token, base64.b64encode(json.dumps(ids).encode()).decode()
        )
        return token

    def test_bad_sandbox_token_warns_and_blocks_only_approval(self) -> None:
        token = self.root / "sandbox.token"
        flags = [
            "--live-sandbox-hostname",
            "proto.sample.net",
            "--live-sandbox-token-file",
            str(token),
        ]
        port = FakeCloudflare(self).server.server_address[1]
        code, added, err = self.apply({"op": "add-live", "label": "App", "port": port})
        self.assertEqual(code, 0, err)
        assert added is not None
        lid = added["results"][0]["id"]
        for contents in (None, "", "malformed-sandbox-token"):
            with self.subTest(contents=contents):
                if contents is not None:
                    detached.write_private(token, contents)
                for args in (flags, []):
                    code, out, err = share(self.d, "ensure-running", *args)
                    self.assertEqual(code, 0, err)
                    assert out is not None and self.first is not None
                    self.assertEqual(out["guestUrl"], self.first["guestUrl"])
                    self.assertIn("warning", err.lower())
                    self.assertIn("live sandbox", err)
                    self.assertNotIn("malformed-sandbox-token", err)
                    if contents is None:
                        self.assertIn("does not exist", err)
                cfg = self.d / ".shared-live-sandbox.json"
                self.assertEqual(
                    json.loads(cfg.read_text(encoding="utf-8")),
                    {
                        "hostname": "proto.sample.net",
                        "tokenFile": str(token),
                        "apiTokenFile": "",
                    },
                )
                code, _, body = call(
                    self.guest_port(),
                    "POST",
                    "/api/live/approve",
                    {"id": lid, "attest": True},
                    self.owner,
                )
                self.assertEqual((code, body.get("error")), (400, "bad-field"))
                self.assertIsNone(tunnel.read_live(tunnel.live_path(self.d, lid)))

    def test_running_server_reloads_operator_sandbox_settings(self) -> None:
        token = self.sandbox_token()
        pid = self.session_record()["pid"]
        code, _, err = share(
            self.d,
            "ensure-running",
            "--live-sandbox-hostname",
            "proto.sample.net",
            "--live-sandbox-token-file",
            str(token),
            "--live-sandbox-api-token-file",
            "${user_config.live_sandbox_api_token_file}",
        )
        self.assertEqual(code, 0, err)
        port = FakeCloudflare(self).server.server_address[1]
        lid, rec = self.started(port=port)
        assert rec is not None
        self.assertEqual(rec["url"], "https://proto.sample.net")
        self.assertEqual(self.session_record()["pid"], pid)
        self.assertEqual(share(self.d, "live-stop", lid)[0], 0)
        self.assertEqual(
            share(self.d, "ensure-running", "--live-sandbox-hostname", "")[0], 0
        )
        _, quick = self.started()
        assert quick is not None
        self.assertRegex(
            quick["url"], r"^https://fake-[0-9a-f]{12}\.trycloudflare\.com$"
        )


if __name__ == "__main__":
    unittest.main()
