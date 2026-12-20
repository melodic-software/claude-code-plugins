# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Shared post-merge answer reuse, stale refresh, and run-evidence retention tests."""

from __future__ import annotations

import contextlib
import dataclasses
import pathlib
import sys
import tempfile
import unittest
from datetime import UTC, datetime, timedelta
from typing import Any
from unittest import mock
from urllib.parse import unquote

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
import babysit_merge_policy_config_read as policy_config_read  # noqa: E402
import babysit_merge_policy_demotion as policy_demotion  # noqa: E402
import babysit_merge_policy_history as policy_history  # noqa: E402
import babysit_merge_policy_lane as policy_lane  # noqa: E402
import babysit_merge_policy_queue as policy_queue  # noqa: E402
import babysit_merge_policy_shared as policy_shared  # noqa: E402
import babysit_postmerge  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    CONFIG_SHA,
    DEMOTION_BODY,
    ENABLED_AT,
    IDENTITY,
    LANE_PIPELINE,
    MAIN_SHA,
    OPERATOR,
    REPO,
    SHA,
    SOURCE_CONTROL,
    TEAM_YAML,
    GhFake,
    bot,
    file_payload,
    gate,
    merge_pages,
    merged,
    user,
)

NEWEST_CONFIG = (
    f"repos/{REPO}/commits?sha={SHA}"
    "&path=docs%2Fconventions%2Fpr-pipeline.yaml&per_page=1"
)


def lane_gate(verified: bool, failed: bool = False) -> policy.PostMergeGate:
    return babysit_postmerge.gate_from_report(
        {
            "ok": not failed,
            "readable": True,
            "autoMerges": [{"number": 8040, "verified": verified}],
            "failures": [{"signal": "full-run", "number": 8040}] if failed else [],
        }
    )


class _SharedPostMergeMixin(fixtures.LaneAssessMixin):
    def bound(self) -> GhFake:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": MAIN_SHA}}
        for sha in (MAIN_SHA, "f" * 40):
            gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={sha}"] = (
                file_payload(LANE_PIPELINE)
            )
            gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={sha}"] = file_payload(
                SOURCE_CONTROL
            )
        gh.rest[NEWEST_CONFIG] = [{"sha": CONFIG_SHA}]
        self.computed_at = datetime.now(UTC)
        gh.rest[self.issues_since()] = []
        return gh

    def issues_since(self) -> str:
        """The demotion re-read: issues updated since the answer, to the
        second GitHub's `since` takes, less the clock margin."""
        since = (self.computed_at - policy.SINCE_CLOCK_MARGIN).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        )
        return f"repos/{REPO}/issues?state=all&since={since}&per_page=100"

    def shared(self, gate_: policy.PostMergeGate, **overrides: Any) -> Any:
        fields: dict[str, Any] = {
            "main_sha": MAIN_SHA,
            "config_sha": CONFIG_SHA,
            "identity": IDENTITY,
            "self_logins": frozenset(),
            "lane_merges_only": True,
            "computed_at": self.computed_at,
            "demotion": policy.Demotion(False, None, ()),
            "floor": datetime.fromisoformat(ENABLED_AT),
            "gate": gate_,
        }
        return policy.SharedPostMerge(**{**fields, **overrides})

    def flight(self) -> mock.Mock:
        patcher = mock.patch.object(
            policy_queue, "in_flight", return_value=policy.InFlight(True, None)
        )
        self.addCleanup(patcher.stop)
        flight = patcher.start()
        lane = mock.patch.object(
            policy_lane,
            "lane_eligibility",
            return_value=policy.Eligibility(True, None, "C2"),
        )
        lane.start()
        self.addCleanup(lane.stop)
        return flight

    def decided(self, result: policy.UnattendedPolicy) -> tuple[Any, ...]:
        details = {
            k: v for k, v in (result.details or {}).items() if k != "postMergeShared"
        }
        if isinstance(details.get("inFlight"), dict):
            details["inFlight"] = {
                k: v for k, v in details["inFlight"].items() if k != "capSource"
            }
        return result.reason, result.enabled, result.promoted, details

    def moved(self, merges: Any) -> GhFake:
        """Bound, but the default branch moved to a head that merged
        `merges` (a PolicyRecentMerges answer) since the floor."""
        gh = self.bound()
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": "f" * 40}}
        gh.graphql["PolicyRecentMerges"] = merges
        return gh


