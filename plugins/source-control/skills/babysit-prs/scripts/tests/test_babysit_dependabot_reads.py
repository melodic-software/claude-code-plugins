from __future__ import annotations

import pathlib
import sys
import unittest
from datetime import UTC, datetime

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_dependabot as dependabot

SHA = "d" * 40
IDENTITY = "agent-lanes[bot]"


class CountedRequests(unittest.TestCase):
    def test_the_time_is_read_or_none(self) -> None:
        body = (
            f"{dependabot.REBASE_COMMAND}\n"
            f"<!-- babysit-dependabot-rebase base={SHA} -->"
        )
        for at, expected in (
            ("2026-10-16T12:00:00Z", datetime(2026, 10, 16, 12, tzinfo=UTC)),
            ("2026-10-16T14:00:00+02:00", datetime(2026, 10, 16, 12, tzinfo=UTC)),
            ("not a time", None),
            (None, None),
        ):
            with self.subTest(at=at):
                comment = {
                    "user": {"login": IDENTITY},
                    "created_at": at,
                    "body": body,
                }
                self.assertEqual(
                    dependabot.counted_requests([comment], (IDENTITY,)),
                    [(SHA, expected)],
                )


if __name__ == "__main__":
    unittest.main()
