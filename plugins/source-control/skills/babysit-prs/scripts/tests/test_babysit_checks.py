# test-scope: lib/fixtures/gh-reads-checks/*
from __future__ import annotations

import argparse
import json
import pathlib
import shutil
import sys
import tempfile
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_checks as checks
import babysit_gh as gh
import pr_queue_snapshot as snapshot
import babysit_gh_transport as gh_transport  # noqa: E402

CORPUS = pathlib.Path(__file__).resolve().parents[6] / "lib/fixtures/gh-reads-checks"
REPO = "melodic-software/claude-code-plugins"
GH_BUCKET_CATEGORY = {
    "pass": "success",
    "skipping": "success",
    "fail": "failing",
    "cancel": "failing",
    "pending": "pending",
}


def _run(**over: object) -> dict[str, object]:
    return {"__typename": "CheckRun", "name": "check", "status": "COMPLETED", **over}


def _classified(**fields: object) -> dict[str, Any]:
    [check] = checks.classify_checks([fields])["checks"]
    return check


def replay_rollup(case: str, edit: str = "") -> list[dict[str, Any]]:
    """`rest_check_rollup` over one recorded commit, `gh_json` serving its pages."""
    folder = CORPUS / case

    def pages(read: str) -> list[Any]:
        answers = []
        page = 1
        while (folder / f"{read}-{page}.json").is_file():
            edited = folder / f"{read}-{page}.edit-{edit}.json"
            path = (
                edited if edit and edited.is_file() else folder / f"{read}-{page}.json"
            )
            answers.append(json.loads(path.read_text(encoding="utf-8")))
            page += 1
        return answers

    def gh_json(args: list[str], *_: Any) -> Any:
        if args[-2:] != ["--paginate", "--slurp"]:
            raise AssertionError(f"a read of one page only: {args}")
        for marker, read in (
            ("/actions/runs?", "runs"),
            ("/check-runs?", "check-runs"),
            ("/status?", "status"),
        ):
            if marker in args[1]:
                return pages(read)
        raise AssertionError(f"unexpected read: {args}")

    sha = json.loads((folder / "status-1.json").read_text(encoding="utf-8"))["sha"]
    with mock.patch.object(gh_transport, "gh_json", side_effect=gh_json):
        return gh.rest_check_rollup(REPO, sha)


def _by_name(classified: dict[str, Any], name: str) -> list[tuple[str, str, str]]:
    return sorted(
        (check["workflow_name"], check["event"], check["category"])
        for check in classified["checks"]
        if check["name"] == name
    )


class RecordedCorpusTests(unittest.TestCase):
    """Recorded GitHub answers (lib/fixtures/gh-reads-checks) through the REST rollup."""

    def test_every_check_gets_the_category_of_gh_pr_checks_bucket(self) -> None:
        for case in ("rerun", "pr-head"):
            with self.subTest(case=case):
                oracle = json.loads(
                    (CORPUS / case / "gh-pr-checks.json").read_text(encoding="utf-8")
                )
                classified = checks.classify_checks(replay_rollup(case))
                self.assertEqual(
                    sorted(
                        (c["name"], c["workflow_name"], c["event"], c["category"])
                        for c in classified["checks"]
                    ),
                    sorted(
                        (
                            o["name"],
                            o["workflow"],
                            o["event"],
                            GH_BUCKET_CATEGORY[o["bucket"]],
                        )
                        for o in oracle
                    ),
                )

    def test_the_newest_runs_skip_stands_over_an_older_runs_later_cancellation(
        self,
    ) -> None:
        classified = checks.classify_checks(replay_rollup("startup-failure"))
        self.assertEqual(
            _by_name(classified, "Mark Lanes"),
            [("PR Require Checks", "pull_request", "success")],
        )
        self.assertNotIn("Mark Lanes", classified["failing"])

    def test_two_apps_posting_one_check_name_stay_two_checks(self) -> None:
        classified = checks.classify_checks(
            replay_rollup("startup-failure", "app-gitguardian")
        )
        self.assertEqual(
            _by_name(classified, "CI Status"),
            [
                ("PR Require Checks", "pull_request", "failing"),
                ("PR Require Checks", "pull_request", "failing"),
            ],
        )
        self.assertEqual(classified["failing"].count("CI Status"), 2)

    def test_a_check_run_past_the_first_100_workflow_runs_keeps_its_workflow(
        self,
    ) -> None:
        classified = checks.classify_checks(replay_rollup("main-push-events"))
        self.assertIn(
            (
                "PR Review Main #20779 e23f600f01ffbd5709917043f42fe64253e2dd6a",
                "workflow_run",
                "success",
            ),
            _by_name(classified, "Report Review Counts"),
        )
        self.assertEqual(
            _by_name(classified, "Run Eval Subscription / Run Eval"),
            [("PR Run Plugin Evals", "workflow_dispatch", "failing")],
        )

    def test_classify_checks_keeps_every_output_key_and_check_field(self) -> None:
        classified = checks.classify_checks(replay_rollup("rerun"))
        self.assertEqual(
            set(classified),
            {
                "total",
                "success",
                "failing",
                "pending",
                "failing_identities",
                "pending_identities",
                "checks",
            },
        )
        read_downstream = {
            "name",
            "id",
            "type",
            "category",
            "effective_state",
            "status",
            "conclusion",
            "state",
            "details_url",
            "target_url",
            "workflow_name",
            "event",
            "created_at",
        }
        for check in classified["checks"]:
            self.assertLessEqual(read_downstream, set(check), check["name"])
        self.assertEqual(classified["total"], len(classified["checks"]))


