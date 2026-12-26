# test-scope: .github/scripts/lib/fixtures/standards-list-commits.json plugins/source-control/skills/babysit-prs/scripts/babysit_delta.py plugins/source-control/skills/babysit-prs/scripts/babysit_lease.py plugins/source-control/skills/babysit-prs/scripts/babysit_merge_prefilter.py plugins/source-control/skills/babysit-prs/scripts/guarded_mutation.py plugins/source-control/skills/babysit-prs/scripts/refresh_pr_branch.py plugins/source-control/skills/babysit-prs/scripts/tests/fixtures/review_evidence/probe_rerun_after_success.json plugins/source-control/skills/babysit-prs/scripts/tests/repo_config_fake.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_async.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_unattended.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_review_evidence.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_verify_evidence.py

from __future__ import annotations

import json
import pathlib
import sys
import unittest
from typing import Any
from unittest import mock

if str(_SCRIPTS_DIR := pathlib.Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))
if str(_TESTS_DIR := pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

import babysit_merge_policy as policy
import babysit_verify_evidence as ve
import test_babysit_verify_evidence as verify_tests
from babysit_verify_evidence_models import Evidence
from babysit_verify_evidence_reader import Reader


def _read_evidence(fake: verify_tests.FakeGitHub) -> Evidence:
    with verify_tests.github(fake):
        return Reader(verify_tests.REPO, "main", now=verify_tests.NOW).evidence(
            verify_tests.PR, verify_tests.HEAD, verify_tests.pull()
        )


class TheTrustedListMustBeTheJudgedOne(unittest.TestCase):
    def refusal(
        self,
        live: Any,
        copy: Any = verify_tests.LIST_V1,
        team: str = verify_tests.OPTED_IN,
        changed: str | None = None,
        **recorded: Any,
    ) -> str | None:
        fake = verify_tests.passing()
        fake.records[verify_tests.named(verify_tests.HEAD, "pass")] = (
            verify_tests.record(**recorded)
        )
        fake.team_yaml, fake.actors, fake.standards_actors = team, copy, live
        fake.standards_list_changed = changed
        with verify_tests.fresh_standards():
            return _read_evidence(fake).refusal

    def test_a_changed_list_is_stale_and_the_same_list_fresh(self) -> None:
        judged = ve.git_blob(json.dumps(verify_tests.LIST_V1).encode())
        self.assertEqual(
            self.refusal(verify_tests.LIST_V2, trusted_actors_blob=judged),
            ve.SPEC_CHANGED,
        )
        self.assertIsNone(
            self.refusal(verify_tests.LIST_V1, trusted_actors_blob=judged)
        )
        for malformed in (None, 7, judged.upper()):
            with self.subTest(malformed=malformed):
                self.assertEqual(
                    self.refusal(verify_tests.LIST_V1, trusted_actors_blob=malformed),
                    ve.SPEC_CHANGED,
                )

    def test_no_recorded_blob_stands_while_the_copy_is_there(self) -> None:
        self.assertIsNone(
            self.refusal(verify_tests.LIST_V2, changed="2026-10-20T00:00:00Z")
        )

    def test_no_recorded_blob_without_the_copy_is_judged_by_the_list_s_change_time(
        self,
    ) -> None:
        self.assertIsNone(
            self.refusal(
                verify_tests.LIST_V1, copy=None, changed="2026-10-01T00:00:00Z"
            )
        )
        self.assertIsNone(self.refusal(verify_tests.LIST_V1, copy=None))
        self.assertEqual(
            self.refusal(
                verify_tests.LIST_V1, copy=None, changed="2026-10-20T00:00:00Z"
            ),
            ve.SPEC_CHANGED,
        )
        self.assertEqual(
            self.refusal(
                verify_tests.LIST_V1, copy=None, changed=verify_tests.RUN_STARTED
            ),
            ve.SPEC_CHANGED,
        )

    def test_a_copy_the_tip_checkout_lacks_reads_no_contents_for_it(self) -> None:
        copy_reads = (
            f"repos/{verify_tests.REPO}/contents/{ve.TRUSTED_ACTORS_PATH}?ref={verify_tests.MAIN_SHA}",
            f"repos/{verify_tests.REPO}/contents?ref={verify_tests.MAIN_SHA}",
        )
        for lacks, expected_reads in ((True, []), (False, list(copy_reads))):
            with self.subTest(lacks=lacks):
                fake = verify_tests.passing()
                fake.records[verify_tests.named(verify_tests.HEAD, "pass")] = (
                    verify_tests.record()
                )
                fake.team_yaml, fake.actors, fake.standards_actors = (
                    verify_tests.OPTED_IN,
                    None,
                    verify_tests.LIST_V1,
                )
                fake.standards_list_changed = "2026-10-20T00:00:00Z"
                with (
                    verify_tests.fresh_standards(),
                    mock.patch.object(policy, "checkout_lacks", return_value=lacks),
                ):
                    self.assertEqual(_read_evidence(fake).refusal, ve.SPEC_CHANGED)
                reads = [c[-1] for c in fake.calls if c[-1] in copy_reads]
                self.assertEqual(reads, expected_reads)

    def test_a_repository_that_does_not_opt_in_compares_no_blob(self) -> None:
        stale = ve.git_blob(json.dumps(verify_tests.LIST_V2).encode())
        self.assertIsNone(
            self.refusal(verify_tests.LIST_V1, team="", trusted_actors_blob=stale)
        )

    def test_the_blob_is_git_s_object_id(self) -> None:
        self.assertEqual(ve.git_blob(b""), "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391")
        self.assertEqual(
            ve.git_blob(b"hello\n"), "ce013625030ba8dba906f756967f9e9ca394464a"
        )


if __name__ == "__main__":
    unittest.main()
