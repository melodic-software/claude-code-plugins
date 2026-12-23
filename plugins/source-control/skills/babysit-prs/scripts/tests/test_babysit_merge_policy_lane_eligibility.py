# test-scope: plugins/source-control/lib/parse-concern-value.sh plugins/source-control/lib/merge-holds.mjs
"""pr-merge lane eligibility, issue hold labels, and Refs issue tests."""

from __future__ import annotations

import dataclasses
import json
import pathlib
import subprocess
import sys
import unittest
from typing import Any

_TESTS_DIR = str(pathlib.Path(__file__).resolve().parent)
_SCRIPTS_DIR = str(pathlib.Path(__file__).resolve().parent.parent)
for _path in (_SCRIPTS_DIR, _TESTS_DIR):
    if _path not in sys.path:
        sys.path.insert(0, _path)

import babysit_merge_policy_fixtures as fixtures  # noqa: E402

fixtures.clear_git_env()

import babysit_merge_policy as policy  # noqa: E402
from babysit_merge_policy_config_read import read_config_at  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    HUMANS,
    IDENTITY,
    ISSUE,
    ISSUE_HOLDS,
    LANE_DENIED,
    LANE_PIPELINE,
    OPERATOR,
    REPO,
    SHA,
    GhFake,
    bot,
    config_fake,
    eligibility,
    eligibility_fake,
    refs_answer,
    user,
)
from babysit_merge_policy_issue_status import (  # noqa: E402
    IssueStatusReader,
    issue_hold_labels,
    issue_hold_refusal,
    seam_unset_holds,
    with_hold_roles,
)
from babysit_merge_policy_models import HOLD_STATES, IssueStatusConfig  # noqa: E402

MECHANICAL = "work-class: mechanical"


class _LaneEligibilityMixin(fixtures.LaneEligibilityBaseMixin):
    def eligibility(
        self, changed: int | None = None, holds: tuple[str, ...] = ISSUE_HOLDS
    ) -> Any:
        pr = {
            "number": 7,
            "base": {"sha": SHA},
            "changed_files": len(self.paths) if changed is None else changed,
        }
        return policy.lane_eligibility(
            REPO,
            7,
            pr=pr,
            denied_paths=LANE_DENIED,
            agent_identity=IDENTITY,
            permission=HUMANS,
            issue_holds=holds,
        )