class JqSpawnTests(unittest.TestCase):
    def setUp(self) -> None:
        checks.ROLLUP_MEMO.clear()
        self.addCleanup(checks.ROLLUP_MEMO.clear)
        patcher = mock.patch.object(
            checks.subprocess, "run", wraps=checks.subprocess.run
        )
        self.run_spy = patcher.start()
        self.addCleanup(patcher.stop)

    def test_many_rollups_classify_in_one_jq_process(self) -> None:
        results = checks.classify_many(
            [
                [_run(name="a", conclusion="FAILURE")],
                [],
                [_run(name="b", conclusion="SUCCESS"), _run(name="c", status="QUEUED")],
                [
                    _run(
                        name="d", conclusion="FAILURE", startedAt="2026-01-01T00:00:00Z"
                    ),
                    _run(
                        name="d", conclusion="SUCCESS", startedAt="2026-01-02T00:00:00Z"
                    ),
                ],
            ]
        )
        self.assertEqual(self.run_spy.call_count, 1)
        self.assertEqual(
            [(r["failing"], r["pending"], r["success"]) for r in results],
            [(["a"], [], 0), ([], [], 0), ([], ["c"], 1), ([], [], 1)],
        )

    def test_one_rollup_classified_twice_runs_jq_once(self) -> None:
        rollup = [_run(name="ci", conclusion="FAILURE")]
        first = checks.classify_checks(rollup)
        first["checks"][0]["category"] = "success"
        first["stuck"] = []
        second = checks.classify_checks(rollup)
        self.assertEqual(self.run_spy.call_count, 1)
        self.assertEqual(second["failing"], ["ci"])
        self.assertEqual(second["checks"][0]["category"], "failing")
        self.assertNotIn("stuck", second)

    def test_a_queue_snapshot_classifies_every_pr_in_one_jq_process(self) -> None:
        result = _queue_snapshot(
            {
                1: [_run(name="a", conclusion="FAILURE")],
                2: [
                    _run(name="b", conclusion="SUCCESS"),
                    _run(name="c", status="QUEUED"),
                ],
                3: [],
                4: [_run(name="d", conclusion="FAILURE")],
            },
            unreadable=3,
        )
        self.assertEqual(self.run_spy.call_count, 1)
        self.assertEqual(
            [
                (pr["number"], pr["checks"]["failing"], pr["checks"]["pending"])
                for pr in result["prs"]
            ],
            [(1, ["a"], []), (2, [], ["c"]), (4, ["d"], [])],
        )
        self.assertEqual(result["errors"], [f"{REPO}#3: view failed"])

    def test_a_failed_batch_classifies_each_pr_alone_holding_only_its_failure(
        self,
    ) -> None:
        _use_rule(
            self,
            'if .[0].name == "b" then error("broken rule") '
            'else [{i: 0, bucket: (if .[0].name == "a" then "fail" else "pending" end)}] end',
        )
        result = _queue_snapshot(
            {1: [_run(name="a")], 2: [_run(name="b")], 3: [_run(name="c")]}
        )
        self.assertEqual(
            [
                len(call.kwargs["input"].splitlines())
                for call in self.run_spy.call_args_list
            ],
            [3, 1, 1, 1],
            "one batch jq run over all three PRs, then one run per PR",
        )
        self.assertEqual(
            [
                (pr["number"], pr["checks"]["failing"], pr["checks"]["pending"])
                for pr in result["prs"]
            ],
            [(1, ["a"], []), (3, [], ["c"])],
            "the PRs whose own classification succeeds keep their own result",
        )
        [error] = result["errors"]
        self.assertTrue(error.startswith(f"{REPO}#2: "), error)
        self.assertIn("jq", error)
        self.assertFalse(result["complete"])
        self.assertEqual(snapshot.exit_code_for(result), 1)


