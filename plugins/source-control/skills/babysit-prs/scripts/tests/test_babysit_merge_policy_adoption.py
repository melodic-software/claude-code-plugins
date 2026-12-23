# test-scope: plugins/source-control/lib/parse-concern-value.sh plugins/source-control/lib/merge-holds.mjs
"""Idle owner PR adoption eligibility, holds, queue, and activity tests."""

from __future__ import annotations

import pathlib
import sys
import unittest
from datetime import UTC, datetime, timedelta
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
import babysit_postmerge  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    ADOPT_NOW,
    FRESH,
    HEAD,
    IDENTITY,
    IDLE,
    ISSUE_HOLDS,
    NOW_ISH,
    OWNER_ID,
    OWNER_LOGIN,
    PIPELINE,
    REPO,
    SHA,
    GhFake,
    bot,
    config_fake,
    owner_pr,
    refs_answer,
    user,
)


class AdoptIdleOwnerPullRequests(fixtures.AdoptOwnerMixin, unittest.TestCase):
    """Owner decision Q22: a ready, unheld pull request the owner account
    opened, idle `adoption.idle-hours` by its trusted activity and its head
    commit, is adopted by the pr-merge lane."""

    def refusal(self, pr: dict[str, Any] | None = None, **kwargs: Any) -> Any:
        args: dict[str, Any] = {
            "idle_hours": 24,
            "owner_ids": (OWNER_ID,),
            "human_gated": "needs-human",
            "now": ADOPT_NOW,
        }
        args.update(kwargs)
        committed = args.pop("committed", IDLE)
        activity = args.pop("activity", IDLE)
        return policy.adoption_refusal(
            owner_pr() if pr is None else pr,
            lambda: committed,
            activity=lambda: activity,
            **args,
        )

    def test_an_idle_ready_unheld_owner_pr_is_adopted(self) -> None:
        self.assertIsNone(self.refusal())

    def test_idle_exactly_the_configured_hours_is_adopted(self) -> None:
        at = "2026-10-11T12:00:00Z"
        self.assertIsNone(self.refusal(activity=at, committed=at))

    def test_a_draft_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(owner_pr(draft=True)), "draft")
        self.assertEqual(self.refusal(owner_pr(draft=None)), "draft")

    def test_another_account_is_not_adopted(self) -> None:
        for account in (
            {"login": "someone", "id": 1, "type": "User"},
            {"login": OWNER_LOGIN, "type": "User"},
            {"login": "agent-lanes[bot]", "id": 2, "type": "Bot"},
        ):
            with self.subTest(user=account):
                self.assertEqual(
                    self.refusal(owner_pr(user=account)), "author-not-owner"
                )

    def test_the_owner_login_with_another_id_is_not_adopted(self) -> None:
        for login in (OWNER_LOGIN, OWNER_LOGIN.upper()):
            with self.subTest(login=login):
                spoof = {
                    "login": login,
                    "id": OWNER_ID + 1,
                    "type": "User",
                }
                self.assertEqual(self.refusal(owner_pr(user=spoof)), "author-not-owner")

    def test_a_listed_app_is_adopted_with_no_idle_wait(self) -> None:
        app = {"login": "melodic-release[bot]", "id": 337859524, "type": "Bot"}
        fresh = owner_pr(user=app)
        self.assertIsNone(
            self.refusal(
                fresh,
                committed=FRESH,
                activity=FRESH,
                owner_ids=(OWNER_ID, 337859524),
            )
        )
        self.assertEqual(
            self.refusal(fresh, committed=FRESH, activity=FRESH), "author-not-owner"
        )
        org = {"login": OWNER_LOGIN, "id": OWNER_ID, "type": "Organization"}
        self.assertEqual(self.refusal(owner_pr(user=org)), "author-not-owner")

    def test_recent_trusted_activity_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(activity=FRESH), "updated-fresh")

    def test_the_raw_update_time_decides_nothing(self) -> None:
        self.assertIsNone(self.refusal(owner_pr(updated_at=FRESH)))

    def test_a_recent_head_commit_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(committed=FRESH), "head-fresh")

    def test_an_unreadable_time_is_not_idle(self) -> None:
        for bad in (None, "", "yesterday", "2026-10-10T00:00:00"):
            with self.subTest(bad=bad):
                self.assertEqual(self.refusal(activity=bad), "updated-fresh")
                self.assertEqual(self.refusal(committed=bad), "head-fresh")

        def unreadable() -> str:
            raise policy.PolicyReadError("502")

        for committed, activity, refused in (
            (unreadable, lambda: IDLE, "head-fresh"),
            (lambda: IDLE, unreadable, "updated-fresh"),
        ):
            with self.subTest(refused=refused):
                self.assertEqual(
                    policy.adoption_refusal(
                        owner_pr(),
                        committed,
                        activity=activity,
                        idle_hours=24,
                        owner_ids=(OWNER_ID,),
                        human_gated="needs-human",
                        now=ADOPT_NOW,
                    ),
                    refused,
                )

    def test_the_owner_ids_come_from_the_caller(self) -> None:
        other = {"login": "other", "id": 77, "type": "User"}
        self.assertIsNone(self.refusal(owner_pr(user=other), owner_ids=(5, 77)))
        self.assertEqual(self.refusal(owner_ids=(77,)), "author-not-owner")
        self.assertEqual(self.refusal(owner_ids=()), "author-not-owner")

    def test_the_head_commit_is_not_read_for_a_pr_refused_earlier(self) -> None:
        def unread() -> str:
            raise AssertionError("head commit read")

        for pr, activity in (
            (owner_pr(draft=True), IDLE),
            (owner_pr(user={"login": "x", "id": 1, "type": "User"}), IDLE),
            (owner_pr(), FRESH),
            (owner_pr(labels=[{"name": "do-not-merge"}]), IDLE),
        ):
            with self.subTest(pr=pr):
                self.assertIsNotNone(
                    policy.adoption_refusal(
                        pr,
                        unread,
                        activity=lambda at=activity: at,
                        idle_hours=24,
                        owner_ids=(OWNER_ID,),
                        human_gated="needs-human",
                        now=ADOPT_NOW,
                    )
                )

    def test_the_do_not_merge_label_holds(self) -> None:
        pr = owner_pr(labels=[{"name": "Do-Not-Merge"}])
        self.assertEqual(self.refusal(pr), "hold-label:do-not-merge")

    def test_the_pr_verify_failed_label_holds(self) -> None:
        pr = owner_pr(labels=[{"name": "pr-verify-failed"}])
        self.assertEqual(self.refusal(pr), "hold-label:pr-verify-failed")

    def test_a_binding_hold_label_holds_and_an_unread_binding_adopts_none(
        self,
    ) -> None:
        pr = owner_pr(labels=[{"name": "On Hold"}])
        self.assertIsNone(self.refusal(pr))
        holds = policy.merge_hold_labels(["on hold"])
        self.assertEqual(self.refusal(pr, hold_labels=holds), "hold-label:on hold")
        self.assertEqual(self.refusal(hold_labels=None), "merge-hold-labels-unresolved")

    def test_the_resolved_human_gated_label_holds(self) -> None:
        pr = owner_pr(labels=[{"name": "awaiting-owner"}])
        self.assertEqual(
            self.refusal(pr, human_gated="awaiting-owner"),
            "hold-label:awaiting-owner",
        )
        pr = owner_pr(labels=[{"name": "needs-human"}])
        self.assertEqual(
            self.refusal(pr, human_gated="awaiting-owner"), "hold-label:needs-human"
        )
        self.assertEqual(self.refusal(pr), "hold-label:needs-human")
        pr = owner_pr(labels=[{"name": "needs-review"}])
        self.assertIsNone(self.refusal(pr, human_gated="awaiting-owner"))

    def test_an_unresolved_human_gated_label_is_not_adopted(self) -> None:
        self.assertEqual(self.refusal(human_gated=None), "human-gated-label-unresolved")

    def test_body_hold_text_is_no_refusal_but_the_label_is(self) -> None:
        for body in (
            "Closes #41\n\nHold: waiting on the owner",
            "  hold: x",
            "Do not merge",
        ):
            with self.subTest(body=body):
                self.assertIsNone(self.refusal(owner_pr(body=body)))
                pr = owner_pr(body=body, labels=[{"name": "do-not-merge"}])
                self.assertEqual(self.refusal(pr), "hold-label:do-not-merge")

    def test_a_fresh_update_keeps_adoption_while_the_lane_entry_is_queued(self) -> None:
        self.assertIsNone(self.refusal(activity=FRESH, queued_at_head=lambda: True))
        self.assertEqual(
            self.refusal(activity=FRESH, queued_at_head=lambda: False),
            "updated-fresh",
        )
        self.assertEqual(self.refusal(activity=FRESH), "updated-fresh")

    def test_a_queued_entry_still_needs_an_idle_head_commit(self) -> None:
        self.assertEqual(
            self.refusal(activity=FRESH, committed=FRESH, queued_at_head=lambda: True),
            "head-fresh",
        )

    def test_a_queued_entry_still_answers_to_every_hold(self) -> None:
        for pr, refused in (
            (owner_pr(labels=[{"name": "do-not-merge"}]), "hold-label:do-not-merge"),
            (owner_pr(labels=[{"name": "needs-human"}]), "hold-label:needs-human"),
            (owner_pr(draft=True), "draft"),
        ):
            with self.subTest(refused=refused):
                self.assertEqual(
                    self.refusal(pr, activity=FRESH, queued_at_head=lambda: True),
                    refused,
                )

    def test_the_queue_is_not_read_for_an_idle_update(self) -> None:
        def unread() -> bool:
            raise AssertionError("queue read")

        self.assertIsNone(self.refusal(queued_at_head=unread))

    def test_the_lane_entry_is_its_own_at_the_current_head(self) -> None:
        cases = (
            ("queued and pinned at the head", [7], HEAD, True),
            ("no entry of the identity", [8], HEAD, False),
            ("pinned at another head", [7], "d" * 40, False),
            ("no pin, or an edited one", [7], None, False),
        )
        for label, queued, pinned, expected in cases:
            with (
                self.subTest(label),
                mock.patch.object(
                    babysit_postmerge, "identity_queue", return_value=(queued, 0)
                ) as queue,
                mock.patch.object(
                    babysit_postmerge, "read_pin", return_value=pinned
                ) as read,
            ):
                self.assertIs(
                    policy.lane_queued_at_head(REPO, 7, "trunk", IDENTITY, HEAD),
                    expected,
                )
                queue.assert_called_once_with(REPO, "trunk", IDENTITY)
                if queued == [7]:
                    read.assert_called_once_with(REPO, 7, IDENTITY, alone=True)

    def test_a_comment_after_the_pin_ends_the_queued_excuse(self) -> None:
        pin = {
            "author": bot("agent-lanes"),
            "body": babysit_postmerge.pin_comment(HEAD),
            "createdAt": "2026-10-11T13:00:00Z",
            "lastEditedAt": None,
        }
        wait = {
            "author": user(OWNER_LOGIN),
            "body": "Please wait on this one",
            "createdAt": "2026-10-11T14:00:00Z",
            "lastEditedAt": None,
        }
        for comments, reviews, expected in (
            ([pin], [], None),
            ([pin, wait], [], "updated-fresh"),
            (
                [pin],
                [{"author": user(OWNER_LOGIN), "submittedAt": "2026-10-11T14:00:00Z"}],
                "updated-fresh",
            ),
            ([pin], None, "updated-fresh"),
        ):
            with self.subTest(comments=len(comments), reviews=reviews):
                answer = {
                    "data": {
                        "repository": {
                            "pullRequest": {
                                "comments": {
                                    "pageInfo": {
                                        "hasNextPage": False,
                                        "endCursor": None,
                                    },
                                    "nodes": comments,
                                },
                                "reviews": {"nodes": reviews},
                            }
                        }
                    }
                }
                with (
                    mock.patch.object(
                        babysit_postmerge, "identity_queue", return_value=([7], 0)
                    ),
                    mock.patch.object(babysit_postmerge, "_read", return_value=answer),
                ):
                    self.assertEqual(
                        self.refusal(
                            activity=FRESH,
                            queued_at_head=lambda: policy.lane_queued_at_head(
                                REPO, 7, "trunk", IDENTITY, HEAD
                            ),
                        ),
                        expected,
                    )

    def test_an_unreadable_queue_or_pin_is_not_queued(self) -> None:
        error = babysit_postmerge.PostMergeReadError("502")
        for target in ("identity_queue", "read_pin"):
            with (
                self.subTest(target),
                mock.patch.object(
                    babysit_postmerge, "identity_queue", return_value=([7], 0)
                ),
                mock.patch.object(babysit_postmerge, "read_pin", return_value=HEAD),
                mock.patch.object(babysit_postmerge, target, side_effect=error),
            ):
                self.assertFalse(
                    policy.lane_queued_at_head(REPO, 7, "trunk", IDENTITY, HEAD)
                )
        self.assertFalse(policy.lane_queued_at_head(REPO, 7, "trunk", IDENTITY, ""))

    RECORDED = datetime(2026, 10, 11, 13, tzinfo=UTC)

    def reasons(self, head: str = HEAD, author: str = IDENTITY) -> dict[str, Any]:
        """A reasons comment recording a whole-review request at `head`."""
        record = policy.whole_review.record_line(head, self.RECORDED)
        return {
            "user": {"login": author, "type": "Bot" if author == IDENTITY else "User"},
            "created_at": "2026-10-11T12:59:00Z",
            "updated_at": "2026-10-11T13:00:00Z",
            "body": f"{policy.whole_review.RISK_MARKER}\nrisk **MED**\n\n{record}",
        }

    def toggled(
        self,
        comments: Any,
        reviews: Any = (),
        converted: Any = ("agent-lanes", RECORDED + timedelta(minutes=1)),
    ) -> Any:
        gh = GhFake().install(self)
        for kind, items in (
            ("issues/7/comments", comments),
            ("pulls/7/reviews", list(reviews)),
            ("pulls/7/comments", []),
        ):
            gh.rest[f"repos/{REPO}/{kind}?per_page=100"] = items
        answer = (
            {"side_effect": converted}
            if isinstance(converted, Exception)
            else {"return_value": converted}
        )
        with mock.patch.object(policy.whole_review, "_converter", **answer) as read:
            refusal = self.refusal(
                activity=FRESH,
                toggled_at_head=lambda: policy.lane_toggled_at_head(
                    REPO, 7, IDENTITY, HEAD, "PR_7"
                ),
            )
        if read.called:
            read.assert_called_once_with("PR_7")
        return refusal

    def test_the_lanes_recorded_toggle_at_the_head_keeps_adoption(self) -> None:
        review = {"user": {"login": "claude[bot]", "type": "Bot"}}
        review["submitted_at"] = "2026-10-11T14:00:00Z"
        self.assertIsNone(self.toggled([self.reasons()], [review]))

    def test_only_the_lanes_record_at_this_head_excuses_a_fresh_update(self) -> None:
        wait = {
            "user": {"login": OWNER_LOGIN, "type": "User"},
            "created_at": "2026-10-11T14:00:00Z",
            "updated_at": "2026-10-11T14:00:00Z",
            "body": "Please wait on this one",
        }
        for label, comments in (
            ("a record at another head", [self.reasons("d" * 40)]),
            ("a record a person wrote", [self.reasons(author=OWNER_LOGIN)]),
            ("a person spoke after the record", [self.reasons(), wait]),
            ("no reasons comment", []),
            ("an unreadable discussion", 502),
        ):
            with self.subTest(label):
                self.assertEqual(self.toggled(comments), "updated-fresh")

    def test_a_record_with_no_lane_conversion_after_it_does_not_excuse(self) -> None:
        late = self.RECORDED + policy.whole_review.CONVERT_WINDOW + timedelta(minutes=1)
        for label, converted in (
            ("no conversion read", None),
            ("a conversion read that raised", RuntimeError("gh timed out")),
            ("a person's conversion", (OWNER_LOGIN, self.RECORDED)),
            ("the lane's conversion long after", ("agent-lanes", late)),
            (
                "the lane's conversion before the record",
                ("agent-lanes", self.RECORDED - timedelta(minutes=5)),
            ),
        ):
            with self.subTest(label):
                self.assertEqual(
                    self.toggled([self.reasons()], converted=converted),
                    "updated-fresh",
                )

    def test_without_a_record_only_the_comments_are_read(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}/issues/7/comments?per_page=100"] = [
            self.reasons("d" * 40)
        ]
        with mock.patch.object(policy.whole_review, "_converter") as read:
            self.assertFalse(
                policy.lane_toggled_at_head(REPO, 7, IDENTITY, HEAD, "PR_7")
            )
        read.assert_not_called()
        self.assertEqual(
            [c for c in gh.calls if "pulls/7" in " ".join(map(str, c))], []
        )

    def test_a_recorded_toggle_still_needs_an_idle_head_and_no_hold(self) -> None:
        pr = owner_pr(updated_at=FRESH)
        self.assertEqual(
            self.refusal(pr, committed=FRESH, toggled_at_head=lambda: True),
            "head-fresh",
        )
        for held, refused in (
            (owner_pr(labels=[{"name": "do-not-merge"}]), "hold-label:do-not-merge"),
            (owner_pr(draft=True), "draft"),
        ):
            with self.subTest(refused=refused):
                held["updated_at"] = FRESH
                self.assertEqual(
                    self.refusal(held, toggled_at_head=lambda: True), refused
                )

    def test_the_toggle_is_not_read_for_an_idle_update_or_a_queued_entry(self) -> None:
        def unread() -> bool:
            raise AssertionError("toggle read")

        self.assertIsNone(self.refusal(toggled_at_head=unread))
        self.assertIsNone(
            self.refusal(
                owner_pr(updated_at=FRESH),
                queued_at_head=lambda: True,
                toggled_at_head=unread,
            )
        )

    def test_no_idle_hours_adopts_nothing(self) -> None:
        self.assertEqual(self.refusal(idle_hours=None), "idle-hours-invalid")

    def test_idle_hours_come_from_the_caller(self) -> None:
        self.assertEqual(self.refusal(idle_hours=26), "updated-fresh")
        self.assertIsNone(self.refusal(activity=FRESH, committed=FRESH, idle_hours=1))

    def test_an_adopted_owner_pr_is_eligible_and_says_why(self) -> None:
        self.owner_fake()
        result = self.eligibility(owner_pr())
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual((result.work_class, result.issue), ("C2", 41))
        self.assertEqual(result.adoption, "idle-owner:24h")

    def test_an_adopted_pr_with_no_issue_here_is_its_own_intent(self) -> None:
        committed = {"sha": HEAD, "commit": {"committer": {"date": IDLE}}}
        for closing, reason, issue in (
            ([], None, None),
            ([self.issue_node(repository="other/repo")], None, None),
            ([self.issue_node(), self.issue_node(number=42)], "linked-issues:2", None),
        ):
            with self.subTest(closing=closing):
                gh = self.fake_lane(author=user(OWNER_LOGIN), closing=closing)
                gh.rest[self.COMMIT] = committed
                self.idle_activity(gh)
                result = self.eligibility(owner_pr())
                self.assertEqual((result.reason, result.issue), (reason, issue))
        self.fake_lane(author=user(OWNER_LOGIN), closing=[])
        self.assertIsNone(policy.recheck_lane_issue(REPO, 7, issue=None))

    def test_an_adopted_pr_reads_a_refs_issue_as_a_closing_one(self) -> None:
        committed = {"sha": HEAD, "commit": {"committer": {"date": IDLE}}}
        for body, issue in (
            ("Refs: #41", 41),
            ("Refs: #41\nRefs: #42", None),
            ("Refs: other/repo#41", None),
        ):
            with self.subTest(body=body):
                gh = self.fake_lane(author=user(OWNER_LOGIN), closing=[], body=body)
                gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
                gh.rest[self.COMMIT] = committed
                self.idle_activity(gh)
                result = self.eligibility(owner_pr(body=body))
                self.assertEqual((result.reason, result.issue), (None, issue))
                self.assertEqual(result.body_is_intent, True)
                self.assertIsNone(
                    policy.recheck_lane_issue(REPO, 7, issue=issue, holds=ISSUE_HOLDS)
                )

    def test_only_a_script_written_apps_body_is_its_intent(self) -> None:
        release = {
            "login": "melodic-release[bot]",
            "id": 337859524,
            "type": "Bot",
        }
        claude = {"login": "claude[bot]", "id": 209825114, "type": "Bot"}
        cursoragent = {"login": "cursoragent", "id": 199161495, "type": "User"}
        ids = (OWNER_ID, release["id"], claude["id"], cursoragent["id"])
        for author, reason in (
            (release, None),
            (claude, "linked-issues:0"),
            (cursoragent, "linked-issues:0"),
        ):
            with self.subTest(author=author["login"]):
                gh = self.fake_lane(author=user(author["login"]), closing=[])
                gh.rest[self.COMMIT] = {
                    "sha": HEAD,
                    "commit": {"committer": {"date": IDLE}},
                }
                self.idle_activity(gh)
                result = self.eligibility(
                    owner_pr(user=author),
                    adoption_owner_ids=ids,
                    spec_from_body_ids=(OWNER_ID, release["id"]),
                )
                self.assertEqual(result.reason, reason)
                self.assertEqual(result.body_is_intent, reason is None)
        self.fake_lane(author=user(OWNER_LOGIN), closing=[])
        self.assertIsNone(policy.recheck_lane_issue(REPO, 7, issue=None))

    def test_spec_from_body_apps_reads_the_setting(self) -> None:
        for text, expected in (
            (PIPELINE, ()),
            (PIPELINE + "adoption:\n  spec-from-body-apps: [5, 77]\n", (5, 77)),
            (PIPELINE + "adoption:\n  spec-from-body-apps: [5, x]\n", ()),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.spec_from_body_apps, expected)

    def test_self_merging_apps_reads_the_setting(self) -> None:
        for text, expected in (
            (PIPELINE, ()),
            (PIPELINE + "adoption:\n  self-merging-apps: [5, 77]\n", (5, 77)),
            (PIPELINE + "adoption:\n  self-merging-apps: [5, x]\n", ()),
        ):
            with self.subTest(text=text):
                config_fake(self, text)
                config = policy.read_config_at(REPO, SHA)
                self.assertEqual(config.self_merging_apps, expected)

    def test_a_fresh_owner_pr_is_not_adopted(self) -> None:
        self.owner_fake(committed=FRESH)
        result = self.eligibility(owner_pr())
        self.assertFalse(result.eligible)
        self.assertEqual(result.reason, "not-adopted:head-fresh")
        self.assertIsNone(result.adoption)

    def test_a_fresh_owner_pr_queued_by_the_lane_stays_adopted(self) -> None:
        self.owner_fake()
        pr = owner_pr(created_at=FRESH)
        result = self.eligibility(pr, queued_at_head=lambda: True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, "idle-owner:24h")
        result = self.eligibility(pr, queued_at_head=lambda: False)
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_fresh_owner_pr_the_lane_toggled_stays_adopted(self) -> None:
        self.owner_fake()
        pr = owner_pr(created_at=FRESH)
        result = self.eligibility(pr, toggled_at_head=lambda: True)
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, "idle-owner:24h")
        result = self.eligibility(pr, toggled_at_head=lambda: False)
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    OWNER: ClassVar[dict[str, Any]] = {
        "login": OWNER_LOGIN,
        "id": OWNER_ID,
        "type": "User",
    }

    STRANGER: ClassVar[dict[str, Any]] = {"login": "stranger", "id": 99, "type": "User"}

    LANE: ClassVar[dict[str, Any]] = {
        "login": "agent-lanes[bot]",
        "id": 2,
        "type": "Bot",
    }

    @staticmethod
    def commented(who: Any, at: str, edited: str | None = None) -> dict[str, Any]:
        """A REST timeline `commented` event."""
        return {
            "event": "commented",
            "actor": who,
            "user": who,
            "created_at": at,
            "updated_at": edited or at,
        }

    def activity(self, *timeline: Any, ids: Any = (OWNER_ID,), **pr: Any) -> Any:
        return policy._time(
            policy.trusted_activity(owner_pr(**pr), list(timeline), ids)
        )

    def test_hourly_untrusted_comments_leave_an_owner_pr_idle(self) -> None:
        hourly = [
            self.commented(self.STRANGER, (ADOPT_NOW - timedelta(hours=h)).isoformat())
            for h in range(1, 49)
        ]
        pin = self.commented(self.LANE, NOW_ISH)
        pin["body"] = babysit_postmerge.pin_comment(HEAD)
        self.owner_fake(timeline=[*hourly, pin])
        result = self.eligibility(owner_pr(updated_at=NOW_ISH))
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.adoption, "idle-owner:24h")

    def test_a_trusted_actors_fresh_activity_is_not_adopted(self) -> None:
        claude = {"login": "claude[bot]", "id": 209825114, "type": "Bot"}
        for event, ids in (
            (self.commented(self.OWNER, FRESH), (OWNER_ID,)),
            (self.commented(self.OWNER, IDLE, edited=FRESH), (OWNER_ID,)),
            (
                {"event": "reviewed", "user": claude, "submitted_at": FRESH},
                (OWNER_ID, claude["id"]),
            ),
            (
                {"event": "labeled", "actor": self.OWNER, "created_at": FRESH},
                (OWNER_ID,),
            ),
        ):
            with self.subTest(event=event["event"]):
                self.owner_fake(timeline=[event])
                result = self.eligibility(owner_pr(), adoption_owner_ids=ids)
                self.assertEqual(result.reason, "not-adopted:updated-fresh")

    BLOCKERS = ("OWNER", "MEMBER", "COLLABORATOR")

    DRIVE_BY = ("NONE", "CONTRIBUTOR", "FIRST_TIME_CONTRIBUTOR", "FIRST_TIMER", None)

    @staticmethod
    def tag(association: str | None) -> dict[str, Any]:
        return {} if association is None else {"author_association": association}

    def holds(self, association: str | None) -> list[dict[str, Any]]:
        """A stranger's changes-requested review, written with `association`."""
        return [
            {
                "event": "reviewed",
                "user": self.STRANGER,
                "state": "changes_requested",
                "body": "",
                "submitted_at": FRESH,
                **self.tag(association),
            }
        ]

    def hold_phrases(self, association: str | None) -> list[dict[str, Any]]:
        """A stranger's hold-phrase comment, review and inline comment, each
        written with `association`."""
        tag = self.tag(association)
        events: list[dict[str, Any]] = []
        for body in ("do not merge, this leaks X", "Don't merge yet", "Hold: see #1"):
            comment = {**self.commented(self.STRANGER, FRESH), "body": body, **tag}
            thread = {
                "event": "line-commented",
                "comments": [
                    {"user": self.STRANGER, "created_at": FRESH, "body": body, **tag}
                ],
            }
            events += [comment, {**comment, "event": "reviewed"}, thread]
        return events

    def test_a_members_untrusted_hold_is_not_adopted(self) -> None:
        for association in self.BLOCKERS:
            for event in self.holds(association):
                with self.subTest(association=association, event=event):
                    self.owner_fake(timeline=[event])
                    result = self.eligibility(owner_pr())
                    self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_members_hold_phrase_leaves_an_owner_pr_idle(self) -> None:
        for association in self.BLOCKERS:
            for event in self.hold_phrases(association):
                with self.subTest(association=association, event=event):
                    self.owner_fake(timeline=[event])
                    result = self.eligibility(owner_pr())
                    self.assertTrue(result.eligible, result.reason)
                    self.assertEqual(result.adoption, "idle-owner:24h")
                    labeled = owner_pr(labels=[{"name": "do-not-merge"}])
                    self.assertEqual(
                        self.eligibility(labeled).reason,
                        "not-adopted:hold-label:do-not-merge",
                    )

    def test_a_drive_by_accounts_hold_leaves_an_owner_pr_idle(self) -> None:
        for association in self.DRIVE_BY:
            for event in [*self.holds(association), *self.hold_phrases(association)]:
                with self.subTest(association=association, event=event):
                    self.owner_fake(timeline=[event])
                    result = self.eligibility(owner_pr())
                    self.assertTrue(result.eligible, result.reason)
                    self.assertEqual(result.adoption, "idle-owner:24h")

    def test_other_untrusted_activity_leaves_an_owner_pr_idle(self) -> None:
        comment = self.commented(self.STRANGER, FRESH)
        comment["body"] = "Looks fine; the do-not-merge label is gone."
        comment["author_association"] = "MEMBER"
        bot = {"login": "github-actions[bot]", "id": 41898282, "type": "Bot"}
        quoted = self.commented(bot, FRESH)
        quoted["body"] = 'a collaborator comments "do not merge, this leaks X"'
        quoted["author_association"] = "COLLABORATOR"
        for event in (
            comment,
            quoted,
            {
                "event": "reviewed",
                "user": self.STRANGER,
                "state": "commented",
                "body": "a nit",
                "submitted_at": FRESH,
                "author_association": "MEMBER",
            },
            {
                "event": "reviewed",
                "user": self.STRANGER,
                "state": "approved",
                "body": "",
                "submitted_at": FRESH,
                "author_association": "MEMBER",
            },
            {"event": "labeled", "actor": self.STRANGER, "created_at": FRESH},
        ):
            with self.subTest(event=event["event"], body=event.get("body")):
                self.owner_fake(timeline=[event])
                result = self.eligibility(owner_pr())
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.adoption, "idle-owner:24h")

    def test_an_unreadable_timeline_or_actor_is_not_idle(self) -> None:
        for timeline in (
            502,
            [self.commented(None, IDLE)],
            [self.commented({"login": OWNER_LOGIN, "type": "User"}, IDLE)],
            [{"event": "commented", "actor": self.OWNER}],
            [{"event": "labeled", "actor": self.OWNER, "created_at": "yesterday"}],
        ):
            with self.subTest(timeline=timeline):
                self.owner_fake(timeline=timeline)
                result = self.eligibility(owner_pr())
                self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_a_fresh_push_of_an_old_commit_is_not_adopted(self) -> None:
        self.owner_fake(pushed=FRESH)
        result = self.eligibility(owner_pr())
        self.assertEqual(result.reason, "not-adopted:updated-fresh")
        self.owner_fake().rest[self.SUITES] = 502
        result = self.eligibility(owner_pr())
        self.assertEqual(result.reason, "not-adopted:updated-fresh")

    def test_trusted_activity_reads_each_events_actor_and_time(self) -> None:
        idle, fresh = policy._time(IDLE), policy._time(FRESH)
        thread = {
            "event": "line-commented",
            "comments": [{"user": self.OWNER, "created_at": IDLE, "updated_at": FRESH}],
        }
        stranger_thread = {
            "event": "line-commented",
            "comments": [{"user": self.STRANGER, "created_at": FRESH}],
        }
        mention = {"event": "mentioned", "actor": self.OWNER, "created_at": FRESH}
        commit = {"event": "committed", "committer": {"date": FRESH}}
        for label, args, kwargs, expected in (
            ("opening", (), {"created_at": FRESH}, fresh),
            ("no activity", (), {}, idle),
            ("inline thread", (thread,), {}, fresh),
            ("stranger's inline thread", (stranger_thread,), {}, idle),
            ("mention", (mention,), {}, idle),
            ("commit", (commit,), {}, idle),
            ("stranger", (self.commented(self.STRANGER, FRESH),), {}, idle),
            ("owner", (self.commented(self.OWNER, FRESH),), {}, fresh),
        ):
            with self.subTest(label):
                self.assertEqual(self.activity(*args, **kwargs), expected)
        with self.assertRaises(policy.PolicyReadError):
            self.activity(created_at=None)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