class LaneEligibility(_LaneEligibilityMixin, unittest.TestCase):
    """The pr-merge lane's eligibility (merge-criterion plan, Design 1 and 2):
    a pull request the lanes App opened, not a fork or a dependency
    manager's, with exactly one closing issue in this repository and a diff
    touching no denied path, is fixed class C2. No `work-class:` label is
    read, on the issue or the pull request, but the trust hold
    (`trust_refusal`) still refuses an issue carrying a label naming untrusted
    work, or one a non-human removed; the verifier verdict, bound to that
    closing issue, is the merge criterion."""

    def test_a_lane_pr_whose_issue_has_no_class_label_is_eligible_as_c2(self) -> None:
        gh = self.fake()
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual((result.work_class, result.issue), ("C2", 41))
        calls = [" ".join(c) for c in gh.calls]
        self.assertEqual(sum(self.TIMELINE in c for c in calls), 1)
        self.assertFalse(any(self.COMMENTS in c for c in calls))

    def test_a_class_label_on_the_issue_or_the_pr_is_ignored(self) -> None:
        for labels in (
            ["work-class: scoped"],
            ["Work-Class: Structural"],
        ):
            with self.subTest(labels=labels):
                self.fake(labels=labels, pr_labels=["work-class: structural"])
                result = self.eligibility()
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.work_class, "C2")

    def test_an_issue_labeled_untrusted_refuses_in_any_spelling(self) -> None:
        for label in (
            "provenance: untrusted",
            "Work-Class: Untrusted_Provenance",
            "untrusted",
        ):
            with self.subTest(label=label):
                self.fake(labels=[MECHANICAL, label])
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "untrusted-provenance")

    def test_the_label_match_agrees_with_the_queue_step(self) -> None:
        table = json.loads(
            (
                pathlib.Path(__file__).parent / "fixtures/untrusted-labels.json"
            ).read_text(encoding="utf-8")
        )
        for want, labels in ((True, table["holds"]), (False, table["passes"])):
            for label in labels:
                with self.subTest(label=label):
                    self.assertIs(policy._untrusted(label), want)

    def test_the_trust_label_removed_by_a_non_human_refuses(self) -> None:
        def unlabeled(actor: dict[str, str], via: Any = None) -> dict[str, Any]:
            return {
                "event": "unlabeled",
                "label": {"name": "provenance: untrusted"},
                "actor": actor,
                "performed_via_github_app": via,
            }

        for event in (
            unlabeled({"login": IDENTITY, "type": "Bot"}),
            unlabeled({"login": OPERATOR, "type": "User"}, {"slug": "agent"}),
            unlabeled({"login": "reader", "type": "User"}),
        ):
            with self.subTest(event=event):
                self.fake(timeline=[event])
                self.assertEqual(
                    self.eligibility().reason,
                    "untrusted-provenance-removed-by-non-human",
                )
        self.fake(timeline=[unlabeled({"login": "maintainer", "type": "User"})])
        self.assertTrue(self.eligibility().eligible)

    def test_unreadable_labels_or_timeline_refuse(self) -> None:
        cut = self.issue_node(labels=[MECHANICAL])
        cut["labels"]["totalCount"] = 101
        self.fake(closing=[cut])
        self.assertEqual(self.eligibility().reason, "issue-labels-unreadable")
        self.fake(timeline=502)
        self.assertTrue(str(self.eligibility().reason).startswith("unreadable: "))

    def test_a_pr_the_lanes_app_did_not_open_is_ineligible(self) -> None:
        for author in (user(OPERATOR), bot("other-app")):
            with self.subTest(author["login"]):
                self.fake(author=author)
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, "not-lane-authored")

    def test_no_or_several_closing_issues_refuse(self) -> None:
        self.fake(closing=[])
        self.assertEqual(self.eligibility().reason, "linked-issues:0")
        self.fake(closing=[self.issue_node(), self.issue_node(number=42)])
        self.assertEqual(self.eligibility().reason, "linked-issues:2")

    def test_a_closing_issue_in_another_repository_refuses(self) -> None:
        self.fake(closing=[self.issue_node(repository="other/repo")])
        self.assertEqual(self.eligibility().reason, "linked-issue-other-repository")

    def test_a_denied_path_pr_refuses(self) -> None:
        for path in (
            ".github/workflows/x.yml",
            "docs/conventions/pr-pipeline.yaml",
            "plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py",
            ".claude/rules/x.md",
            "plugins/foo/skills/bar/SKILL.md",
            "plugins/foo/agents/baz.md",
        ):
            with self.subTest(path):
                self.fake(files=["docs/guide.md", path])
                result = self.eligibility()
                self.assertFalse(result.eligible)
                self.assertEqual(result.reason, f"denied-path:{path}")

    def test_the_live_config_denies_no_path(self) -> None:
        live = pathlib.Path(__file__).resolve().parents[6] / policy.CONFIG_PATH
        values = policy._concern_values(
            live.read_text(encoding="utf-8"),
            [("merge.diff-check.denied-paths", True)],
        )
        denied = tuple((values or {}).get("merge.diff-check.denied-paths", ()))
        self.assertEqual(denied, ())
        for path in (
            ".github/workflows/x.yml",
            "docs/conventions/pr-pipeline.yaml",
            "plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py",
            ".claude/rules/x.md",
            "plugins/foo/skills/bar/SKILL.md",
            "plugins/foo/agents/baz.md",
            "plugins/foo/hooks/hooks.json",
            "plugins/foo/.claude-plugin/plugin.json",
            "scripts/check-convention-yaml.sh",
            "plugins/source-control/scripts/source-control-babysit-merge",
        ):
            with self.subTest(path):
                self.fake(files=["docs/guide.md", path])
                result = policy.lane_eligibility(
                    REPO,
                    7,
                    pr={"number": 7, "base": {"sha": SHA}, "changed_files": 2},
                    denied_paths=denied,
                    agent_identity=IDENTITY,
                    issue_holds=ISSUE_HOLDS,
                )
                self.assertTrue(result.eligible, result.reason)
                self.assertEqual(result.work_class, "C2")

    def test_a_renamed_file_from_a_denied_path_refuses(self) -> None:
        gh = self.fake()
        gh.rest[self.FILES] = [
            {"filename": "docs/moved.md", "previous_filename": ".claude/old.md"}
        ]
        self.assertEqual(self.eligibility().reason, "denied-path:.claude/old.md")

    def test_a_file_listing_short_of_the_changed_count_refuses(self) -> None:
        self.fake()
        self.assertEqual(
            self.eligibility(changed=3001).reason, "changed-files-incomplete"
        )

    def test_no_denied_paths_configured_allows_any_path(self) -> None:
        self.fake(files=["plugins/source-control/skills/babysit-prs/scripts/x.py"])
        result = policy.lane_eligibility(
            REPO,
            7,
            pr={"number": 7, "base": {"sha": SHA}, "changed_files": 1},
            denied_paths=(),
            agent_identity=IDENTITY,
            issue_holds=ISSUE_HOLDS,
        )
        self.assertTrue(result.eligible, result.reason)

    def test_no_identity_trusts_no_author(self) -> None:
        self.fake()
        result = policy.lane_eligibility(
            REPO,
            7,
            pr={"number": 7, "base": {"sha": SHA}, "changed_files": 1},
            denied_paths=LANE_DENIED,
            agent_identity=None,
        )
        self.assertEqual(result.reason, "not-lane-authored")

    def test_a_pr_into_another_branch_refuses(self) -> None:
        self.fake(base_ref="release")
        self.assertEqual(self.eligibility().reason, "base-not-default:release")
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS),
            "base-not-default:release",
        )

    def test_an_unreadable_default_branch_refuses(self) -> None:
        gh = self.fake()
        gh.rest[f"repos/{REPO}"] = 502
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))
        reason = policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS)
        self.assertTrue(str(reason).startswith("unreadable:"))

    def test_the_enqueue_recheck_reads_the_closing_issue_again(self) -> None:
        def recheck(issue: int | None = 41) -> str | None:
            return policy.recheck_lane_issue(REPO, 7, issue=issue, holds=ISSUE_HOLDS)

        self.fake()
        self.assertIsNone(recheck())
        self.fake(labels=[])
        self.assertIsNone(recheck())
        self.fake(closing=[self.issue_node(number=42)])
        self.assertEqual(recheck(), "closing-issue-changed:41>42")
        self.fake(closing=[])
        self.assertEqual(recheck(), "linked-issues:0")
        self.fake(closing=[self.issue_node(repository="other/repo")])
        self.assertEqual(recheck(), "linked-issue-other-repository")
        self.fake()
        self.assertEqual(recheck(None), "closing-issue-changed:None>41")

    def test_each_configured_hold_on_the_issue_refuses_at_both_reads(self) -> None:
        for label in ISSUE_HOLDS:
            with self.subTest(label=label):
                self.fake(labels=["agent-ready", label.upper()])
                self.assertEqual(
                    self.eligibility().reason, f"closing-issue-held:{label}"
                )
                self.assertEqual(
                    policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS),
                    f"closing-issue-held:{label}",
                )

    def test_an_unheld_issue_passes_both_reads(self) -> None:
        self.fake(labels=["agent-ready", "priority: low"])
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertIsNone(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS)
        )

    def test_a_hold_on_a_refs_issue_refuses(self) -> None:
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            self.issue_node(labels=["needs-owner-decision"])
        )
        self.assertEqual(
            self.eligibility().reason, "closing-issue-held:needs-owner-decision"
        )

    def test_no_resolved_hold_label_refuses_at_both_reads(self) -> None:
        self.fake()
        self.assertEqual(
            self.eligibility(holds=()).reason, "closing-issue-holds-unresolved"
        )
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41),
            "closing-issue-holds-unresolved",
        )

    def test_issue_labels_read_short_refuse_at_the_recheck(self) -> None:
        node = self.issue_node(labels=["agent-ready"])
        node["labels"]["totalCount"] = 101
        self.fake(closing=[node])
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS),
            "issue-labels-unreadable",
        )


