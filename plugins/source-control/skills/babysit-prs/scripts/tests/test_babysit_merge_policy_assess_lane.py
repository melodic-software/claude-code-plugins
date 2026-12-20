# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""In-flight queue limits, credential refusal, pr-merge `assess`, and shared credential reads tests."""

from __future__ import annotations

import json
import pathlib
import sys
import tempfile
import unittest
from datetime import UTC, datetime, timedelta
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
import babysit_merge_policy_adoption as policy_adoption  # noqa: E402
import babysit_merge_policy_queue as policy_queue  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    ENABLED_AT,
    HUMANS,
    IDENTITY,
    IDENTITY_ONLY,
    LANE_PIPELINE,
    MAIN_SHA,
    OPERATOR,
    PIPELINE,
    PROMOTED,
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


def queue_fake(
    case: unittest.TestCase, entries: list[dict[str, Any]], merges: list[dict[str, Any]]
) -> GhFake:
    gh = GhFake().install(case)
    gh.graphql["PolicyMergeQueue"] = {
        "repository": {
            "mergeQueue": {"entries": {"totalCount": len(entries), "nodes": entries}}
        }
    }
    gh.graphql["PolicyRecentMerges"] = merge_pages([merges])
    return gh


FLOOR = datetime.fromisoformat("2026-01-01T00:00:00Z")


