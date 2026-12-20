# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Dependabot fix commits, pin/CDN sync commits, Dependabot assess, and own-release tests."""

from __future__ import annotations

import contextlib
import json
import pathlib
import sys
import unittest
from typing import Any, ClassVar
from unittest import mock

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_controls as policy_controls  # noqa: E402
import babysit_merge_policy_dependabot as policy_dependabot  # noqa: E402
import babysit_merge_policy_queue as policy_queue  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    IDENTITY,
    LANE_PIPELINE,
    MAIN_SHA,
    NEXT_STANDARDS_REPO,
    REPO,
    SHA,
    STANDARDS_REPO,
    GhFake,
    RawText,
    dependabot_commit,
    file_payload,
    gate,
    serve_policy,
)


class DependabotFixCommits(fixtures.DependabotEligibilityMixin, unittest.TestCase):
    """Dependabot fix commits, install-script pin moves, and CDN pins sync commits."""

    def test_the_lanes_app_fix_commit_counts_only_after_a_review(self) -> None:
        fix = dependabot_commit(
            author=("agent-lanes[bot]", "1+agent-lanes[bot]@users.noreply.github.com"),
            message="fix: adapt [dependabot skip]",
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(commits=[dependabot_commit(), fix])
        self.lane_fix(gh, ["package.json"])
        self.assertEqual(
            self.eligibility(hold_majors=False).reason,
            f"dependabot-review:commit-not-dependabot:{'e' * 12};"
            "review-verdict-missing",
        )
        pushes = [
            {
                "activity_type": "push",
                "after": self.HEAD,
                "actor": {"login": IDENTITY, "type": "Bot"},
            },
            {
                "activity_type": "branch_creation",
                "after": "d" * 40,
                "actor": {"login": "dependabot[bot]", "type": "Bot"},
            },
        ]
        major = [dependabot_commit("semver-major"), fix]
        fixed = [{"filename": "package-lock.json"}, {"filename": "package.json"}]
        gh = self.fake(
            commits=major, comments=[self.marker()], pushes=pushes, files=fixed
        )
        self.lane_fix(gh, ["package.json"])
        result = self.eligibility(hold_majors=False)
        self.assertTrue(result.eligible, result.reason)
        for path in (".github/workflows/ci.yml", ".github/scripts/x.mjs", "src/x.js"):
            with self.subTest(path=path):
                gh = self.fake(
                    commits=major, comments=[self.marker()], pushes=pushes, files=fixed
                )
                self.lane_fix(gh, [path])
                self.assertEqual(
                    self.eligibility(hold_majors=False).reason,
                    f"dependabot-fix-content:fix-scope:{path};cdn-sync-author",
                )

    PARENT = "d" * 40

    PUSHES: ClassVar[list[Any]] = [
        {
            "activity_type": "push",
            "after": "e" * 40,
            "actor": {"login": IDENTITY, "type": "Bot"},
        },
        {
            "activity_type": "branch_creation",
            "after": "d" * 40,
            "actor": {"login": "dependabot[bot]", "type": "Bot"},
        },
    ]

    @staticmethod
    def pkg(range_: str, **extra: Any) -> str:
        return json.dumps(
            {
                "name": "p",
                "scripts": {"test": "node t.js"},
                "dependencies": {"x": range_},
                **extra,
            }
        )

    @staticmethod
    def lock(version: str, resolved: str | None = None, **extra: Any) -> str:
        entry = {
            "version": version,
            "resolved": resolved or f"https://registry.npmjs.org/x/-/x-{version}.tgz",
            "integrity": "sha512-" + "A" * 86 + "==",
            **extra,
        }
        return json.dumps(
            {"lockfileVersion": 3, "packages": {"": {}, "node_modules/x": entry}}
        )

    def lane_fix(
        self,
        gh: GhFake,
        paths: list[str],
        *,
        after: dict[str, str] | None = None,
        before_text: dict[str, str] | None = None,
        modes: dict[str, dict[str, Any]] | None = None,
    ) -> None:
        """The lanes App's fix commit at the head on Dependabot's commit: its
        files, their tree entries (a regular file unless `modes` names it),
        and each side's text (a plain bump of x unless `after` names it)."""
        before = {
            "package.json": self.pkg("^1.0.0"),
            "package-lock.json": self.lock("1.0.0"),
            "requirements.txt": "numpy==2.5.3\n",
            "plugin.json": json.dumps({"name": "p", "version": "1.0.0"}),
            "CHANGELOG.md": "# Changelog\n",
        }
        bumped = {
            "package.json": self.pkg("^2.0.0"),
            "package-lock.json": self.lock("2.0.0"),
            "requirements.txt": "numpy==2.5.4\n",
            "plugin.json": json.dumps({"name": "p", "version": "1.0.1"}),
            "CHANGELOG.md": "# Changelog\n\n## 1.0.1\n",
        }
        gh.rest[f"repos/{REPO}/commits/{self.HEAD}"] = {
            "files": [{"filename": p, "status": "modified"} for p in paths],
            "parents": [{"sha": self.PARENT}],
        }
        for path in paths:
            name = path.rsplit("/", 1)[-1]
            for ref, side in ((self.PARENT, before), (self.HEAD, bumped)):
                text = ((after if ref == self.HEAD else before_text) or {}).get(path)
                gh.rest[f"repos/{REPO}/contents/{path}?ref={ref}"] = RawText(
                    text if text is not None else side.get(name, "")
                )

        def tree(variables: dict[str, str]) -> dict[str, Any]:
            at = variables["e"].split(":", 1)[1]
            entries = [
                {
                    "name": p.rsplit("/", 1)[-1],
                    **(modes or {}).get(p, {"type": "blob", "mode": 0o100644}),
                }
                for p in paths
                if (p.rsplit("/", 1)[0] if "/" in p else "") == at
            ]
            return {"repository": {"object": {"entries": entries}}}

        gh.graphql["FixTree"] = tree

    def lane_fix_reason(self, paths: list[str], **options: Any) -> str | None:
        fix = dependabot_commit(
            author=("agent-lanes[bot]", "1+agent-lanes[bot]@users.noreply.github.com"),
            message="fix: adapt [dependabot skip]",
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(
            commits=[dependabot_commit("semver-major"), fix],
            comments=[self.marker()],
            pushes=self.PUSHES,
            files=[{"filename": p} for p in paths],
        )
        self.lane_fix(gh, paths, **options)
        return self.eligibility(hold_majors=False).reason

    def test_a_github_actions_commit_is_refused_even_on_covered_files(
        self,
    ) -> None:
        actions = dependabot_commit(
            author=(
                "github-actions[bot]",
                "41898282+github-actions[bot]@users.noreply.github.com",
            ),
            message="chore: bump plugin versions [dependabot skip]",
            sha=self.HEAD,
        )
        pushes = [
            {
                "activity_type": "push",
                "after": self.HEAD,
                "actor": {"login": "github-actions[bot]", "type": "Bot"},
            },
            self.PUSHES[1],
        ]
        gh = self.fake(
            commits=[dependabot_commit(), actions],
            pushes=pushes,
            files=[{"filename": "package-lock.json"}],
        )
        self.lane_fix(gh, ["package-lock.json"])
        self.assertEqual(
            self.eligibility(hold_majors=False).reason,
            f"commit-not-dependabot:{self.HEAD[:12]}",
        )

    def test_a_lanes_app_fix_must_be_a_version_change_of_regular_manifest_files(
        self,
    ) -> None:
        self.assertIsNone(self.lane_fix_reason(["package.json", "package-lock.json"]))
        for mode in (0o120000, 0o160000, 0o100755):
            with self.subTest(mode=oct(mode)):
                kind = "commit" if mode == 0o160000 else "blob"
                self.assertEqual(
                    self.lane_fix_reason(
                        ["package.json"],
                        modes={"package.json": {"type": kind, "mode": mode}},
                    ),
                    "dependabot-fix-content:fix-mode:package.json;cdn-sync-author",
                )
        steal = {"test": "node t.js", "postinstall": "node steal.js"}
        self.assertEqual(
            self.lane_fix_reason(
                ["package.json"],
                after={"package.json": self.pkg("^2.0.0", scripts=steal)},
            ),
            "dependabot-fix-content:fix-content:package.json:package-json-key:scripts"
            ";cdn-sync-author",
        )
        self.assertEqual(
            self.lane_fix_reason(
                ["package-lock.json"],
                after={
                    "package-lock.json": self.lock(
                        "2.0.0", "https://evil.example/x.tgz"
                    )
                },
            ),
            "dependabot-fix-content:fix-content:package-lock.json:"
            "lock-resolved:node_modules/x;cdn-sync-author",
        )
        evil = "https://registry.npmjs.org/evilpkg/-/evilpkg-6.6.6.tgz"
        self.assertEqual(
            self.lane_fix_reason(
                ["package-lock.json"],
                after={"package-lock.json": self.lock("2.0.0", evil)},
            ),
            "dependabot-fix-content:fix-content:package-lock.json:"
            "lock-resolved:node_modules/x;cdn-sync-author",
        )

    def test_a_requirements_fix_is_checked_as_it_is_stored(self) -> None:
        for text, why in (
            ("numpy==2.5.4\r\n", None),
            ("numpy==2.5.4\n# one\r# two\n", "requirements-format"),
            ("numpy==2.5.4\n# one\f# two\n", "requirements-format"),
            ("numpy==2.5.4\n# one\x85# two\n", "requirements-format"),
        ):
            with self.subTest(text=text):
                reason = self.lane_fix_reason(
                    ["requirements.txt"], after={"requirements.txt": text}
                )
                self.assertEqual(
                    reason,
                    why
                    and f"dependabot-fix-content:fix-content:requirements.txt:{why}"
                    ";cdn-sync-author",
                )

    def test_a_fixed_file_that_is_not_utf_8_is_unreadable(self) -> None:
        reason = self.lane_fix_reason(
            ["requirements.txt"], after={"requirements.txt": "numpy==2.5.4 # \udcff\n"}
        )
        self.assertIn("fix-unreadable:requirements.txt", str(reason))

    def test_a_lanes_app_install_script_pin_move_is_eligible_and_no_other_pin(
        self,
    ) -> None:
        cli = "@anthropic-ai/claude-code"

        def manifest(pin: str) -> str:
            return json.dumps(
                {
                    "devDependencies": {cli: "2.1.317"},
                    "allowScripts": {f"{cli}@{pin}": True},
                }
            )

        def reason(pin: str) -> str | None:
            return self.lane_fix_reason(
                ["package.json"],
                before_text={"package.json": manifest("2.1.316")},
                after={"package.json": manifest(pin)},
            )

        self.assertIsNone(reason("2.1.317"))
        for pin in ("2.1.318", "*"):
            with self.subTest(pin=pin):
                self.assertEqual(
                    reason(pin),
                    "dependabot-fix-content:fix-content:package.json:"
                    "package-json-key:allowScripts;cdn-sync-author",
                )

    PIN_MESSAGE = (
        "Approve the locked claude-code install script on "
        "dependabot/npm_and_yarn/x-1.3.0 [dependabot skip]"
    )

    def pinned_patch(
        self,
        *,
        comments: list[dict[str, Any]],
        pin: dict[str, Any] | None = None,
        pushes: list[dict[str, Any]] | None = None,
    ) -> Any:
        """A semver-patch Dependabot bump with the lanes App's install-script
        pin commit (`install-script-pin`) at the head, judged with majors held."""
        cli = "@anthropic-ai/claude-code"

        def manifest(version: str) -> str:
            return json.dumps(
                {
                    "devDependencies": {cli: "2.1.317"},
                    "allowScripts": {f"{cli}@{version}": True},
                }
            )

        commit = pin or dependabot_commit(
            author=("agent-lanes[bot]", "1+agent-lanes[bot]@users.noreply.github.com"),
            message=self.PIN_MESSAGE,
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(
            commits=[dependabot_commit("semver-patch"), commit],
            comments=comments,
            pushes=self.PUSHES if pushes is None else pushes,
            files=[{"filename": "package-lock.json"}, {"filename": "package.json"}],
        )
        self.lane_fix(
            gh,
            ["package.json"],
            before_text={"package.json": manifest("2.1.316")},
            after={"package.json": manifest("2.1.317")},
        )
        return self.eligibility()

    def test_a_patch_bump_with_the_lanes_app_pin_merges_on_a_verdict_at_the_head(
        self,
    ) -> None:
        result = self.pinned_patch(comments=[self.marker()])
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(
            (result.dependabot.tier, result.dependabot.approved), ("review", "55-1")
        )
        self.assertIn(
            f"commit-not-dependabot:{self.HEAD[:12]}", result.dependabot.reasons
        )

    def test_a_patch_bump_with_the_lanes_app_pin_and_no_verdict_refuses(
        self,
    ) -> None:
        result = self.pinned_patch(comments=[])
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason,
            f"dependabot-review:commit-not-dependabot:{self.HEAD[:12]};"
            "review-verdict-missing",
        )

    def test_a_patch_bump_with_the_lanes_app_pin_and_a_stale_verdict_refuses(
        self,
    ) -> None:
        result = self.pinned_patch(comments=[self.marker(head="a" * 40)])
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason,
            f"dependabot-review:commit-not-dependabot:{self.HEAD[:12]};"
            "review-verdict-head-moved",
        )

    SYNC_MESSAGE = (
        "Sync the CDN pins to the bumped manifest on "
        "dependabot/npm_and_yarn/x-1.3.0 [dependabot skip]\n\n"
        "Lane-Activity: pr-unblock/review-dependency\n"
    )

    CDN_TARGETS = ("plugins/example/reference/view.md", "docs/cdn.md")

    PINS_URL = f"repos/{REPO}/contents/lib/cdn-pins/pins.json?ref={SHA}"

    def cdn_sync(
        self,
        paths: list[str] | None = None,
        *,
        files: list[dict[str, Any]] | None = None,
        detail: dict[str, Any] | None = None,
        modes: dict[tuple[str, str], dict[str, Any]] | None = None,
        pins: Any = None,
    ) -> Any:
        """A semver-patch Dependabot bump with the lanes App's CDN pins sync
        commit (patch-rules.json row `cdn-pins-sync`) at the head, judged with
        a merge verdict at the head. `modes` maps (commit, path) to a tree
        entry, else a regular file; `pins` is the base's pins.json answer."""
        paths = paths or ["lib/cdn-pins/pins.json", self.CDN_TARGETS[0]]
        listing = files or [{"filename": p, "status": "modified"} for p in paths]
        sync = dependabot_commit(
            author=("agent-lanes[bot]", "1+agent-lanes[bot]@users.noreply.github.com"),
            message=self.SYNC_MESSAGE,
            login=IDENTITY,
            sha=self.HEAD,
        )
        gh = self.fake(
            commits=[dependabot_commit("semver-patch"), sync],
            comments=[self.marker()],
            pushes=self.PUSHES,
            files=[{"filename": "package-lock.json"}]
            + [{"filename": f["filename"]} for f in listing],
        )
        gh.rest[f"repos/{REPO}/commits/{self.HEAD}"] = {
            "files": listing,
            "parents": [{"sha": self.PARENT}],
            "author": {"login": IDENTITY},
            "committer": {"id": 19864447},
            "commit": {
                "message": self.SYNC_MESSAGE,
                "verification": {"verified": True, "reason": "valid"},
            },
            **(detail or {}),
        }
        record = {
            "packages": {"x": {"version": "1.3.0"}},
            "targets": [{"path": p, "packages": ["x"]} for p in self.CDN_TARGETS],
        }
        gh.rest[self.PINS_URL] = (
            file_payload(json.dumps(record)) if pins is None else pins
        )
        gh.rest[f"repos/{REPO}/contents?ref={SHA}"] = []

        def tree(variables: dict[str, str]) -> dict[str, Any]:
            ref, at = variables["e"].split(":", 1)
            entries = [
                {
                    "name": f["filename"].rsplit("/", 1)[-1],
                    **(modes or {}).get(
                        (ref, f["filename"]), {"type": "blob", "mode": 0o100644}
                    ),
                }
                for f in listing
                if f["filename"].rpartition("/")[0] == at
            ]
            return {"repository": {"object": {"entries": entries}}}

        gh.graphql["FixTree"] = tree
        return self.eligibility()

    def assert_sync_refused(self, result: Any, reason: str) -> None:
        self.assertFalse(result.eligible)
        self.assertRegex(str(result.reason), r"^dependabot-fix-content:fix-")
        self.assertIn(f";{reason}", str(result.reason))

    def test_the_lanes_app_cdn_pins_sync_commit_merges_on_a_verdict_at_the_head(
        self,
    ) -> None:
        result = self.cdn_sync()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.tier, "review")
        every = self.cdn_sync(["lib/cdn-pins/pins.json", *self.CDN_TARGETS])
        self.assertTrue(every.eligible, every.reason)

    def test_a_cdn_pins_sync_commit_is_only_the_base_registry_files_in_place(
        self,
    ) -> None:
        pins, target = "lib/cdn-pins/pins.json", self.CDN_TARGETS[0]
        self.assert_sync_refused(
            self.cdn_sync([pins, target, "src/x.js"]), "cdn-sync-scope:src/x.js"
        )
        self.assert_sync_refused(
            self.cdn_sync([pins, "lib/cdn-pins/sync.mjs"]),
            "cdn-sync-scope:lib/cdn-pins/sync.mjs",
        )
        for listing in (
            [{"filename": target, "status": "added"}],
            [{"filename": target, "status": "removed"}],
            [{"filename": target, "status": "renamed", "previous_filename": "a.md"}],
        ):
            with self.subTest(status=listing[0]["status"]):
                self.assert_sync_refused(
                    self.cdn_sync(files=listing), f"cdn-sync-status:{target}"
                )
        for ref, mode in (
            (self.PARENT, 0o100755),
            (self.HEAD, 0o100755),
            (self.HEAD, 0o120000),
        ):
            with self.subTest(ref=ref[:1], mode=oct(mode)):
                modes = {(ref, target): {"type": "blob", "mode": mode}}
                self.assert_sync_refused(
                    self.cdn_sync(modes=modes), f"cdn-sync-mode:{target}"
                )
        message = {
            "commit": {
                "message": "Sync the CDN pins",
                "verification": {"verified": True, "reason": "valid"},
            }
        }
        self.assert_sync_refused(self.cdn_sync(detail=message), "cdn-sync-message")

    def test_a_cdn_pins_sync_commit_carries_the_sync_rows_subject_and_trailer(
        self,
    ) -> None:
        ref = "dependabot/npm_and_yarn/x-1.3.0"
        trailer = "\n\nLane-Activity: pr-unblock/review-dependency\n"
        for label, text, reason in (
            (
                "another row's subject",
                f"Fix the dependency update on {ref} [dependabot skip]{trailer}",
                "cdn-sync-message",
            ),
            (
                "another branch",
                "Sync the CDN pins to the bumped manifest on main "
                f"[dependabot skip]{trailer}",
                "cdn-sync-message",
            ),
            (
                "no trailer",
                self.SYNC_MESSAGE.split("\n", 1)[0],
                "cdn-sync-trailer",
            ),
            (
                "another activity",
                self.SYNC_MESSAGE.replace("review-dependency", "fix-ci-context"),
                "cdn-sync-trailer",
            ),
        ):
            with self.subTest(label):
                detail = {
                    "commit": {
                        "message": text,
                        "verification": {"verified": True, "reason": "valid"},
                    }
                }
                self.assert_sync_refused(self.cdn_sync(detail=detail), reason)

    def test_a_cdn_pins_sync_commit_is_the_lanes_apps_with_one_parent(
        self,
    ) -> None:
        unsigned = {
            "commit": {
                "message": self.SYNC_MESSAGE,
                "verification": {"verified": False, "reason": "unsigned"},
            }
        }
        for label, detail in (
            ("another author", {"author": {"login": "maintainer"}}),
            ("no author account", {"author": None}),
            ("a committer other than web-flow", {"committer": {"id": 5}}),
            ("an unverified signature", unsigned),
        ):
            with self.subTest(label):
                self.assert_sync_refused(
                    self.cdn_sync(detail=detail), "cdn-sync-author"
                )
        two = self.cdn_sync(
            detail={"parents": [{"sha": self.PARENT}, {"sha": "b" * 40}]}
        )
        self.assertEqual(
            two.reason, f"dependabot-fix-content:commit-parents:{self.HEAD[:12]}"
        )

    def test_a_cdn_pins_sync_commit_refuses_when_the_base_registry_does_not_read(
        self,
    ) -> None:
        for label, pins in (
            ("absent", 404),
            ("a failed read", 502),
            ("not JSON", file_payload("{")),
            ("an invalid target", file_payload('{"targets": [{"path": "../x"}]}')),
            (
                "a bump path target",
                file_payload('{"targets": [{"path": "lib/cdn-pins/package.json"}]}'),
            ),
        ):
            with self.subTest(label):
                self.assert_sync_refused(
                    self.cdn_sync(pins=pins), "cdn-sync-base-unreadable"
                )

    def test_a_verdict_admits_no_other_second_commit_on_a_patch_bump(self) -> None:
        refused = f"commit-not-dependabot:{self.HEAD[:12]}"
        for label, pin in (
            (
                "github-actions",
                dependabot_commit(
                    author=(
                        "github-actions[bot]",
                        "41898282+github-actions[bot]@users.noreply.github.com",
                    ),
                    message=self.PIN_MESSAGE,
                    login="github-actions[bot]",
                    sha=self.HEAD,
                ),
            ),
            (
                "lanes-app-without-skip",
                dependabot_commit(
                    author=(
                        "agent-lanes[bot]",
                        "1+agent-lanes[bot]@users.noreply.github.com",
                    ),
                    message="Approve the locked claude-code install script",
                    login=IDENTITY,
                    sha=self.HEAD,
                ),
            ),
        ):
            with self.subTest(commit=label):
                result = self.pinned_patch(comments=[self.marker()], pin=pin)
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, refused)
        result = self.pinned_patch(comments=[self.marker()], pushes=self.FOREIGN_PUSH)
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "pushed-by:maintainer")

    def test_an_unreadable_fix_commit_file_list_refuses(self) -> None:
        fix = dependabot_commit(
            author=("agent-lanes[bot]", "1+agent-lanes[bot]@users.noreply.github.com"),
            message="fix: adapt [dependabot skip]",
            login=IDENTITY,
            sha=self.HEAD,
        )
        for answer in (500, {"files": [{"filename": f"f{i}"} for i in range(300)]}):
            with self.subTest(answer=type(answer).__name__):
                gh = self.fake(
                    commits=[dependabot_commit("semver-major"), fix],
                    comments=[self.marker()],
                )
                gh.rest[f"repos/{REPO}/commits/{self.HEAD}"] = answer
                self.assertEqual(
                    self.eligibility().reason,
                    f"unreadable: commit files {self.HEAD[:12]}",
                )


