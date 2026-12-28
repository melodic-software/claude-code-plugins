from __future__ import annotations

import pathlib
import sys
import unittest
from collections.abc import Sequence
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_dependabot as dependabot
from babysit_dependabot_review_only import review_only


def review_only_policy(*entries: dict[str, str]) -> dict[str, Any]:
    return {
        "autoMerge": {
            "reviewOnly": [
                {
                    "repository": "melodic-software/claude-code-plugins",
                    "ecosystem": "npm",
                    "directory": "/",
                    "dependency": "@anthropic-ai/claude-code",
                    "reviewed": "2026-10-17",
                    "basis": "runs with a secret",
                    "control": "docs/x.md#control",
                    **entry,
                }
                for entry in entries
            ]
        }
    }


class ReviewOnly(unittest.TestCase):
    REPO = "melodic-software/claude-code-plugins"
    ROOT = "dependabot/npm_and_yarn/npm-minor-patch-ba695db9ca"
    UPDATES = (
        dependabot.Update("@anthropic-ai/claude-code", False),
        dependabot.Update("@biomejs/biome", False),
    )

    def reasons(
        self,
        policy: Any,
        head_ref: str = ROOT,
        paths: Sequence[str] | None = ("package.json", "package-lock.json"),
    ) -> tuple[str, ...]:
        return review_only(policy, self.REPO, head_ref, self.UPDATES, paths)

    def test_a_listed_dependency_is_review_only(self) -> None:
        self.assertEqual(
            self.reasons(
                review_only_policy(
                    {}, {"repository": "Melodic-Software/Claude-Code-Plugins"}
                )
            ),
            ("review-only:@anthropic-ai/claude-code",),
        )

    def test_each_branch_ecosystem_maps_to_its_dependabot_yml_spelling(self) -> None:
        for segment, ecosystem in (
            ("npm_and_yarn", "npm"),
            ("pip", "pip"),
            ("github_actions", "github-actions"),
            ("dotnet_sdk", "dotnet-sdk"),
            ("go_modules", "gomod"),
        ):
            with self.subTest(segment=segment):
                policy = review_only_policy({"ecosystem": ecosystem})
                self.assertEqual(
                    self.reasons(policy, f"dependabot/{segment}/x-1.0.1"),
                    ("review-only:@anthropic-ai/claude-code",),
                )

    def test_another_repo_ecosystem_directory_or_dependency_does_not_match(
        self,
    ) -> None:
        for fields in (
            {"repository": "melodic-software/standards"},
            {"ecosystem": "pip"},
            {"directory": "/plugins/miro/server"},
            {"dependency": "@playwright/cli"},
        ):
            with self.subTest(fields=fields):
                self.assertEqual(self.reasons(review_only_policy(fields)), ())

    def test_a_star_covers_every_dependency_of_its_ecosystem_and_folder(self) -> None:
        self.assertEqual(
            self.reasons(review_only_policy({"dependency": "*"})), ("review-only:*",)
        )
        for fields in (
            {"repository": "melodic-software/standards"},
            {"ecosystem": "pip"},
            {"directory": "/plugins/miro/server"},
        ):
            with self.subTest(fields=fields):
                policy = review_only_policy({"dependency": "*", **fields})
                self.assertEqual(self.reasons(policy), ())

    def test_the_directory_is_the_changed_paths_folder(self) -> None:
        policy = review_only_policy({"directory": "/plugins/miro/server"})
        miro = [
            "plugins/miro/server/package.json",
            "plugins/miro/server/package-lock.json",
        ]
        self.assertEqual(
            self.reasons(policy, paths=miro), ("review-only:@anthropic-ai/claude-code",)
        )
        self.assertEqual(self.reasons(review_only_policy({}), paths=miro), ())

    ACTIONS = "dependabot/github_actions/actions/checkout-4.2.0"

    def test_a_root_github_actions_entry_covers_workflow_and_actions_files(
        self,
    ) -> None:
        policy = review_only_policy({"ecosystem": "github-actions"})
        for path in (
            ".github/workflows/claude.yml",
            ".github/actions/setup/action.yml",
        ):
            with self.subTest(path=path):
                self.assertEqual(
                    self.reasons(policy, self.ACTIONS, [path]),
                    ("review-only:@anthropic-ai/claude-code",),
                )
        self.assertEqual(
            self.reasons(policy, self.ACTIONS, ["plugins/x/action.yml"]), ()
        )

    def test_a_github_actions_entry_for_a_folder_covers_the_action_file_there(
        self,
    ) -> None:
        policy = review_only_policy(
            {"ecosystem": "github-actions", "directory": "/plugins/x"}
        )
        self.assertEqual(
            self.reasons(policy, self.ACTIONS, ["plugins/x/action.yml"]),
            ("review-only:@anthropic-ai/claude-code",),
        )
        self.assertEqual(
            self.reasons(policy, self.ACTIONS, [".github/workflows/claude.yml"]), ()
        )

    def test_a_directory_glob_matches_the_changed_paths_folder(self) -> None:
        policy = review_only_policy({"directory": "/plugins/*/server"})
        self.assertEqual(
            self.reasons(policy, paths=["plugins/miro/server/package.json"]),
            ("review-only:@anthropic-ai/claude-code",),
        )

    def test_unread_paths_match_any_directory(self) -> None:
        policy = review_only_policy({"directory": "/plugins/miro/server"})
        self.assertEqual(
            self.reasons(policy, paths=None),
            ("review-only:@anthropic-ai/claude-code",),
        )

    def test_an_unreadable_policy_is_review(self) -> None:
        for policy in (
            None,
            [],
            {},
            {"autoMerge": {}},
            {"autoMerge": {"reviewOnly": {}}},
            {"autoMerge": {"reviewOnly": [{"dependency": "x"}]}},
        ):
            with self.subTest(policy=policy):
                self.assertEqual(
                    self.reasons(policy), ("dependabot-policy-unreadable",)
                )

    def test_an_empty_list_lists_nothing(self) -> None:
        self.assertEqual(self.reasons({"autoMerge": {"reviewOnly": []}}), ())
