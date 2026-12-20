#!/usr/bin/env python3
# test-scope: plugins/harness-ops/skills/inventory/scripts/docs_crosscheck.py
# test-scope: plugins/harness-ops/scripts/fetch-docs.sh
"""The docs page read: its retry waits and requests fit inside its time limit."""

from __future__ import annotations

import pathlib
import re
import unittest
from unittest import mock

import docs_crosscheck


class TestDocsFetchLimit(unittest.TestCase):
    def test_retry_waits_and_both_requests_fit_the_call_limit(self) -> None:
        with (
            mock.patch("docs_crosscheck._bash", return_value="bash"),
            mock.patch("docs_crosscheck.subprocess.run", side_effect=OSError) as run,
        ):
            docs_crosscheck.fetch_text("anthropic", docs_crosscheck.COMMANDS_URL)
        cmd: list[str] = run.call_args.args[0]
        limit: int = run.call_args.kwargs["timeout"]
        waits = int(cmd[cmd.index("--max-retry-wait") + 1])
        fetcher = pathlib.Path(cmd[1]).read_text(encoding="utf-8")
        request_limits = re.findall(r"--max-time (\d+)", fetcher)
        self.assertEqual(len(request_limits), 1)
        self.assertGreater(waits, 0)
        self.assertLessEqual(waits + 2 * int(request_limits[0]), limit)


if __name__ == "__main__":
    unittest.main()
