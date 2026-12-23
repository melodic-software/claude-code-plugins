# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Entry hold labels and local-babysit `assess` gate composition tests."""

from __future__ import annotations

import dataclasses
import json
import pathlib
import subprocess
import sys
import unittest
from datetime import datetime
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
import babysit_merge_policy_config as policy_config  # noqa: E402
import babysit_merge_policy_controls as policy_controls  # noqa: E402
import babysit_merge_policy_demotion as policy_demotion  # noqa: E402
import babysit_merge_policy_dependabot as policy_dependabot  # noqa: E402
import babysit_merge_policy_eligibility as policy_eligibility  # noqa: E402
import babysit_merge_policy_gh as policy_gh  # noqa: E402
import babysit_merge_policy_lane as policy_lane  # noqa: E402
import babysit_merge_policy_queue as policy_queue  # noqa: E402
import babysit_postmerge  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    ENABLED_AT,
    HUMANS,
    IDENTITY,
    IDENTITY_ONLY,
    ISSUE,
    OPERATOR,
    PIPELINE,
    PR_CREATED,
    PROMOTED,
    REPO,
    SHA,
    GhFake,
    bot,
    gate,
    lease_comment,
    user,
)


class EntryHold(fixtures.VouchHoldMixin, unittest.TestCase):
    """D3: a hold that lands on a queued identity entry after the enqueue."""

    def fake(self, **pr: Any) -> GhFake:
        gh = GhFake().install(self)
        gh.graphql["PolicyEntryHold"] = {
            "repository": {
                "pullRequest": {
                    "number": 5,
                    "body": "Closes #40",
                    "labels": {"totalCount": 0, "nodes": []},
                    "timelineItems": {"nodes": [{"createdAt": "2026-10-12T10:00:00Z"}]},
                }
                | pr
            }
        }
        for kind in (
            "issues/5/comments",
            "pulls/5/reviews",
            "pulls/5/comments",
            "issues/5/timeline",
        ):
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = []
        return gh

    def hold(self) -> str | None:
        return policy.entry_hold(REPO, 5, IDENTITY)

    def test_no_hold(self) -> None:
        self.fake()
        self.assertIsNone(self.hold())

    def test_the_do_not_merge_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "Do-Not-Merge"}]})
        self.assertEqual(self.hold(), "do-not-merge")

    def test_the_pr_verify_failed_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "PR-Verify-Failed"}]})
        self.assertEqual(self.hold(), "pr-verify-failed")

    def test_the_needs_human_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "Needs-Human"}]})
        self.assertEqual(self.hold(), "needs-human")

    def test_a_tracker_binding_hold_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "On Hold"}]})
        self.assertIsNone(self.hold())
        holds = policy.merge_hold_labels(["on hold"])
        with mock.patch.object(
            babysit_postmerge, "_merge_hold_labels", return_value=holds
        ):
            self.assertEqual(self.hold(), "on hold")

    def test_an_unreadable_tracker_binding_is_a_hold(self) -> None:
        self.fake()
        failed = babysit_postmerge.PostMergeReadError("tracker binding: 502")
        with mock.patch.object(
            babysit_postmerge, "_merge_hold_labels", side_effect=failed
        ):
            self.assertEqual(self.hold(), "unreadable: tracker binding: 502")

    def test_a_remapped_human_gated_label(self) -> None:
        self.fake(labels={"totalCount": 1, "nodes": [{"name": "Human-Review"}]})
        with mock.patch.object(
            babysit_postmerge, "_role_label", return_value="human-review"
        ):
            self.assertEqual(self.hold(), "human-review")

    def test_an_unreadable_human_gated_label_is_a_hold(self) -> None:
        self.fake()
        failed = babysit_postmerge.PostMergeReadError("tracker: HTTP 502")
        with mock.patch.object(babysit_postmerge, "_role_label", side_effect=failed):
            self.assertEqual(self.hold(), "unreadable: tracker: HTTP 502")

    def test_body_hold_text_is_no_hold_but_the_label_is(self) -> None:
        for body in (
            "Please do not merge until the release",
            "Refs: #1\r\n\r\nHold: a human merges this",
        ):
            with self.subTest(body=body):
                self.fake(body=body)
                self.assertIsNone(self.hold())
                self.fake(
                    body=body,
                    labels={"totalCount": 1, "nodes": [{"name": "do-not-merge"}]},
                )
                self.assertEqual(self.hold(), "do-not-merge")

    def member_comments(self, body: str) -> GhFake:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/issues/5/comments?per_page=100"] = [
            {
                "user": {"login": OPERATOR, "type": "User"},
                "author_association": "MEMBER",
                "body": body,
            }
        ]
        return gh

    def test_a_human_blocking_comment(self) -> None:
        self.member_comments("This is a blocking regression.")
        self.assertEqual(self.hold(), f"human-blocking-comment:{OPERATOR}")

    def test_a_members_do_not_merge_comment_is_no_hold_but_the_label_is(self) -> None:
        gh = self.member_comments("don't merge this")
        self.assertIsNone(self.hold())
        gh.graphql["PolicyEntryHold"]["repository"]["pullRequest"]["labels"] = {
            "totalCount": 1,
            "nodes": [{"name": "do-not-merge"}],
        }
        self.assertEqual(self.hold(), "do-not-merge")

    def member_says(self, *bodies: str) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/pulls/5/comments?per_page=100"] = [
            {
                "user": {"login": OPERATOR, "type": "User"},
                "author_association": "MEMBER",
                "created_at": f"2026-10-12T10:0{minute}:00Z",
                "body": body,
            }
            for minute, body in enumerate(bodies)
        ]

    def lane_hold(self) -> str | None:
        return policy.entry_hold(REPO, 5, IDENTITY, authority=policy.PR_MERGE)

    def test_the_lane_keeps_an_entry_a_member_only_mentions_blocking_in(self) -> None:
        self.member_says("A team that wants blocking sets `enforce`.")
        self.assertIsNone(self.lane_hold())
        self.assertEqual(self.hold(), f"human-blocking-comment:{OPERATOR}")

    def test_the_lane_reads_no_member_comment_but_holds_the_label(self) -> None:
        self.member_says("looks fine", "don't merge this", "a blocking regression")
        self.assertIsNone(self.lane_hold())
        self.assertEqual(self.hold(), f"human-blocking-comment:{OPERATOR}")
        gh = self.fake(labels={"totalCount": 1, "nodes": [{"name": "do-not-merge"}]})
        gh.rest[f"repos/{REPO}/pulls/5/comments?per_page=100"] = [
            {
                "user": {"login": OPERATOR, "type": "User"},
                "author_association": "MEMBER",
                "body": "don't merge this",
            }
        ]
        self.assertEqual(self.lane_hold(), "do-not-merge")

    def test_a_strangers_blocking_text_is_no_hold(self) -> None:
        gh = self.fake()
        for kind, association in (
            ("issues/5/comments", "NONE"),
            ("pulls/5/reviews", "CONTRIBUTOR"),
            ("pulls/5/comments", "FIRST_TIME_CONTRIBUTOR"),
        ):
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = [
                {
                    "user": {"login": "passer-by", "type": "User"},
                    "author_association": association,
                    "body": "do not merge, this is blocking",
                }
            ]
        self.assertIsNone(self.hold())

    def test_the_opt_in_label_removed_since_the_enqueue(self) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}/issues/5/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "created_at": "2026-10-12T09:00:00Z",
            },
            {
                "event": "unlabeled",
                "label": {"name": policy.OPT_IN_LABEL},
                "created_at": "2026-10-12T10:30:00Z",
            },
        ]
        self.assertEqual(self.hold(), "opt-in-label-removed")

    def relabeled(self, actor: dict[str, Any], via_app: Any = None) -> str | None:
        gh = self.fake(
            labels={"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        )
        label = {"name": policy.OPT_IN_LABEL}
        human = {"login": OPERATOR, "type": "User"}
        gh.rest[f"repos/{REPO}/issues/5/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T09:00:00Z",
            },
            {
                "event": "unlabeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T10:30:00Z",
            },
            {
                "event": "labeled",
                "label": label,
                "actor": actor,
                "performed_via_github_app": via_app,
                "created_at": "2026-10-12T10:45:00Z",
            },
        ]
        return policy.entry_hold(REPO, 5, IDENTITY, permission=HUMANS)

    def test_a_revoked_opt_in_restored_by_a_non_human_is_a_hold(self) -> None:
        for name, actor, via_app, hold in (
            (
                "a bot",
                {"login": "some-app[bot]", "type": "Bot"},
                None,
                "opt-in-label:labeler-not-human",
            ),
            (
                "the identity",
                {"login": IDENTITY, "type": "Bot"},
                None,
                "opt-in-label:labeler-not-human",
            ),
            (
                "a human's token through an App",
                {"login": OPERATOR, "type": "User"},
                {"slug": "some-app"},
                "opt-in-label:labeler-via-app",
            ),
        ):
            with self.subTest(name):
                self.assertEqual(self.relabeled(actor, via_app), hold)
            with self.subTest(f"{name}, switch off"), self.switched_off() as err:
                self.assertIsNone(self.relabeled(actor, via_app))
                self.assertIn("merge.vouch-provenance-hold is off", err.getvalue())
            self.vouch_holds.return_value = True

    def test_a_removal_the_timeline_shows_beats_the_label_snapshot(self) -> None:
        gh = self.fake(
            labels={"totalCount": 1, "nodes": [{"name": policy.OPT_IN_LABEL}]}
        )
        label = {"name": policy.OPT_IN_LABEL}
        human = {"login": OPERATOR, "type": "User"}
        gh.rest[f"repos/{REPO}/issues/5/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T09:00:00Z",
            },
            {
                "event": "unlabeled",
                "label": label,
                "actor": human,
                "created_at": "2026-10-12T10:30:00Z",
            },
        ]
        self.assertEqual(
            policy.entry_hold(REPO, 5, IDENTITY, permission=HUMANS),
            "opt-in-label-removed",
        )

    def test_a_revoked_opt_in_restored_by_a_human_is_no_hold(self) -> None:
        self.assertIsNone(self.relabeled({"login": "maintainer", "type": "User"}))

    def test_an_unreadable_entry_is_a_hold(self) -> None:
        self.fake(timelineItems={"nodes": []})
        self.assertEqual(self.hold(), "unreadable")

    def test_a_pull_request_never_queued_is_judged_without_queue_events(self) -> None:
        self.fake(timelineItems={"nodes": []})
        self.assertIsNone(policy.entry_hold(REPO, 5, IDENTITY, queued=False))
        self.fake(
            timelineItems={"nodes": []},
            labels={"totalCount": 1, "nodes": [{"name": "do-not-merge"}]},
        )
        self.assertEqual(
            policy.entry_hold(REPO, 5, IDENTITY, queued=False), "do-not-merge"
        )
        self.fake(timelineItems={"nodes": []}, body="Hold: waiting on a decision")
        self.assertIsNone(policy.entry_hold(REPO, 5, IDENTITY, queued=False))
        self.fake(timelineItems={"nodes": []}, labels={"totalCount": 2, "nodes": []})
        self.assertEqual(
            policy.entry_hold(REPO, 5, IDENTITY, queued=False), "unreadable"
        )


