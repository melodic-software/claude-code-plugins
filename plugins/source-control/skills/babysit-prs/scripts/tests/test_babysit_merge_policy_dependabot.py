# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Dependabot config, tier routing, provenance, CI status, and main tightening tests."""

from __future__ import annotations

import base64
import json
import pathlib
import sys
import unittest
from typing import Any
from unittest import mock

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_gh  # noqa: E402
import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_config as policy_config  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    LANE_PIPELINE,
    MAIN_SHA,
    NEXT_STANDARDS_REPO,
    OPTED_IN,
    REPO,
    SHA,
    STANDARDS_HEAD,
    STANDARDS_REPO,
    STANDARDS_SHA,
    TEAM_YAML,
    GhFake,
    bot,
    config_fake,
    dependabot,
    dependabot_commit,
    file_payload,
    serve_policy,
    standards_cleared,
)

RETIRED_POLICY_COPY = ".github/standards/dependabot-policy/policy.json"


NAMES_STANDARDS = f"{policy.STANDARDS_REPO_KEY}: {STANDARDS_REPO}\n"


class DependabotConfig(unittest.TestCase):
    """`merge.dependabot.mode`: absent or unknown is off, so a repository
    that never set it keeps refusing every Dependabot pull request."""

    def test_the_mode_is_read_and_anything_else_is_off(self) -> None:
        for written, mode in (
            (None, "off"),
            ("enforce", "enforce"),
            ("report", "report"),
            ("off", "off"),
            ("yes", "off"),
        ):
            with self.subTest(written=written):
                text = LANE_PIPELINE
                if written is not None:
                    text += f"  dependabot:\n    mode: {written}\n"
                config_fake(self, text)
                self.assertEqual(policy.read_config_at(REPO, SHA).dependabot_mode, mode)

    def test_majors_hold_unless_set_to_review(self) -> None:
        for written, majors in (
            (None, "hold"),
            ("hold", "hold"),
            ("review", "review"),
            ("merge", "hold"),
        ):
            with self.subTest(written=written):
                text = LANE_PIPELINE + "  dependabot:\n    mode: enforce\n"
                if written is not None:
                    text += f"    majors: {written}\n"
                config_fake(self, text)
                self.assertEqual(
                    policy.read_config_at(REPO, SHA).dependabot_majors, majors
                )


