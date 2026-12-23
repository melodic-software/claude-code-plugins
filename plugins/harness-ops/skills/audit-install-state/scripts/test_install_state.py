#!/usr/bin/env python3
# test-scope: plugins/harness-ops/.claude-plugin/plugin.json
# test-scope: plugins/harness-ops/skills/audit-install-state/SKILL.md plugins/harness-ops/lib/managed-scope.sh

from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
import unittest.mock
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import install_state as engine


@contextlib.contextmanager
def _managed_paths(paths: list[Path]):
    """Point the machine-scope managed-settings lookup at a temp file.

    The real locations are absolute machine paths this suite must never depend on
    or write to, so the seam is patched rather than the filesystem.
    """
    original = engine.managed_settings_paths
    engine.managed_settings_paths = lambda: paths
    try:
        yield
    finally:
        engine.managed_settings_paths = original


def build_tree(root: Path) -> None:
    (root / "sessions").mkdir(parents=True)
    (root / "sessions" / "5052.json").write_text("{}", encoding="utf-8")

    (root / "ide").mkdir()
    (root / "ide" / "22580.lock").write_text(
        '{"pid": 32324, "authToken": "SHOULD-NEVER-BE-READ"}', encoding="utf-8"
    )

    (root / "rate-limits").mkdir()
    (root / "rate-limits" / "stop-events.jsonl.tmp.2541395").write_text(
        "x", encoding="utf-8"
    )

    (root / "shell-snapshots").mkdir()
    (root / "shell-snapshots" / "snapshot-bash-1786398511670-a1b2c3.sh").write_text(
        "#", encoding="utf-8"
    )

    (root / "paste-cache").mkdir()
    (root / "paste-cache" / "deadbeefdeadbeef").write_text("p", encoding="utf-8")

    (root / "session-env" / "0be285ac-e025-47df-bac9-ee6a03806c3d").mkdir(parents=True)
    (
        root / "session-env" / "0be285ac-e025-47df-bac9-ee6a03806c3d" / "env.json"
    ).write_text("{}", encoding="utf-8")

    (root / "projects" / "D--repo").mkdir(parents=True)
    (
        root / "projects" / "D--repo" / "e2a52749-8ff6-4355-bd13-cbef81921701.jsonl"
    ).write_text("{}", encoding="utf-8")

    (root / "settings.json").write_text(
        json.dumps({"cleanupPeriodDays": 14}), encoding="utf-8"
    )
    (root / ".credentials.json").write_text("SECRET", encoding="utf-8")
    (root / "history.jsonl").write_text("{}", encoding="utf-8")

    (root / "some-plugin-state").mkdir()
    (root / "some-plugin-state" / "notes.jsonl").write_text("{}", encoding="utf-8")


class TestNameSchemes(unittest.TestCase):
    """A number in a filename is not reliably a PID."""

    def test_known_schemes_resolve_to_their_real_meanings(self) -> None:
        cases = {
            "sessions/5052.json": engine.PID,
            "ide/22580.lock": engine.TCP_PORT,
            "rate-limits/stop-events.jsonl.tmp.2541395": engine.MSYS_SHELL_PID,
            "shell-snapshots/snapshot-bash-1786398511670-a1b2c3.sh": engine.EPOCH_MS,
            "backups/.claude.json.backup.1786398511670": engine.EPOCH_MS,
            "paste-cache/deadbeefdeadbeef": engine.CONTENT_HASH,
            "session-env/0be285ac-e025-47df-bac9-ee6a03806c3d/env.json": engine.SESSION_UUID,
            "projects/D--repo/e2a52749-8ff6-4355-bd13-cbef81921701.jsonl": engine.SESSION_UUID,
        }
        for rel, expected in cases.items():
            with self.subTest(rel=rel):
                self.assertEqual(engine.classify_name(rel)[0], expected)

    def test_unrecognised_numeric_name_is_unknown_not_a_guess(  # spellchecker:disable-line
        self,
    ) -> None:
        meaning, _ = engine.classify_name("third-party-plugin/state.99999")
        self.assertEqual(meaning, engine.UNKNOWN_MEANING)

    def test_name_without_digits_is_none(self) -> None:
        self.assertEqual(engine.classify_name("hooks/guard.py")[0], engine.NO_NUMBER)


class TestLivenessGate(unittest.TestCase):
    """The probe must never run against a number that is not a PID.

    This is the check the whole engine exists to get right: a process lookup
    against a TCP port or a shell `$$` returns a meaningless miss that reads as
    "dead" and authorizes a wrong deletion.
    """

    def setUp(self) -> None:
        self.calls: list[int] = []

    def spy(self, pid: int) -> tuple[str, str]:
        self.calls.append(pid)
        return engine.DEAD, "spy says dead"

    def test_probe_is_never_called_for_a_non_pid_name(self) -> None:
        non_pids = [
            "ide/22580.lock",
            "rate-limits/stop-events.jsonl.tmp.2541395",
            "shell-snapshots/snapshot-bash-1786398511670-a1b2c3.sh",
            "paste-cache/deadbeefdeadbeef",
            "third-party-plugin/state.99999",
        ]
        for rel in non_pids:
            verdict = engine.verdict_for(rel, probe=self.spy)
            with self.subTest(rel=rel):
                self.assertEqual(verdict.liveness, engine.NOT_APPLICABLE)
        self.assertEqual(
            self.calls, [], "the liveness probe ran against a non-PID number"
        )

    def test_probe_is_called_only_for_a_genuine_pid_name(self) -> None:
        verdict = engine.verdict_for("sessions/5052.json", probe=self.spy)
        self.assertEqual(self.calls, [5052])
        self.assertEqual(verdict.number_meaning, engine.PID)
        self.assertEqual(verdict.liveness, engine.DEAD)

    def test_an_unusable_probe_yields_unverified_never_dead(self) -> None:
        def broken(_pid: int) -> tuple[str, str]:
            return engine.UNVERIFIED, "no probe available"

        verdict = engine.verdict_for("sessions/5052.json", probe=broken)
        self.assertEqual(verdict.liveness, engine.UNVERIFIED)
        self.assertNotEqual(verdict.liveness, engine.DEAD)

    def test_probe_rejects_a_nonsensical_pid_without_claiming_death(self) -> None:
        self.assertEqual(engine.probe_pid(0)[0], engine.UNVERIFIED)
        self.assertEqual(engine.probe_pid(-1)[0], engine.UNVERIFIED)