class InFlight(unittest.TestCase):
    def flight(self, verified: Any = None) -> Any:
        return policy.in_flight(
            REPO,
            agent_identity=IDENTITY,
            permission=HUMANS,
            verified=verified,
            merged_since=FLOOR,
        )

    def test_an_unset_floor_is_not_clear_and_reads_nothing(self) -> None:
        gh = queue_fake(self, [], [])
        result = policy.in_flight(REPO, agent_identity=IDENTITY, permission=HUMANS)
        self.assertEqual((result.clear, result.reason), (False, "merged-since-unset"))
        self.assertEqual(gh.calls, [])

    def test_a_page_without_a_boolean_has_next_page_is_not_clear(self) -> None:
        for info in ({"endCursor": "p0"}, {"hasNextPage": "false", "endCursor": "p0"}):
            with self.subTest(info):
                gh = queue_fake(self, [], [])
                page = {"pageInfo": info, "nodes": []}
                gh.graphql["PolicyRecentMerges"] = {
                    "repository": {"pullRequests": page}
                }
                result = self.flight()
                self.assertFalse(result.clear)
                self.assertTrue(result.reason.startswith("unreadable"), result.reason)

    def test_a_timestamp_without_an_offset_is_not_clear(self) -> None:
        gh = queue_fake(self, [], [])
        naive = merged(2, user(OPERATOR), user(OPERATOR), "2026-10-12T09:00:00")
        gh.graphql["PolicyRecentMerges"] = merge_pages([[naive]])
        result = self.flight()
        self.assertFalse(result.clear)
        self.assertTrue(result.reason.startswith("unreadable"), result.reason)

    def test_clear_with_no_identity_entry_and_only_human_merges(self) -> None:
        queue_fake(
            self,
            [{"enqueuer": user(OPERATOR), "pullRequest": {"number": 3}}],
            [merged(2, user(OPERATOR), user(OPERATOR))],
        )
        result = self.flight()
        self.assertTrue(result.clear, result.reason)

    def test_an_identity_entry_in_the_queue_is_in_flight(self) -> None:
        queue_fake(
            self, [{"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 3}}], []
        )
        self.assertEqual(self.flight().reason, "identity-entry-queued:#3")

    def capped(self, cap: int | None, queued: int, unverified: int) -> Any:
        """In flight: `queued` identity entries and `unverified` lane merges,
        under `max_in_flight=cap` (None: the default)."""
        queue_fake(
            self,
            [
                {"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 10 + i}}
                for i in range(queued)
            ],
            [merged(20 + i, bot("agent-lanes"), None) for i in range(unverified)],
        )
        cap_kwargs = {} if cap is None else {"max_in_flight": cap}
        return policy.in_flight(
            REPO,
            agent_identity=IDENTITY,
            permission=HUMANS,
            merged_since=FLOOR,
            lane_merges_only=True,
            **cap_kwargs,
        )

    def test_a_cap_of_five_admits_four_in_flight_and_refuses_five(self) -> None:
        admitted = self.capped(5, 2, 2)
        self.assertEqual((admitted.clear, admitted.reason), (True, None))
        self.assertEqual(admitted.unverified, 2)
        self.assertEqual(admitted.count, 4)
        self.assertEqual(self.capped(5, 3, 2).reason, "unverified-auto-merge:#21")
        self.assertEqual(self.capped(5, 5, 0).reason, "identity-entry-queued:#14")

    def test_the_default_cap_refuses_one_in_flight_as_before(self) -> None:
        for cap in (None, 1):
            with self.subTest(cap=cap):
                self.assertEqual(
                    self.capped(cap, 1, 1).reason, "identity-entry-queued:#10"
                )
                self.assertEqual(
                    self.capped(cap, 0, 1).reason, "unverified-auto-merge:#20"
                )
                self.assertTrue(self.capped(cap, 0, 0).clear)

    def test_an_unknown_enqueuer_refuses_under_any_cap(self) -> None:
        queue_fake(
            self,
            [
                {"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 3}},
                {"enqueuer": None, "pullRequest": {"number": 4}},
            ],
            [],
        )
        result = policy.in_flight(
            REPO,
            agent_identity=IDENTITY,
            permission=HUMANS,
            merged_since=FLOOR,
            max_in_flight=5,
        )
        self.assertEqual(result.reason, "entry-enqueuer-unknown:#4")

    def test_the_queue_read_names_every_entry_or_none(self) -> None:
        queue_fake(
            self,
            [
                {"enqueuer": user(OPERATOR), "pullRequest": {"number": 3}},
                {"enqueuer": bot("agent-lanes"), "pullRequest": {"number": 4}},
            ],
            [],
        )
        result = self.flight()
        self.assertEqual(result.reason, "identity-entry-queued:#4")
        self.assertEqual(result.queued, frozenset({3, 4}))
        queue_fake(self, [{"enqueuer": user(OPERATOR), "pullRequest": {}}], [])
        self.assertIsNone(self.flight().queued)

    def test_a_non_human_enqueue_is_an_auto_merge_that_must_be_verified(self) -> None:
        for name, actor, enqueuer in (
            ("app actor, null enqueuer", bot("agent-lanes"), None),
            ("human actor, null enqueuer", user(OPERATOR), None),
            ("other bot", bot("github-actions"), None),
        ):
            with self.subTest(name):
                queue_fake(self, [], [merged(2, actor, enqueuer)])
                self.assertEqual(self.flight().reason, "unverified-auto-merge:#2")
                self.assertTrue(self.flight(verified=lambda m: m.number == 2).clear)

    def test_a_queue_bypassing_merge_counts_by_merged_by(self) -> None:
        bypass = merged(2, None, None)
        bypass["timelineItems"] = {"nodes": []}
        for merged_by, reason in (
            (user(OPERATOR), None),
            (None, "unverified-auto-merge:#2"),
            (bot("agent-lanes"), "unverified-auto-merge:#2"),
        ):
            with self.subTest(merged_by=merged_by):
                queue_fake(self, [], [{**bypass, "mergedBy": merged_by}])
                self.assertEqual(self.flight().reason, reason)

    def test_an_auto_merge_past_the_first_page_is_found(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        gh.graphql["PolicyRecentMerges"] = merge_pages(
            [[human], [merged(1, bot("agent-lanes"), None, "2026-10-01T09:00:00Z")]]
        )
        self.assertEqual(self.flight().reason, "unverified-auto-merge:#1")

    def test_a_history_longer_than_the_read_bound_is_not_clear(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human]], endless=True)
        self.assertEqual(self.flight().reason, "merged-history-truncated")

    def test_an_unreadable_queue_or_truncated_history_refuses_under_a_cap_of_five(
        self,
    ) -> None:
        def capped_flight() -> Any:
            return policy.in_flight(
                REPO,
                agent_identity=IDENTITY,
                permission=HUMANS,
                merged_since=FLOOR,
                max_in_flight=5,
            )

        gh = queue_fake(self, [], [])
        gh.graphql["PolicyMergeQueue"] = {
            "repository": {"mergeQueue": {"entries": {"totalCount": 2, "nodes": []}}}
        }
        self.assertEqual(capped_flight().reason, "merge-queue-unreadable")
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human]], endless=True)
        self.assertEqual(capped_flight().reason, "merged-history-truncated")

    def test_the_read_stops_at_the_merged_since_floor(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        older = merged(1, bot("agent-lanes"), None, "2026-09-01T09:00:00Z")
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human], [older]], endless=True)
        floor = datetime.fromisoformat("2026-10-01T00:00:00Z")
        result = policy.in_flight(
            REPO, agent_identity=IDENTITY, permission=HUMANS, merged_since=floor
        )
        self.assertTrue(result.clear, result.reason)
        reads = [c for c in gh.calls if any("PolicyRecentMerges" in a for a in c)]
        self.assertEqual(len(reads), 3)

    def test_a_gate_floor_past_a_long_verified_history_reads_clear(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        older = merged(1, bot("agent-lanes"), None, "2026-09-01T09:00:00Z")
        gh.graphql["PolicyRecentMerges"] = merge_pages([[human], [older]], endless=True)
        policy_floor = datetime.fromisoformat("2026-08-01T00:00:00Z")
        anchor = datetime.fromisoformat("2026-10-01T00:00:00Z")
        gate = policy.PostMergeGate(None, {}, lambda _merge: True, anchor)
        for floor, reason in (
            (policy_floor, "merged-history-truncated"),
            (gate.floor_from(policy_floor), None),
        ):
            with self.subTest(floor=floor):
                result = policy.in_flight(
                    REPO,
                    agent_identity=IDENTITY,
                    permission=HUMANS,
                    merged_since=floor,
                    lane_merges_only=True,
                )
                self.assertEqual(result.reason, reason)
        self.assertEqual(gate.floor_from(anchor + timedelta(days=1)).day, 2)

    def test_a_merge_that_jumped_to_page_one_mid_read_is_counted(self) -> None:
        gh = queue_fake(self, [], [])
        human = merged(2, user(OPERATOR), user(OPERATOR))
        jumped = merged(1, bot("agent-lanes"), None, "2026-10-01T09:00:00Z")
        older = merged(0, user(OPERATOR), user(OPERATOR), "2025-12-01T09:00:00Z")
        reads: list[str] = []

        def answer(variables: dict[str, str]) -> dict[str, Any]:
            first = "c" not in variables
            reads.append(variables.get("c", "first"))
            if first and len(reads) > 1:
                nodes, more = [jumped, human], True
            elif first:
                nodes, more = [human], True
            else:
                nodes, more = [older], False
            info = {"hasNextPage": more, "endCursor": "p0"}
            return {"repository": {"pullRequests": {"pageInfo": info, "nodes": nodes}}}

        gh.graphql["PolicyRecentMerges"] = answer
        result = self.flight()
        self.assertFalse(result.clear)
        self.assertEqual(result.reason, "unverified-auto-merge:#1")

    def test_a_merge_before_the_floor_updated_after_it_is_not_judged(self) -> None:
        old = merged(2, bot("agent-lanes"), None, "2025-12-01T09:00:00Z")
        old["updatedAt"] = "2026-10-12T09:00:00Z"
        queue_fake(self, [], [old])
        result = self.flight()
        self.assertTrue(result.clear, result.reason)

    def test_an_unreadable_queue_is_not_clear(self) -> None:
        gh = queue_fake(self, [], [])
        gh.graphql["PolicyMergeQueue"] = 502
        self.assertFalse(self.flight().clear)

    def test_an_unconfigured_identity_is_not_clear(self) -> None:
        queue_fake(self, [], [])
        self.assertFalse(
            policy.in_flight(REPO, agent_identity=None, permission=HUMANS).clear
        )


class CredentialRefusal(unittest.TestCase):
    """The `gh auth status` chokepoint (plan Phase 13): any account other than
    the identity refuses, every run."""

    def refusal(self, hosts: Any) -> str | None:
        gh = GhFake().install(self)
        gh.rest["status"] = hosts
        return policy.credential_refusal(IDENTITY)

    def test_the_identity_alone_passes(self) -> None:
        self.assertIsNone(self.refusal(IDENTITY_ONLY))

    def test_an_app_token_with_no_login_passes_as_the_active_entry(self) -> None:
        entry = {"login": "", "active": True, "host": "github.com"}
        self.assertIsNone(self.refusal({"hosts": {"github.com": [entry]}}))

    def test_a_second_account_on_any_host_refuses(self) -> None:
        second = {"login": OPERATOR, "active": True, "host": "ghe.example.com"}
        hosts = {**IDENTITY_ONLY["hosts"], "ghe.example.com": [second]}
        self.assertEqual(self.refusal({"hosts": hosts}), "other-account-listed")

    def test_the_operator_active_refuses(self) -> None:
        entry = {"login": OPERATOR, "active": True, "host": "github.com"}
        self.assertEqual(
            self.refusal({"hosts": {"github.com": [entry]}}), "other-account-listed"
        )

    def test_an_inactive_entry_with_no_login_refuses(self) -> None:
        unknown = {"login": "", "active": False, "host": "github.com"}
        hosts = {"github.com": [IDENTITY_ONLY["hosts"]["github.com"][0], unknown]}
        self.assertEqual(self.refusal({"hosts": hosts}), "unknown-account-listed")

    def test_no_entry_or_an_unreadable_status_refuses(self) -> None:
        self.assertEqual(self.refusal({"hosts": {}}), "credentials-unreadable")
        self.assertEqual(self.refusal(1), "credentials-unreadable")


class LaneAssess(fixtures.LaneAssessMixin, unittest.TestCase):
    """`assess(authority="pr-merge")`: the lane's own authority, floor,
    eligibility, and no local promotion read (D16)."""

    def test_adoption_settings_reach_the_lane_and_the_report(self) -> None:
        gh = self.unreadable_variables()
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            LANE_PIPELINE + "adoption:\n  idle-hours: 48\n"
        )
        policy._TRUSTED_IDS.clear()
        gh.rest[f"repos/{REPO}/contents/{policy.TRUSTED_ACTORS_PATH}?ref={SHA}"] = (
            file_payload(
                json.dumps(
                    {
                        "version": 1,
                        "actors": [
                            {"id": 5, "login": "a", "kind": "human"},
                            {"id": 77, "login": "b[bot]", "kind": "bot"},
                            {"id": 9, "login": IDENTITY, "kind": "bot"},
                            {"id": 49699333, "login": "dependabot[bot]", "kind": "bot"},
                        ],
                    }
                )
            )
        )
        lane = self.lane_clear()
        lane.return_value = policy.Eligibility(
            True, None, "C2", 41, adoption="idle-owner:24h"
        )
        result = self.lane_assess(
            post_merge=lambda _floor, _who: gate(), human_gated="awaiting-owner"
        )
        self.assertIsNone(result.reason)
        kwargs = lane.call_args.kwargs
        self.assertEqual(kwargs["human_gated"], "awaiting-owner")
        with mock.patch.object(
            policy_adoption, "lane_queued_at_head", return_value=True
        ) as queued:
            self.assertTrue(kwargs["queued_at_head"]())
        queued.assert_called_once_with(REPO, 1, "trunk", IDENTITY, "e" * 40)
        with mock.patch.object(
            policy_adoption, "lane_toggled_at_head", return_value=True
        ) as toggled:
            self.assertTrue(kwargs["toggled_at_head"]())
        toggled.assert_called_once_with(REPO, 1, IDENTITY, "e" * 40, "PR_1")
        self.assertEqual(kwargs["adoption_idle_hours"], 48)
        self.assertEqual(kwargs["adoption_owner_ids"], (5, 77))
        self.assertEqual(kwargs["spec_from_body_ids"], (5,))
        self.assertEqual(kwargs["adoption_human_ids"], (5,))
        with mock.patch.object(
            policy_adoption, "ejected_enqueue", return_value=None
        ) as read:
            self.assertIsNone(kwargs["ejected_enqueue"]())
        read.assert_called_once_with(REPO, 1)
        self.assertEqual(result.details["eligibility"]["adoption"], "idle-owner:24h")

    def test_an_empty_workflow_cap_allows_the_configured_rung(self) -> None:
        gh = self.unreadable_variables()
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertIsNone(result.reason)
        self.assertEqual(result.report()["rung"], "C2")
        self.assertEqual(
            result.report()["rungCap"], {"value": None, "reason": "no-cap"}
        )
        self.assertFalse(any("actions/" in " ".join(c) for c in gh.calls))

    def test_a_workflow_cap_below_the_rung_refuses(self) -> None:
        for cap in ("off", None, "C9", " C2"):
            with self.subTest(cap=cap):
                self.unreadable_variables()
                self.lane_clear()
                result = self.lane_assess(
                    post_merge=lambda _floor, _who: gate(), lane_rung_cap=cap
                )
                self.assertEqual(result.reason, "rung-off:rungCap")

    def test_a_workflow_cap_at_the_rung_allows_it(self) -> None:
        self.unreadable_variables()
        self.lane_clear()
        result = self.lane_assess(
            post_merge=lambda _floor, _who: gate(), lane_rung_cap="C3"
        )
        self.assertIsNone(result.reason)

    def test_local_babysit_reads_the_cap_from_the_variables(self) -> None:
        gh = fixtures.AssessMixin.readable(self)
        gh.rest[f"repos/{REPO}/actions/variables/CLAUDE_LANES_MERGE_RUNG_CAP"] = {
            "value": "off"
        }
        self.all_clear()
        result = self.assess(
            post_merge=lambda _floor, _who: gate(),
            promotion=lambda _s: PROMOTED,
            lane_rung_cap="",
        )
        self.assertEqual(result.reason, "rung-off:rungCap")

    def test_the_lane_takes_the_kill_switch_from_the_workflow(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/actions/variables?per_page=1"] = 403
        gh.rest[f"repos/{REPO}/actions/organization-variables?per_page=100"] = 403
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertEqual(
            result.report()["killSwitch"], {"proceed": True, "reason": "proceed"}
        )
        self.assertFalse(str(result.reason).startswith("kill-switch:"))
        read = " ".join(" ".join(c) for c in gh.calls)
        self.assertNotIn("organization-variables", read)
        self.assertNotIn("AUTOMATION_LANES_REPO_ENABLED", read)

    def test_the_lane_refuses_without_the_workflow_kill_switch(self) -> None:
        for value, reason in (
            (None, "kill-switch:lane-value-missing"),
            ("", "kill-switch:lane-value-missing"),
            ("true", "kill-switch:lane-value-not-proceed"),
            ("Proceed", "kill-switch:lane-value-not-proceed"),
            (" proceed", "kill-switch:lane-value-not-proceed"),
        ):
            with self.subTest(value=value):
                self.readable()
                never = mock.Mock(side_effect=AssertionError("must not run"))
                result = self.lane_assess(post_merge=never, lane_kill_switch=value)
                self.assertEqual(result.reason, reason)
                self.assertIs(result.enabled, False)

    def test_local_babysit_ignores_a_passed_kill_switch_value(self) -> None:
        gh = fixtures.AssessMixin.readable(self)
        gh.rest[f"repos/{REPO}/actions/variables/AUTOMATION_LANES_REPO_ENABLED"] = {
            "value": "false"
        }
        result = self.assess(
            post_merge=mock.Mock(side_effect=AssertionError),
            lane_kill_switch="proceed",
        )
        self.assertEqual(result.reason, "kill-switch:repo-switch-not-true")

    def test_the_lane_counts_only_its_own_merges_in_flight(self) -> None:
        self.readable()
        self.lane_clear()
        self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertIs(policy_queue.in_flight.call_args.kwargs["lane_merges_only"], True)

    def test_local_babysit_counts_every_auto_merge_in_flight(self) -> None:
        fixtures.AssessMixin.readable(self)
        self.all_clear()
        self.assess(
            post_merge=lambda _floor, _who: gate(), promotion=lambda _s: PROMOTED
        )
        self.assertIs(
            policy_queue.in_flight.call_args.kwargs["lane_merges_only"], False
        )

    def test_the_lane_permits_without_a_promotion_read(self) -> None:
        self.readable()
        lane = self.lane_clear()
        result = self.lane_assess(
            post_merge=lambda _floor, _who: gate(),
            promotion=mock.Mock(side_effect=AssertionError("no local promotion")),
        )
        self.assertIsNone(result.reason)
        self.assertIs(result.promoted, True)
        self.assertIs(result.report()["reportOnly"], True)
        self.assertEqual(
            lane.call_args.kwargs["denied_paths"],
            (".github/**", "docs/conventions/pr-pipeline.yaml"),
        )

    def test_the_lane_refuses_when_the_verdict_is_not_required(self) -> None:
        key = "  require-verifier-verdict: true\n"
        for value in ("", key.replace("true", "false")):
            with self.subTest(value=value):
                gh = self.readable()
                path = f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"
                gh.rest[path] = file_payload(LANE_PIPELINE.replace(key, value))
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda _floor, _who: gate())
                self.assertEqual(result.reason, "verifier-verdict-not-required")
                self.assertEqual(
                    result.inputs["own_refusal"], "verifier-verdict-not-required"
                )

    def test_authority_pr_merge_reads_its_own_enabled_since(self) -> None:
        self.readable()
        self.lane_clear()
        seen: list[Any] = []
        self.lane_assess(post_merge=lambda floor, _who: seen.append(floor) or gate())
        self.assertEqual(seen, [datetime.fromisoformat(ENABLED_AT)])

    def test_the_lane_refuses_a_local_babysit_config(self) -> None:
        gh = self.readable()
        gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = file_payload(
            PIPELINE
        )
        self.assertEqual(self.lane_assess().reason, "authority-unconfigured")

    def test_local_babysit_refuses_a_pr_merge_config(self) -> None:
        self.readable()
        self.assertEqual(self.assess().reason, "authority-unconfigured")


