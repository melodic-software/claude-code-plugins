from __future__ import annotations

import contextlib
import dataclasses
import pathlib
import sys
import unittest
from collections.abc import Iterable, Iterator
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_checks as checks
import babysit_review_trigger as review_trigger
import request_review

HEAD = "a" * 40


@contextlib.contextmanager
def _entered(
    patches: Iterable[contextlib.AbstractContextManager[object]],
) -> Iterator[None]:
    with contextlib.ExitStack() as stack:
        for patch in patches:
            stack.enter_context(patch)
        yield


def _candidate_patches(
    pr: dict[str, object],
    reactions: list[dict[str, str]] | None = None,
) -> tuple[contextlib.AbstractContextManager[object], ...]:
    return (
        mock.patch.object(request_review, "view_pr", return_value=pr),
        mock.patch.object(
            request_review,
            "head_repository_scope",
            return_value={"review_trigger_allowed": True},
        ),
        mock.patch.object(request_review, "fetch_review_evidence", return_value=[]),
        mock.patch.object(
            request_review,
            "fetch_reaction_signals",
            return_value=[] if reactions is None else reactions,
        ),
        mock.patch.object(
            request_review, "fetch_current_human_stop", return_value={"required": False}
        ),
        mock.patch.object(
            request_review, "has_current_head_review", return_value=False
        ),
    )


def _reaction(
    reaction_id: str,
    *,
    scope: str = "pull_request",
    content: str = "+1",
    created_at: str = "2026-07-09T00:00:00Z",
    comment_id: str = "",
) -> dict[str, str]:
    return {
        "id": f"{scope}:{reaction_id}",
        "reaction_id": reaction_id,
        "author": "reviewbot",
        "content": content,
        "created_at": created_at,
        "scope": scope,
        "comment_id": comment_id,
    }


def configured() -> review_trigger.ReviewTriggerConfig:
    return review_trigger.ReviewTriggerConfig(
        trigger_phrase="please review",
        reviewer_logins=frozenset({"reviewbot"}),
        gate_context="review-gate",
        ci_gateway_context="ci-gate",
    )


def declared_non_structural() -> review_trigger.ReviewTriggerConfig:
    return dataclasses.replace(configured(), extra_bot_logins=frozenset({"reviewbot"}))


def _gate_rollup(state: str = "PENDING") -> list[dict[str, object]]:
    return [
        {
            "__typename": "StatusContext",
            "context": "review-gate",
            "state": state,
            "targetUrl": "",
        },
        {"__typename": "CheckRun", "name": "ci-gate", "conclusion": "SUCCESS"},
    ]


def _gate(
    rollup: list[dict[str, object]],
    config: review_trigger.ReviewTriggerConfig | None = None,
) -> dict[str, object]:
    return review_trigger.review_gate_state(
        checks.classify_checks(rollup), config or configured()
    )


def _open_pr(**overrides: object) -> dict[str, object]:
    return {
        "headRefOid": HEAD,
        "mergeStateStatus": "CLEAN",
        "mergeable": "MERGEABLE",
        "state": "OPEN",
        "isDraft": False,
        "reviews": [],
        **overrides,
    }


def _validate(
    patches: Iterable[contextlib.AbstractContextManager[object]],
    trigger_state: dict[str, object] | None = None,
) -> dict[str, object]:
    with _entered(patches):
        return request_review.validate_current_candidate(
            "owner/repo",
            1,
            HEAD,
            request_review.CandidateContext(
                configured(), frozenset({"owner"}), trigger_state or {}
            ),
        )


class ConfigTests(unittest.TestCase):
    def test_default_config_is_not_configured(self) -> None:
        self.assertFalse(review_trigger.DEFAULT_REVIEW_TRIGGER_CONFIG.configured)

    def test_partial_config_is_not_configured(self) -> None:
        partial = review_trigger.ReviewTriggerConfig(trigger_phrase="please review")
        self.assertFalse(partial.configured)

    def test_full_config_is_configured(self) -> None:
        self.assertTrue(configured().configured)


