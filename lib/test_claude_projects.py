"""Tests for the undecodable-name outcomes of lib/claude_projects.py."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import claude_projects as cp


class ResolveUnknownTest(unittest.TestCase):
    def test_undecodable_names_say_why(self) -> None:
        resolver = cp.ProjectSlugResolver(fs_root=Path("/missing-root"), drive_roots={})
        truncated = "-" + "x" * 220
        reasons = {
            "Z--work": "the name is a Windows drive path encoding not accessible on this host",
            "loose": "the name is not a decodable POSIX path encoding",
            truncated: "the name is hash-truncated past 200 characters and no transcript cwd confirmed it",
        }
        for slug, reason in reasons.items():
            with self.subTest(slug=slug):
                got = resolver.resolve_dir(Path("projects") / slug)
                self.assertEqual(
                    (got.status, got.via, got.source_path, got.reason),
                    ("unknown", "unresolvable", None, reason),
                )


if __name__ == "__main__":
    unittest.main()
