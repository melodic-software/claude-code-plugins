#!/usr/bin/env python3

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import audit_performance  # noqa: E402  (path set above)

engine: Any = audit_performance

ROW_KEYS = [
    "id",
    "dimension",
    "summary",
    "locations",
    "evidence",
    "rung",
    "confidence",
    "metrics",
    "size_hint",
    "human_gated",
]


class HandoffRowTest(unittest.TestCase):
    """Each candidate row is pinned whole, because consumers read the printed JSON."""

    def rows(self, report: dict[str, Any]) -> list[dict[str, Any]]:
        rows = engine.build_handoff_candidates(report)
        for row in rows:
            self.assertEqual(list(row), ROW_KEYS)
            self.assertEqual(row["locations"], [{"path": "."}])
        return rows

    def grades(self, report: dict[str, Any]) -> list[tuple[Any, ...]]:
        keys = ("id", "dimension", "rung", "confidence", "size_hint", "human_gated")
        return [tuple(row[key] for key in keys) for row in self.rows(report)]

    def test_every_dimension_keeps_its_id_and_grade(self) -> None:
        report: dict[str, Any] = {
            "sweep_health": {"findings": ["last-cleanup-stale"]},
            "cli": {"slow_version_probe": True, "seconds": 7.5, "version": "9"},
            "fan_out": {
                "spawn_cost": {"findings": ["slow-spawn"], "min_ms": 1, "max_ms": 2},
                "statusline": {"invocation_shape_findings": ["nested"]},
            },
            "kernel_objects": {"state_label": "token-leak"},
        }
        high, low = (1, "high"), (3, "medium-low")
        shape = "statusline-invocation-shape"
        self.assertEqual(
            self.grades(report),
            [
                ("sweep-health:last-cleanup-stale", "sweep-health", *low, "S", True),
                ("slow-cli-probe:claude-version", "slow-cli-probe", *high, "M", True),
                ("spawn-cost:slow-spawn", "spawn-cost", *high, "M", True),
                (f"{shape}:nested", shape, *low, "S", False),
                ("kernel-objects:token-leak", "kernel-objects", *high, "L", True),
            ],
        )

    def test_a_hook_row_is_pinned_whole(self) -> None:
        finding = {"event": "Stop", "source": "s", "hook_id": "h", "findings": ["f"]}
        fan_out = {"hooks": {"invocation_shape_findings": [finding]}}
        [row] = self.rows({"fan_out": fan_out})
        self.assertRegex(row["id"], r"^hook-invocation-shape:stop:f:[0-9a-f]{8}$")
        self.assertEqual(row["dimension"], "hook-invocation-shape")
        self.assertEqual(row["summary"], "Stop hook command flagged f")
        self.assertEqual(row["evidence"], "Stop hook (s): f")
        self.assertEqual(
            row["metrics"], {"event": "Stop", "source": "s", "finding": "f"}
        )
        keys = ("rung", "confidence", "size_hint", "human_gated")
        self.assertEqual([row[key] for key in keys], [3, "medium-low", "S", False])


class HandoffGapTest(unittest.TestCase):
    def test_an_invalid_sources_file_is_a_gap_and_exits_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            sources = Path(tmp) / "sources.json"
            sources.write_text("{", encoding="utf-8")
            done = subprocess.run(  # noqa: S603
                [
                    sys.executable,
                    engine.__file__,
                    "--unattended",
                    "--json",
                    "--sources-file",
                    str(sources),
                ],
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=120,
            )
        self.assertEqual(done.returncode, 0, done.stderr)
        envelope = json.loads(done.stdout)
        self.assertEqual(done.stdout, json.dumps(envelope, indent=2) + "\n")
        self.assertEqual(envelope["status"], "gap")
        self.assertEqual(envelope["candidates"], [])
        [gap] = envelope["gaps"]
        self.assertEqual(gap["code"], "sources-file-error")
        self.assertEqual(gap["surface"], str(sources))

    def test_a_root_of_empty_folders_reports_the_same_gap_as_an_empty_root(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            empty, [gap] = engine.assess_config_root(root)
            report: dict[str, Any] = {"tree_census": {"total_files": 0}, "gaps": []}
            engine._record_empty_census_gap(report, root)
        self.assertTrue(empty)
        self.assertEqual(report["gaps"], [gap])
        self.assertTrue(report["empty_root"])


class DrainingPopulationTest(unittest.TestCase):
    def test_exits_with_no_starts_are_draining(self) -> None:
        first = [{"pid": 1, "name": "node"}, {"pid": 2, "name": "node"}]
        for second in (first[:1], []):
            result = engine.population_trend(
                first, second, 3.0, engine.KernelFilterOptions(platform="darwin")
            )
            self.assertEqual(result["most_active"][0]["verdict"], "draining")


class SweepHealthTest(unittest.TestCase):
    def test_settings_that_are_not_utf8_pause_the_sweep(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "settings.json").write_bytes(b'{"model": "\xff"}')
            health = engine.sweep_health(Path(tmp))
        self.assertIs(health["settings_parse_ok"], False)
        self.assertIn("settings-unparsable-pauses-sweep", health["findings"])


class WinningInstallTest(unittest.TestCase):
    def test_the_most_specific_record_of_this_project_wins(self) -> None:
        installs = [
            {"scope": "user", "installPath": "/u"},
            {"scope": "local", "installPath": "/l", "projectPath": "/repo"},
            {"scope": "project", "installPath": "/p", "projectPath": "/repo"},
        ]
        for project, path in ((Path("/repo"), "/l"), (Path("/x"), "/u"), (None, "/u")):
            self.assertEqual(engine.winning_install_path(installs, project), path)


if __name__ == "__main__":
    unittest.main()