class TriggerRegexTests(unittest.TestCase):
    def test_recognizer_derives_from_the_configured_phrase(self) -> None:
        recognizer = review_trigger.trigger_regex("please review")
        assert recognizer is not None
        self.assertTrue(recognizer.fullmatch("please review"))
        self.assertTrue(recognizer.fullmatch("  please   review  "))
        self.assertTrue(recognizer.fullmatch("please review for security"))
        self.assertIsNone(recognizer.fullmatch("something unrelated"))

    def test_special_characters_in_phrase_are_escaped(self) -> None:
        recognizer = review_trigger.trigger_regex("@codex review")
        assert recognizer is not None
        self.assertTrue(recognizer.fullmatch("@codex review"))
        self.assertIsNone(recognizer.fullmatch("xcodex review"))

    def test_empty_phrase_yields_no_recognizer(self) -> None:
        self.assertIsNone(review_trigger.trigger_regex(""))


class ReviewGateStateTests(unittest.TestCase):
    def test_dormant_gate_is_absent_when_unconfigured(self) -> None:
        gate = _gate(_gate_rollup()[:1], review_trigger.DEFAULT_REVIEW_TRIGGER_CONFIG)
        self.assertEqual(gate["gate_state"], "absent")
        self.assertFalse(gate["request_signal_pending"])
        self.assertTrue(gate["ci_gateway_green"])

    def test_unset_ci_gateway_context_is_treated_as_green(self) -> None:
        config = dataclasses.replace(configured(), ci_gateway_context="")
        gate = _gate(_gate_rollup()[:1], config)
        self.assertEqual(gate["gate_state"], "pending")
        self.assertTrue(gate["ci_gateway_green"])

    def test_configured_gate_reflects_the_matching_context(self) -> None:
        gate = _gate(_gate_rollup())
        self.assertEqual(gate["gate_state"], "pending")
        self.assertTrue(gate["request_signal_pending"])
        self.assertTrue(gate["ci_gateway_green"])
        self.assertTrue(gate["non_review_checks_green"])


class FailingGateIsNotAnEngagementSignalTests(unittest.TestCase):
    def test_failing_gate_is_not_a_pending_request_signal(self) -> None:
        gate = _gate(_gate_rollup("FAILURE"))
        self.assertEqual(gate["gate_state"], "failing")
        self.assertFalse(gate["request_signal_pending"])
        self.assertTrue(gate["ci_gateway_green"])
        self.assertTrue(gate["non_review_checks_green"])

    def test_failing_gate_never_becomes_a_candidate(self) -> None:
        gate = _gate(_gate_rollup("FAILURE"))
        result = review_trigger.classify_review_request(
            _open_pr(),
            gate,
            {},
            "2026-07-10T00:00:00Z",
            review_trigger.ReviewRequestSignals(
                review_trigger_allowed=True,
                config=configured(),
            ),
        )
        self.assertFalse(result["request_eligible"])
        self.assertEqual(result["missing_head_sha"], "")
        self.assertEqual(result["state"], "failing")

    def test_failing_gate_surfaces_as_an_ordinary_failing_check(self) -> None:
        classified = checks.classify_checks(_gate_rollup("FAILURE"))
        self.assertEqual(classified["failing"], ["review-gate"])