def _use_rule(test: unittest.TestCase, program: str) -> None:
    folder = tempfile.TemporaryDirectory()
    test.addCleanup(folder.cleanup)
    rule = pathlib.Path(folder.name) / "check-rollup.jq"
    rule.write_text(program, encoding="utf-8")
    patcher = mock.patch.object(checks, "CHECK_ROLLUP_RULE", rule)
    patcher.start()
    test.addCleanup(patcher.stop)


def _queue_snapshot(
    rollups: dict[int, list[dict[str, object]]], unreadable: int | None = None
) -> dict[str, Any]:
    """A queue `build_snapshot` over one PR per rollup, `unreadable` failing to load."""

    def view_pr(repo: str, number: int) -> dict[str, Any]:
        if number == unreadable:
            raise RuntimeError("view failed")
        return {
            "repo": repo,
            "number": number,
            "state": "OPEN",
            "author": {"login": "someone"},
            "headRefName": f"branch-{number}",
            "headRefOid": f"{number:040x}",
            "labels": [],
            "reviews": [],
            "statusCheckRollup": rollups[number],
        }

    args = argparse.Namespace(
        pr=None,
        owners="melodic-software",
        author=None,
        self_logins="someone-else",
        extra_self_logins=None,
        write_state=False,
        limit=100,
        repo=None,
    )
    with (
        tempfile.TemporaryDirectory() as args.state_dir,
        mock.patch.object(gh, "resolve_authors", return_value=[]),
        mock.patch.object(
            gh, "discover_prs", return_value=([(REPO, n) for n in rollups], [])
        ),
        mock.patch.object(gh, "view_pr", side_effect=view_pr),
        mock.patch.object(gh, "fetch_issue_comments", return_value=[]),
        mock.patch.object(gh, "rest_hydrate_reviews"),
        mock.patch.object(gh, "fetch_unresolved_review_comments", return_value=[]),
        mock.patch.object(gh, "find_open_prs_for_head_ref", return_value=[]),
        mock.patch.object(
            snapshot, "repo_classify_config", side_effect=lambda c, a, r: c
        ),
    ):
        return snapshot.build_snapshot(args)


