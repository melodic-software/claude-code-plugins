from __future__ import annotations

import pathlib
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_checks as checks
import babysit_delta as delta
import babysit_state as state

CONFIG = delta.ClassifyConfig(allowed_owners=frozenset({"owner"}))


def snapshot_pr(
    repo: str, number: int, comments: list[dict[str, object]] | None = None
) -> dict[str, object]:
    pr = {
        "repo": repo,
        "number": number,
        "url": "u",
        "title": "t",
        "state": "OPEN",
        "author": {"login": "someone", "__typename": "User"},
        "headRefName": "f",
        "headRefOid": "a" * 40,
        "baseRefName": "main",
        "headRepository": {"nameWithOwner": repo},
        "headRepositoryOwner": {"login": repo.split("/")[0]},
        "isCrossRepository": False,
        "isDraft": False,
        "maintainerCanModify": True,
        "baseRepositoryArchived": False,
        "mergeStateStatus": "CLEAN",
        "mergeable": "MERGEABLE",
        "reviewDecision": "",
        "reviews": [],
        "latestReviews": [],
        "comments": comments or [],
        "statusCheckRollup": [],
        "updatedAt": "2026-07-09T00:00:00Z",
    }
    return delta.classify_pr(pr, None, "2026-07-10T00:00:00Z", config=CONFIG)


def make_snapshot(
    prs: list[dict[str, object]],
    *,
    mode: str = "queue",
    errors: list[str] | None = None,
    generated_at: str = "2026-07-10T00:00:00Z",
) -> dict[str, object]:
    return {
        "mode": mode,
        "generated_at": generated_at,
        "errors": errors or [],
        "prs": prs,
    }


def save(path: pathlib.Path, snapshot: dict[str, object], **kw: object) -> None:
    state.save_state(path, snapshot, recommend_cadence=delta.recommend_cadence, **kw)


class ResolveStateDirTests(unittest.TestCase):
    def test_empty_or_missing_is_rejected(self) -> None:
        for value in (None, "", "   "):
            with self.subTest(value=value), self.assertRaises(ValueError):
                state.resolve_state_dir(value)

    def test_filesystem_root_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            state.resolve_state_dir("/")

    def test_ordinary_path_resolves(self) -> None:
        self.assertTrue(str(state.resolve_state_dir("./sub")).endswith("sub"))


