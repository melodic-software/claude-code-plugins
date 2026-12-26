#!/usr/bin/env python3
# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene.py plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py
# test-scope: plugins/disk-hygiene/lib/claude_config_dir.py plugins/disk-hygiene/lib/claude_projects.py plugins/disk-hygiene/lib/data_root_state.py plugins/disk-hygiene/lib/engine_grammar.py plugins/disk-hygiene/lib/hint_conditions.py
# test-scope: plugins/disk-hygiene/lib/plugin_cache_versions.py plugins/disk-hygiene/lib/policy_cascade.py plugins/disk-hygiene/lib/yaml_subset.py
# test-scope: plugins/disk-hygiene/skills/clean/reference/baseline-policy.json plugins/disk-hygiene/skills/clean/scripts/deep_inventory.py plugins/disk-hygiene/skills/clean/scripts/inventory_classifiers.py plugins/disk-hygiene/skills/clean/scripts/investigated_catalog.py plugins/disk-hygiene/skills/clean/scripts/ranking_signals.py

from __future__ import annotations

import importlib
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

hygiene = importlib.import_module("hygiene")
handles = importlib.import_module("hygiene_lib.handles")
plan_preview = importlib.import_module("hygiene_lib.plan_preview")
policy_rules = importlib.import_module("hygiene_lib.policy_rules")
vcs_probes = importlib.import_module("hygiene_lib.vcs_probes")


class EmptiedContainerTest(unittest.TestCase):
    def setUp(self) -> None:
        stubs: tuple[tuple[object, str, object], ...] = (
            (policy_rules, "standing_policy_paths", []),
            (handles, "handle_state", ("clear", None)),
            (vcs_probes, "tracked_blocker", None),
        )
        for owner, name, value in stubs:
            patcher = mock.patch.object(owner, name, return_value=value)
            self.addCleanup(patcher.stop)
            patcher.start()

    def test_unreadable_emptied_container_is_contested_not_drifted(self) -> None:
        original = plan_preview.current_descendants
        for error, reason in (
            (PermissionError(13, "access denied"), "needs-elevation"),
            (OSError(5, "input/output error"), "filesystem-state-unverified"),
        ):
            with (
                self.subTest(reason=reason),
                tempfile.TemporaryDirectory() as temporary,
            ):
                root = Path(temporary) / "target"
                container = root / "outer"
                container.mkdir(parents=True)
                (container / "junk.tmp").write_text("stale", encoding="utf-8")
                snapshot = hygiene.scan_tree(root.resolve(), hygiene.load_policy(None))

                def descendants(
                    target: Path, path: Path, failure: OSError = error, **options: bool
                ) -> set[str]:
                    if path.name == "outer":
                        raise failure
                    return original(target, path, **options)

                with mock.patch.object(
                    plan_preview, "current_descendants", side_effect=descendants
                ):
                    result = hygiene.handoff_verify(snapshot, ["outer/junk.tmp"])
                self.assertEqual(
                    [{"path": "outer", "verdict": "contested", "reasons": [reason]}],
                    result["emptied_containers"],
                )


if __name__ == "__main__":
    unittest.main()
