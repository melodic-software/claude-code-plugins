#!/usr/bin/env python3

from __future__ import annotations

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import registry_manager as rm  # noqa: E402

RESULTS_HEADER = (
    "number\trepo\ttracked_status\tcurrent_state\tstate_reason\tclosed_at"
    "\tcurrent_title\ttransition\n"
)
ADD_FLAGS = [
    "--url",
    "https://example.test/7",
    "--category",
    "degraded",
    "--feature",
    "f",
    "--impact",
    "i",
]


def add_argv(tmp: str, title: str = "t") -> list[str]:
    results = Path(tmp) / "add-results.tsv"
    results.write_text(
        RESULTS_HEADER + f"7\to/r\tuntracked\tOPEN\t\t\t{title}\tUNCHANGED\n",
        encoding="utf-8",
    )
    return ["add", "7", "--repo", "o/r", "--title-from", str(results), *ADD_FLAGS]


def run(argv: list[str]) -> tuple[int, str, str]:
    out, err = io.StringIO(), io.StringIO()
    saved = sys.argv
    sys.argv = ["registry_manager.py", *argv]
    try:
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                rm.main()
                rc = 0
            except SystemExit as exc:
                rc = exc.code if isinstance(exc.code, int) else 1
    finally:
        sys.argv = saved
    return rc, out.getvalue(), err.getvalue()


class TestWriteGate(unittest.TestCase):
    def test_add_writes_the_registry(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            rc, out, _ = run(["--data-dir", tmp, *add_argv(tmp)])
            self.assertEqual(rc, 0)
            self.assertNotIn("dry_run", json.loads(out))
            saved = json.loads((Path(tmp) / "registry.json").read_text())
            self.assertEqual(len(saved["issues"]), 1)

    def test_dry_run_reports_without_writing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            rc, out, _ = run(["--data-dir", tmp, "--dry-run", *add_argv(tmp)])
            self.assertEqual(rc, 0)
            self.assertTrue(json.loads(out)["dry_run"])
            self.assertFalse((Path(tmp) / "registry.json").exists())

    def test_reads_do_not_create_the_data_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "absent"
            rc, out, _ = run(["--data-dir", str(target), "stats"])
            self.assertEqual(rc, 0)
            self.assertEqual(json.loads(out)["data"]["total"], 0)
            self.assertFalse(target.exists())

    def test_unwritable_data_dir_is_a_clean_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            blocker = Path(tmp) / "file"
            blocker.write_text("x", encoding="utf-8")
            rc, _, err = run(["--data-dir", str(blocker / "sub"), *add_argv(tmp)])
            self.assertEqual(rc, 2)
            self.assertIn("Error writing", err)


class TestAdd(unittest.TestCase):
    def test_title_from_stores_a_shell_active_title_verbatim(self) -> None:
        title = 'Bug "$(touch pwned)" in `hooks`'
        with tempfile.TemporaryDirectory() as tmp:
            rc, _, _ = run(["--data-dir", tmp, *add_argv(tmp, title)])
            self.assertEqual(rc, 0)
            saved = json.loads((Path(tmp) / "registry.json").read_text())
            self.assertEqual(saved["issues"][0]["title"], title)

    def test_a_title_on_the_command_line_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            argv = ["add", "7", "--repo", "o/r", "--title", "t", *ADD_FLAGS]
            rc, _, err = run(["--data-dir", tmp, *argv])
            self.assertEqual(rc, 2)
            self.assertIn("--title-from", err)
            self.assertFalse((Path(tmp) / "registry.json").exists())


class TestUpdate(unittest.TestCase):
    def write_results(self, tmp: str, rows: str) -> str:
        path = Path(tmp) / "check-all-results.tsv"
        path.write_text(RESULTS_HEADER + rows, encoding="utf-8")
        return str(path)

    def test_title_from_reads_the_row_title_from_the_results_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run(["--data-dir", tmp, *add_argv(tmp)])
            results = self.write_results(
                tmp,
                "7\tother/r\topen\tOPEN\t\t\twrong row\tUNCHANGED\n"
                "7\to/r\topen\tOPEN\t\t\tt2 $(touch x) `y`\tUNCHANGED\n",
            )
            argv = ["--data-dir", tmp, "update", "7", "--repo", "o/r"]
            rc, out, _ = run([*argv, "--title-from", results])
            self.assertEqual(rc, 0)
            self.assertIn("title", json.loads(out)["data"]["changed"])
            saved = json.loads((Path(tmp) / "registry.json").read_text())
            self.assertEqual(saved["issues"][0]["title"], "t2 $(touch x) `y`")

    def test_title_from_without_a_title_for_the_row_is_an_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run(["--data-dir", tmp, *add_argv(tmp)])
            results = self.write_results(tmp, "7\to/r\topen\t\t\t\t\tFETCH_FAILED\n")
            argv = ["--data-dir", tmp, "update", "7", "--repo", "o/r"]
            rc, _, err = run([*argv, "--title-from", results])
            self.assertEqual(rc, 2)
            self.assertIn("no current_title", err)
            saved = json.loads((Path(tmp) / "registry.json").read_text())
            self.assertEqual(saved["issues"][0]["title"], "t")


class TestMalformedRegistry(unittest.TestCase):
    def test_non_object_registry_is_a_validation_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "registry.json").write_text("[]", encoding="utf-8")
            rc, _, err = run(["--data-dir", tmp, "stats"])
            self.assertEqual(rc, 2)
            self.assertIn("Invalid schema", err)


