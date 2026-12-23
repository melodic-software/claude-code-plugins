# test-scope: plugins/source-control/lib/parse-concern-value.sh plugins/source-control/lib/merge-holds.mjs
"""Issue vouch provenance, local eligibility, agent signals, and changed-files tests."""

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

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_issue_status as policy_issue_status  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    HUMANS,
    IDENTITY,
    ISSUE,
    OPERATOR,
    REPO,
    SHA,
    GhFake,
    bot,
    eligibility,
    eligibility_fake,
    lease_comment,
    user,
)

TRACKER_YAML = policy.tracker_binding.YAML_PATH


OUTSIDER = "outsider"


class _VouchIssueMixin(fixtures.VouchHoldMixin):
    def edited_issue(self, editor: dict[str, str]) -> GhFake:
        created = "2026-10-10T09:00:00Z"
        gh = eligibility_fake(self, issue={"lastEditedAt": "2026-10-11T10:00:00Z"})
        gh.graphql["PolicyDemotionRecord"] = {
            "repository": {
                "issue": {
                    "number": ISSUE,
                    "createdAt": created,
                    "author": user(OPERATOR),
                    "userContentEdits": {
                        "totalCount": 2,
                        "nodes": [
                            {
                                "editedAt": "2026-10-11T10:00:00Z",
                                "deletedAt": None,
                                "editor": editor,
                                "diff": "rewritten",
                            },
                            {
                                "editedAt": created,
                                "deletedAt": None,
                                "editor": user(OPERATOR),
                                "diff": "original",
                            },
                        ],
                    },
                }
            }
        }
        return gh


