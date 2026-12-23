from __future__ import annotations

import sys
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

if str(Path(__file__).resolve().parent.parent) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import share

share_cli: Any = share


class TestReplaceServer(unittest.TestCase):
    def test_ensure_running_waits_for_the_ports_when_it_replaces_an_old_build(self):
        steps = mock.Mock()
        steps.start_server.return_value = {"port": 5002}
        args = share_cli.parser().parse_args(["--dir", "x", "ensure-running"])
        ports = {"guest": 5001, "control": 5002}
        with (
            mock.patch.object(share_cli, "live", return_value={"port": 5002}),
            mock.patch.object(share_cli.bridge, "stale_build", return_value="old"),
            mock.patch.object(share_cli.bridge, "read_json", return_value=ports),
            mock.patch.object(share_cli, "stop_server", steps.stop_server),
            mock.patch.object(share_cli, "wait_ports_free", steps.wait_ports_free),
            mock.patch.object(share_cli, "start_server", steps.start_server),
        ):
            share_cli._ensure_bring_up_server(Path("x"), args, True, False)
        self.assertEqual(
            [name for name, _, _ in steps.mock_calls],
            ["stop_server", "wait_ports_free", "start_server"],
        )
        steps.wait_ports_free.assert_called_once_with(5001, 5002)


if __name__ == "__main__":
    unittest.main()
