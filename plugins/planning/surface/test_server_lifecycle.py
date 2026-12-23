# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/surface/schema/event.schema.json plugins/planning/surface/schema/responses.schema.json plugins/planning/surface/schema/visual.schema.json plugins/planning/surface/schema/questions.schema.json
"""Isolated lifecycle tests verifying server_lifecycle runs without importing the op layer."""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import round_store  # noqa: E402
import server_lifecycle  # noqa: E402


class TestServerLifecycleIsolation(unittest.TestCase):
    """Lifecycle helpers live outside round.py and never pull in the op layer."""

    def test_importing_server_lifecycle_does_not_import_round(self) -> None:
        code = (
            "import sys\n"
            f"sys.path.insert(0, {str(HERE)!r})\n"
            "import server_lifecycle\n"
            "assert 'round' not in sys.modules, list(sys.modules)\n"
            "print('isolated')\n"
        )
        proc = subprocess.run(  # noqa: S603
            [sys.executable, "-c", code],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertEqual(proc.stdout.strip(), "isolated")

    def test_emoji_flag_and_pacing_value_parsing(self) -> None:
        self.assertFalse(server_lifecycle.emoji_flag("false"))
        self.assertFalse(server_lifecycle.emoji_flag("OFF"))
        self.assertTrue(server_lifecycle.emoji_flag("true"))
        self.assertTrue(server_lifecycle.emoji_flag("${user_config.emoji}"))
        self.assertEqual(server_lifecycle.pacing_value("SINGLE"), "single")
        self.assertEqual(server_lifecycle.pacing_value("round"), "round")
        self.assertEqual(server_lifecycle.pacing_value(""), "round")

    def test_default_browser_failure_prints_one_stderr_line(self) -> None:
        buf = io.StringIO()
        with (
            mock.patch.object(server_lifecycle.webbrowser, "open", return_value=False),
            contextlib.redirect_stderr(buf),
        ):
            server_lifecycle.open_browser("http://127.0.0.1:1/", None)
        lines = buf.getvalue().strip().splitlines()
        self.assertEqual(len(lines), 1)
        self.assertIn("could not open a browser", lines[0])

    def test_read_user_settings_handles_missing_and_valid_files(self) -> None:
        self.assertEqual(server_lifecycle.read_user_settings(None), {})
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_text(json.dumps({"browserCommand": "echo"}), encoding="utf-8")
            self.assertEqual(
                server_lifecycle.read_user_settings(path),
                {"browserCommand": "echo"},
            )

    def test_ensure_running_exits_5_when_server_does_not_start(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            data_dir = Path(tmp)
            dead = subprocess.Popen([sys.executable, "-c", "pass"])
            self.addCleanup(dead.wait)
            err = io.StringIO()
            args = argparse.Namespace(
                port=0,
                open=False,
                user_settings=None,
                emoji_markers=None,
                pacing=None,
            )
            with (
                mock.patch.object(server_lifecycle, "start_server", return_value=dead),
                contextlib.redirect_stderr(err),
                self.assertRaises(SystemExit) as cm,
            ):
                server_lifecycle.cmd_ensure_running(data_dir, args)
            self.assertEqual(cm.exception.code, round_store.EXIT_SERVER_DID_NOT_START)
            self.assertIn("the server did not start", err.getvalue())

    def test_stop_on_missing_dir_reports_not_running(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            missing = Path(tmp) / "absent"
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                server_lifecycle.cmd_stop(missing, argparse.Namespace())
            self.assertEqual(out.getvalue().strip(), "not running")


if __name__ == "__main__":
    unittest.main()