class IssueVouch(_VouchIssueMixin, unittest.TestCase):
    """The local gate merges only work a human vouched for: a write-access
    human wrote the linked issue, or one applied the admission label in
    person with no body edit after it."""

    TIMELINE = f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"

    def outside_issue(
        self, labels: list[str], labeler: dict[str, str], edited: str | None = None
    ) -> GhFake:
        gh = eligibility_fake(
            self,
            issue={
                "author": user(OUTSIDER),
                "lastEditedAt": edited,
                "labels": {
                    "totalCount": len(labels),
                    "nodes": [{"name": n} for n in labels],
                },
            },
        )
        gh.rest[self.TIMELINE] = [
            {
                "event": "labeled",
                "label": {"name": n},
                "actor": labeler,
                "created_at": "2026-10-11T09:00:00Z",
            }
            for n in labels
        ]
        return gh

    def test_a_human_authored_issue_passes(self) -> None:
        eligibility_fake(self, issue={"labels": {"totalCount": 0, "nodes": []}})
        self.assertTrue(eligibility().eligible)

    def test_an_untriaged_outside_issue_is_refused(self) -> None:
        self.outside_issue([], {"login": OPERATOR, "type": "User"})
        self.assertEqual(
            eligibility().reason,
            "issue-not-vouched:no-human-author-or-admission-label",
        )

    def test_an_outside_issue_labeled_by_the_lane_identity_is_refused(self) -> None:
        self.outside_issue(["agent-ready"], {"login": IDENTITY, "type": "Bot"})
        self.assertEqual(eligibility().reason, "issue-not-vouched:labeler-not-human")

    def test_an_outside_issue_a_human_labeled_agent_ready_passes(self) -> None:
        self.outside_issue(["Agent-Ready"], {"login": OPERATOR, "type": "User"})
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)

    def test_a_body_edit_after_the_label_is_refused(self) -> None:
        self.outside_issue(
            ["agent-ready"],
            {"login": OPERATOR, "type": "User"},
            edited="2026-10-11T10:00:00Z",
        )
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:body-edited-after-label"
        )

    def test_the_admission_label_is_the_resolved_one(self) -> None:
        self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        self.assertEqual(
            eligibility("ready-for-agent").reason,
            "issue-not-vouched:no-human-author-or-admission-label",
        )
        self.outside_issue(["ready-for-agent"], {"login": OPERATOR, "type": "User"})
        self.assertTrue(eligibility("ready-for-agent").eligible)

    def test_the_admission_label_reads_the_tracker_config(self) -> None:
        gh = GhFake().install(self)
        path = f"repos/{REPO}/contents/{TRACKER_YAML}?ref=main"
        mapped = (
            "tracker:\n  config:\n    role_labels:\n      autonomous-eligible: go\n"
        )
        gh.rest[path] = {
            "type": "file",
            "encoding": "base64",
            "content": base64.b64encode(mapped.encode()).decode(),
        }
        self.assertEqual(policy.admission_label("owner", "repo", "main"), "go")
        gh.rest[path] = 404
        gh.rest[f"repos/{REPO}/contents?ref=main"] = []
        self.assertEqual(policy.admission_label("owner", "repo", "main"), "agent-ready")

    def test_an_admission_label_applied_through_an_app_is_refused(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE][0]["performed_via_github_app"] = {"slug": "agent"}
        self.assertEqual(eligibility().reason, "issue-not-vouched:labeler-via-app")

    def test_an_admission_label_from_a_read_only_person_is_refused(self) -> None:
        self.outside_issue(["agent-ready"], {"login": "reader", "type": "User"})
        self.assertEqual(eligibility().reason, "issue-not-vouched:labeler-not-human")

    def test_a_failed_timeline_read_refuses(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE] = 502
        result = eligibility()
        self.assertFalse(result.eligible)
        self.assertTrue(result.reason.startswith("unreadable:"), result.reason)

    def test_a_title_rename_after_the_label_is_refused(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE].append(
            {
                "event": "renamed",
                "actor": {"login": OUTSIDER, "type": "User"},
                "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
                "created_at": "2026-10-11T10:00:00Z",
            }
        )
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-after-label"
        )
        gh.rest[self.TIMELINE][-1]["created_at"] = "2026-10-11T08:00:00Z"
        self.assertTrue(eligibility().eligible)

    def test_a_retitle_with_no_recorded_actor_is_refused(self) -> None:
        gh = eligibility_fake(self, issue={"labels": {"totalCount": 0, "nodes": []}})
        gh.rest[self.TIMELINE] = [
            {
                "event": "renamed",
                "actor": None,
                "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
                "created_at": "2026-10-11T10:00:00Z",
            }
        ]
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )

    def test_a_human_relabel_after_a_non_human_retitle_vouches(self) -> None:
        gh = eligibility_fake(
            self,
            issue={"labels": {"totalCount": 1, "nodes": [{"name": "agent-ready"}]}},
        )
        gh.rest[self.TIMELINE] = [
            {
                "event": "renamed",
                "actor": {"login": "agent-lanes[bot]", "type": "Bot"},
                "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
                "created_at": "2026-10-11T10:00:00Z",
            },
            {
                "event": "labeled",
                "label": {"name": "agent-ready"},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T11:00:00Z",
            },
        ]
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        gh.rest[self.TIMELINE][1]["created_at"] = "2026-10-11T09:00:00Z"
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )

    def test_an_admission_label_with_no_labeled_event_is_refused(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.rest[self.TIMELINE] = []
        self.assertEqual(eligibility().reason, "issue-not-vouched:no-labeled-event")
        with mock.patch.object(
            policy_issue_status, "_label_provenance", return_value=None
        ):
            self.assertEqual(eligibility().reason, "issue-not-vouched:no-labeled-event")

    def tracker(self, gh: GhFake, text: str) -> None:
        gh.rest[f"repos/{REPO}/contents/{TRACKER_YAML}?ref=main"] = {
            "type": "file",
            "encoding": "base64",
            "content": base64.b64encode(text.encode()).decode(),
        }

    def test_the_production_default_reads_the_tracker_at_the_base(self) -> None:
        gh = eligibility_fake(
            self,
            pr={"baseRefName": "main"},
            issue={
                "author": user(OUTSIDER),
                "labels": {"totalCount": 1, "nodes": [{"name": "ready-for-agent"}]},
            },
        )
        gh.rest[self.TIMELINE] = [
            {
                "event": "labeled",
                "label": {"name": "ready-for-agent"},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T09:00:00Z",
            }
        ]
        self.tracker(
            gh,
            "tracker:\n  config:\n    role_labels:\n      autonomous-eligible: ready-for-agent\n",
        )
        production = policy.eligibility(
            REPO, 7, agent_identity=IDENTITY, permission=HUMANS
        )
        self.assertTrue(production.eligible, production.reason)

    def test_a_tracker_config_that_does_not_parse_refuses_unreadable(self) -> None:
        gh = self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
        gh.graphql["PolicyEligibility"]["repository"]["pullRequest"]["baseRefName"] = (
            "main"
        )
        self.tracker(gh, "tracker: {provider: github}\n")
        result = policy.eligibility(REPO, 7, agent_identity=IDENTITY, permission=HUMANS)
        self.assertFalse(result.eligible)
        self.assertTrue(result.reason.startswith("unreadable:"), result.reason)

    def test_a_human_issue_rewritten_by_the_lane_app_is_refused(self) -> None:
        self.edited_issue(bot("agent-lanes"))
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:body-edited-by-non-human"
        )

    def test_a_human_issue_retitled_by_a_non_human_is_refused(self) -> None:
        gh = eligibility_fake(self, issue={"labels": {"totalCount": 0, "nodes": []}})
        rename = {
            "event": "renamed",
            "actor": {"login": IDENTITY, "type": "Bot"},
            "rename": {"from": "Fix a typo", "to": "Rewrite the merge gate"},
            "created_at": "2026-10-11T10:00:00Z",
        }
        gh.rest[self.TIMELINE] = [rename]
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )
        rename["actor"] = {"login": OPERATOR, "type": "User"}
        rename["performed_via_github_app"] = {"slug": "agent"}
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
        )
        del rename["performed_via_github_app"]
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)

    def test_with_the_switch_off_a_bot_s_label_retitle_or_edit_keeps_the_vouch(
        self,
    ) -> None:
        cases = {
            "lane-labeled outside issue": lambda: self.outside_issue(
                ["agent-ready"], {"login": IDENTITY, "type": "Bot"}
            ),
            "label through an App": lambda: (
                self.outside_issue(["agent-ready"], {"login": OPERATOR, "type": "User"})
                .rest[self.TIMELINE][0]
                .update(performed_via_github_app={"slug": "a"})
            ),
            "lane-rewritten human issue": lambda: self.edited_issue(bot("agent-lanes")),
            "lane-retitled human issue": lambda: eligibility_fake(
                self, issue={"labels": {"totalCount": 0, "nodes": []}}
            ).rest.__setitem__(
                self.TIMELINE,
                [
                    {
                        "event": "renamed",
                        "actor": {"login": IDENTITY, "type": "Bot"},
                        "created_at": "2026-10-11T10:00:00Z",
                    }
                ],
            ),
        }
        for name, build in cases.items():
            with self.subTest(name), self.switched_off() as err:
                build()
                result = eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertIn("merge.vouch-provenance-hold is off", err.getvalue())

    def test_with_the_switch_off_an_edit_after_the_label_or_no_actor_still_refuses(
        self,
    ) -> None:
        with self.switched_off():
            self.outside_issue(
                ["agent-ready"],
                {"login": IDENTITY, "type": "Bot"},
                edited="2026-10-11T10:00:00Z",
            )
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:body-edited-after-label"
            )
            self.outside_issue(["agent-ready"], None)
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:labeler-not-human"
            )
            gh = eligibility_fake(
                self, issue={"labels": {"totalCount": 0, "nodes": []}}
            )
            gh.rest[self.TIMELINE] = [
                {
                    "event": "renamed",
                    "actor": None,
                    "created_at": "2026-10-11T10:00:00Z",
                }
            ]
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:title-edited-by-non-human"
            )
            self.edited_issue(None)
            self.assertEqual(
                eligibility().reason, "issue-not-vouched:body-edited-by-non-human"
            )

    def test_a_human_relabel_after_a_lane_rewrite_vouches(self) -> None:
        gh = self.edited_issue(bot("agent-lanes"))
        issue = gh.graphql["PolicyEligibility"]["repository"]["pullRequest"][
            "closingIssuesReferences"
        ]["nodes"][0]
        issue["labels"] = {"totalCount": 1, "nodes": [{"name": "agent-ready"}]}
        gh.rest[self.TIMELINE] = [
            {
                "event": "labeled",
                "label": {"name": "agent-ready"},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T11:00:00Z",
            }
        ]
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        gh.rest[self.TIMELINE][0]["created_at"] = "2026-10-11T09:00:00Z"
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:body-edited-by-non-human"
        )

    def test_a_human_issue_edited_only_by_its_author_passes(self) -> None:
        self.edited_issue(user(OPERATOR))
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)

    def test_an_incomplete_edit_history_refuses(self) -> None:
        gh = self.edited_issue(user(OPERATOR))
        record = gh.graphql["PolicyDemotionRecord"]["repository"]["issue"]
        record["userContentEdits"]["totalCount"] = 101
        self.assertEqual(
            eligibility().reason, "issue-not-vouched:edit-history-incomplete"
        )