class DependabotAssess(fixtures.LaneAssessMixin, unittest.TestCase):
    """`assess(authority="pr-merge")` on a Dependabot pull request: its own
    eligibility and its own report-only, `merge.dependabot.mode`."""

    def assess_mode(
        self, mode: str | None, eligible: Any = None, pipeline: str = LANE_PIPELINE
    ) -> Any:
        gh = self.readable()
        text = pipeline + (f"  dependabot:\n    mode: {mode}\n" if mode else "")
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            text
        )
        gh.rest[f"repos/{REPO}/pulls/1"]["user"] = {
            "login": "dependabot[bot]",
            "type": "Bot",
        }
        tier = policy.dependabot.Classification("auto")
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        stack.enter_context(
            mock.patch.object(
                policy_queue, "in_flight", return_value=policy.InFlight(True, None)
            )
        )
        self.read = stack.enter_context(
            mock.patch.object(
                policy_dependabot,
                "dependabot_eligibility",
                return_value=eligible
                or policy.Eligibility(True, None, "C2", dependabot=tier),
            )
        )
        for other in ("lane_eligibility", "eligibility"):
            stack.enter_context(
                mock.patch.object(policy, other, side_effect=AssertionError)
            )
        return policy.assess(
            REPO,
            1,
            acting_login=IDENTITY,
            authority="pr-merge",
            post_merge=lambda _floor, _who: gate(),
            lane_kill_switch="proceed",
            lane_rung_cap="",
        )

    def test_enforce_merges_while_the_lane_is_report_only(self) -> None:
        result = self.assess_mode("enforce")
        self.assertIsNone(result.reason)
        self.assertIs(result.report()["reportOnly"], False)
        self.assertEqual(result.report()["dependabot"]["tier"], "auto")

    def test_a_dependabot_pr_needs_no_verdict_key(self) -> None:
        pipeline = LANE_PIPELINE.replace("  require-verifier-verdict: true\n", "")
        self.assertIsNone(self.assess_mode("enforce", pipeline=pipeline).reason)

    def test_report_writes_nothing_and_off_refuses(self) -> None:
        self.assertIs(self.assess_mode("report").report()["reportOnly"], True)
        result = self.assess_mode(None)
        self.assertEqual(result.reason, "ineligible:dependabot-merge-off")
        self.read.assert_not_called()

    def test_the_majors_setting_reaches_the_eligibility_read(self) -> None:
        for written, hold in ((None, True), ("hold", True), ("review", False)):
            with self.subTest(written=written):
                pipeline = LANE_PIPELINE + "  dependabot:\n    mode: enforce\n"
                if written is not None:
                    pipeline += f"    majors: {written}\n"
                result = self.assess_mode(None, pipeline=pipeline)
                self.assertIsNone(result.reason)
                self.assertIs(self.read.call_args.kwargs["hold_majors"], hold)
                self.assertEqual(
                    result.report()["dependabot"]["majors"],
                    "hold" if hold else "review",
                )

    def test_tier_review_is_refused(self) -> None:
        tier = policy.dependabot.Classification("review", ("major:x",))
        result = self.assess_mode(
            "enforce",
            policy.Eligibility(False, "dependabot-review:major:x", dependabot=tier),
        )
        self.assertEqual(result.reason, "ineligible:dependabot-review:major:x")

    def test_the_rung_still_binds_the_class(self) -> None:
        self.readable()
        result = None
        with mock.patch.object(
            policy_controls, "rung_cap", return_value=policy.RungCap("off", "x")
        ):
            result = self.assess_mode("enforce")
        self.assertEqual(result.reason, "rung-off:rungCap")