class SharedPostMergeAnswer(_SharedPostMergeMixin, unittest.TestCase):
    """`assess(shared=...)`: the pr-merge run's one demotion, floor and
    post-merge answer stands in for each candidate's own reads only while it
    is bound to the default branch head, the base's pipeline-config commit,
    the identity, self logins and lane, and is fresh. The expected decisions
    are the fresh path's own (a pin of the reads it replaces)."""

    def test_a_bound_answer_decides_as_the_fresh_reads_do(self) -> None:
        verified = lambda _merge: True  # noqa: E731
        for answer in (gate("failure:canary#7708"), gate(verified=verified)):
            with self.subTest(refusal=answer.refusal):
                self.bound()
                self.flight()
                fresh = self.lane_assess(
                    post_merge=lambda _floor, _who, ans=answer: ans
                )
                self.bound()
                flight = self.flight()
                never = mock.Mock(side_effect=AssertionError("read fresh"))
                with (
                    mock.patch.object(policy_demotion, "read_demotion", never),
                    mock.patch.object(policy_history, "enabled_since", never),
                ):
                    reused = self.lane_assess(
                        post_merge=never, shared=self.shared(answer)
                    )
                self.assertEqual(self.decided(reused), self.decided(fresh))
                self.assertEqual(reused.details["postMergeShared"], "used")
                if answer.refusal is None:
                    self.assertIs(flight.call_args.kwargs["verified"], verified)

    def test_a_moved_head_with_no_new_lane_merge_decides_as_the_fresh_reads_do(
        self,
    ) -> None:
        counted = policy.PostMergeGate(
            None, {"ok": True, "autoMerges": [{"number": 7}]}, lambda _m: True
        )
        merges = merge_pages(
            [
                [
                    merged(9, user(OPERATOR), user(OPERATOR)),
                    merged(8, bot("release"), bot("release")),
                    merged(7, bot("agent-lanes"), None),
                ]
            ]
        )
        self.moved(merges)
        self.flight()
        fresh = self.lane_assess(post_merge=lambda _floor, _who: counted)
        gh = self.moved(merges)
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": "f" * 40}}
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        with mock.patch.object(policy_demotion, "read_demotion", never):
            reused = self.lane_assess(post_merge=never, shared=self.shared(counted))
        self.assertEqual(reused.details["postMergeShared"], "used")
        self.assertEqual(self.decided(reused), self.decided(fresh))
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = 502
        with self.assertRaises(policy.PolicyReadError):
            self.lane_assess(post_merge=never, shared=self.shared(counted))

    def test_a_base_behind_with_the_same_floor_decides_as_the_fresh_reads_do(
        self,
    ) -> None:
        answer = gate("failure:canary#7708")
        self.bound().rest[NEWEST_CONFIG] = [{"sha": "f" * 40}]
        self.flight()
        fresh = self.lane_assess(post_merge=lambda _floor, _who, ans=answer: ans)
        self.bound().rest[NEWEST_CONFIG] = [{"sha": "f" * 40}]
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        with mock.patch.object(policy_demotion, "read_demotion", never):
            reused = self.lane_assess(post_merge=never, shared=self.shared(answer))
        self.assertEqual(reused.details["postMergeShared"], "used")
        self.assertEqual(self.decided(reused), self.decided(fresh))

    def test_a_demotion_record_filed_since_the_answer_is_not_missed(self) -> None:
        record = {
            "number": 90,
            "user": {"login": "github-actions[bot]"},
            "body": DEMOTION_BODY,
            "state": "open",
        }
        known = {"number": 12, "user": {"login": OPERATOR}, "state": "closed"}
        full = [
            {"number": 1000 + n, "user": {"login": OPERATOR}, "state": "open"}
            for n in range(100)
        ]
        for issues, records in (
            ([record], ()),
            ([known], (12,)),
            (502, ()),
            (full, ()),
        ):
            with self.subTest(issues=issues):
                gh = self.bound()
                gh.rest[self.issues_since()] = issues
                self.flight()
                reads = mock.Mock(wraps=policy.read_demotion)
                seen: list[Any] = []
                with mock.patch.object(policy_demotion, "read_demotion", reads):
                    result = self.lane_assess(
                        post_merge=lambda floor, _who, s=seen: (
                            s.append(floor) or gate()
                        ),
                        shared=self.shared(
                            gate("failure:canary#1"),
                            demotion=policy.Demotion(False, None, records),
                        ),
                    )
                self.assertEqual(
                    result.details["postMergeShared"], "unused:demotion-changed"
                )
                reads.assert_called_once()
                self.assertEqual(seen, [datetime.fromisoformat(ENABLED_AT)])

    def test_demotion_changed_is_reported_only_when_nothing_else_refuses(
        self,
    ) -> None:
        gh = self.moved(merge_pages([[merged(7, bot("agent-lanes"), None)]]))
        gh.rest[self.issues_since()] = [
            {"number": 12, "user": {"login": OPERATOR}, "state": "closed"}
        ]
        self.flight()
        result = self.lane_assess(
            post_merge=lambda _floor, _who: gate(),
            shared=self.shared(gate(), demotion=policy.Demotion(False, None, (12,))),
        )
        self.assertEqual(result.details["postMergeShared"], "unused:new-merge:#7")

    def test_an_unrelated_issue_or_a_pull_request_leaves_the_answer_bound(
        self,
    ) -> None:
        gh = self.bound()
        gh.rest[self.issues_since()] = [
            {"number": 91, "user": {"login": OPERATOR}, "state": "open"},
            {"number": 92, "user": {"login": IDENTITY}, "pull_request": {}},
        ]
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        result = self.lane_assess(post_merge=never, shared=self.shared(gate()))
        self.assertEqual(result.details["postMergeShared"], "used")

    def test_a_fresh_filer_issue_without_the_marker_leaves_the_answer_bound(
        self,
    ) -> None:
        gh = self.bound()
        gh.rest[self.issues_since()] = [
            {
                "number": 93,
                "user": {"login": "github-actions[bot]"},
                "body": "Scheduled report",
                "state": "open",
                "created_at": "2026-10-24T07:00:33Z",
                "updated_at": "2026-10-24T07:00:33Z",
            }
        ]
        self.flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        with mock.patch.object(policy_demotion, "read_demotion", never):
            result = self.lane_assess(post_merge=never, shared=self.shared(gate()))
        self.assertEqual(result.details["postMergeShared"], "used")

    def test_a_demoted_answer_needs_no_re_read(self) -> None:
        gh = self.bound()
        del gh.rest[self.issues_since()]
        self.flight()
        demoted = policy.Demotion(True, "#5 open", (5,))
        result = self.lane_assess(
            post_merge=mock.Mock(side_effect=AssertionError("read fresh")),
            shared=self.shared(gate(), demotion=demoted),
        )
        self.assertEqual(result.details["postMergeShared"], "used")

    def test_a_demoted_answer_with_a_clear_re_reads_a_changed_record(self) -> None:
        gh = self.bound()
        gh.rest[self.issues_since()] = [
            {"number": 3, "user": {"login": OPERATOR}, "state": "open"}
        ]
        self.flight()
        demoted = policy.Demotion(
            True,
            "#5 open",
            (3, 5),
            cleared_at=datetime.fromisoformat("2026-10-12T12:00:00Z"),
        )
        result = self.lane_assess(
            post_merge=lambda _floor, _who: gate(),
            shared=self.shared(gate(), demotion=demoted),
        )
        self.assertEqual(result.details["postMergeShared"], "unused:demotion-changed")

    def test_an_unbound_answer_is_not_used(self) -> None:
        late = datetime.now(UTC) - timedelta(minutes=31)
        other_floor = datetime.fromisoformat("2026-10-11T00:00:00Z")
        lane_merge = merge_pages([[merged(7, bot("agent-lanes"), None)]])
        moved = {f"repos/{REPO}/git/ref/heads/trunk": {"object": {"sha": "f" * 40}}}
        for overrides, rest, graphql, reason in (
            ({}, moved, {"PolicyRecentMerges": lane_merge}, "new-merge:#7"),
            ({}, moved, {"PolicyRecentMerges": 502}, "merged-unreadable"),
            (
                {},
                moved,
                {"PolicyRecentMerges": merge_pages([[]], endless=True)},
                "merged-history-truncated",
            ),
            (
                {"floor": other_floor},
                {NEWEST_CONFIG: [{"sha": "f" * 40}]},
                {},
                "floor-differs",
            ),
            ({}, {NEWEST_CONFIG: 404}, {}, "config-unreadable"),
            ({"identity": "other[bot]"}, {}, {}, "identity-differs"),
            ({"self_logins": frozenset({"x[bot]"})}, {}, {}, "self-logins-differ"),
            ({"lane_merges_only": False}, {}, {}, "lane-differs"),
            ({"computed_at": late}, {}, {}, "stale"),
        ):
            with self.subTest(reason=reason, rest=rest):
                gh = self.bound()
                gh.rest.update(rest)
                gh.graphql.update(graphql)
                self.flight()
                seen: list[Any] = []
                shared = self.shared(gate("failure:canary#1"), **overrides)
                result = self.lane_assess(
                    post_merge=lambda floor, _who, s=seen: s.append(floor) or gate(),
                    shared=shared,
                )
                self.assertEqual(result.details["postMergeShared"], f"unused:{reason}")
                self.assertEqual(seen, [datetime.fromisoformat(ENABLED_AT)])
                self.assertIsNone(result.reason)

    def test_without_an_answer_the_reads_run_as_before(self) -> None:
        self.readable()
        self.flight()
        seen: list[Any] = []
        result = self.lane_assess(
            post_merge=lambda floor, _who, s=seen: s.append(floor) or gate()
        )
        self.assertNotIn("postMergeShared", result.details)
        self.assertEqual(seen, [datetime.fromisoformat(ENABLED_AT)])
        self.assertIsNone(result.reason)