class IssueHoldLabels(fixtures.LaneEligibilityBaseMixin, unittest.TestCase):
    """#7783: the labels a lane pull request's linked issue holds it on are
    resolve-issue's `labels-absent`, read through the merge config reader,
    the hold role names and the tracker seam's hold labels."""

    def test_the_configured_list_joins_the_hold_set(self) -> None:
        text = (
            LANE_PIPELINE
            + "activities:\n  resolve-issue:\n    applies-when:\n"
            + "      labels-absent: [needs-human, needs-owner-decision, needs-reporter-info]\n"
        )
        config_fake(self, text)
        config = read_config_at(REPO, SHA)
        self.assertEqual(config.issue_holds, ISSUE_HOLDS)
        self.assertEqual(
            issue_hold_labels(config, ("awaiting",), ()),
            (*ISSUE_HOLDS, "awaiting", "needs-spec"),
        )

    ROLES = ("awaiting", "needs-human", "decide", "needs-owner-decision")

    def test_without_the_list_the_hold_role_names_hold(self) -> None:
        config_fake(self, LANE_PIPELINE)
        config = read_config_at(REPO, SHA)
        self.assertEqual(config.issue_holds, ())
        holds = issue_hold_labels(config, self.ROLES, ())
        self.assertEqual(holds, (*self.ROLES, "needs-reporter-info", "needs-spec"))
        for label in ("Awaiting", "needs-human", "Decide", "needs-owner-decision"):
            with self.subTest(label):
                self.assertEqual(
                    issue_hold_refusal(self.issue_node(labels=[label]), holds),
                    f"closing-issue-held:{label.casefold()}",
                )
        self.assertIsNone(
            issue_hold_refusal(self.issue_node(labels=["needs-review"]), holds)
        )

    def test_unresolved_hold_roles_refuse_even_with_the_list(self) -> None:
        for text in (
            LANE_PIPELINE,
            LANE_PIPELINE
            + "activities:\n  resolve-issue:\n    applies-when:\n"
            + "      labels-absent: [needs-human]\n",
        ):
            config_fake(self, text)
            config = read_config_at(REPO, SHA)
            for roles, labels in ((None, ()), ((), ()), (self.ROLES, None)):
                with self.subTest(text=text[-30:], roles=roles, labels=labels):
                    holds = issue_hold_labels(config, roles, labels)
                    self.assertEqual(holds, ())
                    self.assertEqual(
                        issue_hold_refusal(self.issue_node(labels=[]), holds),
                        "closing-issue-holds-unresolved",
                    )

    def test_a_listed_labels_absent_holds_the_binding_hold_labels_too(self) -> None:
        config_fake(
            self,
            LANE_PIPELINE
            + "activities:\n  resolve-issue:\n    applies-when:\n"
            + "      labels-absent: [blocked]\n",
        )
        config = read_config_at(REPO, SHA)

        def refusal(labels: tuple[str, ...], label: str) -> str | None:
            holds = issue_hold_labels(config, self.ROLES, labels)
            return issue_hold_refusal(self.issue_node(labels=[label]), holds)

        self.assertEqual(refusal(("on hold",), "On Hold"), "closing-issue-held:on hold")
        self.assertEqual(refusal(("on hold",), "blocked"), "closing-issue-held:blocked")
        self.assertIsNone(refusal(("on hold",), "needs-spec"))
        self.assertEqual(refusal((), "needs-spec"), "closing-issue-held:needs-spec")
        self.assertIsNone(refusal((), "needs-review"))

    def test_a_binding_hold_label_holds_only_while_the_work_status_is_unset(
        self,
    ) -> None:
        config_fake(
            self,
            LANE_PIPELINE
            + "activities:\n  resolve-issue:\n    applies-when:\n"
            + "      labels-absent: [blocked]\n",
        )
        pipeline = read_config_at(REPO, SHA)
        status = IssueStatusConfig(
            field_id=48484079,
            options=(("1", "agent-ready"),),
            labels=(("agent-ready", ("agent-ready",)),),
            order=("agent-ready",),
        )
        widened = with_hold_roles(
            status, self.ROLES, (), seam_unset_holds(pipeline, self.ROLES, ())
        )
        assert widened is not None
        states = {41: "agent-ready", 42: None}

        class FieldReads(IssueStatusReader):
            def __call__(self, number: int) -> str | None:
                return states[number]

        reader = FieldReads(REPO, widened)
        holds = issue_hold_labels(pipeline, self.ROLES, ())

        def refusal(label: str, number: int) -> str | None:
            issue = {**self.issue_node(labels=[label]), "number": number}
            return issue_hold_refusal(issue, holds, reader)

        self.assertIsNone(refusal("needs-spec", 41))
        self.assertEqual(refusal("needs-spec", 42), "closing-issue-held:needs-spec")
        self.assertEqual(refusal("blocked", 41), "closing-issue-held:blocked")
        self.assertEqual(refusal("Decide", 41), "closing-issue-held:decide")
        self.assertEqual(
            refusal("needs-owner-decision", 41),
            "closing-issue-held:needs-owner-decision",
        )

    def test_a_remapped_owner_decision_work_status_holds(self) -> None:
        config = IssueStatusConfig(
            field_id=48484079,
            options=(("1", "decide"), ("2", "agent-ready"), ("3", "needs-spec")),
            labels=(
                ("decide", ("decide",)),
                ("agent-ready", ("agent-ready",)),
                ("needs-spec", ("needs-spec",)),
            ),
            order=("decide", "needs-spec", "agent-ready"),
        )
        widened = with_hold_roles(config, self.ROLES, ())
        assert widened is not None
        self.assertEqual(widened.hold_states, (*HOLD_STATES, "awaiting", "decide"))
        states = {41: "decide", 42: "agent-ready", 43: "needs-spec"}

        class FieldReads(IssueStatusReader):
            def __call__(self, number: int) -> str | None:
                return states[number]

        reader = FieldReads(REPO, widened)
        issue = self.issue_node(labels=[])
        holds = self.ROLES
        self.assertEqual(
            issue_hold_refusal({**issue, "number": 41}, holds, reader),
            "closing-issue-held:decide",
        )
        self.assertIsNone(issue_hold_refusal({**issue, "number": 42}, holds, reader))
        self.assertEqual(
            issue_hold_refusal({**issue, "number": 43}, holds, reader),
            "closing-issue-held:needs-spec",
        )
        unwidened = FieldReads(REPO, config)
        self.assertIsNone(issue_hold_refusal({**issue, "number": 41}, holds, unwidened))

    def test_a_role_remapped_only_by_case_holds_its_work_status(self) -> None:
        config = IssueStatusConfig(
            field_id=48484079,
            options=(("1", "Needs-Owner-Decision"), ("2", "agent-ready")),
            labels=(("agent-ready", ("agent-ready",)),),
            order=("Needs-Owner-Decision", "agent-ready"),
        )
        widened = with_hold_roles(
            config, ("needs-human", "Needs-Owner-Decision", "needs-owner-decision"), ()
        )
        assert widened is not None
        self.assertIn("Needs-Owner-Decision", widened.hold_states)
        states = {41: "Needs-Owner-Decision", 42: "agent-ready"}

        class FieldReads(IssueStatusReader):
            def __call__(self, number: int) -> str | None:
                return states[number]

        reader = FieldReads(REPO, widened)
        issue = self.issue_node(labels=[])
        self.assertEqual(
            issue_hold_refusal({**issue, "number": 41}, self.ROLES, reader),
            "closing-issue-held:Needs-Owner-Decision",
        )
        self.assertIsNone(
            issue_hold_refusal({**issue, "number": 42}, self.ROLES, reader)
        )

    LISTED = IssueStatusConfig(
        field_id=48484079,
        options=(
            ("1", "decide"),
            ("2", "parked"),
            ("3", "needs-spec"),
            ("4", "agent-ready"),
        ),
        labels=(("agent-ready", ("agent-ready",)),),
        order=("decide", "parked", "needs-spec", "agent-ready"),
        hold_states=("needs-human", "needs-owner-decision", "needs-spec"),
    )

    def refusals(self, config: IssueStatusConfig) -> dict[str, str | None]:
        states = dict(enumerate(("decide", "parked", "needs-spec", "agent-ready")))

        class FieldReads(IssueStatusReader):
            def __call__(self, number: int) -> str | None:
                return states[number]

        reader = FieldReads(REPO, config)
        issue = self.issue_node(labels=[])
        return {
            state: issue_hold_refusal({**issue, "number": n}, self.ROLES, reader)
            for n, state in states.items()
        }

    def test_a_listed_block_holds_the_seam_default_role_states_too(self) -> None:
        widened = with_hold_roles(self.LISTED, self.ROLES, ())
        assert widened is not None
        self.assertEqual(
            self.refusals(widened),
            {
                "decide": "closing-issue-held:decide",
                "parked": None,
                "needs-spec": "closing-issue-held:needs-spec",
                "agent-ready": None,
            },
        )
        self.assertIsNone(self.refusals(self.LISTED)["decide"])

    def test_binding_hold_states_replace_the_seam_defaults(self) -> None:
        widened = with_hold_roles(self.LISTED, self.ROLES, ("parked",))
        assert widened is not None
        self.assertEqual(
            self.refusals(widened),
            {
                "decide": None,
                "parked": "closing-issue-held:parked",
                "needs-spec": "closing-issue-held:needs-spec",
                "agent-ready": None,
            },
        )

    def test_unresolved_roles_or_no_block_leave_the_status_as_is(self) -> None:
        self.assertIs(with_hold_roles(self.LISTED, None, ("parked",)), self.LISTED)
        self.assertIsNone(with_hold_roles(None, self.ROLES, ()))
        default = IssueStatusConfig(
            field_id=48484079, options=(), labels=(), order=("x",)
        )
        self.assertIs(
            with_hold_roles(default, ("needs-human", "needs-owner-decision"), ()),
            default,
        )

    def test_with_a_work_status_reader_a_mapped_hold_label_holds_nothing(self) -> None:
        config = policy.IssueStatusConfig(
            field_id=48484079,
            options=(("1", "needs-human"), ("2", "agent-ready")),
            labels=(
                ("needs-human", ("needs-human",)),
                ("agent-ready", ("agent-ready",)),
            ),
            order=("needs-human", "agent-ready"),
        )

        class FieldReads(policy.IssueStatusReader):
            def __call__(self, number: int) -> str | None:
                return states[number]

        states = {41: "agent-ready", 42: "needs-human", 43: None}
        reader = FieldReads(REPO, config)
        holds = ("needs-human", "attended")
        labeled = self.issue_node(labels=["needs-human"])
        self.assertIsNone(
            policy.issue_hold_refusal({**labeled, "number": 41}, holds, reader)
        )
        self.assertEqual(
            issue_hold_refusal({**labeled, "number": 43}, holds, reader),
            "closing-issue-held:needs-human",
            "with the Work status unset, the labels decide, as the seam reads them",
        )
        self.assertIsNone(
            issue_hold_refusal(
                {**self.issue_node(labels=[]), "number": 43}, holds, reader
            )
        )
        self.assertEqual(
            policy.issue_hold_refusal({**labeled, "number": 42}, holds, reader),
            "closing-issue-held:needs-human",
        )
        attended = self.issue_node(labels=["attended"])
        self.assertEqual(
            policy.issue_hold_refusal({**attended, "number": 41}, holds, reader),
            "closing-issue-held:attended",
        )

    def test_the_stricter_config_holds_on_both_sides_lists(self) -> None:
        base = policy.PipelineConfig(
            SHA, "C2", "pr-merge", IDENTITY, None, (), None, issue_holds=("a",)
        )
        main = dataclasses.replace(base, base_sha="b" * 40, issue_holds=("b", "a"))
        self.assertEqual(policy.stricter_config(base, main).issue_holds, ("a", "b"))


