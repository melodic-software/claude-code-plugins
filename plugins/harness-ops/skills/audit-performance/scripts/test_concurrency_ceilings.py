#!/usr/bin/env python3
# test-scope: plugins/harness-ops/skills/audit-performance/scripts/concurrency_ceilings.py plugins/harness-ops/skills/audit-performance/scripts/settings_io.py plugins/harness-ops/skills/audit-performance/scripts/audit_performance.py

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import concurrency_ceilings as ceilings_mod


def _write_settings(root: Path, payload: dict[str, object]) -> None:
    root.mkdir(parents=True, exist_ok=True)
    (root / "settings.json").write_text(json.dumps(payload), encoding="utf-8")


class TestConcurrencyCeilings(unittest.TestCase):
    def ceilings(
        self,
        tmp: Path,
        env: dict[str, str],
        total_memory_bytes: int | None = 8 * 1024**3,
    ) -> ceilings_mod.ConcurrencyCeilingsReport:
        root = tmp / ".claude"
        _write_settings(root, {"env": env})
        return ceilings_mod.concurrency_ceilings(
            root, process_env={}, total_memory_bytes=total_memory_bytes
        )

    def test_an_above_default_spawn_depth_is_flagged(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(
                Path(tmp), {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "5"}
            )
            record = result["variables"]["CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"]
            self.assertTrue(record.get("above_documented_default"))
            self.assertEqual(record.get("documented_default"), 3)
            self.assertEqual(result["effective"]["max_subagent_spawn_depth"], 5)

    def test_an_unset_ceiling_reports_the_documented_default_as_effective(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(Path(tmp), {}, total_memory_bytes=8 * 1024**3)
            self.assertEqual(
                result["effective"]["max_concurrent_subagents_per_session"], 64
            )
            self.assertIsNone(
                result["variables"]["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"].get("value")
            )

    def test_low_memory_host_uses_32_as_concurrent_subagent_default(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            unset = self.ceilings(Path(tmp), {}, total_memory_bytes=4 * 1024**3)
            self.assertEqual(
                unset["effective"]["max_concurrent_subagents_per_session"], 32
            )
            above = self.ceilings(
                Path(tmp),
                {"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": "40"},
                total_memory_bytes=4 * 1024**3,
            )
            record = above["variables"]["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"]
            self.assertEqual(record.get("documented_default"), 32)
            self.assertTrue(record.get("above_documented_default"))
            self.assertIn(
                "CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS: above the documented default",
                above["findings"],
            )

    def test_high_memory_host_allows_up_to_64_concurrent_subagents(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            at_default = self.ceilings(
                Path(tmp),
                {"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": "64"},
                total_memory_bytes=8 * 1024**3,
            )
            self.assertFalse(
                at_default["variables"]["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"].get(
                    "above_documented_default"
                )
            )
            above = self.ceilings(
                Path(tmp),
                {"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": "65"},
                total_memory_bytes=8 * 1024**3,
            )
            self.assertTrue(
                above["variables"]["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"].get(
                    "above_documented_default"
                )
            )

    def test_an_undocumented_but_live_variable_is_reported_as_such(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(
                Path(tmp), {"CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS": "1"}
            )
            self.assertIn(
                "CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS: set but undocumented upstream",
                result["findings"],
            )

    def test_zero_on_a_truthiness_gated_flag_is_reported_as_not_a_disable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = self.ceilings(
                Path(tmp), {"CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS": "0"}
            )
            record = result["variables"]["CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS"]
            self.assertTrue(record.get("zero_is_not_a_disable"))
            self.assertTrue(any("TRUTHY" in f for f in result["findings"]))

    def test_the_trap_never_advises_setting_a_flag_to_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            trap = self.ceilings(Path(tmp), {})["trap"]
            self.assertIn("only removing the variable disables it", trap)
            self.assertIn("Never advise setting it to 0", trap)

    def test_settings_env_wins_over_the_engines_own_environment(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / ".claude"
            _write_settings(
                root, {"env": {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "7"}}
            )
            result = ceilings_mod.concurrency_ceilings(
                root,
                process_env={"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "2"},
                total_memory_bytes=8 * 1024**3,
            )
            record = result["variables"]["CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"]
            self.assertEqual(record.get("value"), "7")
            self.assertEqual(record.get("source"), "settings.json env")


if __name__ == "__main__":
    unittest.main()