class Assess(fixtures.AssessMixin, unittest.TestCase):
    """The readers composed for one pull request, in the wiring order."""

    def test_every_input_good_permits_the_merge(self) -> None:
        self.readable()
        self.all_clear()
        result = self.assess(
            post_merge=lambda _floor, _who: gate(), promotion=lambda _s: PROMOTED
        )
        self.assertIsNone(result.reason)
        self.assertIs(result.enabled, True)
        self.assertIs(result.promoted, True)
        self.assertEqual(result.report()["credentials"], "identity-only")
        self.assertNotIn("configNotes", result.report())

    def test_the_config_notes_reach_the_report(self) -> None:
        self.readable()
        self.all_clear()
        note = "merge.diff-check.c2-contradictions is retired and has no effect"
        tighten = policy.with_default_branch
        with mock.patch.object(
            policy_config,
            "with_default_branch",
            lambda *a, **k: dataclasses.replace(tighten(*a, **k), notes=(note,)),
        ):
            result = self.assess(post_merge=lambda _floor, _who: gate())
        self.assertEqual(result.report()["configNotes"], [note])

    def test_a_merged_pull_request_stops_before_the_post_merge_reads(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="closed", merged=True)
        later = mock.Mock(side_effect=AssertionError("read after the refusal"))
        with (
            mock.patch.object(policy_demotion, "read_demotion", later),
            mock.patch.object(policy_queue, "in_flight", later),
            mock.patch.object(policy_eligibility, "eligibility", later),
        ):
            result = self.assess(
                post_merge=later, promotion=later, stop_when_closed=True
            )
        later.assert_not_called()
        self.assertEqual(result.reason, "state=MERGED (not OPEN)")
        self.assertIs(result.enabled, False)
        self.assertIs(result.report()["reportOnly"], False)
        for key in ("identity", "branch", "config", "permission", "self_logins"):
            self.assertIn(key, result.inputs)

    def test_a_closed_unmerged_pull_request_is_read_in_full_with_the_stop(
        self,
    ) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="closed", merged=False)
        self.all_clear()
        seen: list[Any] = []
        self.assess(
            post_merge=lambda _floor, who: seen.append(who) or gate(),
            promotion=lambda _s: PROMOTED,
            stop_when_closed=True,
        )
        self.assertEqual(seen, [IDENTITY])

    def test_a_closed_pull_request_is_read_in_full_without_the_stop(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="closed", merged=True)
        self.all_clear()
        seen: list[Any] = []
        self.assess(
            post_merge=lambda _floor, who: seen.append(who) or gate(),
            promotion=lambda _s: PROMOTED,
        )
        self.assertEqual(seen, [IDENTITY])

    def test_an_open_pull_request_is_read_in_full_with_the_stop(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/pulls/1"].update(state="open", merged=False)
        self.all_clear()
        result = self.assess(
            post_merge=lambda _floor, _who: gate(),
            promotion=lambda _s: PROMOTED,
            stop_when_closed=True,
        )
        self.assertIsNone(result.reason)

    def test_config_is_read_at_the_pull_requests_base_sha(self) -> None:
        gh = self.readable()
        self.all_clear()
        self.assess(
            post_merge=lambda _floor, _who: gate(), promotion=lambda _s: PROMOTED
        )
        self.assertIn(
            ["api", f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"], gh.calls
        )

    def test_the_floor_and_branch_reach_the_post_merge_check_and_in_flight(
        self,
    ) -> None:
        self.readable()
        seen: list[Any] = []
        verified = lambda _merge: True  # noqa: E731
        ineligible = policy.Eligibility(False, "fork")
        with (
            mock.patch.object(
                policy_queue, "in_flight", return_value=policy.InFlight(False, "x")
            ) as flight,
            mock.patch.object(
                policy_eligibility, "eligibility", return_value=ineligible
            ),
        ):
            result = self.assess(
                post_merge=lambda floor, who: (
                    seen.append((floor, who)) or gate(verified=verified)
                )
            )
        floor = datetime.fromisoformat(ENABLED_AT)
        self.assertEqual(seen, [(floor, IDENTITY)])
        self.assertEqual(flight.call_args.kwargs["branch"], "trunk")
        self.assertEqual(flight.call_args.kwargs["merged_since"], floor)
        self.assertIs(flight.call_args.kwargs["verified"], verified)
        self.assertEqual(result.reason, "in-flight:x")
        self.assertIs(result.enabled, True)

    def test_an_in_flight_refusal_off_the_queue_reads_nothing_after_it(self) -> None:
        self.readable()
        later = mock.Mock(side_effect=AssertionError("read after the refusal"))
        flight = policy.InFlight(False, "identity-entry-queued:#3", frozenset({3}))
        with (
            mock.patch.object(policy_queue, "in_flight", return_value=flight),
            mock.patch.object(policy_eligibility, "eligibility", later),
            mock.patch.object(policy_lane, "lane_eligibility", later),
            mock.patch.object(policy_dependabot, "dependabot_eligibility", later),
        ):
            result = self.assess(
                post_merge=lambda _floor, _who: gate(), promotion=later
            )
        later.assert_not_called()
        self.assertEqual(result.reason, "in-flight:identity-entry-queued:#3")
        self.assertIs(result.enabled, True)
        self.assertNotIn("eligibility", result.inputs)

    def test_a_rung_off_outranks_an_in_flight_refusal_off_the_queue(self) -> None:
        self.readable()
        flight = policy.InFlight(False, "x", frozenset({3}))
        later = mock.Mock(side_effect=AssertionError("read after the rung refusal"))
        with (
            mock.patch.object(
                policy_queue, "in_flight", return_value=flight
            ) as counted,
            mock.patch.object(
                policy_controls,
                "rung_cap",
                return_value=policy.RungCap("off", "cap-set"),
            ),
            mock.patch.object(policy_eligibility, "eligibility", later),
        ):
            result = self.assess(
                post_merge=lambda _floor, _who: gate(), promotion=later
            )
        self.assertEqual(result.reason, "rung-off:rungCap")
        self.assertIs(result.enabled, True)
        counted.assert_not_called()
        later.assert_not_called()
        self.assertNotIn("eligibility", result.inputs)

    def test_the_in_flight_refusal_matches_the_full_judgment(self) -> None:
        self.readable()
        ineligible = policy.Eligibility(False, "fork")
        seen = []
        for queued in (None, frozenset({1, 3}), frozenset({3})):
            flight = policy.InFlight(False, "identity-entry-queued:#3", queued)
            with (
                mock.patch.object(policy_queue, "in_flight", return_value=flight),
                mock.patch.object(
                    policy_eligibility, "eligibility", return_value=ineligible
                ) as read,
            ):
                result = self.assess(
                    post_merge=lambda _floor, _who: gate(),
                    promotion=lambda _s: PROMOTED,
                )
            seen.append(
                (
                    result.reason,
                    result.enabled,
                    read.called,
                    result.inputs.get("own_refusal"),
                )
            )
        reason = "in-flight:identity-entry-queued:#3"
        self.assertEqual(
            seen,
            [
                (reason, True, True, "ineligible:fork"),
                (reason, True, True, "ineligible:fork"),
                (reason, True, False, None),
            ],
        )

    def test_a_human_clear_of_a_demotion_record_restarts_the_floor(self) -> None:
        self.readable()
        cleared = datetime.fromisoformat("2026-10-11T08:00:00Z")
        seen: list[Any] = []
        with mock.patch.object(
            policy_demotion,
            "read_demotion",
            return_value=policy.Demotion(False, None, (9,), cleared, cleared),
        ):
            self.assess(post_merge=lambda floor, _who: seen.append(floor) or gate("x"))
        self.assertEqual(seen, [cleared])

    def test_a_post_merge_refusal_stops_before_any_later_read(self) -> None:
        self.readable()
        with mock.patch.object(policy_queue, "in_flight") as flight:
            result = self.assess(post_merge=lambda _floor, _who: gate("failure:#7"))
        self.assertEqual(result.reason, "post-merge:failure:#7")
        self.assertIs(result.enabled, False)
        flight.assert_not_called()

    def test_a_base_other_than_the_default_branch_refuses_before_any_write(
        self,
    ) -> None:
        for name, answer, reason in (
            ("another branch", {"default_branch": "main"}, "base-not-default:trunk"),
            ("unreadable", 502, "default-branch-unreadable"),
        ):
            with self.subTest(name):
                gh = self.readable()
                gh.rest[f"repos/{REPO}"] = answer
                result = self.assess(post_merge=mock.Mock(side_effect=AssertionError))
                self.assertEqual(result.reason, reason)
                self.assertIs(result.enabled, False)
                self.assertEqual(result.inputs["identity"], IDENTITY)

    def test_the_kill_switch_is_read_before_the_default_branch(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/actions/variables/AUTOMATION_LANES_REPO_ENABLED"] = {
            "value": "false"
        }
        gh.rest[f"repos/{REPO}"] = 502
        result = self.assess(post_merge=mock.Mock(side_effect=AssertionError))
        self.assertEqual(result.reason, "kill-switch:repo-switch-not-true")

    def test_without_a_post_merge_check_the_path_refuses(self) -> None:
        self.readable()
        self.assertEqual(self.assess().reason, "post-merge:unchecked")

    def test_the_kill_switch_stops_before_the_post_merge_check(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/actions/variables/AUTOMATION_LANES_REPO_ENABLED"] = {
            "value": "false"
        }
        never = mock.Mock(side_effect=AssertionError("must not run"))
        result = self.assess(post_merge=never)
        self.assertEqual(result.reason, "kill-switch:repo-switch-not-true")
        self.assertIs(result.enabled, False)

    def test_another_listed_account_refuses_before_the_kill_switch(self) -> None:
        gh = self.readable()
        operator = {"login": OPERATOR, "active": False, "host": "github.com"}
        gh.rest["status"] = {
            "hosts": {"github.com": [IDENTITY_ONLY["hosts"]["github.com"][0], operator]}
        }
        result = self.assess(post_merge=mock.Mock(side_effect=AssertionError))
        self.assertEqual(result.reason, "credentials:other-account-listed")
        self.assertFalse(any("variables" in " ".join(c) for c in gh.calls))

    def test_no_work_class_is_a_ceiling_on_the_rung(self) -> None:
        self.readable()
        for work_class in (None, "C3", "C5"):
            with self.subTest(work_class=work_class), self.all_clear(work_class):
                result = self.assess(
                    post_merge=lambda _floor, _who: gate(),
                    promotion=lambda _s: PROMOTED,
                )
                self.assertIsNone(result.reason)
                self.assertIs(result.promoted, True)

    def at_rung(self, rung: str) -> Any:
        at = policy.EffectiveRung(rung, {"merge.rung": rung}, None)
        return mock.patch.object(policy_config, "effective_rung", return_value=at)

    def test_the_rung_names_the_promotion_cells_it_needs(self) -> None:
        only_c2 = policy.Promotion(
            {
                "C2-auto-merge": "promoted",
                "C3-auto-merge": "unpromoted",
                "C3-ai-review-blocking": "unpromoted",
            },
            None,
        )
        none = policy.Promotion(
            dict.fromkeys(policy.PROMOTABLE_CELLS, "unpromoted"), None
        )
        self.readable()
        for rung, promo, reason in (
            ("C2", PROMOTED, None),
            ("C2", only_c2, None),
            ("C2", none, "promotion-unqualified:C2"),
            ("C3", PROMOTED, None),
            ("C3", only_c2, "promotion-unqualified:C3"),
        ):
            for work_class in (None, "C2", "C5"):
                with (
                    self.subTest(rung=rung, work_class=work_class, reason=reason),
                    self.all_clear(work_class),
                    self.at_rung(rung),
                ):
                    result = self.assess(
                        post_merge=lambda _floor, _who: gate(),
                        promotion=lambda _s, p=promo: p,
                    )
                    self.assertEqual(result.reason, reason)
                    self.assertIs(result.promoted, reason is None)
                    self.assertEqual(result.inputs["own_refusal"], reason)

    def test_an_unreadable_resolver_refuses(self) -> None:
        self.readable()
        self.all_clear(None)
        failed = policy.Promotion(None, "resolver-failed")
        result = self.assess(
            post_merge=lambda _floor, _who: gate(), promotion=lambda _s: failed
        )
        self.assertEqual(result.reason, "promotion-unqualified:resolver-failed")
        self.assertIs(result.enabled, True)

    def linked_issue(self, gh: Any, labels: list[str]) -> None:
        issue = {
            "number": ISSUE,
            "lastEditedAt": None,
            "author": user(OPERATOR),
            "repository": {"nameWithOwner": REPO},
            "labels": {
                "totalCount": len(labels),
                "nodes": [{"name": name} for name in labels],
            },
        }
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"] = [
            {
                "event": "labeled",
                "label": {"name": name},
                "actor": {"login": OPERATOR, "type": "User"},
                "created_at": "2026-10-11T09:00:00Z",
            }
            for name in labels
        ]
        gh.rest[f"repos/{REPO}/collaborators/{OPERATOR}/permission"] = {
            "permission": "admin"
        }
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = [
            lease_comment(IDENTITY, "2026-10-12T11:00:00Z")
        ]
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 1,
                    "createdAt": PR_CREATED,
                    "lastEditedAt": None,
                    "isCrossRepository": False,
                    "baseRefName": "trunk",
                    "author": bot("agent-lanes"),
                    "headRepositoryOwner": {"login": "owner"},
                    "labels": {"totalCount": 0, "nodes": []},
                    "closingIssuesReferences": {"totalCount": 1, "nodes": [issue]},
                }
            }
        }

    def test_each_rung_admits_a_class_less_or_structural_item_and_holds_untrusted(
        self,
    ) -> None:
        for rung in ("C2", "C3"):
            for labels, reason in (
                ([], None),
                (["work-class: structural"], None),
                (["provenance: untrusted"], "ineligible:untrusted-provenance"),
            ):
                with self.subTest(rung=rung, labels=labels):
                    gh = self.readable()
                    self.linked_issue(gh, labels)
                    with (
                        self.at_rung(rung),
                        mock.patch.object(
                            policy_queue,
                            "in_flight",
                            return_value=policy.InFlight(True, None),
                        ),
                    ):
                        result = self.assess(
                            post_merge=lambda _floor, _who: gate(),
                            promotion=lambda _s: PROMOTED,
                        )
                    self.assertEqual(result.reason, reason)
                    self.assertIs(result.promoted, True)

    def test_the_real_eligibility_holds_an_untrusted_provenance_issue(self) -> None:
        gh = self.readable()
        issue = {
            "number": ISSUE,
            "lastEditedAt": None,
            "author": user(OPERATOR),
            "repository": {"nameWithOwner": REPO},
            "labels": {
                "totalCount": 1,
                "nodes": [{"name": "provenance: untrusted"}],
            },
        }
        gh.graphql["PolicyEligibility"] = {
            "repository": {
                "pullRequest": {
                    "number": 1,
                    "createdAt": PR_CREATED,
                    "lastEditedAt": None,
                    "isCrossRepository": False,
                    "baseRefName": "trunk",
                    "author": bot("agent-lanes"),
                    "headRepositoryOwner": {"login": "owner"},
                    "labels": {"totalCount": 0, "nodes": []},
                    "closingIssuesReferences": {"totalCount": 1, "nodes": [issue]},
                }
            }
        }
        with mock.patch.object(
            policy_queue, "in_flight", return_value=policy.InFlight(True, None)
        ):
            result = self.assess(
                post_merge=lambda _floor, _who: gate(), promotion=lambda _s: PROMOTED
            )
        self.assertEqual(result.reason, "ineligible:untrusted-provenance")
        self.assertIs(result.enabled, True)

    def test_unread_promotion_refuses_but_the_path_stays_enabled(self) -> None:
        self.readable()
        self.all_clear()
        result = self.assess(post_merge=lambda _floor, _who: gate())
        self.assertEqual(result.reason, "promotion-unqualified:promotion-unread")
        self.assertIs(result.enabled, True)
        self.assertIs(result.promoted, False)

    def test_the_demotion_window_start_reaches_the_promotion_read(self) -> None:
        self.readable()
        self.all_clear()
        created = datetime.fromisoformat("2026-10-11T07:00:00Z")
        seen: list[Any] = []
        with mock.patch.object(
            policy_demotion,
            "read_demotion",
            return_value=policy.Demotion(False, None, (9,), created, created),
        ):
            self.assess(
                post_merge=lambda _floor, _who: gate(),
                promotion=lambda start: seen.append(start) or PROMOTED,
            )
            restarted = policy.Promotion(
                dict.fromkeys(policy.PROMOTABLE_CELLS, "unpromoted"), None
            )
            held = self.assess(
                post_merge=lambda _floor, _who: gate(),
                promotion=lambda start: restarted if start == created else PROMOTED,
            )
        self.assertEqual(seen, [created])
        self.assertEqual(held.reason, "promotion-unqualified:C2")

    def test_after_a_demotion_the_rung_waits_for_re_ratified_evidence(self) -> None:
        self.readable()
        self.all_clear()
        created = datetime.fromisoformat("2026-10-11T07:00:00Z")
        options = {
            o: {"value": f"/opt/p/{o}", "scope": "managed", "file": "/etc/m.json"}
            for o in policy.PROMOTION_OPTIONS
        }
        argvs: list[list[str]] = []
        real = policy_gh.run_command

        def resolver(effective: str) -> Any:
            answer = {
                "failClosedReason": None,
                "options": options,
                "cells": {c: {"effective": effective} for c in policy.PROMOTABLE_CELLS},
            }

            def run(argv: list[str], options: Any) -> Any:
                if str(policy.PROMOTION_RESOLVER) not in argv:
                    return real(argv, options)
                argvs.append(argv)
                return subprocess.CompletedProcess(argv, 0, json.dumps(answer), "")

            return run

        def promotion(start: Any) -> policy.Promotion:
            return policy.read_promotion(
                checkout=pathlib.Path("/w/main"),
                window_start=start,
                worktrees=lambda _c: [],
                writable=lambda _p: False,
            )

        demotion = policy.Demotion(False, None, (9,), created, created)
        with mock.patch.object(policy_demotion, "read_demotion", return_value=demotion):
            for effective, reason in (
                ("unpromoted", "promotion-unqualified:C2"),
                ("promoted", None),
            ):
                with (
                    self.subTest(effective=effective),
                    mock.patch.object(policy_gh, "run_command", resolver(effective)),
                ):
                    result = self.assess(
                        post_merge=lambda _floor, _who: gate(), promotion=promotion
                    )
                    self.assertEqual(result.reason, reason)
        for argv in argvs:
            self.assertEqual(
                argv[argv.index("--window-start") + 1], "2026-10-11T07:00:00Z"
            )
        self.assertEqual(len(argvs), 2)

    def test_no_merge_block_is_authority_unconfigured_with_no_identity(self) -> None:
        self.fake(None)
        result = self.assess()
        self.assertFalse(result.enabled)
        self.assertEqual(
            (result.reason, result.agent_identity), ("authority-unconfigured", None)
        )

    def test_a_configured_identity_is_reported_even_while_inert(self) -> None:
        self.fake(PIPELINE.replace("local-babysit", "pr-merge"))
        result = self.assess()
        self.assertEqual(
            (result.reason, result.agent_identity), ("authority-unconfigured", IDENTITY)
        )

    def test_a_parse_error_refuses_rather_than_hiding_the_identity(self) -> None:
        self.fake("merge:\n  rung: [C2\n")
        with self.assertRaises(policy.PolicyReadError):
            self.assess()

    def test_the_first_failing_reader_is_the_reason(self) -> None:
        gh = self.fake()
        result = self.assess(acting_login=OPERATOR)
        self.assertEqual(result.reason, "acting-login-mismatch")
        self.assertNotIn(["auth", "status", "--json", "hosts"], gh.calls)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
