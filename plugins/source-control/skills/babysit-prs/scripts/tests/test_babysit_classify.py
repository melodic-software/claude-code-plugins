"""Golden fixtures for the shared authorship / finding / approval classifier.

`babysit_classify` is the single source of truth extracted per #534 so the
snapshot, the readiness gate, the merge gate, and resolve-thread cannot diverge
on "who authored this", "is this a live finding", and "is this an approval". One
fixture class per member concern of the umbrella:

* Authorship (self / bot / human) -- `is_bot`, `normalize_self_logins`,
  `is_self_login`; #497's empty-`self_logins` dormancy is a membership property.
* Finding lifetime-vs-open -- #465: `count_findings` discounts a severity marker
  carried in a resolved or outdated thread.
* Approval verdict -- #499: an Approve-with-nits body carries no live finding.
"""

from __future__ import annotations

import json
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_classify as bc

SELF = bc.normalize_self_logins(["me[bot]"])


class IsBotTests(unittest.TestCase):
    def test_authoritative_typename_is_a_bot(self) -> None:
        self.assertTrue(bc.is_bot("ambiguous", "Bot"))

    def test_structural_bot_suffix_is_a_bot(self) -> None:
        self.assertTrue(bc.is_bot("linter[bot]", "User"))

    def test_human_login_and_typename_is_not_a_bot(self) -> None:
        self.assertFalse(bc.is_bot("robotics-fan", "User"))

    def test_extra_bot_login_fallback_when_named(self) -> None:
        self.assertTrue(bc.is_bot("svc-account", "", {"svc-account"}))
        self.assertFalse(bc.is_bot("svc-account", ""))

    def test_non_string_login_without_bot_typename_is_not_a_bot(self) -> None:
        self.assertFalse(bc.is_bot(None, "User"))


class ActorKindTests(unittest.TestCase):
    def test_configured_login_outranks_user_typename(self) -> None:
        config = bc.FeedbackConfig(extra_bot_logins=frozenset({"svc-account"}))
        item = {
            "author": {"login": "svc-account", "__typename": "User", "is_bot": False}
        }
        self.assertEqual(bc.actor_kind(item, config), "bot")

    def test_unconfigured_user_is_human(self) -> None:
        config = bc.FeedbackConfig(extra_bot_logins=frozenset({"svc-account"}))
        item = {
            "author": {"login": "maintainer", "__typename": "User", "is_bot": False}
        }
        self.assertEqual(bc.actor_kind(item, config), "human")

    def test_default_empty_config_relies_on_structure(self) -> None:
        item = {
            "author": {"login": "svc-account", "__typename": "User", "is_bot": False}
        }
        self.assertEqual(bc.actor_kind(item), "human")


class SelfLoginTests(unittest.TestCase):
    def test_normalize_casefolds_and_keeps_bot_suffix(self) -> None:
        self.assertEqual(
            bc.normalize_self_logins(["Me", "Project-Bot[bot]", "", "  "]),
            frozenset({"me", "project-bot[bot]"}),
        )

    def test_membership_is_casefolded(self) -> None:
        selves = bc.normalize_self_logins(["kyle-sexton", "bot[bot]"])
        self.assertTrue(bc.is_self_login("Kyle-Sexton", selves))
        self.assertTrue(bc.is_self_login("bot[bot]", selves))
        self.assertFalse(bc.is_self_login("someone-else", selves))

    def test_empty_self_set_is_dormant(self) -> None:
        self.assertEqual(bc.normalize_self_logins([]), frozenset())
        self.assertFalse(bc.is_self_login("anyone", frozenset()))