class _StaleRefreshMixin(_SharedPostMergeMixin):
    def judged_flight(self) -> None:
        """`in_flight` as the post-merge answer judges #8040, with the
        eligibility reader clear."""

        def judge(_repo: str, **kwargs: Any) -> policy.InFlight:
            verified = kwargs["verified"]
            if verified is not None and verified(mock.Mock(number=8040)):
                return policy.InFlight(True, None, frozenset())
            return policy.InFlight(False, "unverified-auto-merge:#8040", frozenset())

        for mod, name, kwargs in (
            (policy_queue, "in_flight", {"side_effect": judge}),
            (
                policy_lane,
                "lane_eligibility",
                {"return_value": policy.Eligibility(True, None, "C2")},
            ),
        ):
            patcher = mock.patch.object(mod, name, **kwargs)
            patcher.start()
            self.addCleanup(patcher.stop)

    def aged(self, minutes: float) -> GhFake:
        """Bound, with the answer computed `minutes` ago."""
        gh = self.bound()
        self.computed_at -= timedelta(minutes=minutes)
        gh.rest[self.issues_since()] = []
        return gh


class AStaleSharedAnswerIsRefreshed(_StaleRefreshMixin, unittest.TestCase):
    """A shared answer that still waits on a lane merge's verifying run is
    read again once `SHARED_UNVERIFIED_MAX_AGE` old, and each recompute is
    handed back (`share`) for the next candidate. A recompute decides as a
    from-scratch run at that moment does: only a passed verification clears."""

    def test_a_stale_unverified_answer_decides_as_a_from_scratch_run(self) -> None:
        for fresh, expected in (
            (lane_gate(True), None),
            (lane_gate(False), "in-flight:unverified-auto-merge:#8040"),
            (lane_gate(False, failed=True), "post-merge:failure:full-run#8040"),
        ):
            with self.subTest(expected=expected):
                self.bound()
                self.judged_flight()
                scratch = self.lane_assess(
                    post_merge=lambda _floor, _who, ans=fresh: ans
                )
                self.aged(3)
                self.judged_flight()
                seen: list[Any] = []
                shared: list[policy.SharedPostMerge] = []
                refreshed = self.lane_assess(
                    post_merge=lambda floor, _who, s=seen, ans=fresh: (
                        s.append(floor) or ans
                    ),
                    shared=self.shared(lane_gate(False)),
                    share=shared.append,
                )
                self.assertEqual(
                    refreshed.details["postMergeShared"], "unused:unverified-stale"
                )
                self.assertEqual(seen, [datetime.fromisoformat(ENABLED_AT)])
                self.assertEqual(refreshed.reason, expected)
                self.assertEqual(self.decided(refreshed), self.decided(scratch))
                self.assertEqual(len(shared), 1)

    def test_the_candidate_that_refreshed_proceeds_through_the_rest_of_the_gate(
        self,
    ) -> None:
        self.aged(3)
        self.judged_flight()
        refreshed = self.lane_assess(
            post_merge=lambda _floor, _who: lane_gate(True),
            shared=self.shared(lane_gate(False)),
            share=lambda _answer: None,
        )
        self.assertEqual(
            refreshed.details["inFlight"],
            {"clear": True, "reason": None, "cap": 1, "capSource": "default-branch"},
        )
        self.assertIsNone(refreshed.reason)
        self.assertTrue(refreshed.enabled)
        self.assertIn("eligibility", refreshed.details)

    def test_the_refreshed_in_flight_read_carries_the_configured_cap(
        self,
    ) -> None:
        self.aged(3)
        self.judged_flight()
        read = policy.read_config_at
        with mock.patch.object(
            policy_config_read,
            "read_config_at",
            side_effect=lambda *a, **k: dataclasses.replace(
                read(*a, **k), max_in_flight=5
            ),
        ):
            self.lane_assess(
                post_merge=lambda _floor, _who: lane_gate(False),
                shared=self.shared(lane_gate(False)),
                share=lambda _answer: None,
            )
        (call,) = policy_queue.in_flight.call_args_list
        self.assertEqual(call.kwargs["max_in_flight"], 5)

    def test_a_stale_answer_with_every_merge_verified_is_reused(self) -> None:
        self.aged(3)
        self.judged_flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        share = mock.Mock()
        result = self.lane_assess(
            post_merge=never, shared=self.shared(lane_gate(True)), share=share
        )
        self.assertEqual(result.details["postMergeShared"], "used")
        self.assertIsNone(result.reason)
        share.assert_not_called()

    def test_a_fresh_unverified_answer_is_reused(self) -> None:
        self.aged(1.5)
        self.judged_flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        result = self.lane_assess(
            post_merge=never, shared=self.shared(lane_gate(False)), share=mock.Mock()
        )
        self.assertEqual(result.details["postMergeShared"], "used")
        self.assertEqual(result.reason, "in-flight:unverified-auto-merge:#8040")

    def test_a_recompute_is_handed_back_bound_to_what_it_read(self) -> None:
        self.aged(3)
        self.judged_flight()
        before = datetime.now(UTC)
        fresh = lane_gate(True)
        shared: list[policy.SharedPostMerge] = []
        self.lane_assess(
            post_merge=lambda _floor, _who, ans=fresh: ans,
            shared=self.shared(lane_gate(False)),
            share=shared.append,
        )
        (answer,) = shared
        self.assertEqual(
            (answer.main_sha, answer.config_sha, answer.identity, answer.floor),
            (MAIN_SHA, CONFIG_SHA, IDENTITY, datetime.fromisoformat(ENABLED_AT)),
        )
        self.assertIs(answer.gate, fresh)
        self.assertTrue(answer.lane_merges_only)
        self.assertGreaterEqual(answer.computed_at, before)

    def test_the_next_candidate_reuses_the_written_recompute(self) -> None:
        self.aged(3)
        self.judged_flight()
        path = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path /= "post-merge.json"
        share = lambda answer: babysit_postmerge.write_shared(str(path), answer)  # noqa: E731
        first = self.lane_assess(
            post_merge=lambda _floor, _who: lane_gate(True),
            shared=self.shared(lane_gate(False)),
            share=share,
        )
        reread = babysit_postmerge.read_shared(str(path))
        assert reread is not None
        gh = self.bound()
        self.computed_at = reread.computed_at
        gh.rest[self.issues_since()] = []
        self.judged_flight()
        never = mock.Mock(side_effect=AssertionError("read fresh"))
        written = mock.Mock()
        second = self.lane_assess(post_merge=never, shared=reread, share=written)
        self.assertEqual(second.details["postMergeShared"], "used")
        self.assertEqual(self.decided(second), self.decided(first))
        written.assert_not_called()

    def test_a_failed_write_back_keeps_the_verdict(self) -> None:
        self.bound()
        self.judged_flight()
        scratch = self.lane_assess(post_merge=lambda _floor, _who: lane_gate(True))
        self.aged(3)
        self.judged_flight()
        missing = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        missing /= "gone/post-merge.json"
        refreshed = self.lane_assess(
            post_merge=lambda _floor, _who: lane_gate(True),
            shared=self.shared(lane_gate(False)),
            share=lambda answer: babysit_postmerge.write_shared(str(missing), answer),
        )
        self.assertFalse(missing.exists())
        self.assertEqual(self.decided(refreshed), self.decided(scratch))

    def test_a_new_merge_refusal_also_hands_back_its_recompute(self) -> None:
        lane_merge = merge_pages([[merged(7, bot("agent-lanes"), None)]])
        self.moved(lane_merge)
        self.judged_flight()
        shared: list[policy.SharedPostMerge] = []
        result = self.lane_assess(
            post_merge=lambda _floor, _who: lane_gate(True),
            shared=self.shared(lane_gate(True)),
            share=shared.append,
        )
        self.assertEqual(result.details["postMergeShared"], "unused:new-merge:#7")
        self.assertEqual([answer.main_sha for answer in shared], ["f" * 40])

    def test_the_binding_is_read_before_the_check(self) -> None:
        gh = self.aged(3)
        self.judged_flight()
        called: list[Any] = []

        def check(_floor: Any, _who: str) -> policy.PostMergeGate:
            called.append(datetime.now(UTC))
            gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": "e" * 40}}
            return lane_gate(True)

        shared: list[policy.SharedPostMerge] = []
        self.lane_assess(
            post_merge=check, shared=self.shared(lane_gate(False)), share=shared.append
        )
        (answer,) = shared
        self.assertEqual(answer.main_sha, MAIN_SHA)
        self.assertLessEqual(answer.computed_at, called[0])

    def test_an_answer_bound_to_another_candidate_is_not_overwritten(self) -> None:
        other_floor = datetime.fromisoformat("2026-10-11T00:00:00Z")
        for overrides, rest, reason in (
            (
                {"floor": other_floor},
                {NEWEST_CONFIG: [{"sha": "f" * 40}]},
                "floor-differs",
            ),
            ({"identity": "other[bot]"}, {}, "identity-differs"),
            ({"self_logins": frozenset({"x[bot]"})}, {}, "self-logins-differ"),
            ({"lane_merges_only": False}, {}, "lane-differs"),
        ):
            with self.subTest(reason=reason):
                self.bound().rest.update(rest)
                self.judged_flight()
                share = mock.Mock()
                result = self.lane_assess(
                    post_merge=lambda _floor, _who: lane_gate(True),
                    shared=self.shared(lane_gate(True), **overrides),
                    share=share,
                )
                self.assertEqual(result.details["postMergeShared"], f"unused:{reason}")
                share.assert_not_called()

    def test_an_unreadable_config_history_writes_nothing_back(self) -> None:
        self.bound()
        self.judged_flight()
        share = mock.Mock()
        reads = mock.Mock(side_effect=[policy.PolicyReadError("502"), CONFIG_SHA])
        with mock.patch.object(policy_shared, "newest_config_commit", reads):
            result = self.lane_assess(
                post_merge=lambda _floor, _who: lane_gate(True),
                shared=self.shared(lane_gate(True)),
                share=share,
            )
        self.assertEqual(result.details["postMergeShared"], "unused:config-unreadable")
        self.assertIsNone(result.reason)
        share.assert_not_called()

    def test_another_floor_on_a_stale_answer_leaves_the_runs_answer(self) -> None:
        other_floor = datetime.fromisoformat("2026-10-11T00:00:00Z")
        path = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path /= "post-merge.json"
        late = datetime.now(UTC) - timedelta(minutes=31)
        self.bound()
        babysit_postmerge.write_shared(
            str(path), self.shared(lane_gate(True), computed_at=late)
        )
        share = lambda answer: babysit_postmerge.write_shared(str(path), answer)  # noqa: E731

        def candidate(floor: Any, expected: str) -> None:
            """One candidate, from scratch and then on the run's file."""
            with contextlib.ExitStack() as stack:
                if floor is not None:
                    stack.enter_context(
                        mock.patch.object(
                            policy_history, "merged_since_floor", return_value=floor
                        )
                    )
                for shared in (None, babysit_postmerge.read_shared(str(path))):
                    gh = self.bound()
                    if floor is not None:
                        gh.rest[NEWEST_CONFIG] = [{"sha": "f" * 40}]
                    if shared is not None:
                        self.computed_at = shared.computed_at
                        gh.rest[self.issues_since()] = []
                    self.judged_flight()
                    result = self.lane_assess(
                        post_merge=lambda _floor, _who: lane_gate(True),
                        shared=shared,
                        share=share if shared is not None else None,
                    )
                    if shared is None:
                        scratch = result
                self.assertEqual(result.details["postMergeShared"], expected)
                self.assertEqual(self.decided(result), self.decided(scratch))

        before = path.read_bytes()
        candidate(other_floor, "unused:floor-differs")
        self.assertEqual(path.read_bytes(), before)
        candidate(None, "unused:stale")
        candidate(None, "used")

    def test_the_age_is_the_recorded_computed_at_not_the_files_mtime(self) -> None:
        path = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        path /= "post-merge.json"
        self.aged(3)
        babysit_postmerge.write_shared(str(path), self.shared(lane_gate(False)))
        reread = babysit_postmerge.read_shared(str(path))
        assert reread is not None
        self.judged_flight()
        result = self.lane_assess(
            post_merge=lambda _floor, _who: lane_gate(True),
            shared=reread,
            share=mock.Mock(),
        )
        self.assertEqual(result.details["postMergeShared"], "unused:unverified-stale")

    def test_an_unreadable_shared_answer_is_recomputed_and_handed_back(self) -> None:
        self.bound()
        self.judged_flight()
        shared: list[policy.SharedPostMerge] = []
        self.lane_assess(
            post_merge=lambda _floor, _who: lane_gate(True), share=shared.append
        )
        self.assertEqual(len(shared), 1)

    def test_an_unreadable_recompute_is_not_handed_back(self) -> None:
        self.aged(3)
        self.judged_flight()
        share = mock.Mock()
        result = self.lane_assess(
            post_merge=lambda _floor, _who: gate("unreadable"),
            shared=self.shared(lane_gate(False)),
            share=share,
        )
        self.assertEqual(result.reason, "post-merge:unreadable")
        share.assert_not_called()