class ReviewBotItemTests(unittest.TestCase):
    def test_configured_reviewer_bot_is_recognized(self) -> None:
        item = {"author": {"__typename": "Bot", "login": "reviewbot[bot]"}}
        self.assertTrue(review_trigger.is_review_bot_item(item, configured()))

    def test_human_author_is_not_a_review_bot(self) -> None:
        item = {"author": {"__typename": "User", "login": "reviewbot"}}
        self.assertFalse(review_trigger.is_review_bot_item(item, configured()))

    def test_unlisted_bot_is_not_a_review_bot(self) -> None:
        item = {"author": {"__typename": "Bot", "login": "otherbot[bot]"}}
        self.assertFalse(review_trigger.is_review_bot_item(item, configured()))

    def test_declared_user_typed_reviewer_is_a_review_bot(self) -> None:
        item = {"author": {"__typename": "User", "login": "reviewbot"}}
        self.assertTrue(
            review_trigger.is_review_bot_item(item, declared_non_structural())
        )

    def test_declared_login_outside_the_reviewer_set_is_not_a_review_bot(self) -> None:
        config = dataclasses.replace(
            configured(), extra_bot_logins=frozenset({"otherbot"})
        )
        item = {"author": {"__typename": "User", "login": "otherbot"}}
        self.assertFalse(review_trigger.is_review_bot_item(item, config))

    def test_rest_user_typed_reviewer_is_recognized_when_declared(self) -> None:
        item = {"author": {"type": "User", "login": "reviewbot"}}
        self.assertTrue(
            review_trigger.is_review_bot_item(item, declared_non_structural())
        )

    def test_rest_bot_typed_reviewer_is_recognized_undeclared(self) -> None:
        item = {"author": {"type": "Bot", "login": "reviewbot"}}
        self.assertTrue(review_trigger.is_review_bot_item(item, configured()))


class UserTypedReviewerConsumerTests(unittest.TestCase):
    def _reviews(self) -> list[dict[str, object]]:
        return [
            {
                "id": "R1",
                "author": {"__typename": "User", "login": "reviewbot"},
                "state": "COMMENTED",
                "commit": {"oid": HEAD},
                "url": "https://example.invalid/r1",
            }
        ]

    def _review_comments(self) -> list[dict[str, object]]:
        return [
            {
                "id": 7,
                "user": {"type": "User", "login": "reviewbot"},
                "commit_id": HEAD,
                "html_url": "https://example.invalid/c7",
            }
        ]

    def test_evidence_accepts_a_declared_user_typed_reviewer(self) -> None:
        evidence = review_trigger.fetch_review_evidence(
            "owner/repo",
            42,
            self._reviews(),
            self._review_comments(),
            config=declared_non_structural(),
        )
        self.assertEqual(
            [item["id"] for item in evidence], ["review:R1", "review_comment:7"]
        )

    def test_evidence_refuses_the_same_reviewer_when_undeclared(self) -> None:
        evidence = review_trigger.fetch_review_evidence(
            "owner/repo",
            42,
            self._reviews(),
            self._review_comments(),
            config=configured(),
        )
        self.assertEqual(evidence, [])

    def test_current_head_review_accepts_a_declared_user_typed_reviewer(self) -> None:
        pr = {"headRefOid": HEAD, "reviews": self._reviews()}
        self.assertTrue(
            review_trigger.has_current_head_review(
                pr, HEAD, config=declared_non_structural()
            )
        )

    def test_current_head_review_refuses_the_same_reviewer_when_undeclared(
        self,
    ) -> None:
        pr = {"headRefOid": HEAD, "reviews": self._reviews()}
        self.assertFalse(
            review_trigger.has_current_head_review(pr, HEAD, config=configured())
        )

    def _reactions(self) -> list[dict[str, object]]:
        return [
            {
                "id": 11,
                "user": {"type": "User", "login": "reviewbot"},
                "content": "eyes",
                "created_at": "2026-07-09T00:00:00Z",
            }
        ]

    def test_reactions_accept_a_declared_user_typed_reviewer(self) -> None:
        with mock.patch.object(
            review_trigger, "fetch_paginated_api", return_value=self._reactions()
        ):
            signals = review_trigger.fetch_review_reactions(
                "repos/owner/repo/issues/42/reactions",
                scope="pull_request",
                config=declared_non_structural(),
            )
        self.assertEqual([signal["id"] for signal in signals], ["pull_request:11"])

    def test_reactions_refuse_the_same_reviewer_when_undeclared(self) -> None:
        with mock.patch.object(
            review_trigger, "fetch_paginated_api", return_value=self._reactions()
        ):
            signals = review_trigger.fetch_review_reactions(
                "repos/owner/repo/issues/42/reactions",
                scope="pull_request",
                config=configured(),
            )
        self.assertEqual(signals, [])

    def test_a_declared_reviewers_eyes_reaction_raises_the_blocker(self) -> None:
        config = declared_non_structural()
        with mock.patch.object(
            review_trigger, "fetch_paginated_api", return_value=self._reactions()
        ):
            signals = review_trigger.fetch_review_reactions(
                "repos/owner/repo/issues/42/reactions",
                scope="pull_request",
                config=config,
            )
        gate = _gate(_gate_rollup(), config)
        prior = {
            "review_trigger": {"reaction_head_sha": HEAD, "reaction_signal_ids": []}
        }
        result = review_trigger.classify_review_request(
            _open_pr(),
            gate,
            prior,
            "2026-07-27T00:00:00Z",
            review_trigger.ReviewRequestSignals(
                reaction_signals=signals,
                review_trigger_allowed=True,
                config=config,
            ),
        )
        self.assertEqual(result["state"], "engaged_reaction_reviewing")


