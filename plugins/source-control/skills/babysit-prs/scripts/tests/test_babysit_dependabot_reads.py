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

    def test_outside_collaborator_trust_policy(self) -> None:
        body = (
            f"{dependabot.REBASE_COMMAND}\n"
            f"<!-- babysit-dependabot-rebase base={SHA} -->"
        )
        at = "2026-10-16T12:00:00Z"
        ts = datetime(2026, 10, 16, 12, tzinfo=UTC)
        unlisted_collab = {
            "user": {"login": "outside-collab", "id": 999},
            "author_association": "COLLABORATOR",
            "created_at": at,
            "body": body,
        }
        listed_collab = {
            "user": {"login": "listed-collab", "id": 42},
            "author_association": "COLLABORATOR",
            "created_at": at,
            "body": body,
        }
        private_member = {
            "user": {"login": "private-member", "id": 101},
            "author_association": "CONTRIBUTOR",
            "created_at": at,
            "body": body,
        }
        public_member = {
            "user": {"login": "org-member", "id": 555},
            "author_association": "MEMBER",
            "created_at": at,
            "body": body,
        }
        self.assertNotIn("COLLABORATOR", dependabot.TRUSTED_ASSOCIATIONS)
        listed = frozenset({42, 101})
        self.assertEqual(
            dependabot.counted_requests([unlisted_collab], (), trusted_humans=listed),
            [],
        )
        self.assertEqual(
            dependabot.counted_requests([listed_collab], (), trusted_humans=listed),
            [(SHA, ts)],
        )
        self.assertEqual(
            dependabot.counted_requests([private_member], (), trusted_humans=listed),
            [(SHA, ts)],
        )
        self.assertEqual(
            dependabot.counted_requests(
                [listed_collab, private_member], (), trusted_humans=frozenset()
            ),
            [],
        )
        self.assertEqual(
            dependabot.counted_requests(
                [public_member], (), trusted_humans=frozenset()
            ),
            [(SHA, ts)],
        )
        self.assertEqual(
            dependabot.counted_requests([unlisted_collab], (), trusted_humans=None),
            [(SHA, ts)],
        )


if __name__ == "__main__":
    unittest.main()
