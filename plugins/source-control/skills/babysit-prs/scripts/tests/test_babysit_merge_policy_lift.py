# test-scope: plugins/source-control/lib/parse-concern-value.sh
"""Demotion lift recording and shared post-merge demotion change tests."""

from __future__ import annotations

import json
import pathlib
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
import babysit_merge_policy_gh as policy_gh  # noqa: E402
from babysit_merge_policy_fixtures import (  # noqa: E402
    CONFIG_SHA,
    DEMOTION_BODY,
    ENABLED_AT,
    IDENTITY,
    MAIN_SHA,
    MAIN_TIP,
    OPERATOR,
    REPO,
    REVERT_BODY,
    GhFake,
    RawText,
    bot,
    demotion_fake,
    gate,
    read_demotion,
    user,
)

READ_BACK_BODY = (
    "<!-- babysit-merge-demotion sha=" + "b" * 40 + " signal=read-back -->\n\n"
    "The post-merge check found a `read-back` failure after an unattended merge.\n\n"
    "- Pull request: https://github.com/owner/repo/pull/5\n"
    "- Merge commit: `" + "b" * 40 + "`"
)


CANARY_BODY = DEMOTION_BODY.replace("dispatch", "canary")


CANARY_BLOCK_BODY = (
    CANARY_BODY
    + "\n\n"
    + policy.lift_block([("f.py", b"gone one"), ("f.py", b"gone two")])
)


FIX_MERGE = "e" * 40


PULL_HEAD = "f" * 40


def pin(sha: str = PULL_HEAD, **fields: Any) -> dict[str, Any]:
    """The agent identity's unedited pin comment, posted before the merge."""
    return {
        "author": bot("agent-lanes"),
        "body": f"<!-- babysit-merge-pin sha={sha} -->\nThe unattended merge path enqueued it.",
        "createdAt": "2026-10-13T08:00:00Z",
        "lastEditedAt": None,
    } | fields


def merged_pull(
    number: int = 7, comments: list[dict[str, Any]] = (), **fields: Any
) -> dict[str, Any]:
    return {
        "__typename": "PullRequest",
        "number": number,
        "merged": True,
        "mergedAt": "2026-10-13T09:00:00Z",
        "baseRefName": "main",
        "headRefOid": PULL_HEAD,
        "mergeCommit": {"oid": FIX_MERGE},
        "repository": {"nameWithOwner": REPO},
        "comments": {"pageInfo": {"hasNextPage": False}, "nodes": list(comments)},
    } | fields


def lift_answer(
    references: list[dict[str, Any]] = (),
    pull: dict[str, Any] | None = None,
    comments: list[dict[str, Any]] = (),
    reference: dict[str, Any] | None = None,
) -> dict[str, Any]:
    issue = {
        "timelineItems": {
            "pageInfo": {"hasNextPage": False},
            "nodes": [
                {"actor": bot("agent-lanes"), "referencedAt": "2026-10-13T08:00:00Z"}
                | (reference or {})
                | {"source": p}
                for p in references
            ],
        },
        "comments": {"pageInfo": {"hasNextPage": False}, "nodes": list(comments)},
    }
    return {"repository": {"issue": issue} | ({"pullRequest": pull} if pull else {})}