class ClassifyReviewRequestTests(unittest.TestCase):
    def test_dormant_state_is_gate_absent_when_unconfigured(self) -> None:
        gate = _gate([], review_trigger.DEFAULT_REVIEW_TRIGGER_CONFIG)
        result = review_trigger.classify_review_request(
            _open_pr(), gate, {}, "2026-07-10T00:00:00Z"
        )
        self.assertEqual(result["state"], "absent")

    def test_first_observation_is_observing_not_yet_eligible(self) -> None:
        result = review_trigger.classify_review_request(
            _open_pr(),
            _gate(_gate_rollup()),
            {},
            "2026-07-10T00:00:00Z",
            review_trigger.ReviewRequestSignals(
                review_trigger_allowed=True,
                config=configured(),
            ),
        )
        self.assertEqual(result["state"], "observing")
        self.assertFalse(result["request_eligible"])

    def test_two_spaced_observations_become_eligible(self) -> None:
        prior = {
            "review_trigger": {
                "missing_head_sha": HEAD,
                "missing_first_seen_at": "2026-07-10T00:00:00Z",
                "missing_observations": 1,
            }
        }
        result = review_trigger.classify_review_request(
            _open_pr(),
            _gate(_gate_rollup()),
            prior,
            "2026-07-10T00:05:00Z",
            review_trigger.ReviewRequestSignals(
                review_trigger_allowed=True,
                config=configured(),
            ),
        )
        self.assertEqual(result["state"], "eligible")
        self.assertTrue(result["request_eligible"])

    def test_a_head_the_snapshot_reports_behind_is_no_candidate(self) -> None:
        prior = {
            "review_trigger": {
                "missing_head_sha": HEAD,
                "missing_first_seen_at": "2026-07-10T00:00:00Z",
                "missing_observations": 1,
            }
        }
        result = review_trigger.classify_review_request(
            _open_pr(),
            _gate(_gate_rollup()),
            prior,
            "2026-07-10T00:05:00Z",
            review_trigger.ReviewRequestSignals(
                review_trigger_allowed=True,
                branch_behind=True,
                config=configured(),
            ),
        )
        self.assertFalse(result["request_eligible"])
        self.assertEqual(result["missing_head_sha"], "")

    def test_dormant_gate_never_produces_a_candidate(self) -> None:
        gate = _gate([], review_trigger.DEFAULT_REVIEW_TRIGGER_CONFIG)
        result = review_trigger.classify_review_request(
            _open_pr(),
            gate,
            {},
            "2026-07-10T00:05:00Z",
            review_trigger.ReviewRequestSignals(review_trigger_allowed=True),
        )
        self.assertFalse(result["request_eligible"])
        self.assertEqual(result["missing_head_sha"], "")

    def test_stale_earlier_head_reaction_does_not_suppress_new_window(self) -> None:
        stale = [_reaction("1")]
        result = review_trigger.classify_review_request(
            _open_pr(),
            _gate(_gate_rollup()),
            {},
            "2026-07-10T00:00:00Z",
            review_trigger.ReviewRequestSignals(
                reaction_signals=stale,
                review_trigger_allowed=True,
                config=configured(),
            ),
        )
        self.assertEqual(result["state"], "engagement_signal_unverified")
        self.assertEqual(result["missing_head_sha"], HEAD)
        self.assertEqual(result["missing_observations"], 1)

    def test_current_head_reaction_still_suppresses_candidacy(self) -> None:
        reaction = [_reaction("9")]
        prior = {
            "review_trigger": {"reaction_head_sha": HEAD, "reaction_signal_ids": []}
        }
        result = review_trigger.classify_review_request(
            _open_pr(),
            _gate(_gate_rollup()),
            prior,
            "2026-07-10T00:00:00Z",
            review_trigger.ReviewRequestSignals(
                reaction_signals=reaction,
                review_trigger_allowed=True,
                config=configured(),
            ),
        )
        self.assertFalse(result["request_eligible"])
        self.assertEqual(result["missing_head_sha"], "")