class TestDataDirResolution(unittest.TestCase):
    """Another plugin's SessionStart hook can export its own data dir into every
    Bash call as CLAUDE_PLUGIN_DATA; the registry must never resolve there."""

    CACHED_ROOT = Path("/h/.claude/plugins/cache/acme/harness-ops/1.2.0")

    def resolve(self, env_value: str, home: Path) -> Path:
        with mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": env_value}):
            with (
                mock.patch.object(Path, "home", return_value=home),
                mock.patch.object(rm, "PLUGIN_ROOT", self.CACHED_ROOT),
            ):
                return rm.resolve_data_dir(None)

    def test_inherited_value_naming_this_plugin_is_used(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            own = Path(tmp) / "harness-ops-acme"
            self.assertEqual(self.resolve(str(own), Path(tmp) / "home"), own.resolve())

    def test_inherited_value_naming_another_plugin_is_ignored(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            got = self.resolve(str(Path(tmp) / "codex-openai-codex"), home)
            self.assertEqual(
                got, home / ".claude" / "plugins" / "data" / "harness-ops-acme"
            )

    def test_outside_the_plugin_cache_the_fallback_is_the_inline_data_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            with (
                mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": ""}),
                mock.patch.object(Path, "home", return_value=home),
                mock.patch.object(rm, "PLUGIN_ROOT", Path("/src/plugins/harness-ops")),
            ):
                got = rm.resolve_data_dir(None)
            self.assertEqual(
                got, home / ".claude" / "plugins" / "data" / "harness-ops-inline"
            )

    def test_the_data_id_is_named_for_the_cached_marketplace(self) -> None:
        cases = {
            "/h/.claude/plugins/cache/acme/harness-ops/1.2.0": "harness-ops-acme",
            "/h/.claude/plugins/cache/my.market/harness-ops/1.0": "harness-ops-my-market",
            "/h/.claude/plugins/cache/acme/harness-ops": "harness-ops-inline",
            "/repo/plugins/harness-ops": "harness-ops-inline",
        }
        for root, want in cases.items():
            self.assertEqual(rm.plugin_data_id(root), want, root)

    def test_explicit_flag_wins_over_any_inherited_value(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            flag = Path(tmp) / "explicit"
            with mock.patch.dict(
                os.environ, {"CLAUDE_PLUGIN_DATA": str(Path(tmp) / "harness-ops-x")}
            ):
                self.assertEqual(rm.resolve_data_dir(flag), flag.resolve())

    def test_unsubstituted_placeholder_flag_is_refused(self) -> None:
        for placeholder in ("${CLAUDE_PLUGIN_DATA}", "<plugin-data>"):
            with self.assertRaises(SystemExit):
                rm.resolve_data_dir(Path(placeholder))

    def test_empty_flag_falls_through_like_an_absent_flag(self) -> None:
        args = rm.build_parser().parse_args(["--data-dir", "", "stats"])
        self.assertIsNone(args.data_dir)
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            with mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": ""}):
                with (
                    mock.patch.object(Path, "home", return_value=home),
                    mock.patch.object(rm, "PLUGIN_ROOT", self.CACHED_ROOT),
                ):
                    got = rm.resolve_data_dir(args.data_dir)
            self.assertEqual(
                got, home / ".claude" / "plugins" / "data" / "harness-ops-acme"
            )


if __name__ == "__main__":
    unittest.main()