class FindingLifetimeTests(unittest.TestCase):
    """#465: only currently-open findings count toward decomposition."""

    def test_resolved_and_outdated_markers_are_discounted(self) -> None:
        comments = [
            {"author": "codex[bot]", "body": "[CRITICAL] a", "isResolved": True},
            {"author": "codex[bot]", "body": "[CRITICAL] b", "isOutdated": True},
            {"author": "codex[bot]", "body": "[P1] c still open"},
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)

    def test_open_thread_markers_all_count(self) -> None:
        comments = [
            {"author": "codex[bot]", "body": "CRITICAL a\nIMPORTANT b"},
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 2)

    def test_negated_and_tallied_summary_counts_only_the_live_item(self) -> None:
        comments = [
            {
                "author": "codex[bot]",
                "body": "No CRITICAL or IMPORTANT issues found; 1 SUGGESTION",
            },
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)

    def test_fully_negated_summaries_count_zero(self) -> None:
        for body in (
            "No CRITICAL or IMPORTANT issues found.",
            "0 CRITICAL, 0 IMPORTANT, 0 SUGGESTION",
            "zero CRITICAL/IMPORTANT findings",
            "CRITICAL: 0, IMPORTANT: 0",
            "Reviewed without CRITICAL findings",
        ):
            with self.subTest(body=body):
                comments = [{"author": "codex[bot]", "body": body}]
                self.assertEqual(bc.count_findings(comments, SELF), 0)

    def test_multiple_markers_on_one_line_count_once(self) -> None:
        comments = [
            {"author": "codex[bot]", "body": "[P1] CRITICAL: null deref in parse()"},
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)

    def test_multi_line_finding_counts_once_per_marked_line(self) -> None:
        body = (
            "- **CRITICAL** null deref in parse()\n"
            "  The guard on line 12 is skipped when input is empty.\n"
            "  Suggested fix: return early.\n"
            "- **IMPORTANT** missing timeout on fetch\n"
            "  Calls can hang forever.\n"
        )
        comments = [{"author": "codex[bot]", "body": body}]
        self.assertEqual(bc.count_findings(comments, SELF), 2)

    def test_negation_does_not_hide_a_later_live_marker(self) -> None:
        comments = [
            {
                "author": "codex[bot]",
                "body": "No SUGGESTION items.\nCRITICAL leak in close()",
            },
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)

    def test_self_classification_rows_do_not_mint_phantom_findings(self) -> None:
        comments = [
            {
                "author": "me[bot]",
                "body": "| 1 | CRITICAL null deref | VALID | fixed |",
            },
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 0)

    def test_self_source_finding_still_counts(self) -> None:
        comments = [{"author": "me[bot]", "body": "Found a CRITICAL leak here"}]
        self.assertEqual(bc.count_findings(comments, SELF), 1)

    def test_lowercase_self_classification_row_does_not_mint_phantom_finding(
        self,
    ) -> None:
        """#619: CLASSIFY_ROW_RE must exclude a natural-language/lowercase
        classification row from the finding corpus the same as an all-caps one
        -- else the row leaks through and its embedded CRITICAL re-counts as a
        phantom finding."""
        comments = [
            {
                "author": "me[bot]",
                "body": "| 1 | CRITICAL null deref | Valid | fixed |",
            },
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 0)