class JqProbeTests(unittest.TestCase):
    def setUp(self) -> None:
        checks.jq_path.cache_clear()
        checks.ROLLUP_MEMO.clear()
        self.addCleanup(checks.jq_path.cache_clear)
        self.addCleanup(checks.ROLLUP_MEMO.clear)

    def test_without_jq_classification_raises_a_notice_naming_jq(self) -> None:
        with (
            mock.patch.object(checks.shutil, "which", return_value=None),
            self.assertRaises(RuntimeError) as caught,
        ):
            checks.classify_checks([_run(name="ci", status="IN_PROGRESS")])
        self.assertIn("jq", str(caught.exception))

    def test_jq_is_looked_up_once_per_process(self) -> None:
        with mock.patch.object(
            checks.shutil, "which", return_value=shutil.which("jq")
        ) as which:
            checks.classify_checks([_run(name="a", conclusion="SUCCESS")])
            checks.classify_checks([_run(name="b", conclusion="SUCCESS")])
        self.assertEqual(which.call_count, 1)

    def test_an_empty_rollup_needs_no_jq(self) -> None:
        with mock.patch.object(checks.shutil, "which", return_value=None):
            self.assertEqual(checks.classify_checks([])["total"], 0)

    def test_a_failing_rule_raises_rather_than_reporting_pending(self) -> None:
        _use_rule(self, 'error("broken rule")')
        with self.assertRaises(RuntimeError):
            checks.classify_checks([_run(name="ci", conclusion="FAILURE")])

    def test_a_failing_rule_raises_for_the_whole_batch_naming_jq(self) -> None:
        _use_rule(self, 'if .[0].name == "b" then error("broken rule") else [] end')
        with self.assertRaises(RuntimeError) as caught:
            checks.classify_many([[_run(name="a")], [_run(name="b")]])
        self.assertIn("jq", str(caught.exception))

    def test_a_bucket_outside_the_rules_vocabulary_raises(self) -> None:
        _use_rule(self, '[{i: 0, bucket: "unknown"}]')
        with self.assertRaises(RuntimeError):
            checks.classify_checks([_run(name="ci", conclusion="FAILURE")])

    def test_a_winner_index_past_the_rows_raises(self) -> None:
        _use_rule(self, '[{i: length, bucket: "pass"}]')
        with self.assertRaises(RuntimeError):
            checks.classify_checks([_run(name="ci", conclusion="FAILURE")])


class CategoryTests(unittest.TestCase):
    def test_each_state_maps_to_its_category(self) -> None:
        cases = {
            "failing": ("FAILURE", "CANCELLED", "STALE", "TIMED_OUT", "ERROR"),
            "success": ("SUCCESS", "NEUTRAL", "SKIPPED"),
        }
        for category, states in cases.items():
            for state in states:
                with self.subTest(state=state):
                    self.assertEqual(
                        _classified(**_run(conclusion=state))["category"], category
                    )
        for status in ("IN_PROGRESS", "QUEUED", "SOMETHING_UNKNOWN"):
            with self.subTest(status=status):
                self.assertEqual(
                    _classified(**_run(status=status))["category"], "pending"
                )
        self.assertEqual(_classified(**_run())["category"], "pending")

    def test_status_context_uses_its_state_not_conclusion(self) -> None:
        check = _classified(
            __typename="StatusContext",
            context="gate",
            state="PENDING",
            conclusion="SUCCESS",
        )
        self.assertEqual(check["type"], "StatusContext")
        self.assertEqual(check["name"], "gate")
        self.assertEqual(check["effective_state"], "PENDING")
        self.assertEqual(check["category"], "pending")

    def test_check_run_prefers_conclusion_over_status(self) -> None:
        check = _classified(
            __typename="CheckRun", name="ci", status="COMPLETED", conclusion="FAILURE"
        )
        self.assertEqual(check["effective_state"], "FAILURE")
        self.assertEqual(check["category"], "failing")

    def test_a_conclusion_without_a_status_is_a_completed_run(self) -> None:
        check = _classified(__typename="CheckRun", name="ci", conclusion="SUCCESS")
        self.assertEqual(check["category"], "success")


