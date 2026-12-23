# test-scope: lib/ui-feedback/dev-origin.mjs lib/ui-feedback/harness-fence.mjs
"""Tests for the --dev-origin argument of notes-bridge: which origins it takes and refuses at start.

python3 -m unittest test_dev_origin_at_start     (from lib/ui-feedback/)
"""

import contextlib
import io
import sys
import unittest
from pathlib import Path
from typing import Any, cast

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "session-bridge"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import node_gate
import notes_bridge

nb = cast("Any", notes_bridge)
needs_node = cast("Any", node_gate).needs_node
DEV = "http://localhost:5173"


@needs_node
class TestDevOriginAtStart(unittest.TestCase):
    def test_a_canonical_origin_is_taken(self) -> None:
        self.assertEqual(nb.dev_origin(DEV), DEV)
        local = "http://127.0.0.1:3000"
        self.assertEqual(nb.dev_origin(local), local)

    def test_a_host_the_bridge_does_not_answer_on_is_refused_at_start(self) -> None:
        for bad in ("http://app.test:3000", "https://localhost.example"):
            for cmd in ("ensure-running", "serve"):
                with (
                    self.subTest(bad=bad, cmd=cmd),
                    contextlib.redirect_stderr(io.StringIO()) as err,
                    self.assertRaises(SystemExit) as stop,
                ):
                    nb.main(["--dir", "unused", cmd, "--dev-origin", bad])
                self.assertEqual(stop.exception.code, 2)
                self.assertIn("not on a host the bridge answers on", err.getvalue())

    def test_an_input_that_is_not_its_own_origin_is_refused_at_start(self) -> None:
        for bad in (
            "http://localhost:80",
            "http://localhost:5173/",
            "HTTP://localhost:5173",
        ):
            for cmd in ("ensure-running", "serve"):
                with (
                    self.subTest(bad=bad, cmd=cmd),
                    contextlib.redirect_stderr(io.StringIO()) as err,
                    self.assertRaises(SystemExit) as stop,
                ):
                    nb.main(["--dir", "unused", cmd, "--dev-origin", bad])
                self.assertEqual(stop.exception.code, 2)
                self.assertIn("is not its own origin", err.getvalue())


if __name__ == "__main__":
    unittest.main()