class ClassificationCountTests(unittest.TestCase):
    def test_pipe_rows_with_tokens_count_once_per_line(self) -> None:
        comments = [
            {
                "author": "me[bot]",
                "body": "| 1 | a | VALID | x |\n| 2 | b | INCORRECT | y |\nprose VALID VALID",
            }
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 2)

    def test_only_self_rows_count(self) -> None:
        comments = [{"author": "codex[bot]", "body": "| 1 | a | VALID | x |"}]
        self.assertEqual(bc.count_classified(comments, SELF), 0)

    def test_lowercase_natural_language_disposition_counts(self) -> None:
        """#619: a worker reply that writes "Valid (defer)" instead of the
        mandated all-caps VALID must still count as a classification, or the
        readiness gate reports a false BLOCKED for a finding that genuinely
        was classified."""
        comments = [
            {"author": "me[bot]", "body": "| 1 | a | Valid (defer) | noted |"},
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 1)

    def test_lowercase_invalid_does_not_false_match_valid(self) -> None:
        """Case-insensitive matching must stay whole-word: "invalid" must not
        match "valid" merely because casing is no longer significant."""
        comments = [
            {"author": "me[bot]", "body": "| 1 | a | invalid claim, no fix | noted |"},
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 0)

    def test_table_prose_containing_valid_is_not_a_classification(self) -> None:
        """#619: case-folding is anchored to the disposition CELL. A table row
        whose prose happens to contain "valid" (`| CI check | result is valid |`)
        must not be credited -- folding case across the whole line would let a
        second, genuinely unclassified finding past the readiness gate."""
        comments = [
            {
                "author": "me[bot]",
                "body": "| 1 | a | VALID | fixed |\n| CI check | result is valid |",
            },
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 1)

    def test_prose_opening_a_cell_is_not_a_classification(self) -> None:
        """#619: anchoring the token to the START of a cell is not enough --
        prose can open a cell too. Only the second row is a real disposition."""
        comments = [
            {
                "author": "me[bot]",
                "body": (
                    "| 1 | comment 1 | VALID | fixed |\n"
                    "| 2 | comment 2 | Valid cache entries are rejected | | | | |"
                ),
            },
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 1)

    def test_word_like_continuations_do_not_satisfy_the_token(self) -> None:
        """#619: digits and underscores are not letters, so a letters-only
        boundary credited `valid2` / `VALID_TOKEN` / `2valid`. Such a row would
        be credited AND stripped from the finding corpus."""
        for cell in ("valid2", "VALID_TOKEN", "2valid"):
            with self.subTest(cell=cell):
                comments = [
                    {
                        "author": "me[bot]",
                        "body": f"| 1 | finding | {cell} | pending |",
                    },
                ]
                self.assertEqual(bc.count_classified(comments, SELF), 0)

    def test_documented_annotated_dispositions_count(self) -> None:
        """#619: reference/review-discipline.md specifies `VALID: fixing`,
        `VALID (defer)` and `VALID (fix now)` as canonical values. A rule that
        demanded the token be the WHOLE cell rejected the annotated forms, so a
        reply written exactly as documented scored unclassified. The dash form
        pinned below stays accepted."""
        for cell in ("VALID — fixing", "VALID (defer)", "VALID — fix now"):
            with self.subTest(cell=cell):
                comments = [
                    {"author": "me[bot]", "body": f"| 1 | a | {cell} | evidence |"},
                ]
                self.assertEqual(bc.count_classified(comments, SELF), 1)

    def test_decorated_disposition_cell_still_counts(self) -> None:
        """The cell anchor permits leading non-letter decoration, so a bolded
        `| **VALID** |` cell -- countable before #619 under the
        anywhere-in-the-row match -- must not silently stop counting."""
        comments = [{"author": "me[bot]", "body": "| 1 | a | **VALID** | fixed |"}]
        self.assertEqual(bc.count_classified(comments, SELF), 1)

    def test_intentional_disposition_counts(self) -> None:
        """review-discipline.md lists INTENTIONAL among the five dispositions,
        so its row is a classification; the whole-word rule still rejects
        `Intentionally ...` prose opening a cell."""
        comments = [
            {
                "author": "me[bot]",
                "body": (
                    "| 1 | a | INTENTIONAL | deliberate |\n"
                    "| 2 | b | Intentionally left as is | noted |"
                ),
            },
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 1)

    def test_intentional_row_severity_echo_is_not_a_finding(self) -> None:
        """An INTENTIONAL row restating the source severity is stripped from
        the self body like the other dispositions, so it adds no finding."""
        comments = [
            {"author": "claude[bot]", "body": "[CRITICAL] a"},
            {"author": "me[bot]", "body": "| 1 | CRITICAL: a | INTENTIONAL | why |"},
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)

    def test_resolved_thread_classification_is_discounted(self) -> None:
        """Mirrors `count_findings`'s #465 discount: a classification row
        carried in a resolved thread is a lifetime artifact of an
        already-addressed round, not evidence a fresh finding was classified.
        Without the discount, this stale row would inflate the denominator
        and let the gate's `classified >= findings` predicate pass despite
        the new finding having no classification."""
        comments = [
            {
                "author": "me[bot]",
                "body": "| 1 | old finding | VALID | fixed |",
                "isResolved": True,
            },
            {"author": "codex[bot]", "body": "[CRITICAL] new unclassified finding"},
        ]
        self.assertEqual(bc.count_classified(comments, SELF), 0)
        self.assertEqual(bc.count_findings(comments, SELF), 1)
        self.assertLess(
            bc.count_classified(comments, SELF),
            bc.count_findings(comments, SELF),
        )


