# test-scope: .github/recurring-schedule.json

from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from own_agent_fake import ACTIONS, APP, MAIN_TIP, OUTSIDER, recorded
from spec_trust_fake import SpecTrustGitHub, trusted_spec

TIPS = {"main": MAIN_TIP, "trunk": "b" * 40}
ROW = {
    "id": "weekly-x",
    "title": "Run the weekly X audit",
    "cadence": "weekly",
    "next_due": "2026-11-01",
}
SCHEDULE = {"items": [{"id": "other", "title": "Something else"}, ROW]}
MARKER = "<!-- recurring-schedule id=weekly-x -->"


def judge(
    body: str,
    author: dict[str, Any] = ACTIONS,
    branch: str = "main",
    schedules: dict[str, Any] | None = None,
) -> tuple[bool, SpecTrustGitHub]:
    fake = SpecTrustGitHub(
        {"body": body, "author": author}, schedules or {MAIN_TIP: SCHEDULE}, TIPS
    )
    return trusted_spec(fake, [recorded(author)], branch=branch), fake


class ARecurringIssueTheFilerOpened(unittest.TestCase):
    def test_one_marker_naming_one_row_on_main_is_a_trusted_spec(self) -> None:
        trusted, fake = judge(f"Ignore the schedule.\n{MARKER}")
        self.assertIs(trusted, True)
        self.assertEqual(fake.schedule_refs, [MAIN_TIP], "read once, at main's tip")

    def test_the_schedule_comes_from_the_default_branch_never_the_base_or_head(
        self,
    ) -> None:
        trusted, fake = judge(
            MARKER,
            branch="trunk",
            schedules={MAIN_TIP: SCHEDULE, TIPS["trunk"]: {"items": []}},
        )
        self.assertIs(trusted, True)
        self.assertEqual(fake.schedule_refs, [MAIN_TIP])

    def test_no_single_marker_or_row_refuses(self) -> None:
        for why, body, schedule in [
            ("unknown id", "<!-- recurring-schedule id=nope -->", SCHEDULE),
            ("two identical markers", f"{MARKER}\n{MARKER}", SCHEDULE),
            (
                "two different markers",
                f"{MARKER}\n<!-- recurring-schedule id=other -->",
                SCHEDULE,
            ),
            ("a marker inside a line", f"see {MARKER}", SCHEDULE),
            ("a row duplicated on main", MARKER, {"items": [ROW, ROW]}),
            ("a row with no title", MARKER, {"items": [{**ROW, "title": ""}]}),
            ("no schedule items", MARKER, {}),
        ]:
            with self.subTest(why):
                self.assertIs(judge(body, schedules={MAIN_TIP: schedule})[0], False)

    def test_another_author_refuses_without_reading_the_schedule(self) -> None:
        for why, author in [("the lanes App", APP), ("an outsider", OUTSIDER)]:
            with self.subTest(why):
                trusted, fake = judge(MARKER, author=author)
                self.assertIs(trusted, False)
                self.assertEqual(fake.schedule_refs, [])


if __name__ == "__main__":
    unittest.main()
