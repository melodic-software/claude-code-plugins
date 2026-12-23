#!/usr/bin/env python3
# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene.py plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py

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


class EmptiedContainerTest(unittest.TestCase):
    def setUp(self) -> None:
        stubs: dict[str, object] = {
            "standing_policy_paths": [],
            "handle_state": ("clear", None),
            "tracked_blocker": None,
        }
        for name, value in stubs.items():
            patcher = mock.patch.object(hygiene, name, return_value=value)
            self.addCleanup(patcher.stop)
            patcher.start()

    def test_unreadable_emptied_container_is_contested_not_drifted(self) -> None:
        original = hygiene.current_descendants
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
                    hygiene, "current_descendants", side_effect=descendants
                ):
                    result = hygiene.handoff_verify(snapshot, ["outer/junk.tmp"])
                self.assertEqual(
                    [{"path": "outer", "verdict": "contested", "reasons": [reason]}],
                    result["emptied_containers"],
                )


if __name__ == "__main__":
    unittest.main()
