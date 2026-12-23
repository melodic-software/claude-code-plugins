from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_gh as gh
import babysit_gh_pulls as gh_pulls
import babysit_gh_transport as gh_transport


class OwnerListingTests(unittest.TestCase):
    def test_each_author_is_listed_in_every_repository_of_the_owner(self) -> None:
        listed: list[tuple[str, str]] = []

        def fake_gh_json(args: list[str]) -> Any:
            if args[0] == "search":
                return []
            listed.append(
                (args[args.index("-R") + 1], args[args.index("--author") + 1])
            )
            return [{"number": len(listed)}]

        with (
            mock.patch.object(gh_transport, "gh_json", side_effect=fake_gh_json),
            mock.patch.object(
                gh_pulls, "list_repos_for_owner", return_value=["owner/a", "owner/b"]
            ),
        ):
            found, errors = gh.discover_prs(
                owners=["owner"], authors=["alice", "bob"], limit=100
            )
        self.assertEqual(
            listed,
            [
                ("owner/a", "alice"),
                ("owner/b", "alice"),
                ("owner/a", "bob"),
                ("owner/b", "bob"),
            ],
        )
        self.assertEqual(
            found, [("owner/a", 1), ("owner/a", 3), ("owner/b", 2), ("owner/b", 4)]
        )
        self.assertEqual(errors, [])


if __name__ == "__main__":
    unittest.main()
