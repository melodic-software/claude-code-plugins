#!/usr/bin/env python3
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

if str(REPO_ROOT := Path(__file__).resolve().parent.parent.parent) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scripts.lib.sharded_baseline import (
    ShardedBaselineError,
    ShardFormat,
    display_path,
    format_write_summary,
    guard_legacy_flat_baseline,
    is_single_file_mode,
    load_sharded_baseline,
    shard_name_for_path,
    write_sharded_baseline,
)


def _parse_int_row(line: str, path: Path, lineno: int) -> tuple[str, int]:
    parts = line.split()
    if len(parts) != 2 or not parts[1].isdigit() or int(parts[1]) <= 0:
        msg = f"{path}:{lineno}: malformed row {line!r}"
        raise ShardedBaselineError(msg)
    return parts[0], int(parts[1])


def _format_rows(header: str, entries: dict[str, int]) -> str:
    rows = [f"{k} {v}" for k, v in sorted(entries.items())]
    return header + ("\n".join(rows) + "\n" if rows else "")


def _fmt() -> ShardFormat[str, int]:
    return ShardFormat(
        key_path=lambda k: k,
        format_single=lambda e: _format_rows("# single\n", e),
        format_shard=lambda s, e: _format_rows(f"# shard {s}\n", e),
    )


class TestShardedBaseline(unittest.TestCase):
    def test_shard_name_routes_plugin_and_global(self) -> None:
        self.assertEqual(
            shard_name_for_path("plugins/alpha/skills/x/SKILL.md"), "alpha"
        )
        self.assertEqual(
            shard_name_for_path("plugins/harness-ops/reference/a.md"), "harness-ops"
        )
        self.assertEqual(shard_name_for_path("docs/guide.md"), "_global")
        self.assertEqual(shard_name_for_path("scripts/tool.py"), "_global")
        self.assertEqual(shard_name_for_path("plugins/"), "_global")

    def test_is_single_file_mode(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            existing_file = tmp_path / "flat.txt"
            existing_file.write_text("x\n", encoding="utf-8")
            existing_dir = tmp_path / "shards"
            existing_dir.mkdir()

            self.assertTrue(is_single_file_mode(existing_file))
            self.assertTrue(is_single_file_mode(tmp_path / "future.txt"))
            self.assertTrue(is_single_file_mode(tmp_path / "future.tsv", suffix=".tsv"))
            self.assertFalse(is_single_file_mode(existing_dir))
            self.assertFalse(is_single_file_mode(tmp_path / "future-dir"))

    def test_write_and_load_disjoint_shards_including_global(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base_dir = Path(tmp) / "baselines"
            entries = {
                "plugins/alpha/skills/a/SKILL.md": 5500,
                "plugins/beta/skills/b/SKILL.md": 6200,
                "docs/root.md": 42,
            }
            shard_count = write_sharded_baseline(base_dir, entries, _fmt())
            self.assertEqual(shard_count, 3)
            self.assertTrue((base_dir / "alpha.txt").is_file())
            self.assertTrue((base_dir / "beta.txt").is_file())
            self.assertTrue((base_dir / "_global.txt").is_file())

            loaded, empty = load_sharded_baseline(
                base_dir, parse_row=_parse_int_row, key_path=lambda k: k
            )
            self.assertEqual(loaded, entries)
            self.assertEqual(empty, [])

            beta_path = base_dir / "beta.txt"
            beta_before = beta_path.read_text(encoding="utf-8")
            del entries["plugins/alpha/skills/a/SKILL.md"]
            shard_count = write_sharded_baseline(
                base_dir, entries, _fmt(), changed_shards={"alpha"}
            )
            self.assertEqual(shard_count, 2)
            self.assertFalse((base_dir / "alpha.txt").exists())
            self.assertEqual(beta_path.read_text(encoding="utf-8"), beta_before)

    def test_load_rejects_misplaced_row_and_reports_empty_shard(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base_dir = Path(tmp) / "baselines"
            base_dir.mkdir()
            (base_dir / "empty.txt").write_text("# comment only\n", encoding="utf-8")
            loaded, empty = load_sharded_baseline(
                base_dir, parse_row=_parse_int_row, key_path=lambda k: k
            )
            self.assertEqual(loaded, {})
            self.assertEqual(empty, [base_dir / "empty.txt"])

            (base_dir / "wrong.txt").write_text(
                "plugins/alpha/skills/a/SKILL.md 5500\n", encoding="utf-8"
            )
            with self.assertRaisesRegex(ShardedBaselineError, r"alpha\.txt"):
                load_sharded_baseline(
                    base_dir, parse_row=_parse_int_row, key_path=lambda k: k
                )

    def test_load_rejects_duplicate_key(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            flat = Path(tmp) / "flat.txt"
            flat.write_text(
                "plugins/alpha/a.md 1\nplugins/alpha/a.md 2\n", encoding="utf-8"
            )
            with self.assertRaisesRegex(ShardedBaselineError, "duplicate"):
                load_sharded_baseline(
                    flat, parse_row=_parse_int_row, key_path=lambda k: k
                )

    def test_guard_legacy_flat_baseline(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            legacy_rel = "scripts/old-baseline.txt"
            default_rel = "scripts/new-baselines"
            guard_legacy_flat_baseline(
                tmp_path, legacy_rel, default_rel, env_override=None
            )

            legacy_file = tmp_path / legacy_rel
            legacy_file.parent.mkdir(parents=True, exist_ok=True)
            legacy_file.write_text("", encoding="utf-8")

            guard_legacy_flat_baseline(
                tmp_path, legacy_rel, default_rel, env_override="custom.txt"
            )
            with self.assertRaisesRegex(ShardedBaselineError, r"old-baseline\.txt"):
                guard_legacy_flat_baseline(
                    tmp_path, legacy_rel, default_rel, env_override=None
                )

    def test_display_path_and_write_summary(self) -> None:
        root = Path("/repo")
        self.assertEqual(display_path(root / "scripts/a.txt", root), "scripts/a.txt")
        self.assertEqual(
            display_path(Path("/other/a.txt"), root), str(Path("/other/a.txt"))
        )
        self.assertEqual(
            format_write_summary("gate", "wrote", 2, None, Path("a.txt")),
            "gate: wrote 2 row(s) in a.txt",
        )
        self.assertEqual(
            format_write_summary("gate", "wrote", 2, 1, Path("shards")),
            "gate: wrote 2 row(s) across 1 plugin file(s) in shards",
        )


if __name__ == "__main__":
    unittest.main()