class AStaleUnverifiedAnswerIsKeptOnRunEvidence(_StaleRefreshMixin, unittest.TestCase):
    """Past `SHARED_UNVERIFIED_MAX_AGE`, a passing answer with lane merge
    #8040 unverified is kept up to `SHARED_MAX_AGE` when nothing it was read
    from moved (`_moved`) and no verifying run of #8040 reached a
    conclusion since its `computedAt` (the real
    `babysit_postmerge.pending_runs_unchanged`, its listing faked at `_read`).
    The expected decisions are a recompute's: with no run concluded, the
    check answers what the kept answer says; any concluded run, failed read
    or moved input reads it again."""

    def aged(self, minutes: float) -> GhFake:
        """Bound, with the answer computed `minutes` ago and main's head
        on the answer's config commit, as `_moved` reads it."""
        gh = super().aged(minutes)
        gh.rest[NEWEST_CONFIG.replace(SHA, MAIN_SHA)] = [{"sha": CONFIG_SHA}]
        return gh

    def pending(self) -> policy.PostMergeGate:
        """The check's answer with #8040's verifying run still running, in
        the shape the check writes (`mergedAt`, `excusesExpireAt`,
        `outstandingSince`)."""
        merged = datetime.now(UTC) - timedelta(minutes=20)
        return babysit_postmerge.gate_from_report(
            {
                "ok": True,
                "readable": True,
                "autoMerges": [
                    {
                        "number": 8040,
                        "verified": False,
                        "mergedAt": merged.strftime("%Y-%m-%dT%H:%M:%SZ"),
                    }
                ],
                "failures": [],
                "excusesExpireAt": None,
                "outstandingSince": None,
            }
        )

    def run_row(self, workflow: str, status: str, updated: datetime) -> dict[str, Any]:
        return {
            "path": f".github/workflows/{workflow}",
            "status": status,
            "updated_at": updated.strftime("%Y-%m-%dT%H:%M:%SZ"),
        }

    def gate_with(
        self,
        rows: list[dict[str, Any]] | Exception,
        *,
        fresh: policy.PostMergeGate | None = None,
        minutes: float = 5,
    ) -> tuple[policy.UnattendedPolicy, list[Any], mock.Mock, list[list[str]]]:
        """The candidate's decision with the answer `minutes` old and the
        verifying-run listings answering `rows` (or raising it)."""
        self.aged(minutes)
        self.judged_flight()
        listed: list[list[str]] = []

        def read(args: list[str], _label: str) -> dict[str, Any]:
            listed.append(args)
            if isinstance(rows, Exception):
                raise rows
            return {"total_count": len(rows), "workflow_runs": rows}

        checks: list[Any] = []
        share = mock.Mock()
        with mock.patch.object(babysit_postmerge, "_read", side_effect=read):
            result = self.lane_assess(
                post_merge=lambda floor, _who: (
                    checks.append(floor) or (fresh or self.pending())
                ),
                shared=self.shared(self.pending()),
                share=share,
                runs_unchanged=lambda answer, branch: (
                    babysit_postmerge.pending_runs_unchanged(REPO, answer, branch)
                ),
            )
        return result, checks, share, listed

    def test_an_answer_no_run_concluded_since_is_kept_without_a_check(self) -> None:
        result, checks, share, listed = self.gate_with([])
        self.assertEqual(result.details["postMergeShared"], "kept:unverified-stale")
        self.assertEqual(checks, [], "no post-merge check")
        share.assert_not_called()
        self.assertEqual(result.reason, "in-flight:unverified-auto-merge:#8040")
        self.assertEqual(len(listed), 2)
        for args in listed:
            self.assertIn("branch=trunk", args[1])

    def test_a_run_still_going_or_concluded_before_the_answer_keeps_it(self) -> None:
        now = datetime.now(UTC)
        before = now - timedelta(minutes=5) - policy.SINCE_CLOCK_MARGIN
        rows = [
            self.run_row(babysit_postmerge.FULL_RUN_WORKFLOW, "in_progress", now),
            self.run_row(
                babysit_postmerge.CANARY_WORKFLOW,
                "completed",
                before - timedelta(seconds=5),
            ),
        ]
        result, checks, _, _ = self.gate_with(rows)
        self.assertEqual(result.details["postMergeShared"], "kept:unverified-stale")
        self.assertEqual(checks, [])

    def test_a_verifying_run_that_concluded_since_reads_the_answer_again(
        self,
    ) -> None:
        now = datetime.now(UTC)
        for workflow, fresh, expected in (
            (
                babysit_postmerge.FULL_RUN_WORKFLOW,
                lane_gate(False, failed=True),
                "post-merge:failure:full-run#8040",
            ),
            (
                babysit_postmerge.CANARY_WORKFLOW,
                lane_gate(False, failed=True),
                "post-merge:failure:full-run#8040",
            ),
            (babysit_postmerge.FULL_RUN_WORKFLOW, lane_gate(True), None),
        ):
            with self.subTest(workflow=workflow, expected=expected):
                result, checks, _, _ = self.gate_with(
                    [self.run_row(workflow, "completed", now - timedelta(seconds=30))],
                    fresh=fresh,
                )
                self.assertEqual(
                    result.details["postMergeShared"], "unused:unverified-stale"
                )
                self.assertEqual(len(checks), 1, "one post-merge check")
                self.assertEqual(result.reason, expected)

    def test_a_failed_or_partial_run_read_reads_the_answer_again(self) -> None:
        for rows in (
            babysit_postmerge.PostMergeReadError("runs 502"),
            RuntimeError("gh failed"),
        ):
            with self.subTest(rows=rows):
                result, checks, _, _ = self.gate_with(rows)
                self.assertEqual(
                    result.details["postMergeShared"], "unused:unverified-stale"
                )
                self.assertEqual(len(checks), 1)

    def test_a_moved_head_reads_the_answer_again(self) -> None:
        self.aged(5)
        self.judged_flight()
        checks: list[Any] = []
        with mock.patch.object(
            babysit_postmerge,
            "_read",
            return_value={"total_count": 0, "workflow_runs": []},
        ):
            result = self.lane_assess(
                post_merge=lambda floor, _who: checks.append(floor) or self.pending(),
                shared=self.shared(self.pending(), main_sha="f" * 40),
                share=mock.Mock(),
                runs_unchanged=lambda answer, branch: (
                    babysit_postmerge.pending_runs_unchanged(REPO, answer, branch)
                ),
            )
        self.assertNotEqual(result.details["postMergeShared"], "kept:unverified-stale")
        self.assertEqual(len(checks), 1)

    def test_a_rerun_in_an_older_verified_merges_window_reads_it_again(
        self,
    ) -> None:
        now = datetime.now(UTC)
        stamp = lambda t: t.strftime("%Y-%m-%dT%H:%M:%SZ")  # noqa: E731
        report = {
            "autoMerges": [
                {
                    "number": 8039,
                    "verified": True,
                    "mergedAt": stamp(now - timedelta(minutes=25)),
                },
                {
                    "number": 8040,
                    "verified": False,
                    "mergedAt": stamp(now - timedelta(minutes=10)),
                },
            ],
            "excusesExpireAt": None,
            "outstandingSince": None,
        }
        answer = mock.Mock(
            gate=mock.Mock(report=report), computed_at=now - timedelta(minutes=5)
        )
        rerun = {
            "path": f".github/workflows/{babysit_postmerge.FULL_RUN_WORKFLOW}",
            "status": "completed",
            "created_at": stamp(now - timedelta(minutes=24)),
            "updated_at": stamp(now - timedelta(seconds=30)),
        }

        def read(args: list[str], _label: str) -> dict[str, Any]:
            floor = unquote(args[1].split("created=")[1].split("&")[0])
            runs = [r for r in [rerun] if r["created_at"] >= floor[2:]]
            return {"total_count": len(runs), "workflow_runs": runs}

        with mock.patch.object(babysit_postmerge, "_read", side_effect=read):
            self.assertFalse(
                babysit_postmerge.pending_runs_unchanged(REPO, answer, "trunk", now=now)
            )

    def test_an_answer_past_the_shared_age_is_stale_with_no_run_read(self) -> None:
        minutes = policy.SHARED_MAX_AGE.total_seconds() / 60 + 1
        result, checks, _, listed = self.gate_with([], minutes=minutes)
        self.assertEqual(result.details["postMergeShared"], "unused:stale")
        self.assertEqual(listed, [])
        self.assertEqual(len(checks), 1)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