class Eligibility(_VouchIssueMixin, unittest.TestCase):
    def test_a_lane_authored_pr_with_one_issue_and_an_earlier_claim(
        self,
    ) -> None:
        eligibility_fake(self)
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.issue, ISSUE)

    def test_a_structural_unknown_or_class_less_issue_is_eligible(self) -> None:
        for name, labels in (
            ("structural", ["work-class: structural"]),
            ("class-less", []),
            ("unknown class", ["work-class: bespoke"]),
        ):
            with self.subTest(name):
                eligibility_fake(
                    self,
                    issue={
                        "labels": {
                            "totalCount": len(labels),
                            "nodes": [{"name": n} for n in labels],
                        }
                    },
                )
                result = eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.issue, ISSUE)

    def test_an_untrusted_provenance_issue_is_held(self) -> None:
        for label in (
            "provenance: untrusted",
            "Work-Class: Untrusted-Provenance",
            " provenance: untrusted ",
            "work-class:untrusted-provenance",
            "work-class: untrusted_provenance",
            "work-class: untrusted\u2013provenance",
            "untrusted-provenance",
        ):
            with self.subTest(label):
                eligibility_fake(
                    self,
                    issue={
                        "labels": {
                            "totalCount": 2,
                            "nodes": [
                                {"name": "work-class: mechanical"},
                                {"name": label},
                            ],
                        }
                    },
                )
                result = eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "untrusted-provenance")

    def test_unreadable_issue_labels_hold(self) -> None:
        eligibility_fake(
            self, issue={"labels": {"totalCount": 101, "nodes": [{"name": "a"}]}}
        )
        self.assertEqual(eligibility().reason, "issue-labels-unreadable")

    def test_fork_and_dependency_prs_are_ineligible(self) -> None:
        for name, pr, reason in (
            ("cross repository", {"isCrossRepository": True}, "fork"),
            ("other head owner", {"headRepositoryOwner": {"login": "someone"}}, "fork"),
            ("dependabot", {"author": bot("dependabot")}, "dependency-manager"),
        ):
            with self.subTest(name):
                eligibility_fake(self, pr=pr)
                self.assertEqual(eligibility().reason, reason)

    def test_a_human_pr_needs_the_opt_in_label_from_a_human(self) -> None:
        gh = eligibility_fake(self, pr={"author": user(OPERATOR)})
        self.assertEqual(eligibility().reason, "not-lane-authored-or-opted-in")

        labeled = {"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        gh = eligibility_fake(self, pr={"author": user(OPERATOR), "labels": labeled})
        gh.rest[f"repos/{REPO}/issues/7/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "maintainer", "type": "User"},
                "created_at": "2026-10-12T12:30:00Z",
            },
        ]
        self.assertTrue(eligibility().eligible)

        gh.rest[f"repos/{REPO}/issues/7/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "agent-lanes[bot]", "type": "Bot"},
                "created_at": "2026-10-12T12:30:00Z",
            },
        ]
        self.assertEqual(eligibility().reason, "opt-in-label:labeler-not-human")
        with self.switched_off() as err:
            result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertIn(
            "labeler-not-human: merge.vouch-provenance-hold is off", err.getvalue()
        )

    def test_the_enqueue_recheck_reads_the_opt_in_again(self) -> None:
        def recheck() -> str | None:
            return policy.recheck_opt_in(
                REPO, 7, agent_identity=IDENTITY, permission=HUMANS
            )

        eligibility_fake(self, pr={"author": user(OPERATOR)})
        self.assertEqual(recheck(), "not-lane-authored-or-opted-in")

        labeled = {"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        gh = eligibility_fake(self, pr={"author": user(OPERATOR), "labels": labeled})
        gh.rest[f"repos/{REPO}/issues/7/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "maintainer", "type": "User"},
                "created_at": "2026-10-12T12:30:00Z",
            },
            {
                "event": "unlabeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "maintainer", "type": "User"},
                "created_at": "2026-10-12T12:40:00Z",
            },
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "actor": {"login": "some-app[bot]", "type": "Bot"},
                "created_at": "2026-10-12T12:45:00Z",
            },
        ]
        self.assertEqual(recheck(), "opt-in-label:labeler-not-human")

        eligibility_fake(self)
        self.assertIsNone(recheck())

    def test_exactly_one_same_repository_linked_issue(self) -> None:
        second = {
            "number": 41,
            "lastEditedAt": None,
            "repository": {"nameWithOwner": REPO},
            "labels": {"totalCount": 0, "nodes": []},
        }
        eligibility_fake(self, issues=[])
        self.assertEqual(eligibility().reason, "linked-issues:0")
        first = {
            "number": ISSUE,
            "lastEditedAt": None,
            "repository": {"nameWithOwner": REPO},
            "labels": {"totalCount": 1, "nodes": [{"name": "work-class: mechanical"}]},
        }
        eligibility_fake(self, issues=[first, second])
        self.assertEqual(eligibility().reason, "linked-issues:2")
        eligibility_fake(self, issue={"repository": {"nameWithOwner": "other/repo"}})
        self.assertEqual(eligibility().reason, "linked-issue-other-repository")

    def test_a_class_label_s_provenance_no_longer_refuses(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": "work-class: structural"},
                "actor": {"login": "agent-lanes[bot]", "type": "Bot"},
                "created_at": "2026-10-11T09:00:00Z",
            },
        ]
        self.assertIsNone(eligibility().reason)

        self.edited_issue(user(OPERATOR))
        self.assertIsNone(eligibility().reason)

    def test_the_lane_claim_must_predate_the_pr(self) -> None:
        gh = eligibility_fake(self)
        late = {"holder": IDENTITY}
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
            {
                "body": f"{policy.LEASE_MARKER}{json.dumps(late)} -->",
                "created_at": "2026-10-12T12:00:01Z",
            },
        ]
        self.assertEqual(eligibility().reason, "claim-missing")

        for poster in (
            {"login": "stranger", "type": "User"},
            {"login": OPERATOR, "type": "User"},
            {"login": "agent-lanes", "type": "User"},
            {"login": "other-app[bot]", "type": "Bot"},
        ):
            with self.subTest(poster):
                gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
                    lease_comment(IDENTITY, "2026-10-12T11:00:00Z", poster)
                ]
                self.assertEqual(eligibility().reason, "claim-missing")

        other = {"holder": OPERATOR}
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
            {
                "body": f"{policy.LEASE_MARKER}{json.dumps(other)} -->",
                "created_at": "2026-10-12T11:00:00Z",
            },
        ]
        self.assertEqual(eligibility().reason, "claim-missing")