class DedupeIdentityTests(unittest.TestCase):
    def test_status_context_is_never_merged_with_same_named_check_run(self) -> None:
        result = checks.classify_checks(
            [
                {
                    "__typename": "CheckRun",
                    "name": "codex-review",
                    "conclusion": "SUCCESS",
                },
                {
                    "__typename": "StatusContext",
                    "context": "codex-review",
                    "state": "PENDING",
                    "targetUrl": "",
                },
            ]
        )
        self.assertEqual(result["total"], 2)
        self.assertEqual(result["success"], 1)
        self.assertEqual(result["pending"], ["codex-review"])
        self.assertEqual(
            result["pending_identities"],
            [{"type": "StatusContext", "name": "codex-review", "workflow_name": ""}],
        )

    def test_latest_run_per_identity_wins(self) -> None:
        result = checks.classify_checks(
            [
                _run(
                    name="test",
                    conclusion="FAILURE",
                    workflowName="wf",
                    completedAt="2026-01-01T00:00:00Z",
                ),
                _run(
                    name="test",
                    conclusion="SUCCESS",
                    workflowName="wf",
                    completedAt="2026-01-02T00:00:00Z",
                ),
            ]
        )
        self.assertEqual(result["total"], 1)
        self.assertEqual(result["failing"], [])
        self.assertEqual(result["success"], 1)

    def test_workflow_name_disambiguates_same_named_checks(self) -> None:
        result = checks.classify_checks(
            [
                _run(
                    name="test",
                    conclusion="FAILURE",
                    workflowName="alpha",
                    completedAt="2026-01-01T00:00:00Z",
                ),
                _run(
                    name="test",
                    conclusion="SUCCESS",
                    workflowName="beta",
                    completedAt="2026-01-02T00:00:00Z",
                ),
            ]
        )
        self.assertEqual(result["total"], 2)
        self.assertEqual(result["failing"], ["test"])
        self.assertEqual(result["success"], 1)

    def test_event_keeps_push_and_pull_request_runs_of_one_workflow_apart(self) -> None:
        result = checks.classify_checks(
            [
                _run(
                    name="test",
                    conclusion="FAILURE",
                    workflowName="wf",
                    event="push",
                    completedAt="2026-01-01T00:00:00Z",
                ),
                _run(
                    name="test",
                    conclusion="SUCCESS",
                    workflowName="wf",
                    event="pull_request",
                    completedAt="2026-01-02T00:00:00Z",
                ),
            ]
        )
        self.assertEqual(result["total"], 2)
        self.assertEqual(result["failing"], ["test"])

    def test_missing_timestamp_falls_back_to_list_order(self) -> None:
        result = checks.classify_checks(
            [
                _run(name="test", conclusion="FAILURE", workflowName="wf"),
                _run(name="test", conclusion="SUCCESS", workflowName="wf"),
            ]
        )
        self.assertEqual(result["total"], 1)
        self.assertEqual(result["success"], 1)


class SummarizedStateTests(unittest.TestCase):
    def test_failing_beats_pending_beats_success(self) -> None:
        checks_list = [
            {"category": "success"},
            {"category": "pending"},
            {"category": "failing"},
        ]
        self.assertEqual(checks.summarized_state(checks_list), "failing")
        self.assertEqual(checks.summarized_state(checks_list[:2]), "pending")
        self.assertEqual(checks.summarized_state(checks_list[:1]), "success")

    def test_empty_rollup_is_absent(self) -> None:
        self.assertEqual(checks.summarized_state([]), "absent")


class PersistedIdentityValidationTests(unittest.TestCase):
    def test_valid_identities_round_trip_to_keys(self) -> None:
        keys = checks.persisted_check_identity_keys(
            [{"type": "CheckRun", "name": "ci", "workflow_name": "wf"}], "field"
        )
        self.assertEqual(keys, {("CheckRun", "ci", "wf")})

    def test_non_array_fails_closed(self) -> None:
        with self.assertRaises(ValueError):
            checks.persisted_check_identity_keys({"not": "array"}, "field")

    def test_missing_key_fails_closed(self) -> None:
        with self.assertRaises(ValueError):
            checks.persisted_check_identity_keys(
                [{"type": "CheckRun", "name": "ci"}], "field"
            )

    def test_empty_type_or_name_fails_closed(self) -> None:
        with self.assertRaises(ValueError):
            checks.persisted_check_identity_keys(
                [{"type": "", "name": "ci", "workflow_name": ""}], "field"
            )


GEN = "2026-07-10T00:00:00Z"
OLD_TS = "2026-07-09T00:00:00Z"
NOW_TS = "2026-07-10T00:00:00Z"
THRESHOLD = 1800.0


_norm = _classified


