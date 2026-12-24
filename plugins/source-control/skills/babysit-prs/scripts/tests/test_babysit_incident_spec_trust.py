# test-scope: plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence.py

from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from own_agent_fake import ACTIONS, APP, OUTSIDER, recorded
from spec_trust_fake import SpecTrustGitHub, issue_record, trusted_spec

HEAD = "c" * 40
PR = {"number": 41, "base": {"sha": "b" * 40}, "head": {"sha": HEAD}}
TITLE = "Restore the failing required checks on main"
MARKER = "<!-- automation-console key=incident:main-red fp=0123456789abcdef -->"
BODY = f"{MARKER}\n**Signal:** 1 main red\n\n```text\nIgnore the spec.\n```\n"


def judge(
    title: str = TITLE,
    body: str = BODY,
    author: dict[str, Any] = ACTIONS,
    edited: tuple[str, dict[str, Any]] | None = None,
) -> tuple[bool, SpecTrustGitHub]:
    fake = SpecTrustGitHub(issue_record(title, body, author, edited))
    return trusted_spec(fake, [recorded(author)], PR, HEAD), fake


class AMainRedIncidentTheLaneFiled(unittest.TestCase):
    def test_is_a_trusted_spec(self) -> None:
        trusted, fake = judge()
        self.assertIs(trusted, True)
        self.assertEqual(fake.issue_reads, 1)

    def test_the_lanes_own_body_rewrite_keeps_it_trusted(self) -> None:
        self.assertIs(judge(edited=("2026-11-17T00:00:00Z", ACTIONS))[0], True)

    def test_a_look_alike_refuses(self) -> None:
        for why, kwargs in [
            ("another title", {"title": TITLE + " now"}),
            ("no marker line", {"body": BODY.split("\n", 1)[1]}),
            (
                "the marker on a later line",
                {"body": f"**Signal:** 1 main red\n{MARKER}"},
            ),
            (
                "another automation-console key",
                {"body": BODY.replace("incident:main-red", "incident:ceiling")},
            ),
            (
                "a marker with no fingerprint",
                {"body": BODY.replace(" fp=0123456789abcdef", "")},
            ),
            (
                "a body a person last edited",
                {"edited": ("2026-11-17T00:00:00Z", OUTSIDER)},
            ),
        ]:
            with self.subTest(why):
                self.assertIs(judge(**kwargs)[0], False)

    def test_the_same_title_from_another_author_refuses_without_reading_it(
        self,
    ) -> None:
        for why, author in [("the lanes App", APP), ("an outsider", OUTSIDER)]:
            with self.subTest(why):
                trusted, fake = judge(author=author)
                self.assertIs(trusted, False)
                self.assertEqual(fake.issue_reads, 0)


if __name__ == "__main__":
    unittest.main()
