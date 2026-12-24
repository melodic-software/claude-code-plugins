#!/usr/bin/env python3
# test-scope: scripts/lib/plugin_bundle_manifests.py scripts/eval_grader_bundle_map.py
from __future__ import annotations

import importlib
import pathlib
import sys
import tempfile
import unittest

_REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
if str(_REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(_REPO_ROOT))

_bundle_map = importlib.import_module("scripts.eval_grader_bundle_map")
_manifests = importlib.import_module("scripts.lib.plugin_bundle_manifests")
load_bundle_map = _bundle_map.load_bundle_map
iter_primary_bundle_pairs = _manifests.iter_primary_bundle_pairs
list_primary_bundle_manifests = _manifests.list_primary_bundle_manifests


def _write(root: pathlib.Path, rel: str, content: str) -> None:
    target = root / rel
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(content, encoding="utf-8")


class PluginBundleManifestsTest(unittest.TestCase):
    def test_lists_root_file_first_then_sorted_dir_txt_ignoring_non_txt(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "scripts/plugin-bundles.txt",
                "lib/root.sh plugins/root/lib/root.sh\n",
            )
            _write(
                root,
                "scripts/plugin-bundles.d/z-shell.txt",
                "lib/z.sh plugins/z/lib/z.sh\n",
            )
            _write(
                root,
                "scripts/plugin-bundles.d/a-contracts.txt",
                "# leading comment\n\nlib/a.sh plugins/a/lib/a.sh # inline note\n",
            )
            _write(root, "scripts/plugin-bundles.d/README.md", "ignored\n")
            (root / "scripts/plugin-bundles.d/nested.txt").mkdir(parents=True)

            listed = [
                p.relative_to(root).as_posix()
                for p in list_primary_bundle_manifests(root)
            ]
            self.assertEqual(
                listed,
                [
                    "scripts/plugin-bundles.txt",
                    "scripts/plugin-bundles.d/a-contracts.txt",
                    "scripts/plugin-bundles.d/z-shell.txt",
                ],
            )
            self.assertEqual(
                list(iter_primary_bundle_pairs(root)),
                [
                    ("lib/root.sh", "plugins/root/lib/root.sh"),
                    ("lib/a.sh", "plugins/a/lib/a.sh"),
                    ("lib/z.sh", "plugins/z/lib/z.sh"),
                ],
            )

    def test_load_bundle_map_expands_dir_manifests_and_parts(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "scripts/plugin-bundles.d/a-contracts.txt",
                "docs/contracts/x.md plugins/alpha/reference/x.md\n",
            )
            _write(
                root,
                "scripts/plugin-bundles.d/b-shell.txt",
                "lib/helper.sh plugins/alpha/lib/helper.sh # comment\n",
            )
            _write(
                root,
                "scripts/plugin-bundle-parts.txt",
                "lib/helper.sh lib/helper-part.awk\n",
            )

            self.assertEqual(
                load_bundle_map(root),
                {
                    "plugins/alpha/reference/x.md": "docs/contracts/x.md",
                    "plugins/alpha/lib/helper.sh": "lib/helper.sh",
                    "plugins/alpha/lib/helper-part.awk": "lib/helper-part.awk",
                },
            )


if __name__ == "__main__":
    unittest.main()