class SchemaAndCorruptionTests(unittest.TestCase):
    def test_missing_file_cold_starts(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            self.assertEqual(state.load_state(path), {"schema_version": 1, "prs": {}})

    def test_foreign_schema_version_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            path.write_text('{"schema_version": 999, "prs": {}}', encoding="utf-8")
            with self.assertRaises(RuntimeError):
                state.load_state(path)

    def test_corrupt_json_is_quarantined_and_cold_starts(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            path.write_text("{ not valid json", encoding="utf-8")
            result = state.load_state(path)
            self.assertEqual(result, {"schema_version": 1, "prs": {}})
            siblings = [
                p.name for p in path.parent.iterdir() if p.name.endswith(".corrupt")
            ]
            self.assertEqual(len(siblings), 1)

    def test_a_file_that_is_not_utf8_is_quarantined(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            path.write_bytes(b"\xff\xfe")
            self.assertEqual(state.load_state(path), {"schema_version": 1, "prs": {}})
            self.assertFalse(path.exists())

    def test_every_write_stamps_the_schema_version(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(path, make_snapshot([snapshot_pr("owner/a", 1)]))
            self.assertEqual(state.load_state(path)["schema_version"], 1)


class ScopedClobberTests(unittest.TestCase):
    def test_scoped_complete_run_clears_only_in_scope_repo_keys(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(
                path,
                make_snapshot(
                    [
                        snapshot_pr("owner/a", 1),
                        snapshot_pr("owner/a", 2),
                        snapshot_pr("owner/b", 3),
                    ]
                ),
            )
            self.assertEqual(
                sorted(state.load_state(path)["prs"]),
                ["owner/a#1", "owner/a#2", "owner/b#3"],
            )

            save(
                path,
                make_snapshot(
                    [snapshot_pr("owner/a", 1)], generated_at="2026-07-10T01:00:00Z"
                ),
                scope_repos=["owner/a"],
            )
            keys = sorted(state.load_state(path)["prs"])
            self.assertEqual(keys, ["owner/a#1", "owner/b#3"])

    def test_unscoped_complete_run_replaces_the_whole_map(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(
                path,
                make_snapshot([snapshot_pr("owner/a", 1), snapshot_pr("owner/b", 2)]),
            )
            save(
                path,
                make_snapshot(
                    [snapshot_pr("owner/a", 1)], generated_at="2026-07-10T01:00:00Z"
                ),
            )
            self.assertEqual(sorted(state.load_state(path)["prs"]), ["owner/a#1"])


class PrErrorScopeTests(unittest.TestCase):
    def _saved_errors(self, mode: str, **kw: object) -> dict[str, object]:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            stored = dict.fromkeys(("owner/a#1", "owner/a#2", "owner/b#3"), "old")
            save(path, make_snapshot([]), pr_errors=stored)
            save(
                path,
                make_snapshot(
                    [snapshot_pr("owner/a", 1)],
                    mode=mode,
                    generated_at="2026-07-10T01:00:00Z",
                ),
                **kw,
            )
            return state.load_state(path)["pr_errors"]

    def test_an_unscoped_queue_run_replaces_every_error(self) -> None:
        self.assertEqual(
            self._saved_errors("queue", pr_errors={"owner/a#2": "new"}),
            {"owner/a#2": "new"},
        )

    def test_a_scoped_queue_run_replaces_only_its_repositories(self) -> None:
        self.assertEqual(
            self._saved_errors("queue", scope_repos=["Owner/A"]),
            {"owner/b#3": "old"},
        )

    def test_a_pinned_run_replaces_only_the_keys_it_observed(self) -> None:
        self.assertEqual(
            self._saved_errors("pr", pr_errors={"owner/a#2": "new"}),
            {"owner/a#2": "new", "owner/b#3": "old"},
        )


class StalenessGuardTests(unittest.TestCase):
    def _seed(
        self, path: pathlib.Path, prs: dict[str, object], updated_at: str
    ) -> None:
        state.write_state(
            path,
            {
                "schema_version": 1,
                "updated_at": updated_at,
                "prs": prs,
                "mutation_ledger": {},
                "pr_errors": {},
            },
        )

    def test_disjoint_scopes_do_not_livelock(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            self._seed(
                path,
                {
                    "owner/a#1": {"recorded_at": "2026-07-10T00:00:00Z"},
                    "owner/b#2": {"recorded_at": "2026-07-10T02:00:00Z"},
                },
                updated_at="2026-07-10T02:00:00Z",
            )
            save(
                path,
                make_snapshot([], generated_at="2026-07-10T01:00:00Z"),
                scope_repos=["owner/a"],
            )
            self.assertIn("owner/b#2", state.load_state(path)["prs"])

    def test_newer_in_scope_record_blocks_the_write(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            self._seed(
                path,
                {"owner/a#1": {"recorded_at": "2026-07-10T05:00:00Z"}},
                updated_at="2026-07-10T05:00:00Z",
            )
            with self.assertRaises(RuntimeError):
                save(
                    path,
                    make_snapshot([], generated_at="2026-07-10T01:00:00Z"),
                    scope_repos=["owner/a"],
                )


class SweepCounterTests(unittest.TestCase):
    def test_full_sweep_resets_counters_and_partial_runs_advance_them(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(path, make_snapshot([snapshot_pr("owner/a", 1)]))
            full = state.load_state(path)
            self.assertEqual(full["cycles_since_full_sweep"], 0)
            self.assertEqual(
                full["last_full_sweep_generated_at"], "2026-07-10T00:00:00Z"
            )

            save(
                path,
                make_snapshot([], generated_at="2026-07-10T01:00:00Z"),
                scope_repos=["owner/b"],
            )
            partial = state.load_state(path)
            self.assertEqual(partial["cycles_since_full_sweep"], 1)
            self.assertEqual(
                partial["last_full_sweep_generated_at"], "2026-07-10T00:00:00Z"
            )


class AdvisoryOnlySweepTests(unittest.TestCase):
    """An advisory-only sweep advances the full sweep and never forces `active`.

    `save_state` reads the snapshot's own `complete` and `cadence_blocking_errors`
    signals rather than re-deriving from raw `errors`, so a degraded head-ref
    alias cross-check (advisory) neither holds the full sweep back nor pins the
    tight cadence, while a substantive error still does both.
    """

    def _advisory_snapshot(
        self, prs: list[dict[str, object]], *, generated_at: str
    ) -> dict[str, object]:
        snapshot = make_snapshot(
            prs,
            errors=["owner/a#1 head-ref alias check: query timed out"],
            generated_at=generated_at,
        )
        snapshot["complete"] = True
        snapshot["cadence_blocking_errors"] = []
        return snapshot

    def test_advisory_only_run_advances_full_sweep(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(
                path,
                self._advisory_snapshot(
                    [snapshot_pr("owner/a", 1)], generated_at="2026-07-10T00:00:00Z"
                ),
            )
            persisted = state.load_state(path)
            self.assertEqual(persisted["cycles_since_full_sweep"], 0)
            self.assertEqual(
                persisted["last_full_sweep_generated_at"], "2026-07-10T00:00:00Z"
            )

    def test_advisory_only_run_does_not_force_active_cadence(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            pr = snapshot_pr("owner/a", 1)
            save(
                path, self._advisory_snapshot([pr], generated_at="2026-07-10T00:00:00Z")
            )
            persisted = state.load_state(path)
            expected = delta.recommend_cadence(
                [str(pr.get("classification") or "quiet")]
            )
            self.assertEqual(persisted["recommended_cadence"], expected)

    def test_substantive_error_still_blocks_sweep_and_forces_active(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(
                path,
                make_snapshot(
                    [snapshot_pr("owner/a", 1)],
                    errors=["owner/a#1: HTTP 500 fetching PR"],
                ),
            )
            persisted = state.load_state(path)
            self.assertEqual(persisted["cycles_since_full_sweep"], 1)
            self.assertEqual(persisted["recommended_cadence"], "active")


class ErrorQuarantineTests(unittest.TestCase):
    def test_streak_below_threshold_is_not_quarantined(self) -> None:
        records, quarantined = state.update_error_quarantine(
            {}, ["owner/a#1"], "2026-07-10T00:00:00Z"
        )
        self.assertEqual(quarantined, set())
        self.assertEqual(records["owner/a#1"]["consecutive_errors"], 1)

    def test_threshold_streak_is_quarantined(self) -> None:
        errors = {}
        for cycle in range(state.ERROR_QUARANTINE_THRESHOLD):
            errors, quarantined = state.update_error_quarantine(
                errors, ["owner/a#1"], f"2026-07-10T0{cycle}:00:00Z"
            )
        self.assertIn("owner/a#1", quarantined)
        self.assertIn("quarantined_until", errors["owner/a#1"])

    def test_clean_cycle_breaks_the_streak(self) -> None:
        errors, _ = state.update_error_quarantine(
            {}, ["owner/a#1"], "2026-07-10T00:00:00Z"
        )
        errors, quarantined = state.update_error_quarantine(
            errors, [], "2026-07-10T01:00:00Z"
        )
        self.assertEqual(errors, {})
        self.assertEqual(quarantined, set())


class ExpectedHeadShaTests(unittest.TestCase):
    def test_exact_and_prefix_resolve_to_stored(self) -> None:
        stored = "a" * 40
        self.assertEqual(state.resolve_expected_head_sha(stored, stored), stored)
        self.assertEqual(state.resolve_expected_head_sha(stored, "a" * 12), stored)

    def test_short_prefix_is_rejected(self) -> None:
        with self.assertRaises(RuntimeError):
            state.resolve_expected_head_sha("a" * 40, "a" * 8)

    def test_non_matching_pin_is_rejected(self) -> None:
        with self.assertRaises(RuntimeError):
            state.resolve_expected_head_sha("a" * 40, "b" * 40)


class MutationLedgerTests(unittest.TestCase):
    def test_merge_unions_histories_and_seen_human_ids(self) -> None:
        existing = {
            "review_request_history": {"h1": {"comment_id": "1"}},
            "seen_human_feedback_ids": ["a"],
        }
        observed = {
            "review_request_history": {"h2": {"comment_id": "2"}},
            "seen_human_feedback_ids": ["b"],
        }
        merged = state.merge_mutation_ledger_entry(existing, observed)
        self.assertEqual(set(merged["review_request_history"]), {"h1", "h2"})
        self.assertEqual(merged["seen_human_feedback_ids"], ["a", "b"])


class LedgerTombstoneTests(unittest.TestCase):
    def test_complete_queue_prunes_live_prs_but_keeps_ledger(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            human = [
                {
                    "id": 1,
                    "author": {"login": "person", "__typename": "User"},
                    "body": "a passing note",
                }
            ]
            save(path, make_snapshot([snapshot_pr("owner/a", 1, human)]))
            save(path, make_snapshot([], generated_at="2026-07-10T01:00:00Z"))
            loaded = state.load_state(path)
            self.assertEqual(loaded["prs"], {})
            self.assertIn("owner/a#1", loaded.get("mutation_ledger", {}))


LINT = {"type": "CheckRun", "name": "lint", "workflow_name": "ci"}
LINT_NIGHTLY = {"type": "CheckRun", "name": "lint", "workflow_name": "nightly"}
FIRST_HEAD = "a" * 40
SECOND_HEAD = "b" * 40


class FlakeRerunCapTests(unittest.TestCase):
    """One rerun per PR, head SHA and check; the second failure is real."""

    def record(
        self, ledger: dict[str, object], key: str, head: str, check: dict
    ) -> int:
        return state.record_rerun(
            ledger,
            key,
            head,
            check,
            state.RerunRecordOptions(recorded_at="2026-07-10T00:00:00Z"),
        )

    def test_a_check_never_rerun_has_count_zero(self) -> None:
        self.assertEqual(state.rerun_count({}, "owner/a#1", FIRST_HEAD, LINT), 0)

    def test_the_first_rerun_is_recorded(self) -> None:
        ledger: dict[str, object] = {}
        self.assertEqual(self.record(ledger, "owner/a#1", FIRST_HEAD, LINT), 1)
        self.assertEqual(state.rerun_count(ledger, "owner/a#1", FIRST_HEAD, LINT), 1)

    def test_a_second_rerun_of_the_same_check_at_the_same_head_is_refused(self) -> None:
        ledger: dict[str, object] = {}
        self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
        with self.assertRaises(RuntimeError):
            self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
        self.assertEqual(state.rerun_count(ledger, "owner/a#1", FIRST_HEAD, LINT), 1)

    def test_a_new_head_gets_its_own_rerun(self) -> None:
        ledger: dict[str, object] = {}
        self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
        self.assertEqual(state.rerun_count(ledger, "owner/a#1", SECOND_HEAD, LINT), 0)
        self.assertEqual(self.record(ledger, "owner/a#1", SECOND_HEAD, LINT), 1)

    def test_a_same_named_check_in_another_workflow_is_a_different_check(self) -> None:
        ledger: dict[str, object] = {}
        self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
        self.assertEqual(
            state.rerun_count(ledger, "owner/a#1", FIRST_HEAD, LINT_NIGHTLY), 0
        )
        self.assertEqual(self.record(ledger, "owner/a#1", FIRST_HEAD, LINT_NIGHTLY), 1)

    def test_another_pr_at_the_same_head_and_check_is_counted_apart(self) -> None:
        ledger: dict[str, object] = {}
        self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
        self.assertEqual(state.rerun_count(ledger, "owner/a#2", FIRST_HEAD, LINT), 0)

    def test_the_rerun_key_follows_check_identity_key(self) -> None:
        def case_folded(identity: dict) -> tuple[str, str, str]:
            return (
                str(identity.get("type") or ""),
                str(identity.get("name") or "").lower(),
                str(identity.get("workflow_name") or ""),
            )

        upper = {**LINT, "name": "LINT"}
        ledger: dict[str, object] = {}
        with mock.patch.object(checks, "check_identity_key", case_folded):
            self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
            self.assertEqual(
                state.rerun_count(ledger, "owner/a#1", FIRST_HEAD, upper), 1
            )

    def test_only_the_latest_head_keeps_rerun_records(self) -> None:
        ledger: dict[str, object] = {}
        self.record(ledger, "owner/a#1", FIRST_HEAD, LINT)
        self.record(ledger, "owner/a#1", SECOND_HEAD, LINT)
        by_head = ledger["owner/a#1"]["check_reruns"]  # type: ignore[index]
        self.assertEqual(list(by_head), [SECOND_HEAD])
        self.record(ledger, "owner/a#1", SECOND_HEAD, LINT_NIGHTLY)
        by_head = ledger["owner/a#1"]["check_reruns"]  # type: ignore[index]
        self.assertEqual(list(by_head), [SECOND_HEAD])
        self.assertEqual(len(by_head[SECOND_HEAD]), 2)

    def test_a_recorded_rerun_survives_the_next_snapshot_save(self) -> None:
        with tempfile.TemporaryDirectory() as state_dir:
            path = state.state_path_for(state_dir)
            save(path, make_snapshot([snapshot_pr("owner/a", 1)]))
            loaded = state.load_state(path)
            self.record(
                loaded.setdefault("mutation_ledger", {}), "owner/a#1", FIRST_HEAD, LINT
            )
            state.write_state(path, loaded)
            save(
                path,
                make_snapshot(
                    [snapshot_pr("owner/a", 1)], generated_at="2026-07-10T01:00:00Z"
                ),
            )
            ledger = state.load_state(path)["mutation_ledger"]
            self.assertEqual(
                state.rerun_count(ledger, "owner/a#1", FIRST_HEAD, LINT), 1
            )


if __name__ == "__main__":
    unittest.main()