class TheInFlightCapIsTheDefaultBranchHeads(
    fixtures.LaneAssessMixin, unittest.TestCase
):
    """`merge.max-in-flight` caps the one merge queue, so every candidate of
    a run reads it at the default branch head, not at its own base; a failed
    head read refuses, since the head's config tightens every other setting
    (`TheStricterOfBaseAndMainGoverns`), and is never shared."""

    HEAD_CONFIG = f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={MAIN_SHA}"

    def moved(self, head_config: Any) -> GhFake:
        """Main has moved past the base (whose config has no cap) to a head
        whose config read answers `head_config`."""
        gh = self.readable()
        gh.rest[f"repos/{REPO}/git/ref/heads/trunk"] = {"object": {"sha": MAIN_SHA}}
        gh.rest[self.HEAD_CONFIG] = head_config
        gh.rest[f"repos/{REPO}/contents/{TEAM_YAML}?ref={MAIN_SHA}"] = file_payload(
            SOURCE_CONTROL
        )
        return gh

    def cap(self) -> tuple[int, dict[str, Any]]:
        self.lane_clear()
        result = self.lane_assess(post_merge=lambda _floor, _who: gate())
        (call,) = policy_queue.in_flight.call_args_list
        return call.kwargs["max_in_flight"], result.details["inFlight"]

    def test_the_heads_cap_governs_a_base_without_one(self) -> None:
        for base in (
            LANE_PIPELINE,
            LANE_PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: 1\n"),
        ):
            with self.subTest(base=base):
                gh = self.moved(
                    file_payload(
                        LANE_PIPELINE.replace(
                            "merge:\n", "merge:\n  max-in-flight: 5\n"
                        )
                    )
                )
                gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = (
                    file_payload(base)
                )
                cap, details = self.cap()
                self.assertEqual(cap, 5)
                self.assertEqual(details["cap"], 5)
                self.assertEqual(details["capSource"], "default-branch")

    def test_an_unreadable_head_config_refuses_and_an_unparsable_one_stops(
        self,
    ) -> None:
        for answer in (502, file_payload("merge: [unclosed\n")):
            with self.subTest(answer=answer):
                gh = self.moved(answer)
                gh.rest[f"repos/{REPO}/contents/{policy.CONFIG_PATH}?ref={SHA}"] = (
                    file_payload(
                        LANE_PIPELINE.replace(
                            "merge:\n", "merge:\n  max-in-flight: 3\n"
                        )
                    )
                )
                if answer == 502:
                    with self.assertRaises(policy.PolicyReadError):
                        self.cap()
                    continue
                self.lane_clear()
                result = self.lane_assess(post_merge=lambda _floor, _who: gate())
                self.assertEqual(result.reason, "default-branch-unreadable")
                policy_queue.in_flight.assert_not_called()

    def test_the_heads_cap_is_shared_per_cache_window_and_a_failure_never(
        self,
    ) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", env)
        patcher.start()
        self.addCleanup(patcher.stop)
        gh = self.moved(502)
        for _ in range(2):
            self.lane_clear()
            with self.assertRaises(policy.PolicyReadError):
                self.lane_assess(post_merge=lambda _floor, _who: gate())
        self.assertEqual(gh.calls.count(["api", self.HEAD_CONFIG]), 2)
        gh.rest[self.HEAD_CONFIG] = file_payload(
            LANE_PIPELINE.replace("merge:\n", "merge:\n  max-in-flight: 5\n")
        )
        for _ in range(2):
            self.assertEqual(self.cap()[0], 5)
        self.assertEqual(gh.calls.count(["api", self.HEAD_CONFIG]), 3)