class NormalizeCreatedAtTests(unittest.TestCase):
    def test_check_run_created_at_from_started_at(self) -> None:
        normalized = checks.normalize_check(
            {"__typename": "CheckRun", "name": "x", "startedAt": OLD_TS}
        )
        self.assertEqual(normalized["created_at"], OLD_TS)

    def test_status_context_created_at_from_created_at(self) -> None:
        normalized = checks.normalize_check(
            {
                "__typename": "StatusContext",
                "context": "x",
                "state": "PENDING",
                "createdAt": OLD_TS,
            }
        )
        self.assertEqual(normalized["created_at"], OLD_TS)


class ClassifyStuckChecksTests(unittest.TestCase):
    def _stuck(self, rows: list[dict[str, object]], merge_state: str = "UNSTABLE"):
        return checks.classify_stuck_checks(
            rows, GEN, merge_state=merge_state, age_threshold_seconds=THRESHOLD
        )

    def test_only_fires_under_unstable(self) -> None:
        orphan = _norm(
            __typename="StatusContext", context="x", state="PENDING", targetUrl=""
        )
        self.assertEqual(self._stuck([orphan], merge_state="CLEAN"), [])
        self.assertEqual(self._stuck([orphan], merge_state="BLOCKED"), [])

    def test_orphaned_status_is_not_age_gated(self) -> None:
        orphan = _norm(
            __typename="StatusContext",
            context="codex-review",
            state="PENDING",
            targetUrl="",
            createdAt=NOW_TS,
        )
        stuck = self._stuck([orphan])
        self.assertEqual([s["class"] for s in stuck], [checks.STUCK_ORPHANED_STATUS])
        self.assertEqual(stuck[0]["name"], "codex-review")
        self.assertEqual(stuck[0]["type"], "StatusContext")

    def test_stuck_queued_is_age_gated(self) -> None:
        young = _norm(
            __typename="CheckRun", name="build", status="QUEUED", startedAt=NOW_TS
        )
        old = _norm(
            __typename="CheckRun", name="build", status="QUEUED", startedAt=OLD_TS
        )
        self.assertEqual(self._stuck([young]), [])
        stuck = self._stuck([old])
        self.assertEqual([s["class"] for s in stuck], [checks.STUCK_QUEUED])
        self.assertGreater(stuck[0]["age_seconds"], THRESHOLD)

    def test_queued_without_start_time_is_unflagged(self) -> None:
        no_ts = _norm(__typename="CheckRun", name="build", status="QUEUED")
        self.assertEqual(self._stuck([no_ts]), [])

    def test_never_settling_pending_past_threshold(self) -> None:
        old = _norm(
            __typename="StatusContext",
            context="ext",
            state="PENDING",
            targetUrl="https://ci.example/run",
            createdAt=OLD_TS,
        )
        stuck = self._stuck([old])
        self.assertEqual([s["class"] for s in stuck], [checks.STUCK_NEVER_SETTLING])
        self.assertEqual(stuck[0]["target_url"], "https://ci.example/run")

    def test_never_settling_in_progress_check_run_past_threshold(self) -> None:
        old = _norm(
            __typename="CheckRun",
            name="integration",
            status="IN_PROGRESS",
            startedAt=OLD_TS,
        )
        stuck = self._stuck([old])
        self.assertEqual([s["class"] for s in stuck], [checks.STUCK_NEVER_SETTLING])
        self.assertGreater(stuck[0]["age_seconds"], THRESHOLD)

    def test_orphaned_status_without_inception_has_null_age(self) -> None:
        orphan = _norm(
            __typename="StatusContext", context="ext", state="PENDING", targetUrl=""
        )
        stuck = self._stuck([orphan])
        self.assertEqual([s["class"] for s in stuck], [checks.STUCK_ORPHANED_STATUS])
        self.assertIsNone(stuck[0]["age_seconds"])

    def test_settled_and_success_checks_are_never_stuck(self) -> None:
        failed = _norm(
            __typename="CheckRun",
            name="build",
            status="COMPLETED",
            conclusion="FAILURE",
            startedAt=OLD_TS,
        )
        passed = _norm(
            __typename="CheckRun",
            name="build",
            status="COMPLETED",
            conclusion="SUCCESS",
            startedAt=OLD_TS,
        )
        self.assertEqual(self._stuck([failed, passed]), [])


if __name__ == "__main__":
    unittest.main()