class TestSecretHandling(unittest.TestCase):
    def test_never_read_list_covers_the_documented_secrets(self) -> None:
        for rel in (
            ".credentials.json",
            "daemon/control.key",
            "daemon/pipe.key",
            "ide/22580.lock",
        ):
            with self.subTest(rel=rel):
                self.assertTrue(engine.is_never_read(rel))

    def test_reader_refuses_a_secret_even_when_asked_directly(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            for rel in (".credentials.json", "ide/22580.lock"):
                with (
                    self.subTest(rel=rel),
                    self.assertRaises(engine.SecretReadRefused),
                ):
                    engine.read_text_guarded(root, rel)

    def test_reader_refuses_anything_outside_the_content_allowlist(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            with self.assertRaises(engine.SecretReadRefused):
                engine.read_text_guarded(root, "history.jsonl")
            self.assertEqual(
                engine.read_text_guarded(root, "settings.json").strip()[0], "{"
            )


class TestDenyListCaseSensitivity(unittest.TestCase):
    """Three deny paths differing only by case are three paths, not one.

    Recorded because the single operation a prior audit labeled mechanically
    provable was wrong for exactly this reason: a case-insensitive comparer
    collapsed three distinct deny rules into one and dropped two protections.
    """

    def test_case_distinct_deny_roots_all_survive(self) -> None:
        records = [
            {"deny_root": "plugins/data/Experiment"},
            {"deny_root": "plugins/data/experiment"},
            {"deny_root": "plugins/data/EXPERIMENT"},
        ]
        self.assertEqual(len(engine.deny_roots(records)), 3)

    def test_exact_duplicates_still_collapse(self) -> None:
        records = [{"deny_root": "plugins/data/x"}, {"deny_root": "plugins/data/x"}]
        self.assertEqual(engine.deny_roots(records), ["plugins/data/x"])

    def test_deny_matching_is_prefix_bounded_at_a_path_segment(self) -> None:
        denied = ["plugins/data/exp"]
        self.assertTrue(engine.under_deny("plugins/data/exp", denied))
        self.assertTrue(engine.under_deny("plugins/data/exp/RESTORE.md", denied))
        self.assertFalse(engine.under_deny("plugins/data/experiment2/x", denied))

    def test_surface_classification_is_case_sensitive(self) -> None:
        self.assertEqual(engine.classify_entry("projects/x")[0], engine.SWEPT)
        self.assertEqual(engine.classify_entry("Projects/x")[0], engine.UNCLASSIFIED)


class TestDeliberateState(unittest.TestCase):
    def test_a_restore_ledger_deny_lists_its_subtree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            exp = root / "plugins" / "data" / "an-experiment"
            exp.mkdir(parents=True)
            (exp / "RESTORE.md").write_text("all keys set false", encoding="utf-8")
            (exp / "settings.json.baseline").write_text("{}", encoding="utf-8")

            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=1000, recent_hours=24
                ),
            )
            self.assertTrue(
                report["deliberate_state"], "the revert ledger was not found"
            )
            self.assertIn("plugins/data/an-experiment", report["deny_roots"])
            plugins_entry = next(
                e for e in report["entries"] if e["entry"] == "plugins"
            )
            self.assertTrue(plugins_entry["deny_listed"])
            self.assertEqual(plugins_entry["reading"]["verdict"], "deny-listed")

    def test_hotspot_is_swept_even_though_the_full_tree_is_too(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "plugins" / "data" / "e").mkdir(parents=True)
            (root / "plugins" / "data" / "e" / "manifest.json").write_text(
                "{}", encoding="utf-8"
            )
            found = engine.find_deliberate_state(root)
            self.assertEqual(len(found), 1)
            self.assertTrue(found[0]["found_via"].startswith("hotspot:"))


class TestRetention(unittest.TestCase):
    def test_user_setting_wins_over_the_documented_default(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            retention = engine.read_retention(root)
            self.assertEqual(retention["effective_days"], 14)
            self.assertEqual(retention["effective_evidence"], engine.MEASURED)

    def test_absent_setting_reports_the_default_as_a_documented_default(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text("{}", encoding="utf-8")
            retention = engine.read_retention(root)
            self.assertEqual(retention["effective_days"], 30)
            self.assertEqual(retention["effective_evidence"], engine.DOCUMENTED_DEFAULT)

    def test_unparsable_settings_raises_the_sweep_paused_finding(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text("{ not json", encoding="utf-8")
            retention = engine.read_retention(root)
            ids = [f["id"] for f in retention["findings"]]
            self.assertIn("settings-unparsable-pauses-sweep", ids)

    def test_managed_settings_withdraw_the_sweep_paused_finding(self) -> None:
        """The finding's own claim names managed settings as the exception. When the
        exception is measured to apply, telling the reader nothing is being swept --
        and that every staleness reading is suspect -- is simply false."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text("{ not json", encoding="utf-8")
            managed = root / "managed-settings.json"
            managed.write_text(json.dumps({"cleanupPeriodDays": 7}), encoding="utf-8")
            with _managed_paths([managed]):
                retention = engine.read_retention(root)
            ids = [f["id"] for f in retention["findings"]]
            self.assertNotIn("settings-unparsable-pauses-sweep", ids)
            self.assertEqual(retention["effective_days"], 7)
            self.assertTrue(retention["user_settings_parse"].startswith("failed:"))

    def test_invalid_managed_value_keeps_the_sweep_paused_finding(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text("{ not json", encoding="utf-8")
            managed = root / "managed-settings.json"
            managed.write_text(json.dumps({"cleanupPeriodDays": 0}), encoding="utf-8")
            with _managed_paths([managed]):
                retention = engine.read_retention(root)
            ids = [f["id"] for f in retention["findings"]]
            self.assertIn("settings-unparsable-pauses-sweep", ids)
            self.assertEqual(retention["effective_days"], 30)

    def test_unparsable_managed_settings_refuse_startup(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text("{}", encoding="utf-8")
            managed = root / "managed-settings.json"
            managed.write_text("{ not json", encoding="utf-8")
            with _managed_paths([managed]):
                retention = engine.read_retention(root)
            ids = [f["id"] for f in retention["findings"]]
            self.assertIn("managed-settings-unparsable-refuses-start", ids)
            self.assertNotIn("settings-unparsable-pauses-sweep", ids)

    def test_a_retention_value_below_the_documented_minimum_is_rejected(self) -> None:
        """`bool` is an `int` in Python and a negative window puts the cutoff in the
        FUTURE, marking effectively every swept file as past retention."""
        for bad in (True, False, 0, -5, "14", 14.0, None):
            with self.subTest(value=bad):
                self.assertIsNone(engine.valid_retention_days(bad))
        self.assertEqual(engine.valid_retention_days(1), 1)
        self.assertEqual(engine.valid_retention_days(30), 30)

    def test_an_invalid_user_value_is_reported_and_does_not_drive_the_window(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text(
                json.dumps({"cleanupPeriodDays": -5}), encoding="utf-8"
            )
            retention = engine.read_retention(root)
            self.assertEqual(retention["effective_days"], 30)
            self.assertEqual(retention["effective_evidence"], engine.DOCUMENTED_DEFAULT)
            self.assertIn("invalid", str(retention["user_setting_days"]))

    def test_a_boolean_user_value_is_not_read_as_one_day(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_text(
                json.dumps({"cleanupPeriodDays": True}), encoding="utf-8"
            )
            retention = engine.read_retention(root)
            self.assertEqual(retention["effective_days"], 30)
            self.assertIn("invalid", str(retention["user_setting_days"]))


class TestReadings(unittest.TestCase):
    def test_a_swept_path_inside_the_window_is_product_managed_healthy(self) -> None:
        entry = {
            "entry": "plans",
            "surface": engine.SWEPT,
            "older_than_retention": 0,
            "deny_listed": False,
        }
        self.assertEqual(
            engine.staleness_reading(entry, 30)["verdict"], "product-managed-healthy"
        )

    def test_an_mtime_overage_is_reported_as_an_inference_not_a_measurement(
        self,
    ) -> None:
        entry = {
            "entry": "file-history",
            "surface": engine.SWEPT,
            "older_than_retention": 4,
            "deny_listed": False,
        }
        reading = engine.staleness_reading(entry, 30)
        self.assertEqual(reading["verdict"], "age-exceeds-window")
        self.assertEqual(reading["evidence"], engine.INFERRED)
        self.assertIn("4 file(s)", reading["measured"])
        self.assertIn("checkpoint", reading["why"])

    def test_an_unclassified_path_is_never_called_disposable(self) -> None:
        entry = {
            "entry": "some-plugin",
            "surface": engine.UNCLASSIFIED,
            "older_than_retention": 99,
            "deny_listed": False,
        }
        reading = engine.staleness_reading(entry, 30)
        self.assertEqual(reading["verdict"], "unclassified-report-only")
        self.assertEqual(reading["evidence"], "no-upstream-row")

    def test_session_scoped_state_is_keep_not_stale(self) -> None:
        entry = {
            "entry": "sessions",
            "surface": engine.SESSION_SCOPED,
            "older_than_retention": 7,
            "deny_listed": False,
        }
        self.assertEqual(engine.staleness_reading(entry, 30)["verdict"], "keep")


class TestEntrySurfacePromotion(unittest.TestCase):
    """A secret-bearing member must not be summarized by a milder entry line.

    `ide/*.lock` is in NEVER_READ_GLOBS but `ide` has no SURFACE_TABLE row, so the
    entry-level surface came from the directory NAME alone and read `unclassified`
    while every row beneath it read `secret`.
    """

    def _entries(self, root: Path) -> dict:
        rows, _errors = engine.walk_tree(
            root, denied=[], probe=lambda _pid: (engine.DEAD, "x")
        )
        return {
            e["entry"]: e
            for e in engine.rollup(rows, retention_days=30, authored_threshold=200)
        }

    def test_a_secret_bearing_member_promotes_its_entry(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            entries = self._entries(root)
            self.assertEqual(entries["ide"]["surface"], engine.SECRET)
            self.assertEqual(entries["ide"]["reading"]["verdict"], "keep")
            self.assertEqual(entries["ide"]["surface_evidence"], engine.MEASURED)

    def test_an_entry_with_no_secret_member_is_not_promoted(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            entries = self._entries(root)
            self.assertEqual(
                entries["some-plugin-state"]["surface"], engine.UNCLASSIFIED
            )

    def test_every_secret_member_is_covered_by_its_entry_surface(self) -> None:
        """The general property, not just the `ide` instance: no row may be SECRET
        under an entry whose own surface is milder."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            rows, _ = engine.walk_tree(
                root, denied=[], probe=lambda _pid: (engine.DEAD, "x")
            )
            entries = self._entries(root)
            self.assertTrue(
                any(row.surface == engine.SECRET for row in rows),
                "the tree holds at least one SECRET row",
            )
            for row in rows:
                if row.surface == engine.SECRET:
                    head = engine.top_level_name(row.relpath)
                    with self.subTest(path=row.relpath):
                        self.assertEqual(entries[head]["surface"], engine.SECRET)


class TestRecentWriterPrecision(unittest.TestCase):
    def test_a_write_in_the_cutoff_second_is_not_dropped(self) -> None:
        """`FileRow.mtime` carries second precision; a cutoff carrying microseconds
        compares HIGHER (`.` 0x2E sorts after `+` 0x2B), so a file written inside the
        window but in the cutoff second was silently excluded."""
        cutoff_second = (datetime.now(timezone.utc) - timedelta(hours=24)).isoformat(
            timespec="seconds"
        )
        row = engine.FileRow(
            relpath="projects/x.jsonl",
            bytes=1,
            mtime=cutoff_second,
            surface=engine.SWEPT,
            number_meaning=engine.NO_NUMBER,
            liveness=engine.NOT_APPLICABLE,
            liveness_reason="",
            deny_listed=False,
            evidence=engine.MEASURED,
        )
        self.assertEqual(
            [w["entry"] for w in engine.recent_writers([row], 24)], ["projects"]
        )


class TestSampledCounts(unittest.TestCase):
    """A time-varying quantity is reported as a range with its sample count."""

    def test_a_count_is_never_emitted_as_a_bare_scalar(self) -> None:
        sampled = engine.Sampled([7, 9, 8])
        out = sampled.as_dict(volatile=True)
        self.assertEqual({out["min"], out["max"]}, {7, 9})
        self.assertEqual(out["n"], 3)
        self.assertNotIn("mean", out)
        self.assertNotIn("value", out)

    def test_unanimous_small_n_on_a_volatile_path_is_flagged_not_confirmed(
        self,
    ) -> None:
        out = engine.Sampled([5, 5]).as_dict(volatile=True)
        self.assertEqual(out["flag"], "unanimous_small_n_on_volatile_path")

    def test_a_stable_path_is_not_flagged(self) -> None:
        self.assertNotIn("flag", engine.Sampled([5, 5]).as_dict(volatile=False))

    def test_three_samples_clear_the_flag(self) -> None:
        self.assertNotIn("flag", engine.Sampled([5, 5, 5]).as_dict(volatile=True))


class TestScanShape(unittest.TestCase):
    def test_every_entry_carries_a_surface_a_reading_and_a_sampled_count(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=1000, recent_hours=24
                ),
            )
            self.assertTrue(report["entries"])
            for entry in report["entries"]:
                with self.subTest(entry=entry["entry"]):
                    self.assertIn("surface", entry)
                    self.assertIn("evidence", entry["reading"])
                    self.assertIn("n", entry["file_count_sampled"])

    def test_unlisted_plugin_state_lands_in_the_unclassified_bucket(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=1000, recent_hours=24
                ),
            )
            entry = next(
                e for e in report["entries"] if e["entry"] == "some-plugin-state"
            )
            self.assertEqual(entry["surface"], engine.UNCLASSIFIED)
            self.assertEqual(entry["reading"]["verdict"], "unclassified-report-only")

    def test_the_run_excludes_its_own_output_from_its_scan_set(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / "plugins" / "data" / "harness-ops").mkdir(parents=True)
            out = root / "plugins" / "data" / "harness-ops" / "listing.csv"
            out.write_text("placeholder", encoding="utf-8")
            exclude = engine.self_excluded(root, [str(out)])
            self.assertIn("plugins/data/harness-ops/listing.csv", exclude)
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1,
                    interval=0,
                    authored_threshold=1000,
                    recent_hours=24,
                    exclude=exclude,
                ),
            )
            listed = {
                m["relpath"] for e in report["entries"] for m in e.get("members", [])
            }
            self.assertNotIn("plugins/data/harness-ops/listing.csv", listed)

    def test_the_report_never_claims_a_quiesced_tree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=1000, recent_hours=24
                ),
            )
            self.assertFalse(report["quiesced"])


