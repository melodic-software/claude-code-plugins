#!/usr/bin/env python3
from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

if str(LIB_DIR := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(LIB_DIR))

import policy_cascade


class PolicyCascadeTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name).resolve()
        self.home = self.base / "home"
        self.project = self.base / "project"

    def _load(self, user_file: Path | None = None) -> dict[str, Any]:
        with mock.patch.object(Path, "home", return_value=self.home):
            return policy_cascade.load_policy(
                None, self.project, None if user_file is None else str(user_file)
            )

    @staticmethod
    def _write_globs(path: Path, glob: str) -> None:
        path.write_text(
            json.dumps({"version": 1, "additional_protected_path_globs": [glob]}),
            encoding="utf-8",
        )

    def test_baseline_snapshot_is_cached_and_immutable(self) -> None:
        policy_cascade.load_baseline_snapshot.cache_clear()
        first = policy_cascade.load_baseline_snapshot()
        second = policy_cascade.load_baseline_snapshot()
        self.assertIs(first, second)
        self.assertIsInstance(first.protected_exact_names, frozenset)
        self.assertIsInstance(first.protected_exact_names_casefolded, frozenset)
        self.assertIsInstance(first.protected_name_globs, tuple)
        self.assertIsInstance(first.disk_image_name_globs, tuple)
        info = policy_cascade.load_baseline_snapshot.cache_info()
        self.assertEqual(1, info.misses)
        self.assertGreaterEqual(info.hits, 1)

        p1 = policy_cascade.baseline_policy()
        p1["protected_exact_names"].append("MUTATED")
        p1["hints"].clear()
        p2 = policy_cascade.baseline_policy()
        self.assertNotIn("MUTATED", p2["protected_exact_names"])
        self.assertGreater(len(p2["hints"]), 0)

    def test_baseline_protected_names_does_not_reread_disk_after_first_load(
        self,
    ) -> None:
        policy_cascade.load_baseline_snapshot.cache_clear()
        _ = policy_cascade.baseline_protected_names()
        with mock.patch.object(
            policy_cascade, "load_json", side_effect=AssertionError("re-read disk")
        ):
            names = policy_cascade.baseline_protected_names()
            globs = policy_cascade.baseline_protected_name_globs()
            disk_globs = policy_cascade.baseline_disk_image_name_globs()
            snap_names = policy_cascade.snapshot_protected_exact_names(
                {"policy": {"protected_exact_names": ["CustomVault"]}}
            )
        self.assertIn("Documents", names)
        self.assertTrue(len(globs) > 0)
        self.assertTrue(len(disk_globs) > 0)
        self.assertIn("Documents", snap_names)
        self.assertIn("CustomVault", snap_names)

    def test_a_hint_the_same_overlay_adds_and_disables_is_off(self) -> None:
        overlay = self.base / "overlay.json"
        hint = {
            "os": ["all"],
            "kind": "name_glob",
            "pattern": "*.stage",
            "confidence_ceiling": "low",
            "reason": "Staging leftovers",
        }
        overlay.write_text(
            json.dumps(
                {
                    "version": 1,
                    "additional_hints": [
                        {"id": name, **hint} for name in ("on", "off")
                    ],
                    "disabled_hint_ids": ["off"],
                }
            ),
            encoding="utf-8",
        )
        hints = {hint["id"] for hint in policy_cascade.load_policy(overlay)["hints"]}
        self.assertIn("on", hints)
        self.assertNotIn("off", hints)

    def test_standing_cascade_and_repo_elevation_floor(self) -> None:
        (self.home / ".config" / "disk-hygiene").mkdir(parents=True)
        (self.project / "docs" / "conventions").mkdir(parents=True)
        user_file = self.home / ".config" / "disk-hygiene" / "policy.json"
        team_file = self.project / "docs" / "conventions" / "disk-hygiene.yaml"

        user_file.write_text(
            json.dumps({"version": 2, "elevation": "uac-prompt"}), encoding="utf-8"
        )
        team_file.write_text(
            'version: 2\nadditional_protected_path_globs:\n  - "keep/**"\n',
            encoding="utf-8",
        )
        policy = self._load(user_file)
        self.assertEqual("uac-prompt", policy["elevation"])
        self.assertIn("keep/**", policy["additional_protected_path_globs"])
        self.assertEqual([], policy["policy_warnings"])

        team_file.write_text("version: 2\nelevation: uac-prompt\n", encoding="utf-8")
        with self.assertRaises(policy_cascade.PolicyError):
            self._load()

    def test_team_layer_extends_inventory_bounded_stores_and_bad_entries_fail(
        self,
    ) -> None:
        (self.project / "docs" / "conventions").mkdir(parents=True)
        team_file = self.project / "docs" / "conventions" / "disk-hygiene.yaml"
        team_file.write_text(
            "version: 1\nadditional_inventory_bounded_stores:\n"
            '  - glob: "vendor/blobs"\n    reason: "artifact mirror"\n',
            encoding="utf-8",
        )
        policy = self._load()
        globs = [
            policy_cascade.protection_glob_pattern(e)
            for e in policy["inventory_bounded_stores"]
        ]
        self.assertIn(".npm", globs)
        self.assertEqual("vendor/blobs", globs[-1])
        team_file.write_text(
            "version: 1\nadditional_inventory_bounded_stores:\n  - glob: x\n    size: 1\n",
            encoding="utf-8",
        )
        with self.assertRaisesRegex(
            policy_cascade.PolicyError, "inventory bounded store objects"
        ):
            self._load()

    def test_retired_claude_policy_files_are_not_read_and_warn(self) -> None:
        (self.home / ".claude").mkdir(parents=True)
        (self.project / ".claude").mkdir(parents=True)
        old_user = self.home / ".claude" / "disk-hygiene.json"
        old_project = self.project / ".claude" / "disk-hygiene.json"
        self._write_globs(old_user, "old-u/**")
        self._write_globs(old_project, "old-p/**")
        policy = self._load()
        self.assertEqual(["baseline"], policy["policy_sources"])
        self.assertEqual([], policy["additional_protected_path_globs"])
        self.assertEqual(2, len(policy["policy_warnings"]))
        joined = "\n".join(policy["policy_warnings"])
        self.assertIn(str(old_user), joined)
        self.assertIn(str(old_project), joined)
        self.assertIn("is not read", joined)

    def test_user_policy_pointing_at_retired_path_reads_it_without_warning(
        self,
    ) -> None:
        (self.home / ".claude").mkdir(parents=True)
        (self.project / ".claude").mkdir(parents=True)
        old_user = self.home / ".claude" / "disk-hygiene.json"
        old_project = self.project / ".claude" / "disk-hygiene.json"
        self._write_globs(old_user, "client/**")
        policy = self._load(old_user)
        self.assertEqual(["baseline", str(old_user)], policy["policy_sources"])
        self.assertEqual(["client/**"], policy["additional_protected_path_globs"])
        self.assertEqual([], policy["policy_warnings"])

        old_user.unlink()
        self._write_globs(old_project, "proj-keep/**")
        policy = self._load(old_project)
        self.assertEqual(["baseline", str(old_project)], policy["policy_sources"])
        self.assertEqual(["proj-keep/**"], policy["additional_protected_path_globs"])
        self.assertEqual([], policy["policy_warnings"])

    def test_a_missing_user_policy_file_supplies_no_layer_and_warns(self) -> None:
        missing = self.base / "missing.json"
        warnings: list[str] = []
        layers = policy_cascade.standing_policy_paths(
            None, str(missing), warnings, home=self.base
        )
        self.assertEqual([], layers)
        self.assertEqual(1, len(warnings))
        self.assertIn(f"names {missing}, which is not a file", warnings[0])

    def test_convention_home_prefers_automation_json_over_agents_md(self) -> None:
        (self.project / "config").mkdir(parents=True)
        (self.project / "legacy").mkdir(parents=True)
        (self.project / "automation.json").write_text(
            json.dumps({"conventions": {"home": "config"}}), encoding="utf-8"
        )
        (self.project / "AGENTS.md").write_text(
            "<!-- BEGIN GENERATED: convention-home -->\n"
            "Live in `legacy`.\n"
            "<!-- END GENERATED: convention-home -->\n",
            encoding="utf-8",
        )
        team_file = self.project / "config" / "disk-hygiene.yaml"
        team_file.write_text(
            'version: 1\nadditional_protected_path_globs:\n  - "from-auto/**"\n',
            encoding="utf-8",
        )
        (self.project / "legacy" / "disk-hygiene.yaml").write_text(
            'version: 1\nadditional_protected_path_globs:\n  - "from-legacy/**"\n',
            encoding="utf-8",
        )
        self.assertEqual(
            self.project / "config", policy_cascade.convention_home(self.project)
        )
        policy = self._load()
        self.assertEqual(["from-auto/**"], policy["additional_protected_path_globs"])

    def test_convention_home_fails_closed_on_malformed_or_declined_regions(
        self,
    ) -> None:
        (self.project / "docs" / "conventions").mkdir(parents=True)
        (self.project / "docs" / "conventions" / "disk-hygiene.yaml").write_text(
            'version: 1\nadditional_protected_path_globs:\n  - "fallback/**"\n',
            encoding="utf-8",
        )
        begin = "<!-- BEGIN GENERATED: convention-home -->"
        end = "<!-- END GENERATED: convention-home -->"
        cases = {
            "declined": f"{begin}\ndeclined\n{end}\n",
            "mixed": f"{begin}\ndeclined\n`docs/conventions`\n{end}\n",
            "many": f"{begin}\n`docs/conventions`\n`other`\n{end}\n",
            "nested": f"{begin}\n{begin}\n`docs/conventions`\n{end}\n{end}\n",
            "unterminated": f"{begin}\n`docs/conventions`\n",
            "invalid-path": f"{begin}\n`../outside`\n{end}\n",
            "missing-dir": f"{begin}\n`no-such-dir`\n{end}\n",
        }
        for label, content in cases.items():
            with self.subTest(label=label):
                (self.project / "AGENTS.md").write_text(content, encoding="utf-8")
                self.assertIsNone(policy_cascade.convention_home(self.project))
                self.assertEqual(
                    set(), policy_cascade.repository_policy_paths(self.project)
                )
                policy = self._load()
                self.assertEqual(["baseline"], policy["policy_sources"])
                self.assertEqual([], policy["additional_protected_path_globs"])


if __name__ == "__main__":
    unittest.main()