class EffectiveClassifiedTests(unittest.TestCase):
    """#642: classification credit is bucketed by surface (review-thread vs
    PR-level) so a stale PR-level pipe-row cannot offset an open-thread finding.
    A resolved thread drops its finding and its in-thread classification
    together; a PR-level comment never resolves, so its rows must be confined to
    covering PR-level findings."""

    def test_stale_pr_level_row_does_not_cover_open_thread_finding(self) -> None:
        comments = [
            {
                "author": "codex[bot]",
                "body": "[CRITICAL] fresh unclassified finding",
                "in_review_thread": True,
            },
            {
                "author": "me[bot]",
                "body": "| 1 | old resolved finding | VALID | fixed |",
            },
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)
        self.assertEqual(bc.count_classified(comments, SELF), 1)
        self.assertEqual(bc.count_effective_classified(comments, SELF), 0)
        self.assertLess(
            bc.count_effective_classified(comments, SELF),
            bc.count_findings(comments, SELF),
        )

    def test_pr_level_finding_and_pr_level_classification_still_pass(self) -> None:
        comments = [
            {
                "author": "claude[bot]",
                "body": "### 1. [CRITICAL] a\n### 2. [IMPORTANT] b",
            },
            {
                "author": "me[bot]",
                "body": "| 1 | a | VALID | fixed |\n| 2 | b | INCORRECT | refuted |",
            },
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 2)
        self.assertEqual(bc.count_effective_classified(comments, SELF), 2)

    def test_open_thread_finding_covered_by_in_thread_classification(self) -> None:
        comments = [
            {"author": "codex[bot]", "body": "[CRITICAL] a", "in_review_thread": True},
            {
                "author": "me[bot]",
                "body": "| 1 | a | VALID | fixed |",
                "in_review_thread": True,
            },
        ]
        self.assertEqual(bc.count_effective_classified(comments, SELF), 1)

    def test_thread_state_free_input_collapses_to_min(self) -> None:
        over = [
            {"author": "claude[bot]", "body": "CRITICAL a"},
            {
                "author": "me[bot]",
                "body": "| 1 | a | VALID | x |\n| 2 | spurious | INCORRECT | y |",
            },
        ]
        self.assertEqual(bc.count_findings(over, SELF), 1)
        self.assertEqual(bc.count_classified(over, SELF), 2)
        self.assertEqual(bc.count_effective_classified(over, SELF), 1)

    def test_inline_type_tag_is_bucketed_as_thread_on_reuse_path(self) -> None:
        comments = [
            {
                "type": "inline",
                "author": "codex[bot]",
                "body": "[CRITICAL] inline finding",
            },
            {
                "type": "review",
                "author": "me[bot]",
                "body": "| 1 | old | VALID | fixed |",
            },
        ]
        self.assertEqual(bc.comment_surface(comments[0]), bc.THREAD_SURFACE)
        self.assertEqual(bc.comment_surface(comments[1]), bc.PR_LEVEL_SURFACE)
        self.assertEqual(bc.count_findings(comments, SELF), 1)
        self.assertEqual(bc.count_effective_classified(comments, SELF), 0)

    def test_explicit_stamp_wins_over_type_tag(self) -> None:
        self.assertEqual(
            bc.comment_surface(
                {"in_review_thread": False, "type": "inline", "body": ""}
            ),
            bc.PR_LEVEL_SURFACE,
        )

    def test_unsignaled_provenance_is_isolated_from_known_surfaces(self) -> None:
        comments = [
            {"author": "codex[bot]", "body": "[CRITICAL] unsignaled finding"},
            {"type": "review", "author": "me[bot]", "body": "| 1 | x | VALID | y |"},
        ]
        self.assertEqual(bc.comment_surface(comments[0]), bc.UNKNOWN_SURFACE)
        self.assertEqual(bc.count_findings(comments, SELF), 1)
        self.assertEqual(bc.count_effective_classified(comments, SELF), 0)

    def test_resolved_thread_contributes_to_neither_bucket(self) -> None:
        comments = [
            {
                "author": "codex[bot]",
                "body": "[CRITICAL] addressed last round",
                "in_review_thread": True,
                "isResolved": True,
            },
            {
                "author": "me[bot]",
                "body": "| 1 | addressed | VALID | fixed |",
                "in_review_thread": True,
                "isResolved": True,
            },
            {"author": "claude[bot]", "body": "### [IMPORTANT] new PR-level finding"},
        ]
        self.assertEqual(bc.count_findings(comments, SELF), 1)
        self.assertEqual(bc.count_effective_classified(comments, SELF), 0)


class ApprovalVerdictTests(unittest.TestCase):
    """#499: an Approve-with-nits review carries no live finding."""

    def test_approve_with_nits_downgrades_and_has_no_severity_finding(self) -> None:
        body = (
            "Approve. Two 🟡 nits, low impact, not worth a change on its own. "
            "No blocking issues."
        )
        self.assertTrue(bc.approval_downgrade(body))
        self.assertFalse(bc.has_blocking_severity(body))
        self.assertEqual(
            bc.count_findings([{"author": "claude[bot]", "body": body}], SELF), 0
        )

    def test_genuine_critical_finding_is_not_downgraded(self) -> None:
        body = "CRITICAL: a null dereference will crash the handler."
        self.assertFalse(bc.approval_downgrade(body))
        self.assertTrue(bc.has_blocking_severity(body))


