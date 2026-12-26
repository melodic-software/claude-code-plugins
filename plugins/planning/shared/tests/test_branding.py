# test-scope: automation.json plugins/planning/.claude-plugin/plugin.json plugins/planning/lib/branding_helper.py plugins/planning/lib/view-settings.mjs plugins/planning/reference/html-tokens.css plugins/planning/shared/server.py plugins/planning/shared/web/app.css plugins/planning/shared/web/app.js plugins/planning/shared/web/app/*.js plugins/planning/shared/web/index.html plugins/planning/shared/web/proto-pin.js lib/ui-feedback/proto-pin.js plugins/planning/surface/question_shape.py plugins/planning/surface/schema.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/yaml-subset.mjs lib/claude_config_dir.py
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

if (_SHARED := str(Path(__file__).resolve().parents[1])) not in sys.path:
    sys.path.insert(0, _SHARED)

import server
from support import call, tmpdir

for _git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


def init_branded_repo(
    root: Path, yaml_body: str, assets: dict[str, bytes] | None = None
) -> Path:
    git = shutil.which("git") or "git"
    root.mkdir(parents=True, exist_ok=True)

    def run_git(*args: str) -> None:
        subprocess.run([git, "-C", str(root), *args], check=True)

    run_git("init", "-q", "-b", "main")
    run_git("config", "user.email", "test@example.com")
    run_git("config", "user.name", "Test")
    conv = root / "docs" / "conventions"
    conv.mkdir(parents=True, exist_ok=True)
    (conv / "rendered-views.yaml").write_text(yaml_body, encoding="utf-8")
    for rel, content in (assets or {}).items():
        dst = root / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(content)
    run_git("add", ".")
    run_git("-c", "commit.gpgsign=false", "commit", "-q", "-m", "seed")
    return root


def write_brand_settings(path: Path, label: str) -> None:
    options = {"branding": json.dumps({"logo": {"label": label}})}
    doc = {"pluginConfigs": {"planning@melodic-software": {"options": options}}}
    path.write_text(json.dumps(doc), encoding="utf-8")


WOFF2_STUB = b"wOF2" + b"A" * 16