class OneRunSharesItsCredentialReads(fixtures.AssessMixin, unittest.TestCase):
    """A caller running one gate process per candidate and naming a file in
    `BABYSIT_RUN_CACHE` (currently unused by workflows): the acting login, a
    credential pass and permissions are read once for the run, never across
    other credentials, and a refusal or failed read is never shared."""

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = {"BABYSIT_RUN_CACHE": str(pathlib.Path(tmp.name, "run.json"))}
        patcher = mock.patch.dict("os.environ", {**env, "GH_TOKEN": "lane"})
        patcher.start()
        self.addCleanup(patcher.stop)

    def gh(self) -> GhFake:
        gh = self.readable()
        gh.graphql["PolicyViewer"] = {"viewer": {"login": IDENTITY}}
        self.all_clear()
        return gh

    def candidate(self) -> policy.UnattendedPolicy:
        """One candidate's gate process, with nothing passed in."""
        return policy.assess(
            REPO,
            1,
            post_merge=lambda _floor, _who: gate(),
            promotion=lambda _s: PROMOTED,
        )

    def reads(self, gh: GhFake) -> tuple[int, int]:
        viewer = sum("query PolicyViewer" in " ".join(c) for c in gh.calls)
        return viewer, gh.calls.count(["auth", "status", "--json", "hosts"])

    def test_candidates_of_one_run_read_them_once(self) -> None:
        gh = self.gh()
        for _ in range(3):
            self.assertIsNone(self.candidate().reason)
        self.assertEqual(self.reads(gh), (1, 1))

    def test_other_credentials_read_them_again(self) -> None:
        gh = self.gh()
        self.candidate()
        with mock.patch.dict("os.environ", {"GH_TOKEN": "another"}):
            self.candidate()
        self.assertEqual(self.reads(gh), (2, 2))

    def test_a_credential_refusal_is_read_again(self) -> None:
        gh = self.gh()
        gh.rest["status"] = {
            "hosts": {
                "github.com": [
                    *IDENTITY_ONLY["hosts"]["github.com"],
                    {"login": OPERATOR, "active": False, "host": "github.com"},
                ]
            }
        }
        for _ in range(2):
            self.assertEqual(
                self.candidate().reason, "credentials:other-account-listed"
            )
        self.assertEqual(self.reads(gh)[1], 2)

    def test_the_default_branch_is_read_once_per_run(self) -> None:
        gh = self.gh()
        for _ in range(3):
            self.candidate()
        self.assertEqual(gh.calls.count(["api", f"repos/{REPO}"]), 1)

    def test_the_pre_enqueue_base_check_reads_the_default_branch_fresh(self) -> None:
        gh = self.gh()
        self.candidate()
        policy._base_refusal("owner", "repo", {"baseRefName": "trunk"})
        self.assertEqual(gh.calls.count(["api", f"repos/{REPO}"]), 2)

    def test_a_failed_default_branch_read_is_not_shared(self) -> None:
        gh = GhFake().install(self)
        gh.rest[f"repos/{REPO}"] = 502
        for _ in range(2):
            with self.assertRaises(policy.PolicyReadError):
                policy._default_branch(REPO, shared=True)
        self.assertEqual(gh.calls.count(["api", f"repos/{REPO}"]), 2)

    def permission_reads(self, answer: Any, readers: int = 2) -> int:
        gh = GhFake().install(self)
        endpoint = f"repos/{REPO}/collaborators/{OPERATOR}/permission"
        gh.rest[endpoint] = answer
        for _ in range(readers):
            policy.permission_reader(REPO)(OPERATOR)
        return gh.calls.count(["api", endpoint])

    def test_a_permission_is_read_once_per_run(self) -> None:
        self.assertEqual(self.permission_reads({"permission": "admin"}, 3), 1)

    def test_a_failed_permission_read_is_not_shared(self) -> None:
        self.assertEqual(self.permission_reads(404), 2)

    def test_a_permission_past_the_bound_is_read_again(self) -> None:
        clock = [datetime(2026, 10, 18, 12, 0, tzinfo=UTC)]
        with mock.patch.object(policy.run_cache, "now", side_effect=lambda: clock[0]):
            gh = GhFake().install(self)
            endpoint = f"repos/{REPO}/collaborators/{OPERATOR}/permission"
            gh.rest[endpoint] = {"permission": "admin"}
            policy.permission_reader(REPO)(OPERATOR)
            clock[0] += policy.run_cache.MAX_AGE + timedelta(seconds=1)
            policy.permission_reader(REPO)(OPERATOR)
        self.assertEqual(gh.calls.count(["api", endpoint]), 2)


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