class RecordLift(unittest.TestCase):
    """A revert or read-back record lifts on its own evidence (#11022's
    decision of 2026-11-02): (1) a read-back record's pull request reads back
    after all (the identity's unedited pin, posted no later than the merge,
    names the head that merged); (2) a pull request that references the
    record merges into main after it, and for a read-back record that pull
    request's own read-back holds. A canary or revert record also lifts once
    the content its lift block names is back on main, and a canary record on
    a referencing merge holding that content (or, when nothing was deleted, a
    green canary run there). Until then it holds."""

    def setUp(self) -> None:
        patcher = mock.patch.object(policy_config, "pin_holds", return_value=True)
        patcher.start()
        self.addCleanup(patcher.stop)

    def fake(self, body: str, lift: dict[str, Any], tip: str = FIX_MERGE) -> GhFake:
        gh = demotion_fake(self, body=body, state="OPEN", timelineItems={"nodes": []})
        gh.graphql["PolicyRecordLift"] = lift
        gh.rest[f"repos/{REPO}/git/ref/heads/main"] = {"object": {"sha": tip}}
        gh.rest[f"repos/{REPO}/contents/f.py?ref={'b' * 40}"] = 404
        return gh

    def lifted(self, result: Any, at: str) -> None:
        self.assertFalse(result.active, result.reason)
        self.assertEqual(result.cleared_at, datetime.fromisoformat(at))

    def test_a_merged_referencing_pull_request_lifts_a_revert_record(self) -> None:
        self.fake(REVERT_BODY, lift_answer([merged_pull()]))
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_revert_record_holds_without_a_qualifying_merge(self) -> None:
        for name, pull in (
            ("not merged", merged_pull(merged=False, mergedAt=None, mergeCommit=None)),
            ("merged before the record", merged_pull(mergedAt="2026-10-12T09:00:00Z")),
            ("into another branch", merged_pull(baseRefName="release")),
            (
                "in another repository",
                merged_pull(repository={"nameWithOwner": "fork/repo"}),
            ),
            ("an issue, not a pull request", {"__typename": "Issue", "number": 7}),
        ):
            with self.subTest(name):
                self.fake(REVERT_BODY, lift_answer([pull]))
                self.assertEqual(read_demotion().reason, "#9 open")
        with self.subTest("no reference"):
            self.fake(REVERT_BODY, lift_answer())
            self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_merge_commit_off_mains_history_holds(self) -> None:
        for status in ("behind", "diverged"):
            with self.subTest(status):
                gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]), tip=MAIN_TIP)
                gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {
                    "status": status
                }
                self.assertEqual(read_demotion().reason, "#9 open")
        gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]), tip=MAIN_TIP)
        gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {"status": "ahead"}
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_only_a_trusted_reference_made_before_the_merge_lifts(self) -> None:
        green = {
            "conclusion": "success",
            "event": "push",
            "head_sha": FIX_MERGE,
            "head_branch": "main",
            "head_repository": {"full_name": REPO},
        }
        canary_runs = (
            f"repos/{REPO}/actions/workflows/post-merge-detect-silent-revert.yml/runs"
            f"?head_sha={FIX_MERGE}&event=push&status=success&per_page=100"
        )
        empty_canary = CANARY_BODY + "\n" + policy.lift_block([])
        for body in (REVERT_BODY, empty_canary):
            for name, reference, lifts in (
                ("the identity, before the merge", {}, True),
                ("a person with write access", {"actor": user(OPERATOR)}, True),
                ("a person who can only read", {"actor": user("reader")}, False),
                ("an outside account", {"actor": user("stranger")}, False),
                ("another bot", {"actor": bot("renovate")}, False),
                ("no actor", {"actor": None}, False),
                (
                    "the identity, after the merge",
                    {"referencedAt": "2026-10-13T10:00:00Z"},
                    False,
                ),
            ):
                with self.subTest(body=body.split(" -->")[0], reference=name):
                    gh = self.fake(
                        body, lift_answer([merged_pull()], reference=reference)
                    )
                    gh.rest[canary_runs] = {"workflow_runs": [green]}
                    self.assertEqual(not read_demotion().active, lifts)

    def test_the_earliest_qualifying_merge_is_the_clear(self) -> None:
        later = merged_pull(8, mergedAt="2026-10-14T09:00:00Z")
        self.fake(REVERT_BODY, lift_answer([later, merged_pull()]))
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_revert_record_closed_by_the_referencing_pull_request_lifts(self) -> None:
        gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]))
        record = gh.graphql["PolicyDemotionRecords"]["repository"]["i9"]
        record |= {
            "state": "CLOSED",
            "timelineItems": {
                "nodes": [
                    {
                        "createdAt": "2026-10-13T09:00:00Z",
                        "actor": bot("agent-lanes"),
                        "closer": {"__typename": "PullRequest"},
                    }
                ]
            },
        }
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_read_back_record_lifts_when_its_pull_request_reads_back(self) -> None:
        own = merged_pull(5, [pin()], mergeCommit={"oid": "b" * 40})
        self.fake(READ_BACK_BODY, lift_answer(pull=own))
        self.lifted(read_demotion(), "2026-10-12T10:00:00Z")

    def test_a_read_back_record_follows_the_pin_hold(self) -> None:
        own = merged_pull(5, [pin("9" * 40)], mergeCommit={"oid": "b" * 40})
        for held in (True, False):
            with self.subTest(pin_hold=held):
                self.fake(READ_BACK_BODY, lift_answer(pull=own))
                with mock.patch.object(
                    policy_config, "pin_holds", return_value=held
                ) as read:
                    result = read_demotion()
                read.assert_called_once_with(REPO)
                if held:
                    self.assertTrue(result.active)
                else:
                    self.lifted(result, "2026-10-12T10:00:00Z")

    def test_a_read_back_record_lifts_on_a_rung_pin(self) -> None:
        for rung in ("C2", "C3"):
            with self.subTest(rung):
                body = f"<!-- babysit-merge-pin sha={PULL_HEAD} rung={rung} -->\nThe unattended merge path enqueued it."
                own = merged_pull(5, [pin(body=body)], mergeCommit={"oid": "b" * 40})
                self.fake(READ_BACK_BODY, lift_answer(pull=own))
                self.lifted(read_demotion(), "2026-10-12T10:00:00Z")

    def test_a_read_back_record_holds_while_its_pull_request_does_not_read_back(
        self,
    ) -> None:
        for name, comments, fields in (
            ("no pin", [], {}),
            ("an edited pin", [pin(lastEditedAt="2026-10-13T08:30:00Z")], {}),
            (
                "a pin posted after the merge",
                [pin(createdAt="2026-10-13T10:00:00Z")],
                {},
            ),
            ("a pin naming another head", [pin("9" * 40)], {}),
            ("a newer pin naming another head", [pin(), pin("9" * 40)], {}),
            ("someone else's pin", [pin(author=user(OPERATOR))], {}),
            (
                "a User owning the App's bare slug",
                [pin(author=user("agent-lanes"))],
                {},
            ),
            ("another merge commit", [pin()], {"mergeCommit": {"oid": "9" * 40}}),
            (
                "more comments than read",
                [pin()],
                {"comments": {"pageInfo": {"hasNextPage": True}, "nodes": [pin()]}},
            ),
        ):
            with self.subTest(name):
                own = merged_pull(5, comments, mergeCommit={"oid": "b" * 40}) | fields
                self.fake(READ_BACK_BODY, lift_answer(pull=own))
                self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_read_back_record_lifts_on_a_referencing_merge_that_reads_back(
        self,
    ) -> None:
        own = merged_pull(5, [], mergeCommit={"oid": "b" * 40})
        self.fake(
            READ_BACK_BODY, lift_answer([merged_pull(comments=[pin()])], pull=own)
        )
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")

    def test_a_read_back_record_holds_on_a_referencing_merge_without_a_read_back(
        self,
    ) -> None:
        own = merged_pull(5, [], mergeCommit={"oid": "b" * 40})
        self.fake(
            READ_BACK_BODY,
            lift_answer([merged_pull(comments=[pin("9" * 40)])], pull=own),
        )
        self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_record_a_non_human_edited_never_lifts(self) -> None:
        edits = {
            "totalCount": 2,
            "nodes": [
                {
                    "editedAt": "2026-10-12T10:30:00Z",
                    "deletedAt": None,
                    "editor": bot("renovate"),
                    "diff": REVERT_BODY,
                },
                {
                    "editedAt": "2026-10-12T10:00:00Z",
                    "deletedAt": None,
                    "editor": bot("agent-lanes"),
                    "diff": REVERT_BODY,
                },
            ],
        }
        gh = demotion_fake(
            self,
            body=REVERT_BODY,
            state="OPEN",
            timelineItems={"nodes": []},
            lastEditedAt="2026-10-12T10:30:00Z",
            userContentEdits=edits,
        )
        gh.graphql["PolicyRecordLift"] = lift_answer([merged_pull()])
        self.assertEqual(read_demotion().reason, "#9 open")
        self.assertFalse(
            [c for c in gh.calls if any("PolicyRecordLift" in a for a in c)]
        )

    def test_a_canary_record_without_a_lift_block_never_lifts(self) -> None:
        gh = self.fake(CANARY_BODY, lift_answer([merged_pull()]))
        self.assertEqual(read_demotion().reason, "#9 open")
        self.assertFalse([c for c in gh.calls if c[:2] != ["api", "graphql"]])

    def content(self, gh: GhFake, ref: str, text: Any) -> None:
        """`f.py` at `ref`, read raw: its text, or an HTTP status."""
        gh.rest[f"repos/{REPO}/contents/f.py?ref={ref}"] = (
            text if isinstance(text, int) else RawText(text)
        )

    def test_a_canary_record_lifts_once_its_content_is_back_on_main(self) -> None:
        for name, text, lifts in (
            ("every deleted line back", "keep\ngone one\ngone two\n", True),
            ("back with a line moved", "gone two\nother\ngone one\n", True),
            ("one line still missing", "keep\ngone one\n", False),
            ("the file absent", 404, False),
        ):
            with self.subTest(name):
                gh = self.fake(CANARY_BLOCK_BODY, lift_answer())
                self.content(gh, FIX_MERGE, text)
                result = read_demotion()
                self.assertEqual(not result.active, lifts)
                if lifts:
                    self.lifted(result, "2026-10-12T10:00:00Z")
                else:
                    self.assertEqual(result.reason, "#9 open")

    def test_a_line_deleted_twice_must_be_back_twice(self) -> None:
        body = CANARY_BODY + "\n" + policy.lift_block([("f.py", b"x"), ("f.py", b"x")])
        for text, lifts in (("x\n", False), ("x\ny\nx\n", True)):
            with self.subTest(text):
                gh = self.fake(body, lift_answer())
                self.content(gh, FIX_MERGE, text)
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_canary_record_lifts_on_a_referencing_merge_with_its_content(
        self,
    ) -> None:
        gh = self.fake(CANARY_BLOCK_BODY, lift_answer([merged_pull()]), tip=MAIN_TIP)
        self.content(gh, MAIN_TIP, "keep\n")
        self.content(gh, FIX_MERGE, "gone one\ngone two\n")
        gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {"status": "ahead"}
        self.lifted(read_demotion(), "2026-10-13T09:00:00Z")
        self.content(gh, FIX_MERGE, "keep\n")
        self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_filers_comment_carries_the_block_of_a_record_filed_without(self) -> None:
        block = policy.lift_block([("f.py", b"gone one")])
        for name, author, edited, lifts in (
            ("the alert's", bot("github-actions"), None, True),
            ("the identity's", bot("agent-lanes"), None, True),
            ("an edited one", bot("github-actions"), "2026-10-13T00:00:00Z", False),
            ("a person's", user(OPERATOR), None, False),
        ):
            with self.subTest(name):
                comment = {"author": author, "body": block, "lastEditedAt": edited}
                gh = self.fake(CANARY_BODY, lift_answer(comments=[comment]))
                self.content(gh, FIX_MERGE, "gone one\n")
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_canary_record_that_deleted_nothing_lifts_on_a_green_canary(self) -> None:
        body = CANARY_BODY + "\n" + policy.lift_block([])
        runs = (
            f"repos/{REPO}/actions/workflows/post-merge-detect-silent-revert.yml/runs"
        )
        listing = f"{runs}?head_sha={FIX_MERGE}&event=push&status=success&per_page=100"
        green = {
            "conclusion": "success",
            "event": "push",
            "head_sha": FIX_MERGE,
            "head_branch": "main",
            "head_repository": {"full_name": REPO},
        }
        for name, answer, lifts in (
            ("a green canary at the merge", {"workflow_runs": [green]}, True),
            ("none", {"workflow_runs": []}, False),
            (
                "a failed one",
                {"workflow_runs": [green | {"conclusion": "failure"}]},
                False,
            ),
            ("unreadable", 502, False),
        ):
            with self.subTest(name):
                gh = self.fake(body, lift_answer([merged_pull()]))
                gh.rest[listing] = answer
                self.assertEqual(not read_demotion().active, lifts)
        with self.subTest("no referencing merge"):
            self.fake(body, lift_answer())
            self.assertEqual(read_demotion().reason, "#9 open")

    def test_a_lane_closed_record_stays_lifted_at_the_commit_it_was_found_at(
        self,
    ) -> None:
        closed = {
            "state": "CLOSED",
            "timelineItems": {
                "nodes": [
                    {
                        "createdAt": "2026-10-14T00:00:00Z",
                        "actor": bot("github-actions"),
                        "closer": None,
                    }
                ]
            },
        }
        evidence = policy.lift_evidence(FIX_MERGE) + "\nThis record lifted."
        for name, comments, lifts in (
            (
                "the lane's evidence comment",
                [
                    {
                        "author": bot("github-actions"),
                        "body": evidence,
                        "lastEditedAt": None,
                    }
                ],
                True,
            ),
            ("no evidence comment", [], False),
            (
                "a person's evidence comment",
                [{"author": user(OPERATOR), "body": evidence, "lastEditedAt": None}],
                False,
            ),
            (
                "an edited one",
                [
                    {
                        "author": bot("github-actions"),
                        "body": evidence,
                        "lastEditedAt": "2026-10-15T00:00:00Z",
                    }
                ],
                False,
            ),
        ):
            with self.subTest(name):
                gh = self.fake(
                    CANARY_BLOCK_BODY, lift_answer(comments=comments), tip=MAIN_TIP
                )
                gh.graphql["PolicyDemotionRecords"]["repository"]["i9"] |= closed
                self.content(gh, MAIN_TIP, "keep\ngone one\n")
                self.content(gh, FIX_MERGE, "gone one\ngone two\n")
                gh.rest[f"repos/{REPO}/compare/{FIX_MERGE}...{MAIN_TIP}"] = {
                    "status": "ahead"
                }
                gh.rest[f"repos/{REPO}/compare/{'b' * 40}...{FIX_MERGE}"] = {
                    "status": "ahead"
                }
                result = read_demotion()
                self.assertEqual(not result.active, lifts)
                if lifts:
                    self.lifted(result, "2026-10-12T10:00:00Z")
                else:
                    self.assertEqual(result.reason, "#9 closed-by-non-human")

    def test_a_copy_the_deletion_left_behind_is_not_a_restore(self) -> None:
        body = REVERT_BODY + "\n\n" + policy.lift_block([("f.py", b"moved")])
        for name, at_record, at_tip, lifts in (
            ("only the copy the revert left", "moved\n", "moved\n", False),
            ("one copy beyond it", "moved\n", "moved\nx\nmoved\n", True),
            ("absent at the record, back at the tip", 404, "moved\n", True),
        ):
            with self.subTest(name):
                gh = self.fake(body, lift_answer())
                self.content(gh, "b" * 40, at_record)
                self.content(gh, FIX_MERGE, at_tip)
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_final_newline_is_no_restored_blank_line(self) -> None:
        body = REVERT_BODY + "\n\n" + policy.lift_block([("f.py", b"")])
        for name, at_tip, lifts in (
            ("only a final newline", "a\n", False),
            ("a blank line between lines", "a\n\nb\n", True),
        ):
            with self.subTest(name):
                gh = self.fake(body, lift_answer())
                self.content(gh, "b" * 40, 404)
                self.content(gh, FIX_MERGE, at_tip)
                self.assertEqual(not read_demotion().active, lifts)

    def test_a_revert_record_lifts_once_the_reverted_lines_are_back(self) -> None:
        body = REVERT_BODY + "\n\n" + policy.lift_block([("f.py", b"gone one")])
        for text, lifts in (("gone one\n", True), ("other\n", False)):
            with self.subTest(text):
                gh = self.fake(body, lift_answer())
                self.content(gh, FIX_MERGE, text)
                self.assertEqual(not read_demotion().active, lifts)

    CULPRIT = "4" * 40
    SECOND_CULPRIT = "5" * 40
    BEFORE_RECORD = "c" * 40
    ACK_AT = f"repos/{REPO}/contents/scripts/silent-revert-acknowledged.txt?ref="
    CULPRIT_LINE = (
        f"\n- Pull request: https://github.com/owner/repo/pull/5 (commit `{CULPRIT}`)"
    )
    COMMITS_ANSWER = json.loads(
        (
            pathlib.Path(__file__).parent / "fixtures/commits/until_per_page_1.json"
        ).read_text(encoding="utf-8")
    )

    def acknowledged(self, gh: GhFake, at_tip: Any, at_record: Any = 404) -> None:
        """The ack file at main's tip and at main when the record was filed:
        its text, or an HTTP status. main when the record was filed is the
        captured commits answer naming `BEFORE_RECORD`."""
        gh.rest[
            f"repos/{REPO}/commits?sha={FIX_MERGE}&until=2026-10-12T09:59:59Z&per_page=1"
        ] = [self.COMMITS_ANSWER[0] | {"sha": self.BEFORE_RECORD}]
        for ref, text in ((FIX_MERGE, at_tip), (self.BEFORE_RECORD, at_record)):
            gh.rest[self.ACK_AT + ref] = (
                text if isinstance(text, int) else RawText(text)
            )

    def test_a_canary_record_lifts_once_main_acknowledges_its_culprit(self) -> None:
        for body in (CANARY_BODY, CANARY_BLOCK_BODY):
            with self.subTest(body=body.split("\n\n")[-1][:20]):
                gh = self.fake(body + self.CULPRIT_LINE, lift_answer())
                self.acknowledged(
                    gh, f"# cleared\n{self.CULPRIT}  #5 whitespace-only reformat\n"
                )
                self.lifted(read_demotion(), "2026-10-12T10:00:00Z")

    def test_a_canary_record_holds_without_a_new_acknowledgment_of_its_culprit(
        self,
    ) -> None:
        row = f"{self.CULPRIT}  #5 whitespace-only reformat\n"
        for name, at_tip, at_record in (
            ("no row", "# cleared\n" + "9" * 40 + "  another\n", 404),
            ("a row for another commit", "9" * 40 + "  another\n", 404),
            ("an abbreviated row", f"{self.CULPRIT[:12]}  #5 reformat\n", 404),
            ("no ack file", 404, 404),
            ("a row already on main when the record was filed", row, row),
        ):
            with self.subTest(name):
                gh = self.fake(CANARY_BODY + self.CULPRIT_LINE, lift_answer())
                self.acknowledged(gh, at_tip, at_record)
                self.assertEqual(read_demotion().reason, "#9 open")
                self.assertIn(
                    ["api", self.ACK_AT + FIX_MERGE], [c[:2] for c in gh.calls]
                )

    def test_a_canary_record_lifts_only_once_every_culprit_is_newly_acknowledged(
        self,
    ) -> None:
        line = (
            f"\n- Pull request: https://github.com/owner/repo/pull/5 (commit "
            f"`{self.CULPRIT}`), https://github.com/owner/repo/pull/6 (commit "
            f"`{self.SECOND_CULPRIT}`)"
        )
        first = f"{self.CULPRIT}  #5 whitespace-only reformat\n"
        both = first + f"{self.SECOND_CULPRIT}  #6 whitespace-only reformat\n"
        for name, at_tip, at_record, lifts in (
            ("both acknowledged since the record", both, 404, True),
            ("only one acknowledged", first, 404, False),
            ("one already acknowledged when the record was filed", both, first, False),
        ):
            with self.subTest(name):
                gh = self.fake(CANARY_BODY + line, lift_answer())
                self.acknowledged(gh, at_tip, at_record)
                result = read_demotion()
                self.assertEqual(not result.active, lifts)
                if lifts:
                    self.lifted(result, "2026-10-12T10:00:00Z")
                else:
                    self.assertEqual(result.reason, "#9 open")

    def test_a_non_canary_record_never_reads_the_acknowledgments(self) -> None:
        gh = self.fake(REVERT_BODY + self.CULPRIT_LINE, lift_answer())
        self.acknowledged(gh, f"{self.CULPRIT}  #5 whitespace-only reformat\n")
        self.assertEqual(read_demotion().reason, "#9 open")
        self.assertFalse([c for c in gh.calls if c[1].startswith(self.ACK_AT)])

    def test_a_failed_or_truncated_read_holds(self) -> None:
        truncated = lift_answer([merged_pull()])
        truncated["repository"]["issue"]["timelineItems"]["pageInfo"]["hasNextPage"] = (
            True
        )
        for name, lift in (("failed", 502), ("past 100 references", truncated)):
            with self.subTest(name):
                self.fake(REVERT_BODY, lift)
                self.assertEqual(read_demotion().reason, "#9 open")
        with self.subTest("main's tip"):
            gh = self.fake(REVERT_BODY, lift_answer([merged_pull()]))
            gh.rest[f"repos/{REPO}/git/ref/heads/main"] = 502
            self.assertEqual(read_demotion().reason, "#9 open")