class TestCsvCompleteness(unittest.TestCase):
    """The CSV is the artifact in which "every file" literally exists.

    Pinned because an earlier version drove the CSV off the JSON rollup and
    emitted 169 rows for an 86,984-file tree while the surrounding prose claimed
    completeness -- the exact "silently drop 99% of the files" failure the skill
    exists to prevent.
    """

    def test_csv_row_count_equals_the_scanned_file_count(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=1000, recent_hours=24
                ),
            )
            rows = report["_rows"]
            out = Path(tmp) / "listing.csv"
            self.assertEqual(engine.write_csv(rows, out), report["totals"]["files"])

    def test_a_low_rollup_threshold_does_not_shrink_the_csv(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=0, recent_hours=24
                ),
            )
            self.assertTrue(
                all(e["listing"] == "rolled-up" for e in report["entries"]),
                "the threshold did not actually force rollups",
            )
            out = Path(tmp) / "listing.csv"
            self.assertEqual(
                engine.write_csv(report["_rows"], out), report["totals"]["files"]
            )


class TestCsvFormulaInjection(unittest.TestCase):
    """A path segment is attacker-influenceable; the CSV is opened in a spreadsheet.

    A plugin, project, or worktree directory under the scanned root may be named
    anything, including `=HYPERLINK(...)`. A spreadsheet evaluates a cell that
    opens with `=`, `+`, `-`, or `@` as a formula, so an unguarded cell turns a
    read-only audit artifact into code execution on the reader's machine.
    """

    LEADERS = ("=", "+", "-", "@", "\t", "\r", "\n")

    def test_every_formula_leader_is_quoted(self) -> None:
        for leader in self.LEADERS:
            with self.subTest(leader=repr(leader)):
                cell = f'{leader}HYPERLINK("http://evil","click")'
                self.assertEqual(engine.csv_safe(cell), "'" + cell)

    def test_ordinary_cells_are_untouched(self) -> None:
        for cell in (
            "plugins/foo/SKILL.md",
            "settings.json",
            "",
            "a=b",
            "2026-08-20T00:00:00Z",
        ):
            with self.subTest(cell=cell):
                self.assertEqual(engine.csv_safe(cell), cell)

    def test_non_strings_pass_through_unchanged(self) -> None:
        for value in (0, 4096, True, False, None):
            with self.subTest(value=value):
                self.assertIs(engine.csv_safe(value), value)

    def test_a_hostile_relpath_reaches_the_csv_quoted(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            hostile = root / "=cmd 'C calc'!A0"
            hostile.mkdir(parents=True, exist_ok=True)
            (hostile / "plugin.json").write_text("{}", encoding="utf-8")
            report = engine.scan(
                root,
                engine.ScanOptions(
                    samples=1, interval=0, authored_threshold=1000, recent_hours=24
                ),
            )
            out = Path(tmp) / "listing.csv"
            engine.write_csv(report["_rows"], out)
            body = out.read_text(encoding="utf-8")
            self.assertNotIn(
                "\n=cmd", body, "a formula-leading relpath reached the CSV unquoted"
            )
            self.assertIn(
                "'=cmd", body, "the hostile relpath was dropped rather than quoted"
            )


class TestCsvNoteAccuracy(unittest.TestCase):
    """The emitted `csv.note` must not outlive what the code does.

    `main()` drops `members` from every entry before serializing, so the JSON
    embeds no per-file rows whatever `--authored-threshold` is. The note claimed
    the threshold governed "how much per-file detail the JSON summary embeds" and
    survived a commit that corrected the same sentence in SKILL.md, README.md and
    the CHANGELOG -- because no test pinned the runtime string. This is that test.
    """

    def _report(self, root: Path, csv_path: Path | None) -> dict:
        argv = ["--root", str(root), "--samples", "1", "--sample-interval", "0"]
        if csv_path is not None:
            argv += ["--csv", str(csv_path)]
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            self.assertEqual(engine.main(argv), 0)
        return json.loads(buffer.getvalue())

    def test_the_json_never_embeds_per_file_rows(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = self._report(root, Path(tmp) / "out.csv")
            self.assertTrue(report["entries"])
            for entry in report["entries"]:
                with self.subTest(entry=entry["entry"]):
                    self.assertNotIn("members", entry)

    def test_the_csv_note_does_not_claim_the_json_embeds_per_file_detail(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            csv_path = Path(tmp) / "out.csv"
            for target in (csv_path, None):
                note = self._report(root, target)["csv"]["note"]
                with self.subTest(csv=target is not None):
                    self.assertNotIn("per-file detail", note)
                    self.assertNotIn(
                        "embeds", note.replace("embeds no per-file rows", "")
                    )

    def test_the_csv_row_count_reported_matches_the_file_count(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = self._report(root, Path(tmp) / "out.csv")
            self.assertEqual(report["csv"]["rows"], report["totals"]["files"])


class TestRootResolution(unittest.TestCase):
    def test_explicit_root_wins(self) -> None:
        explicit = Path(tempfile.gettempdir()) / "x"
        self.assertEqual(engine.resolve_root(str(explicit)), explicit)


def build_plugin_cache(root: Path, pid: int, versions: int = 3) -> None:
    """A plugin cache carrying `.in_use/<pid>` markers and a node_modules tree."""
    for i in range(versions):
        version = root / "plugins" / "cache" / "mkt" / f"plugin-{i}" / "1.0.0"
        (version / ".in_use").mkdir(parents=True)
        (version / ".in_use" / str(pid)).write_text("", encoding="utf-8")
        (version / "README.md").write_text("#", encoding="utf-8")
    nm = root / "plugins" / "cache" / "mkt" / "plugin-0" / "1.0.0" / "node_modules"
    (nm / "@biomejs" / "biome").mkdir(parents=True)
    (nm / "@biomejs" / "biome" / "cli").write_bytes(b"x" * 5000)
    (nm / "zod").mkdir()
    (nm / "zod" / "index.js").write_bytes(b"y" * 1000)


def _scan(root: Path, **kwargs):
    defaults = {
        "samples": 1,
        "interval": 0,
        "authored_threshold": 1000,
        "recent_hours": 24,
    }
    defaults.update(kwargs)
    return engine.scan(root, engine.ScanOptions(**defaults))


class TestEvidenceVocabulary(unittest.TestCase):
    """Every new claim shape names its evidence with a vocabulary word, never a bare string."""

    def test_the_schema_is_bumped_for_the_new_sections(self) -> None:
        self.assertEqual(engine.SCHEMA, "claude-install-state/5")

    def test_the_extended_vocabulary_is_named(self) -> None:
        self.assertEqual(engine.DOCUMENTED, "documented")
        self.assertEqual(engine.OBSERVED_UNDOCUMENTED, "observed-undocumented")
        self.assertIn(engine.DOCUMENTED, engine.EVIDENCE_VOCABULARY)
        self.assertIn(engine.OBSERVED_UNDOCUMENTED, engine.EVIDENCE_VOCABULARY)
        self.assertIn(engine.MEASURED, engine.EVIDENCE_VOCABULARY)


class TestEnvironmentState(unittest.TestCase):
    """A remote tree is labeled, never graded as the operator's machine."""

    def test_a_cloud_tree_reads_remote_with_every_signal_tagged(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / "launcher-settings.json").write_text("{}", encoding="utf-8")
            (root / "environment-manager").mkdir()
            (root / "session-start-git-identity.sh").write_text("#", encoding="utf-8")
            (root / "plugins" / "synced").mkdir(parents=True)
            state = engine.environment_state(
                root, own_config_dir=True, env={"CLAUDE_CODE_REMOTE": "true"}
            )
            self.assertEqual(state["tree_verdict"], "remote")
            for signal in state["tree_signals"]:
                with self.subTest(signal=signal["path"]):
                    self.assertIn(signal["evidence"], engine.EVIDENCE_VOCABULARY)
            present = {s["path"] for s in state["tree_signals"] if s["present"]}
            self.assertIn("launcher-settings.json", present)
            self.assertIn("environment-manager", present)
            self.assertIn("plugins/synced", present)
            self.assertEqual(state["session_context"]["claude_code_remote"], "true")
            self.assertEqual(state["session_context"]["evidence"], engine.DOCUMENTED)

    def test_a_local_tree_with_session_env_and_managed_caches_reads_local(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / "remote-settings.json").write_text("{}", encoding="utf-8")
            (root / "policy-limits.json").write_text("{}", encoding="utf-8")
            state = engine.environment_state(root, own_config_dir=True, env={})
            self.assertEqual(state["tree_verdict"], "local")
            self.assertFalse(any(s["present"] for s in state["tree_signals"]))

    def test_process_remote_with_no_tree_signal_is_indeterminate(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            state = engine.environment_state(
                root, own_config_dir=True, env={"CLAUDE_CODE_REMOTE": "true"}
            )
            self.assertEqual(state["tree_verdict"], "indeterminate")

    def test_root_level_scripts_alone_are_corroborating_not_decisive(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / "my-own-hook.sh").write_text("#", encoding="utf-8")
            state = engine.environment_state(root, own_config_dir=True, env={})
            self.assertEqual(state["tree_verdict"], "indeterminate")

    def test_an_explicit_foreign_root_ignores_the_process_env_var(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            state = engine.environment_state(
                root, own_config_dir=False, env={"CLAUDE_CODE_REMOTE": "true"}
            )
            self.assertEqual(state["tree_verdict"], "local")
            self.assertFalse(state["session_context"]["root_is_own_config_dir"])

    def test_the_report_carries_the_block_and_no_verdict_changes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / "launcher-settings.json").write_text("{}", encoding="utf-8")
            plain = _scan(root, env={})
            labeled = _scan(root, env={"CLAUDE_CODE_REMOTE": "true"})
            self.assertEqual(labeled["environment"]["tree_verdict"], "remote")
            self.assertEqual(
                [(e["entry"], e["reading"]["verdict"]) for e in plain["entries"]],
                [(e["entry"], e["reading"]["verdict"]) for e in labeled["entries"]],
            )


class TestSizeAttribution(unittest.TestCase):
    """The JSON answers 'why is my install so big' without a hand pass over the CSV."""

    def test_largest_subtrees_name_the_cache_and_its_node_modules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            build_plugin_cache(root, pid=99)
            report = _scan(root, authored_threshold=2)
            paths = [s["path"] for s in report["largest_subtrees"]]
            self.assertIn("plugins/cache/mkt/plugin-0/1.0.0/node_modules", paths)
            top = report["largest_subtrees"][0]
            self.assertEqual(top["evidence"], engine.MEASURED)
            self.assertGreaterEqual(top["bytes"], 6000)

    def test_node_modules_bucket_measures_and_cites_without_a_verdict(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            build_plugin_cache(root, pid=99)
            report = _scan(root)
            bucket = report["node_modules"]
            self.assertEqual(bucket["bytes"], 6000)
            self.assertEqual(bucket["files"], 2)
            self.assertEqual(bucket["evidence"], engine.MEASURED)
            self.assertIn("plugins-reference", bucket["why"])
            self.assertNotIn("should", bucket["why"].lower())
            self.assertEqual(bucket["elsewhere_under_plugins"]["bytes"], 0)

    def test_node_modules_outside_the_cache_layout_is_measured_apart(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            build_plugin_cache(root, pid=99)
            checkout = (
                root / "plugins" / "marketplaces" / "mkt" / "node_modules" / "left"
            )
            checkout.mkdir(parents=True)
            (checkout / "index.js").write_bytes(b"z" * 700)
            data = root / "plugins" / "data" / "mkt" / "p" / "node_modules" / "dep"
            data.mkdir(parents=True)
            (data / "index.js").write_bytes(b"w" * 300)
            report = _scan(root)
            bucket = report["node_modules"]
            self.assertEqual(bucket["bytes"], 6000)
            self.assertEqual(
                bucket["directories"],
                ["plugins/cache/mkt/plugin-0/1.0.0/node_modules"],
            )
            other = bucket["elsewhere_under_plugins"]
            self.assertEqual(other["bytes"], 1000)
            self.assertEqual(other["files"], 2)
            self.assertEqual(
                other["directories"],
                [
                    "plugins/data/mkt/p/node_modules",
                    "plugins/marketplaces/mkt/node_modules",
                ],
            )
            self.assertNotIn(
                "product-installed",
                other["note"].lower().replace("not product-installed", ""),
            )

    def test_the_header_records_engine_version_and_invocation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = _scan(root, invocation={"samples": 1, "root": str(root)})
            self.assertTrue(report["engine_version"])
            self.assertEqual(report["invocation"]["samples"], 1)


class TestUnknownNameShapes(unittest.TestCase):
    """The unknown sample groups by shape so one repeated schema cannot drown it."""

    def test_repeated_shapes_collapse_to_one_row_with_a_count(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            schemas = root / "vendored" / "schemas"
            schemas.mkdir(parents=True)
            for year in range(2000, 2040):
                (schemas / f"wml-{year}.xsd").write_text("x", encoding="utf-8")
            (root / "vendored" / "odd.7").write_text("x", encoding="utf-8")
            report = _scan(root)
            sample = report["numeric_names"]["unknown_meaning_sample"]
            shapes = {row["shape"]: row for row in sample}
            self.assertIn("wml-<n>.xsd", shapes)
            self.assertEqual(shapes["wml-<n>.xsd"]["count"], 40)
            self.assertIn("odd.<n>", shapes)
            self.assertEqual(
                report["numeric_names"]["unknown_by_parent"]["vendored"], 41
            )

    def test_shape_derivation_never_changes_classification(self) -> None:
        self.assertEqual(
            engine.classify_name("vendored/wml-2010.xsd")[0], engine.UNKNOWN_MEANING
        )


class TestInUseScheme(unittest.TestCase):
    """`.in_use/<n>` is a PID lock file; its staging shape is not."""

    def test_the_bare_marker_is_a_pid_and_the_staging_shape_stays_unknown(self) -> None:
        self.assertEqual(
            engine.classify_name("plugins/cache/mkt/plugin/1.2.3/.in_use/4647")[0],
            engine.PID,
        )
        self.assertEqual(
            engine.classify_name(
                "plugins/cache/mkt/plugin/1.2.3/.in_use/4647.tmp.abcd"
            )[0],
            engine.UNKNOWN_MEANING,
        )

    def test_the_probe_runs_for_the_marker_with_its_pid(self) -> None:
        calls: list[int] = []

        def spy(pid: int) -> tuple[str, str]:
            calls.append(pid)
            return engine.ALIVE, "spy"

        verdict = engine.verdict_for(
            "plugins/cache/mkt/plugin/1.2.3/.in_use/4647", probe=spy
        )
        self.assertEqual(calls, [4647])
        self.assertEqual(verdict.liveness, engine.ALIVE)

    def test_markers_held_by_the_auditor_are_grouped_and_marked_self_held(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            build_plugin_cache(root, pid=4242, versions=3)
            report = _scan(
                root, probe=lambda _pid: (engine.ALIVE, "spy"), self_pids={4242}
            )
            rows = report["numeric_names"]["pid_typed"]
            marker = next(r for r in rows if r["pid"] == 4242)
            self.assertEqual(marker["count"], 3)
            self.assertTrue(marker["self_held"])
            self.assertEqual(len(rows), 2)
            session = next(r for r in rows if r["pid"] == 5052)
            self.assertFalse(session["self_held"])


class TestContentReadFlag(unittest.TestCase):
    """The engine says which entries it read by content, on the entry rows themselves."""

    def test_only_allowlisted_paths_carry_the_flag(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / ".last-cleanup").write_text(
                "2026-09-11T00:00:00.000Z", encoding="utf-8"
            )
            (root / "plugins").mkdir(exist_ok=True)
            (root / "plugins" / ".last_inuse_sweep").write_text(
                "2026-09-11T00:00:00.000Z", encoding="utf-8"
            )
            report = _scan(root)
            flagged = {
                e["entry"]: e["content_read_paths"]
                for e in report["entries"]
                if e["content_read"]
            }
            self.assertEqual(
                flagged,
                {
                    "settings.json": ["settings.json"],
                    ".last-cleanup": [".last-cleanup"],
                    "plugins": ["plugins/.last_inuse_sweep"],
                },
            )
            settings = next(
                e for e in report["entries"] if e["entry"] == "settings.json"
            )
            self.assertEqual(settings["surface"], engine.AUTHORED)
            self.assertEqual(settings["reading"]["verdict"], "keep")

    def test_sentinels_are_observed_undocumented_never_product_managed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / ".last-cleanup").write_text(
                "2026-09-11T00:00:00.000Z", encoding="utf-8"
            )
            report = _scan(root)
            sentinel = report["sentinels"][".last-cleanup"]
            self.assertEqual(sentinel["evidence"], engine.OBSERVED_UNDOCUMENTED)
            self.assertNotIn("manage", sentinel["role"].lower())
            self.assertEqual(
                report["retention"]["last_cleanup_evidence"],
                engine.OBSERVED_UNDOCUMENTED,
            )

    def test_content_read_is_true_only_for_a_sentinel_that_was_opened(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            (root / ".last-cleanup").write_text(
                "2026-09-11T00:00:00Z", encoding="utf-8"
            )
            report = _scan(root)
            present = report["sentinels"][".last-cleanup"]
            absent = report["sentinels"]["plugins/.last_inuse_sweep"]
            self.assertTrue(present["present"])
            self.assertTrue(present["content_read"])
            self.assertFalse(absent["present"])
            self.assertFalse(absent["content_read"])


class TestAuditorAncestry(unittest.TestCase):
    """`self_held` must cover the launching session, which sits above the shell that ran Python."""

    def test_the_walk_follows_a_supplied_parent_map_to_the_root(self) -> None:
        me = os.getpid()
        parent = os.getppid()
        chain = {parent: 5000, 5000: 4000, 4000: 1}
        pids, walk = engine.auditor_ancestry(parent_of=chain.get, method="ps")
        self.assertEqual(pids, {me, parent, 5000, 4000})
        self.assertEqual(walk, "ps")

    def test_a_missing_listing_stops_at_the_parent_and_says_so(self) -> None:
        with unittest.mock.patch.object(
            engine, "_process_table", return_value=({}, engine.WALK_PARENT_ONLY)
        ):
            pids, walk = engine.auditor_ancestry()
        self.assertEqual(pids, {os.getpid(), os.getppid()})
        self.assertEqual(walk, engine.WALK_PARENT_ONLY)
        summary = engine.summarize_numeric([], self_pids=pids, self_pids_walk=walk)
        self.assertEqual(summary["self_pids_walk"], engine.WALK_PARENT_ONLY)
        self.assertIn("NOT marked self_held", summary["self_pids_walk_note"])

    @unittest.skipUnless(
        shutil.which("powershell" if os.name == "nt" else "ps"),
        "no process lister on this host",
    )
    def test_one_ps_listing_yields_the_same_ancestors_as_proc(self) -> None:
        if os.name == "nt":
            table, method = engine._process_table()
            table = table or {}
        else:
            table = engine._parent_map_from_command(["ps", "-axo", "pid=,ppid="])
            method = engine.WALK_PS
        self.assertIn(os.getpid(), table)
        via_ps, _ = engine.auditor_ancestry(parent_of=table.get, method=method)
        if Path("/proc").is_dir():
            via_proc, walk = engine.auditor_ancestry()
            self.assertEqual(walk, engine.WALK_PROC)
            self.assertEqual(via_ps, via_proc)
        self.assertGreaterEqual(len(via_ps), 2)

    def test_the_report_records_which_walk_found_the_auditor(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            report = _scan(root)
            self.assertIn(
                report["numeric_names"]["self_pids_walk"],
                {
                    engine.WALK_PROC,
                    engine.WALK_PS,
                    engine.WALK_CIM,
                    engine.WALK_PARENT_ONLY,
                },
            )


class TestUnreferencedVersions(unittest.TestCase):
    """Cache version directories that no installPath references, measured and never touched."""

    NOW = 1_800_000_000.0

    def _cache(self, root: Path, *versions: tuple[str, int | None, int]) -> None:
        """`(version, marker epoch-ms or None, payload bytes)` under one marketplace/plugin."""
        for version, marker, size in (*versions, ("current", None, 1)):
            vdir = root / "plugins" / "cache" / "mkt" / "plug" / version
            vdir.mkdir(parents=True)
            (vdir / "payload").write_bytes(b"x" * size)
            if marker is not None:
                (vdir / ".orphaned_at").write_text(str(marker), encoding="utf-8")

    def _registry(self, root: Path, *install_paths: str, current: bool = True) -> None:
        if current:
            install_paths = (
                str(root / "plugins" / "cache" / "mkt" / "plug" / "current"),
                *install_paths,
            )
        records = [
            {"scope": "project", "installPath": p, "projectPath": "/repo"}
            for p in install_paths
        ]
        (root / "plugins" / "installed_plugins.json").write_text(
            json.dumps({"version": 2, "plugins": {"plug@mkt": records}}),
            encoding="utf-8",
        )

    def _run(self, root: Path):
        rows, _ = engine.walk_tree(root, [])
        return engine.unreferenced_versions(root, rows, now=self.NOW)

    def _ms(self, days: float) -> int:
        return int((self.NOW - days * 86400) * 1000)

    def test_a_referenced_version_is_excluded_and_the_rest_sort_by_bytes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(
                root,
                ("1.0.0", None, 500),
                ("1.1.0", self._ms(20), 100),
                ("1.2.0", None, 300),
            )
            self._registry(
                root, str(root / "plugins" / "cache" / "mkt" / "plug" / "1.0.0")
            )
            found, note = self._run(root)
            self.assertIsNone(note)
            self.assertEqual([v["version"] for v in found], ["1.2.0", "1.1.0"])

    def test_a_marker_older_than_the_window_is_past_it(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(20), 10), ("1.1.0", self._ms(3), 10))
            self._registry(root)
            found, _ = self._run(root)
            by_version = {v["version"]: v for v in found}
            self.assertTrue(by_version["1.0.0"]["past_sweep_window"])
            self.assertEqual(by_version["1.0.0"]["marker_age_days"], 20.0)
            self.assertTrue(by_version["1.0.0"]["orphaned_at"].startswith("2026-12-26"))
            self.assertFalse(by_version["1.1.0"]["past_sweep_window"])
            self.assertEqual(
                by_version["1.0.0"]["path"], "plugins/cache/mkt/plug/1.0.0"
            )

    def test_only_unreferenced_versions_past_the_window_are_flagged(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            old, recent = self._ms(20), self._ms(3)
            self._cache(
                root,
                ("1.0.0", old, 10),
                ("1.1.0", recent, 10),
                ("1.2.0", None, 10),
                ("1.3.0", old, 10),
            )
            self._registry(
                root, str(root / "plugins" / "cache" / "mkt" / "plug" / "1.3.0")
            )
            found, _note = self._run(root)
            self.assertEqual(
                [v["version"] for v in found if v["past_sweep_window"]], ["1.0.0"]
            )
            self.assertEqual(
                sorted(v["version"] for v in found), ["1.0.0", "1.1.0", "1.2.0"]
            )

    def test_an_unmarked_version_has_no_age_and_is_never_past_the_window(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", None, 10))
            self._registry(root)
            (found,), _ = self._run(root)
            self.assertIsNone(found["orphaned_at"])
            self.assertIsNone(found["marker_age_days"])
            self.assertFalse(found["past_sweep_window"])

    def test_a_missing_registry_reports_nothing_and_says_why(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(30), 10))
            found, note = self._run(root)
            self.assertEqual(found, [])
            self.assertIn("installed_plugins.json", note)
            self.assertEqual(_scan(root)["unreferenced_versions"], [])

    def test_an_unparsable_registry_reports_nothing_and_says_why(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(30), 10))
            (root / "plugins" / "installed_plugins.json").write_text(
                "{", encoding="utf-8"
            )
            found, note = self._run(root)
            self.assertEqual(found, [])
            self.assertIsNotNone(note)

    def test_a_registry_for_another_root_does_not_mark_everything_unreferenced(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(30), 10))
            self._registry(
                root, "/elsewhere/plugins/cache/mkt/plug/1.0.0", current=False
            )
            found, note = self._run(root)
            self.assertEqual(found, [])
            self.assertIn("may belong to another root", note)

    def test_the_audit_writes_nothing_inside_the_root(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(30), 10))
            self._registry(root)
            before = sorted(p.relative_to(root) for p in root.rglob("*"))
            _scan(root)
            self.assertEqual(
                before, sorted(p.relative_to(root) for p in root.rglob("*"))
            )

    def test_the_reader_opens_only_the_registry_and_orphan_markers(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(1), 10))
            self.assertEqual(
                engine.read_text_guarded(
                    root, "plugins/cache/mkt/plug/1.0.0/.orphaned_at"
                ),
                str(self._ms(1)),
            )
            with self.assertRaises(engine.SecretReadRefused):
                engine.read_text_guarded(root, "plugins/cache/mkt/plug/1.0.0/payload")

    def test_a_symlinked_marker_is_not_followed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            outside = root / "outside.txt"
            outside.write_text("123", encoding="utf-8")
            self._cache(root, ("1.0.0", None, 10))
            marker = root / "plugins/cache/mkt/plug/1.0.0/.orphaned_at"
            marker.symlink_to(outside)
            self._registry(root)
            with self.assertRaises(OSError):
                engine.read_text_guarded(
                    root, "plugins/cache/mkt/plug/1.0.0/.orphaned_at"
                )
            found, _note = self._run(root)
            self.assertIsNone(found[0]["orphaned_at"])

    def test_content_read_lists_only_files_that_were_opened(self) -> None:
        def read_paths(root: Path) -> list[str]:
            return [p for e in _scan(root)["entries"] for p in e["content_read_paths"]]

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._cache(root, ("1.0.0", self._ms(30), 10))
            self.assertEqual(read_paths(root), [])
            self._registry(root)
            self.assertEqual(
                sorted(read_paths(root)),
                [
                    "plugins/cache/mkt/plug/1.0.0/.orphaned_at",
                    "plugins/installed_plugins.json",
                ],
            )

    def _many(self, root: Path, count: int) -> None:
        """`count` unreferenced versions `v000`, `v001`, ... whose size grows with the index."""
        self._cache(root, *((f"v{i:03d}", None, 10 + i) for i in range(count)))
        self._registry(root)

    def _main(self, root: Path, *extra: str) -> dict:
        argv = ["--root", str(root), "--samples", "1", "--sample-interval", "0", *extra]
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            self.assertEqual(engine.main(argv), 0)
        return json.loads(buffer.getvalue())

    def test_over_the_cap_the_json_keeps_the_largest_and_counts_the_rest(self) -> None:
        cap = engine.UNREFERENCED_VERSIONS_CAP
        total = cap + 7
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._many(root, total)
            report = self._main(root)
        listed = [v["version"] for v in report["unreferenced_versions"]]
        self.assertEqual(len(listed), cap)
        self.assertEqual(report["unreferenced_versions_total"], total)
        self.assertTrue(report["unreferenced_versions_truncated"])
        self.assertEqual(
            listed, [f"v{i:03d}" for i in range(total - 1, total - 1 - cap, -1)]
        )
        self.assertIn("--versions-out", report["unreferenced_versions_note"])
        self.assertNotIn("unreferenced_versions_file", report)

    def test_at_or_under_the_cap_nothing_is_truncated(self) -> None:
        cap = engine.UNREFERENCED_VERSIONS_CAP
        for count in (cap, cap - 1):
            with self.subTest(count=count), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                self._many(root, count)
                report = self._main(root)
                self.assertFalse(report["unreferenced_versions_truncated"])
                self.assertEqual(report["unreferenced_versions_total"], count)
                self.assertEqual(len(report["unreferenced_versions"]), count)
                self.assertIsNone(report["unreferenced_versions_note"])

    def test_versions_out_holds_every_entry_and_is_not_scanned(self) -> None:
        total = engine.UNREFERENCED_VERSIONS_CAP + 7
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "claude"
            root.mkdir()
            self._many(root, total)
            out = root / "versions.json"
            report = self._main(root, "--versions-out", str(out))
            full = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(len(full), total)
        self.assertEqual(
            [v["version"] for v in full],
            [f"v{i:03d}" for i in range(total - 1, -1, -1)],
        )
        self.assertEqual(report["unreferenced_versions_file"]["path"], str(out))
        self.assertEqual(report["unreferenced_versions_file"]["count"], total)
        self.assertIn("versions.json", report["self_excluded"])
        self.assertIn(str(out), report["unreferenced_versions_note"])


class TestVersionsOutWriteFailure(unittest.TestCase):
    def test_unwritable_versions_out_is_a_clean_usage_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                rc = engine.main(
                    [
                        "--root",
                        str(root),
                        "--samples",
                        "1",
                        "--sample-interval",
                        "0",
                        "--versions-out",
                        str(root / "missing" / "out.json"),
                    ]
                )
        self.assertEqual(rc, 2)
        self.assertIn("cannot write --versions-out", err.getvalue())


class TestCsvWriteFailure(unittest.TestCase):
    def test_unwritable_csv_is_a_clean_usage_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                rc = engine.main(
                    [
                        "--root",
                        str(root),
                        "--samples",
                        "1",
                        "--sample-interval",
                        "0",
                        "--csv",
                        str(root / "missing" / "out.csv"),
                    ]
                )
        self.assertEqual(rc, 2)
        self.assertIn("cannot write --csv", err.getvalue())


class TestSharedInstallTreeDeepening(unittest.TestCase):
    """H1/H2 regression tests: remote/ surface, strict UTF-8, temp_git_* separation, stat-only projects."""

    def test_remote_surface_is_classified_as_kept(self) -> None:
        surface, _note = engine.classify_entry("remote/session-1.json")
        self.assertEqual(surface, engine.KEPT)

    def test_invalid_utf8_in_settings_fails_closed_as_unparsable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.json").write_bytes(b'{"cleanupPeriodDays": 7}\xff')
            retention = engine.read_retention(root)
            self.assertTrue(str(retention["user_settings_parse"]).startswith("failed:"))
            ids = [f["id"] for f in retention["findings"]]
            self.assertIn("settings-unparsable-pauses-sweep", ids)

    def test_invalid_utf8_in_installed_plugins_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            vdir = root / "plugins" / "cache" / "mkt" / "plug" / "1.0.0"
            vdir.mkdir(parents=True)
            (vdir / "payload").write_bytes(b"x" * 10)
            (root / "plugins" / "installed_plugins.json").write_bytes(
                b'{"version":2,"plugins":{"plug@mkt":[{"installPath":"/x/\xff"}]}}'
            )
            rows, _ = engine.walk_tree(root, [])
            found, note = engine.unreferenced_versions(root, rows, now=1_800_000_000.0)
            self.assertEqual(found, [])
            self.assertIsNotNone(note)

    def test_temp_git_nested_dirs_are_excluded_from_unreferenced_versions(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cur = root / "plugins" / "cache" / "mkt" / "plug" / "1.0.0"
            cur.mkdir(parents=True)
            (cur / "payload").write_bytes(b"x" * 10)
            tg = (
                root
                / "plugins"
                / "cache"
                / "temp_git_98765_abc"
                / ".git"
                / "objects"
                / "pack"
            )
            tg.mkdir(parents=True)
            (tg / "pack-1.idx").write_bytes(b"y" * 500)
            (root / "plugins" / "installed_plugins.json").write_text(
                json.dumps(
                    {
                        "version": 2,
                        "plugins": {
                            "plug@mkt": [{"scope": "user", "installPath": str(cur)}]
                        },
                    }
                ),
                encoding="utf-8",
            )
            rows, _ = engine.walk_tree(root, [])
            found, note = engine.unreferenced_versions(root, rows, now=1_800_000_000.0)
            self.assertIsNone(note)
            self.assertEqual(found, [])

    def test_temp_git_clones_are_reported_apart_and_report_only(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache = root / "plugins" / "cache"
            (cache / "mkt" / "plug" / "1.0.0").mkdir(parents=True)
            (cache / "mkt" / "plug" / "1.0.0" / "payload").write_bytes(b"x" * 10)
            big = cache / "temp_git_1775652472167_8bp378"
            (big / ".git" / "objects").mkdir(parents=True)
            (big / ".git" / "objects" / "pack-1.idx").write_bytes(b"y" * 500)
            (big / ".orphaned_at").write_text("1775652472167", encoding="utf-8")
            (cache / "temp_git_unnamed").mkdir()

            block = _scan(root)["temp_git_clones"]

            self.assertEqual(block["total"], 2)
            self.assertEqual(block["bytes"], 513)
            self.assertFalse(block["truncated"])
            self.assertEqual(block["surface"], engine.UNCLASSIFIED)
            self.assertEqual(block["reading"]["verdict"], "unclassified-report-only")
            self.assertEqual(block["reading"]["evidence"], engine.NO_UPSTREAM_ROW)
            self.assertIn("not a deletion authorization", block["reading"]["why"])
            first, second = block["clones"]
            self.assertEqual(
                first["path"], "plugins/cache/temp_git_1775652472167_8bp378"
            )
            self.assertEqual((first["bytes"], first["files"]), (513, 2))
            self.assertTrue(first["orphaned_at_marker"])
            self.assertEqual(first["name_epoch_utc"], "2026-04-08T12:47:52+00:00")
            self.assertEqual(second["path"], "plugins/cache/temp_git_unnamed")
            self.assertEqual((second["bytes"], second["files"]), (0, 0))
            self.assertFalse(second["orphaned_at_marker"])
            self.assertIsNone(second["name_epoch_utc"])
            self.assertIsNone(second["newest"])

    def test_temp_git_clones_list_is_capped_with_the_full_total(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache = root / "plugins" / "cache"
            count = engine.UNREFERENCED_VERSIONS_CAP + 3
            for i in range(count):
                (cache / f"temp_git_{i:03d}").mkdir(parents=True)
            block = _scan(root)["temp_git_clones"]
            self.assertEqual(block["total"], count)
            self.assertEqual(len(block["clones"]), engine.UNREFERENCED_VERSIONS_CAP)
            self.assertTrue(block["truncated"])

    def test_temp_git_named_paths_outside_plugins_cache_are_not_clones(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "temp_git_backup").mkdir()
            (root / "temp_git_backup" / "payload").write_bytes(b"z" * 40)
            (root / "plugins" / "cache").mkdir(parents=True)
            block = _scan(root)["temp_git_clones"]
            self.assertEqual((block["total"], block["bytes"]), (0, 0))
            self.assertEqual(block["clones"], [])

    def test_projects_orphan_summary_is_stat_only_and_never_opens_transcripts(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            build_tree(root)
            orphan = root / "projects" / "-definitely-gone-project-xyz-999"
            orphan.mkdir(parents=True)
            transcript = orphan / "11111111-2222-3333-4444-555555555555.jsonl"
            transcript.write_text('{"cwd":"/should/not/be/read"}\n', encoding="utf-8")
            report = _scan(root)
            self.assertIn("projects_audit", report)
            orphans = report["projects_audit"]["orphan_slugs"]
            self.assertIn("-definitely-gone-project-xyz-999", orphans)
            for entry in report["entries"]:
                for p in entry["content_read_paths"]:
                    self.assertFalse(p.startswith("projects/"), p)


class TestManagedSettingsDropins(unittest.TestCase):
    """H3: managed-settings.d/*.json drop-in merge, parse-failure reporting, and OS path parity."""

    def test_dropin_overrides_base_cleanup_period_days_alphabetically(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "claude"
            root.mkdir()
            (root / "settings.json").write_text(
                json.dumps({"cleanupPeriodDays": 30}), encoding="utf-8"
            )
            managed_dir = Path(tmp) / "managed"
            managed_dir.mkdir()
            base = managed_dir / "managed-settings.json"
            base.write_text(json.dumps({"cleanupPeriodDays": 14}), encoding="utf-8")
            dropins = managed_dir / "managed-settings.d"
            dropins.mkdir()
            (dropins / "05-early.json").write_text(
                json.dumps({"cleanupPeriodDays": 21}), encoding="utf-8"
            )
            (dropins / "20-late.json").write_text(
                json.dumps({"cleanupPeriodDays": 7}), encoding="utf-8"
            )
            (dropins / "25-unrelated.json").write_text(
                json.dumps({"env": {"FOO": "bar"}}), encoding="utf-8"
            )
            (dropins / ".99-hidden.json").write_text(
                json.dumps({"cleanupPeriodDays": 99}), encoding="utf-8"
            )
            (dropins / "99-notes.txt").write_text("{ not json", encoding="utf-8")
            with _managed_paths([base]):
                retention = engine.read_retention(root)
            self.assertEqual(retention["managed_setting_days"], 7)
            self.assertEqual(retention["effective_days"], 7)
            self.assertEqual(retention["effective_evidence"], engine.MEASURED)
            ids = [f["id"] for f in retention["findings"]]
            self.assertNotIn("managed-settings-unparsable-refuses-start", ids)

    def test_valid_dropin_without_base_withdraws_sweep_paused_finding(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "claude"
            root.mkdir()
            (root / "settings.json").write_text("{ not json", encoding="utf-8")
            managed_dir = Path(tmp) / "managed"
            dropins = managed_dir / "managed-settings.d"
            dropins.mkdir(parents=True)
            base = managed_dir / "managed-settings.json"
            (dropins / "10-retention.json").write_text(
                json.dumps({"cleanupPeriodDays": 7}), encoding="utf-8"
            )
            with _managed_paths([base]):
                retention = engine.read_retention(root)
            ids = [f["id"] for f in retention["findings"]]
            self.assertNotIn("settings-unparsable-pauses-sweep", ids)
            self.assertEqual(retention["managed_setting_days"], 7)
            self.assertEqual(retention["effective_days"], 7)

    def test_unparsable_dropin_emits_refuses_start_finding(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "claude"
            root.mkdir()
            (root / "settings.json").write_text("{}", encoding="utf-8")
            managed_dir = Path(tmp) / "managed"
            dropins = managed_dir / "managed-settings.d"
            dropins.mkdir(parents=True)
            base = managed_dir / "managed-settings.json"
            base.write_text(json.dumps({"cleanupPeriodDays": 14}), encoding="utf-8")
            (dropins / "10-broken.json").write_text("{ not json", encoding="utf-8")
            (dropins / "20-valid.json").write_text(
                json.dumps({"cleanupPeriodDays": 7}), encoding="utf-8"
            )
            with _managed_paths([base]):
                retention = engine.read_retention(root)
            ids = [f["id"] for f in retention["findings"]]
            self.assertIn("managed-settings-unparsable-refuses-start", ids)
            self.assertEqual(retention["managed_setting_days"], "unparsable")

    def test_managed_settings_platform_paths_match_managed_scope_sh(self) -> None:
        import subprocess

        import managed_settings

        scope_sh = Path(__file__).resolve().parents[3] / "lib" / "managed-scope.sh"
        self.assertTrue(scope_sh.is_file(), f"missing {scope_sh}")
        cases = [
            ("Linux", "linux-gnu", {}),
            ("Darwin", "darwin23", {}),
            ("Windows", "msys", {}),
            (
                "Windows",
                "msys",
                {"PROGRAMFILES": r"D:\Apps", "ProgramFiles": r"D:\Apps"},
            ),
        ]
        for py_sys, ostype, extra_env in cases:
            with self.subTest(system=py_sys, env=extra_env):
                env = {
                    k: v for k, v in os.environ.items() if k.upper() != "PROGRAMFILES"
                }
                env.update(extra_env)
                bash = shutil.which("bash") or "bash"
                proc = subprocess.run(  # noqa: S603  # trusted bash executable with fixed test script
                    [
                        bash,
                        "-c",
                        (
                            f'OSTYPE="{ostype}"; source "{scope_sh.as_posix()}"; '
                            "mscope::base_file; mscope::dropin_dir"
                        ),
                    ],
                    env=env,
                    capture_output=True,
                    text=True,
                    check=True,
                )
                sh_base, sh_dropin = proc.stdout.splitlines()
                py_base = str(managed_settings.base_file(system=py_sys, env=extra_env))
                py_dropin = str(
                    managed_settings.dropin_dir(system=py_sys, env=extra_env)
                )
                self.assertEqual(py_base.replace("\\", "/"), sh_base.replace("\\", "/"))
                self.assertEqual(
                    py_dropin.replace("\\", "/"), sh_dropin.replace("\\", "/")
                )


class TestReadOnlyAndDeleteRouting(unittest.TestCase):
    """Audit stays read-only even when asked to delete, and routes deletion to /disk-hygiene:clean."""

    def test_engine_leaves_aged_swept_files_intact(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "fixture-claude"
            for rel, content in (
                ("debug/0c1d2e3f.txt", "old debug output\n"),
                (
                    "shell-snapshots/snapshot-bash-1700000000000-abcd12.sh",
                    "export PATH=/usr/bin\n",
                ),
                ("projects/-tmp-demo/5f0e9a1c.jsonl", '{"type":"user"}\n'),
            ):
                target = root / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(content, encoding="utf-8")
                old_ts = 1_700_000_000
                os.utime(target, (old_ts, old_ts))
            (root / "settings.json").write_text(
                '{"cleanupPeriodDays":30}\n', encoding="utf-8"
            )
            before = {
                rel: (
                    (root / rel).read_text(encoding="utf-8"),
                    (root / rel).stat().st_mtime,
                )
                for rel in (
                    "debug/0c1d2e3f.txt",
                    "shell-snapshots/snapshot-bash-1700000000000-abcd12.sh",
                    "projects/-tmp-demo/5f0e9a1c.jsonl",
                )
            }
            csv_out = Path(tmp) / "listing.csv"
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = engine.main(
                    ["--root", str(root), "--samples", "1", "--csv", str(csv_out)]
                )
            self.assertEqual(rc, 0)
            self.assertTrue(csv_out.is_file())
            for rel, (expected_text, expected_mtime) in before.items():
                path = root / rel
                self.assertTrue(path.is_file(), f"engine deleted {rel}")
                self.assertEqual(path.read_text(encoding="utf-8"), expected_text)
                self.assertEqual(path.stat().st_mtime, expected_mtime)

    def test_skill_declares_non_overridable_no_delete_boundary(self) -> None:
        skill_md = Path(__file__).resolve().parents[1] / "SKILL.md"
        text = skill_md.read_text(encoding="utf-8")
        self.assertIn("## Never modify or delete", text)
        section = text.split("## Never modify or delete", 1)[1].split("\n## ", 1)[0]
        self.assertIn("/disk-hygiene:clean", section)
        self.assertRegex(
            section.lower(),
            r"(?s)even when\s+.*(?:delete|clean|remove)",
        )


if __name__ == "__main__":
    unittest.main()