class TestSharedServerBranding(unittest.TestCase):
    def serve(self, data_dir: Path) -> server.App:
        app = server.App(data_dir, watch_tunnel=False)
        app.serve()
        self.addCleanup(app.shutdown)
        return app

    def get(self, port: int, path: str):
        code, headers, body = call(port, "GET", path)
        self.assertEqual(code, 200)
        return headers, body

    def test_serves_shared_tokens_and_branding_css_and_logo_slot(self):
        base = tmpdir(self)
        repo = init_branded_repo(
            base / "repo",
            "branding:\n"
            "  palette:\n"
            "    light:\n"
            '      accent: "#1A4D2E"\n'
            "  type:\n"
            "    serif: \"'Brand Serif', Georgia, serif\"\n"
            "    fonts:\n"
            "      - family: Brand Serif\n"
            "        file: assets/brand.woff2\n"
            "        weight: '600'\n"
            "  logo:\n"
            "    label: Northwind Shared\n",
            {"assets/brand.woff2": WOFF2_STUB},
        )
        data_dir = repo / ".work" / "topic" / "shared" / "po"
        with mock.patch.dict(os.environ, {"CLAUDE_PROJECT_DIR": str(repo)}):
            app = self.serve(data_dir)
            port = app.guest_port

            _, tokens = self.get(port, "/html-tokens.css")
            self.assertIn(b"--bg: var(--ivory);", tokens)

            _, brand_css = self.get(port, "/branding.css")
            self.assertIn(b"--accent: #1A4D2E;", brand_css)
            self.assertIn(b".rv-brand", brand_css)
            self.assertIn(b"url('/branding-font/0.woff2') format('woff2')", brand_css)
            self.assertNotIn(b"data:font/", brand_css)

            font_headers, font_bytes = self.get(port, "/branding-font/0.woff2")
            self.assertEqual(font_headers.get("Content-Type"), "font/woff2")
            self.assertEqual(font_headers.get("X-Content-Type-Options"), "nosniff")
            self.assertEqual(font_bytes, WOFF2_STUB)

            headers, index_html = self.get(port, "/")
            self.assertEqual(headers.get("Content-Security-Policy"), server.PAGE_CSP)
            self.assertNotIn("font-src", headers.get("Content-Security-Policy", ""))
            self.assertIn(b"/html-tokens.css", index_html)
            self.assertIn(b"/branding.css", index_html)
            self.assertIn(b"/app.css", index_html)
            self.assertIn(b"/app.js", index_html)
            self.assertIn(b'class="rv-brand"', index_html)
            self.assertIn(b"Northwind Shared", index_html)
            self.assertNotIn(b"%%BRANDING_LOGO%%", index_html)
            self.assertNotIn(b"accent picker", index_html.lower())
            self.assertNotIn(b"palette picker", index_html.lower())

            _, app_js = self.get(port, "/app.js")
            self.assertIn(b'E("div", "rv-theme")', app_js)
            self.assertIn(b'["system", "System"]', app_js)
            self.assertIn(b'["light", "Light"]', app_js)
            self.assertIn(b'["dark", "Dark"]', app_js)
            self.assertIn(b"b.dataset.rvTheme = k", app_js)
            self.assertIn(b'E("section", "rv-comment")', app_js)
            self.assertIn(b'discTa.id = "rv-comment-text"', app_js)
            self.assertIn(b'discTa.dataset.rvNote = "comment"', app_js)

            _, app_css = self.get(port, "/app.css")
            self.assertIn(b".rv-theme", app_css)
            self.assertIn(b".rv-comment", app_css)
            self.assertIn(b"--on-accent: var(--bg);", app_css)
            self.assertIn(
                b".app .vf-btn-primary { background: var(--link); color: var(--on-accent); }",
                app_css,
            )
            self.assertIn(
                b".app .vf-msg-mine .vf-bubble { background: var(--link); color: var(--on-accent);",
                app_css,
            )
            self.assertNotIn(
                b"background: var(--accent); color: var(--on-accent)", app_css
            )

    def test_below_floor_palette_is_omitted_from_branding_css_and_logged(self):
        base = tmpdir(self)
        repo = init_branded_repo(
            base / "repo",
            "branding:\n"
            "  palette:\n"
            "    light:\n"
            '      bg: "#FFFFFF"\n'
            '      fg: "#CCCCCC"\n'
            '      accent: "#1A4D2E"\n',
        )
        data_dir = repo / ".work" / "topic" / "shared" / "po"
        with mock.patch.dict(os.environ, {"CLAUDE_PROJECT_DIR": str(repo)}):
            app = self.serve(data_dir)
            port = app.guest_port

            _, brand_css = self.get(port, "/branding.css")
            self.assertIn(b"--accent: #1A4D2E;", brand_css)
            self.assertNotIn(b"#CCCCCC", brand_css.upper())

            notices = [
                n.get("text", "") if isinstance(n, dict) else str(n)
                for n in app.branding().get("notices") or ()
            ]
            self.assertTrue(any("fg" in t and "4.5" in t for t in notices), notices)
            log_text = (data_dir / "server.log").read_text(encoding="utf-8")
            self.assertIn("WARNING branding:", log_text)
            self.assertIn("fg", log_text)
            self.assertIn("4.5", log_text)

    def test_proto_pin_is_generated_ui_feedback_harness_copy(self):
        pin_js = (server.WEB / "proto-pin.js").read_text(encoding="utf-8")
        lines = pin_js.splitlines(keepends=True)
        if (
            len(lines) >= 2
            and "GENERATED from " in lines[0]
            and "edit the canonical source" in lines[1]
        ):
            pin_js = "".join(lines[2:])
        raw_root = Path(__file__).resolve().parents[4]
        repo_root = (
            raw_root.parents[1]
            if raw_root.name == "test-root" and raw_root.parent.name == ".dist"
            else raw_root
        )
        canonical_js = (repo_root / "lib/ui-feedback/proto-pin.js").read_text(
            encoding="utf-8"
        )
        self.assertEqual(pin_js, canonical_js)
        self.assertIn("#4433cc", pin_js)
        self.assertIn("#a99bff", pin_js)

    def test_caches_branding_at_startup_without_spawning_per_request(self):
        base = tmpdir(self)
        data_dir = base / "data"
        cached = {
            "css": ":root { --accent: #1A4D2E; }",
            "slot_html": '<div class="rv-brand"></div>',
            "notices": [],
        }
        with mock.patch.object(
            server._BRANDING_MOD, "resolve_branding", return_value=cached
        ) as resolve_mock:
            app = self.serve(data_dir)
            port = app.guest_port

            for _ in range(3):
                _, css = self.get(port, "/branding.css")
                self.assertIn(b"--accent: #1A4D2E;", css)
                _, index_html = self.get(port, "/")
                self.assertIn(b'class="rv-brand"', index_html)

            self.assertEqual(resolve_mock.call_count, 1)

    def test_default_unbranded_repo_serves_empty_branding_and_no_slot(self):
        base = tmpdir(self)
        data_dir = base / "data"
        env = {k: v for k, v in os.environ.items() if k != "CLAUDE_PROJECT_DIR"}
        with mock.patch.dict(os.environ, env, clear=True):
            app = self.serve(data_dir)
            port = app.guest_port

            _, brand_css = self.get(port, "/branding.css")
            self.assertEqual(brand_css, None)

            _, index_html = self.get(port, "/")
            self.assertNotIn(b'class="rv-brand"', index_html)
            self.assertNotIn(b"%%BRANDING_LOGO%%", index_html)

    def test_managed_settings_and_dropins_override_user_settings_for_branding(self):
        base = tmpdir(self)
        cfg_dir = base / "user-cfg"
        cfg_dir.mkdir()
        write_brand_settings(cfg_dir / "settings.json", "User Brand")
        managed_dir = base / "managed"
        dropin_dir = managed_dir / "managed-settings.d"
        dropin_dir.mkdir(parents=True)
        write_brand_settings(managed_dir / "managed-settings.json", "Managed Base")
        write_brand_settings(dropin_dir / "10-brand.json", "Managed Dropin")
        env = {
            k: v for k, v in os.environ.items() if k != "CLAUDE_PLUGIN_OPTION_BRANDING"
        }
        env["CLAUDE_CONFIG_DIR"] = str(cfg_dir)
        with mock.patch.dict(os.environ, env, clear=True):
            got = server._BRANDING_MOD._installed_branding_option(
                managed_dir=managed_dir
            )
            self.assertEqual(json.loads(got), {"logo": {"label": "Managed Dropin"}})
            (dropin_dir / "10-brand.json").unlink()
            got_base = server._BRANDING_MOD._installed_branding_option(
                managed_dir=managed_dir
            )
            self.assertEqual(json.loads(got_base), {"logo": {"label": "Managed Base"}})

    def test_a_broken_settings_file_drops_the_option_and_is_named_in_a_notice(self):
        base = tmpdir(self)
        option = {"branding": json.dumps({"logo": {"label": "Managed Brand"}})}
        good = {"pluginConfigs": {"planning@melodic-software": {"options": option}}}
        (base / "managed-settings.json").write_text(json.dumps(good), encoding="utf-8")
        user = base / "settings.json"
        env = {"CLAUDE_CONFIG_DIR": str(base), "CLAUDE_PLUGIN_OPTION_BRANDING": ""}
        helper = server._BRANDING_MOD
        with (
            mock.patch.dict(os.environ, env),
            mock.patch.dict(helper.MANAGED_DIRS, {sys.platform: base}),
        ):
            self.assertIn("Managed Brand", helper.resolve_branding(base)["slot_html"])
            for text in ("{", "[]", '{"pluginConfigs": {"planning": {"options": 1}}}'):
                with self.subTest(text):
                    user.write_text(text, encoding="utf-8")
                    got = helper.resolve_branding(base)
                    self.assertEqual(got["slot_html"], "")
                    self.assertEqual(len(got["notices"]), 1, got["notices"])
                    self.assertIn(str(user), got["notices"][0]["text"])


if __name__ == "__main__":
    unittest.main()