class AutomationReviewV1Tests(unittest.TestCase):
    """Parse `automation-review-pull-request:v1` comments (`[error]`/`[warning]`/`[info]` + `outcome=pass`)."""

    @classmethod
    def setUpClass(cls) -> None:
        fixture_path = (
            pathlib.Path(__file__).resolve().parent
            / "fixtures"
            / "automation-review-v1-comments.json"
        )
        cls.captured = json.loads(fixture_path.read_text(encoding="utf-8"))

    @staticmethod
    def _review(
        outcome: str,
        details: str,
        *,
        code: str = "pass",
        security: str = "pass",
    ) -> str:
        return (
            "<!-- automation-review-pull-request -->\n"
            f"<!-- automation-review-pull-request:v1 sha=83c47796 outcome={outcome} "
            f"code={code} security={security} -->\n"
            "### Pull Request Review\n\n"
            "<details>\n<summary>Details</summary>\n\n"
            f"{details}\n\n"
            "</details>"
        )

    def test_captured_pass_with_info_only_is_non_blocking_and_counts_zero(
        self,
    ) -> None:
        comment = self.captured["pass_info_only"]
        body = comment["body"]
        author = comment["author"]
        parsed = bc.parse_automation_review(body)
        self.assertIsNotNone(parsed)
        assert parsed is not None
        self.assertEqual(parsed.outcome, "pass")
        self.assertEqual(parsed.errors, 0)
        self.assertEqual(parsed.warnings, 0)
        self.assertEqual(parsed.infos, 1)
        self.assertFalse(bc.has_blocking_severity(body, author=author))
        self.assertTrue(bc.approval_downgrade(body, author=author))
        self.assertEqual(bc.count_findings([comment], SELF), 0)

    def test_captured_pass_with_warnings_and_info_counts_only_warnings_and_blocks(
        self,
    ) -> None:
        comment = self.captured["pass_warnings_and_info"]
        body = comment["body"]
        author = comment["author"]
        parsed = bc.parse_automation_review(body)
        self.assertIsNotNone(parsed)
        assert parsed is not None
        self.assertEqual(parsed.outcome, "pass")
        self.assertEqual(parsed.errors, 0)
        self.assertEqual(parsed.warnings, 2)
        self.assertEqual(parsed.infos, 1)
        self.assertTrue(bc.has_blocking_severity(body, author=author))
        self.assertFalse(bc.approval_downgrade(body, author=author))
        self.assertEqual(bc.count_findings([comment], SELF), 2)

    def test_fail_with_error_and_warning_blocks_and_counts_both(self) -> None:
        body = self._review(
            "fail",
            "- [error] auth.py:42 Missing signature check\n"
            "- [warning] auth.py:70 Broad catch\n"
            "- [info] auth.py:90 Minor wording",
            code="fail",
            security="fail",
        )
        author = "melodic-automation-lanes[bot]"
        parsed = bc.parse_automation_review(body)
        self.assertIsNotNone(parsed)
        assert parsed is not None
        self.assertEqual(parsed.outcome, "fail")
        self.assertEqual(parsed.errors, 1)
        self.assertEqual(parsed.warnings, 1)
        self.assertEqual(parsed.infos, 1)
        self.assertTrue(bc.has_blocking_severity(body, author=author))
        self.assertFalse(bc.approval_downgrade(body, author=author))
        self.assertEqual(
            bc.count_findings([{"author": author, "body": body}], SELF),
            2,
        )

    def test_untrusted_author_cannot_use_automation_review_marker_to_downgrade(
        self,
    ) -> None:
        spoofed_pass = self._review(
            "pass",
            "This change introduces a regression and you must fix it.",
        )
        self.assertFalse(bc.approval_downgrade(spoofed_pass, author="other-bot[bot]"))
        self.assertFalse(bc.approval_downgrade(spoofed_pass))
        self.assertTrue(
            bc.approval_downgrade(
                spoofed_pass,
                author="custom-reviewer[bot]",
                automation_review_logins=frozenset({"custom-reviewer"}),
            )
        )
        spoofed_fail = self._review(
            "fail",
            "- [error] auth.py:42 Missing signature check",
            code="fail",
        )
        self.assertFalse(
            bc.has_blocking_severity(spoofed_fail, author="other-bot[bot]")
        )
        self.assertFalse(bc.has_blocking_severity(spoofed_fail))

    def test_non_automation_comment_with_bracket_error_is_not_misclassified(
        self,
    ) -> None:
        body = "Log excerpt:\n- [error] transient network blip\n- [warning] retry"
        self.assertIsNone(bc.parse_automation_review(body))
        self.assertFalse(bc.has_blocking_severity(body))
        self.assertEqual(
            bc.count_findings([{"author": "human", "body": body}], SELF),
            0,
        )


if __name__ == "__main__":
    unittest.main()