class EligibilityAgentSignals(unittest.TestCase):
    """An App acting on a human's token is not the human, so only a human in
    person may lift the untrusted-provenance hold. No other class label's
    history is read."""

    TIMELINE = f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"

    def unlabeled(
        self, label: str, actor: dict[str, str], via: Any = None
    ) -> dict[str, Any]:
        return {
            "event": "unlabeled",
            "label": {"name": label},
            "actor": actor,
            "performed_via_github_app": via,
            "created_at": "2026-10-11T10:00:00Z",
        }

    def test_a_class_label_applied_through_an_app_stays_eligible(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[self.TIMELINE][0]["performed_via_github_app"] = {"slug": "agent"}
        self.assertTrue(eligibility().eligible)

    def test_the_trust_label_removed_by_a_non_human_is_held(self) -> None:
        for actor, via in (
            ({"login": IDENTITY, "type": "Bot"}, None),
            ({"login": OPERATOR, "type": "User"}, {"slug": "agent"}),
        ):
            with self.subTest(actor=actor, via=via):
                gh = eligibility_fake(self)
                gh.rest[self.TIMELINE].append(
                    self.unlabeled("Provenance: Untrusted", actor, via)
                )
                self.assertEqual(
                    eligibility().reason, "untrusted-provenance-removed-by-non-human"
                )

    def test_another_class_label_removed_by_a_non_human_stays_eligible(self) -> None:
        for label in ("work-class: structural", "work-class: scoped"):
            with self.subTest(label):
                gh = eligibility_fake(self)
                gh.rest[self.TIMELINE].append(
                    self.unlabeled(label, {"login": IDENTITY, "type": "Bot"})
                )
                self.assertTrue(eligibility().eligible)

    def test_a_human_removing_the_trust_label_lifts_the_hold(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[self.TIMELINE].append(
            self.unlabeled("provenance: untrusted", {"login": OPERATOR, "type": "User"})
        )
        self.assertTrue(eligibility().eligible)

    def test_an_unreadable_timeline_is_ineligible(self) -> None:
        gh = eligibility_fake(self)
        gh.rest[self.TIMELINE] = 502
        result = eligibility()
        self.assertFalse(result.eligible)
        self.assertTrue(result.reason.startswith("unreadable"), result.reason)


class ChangedFiles(unittest.TestCase):
    """Git modes come from the trees API, which the PR files API omits."""

    HEAD = "e" * 40

    def test_modes_come_from_the_head_and_base_trees(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {
                "filename": "docs/a.md",
                "status": "modified",
                "additions": 1,
                "deletions": 0,
                "patch": "@@",
            },
            {
                "filename": "docs/b.md",
                "previous_filename": "docs/old.md",
                "status": "renamed",
                "additions": 0,
                "deletions": 0,
            },
        ]
        gh.rest[f"repos/{REPO}/git/trees/{self.HEAD}?recursive=1"] = {
            "truncated": False,
            "tree": [
                {"path": "docs/a.md", "mode": "100755"},
                {"path": "docs/b.md", "mode": "120000"},
            ],
        }
        gh.rest[f"repos/{REPO}/git/trees/{SHA}?recursive=1"] = {
            "truncated": False,
            "tree": [
                {"path": "docs/a.md", "mode": "100644"},
                {"path": "docs/old.md", "mode": "100644"},
            ],
        }
        pr = {
            "number": 7,
            "changed_files": 2,
            "head": {"sha": self.HEAD},
            "base": {"sha": SHA},
        }
        files, complete = policy.changed_files(REPO, pr)
        self.assertTrue(complete)
        self.assertEqual(
            [(f.path, f.mode, f.previous_mode, f.has_patch) for f in files],
            [
                ("docs/a.md", "100755", "100644", True),
                ("docs/b.md", "120000", "100644", False),
            ],
        )

    def test_blob_ids_come_from_the_head_and_base_trees(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = [
            {
                "filename": "docs/b.md",
                "previous_filename": "docs/old.md",
                "status": "renamed",
                "additions": 0,
                "deletions": 0,
            },
            {
                "filename": "docs/e.md",
                "status": "added",
                "additions": 0,
                "deletions": 0,
            },
        ]
        gh.rest[f"repos/{REPO}/git/trees/{self.HEAD}?recursive=1"] = {
            "truncated": False,
            "tree": [
                {"path": "docs/b.md", "mode": "100644", "sha": "b" * 40},
                {"path": "docs/e.md", "mode": "100644", "sha": "e" * 40},
            ],
        }
        gh.rest[f"repos/{REPO}/git/trees/{SHA}?recursive=1"] = {
            "truncated": False,
            "tree": [{"path": "docs/old.md", "mode": "100644", "sha": "a" * 40}],
        }
        pr = {
            "number": 7,
            "changed_files": 2,
            "head": {"sha": self.HEAD},
            "base": {"sha": SHA},
        }
        files, _ = policy.changed_files(REPO, pr)
        self.assertEqual(
            [(f.path, f.blob, f.previous_blob) for f in files],
            [("docs/b.md", "b" * 40, "a" * 40), ("docs/e.md", "e" * 40, None)],
        )

    def test_a_truncated_tree_is_incomplete(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/pulls/7/files?per_page=100"] = []
        for sha in (self.HEAD, SHA):
            gh.rest[f"repos/{REPO}/git/trees/{sha}?recursive=1"] = {
                "truncated": True,
                "tree": [],
            }
        pr = {
            "number": 7,
            "changed_files": 0,
            "head": {"sha": self.HEAD},
            "base": {"sha": SHA},
        }
        self.assertEqual(policy.changed_files(REPO, pr), ((), False))


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