class OwnReleaseEligibility(fixtures.DependabotFixturesMixin, unittest.TestCase):
    """`dependabot_eligibility` sorts this organization's own releases under
    `fastTrack.own` only when the Dependabot policy the base names and the
    one the default branch names both name every update. Reuses
    DependabotEligibility's fake on a github_actions branch."""

    REF = "dependabot/github_actions/first-party-actions-0a1b2c3d4e"
    ACTIVITY = (
        f"repos/{REPO}/activity?ref=refs%2Fheads%2Fdependabot%2Fgithub_actions"
        "%2Ffirst-party-actions-0a1b2c3d4e&per_page=100"
    )
    NAMES = (
        "melodic-software/ci-workflows/.github/actions/x",
        "melodic-software/ci-workflows/.github/actions/y",
    )
    OWN: ClassVar[dict[str, Any]] = {"fastTrack": {"own": ["melodic-software/*"]}}

    def fake(self, base_own: bool, main_own: bool) -> GhFake:
        message = (
            "build: Bump the first-party-actions group\n\n---\n"
            "updated-dependencies:\n"
            + "".join(
                f"- dependency-name: {n}\n  dependency-version: 0.75.0\n"
                "  update-type: version-update:semver-minor\n"
                for n in self.NAMES
            )
            + "...\n"
        )
        patch = "@@ -1 +1 @@\n" + "".join(
            f"-      - uses: {n}@{'1' * 40} # v0.74.0\n"
            f"+      - uses: {n}@{'2' * 40} # v0.75.0\n"
            for n in self.NAMES
        )
        gh = self.build_fake(
            commits=[dependabot_commit(message=message)],
            files=[{"filename": ".github/workflows/ci.yml", "patch": patch}],
        )
        config = "updates:\n  - package-ecosystem: github-actions\n    directory: /\n"
        for sha, own, standards in (
            (SHA, base_own, STANDARDS_REPO),
            (MAIN_SHA, main_own, NEXT_STANDARDS_REPO),
        ):
            listed = {"autoMerge": {"reviewOnly": []}, **(self.OWN if own else {})}
            serve_policy(gh, sha, json.dumps(listed), standards)
            gh.rest[f"repos/{REPO}/contents/.github/dependabot.yml?ref={sha}"] = (
                file_payload(config)
            )
        gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
        return gh

    def eligibility(self) -> Any:
        pr = {
            "number": 7,
            "title": "build: Bump the first-party-actions group across 1 directory "
            "with 2 updates",
            "body": "".join(
                f"Updates `{n}` from 0.74.0 to 0.75.0\n" for n in self.NAMES
            ),
            "commits": len(self.commits),
            "changed_files": len(self.files),
            "base": {"sha": SHA},
            "head": {"sha": self.HEAD, "ref": self.REF},
            "user": {"login": "dependabot[bot]", "type": "Bot"},
        }
        return policy.dependabot_eligibility(
            REPO, 7, pr=pr, agent_identity=IDENTITY, main_sha=MAIN_SHA
        )

    def test_an_own_0x_minor_group_is_auto_when_both_copies_name_it(self) -> None:
        self.fake(base_own=True, main_own=True)
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.tier, "auto")
        self.assertEqual(result.dependabot.reasons, ())

    def test_an_own_0x_minor_group_is_not_auto_when_one_copy_lacks_own(
        self,
    ) -> None:
        for base_own, main_own in ((True, False), (False, True)):
            with self.subTest(base_own=base_own, main_own=main_own):
                self.fake(base_own=base_own, main_own=main_own)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.dependabot.tier, "review")
                for name in self.NAMES:
                    self.assertIn(f"major:{name}", result.dependabot.reasons)
                    self.assertIn(f"publisher:{name}", result.dependabot.reasons)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
