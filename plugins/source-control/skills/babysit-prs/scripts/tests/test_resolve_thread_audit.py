from __future__ import annotations

import contextlib
import io
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import babysit_resolve_thread as resolver


class ResolveThreadAuditTests(unittest.TestCase):
    def test_append_writes_jsonl_with_timestamp(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            log_path = Path(tmp) / "audit.jsonl"
            with mock.patch.dict(
                "os.environ",
                {"SOURCE_CONTROL_RESOLVE_THREAD_AUDIT_LOG": str(log_path)},
                clear=False,
            ):
                resolver.append_resolve_thread_audit(
                    {"thread_id": "RT_1", "pr": "o/r#1", "route": "wrapper"}
                )
            lines = log_path.read_text(encoding="utf-8").strip().splitlines()
            self.assertEqual(len(lines), 1)
            row = json.loads(lines[0])
            self.assertEqual(row["thread_id"], "RT_1")
            self.assertIn("recorded_at", row)

    def test_a_log_at_one_mib_rotates_to_one_older_generation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            log_path = Path(tmp) / "audit.jsonl"
            log_path.write_bytes(b"x" * (1024 * 1024))
            older = Path(tmp) / "audit.jsonl.1"
            older.write_text("oldest generation\n", encoding="utf-8")
            with mock.patch.dict(
                "os.environ",
                {"SOURCE_CONTROL_RESOLVE_THREAD_AUDIT_LOG": str(log_path)},
                clear=False,
            ):
                resolver.append_resolve_thread_audit({"thread_id": "RT_2"})
            self.assertEqual(older.stat().st_size, 1024 * 1024)
            lines = log_path.read_text(encoding="utf-8").splitlines()
            self.assertEqual(
                [json.loads(line)["thread_id"] for line in lines], ["RT_2"]
            )
            self.assertEqual(
                sorted(p.name for p in Path(tmp).iterdir()),
                ["audit.jsonl", "audit.jsonl.1"],
            )

    def test_a_log_under_one_mib_is_appended_without_rotation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            log_path = Path(tmp) / "audit.jsonl"
            log_path.write_bytes(b"x" * (1024 * 1024 - 1))
            with mock.patch.dict(
                "os.environ",
                {"SOURCE_CONTROL_RESOLVE_THREAD_AUDIT_LOG": str(log_path)},
                clear=False,
            ):
                resolver.append_resolve_thread_audit({"thread_id": "RT_3"})
            self.assertFalse((Path(tmp) / "audit.jsonl.1").exists())
            self.assertGreater(log_path.stat().st_size, 1024 * 1024 - 1)


class ResolveThreadAuditPathTests(unittest.TestCase):
    """Another plugin's SessionStart hook can export its own data dir into every
    Bash call as CLAUDE_PLUGIN_DATA; the audit log must never land there, and
    never outside the plugin data directory."""

    def path_with(
        self, plugin_data: str, config: str, script: Path | None = None
    ) -> Path | None:
        env = {"CLAUDE_PLUGIN_DATA": plugin_data, "CLAUDE_CONFIG_DIR": config}
        with mock.patch.dict("os.environ", env, clear=False):
            os.environ.pop("SOURCE_CONTROL_RESOLVE_THREAD_AUDIT_LOG", None)
            return resolver.resolve_thread_audit_log_path(
                script or Path("/repo/plugins/source-control/skills/x.py")
            )

    def test_inherited_value_naming_this_plugin_is_used(self) -> None:
        own = "/d/source-control-melodic-software"
        self.assertEqual(
            self.path_with(own, "/cfg"),
            Path(own) / "source-control" / "resolve-thread-audit.jsonl",
        )

    def test_another_plugins_value_falls_back_to_the_existing_data_dir(self) -> None:
        with tempfile.TemporaryDirectory() as cfg:
            data = Path(cfg) / "plugins" / "data" / "source-control-mkt"
            data.mkdir(parents=True)
            self.assertEqual(
                self.path_with("/d/codex-openai-codex", cfg),
                data / "source-control" / "resolve-thread-audit.jsonl",
            )

    def test_an_installed_script_derives_the_data_dir_from_its_cache_path(self) -> None:
        with tempfile.TemporaryDirectory() as cfg:
            script = (
                Path(cfg)
                / "plugins"
                / "cache"
                / "mkt"
                / "source-control"
                / "9.9.9"
                / "skills"
                / "babysit-prs"
                / "scripts"
                / "babysit_resolve_thread.py"
            )
            self.assertEqual(
                self.path_with("", cfg, script),
                Path(cfg).resolve()
                / "plugins"
                / "data"
                / "source-control-mkt"
                / "source-control"
                / "resolve-thread-audit.jsonl",
            )

    def test_no_data_dir_writes_nothing_and_warns(self) -> None:
        with (
            tempfile.TemporaryDirectory() as cfg,
            tempfile.TemporaryDirectory() as home,
        ):
            env = {"CLAUDE_PLUGIN_DATA": "", "CLAUDE_CONFIG_DIR": cfg, "HOME": home}
            err = io.StringIO()
            with (
                mock.patch.dict("os.environ", env, clear=False),
                mock.patch.object(
                    resolver, "__file__", "/repo/plugins/source-control/skills/x.py"
                ),
                contextlib.redirect_stderr(err),
            ):
                os.environ.pop("SOURCE_CONTROL_RESOLVE_THREAD_AUDIT_LOG", None)
                resolver.append_resolve_thread_audit({"thread_id": "RT_4"})
            self.assertEqual(list(Path(cfg).rglob("*")), [])
            self.assertEqual(list(Path(home).rglob("*")), [])
            self.assertIn("resolve-thread audit not recorded", err.getvalue())
            self.assertIn("thread_id=RT_4", err.getvalue())


if __name__ == "__main__":
    unittest.main()