class DemotionChanged(unittest.TestCase):
    """`_demotion_changed`: an issue updated since the answer counts only
    when `read_demotion` could count it as a record. That is a known record,
    or a record filer's issue whose body carries the marker now, or that may
    have been edited since it was opened (`updated_at` differs from
    `created_at`, or either is unreadable), so an earlier revision could."""

    OPENED = "2026-10-24T07:00:33Z"

    def changed(self, issue: dict[str, Any], records: tuple[int, ...] = ()) -> bool:
        answer = policy.SharedPostMerge(
            main_sha=MAIN_SHA,
            config_sha=CONFIG_SHA,
            identity=IDENTITY,
            self_logins=frozenset(),
            lane_merges_only=True,
            computed_at=datetime.fromisoformat(self.OPENED),
            demotion=policy.Demotion(False, None, records),
            floor=datetime.fromisoformat(ENABLED_AT),
            gate=gate(),
        )
        with mock.patch.object(policy_gh, "_get", return_value=(200, [issue])):
            return policy._demotion_changed("owner", "repo", answer, IDENTITY)

    def filed(self, **fields: Any) -> dict[str, Any]:
        """A fresh, unedited issue `github-actions[bot]` opened, no marker."""
        issue = {
            "number": 93,
            "user": {"login": "github-actions[bot]"},
            "body": "Scheduled report",
            "state": "open",
            "created_at": self.OPENED,
            "updated_at": self.OPENED,
        }
        issue.update(fields)
        return {k: v for k, v in issue.items() if v is not None}

    def test_a_fresh_unedited_filer_issue_without_the_marker_is_unchanged(
        self,
    ) -> None:
        self.assertFalse(self.changed(self.filed()))
        self.assertFalse(self.changed(self.filed(user={"login": IDENTITY})))
        self.assertFalse(self.changed(self.filed(body="")))

    def test_a_filer_issue_with_the_marker_is_changed(self) -> None:
        self.assertTrue(self.changed(self.filed(body=DEMOTION_BODY)))

    def test_a_filer_issue_touched_since_it_was_opened_is_changed(self) -> None:
        self.assertTrue(self.changed(self.filed(updated_at="2026-10-24T07:05:00Z")))

    def test_a_filer_issue_without_readable_timestamps_is_changed(self) -> None:
        for fields in (
            {"created_at": None},
            {"updated_at": None},
            {"created_at": None, "updated_at": None},
            {"updated_at": "not a time"},
            {"created_at": "2026-10-24T07:00:33"},
        ):
            with self.subTest(fields=fields):
                self.assertTrue(self.changed(self.filed(**fields)))

    def test_a_known_record_updated_is_changed(self) -> None:
        known = self.filed(user={"login": OPERATOR}, number=12)
        self.assertTrue(self.changed(known, records=(12,)))
        self.assertTrue(self.changed(self.filed(number=12), records=(12,)))


def setUpModule() -> None:
    fixtures.start_policy_module()


def tearDownModule() -> None:
    fixtures.stop_policy_module()