class DependabotEligibility(fixtures.DependabotEligibilityMixin, unittest.TestCase):
    """The pr-merge lane's Dependabot class: auto-merge, policy, and provenance rules."""

    def test_a_minor_bump_whose_provenance_changed_waits_for_a_review(self) -> None:
        attested = {"dist": {"attestations": {"url": "u"}}}
        payload = {
            "predicate": {
                "buildDefinition": {
                    "externalParameters": {
                        "workflow": {
                            "repository": "https://github.com/o/x",
                            "path": "w",
                        }
                    }
                }
            }
        }
        packument = {
            "versions": {"1.2.0": attested, "1.3.0": {}},
            "time": {"1.2.0": "2026-09-01T00:00:00Z", "1.3.0": "2026-10-01T00:00:00Z"},
        }
        attestation = {
            "attestations": [
                {
                    "predicateType": "https://slsa.dev/provenance/v1",
                    "bundle": {
                        "dsseEnvelope": {
                            "payload": base64.b64encode(
                                json.dumps(payload).encode()
                            ).decode()
                        }
                    },
                }
            ]
        }
        self.fake(
            registry={
                "https://registry.npmjs.org/x": packument,
                "https://registry.npmjs.org/-/npm/v1/attestations/x@1.2.0": attestation,
            }
        )
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason,
            "dependabot-review:provenance-missing:x;review-verdict-missing",
        )
        self.assertEqual(result.dependabot.tier, "review")

    def test_a_candidate_scope_reads_the_commits_once(self) -> None:
        gh = self.fake(commits=[dependabot_commit(sha=self.HEAD)])
        with babysit_gh.candidate_reads():
            first, again = self.eligibility(), self.eligibility()
        self.assertEqual(first, again)
        self.assertTrue(first.eligible, first.reason)
        self.assertEqual(sum(self.COMMITS in call for call in gh.calls), 1)

    def test_an_unreadable_registry_waits_for_a_review(self) -> None:
        self.fake(registry={})
        self.assertEqual(
            self.eligibility().reason,
            "dependabot-review:provenance-unreadable:x;review-verdict-missing",
        )

    def test_a_review_tier_bump_spends_no_registry_read(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")], registry={})
        self.assertEqual(
            self.eligibility(hold_majors=False).reason,
            "dependabot-review:major:x;review-verdict-missing",
        )
        self.assertEqual(self.registry_calls, [])

    def test_a_patch_or_minor_bump_on_a_green_ci_status_is_eligible_as_c2(self) -> None:
        for kind in ("semver-patch", "semver-minor"):
            with self.subTest(kind=kind):
                gh = self.fake(commits=[dependabot_commit(kind)])
                result = self.eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.work_class, "C2")
                self.assertIsNone(result.issue)
                self.assertEqual(result.dependabot.tier, "auto")
                calls = " ".join(" ".join(c) for c in gh.calls)
                self.assertNotIn("timeline", calls)

    def test_a_major_bump_is_tier_review_and_waits_for_the_verdict(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")])
        result = self.eligibility(hold_majors=False)
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason, "dependabot-review:major:x;review-verdict-missing"
        )
        self.assertEqual(result.dependabot.tier, "review")

    def test_a_major_bump_is_held_for_a_human_despite_a_merge_verdict(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")], comments=[self.marker()])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:x")
        self.assertIsNone(result.dependabot.approved)

    SHA_PIN = dependabot_commit(
        message=(
            "build(deps): bump x\n\n---\nupdated-dependencies:\n"
            f"- dependency-name: x\n  dependency-version: {'a' * 40}\n"
            "  dependency-type: direct:production\n...\n"
        )
    )

    def test_a_sha_pin_bump_is_held_despite_a_merge_verdict(self) -> None:
        self.fake(commits=[self.SHA_PIN], comments=[self.marker()])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:x(unreadable)")
        self.assertEqual(result.dependabot.reasons, ("unparsed-version:x",))

    def test_sources_that_disagree_are_held_despite_a_merge_verdict(self) -> None:
        self.fake(comments=[self.marker()])
        result = self.eligibility(title="build(deps): bump x from 1.2.0 to 2.0.0")
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:x(disagree)")
        self.assertIn("sources-disagree", result.dependabot.reasons)

    def test_no_readable_update_is_held_despite_a_merge_verdict(self) -> None:
        self.fake(
            commits=[dependabot_commit(message="build(deps): update dependencies")],
            comments=[self.marker()],
        )
        result = self.eligibility(title="build(deps): update dependencies")
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "dependabot-major-held:updates(unreadable)")
        self.assertIsNone(result.dependabot.approved)

    def test_with_majors_review_the_verdict_path_is_unchanged(self) -> None:
        for commit, why in (
            (dependabot_commit("semver-major"), "major:x"),
            (self.SHA_PIN, "unparsed-version:x"),
        ):
            with self.subTest(why=why):
                self.fake(commits=[commit])
                self.assertEqual(
                    self.eligibility(hold_majors=False).reason,
                    f"dependabot-review:{why};review-verdict-missing",
                )
                self.fake(commits=[commit], comments=[self.marker()])
                result = self.eligibility(hold_majors=False)
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.dependabot.approved, "55-1")

    def test_a_minor_bump_still_merges_while_majors_are_held(self) -> None:
        self.fake()
        result = self.eligibility(hold_majors=True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.tier, "auto")
        self.fake(review_only=[self.entry()], comments=[self.marker()])
        result = self.eligibility(hold_majors=True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.approved, "55-1")

    def test_a_merge_verdict_at_the_current_head_on_green_ci_is_eligible(self) -> None:
        self.fake(commits=[dependabot_commit("semver-major")], comments=[self.marker()])
        result = self.eligibility(hold_majors=False)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.work_class, "C2")
        self.assertEqual(
            (result.dependabot.tier, result.dependabot.approved), ("review", "55-1")
        )

    def test_a_verdict_that_does_not_approve_this_head_refuses(self) -> None:
        for comment, why in (
            (self.marker(head="a" * 40), "review-verdict-head-moved"),
            (self.marker(login="other-app[bot]"), "review-verdict-missing"),
            (self.marker(verdict="close"), "review-verdict:close"),
        ):
            with self.subTest(why=why):
                self.fake(
                    commits=[dependabot_commit("semver-major")], comments=[comment]
                )
                result = self.eligibility(hold_majors=False)
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, f"dependabot-review:major:x;{why}")

    def test_an_approved_review_still_needs_a_green_ci_status(self) -> None:
        self.fake(
            commits=[dependabot_commit("semver-major")],
            comments=[self.marker()],
            ci=[{"status": "in_progress", "conclusion": None}],
        )
        self.assertEqual(
            self.eligibility(hold_majors=False).reason, "ci-status:pending"
        )

    def test_bad_provenance_refuses_even_with_a_merge_verdict(self) -> None:
        self.fake(pushes=self.FOREIGN_PUSH)
        self.assertEqual(self.eligibility().reason, "pushed-by:maintainer")
        self.fake(pushes=self.FOREIGN_PUSH, comments=[self.marker()])
        self.assertEqual(self.eligibility().reason, "pushed-by:maintainer")
        self.fake(pushes=[], comments=[self.marker()])
        self.assertEqual(self.eligibility().reason, "push-history-incomplete")
        gh = self.fake(comments=[self.marker()])
        gh.rest[self.ACTIVITY] = 403
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))

    def test_content_beyond_manifests_is_tier_review_not_a_refusal(self) -> None:
        files = [
            {"filename": "package-lock.json"},
            {"filename": "plugins/miro/server/dist/index.min.js"},
        ]
        self.fake(files=files)
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.dependabot.tier, "review")
        self.assertEqual(
            result.reason,
            "dependabot-review:dependabot-content:plugins/miro/server/dist/index.min.js;"
            "review-verdict-missing",
        )
        self.fake(files=files, comments=[self.marker()])
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.approved, "55-1")
        self.fake(files=files, comments=[self.marker(head="a" * 40)])
        self.assertFalse(self.eligibility().eligible)

    def test_a_review_only_dependency_is_tier_review_whatever_its_version(
        self,
    ) -> None:
        self.fake(review_only=[self.entry(repository="OWNER/Repo")])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.dependabot.tier, "review")
        self.assertEqual(
            result.reason, "dependabot-review:review-only:x;review-verdict-missing"
        )
        self.fake(review_only=[self.entry()], comments=[self.marker()])
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.dependabot.approved, "55-1")

    def test_an_entry_for_another_repo_ecosystem_directory_or_dependency_is_auto(
        self,
    ) -> None:
        for fields in (
            {"repository": "owner/other"},
            {"ecosystem": "pip"},
            {"directory": "/plugins/miro/server"},
            {"dependency": "y"},
        ):
            with self.subTest(fields=fields):
                self.fake(review_only=[self.entry(**fields)])
                result = self.eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.dependabot.tier, "auto")

    def test_an_unreadable_policy_sends_every_update_to_review(self) -> None:
        for answer in (404, file_payload("{not json"), file_payload("{}")):
            with self.subTest(answer=answer):
                gh = self.fake()
                serve_policy(gh, SHA, answer)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.dependabot.tier, "review")
                self.assertEqual(
                    result.reason,
                    "dependabot-review:dependabot-policy-unreadable;"
                    "review-verdict-missing",
                )

    def test_an_opted_in_repository_reads_the_standards_policy(self) -> None:
        standards = f"repos/{STANDARDS_REPO}/contents/"
        valid = file_payload(json.dumps({"autoMerge": {"reviewOnly": []}}))
        for team, head, theirs, eligible in (
            (OPTED_IN, STANDARDS_HEAD, valid, True),
            (OPTED_IN, STANDARDS_HEAD, file_payload("{not json"), False),
            (OPTED_IN, 502, valid, False),
            (OPTED_IN, STANDARDS_HEAD, 502, False),
            ("trusted_actors_source: elsewhere\n", STANDARDS_HEAD, valid, False),
            (f"standards_repository: {STANDARDS_REPO}\n", STANDARDS_HEAD, valid, True),
            (f"trusted_actors_source: repository\nstandards_repository: {STANDARDS_REPO}\n", STANDARDS_HEAD, valid, True),
            (f"standards_repository: {STANDARDS_REPO}\n", 502, valid, False),
            ("standards_repository: nope\n", STANDARDS_HEAD, valid, False),
            (f"standards_repository: [{STANDARDS_REPO}]\n", STANDARDS_HEAD, valid, False),
            ("trusted_actors_source: repository\nstandards_repository: nope\n", STANDARDS_HEAD, valid, False),
        ):  # fmt: skip
            with self.subTest(team=team, head=head, theirs=theirs):
                standards_cleared(self)
                gh = self.fake()
                ours = f"repos/{REPO}/contents/{RETIRED_POLICY_COPY}?ref={SHA}"
                gh.rest[ours] = 500
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = file_payload(
                    team
                )
                gh.rest[f"repos/{STANDARDS_REPO}/git/ref/heads/main"] = head
                path = f"{dependabot.STANDARDS_POLICY}?ref={STANDARDS_SHA}"
                gh.rest[standards + path] = theirs
                gh.rest[f"{standards[:-1]}?ref={STANDARDS_SHA}"] = []
                result = self.eligibility()
                self.assertIs(result.eligible, eligible, result.reason)
                self.assertNotIn(["api", ours], gh.calls)

    def test_a_repository_naming_no_standards_reads_no_policy(self) -> None:
        valid = file_payload(json.dumps({"autoMerge": {"reviewOnly": []}}))
        for team in ("trusted_actors_source: repository\n", "", 404):
            with self.subTest(team=team):
                gh = self.fake()
                standards_cleared(self)
                ours = f"repos/{REPO}/contents/{RETIRED_POLICY_COPY}?ref={SHA}"
                gh.rest[ours] = valid
                gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = (
                    team if isinstance(team, int) else file_payload(team)
                )
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(
                    result.reason,
                    "dependabot-review:dependabot-policy-unreadable;"
                    "review-verdict-missing",
                )
                self.assertNotIn(["api", ours], gh.calls)
                self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def test_a_failed_read_of_the_team_yaml_reads_neither_policy(self) -> None:
        standards_cleared(self)
        gh = self.fake()
        ours = f"repos/{REPO}/contents/{RETIRED_POLICY_COPY}?ref={SHA}"
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={SHA}"] = 502
        gh.rest[f"repos/{STANDARDS_REPO}/git/ref/heads/main"] = STANDARDS_HEAD
        result = self.eligibility()
        self.assertFalse(result.eligible, result.reason)
        self.assertNotIn(["api", ours], gh.calls)
        self.assertFalse(any(STANDARDS_REPO in c[1] for c in gh.calls))

    def moved_main(
        self, main_config: Any = None, main_policy: Any = None, **options: Any
    ) -> GhFake:
        """The base's fake, with main moved to MAIN_SHA, whose dependabot.yml
        answers `main_config` (the base's when None; text, a payload or an
        HTTP status) and whose team YAML names the base's standards
        repository, or, with `main_policy`, another one whose policy answers
        it."""
        gh = self.fake(**options)
        path = ".github/dependabot.yml"
        answer = main_config
        if answer is None:
            answer = gh.rest[f"repos/{REPO}/contents/{path}?ref={SHA}"]
        elif isinstance(answer, str):
            answer = file_payload(answer)
        gh.rest[f"repos/{REPO}/contents/{path}?ref={MAIN_SHA}"] = answer
        if main_policy is None:
            gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={MAIN_SHA}"] = file_payload(
                NAMES_STANDARDS
            )
        else:
            serve_policy(gh, MAIN_SHA, main_policy, NEXT_STANDARDS_REPO)
        gh.rest[f"repos/{REPO}/contents?ref={MAIN_SHA}"] = []
        return gh

    def test_main_dropping_a_dependabot_directory_sends_its_files_to_review(
        self,
    ) -> None:
        self.moved_main(
            main_config="updates:\n  - package-ecosystem: npm\n    directory: /x\n"
        )
        result = self.eligibility(main_sha=MAIN_SHA)
        self.assertEqual(result.dependabot.tier, "review")
        self.assertEqual(
            result.reason,
            "dependabot-review:dependabot-content:package-lock.json;"
            "review-verdict-missing",
        )

    def test_main_adding_a_dependabot_directory_does_not_widen_the_base(
        self,
    ) -> None:
        files = [{"filename": "plugins/x/package-lock.json"}]
        wider = (
            "updates:\n  - package-ecosystem: npm\n    directories:\n"
            "      - /\n      - /plugins/x\n"
        )
        self.moved_main(main_config=wider, files=files)
        result = self.eligibility(main_sha=MAIN_SHA)
        self.assertEqual(
            result.reason,
            "dependabot-review:dependabot-content:plugins/x/package-lock.json;"
            "review-verdict-missing",
        )

    def test_a_main_dependabot_yml_with_no_entry_is_unreadable(self) -> None:
        for answer in (404, "version: 2\n"):
            with self.subTest(answer=answer):
                self.moved_main(main_config=answer)
                self.assertEqual(
                    self.eligibility(main_sha=MAIN_SHA).reason,
                    "dependabot-review:dependabot-config-unreadable;"
                    "review-verdict-missing",
                )

    def test_a_review_only_entry_on_either_side_sends_the_update_to_review(
        self,
    ) -> None:
        for base, main in (([self.entry()], []), ([], [self.entry()])):
            with self.subTest(base=base, main=main):
                self.moved_main(
                    main_policy=json.dumps({"autoMerge": {"reviewOnly": main}}),
                    review_only=base,
                )
                self.assertEqual(
                    self.eligibility(main_sha=MAIN_SHA).reason,
                    "dependabot-review:review-only:x;review-verdict-missing",
                )

    def test_a_main_policy_unreadable_sends_every_update_to_review(self) -> None:
        for answer in (404, "{not json", "{}"):
            with self.subTest(answer=answer):
                self.moved_main(main_policy=answer)
                self.assertEqual(
                    self.eligibility(main_sha=MAIN_SHA).reason,
                    "dependabot-review:dependabot-policy-unreadable;"
                    "review-verdict-missing",
                )

    def test_a_failed_read_at_main_refuses(self) -> None:
        for path in (".github/dependabot.yml", TEAM_YAML):
            with self.subTest(path=path):
                gh = self.moved_main()
                gh.rest[f"repos/{REPO}/contents/{path}?ref={MAIN_SHA}"] = 502
                reason = self.eligibility(main_sha=MAIN_SHA).reason
                self.assertTrue(reason.startswith(f"unreadable: {path} at"), reason)

    def test_main_unchanged_from_the_base_is_auto(self) -> None:
        self.moved_main()
        result = self.eligibility(main_sha=MAIN_SHA)
        self.assertTrue(result.eligible, result.reason)

    def test_with_no_head_given_the_merge_configs_head_is_read(self) -> None:
        self.moved_main(main_policy="{}")
        head = mock.Mock(base_sha=MAIN_SHA)
        with mock.patch.object(
            policy_config, "_default_branch_config", return_value=head
        ) as read:
            reason = self.eligibility(main_sha=None, branch="trunk").reason
        read.assert_called_once_with(REPO, "trunk")
        self.assertIn("dependabot-policy-unreadable", reason)
        with mock.patch.object(
            policy_config,
            "_default_branch_config",
            side_effect=policy.PolicyReadError("head unreadable"),
        ):
            reason = self.eligibility(main_sha=None).reason
        self.assertEqual(reason, "unreadable: head unreadable")

    def test_a_0x_minor_is_review_and_a_1x_minor_is_auto(self) -> None:
        zero = dependabot_commit(
            message=(
                "bump x\n\n---\nupdated-dependencies:\n- dependency-name: x\n"
                "  dependency-version: 0.4.0\n  update-type: version-update:semver-minor\n...\n"
            )
        )
        self.fake(commits=[zero])
        self.assertEqual(self.eligibility().dependabot.tier, "review")
        self.fake()
        self.assertEqual(self.eligibility().dependabot.tier, "auto")

    def test_a_commit_not_dependabots_is_refused(self) -> None:
        pushed = dependabot_commit(author=("octocat", "octocat@example.com"))
        self.fake(commits=[dependabot_commit(), pushed])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, f"commit-not-dependabot:{'d' * 12}")

    def test_a_red_ci_status_is_tier_review(self) -> None:
        self.fake(ci=[{"status": "completed", "conclusion": "failure"}])
        result = self.eligibility()
        self.assertFalse(result.eligible)
        self.assertEqual(
            result.reason, "dependabot-review:ci-status-red;review-verdict-missing"
        )
        self.assertEqual(result.dependabot.tier, "review")

    def test_the_ci_status_run_that_started_last_decides(self) -> None:
        red = {"status": "completed", "conclusion": "failure"}
        green = {"status": "completed", "conclusion": "success"}
        running = {"status": "in_progress", "conclusion": None}
        cases = [
            ("green after red", [red, green], "success"),
            ("red after green", [green, red], "failure"),
            ("running after green", [green, running], "pending"),
        ]
        for label, (older, newer), expected in cases:
            pair = [
                {**newer, "started_at": "2026-10-24T05:40:00Z"},
                {**older, "started_at": "2026-10-23T21:56:00Z"},
            ]
            for listed in (pair, pair[::-1]):
                with self.subTest(label, newer_listed_first=listed is pair):
                    self.fake(ci=listed)
                    self.assertEqual(
                        policy._ci_status(*REPO.split("/"), self.HEAD), expected
                    )

    def test_ci_status_decides_and_its_alias_is_not_read(self) -> None:
        red = {"status": "completed", "conclusion": "failure"}
        green = {"status": "completed", "conclusion": "success"}
        for gate, alias, expected in ((red, green, "failure"), (green, red, "success")):
            with self.subTest(gate=gate["conclusion"]):
                gh = self.fake(gate=[gate], ci=[alias])
                self.assertEqual(
                    policy._ci_status(*REPO.split("/"), self.HEAD), expected
                )
                read = [c[1] for c in gh.calls if c[:1] == ["api"]]
                self.assertIn(self.GATE, read)
                self.assertNotIn(self.CI, read)

    def test_ci_status_runs_that_started_together_keep_any_failure(self) -> None:
        at = "2026-10-24T05:40:00Z"
        red = {"status": "completed", "conclusion": "failure", "started_at": at}
        green = {"status": "completed", "conclusion": "success", "started_at": at}
        for listed in ([red, green], [green, red]):
            with self.subTest(listed=listed):
                self.fake(ci=listed)
                self.assertEqual(
                    policy._ci_status(*REPO.split("/"), self.HEAD), "failure"
                )

    def test_ci_status_runs_without_start_times_keep_any_failure(self) -> None:
        green = {"status": "completed", "conclusion": "success"}
        red = {"status": "completed", "conclusion": "failure"}
        queued = {"status": "queued", "conclusion": None, "started_at": None}
        cases = [
            (
                "neither has a start time",
                [green, {**red, "started_at": None}],
                "failure",
            ),
            (
                "newer green beside an unstarted red",
                [
                    {**green, "started_at": "2026-10-24T05:40:00Z"},
                    {**red, "started_at": None},
                ],
                "failure",
            ),
            (
                "unstarted re-run beside an older red",
                [{**red, "started_at": "2026-10-23T21:56:00Z"}, queued],
                "pending",
            ),
            (
                "unreadable start time",
                [
                    {**green, "started_at": "2026-10-24T05:40:00Z"},
                    {**red, "started_at": "soon"},
                ],
                "failure",
            ),
        ]
        for label, runs, expected in cases:
            with self.subTest(label):
                self.fake(ci=runs)
                self.assertEqual(
                    policy._ci_status(*REPO.split("/"), self.HEAD), expected
                )

    def test_a_running_or_missing_ci_status_waits_at_tier_auto(self) -> None:
        for runs in ([], [{"status": "in_progress", "conclusion": None}]):
            with self.subTest(runs=runs):
                self.fake(ci=runs)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "ci-status:pending")
                self.assertEqual(result.dependabot.tier, "auto")

    def test_a_human_blocking_comment_refuses(self) -> None:
        for body, reason in (
            ("This is a blocking regression.", "human-blocking-comment:maintainer"),
            ("Do not merge this one yet", None),
        ):
            with self.subTest(body=body):
                comment = {
                    "user": {"login": "maintainer", "type": "User"},
                    "author_association": "MEMBER",
                    "body": body,
                }
                self.fake(comments=[comment])
                result = self.eligibility()
                self.assertEqual(result.eligible, reason is None, result.reason)
                self.assertEqual(result.reason, reason)

    def test_a_fork_or_another_author_is_ineligible(self) -> None:
        self.fake(cross=True)
        self.assertEqual(self.eligibility().reason, "fork")
        self.fake(author=bot("renovate"))
        self.assertEqual(self.eligibility().reason, "not-dependabot-authored")

    def test_a_commit_list_short_of_the_pull_requests_count_is_ineligible(self) -> None:
        self.fake()
        self.commits = [dependabot_commit(), dependabot_commit()]
        self.assertEqual(self.eligibility().reason, "commits-listed:1-of:2")


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