class RefsIssueEligibility(_LaneEligibilityMixin, unittest.TestCase):
    """Owner decision 2026-10-23: a pull request that closes no issue and
    names one with a plain `Refs: #<n>` line is read as if that issue closed
    it. The expected numbers are the ones each body names."""

    def refs_calls(self, gh: GhFake) -> int:
        return sum("query PolicyRefsIssue" in " ".join(c) for c in gh.calls)

    def test_a_lane_pr_naming_one_issue_with_refs_is_eligible(self) -> None:
        gh = self.fake(closing=[], body="Refs: #41\n\n## Summary\n\nPart one.")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        result = self.eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual((result.work_class, result.issue), ("C2", 41))
        self.assertIsNone(
            policy.recheck_lane_issue(REPO, 7, issue=41, holds=ISSUE_HOLDS)
        )

    def test_hidden_refs_lines_name_nothing(self) -> None:
        for body in (
            "<!-- Refs: #41 -->",
            "<!--\nRefs: #41",
            "```\nRefs: #41\n```",
            "~~~~\nRefs: #41\n~~~\n~~~~",
            "````md\nRefs: #41",
            "    Refs: #41",
            "> Refs: #41",
            "Fixes nothing. Refs: #41",
        ):
            with self.subTest(body=body):
                gh = self.fake(closing=[], body=body)
                self.assertEqual(self.eligibility().reason, "linked-issues:0")
                self.assertEqual(self.refs_calls(gh), 0)

    def test_a_refs_line_after_a_closed_fence_counts(self) -> None:
        gh = self.fake(closing=[], body="```\nRefs: #9\n```\r\nRefs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        result = self.eligibility()
        self.assertEqual((result.reason, result.issue), (None, 41))

    def test_another_repository_or_several_issues_refuse(self) -> None:
        for body, reason in (
            ("Refs: other/repo#41", "refs-line-not-plain"),
            ("Refs: https://github.com/other/repo/issues/41", "refs-line-not-plain"),
            ("Refs: #41, #42", "refs-line-not-plain"),
            ("refs: #41", "refs-line-not-plain"),
            ("Refs: #41\nRefs: other/repo#42", "refs-line-not-plain"),
            ("Refs: #41\n\nRefs: #42", "refs-issues:2"),
        ):
            with self.subTest(body=body):
                gh = self.fake(closing=[], body=body)
                self.assertEqual(self.eligibility().reason, reason)
                self.assertEqual(self.refs_calls(gh), 0)
        gh = self.fake(closing=[], body="Refs: #41\nRefs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        self.assertEqual(self.eligibility().issue, 41)

    def test_a_refs_number_that_is_a_pull_request_or_moved_refuses(self) -> None:
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(pulls=(41,))
        self.assertEqual(self.eligibility().reason, "refs-not-an-issue")
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            self.issue_node(repository="other/repo")
        )
        self.assertEqual(self.eligibility().reason, "linked-issue-other-repository")
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = 502
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))

    def test_a_refs_number_that_names_nothing_refuses_as_no_issue(self) -> None:
        gh = self.fake(closing=[], body="Refs: #99999")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node())
        self.assertEqual(self.eligibility().reason, "refs-not-an-issue")
        self.assertTrue(policy.no_issue_here("refs-not-an-issue"))
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41), "refs-not-an-issue"
        )
        for errors in (
            [{"type": "NOT_FOUND", "path": ["repository"]}],
            [
                {"type": "NOT_FOUND", "path": ["repository", "issueOrPullRequest"]},
                {"type": "INTERNAL"},
            ],
            [{"type": "RATE_LIMITED", "path": ["repository", "issueOrPullRequest"]}],
        ):
            with self.subTest(errors=errors):
                gh = self.fake(closing=[], body="Refs: #99999")
                answer = {
                    "data": {"repository": {"issueOrPullRequest": None}},
                    "errors": errors,
                }
                gh.graphql["PolicyRefsIssue"] = subprocess.CompletedProcess(
                    [], 1, json.dumps(answer), "gh: error"
                )
                self.assertTrue(self.eligibility().reason.startswith("unreadable:"))
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = {}
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))
        gh = self.fake(closing=[], body="Refs: #41")
        gh.graphql["PolicyRefsIssue"] = {"repository": {"issueOrPullRequest": None}}
        self.assertTrue(self.eligibility().reason.startswith("unreadable:"))

    def test_a_closing_issue_wins_over_refs(self) -> None:
        gh = self.fake(body="Refs: #42")
        result = self.eligibility()
        self.assertEqual((result.reason, result.issue), (None, 41))
        self.assertEqual(self.refs_calls(gh), 0)
        self.fake(
            closing=[self.issue_node(), self.issue_node(number=42)], body="Refs: #41"
        )
        self.assertEqual(self.eligibility().reason, "linked-issues:2")
        self.fake(closing=[self.issue_node(repository="other/repo")], body="Refs: #41")
        self.assertEqual(self.eligibility().reason, "linked-issue-other-repository")

    def test_the_enqueue_recheck_reads_the_refs_line_again(self) -> None:
        gh = self.fake(closing=[], body="Refs: #42")
        gh.graphql["PolicyRefsIssue"] = refs_answer(self.issue_node(number=42))
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41), "closing-issue-changed:41>42"
        )
        self.fake(closing=[], body="<!-- Refs: #41 -->")
        self.assertEqual(
            policy.recheck_lane_issue(REPO, 7, issue=41), "linked-issues:0"
        )

    def test_the_worker_tier_reads_the_trust_hold_and_claim_from_the_refs_issue(
        self,
    ) -> None:
        def refs_issue(label: str) -> dict[str, Any]:
            return {
                "number": ISSUE,
                "lastEditedAt": None,
                "author": user(OPERATOR),
                "repository": {"nameWithOwner": REPO},
                "labels": {"totalCount": 1, "nodes": [{"name": label}]},
            }

        gh = eligibility_fake(self, issues=[], pr={"body": f"Refs: #{ISSUE}"})
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            refs_issue("work-class: structural")
        )
        timeline = gh.rest[f"repos/{REPO}/issues/{ISSUE}/timeline?per_page=100"]
        timeline[0]["label"]["name"] = "work-class: structural"
        timeline[0]["actor"] = {"login": "agent-lanes[bot]", "type": "Bot"}
        result = eligibility()
        self.assertTrue(result.eligible, result.reason)
        self.assertEqual(result.issue, ISSUE)
        gh.graphql["PolicyRefsIssue"] = refs_answer(refs_issue("provenance: untrusted"))
        self.assertEqual(eligibility().reason, "untrusted-provenance")

    def test_an_unclaimed_refs_issue_is_refused_claim_missing(self) -> None:
        gh = eligibility_fake(self, issues=[], pr={"body": f"Refs: #{ISSUE}"})
        gh.graphql["PolicyRefsIssue"] = refs_answer(
            {
                "number": ISSUE,
                "lastEditedAt": None,
                "author": user(OPERATOR),
                "repository": {"nameWithOwner": REPO},
                "labels": {
                    "totalCount": 1,
                    "nodes": [{"name": "work-class: mechanical"}],
                },
            }
        )
        gh.rest[f"repos/{REPO}/issues/{ISSUE}/comments?per_page=100"] = []
        self.assertEqual(eligibility().reason, "claim-missing")


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