class ValidateCurrentCandidateFreshnessTests(unittest.TestCase):
    def test_blocked_head_masking_behind_is_rejected(self) -> None:
        pr = _open_pr(
            mergeStateStatus="BLOCKED",
            _base_compare={"status": "behind", "behind_by": 2},
        )
        with self.assertRaises(RuntimeError) as ctx:
            _validate(_candidate_patches(pr)[:2])
        self.assertIn("not a stable fresh review candidate", str(ctx.exception))
        self.assertIn("BEHIND", str(ctx.exception))

    def test_blocked_but_fresh_head_passes_the_freshness_guard(self) -> None:
        pr = _open_pr(mergeStateStatus="BLOCKED")
        self.assertEqual(_validate(_candidate_patches(pr)), pr)


class ValidateCurrentCandidateReactionScopingTests(unittest.TestCase):
    def test_stale_earlier_head_reaction_does_not_block_posting(self) -> None:
        patches = _candidate_patches(_open_pr(), [_reaction("1")])
        self.assertEqual(_validate(patches), _open_pr())

    def test_current_head_reaction_still_blocks_posting(self) -> None:
        patches = _candidate_patches(_open_pr(), [_reaction("9")])
        with self.assertRaises(RuntimeError) as ctx:
            _validate(patches, {"reaction_head_sha": HEAD, "reaction_signal_ids": []})
        self.assertIn("reviewer reaction signal", str(ctx.exception))


class ResolveAssociatedReactionsTests(unittest.TestCase):
    def test_stale_reaction_from_a_different_recorded_head_is_not_associated(
        self,
    ) -> None:
        stale = [_reaction("1")]
        result = review_trigger.resolve_associated_reactions(stale, HEAD, {})
        self.assertEqual(result, [])

    def test_reaction_new_since_the_last_snapshot_for_this_head_is_associated(
        self,
    ) -> None:
        reaction = [_reaction("9")]
        prior = {"reaction_head_sha": HEAD, "reaction_signal_ids": []}
        result = review_trigger.resolve_associated_reactions(reaction, HEAD, prior)
        self.assertEqual(result, reaction)

    def test_reaction_already_seen_for_this_head_stays_associated(self) -> None:
        reaction = [_reaction("9")]
        prior = {
            "reaction_head_sha": HEAD,
            "reaction_signal_ids": ["pull_request:9"],
            "current_head_reaction_ids": ["pull_request:9"],
        }
        result = review_trigger.resolve_associated_reactions(reaction, HEAD, prior)
        self.assertEqual(result, reaction)

    def test_reaction_on_a_known_trigger_comment_for_this_head_is_associated(
        self,
    ) -> None:
        reaction = [_reaction("5", scope="trigger_comment", comment_id="42")]
        prior = {
            "reaction_head_sha": "",
            "request_history": {HEAD: {"comment_id": "42"}},
        }
        result = review_trigger.resolve_associated_reactions(reaction, HEAD, prior)
        self.assertEqual(result, reaction)


if __name__ == "__main__":
    unittest.main()
