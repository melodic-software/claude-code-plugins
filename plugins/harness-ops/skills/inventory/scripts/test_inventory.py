#!/usr/bin/env python3
"""Deterministic tests for the disk half of the inventory.

Every case builds its own config dir and repository in a temporary directory,
so the suite never reads this machine's plugins or the network.

Run: python3 test_inventory.py
"""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest
from typing import Any, ClassVar
from unittest import mock

import compare_reports as cr
import inventory as inv
from inventory_lib import disk_instructions, disk_plugins, report

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"


def write_files(root: pathlib.Path, files: dict[str, str]) -> None:
    for rel, text in files.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")


def inv_args(**over: object) -> argparse.Namespace:
    ns = argparse.Namespace(
        config_dir=None,
        project_dir=None,
        builtins_only=False,
        disk_only=True,
        docs_file=None,
        tools_docs_file=None,
        agents_docs_file=None,
        changelog_file=None,
        sources_file="",
        diagnostics_dir=None,
        argv=[],
    )
    for key, value in over.items():
        setattr(ns, key, value)
    return ns


def build_disk_report(**over: object) -> dict[str, Any]:
    with mock.patch.object(report, "managed_policy_dir", return_value=None):
        return report.build_report(inv_args(**over))


class TempDirCase(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = pathlib.Path(tmp.name)


class TestManifestComponentPaths(unittest.TestCase):
    """A declared path replaces the default directory rather than adding to it."""

    def test_dotted_key_resolves(self) -> None:
        m = {"experimental": {"themes": "./custom-themes/"}}
        self.assertEqual(
            disk_plugins._manifest_paths(m, "experimental.themes"), ["./custom-themes/"]
        )

    def test_absent_key_is_none(self) -> None:
        self.assertIsNone(disk_plugins._manifest_paths({}, "agents"))
        self.assertIsNone(
            disk_plugins._manifest_paths({"experimental": {}}, "experimental.themes")
        )

    def test_array_form(self) -> None:
        self.assertEqual(
            disk_plugins._manifest_paths({"commands": ["./a/", "./b/"]}, "commands"),
            ["./a/", "./b/"],
        )

    def test_declared_dir_replaces_default(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            write_files(root, {"agents/default.md": "x", "custom/declared.md": "x"})
            spec = {"dir": "agents", "manifest": "agents", "kind": "dir-of-files"}
            self.assertEqual(
                disk_plugins._scan_component(root, spec, {"agents": ["./custom/"]}),
                ["declared.md"],
            )
            self.assertEqual(
                disk_plugins._scan_component(root, spec, {}), ["default.md"]
            )


class TestUnusableJson(unittest.TestCase):
    def test_a_file_that_is_not_a_json_object_reads_as_absent(self) -> None:
        for content in (b'["x"]', b'"x"', b'{"a": "\xff"}'):
            with self.subTest(content), tempfile.TemporaryDirectory() as td:
                root = pathlib.Path(td)
                plugin = root / "plugins" / "cache" / "mkt" / "p" / "1.0.0"
                (plugin / ".claude-plugin").mkdir(parents=True)
                (plugin / ".claude-plugin" / "plugin.json").write_bytes(content)
                for name in ("settings.json", ".mcp.json"):
                    (root / name).write_bytes(content)
                (root / "plugins" / "known_marketplaces.json").write_text(
                    '{"mkt": ["x"]}', encoding="utf-8"
                )
                got = disk_plugins.scan_disk(root)
                self.assertEqual(got["enabled_plugins"]["total_entries"], 0)
                self.assertEqual(got["config_scope_components"], {})
                self.assertEqual(got["marketplaces"]["mkt"]["plugins"], {})
                self.assertFalse(got["installed_plugins"]["mkt"]["p"]["has_manifest"])

    def test_an_install_location_that_is_not_a_string_lists_no_plugins(self) -> None:
        for location in (["x"], {"a": 1}, 1, True):
            with self.subTest(location), tempfile.TemporaryDirectory() as td:
                root = pathlib.Path(td)
                known = json.dumps({"mkt": {"installLocation": location}})
                write_files(root, {"plugins/known_marketplaces.json": known})
                got = disk_plugins.scan_disk(root)
                self.assertEqual(got["marketplaces"]["mkt"]["plugins"], {})


class TestOutFailure(unittest.TestCase):
    def test_unwritable_out_is_a_clean_usage_error(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                rc = inv.main(
                    [
                        "--disk-only",
                        "--config-dir",
                        d,
                        "--project-dir",
                        d,
                        "--out",
                        str(pathlib.Path(d) / "missing" / "inventory.json"),
                    ]
                )
        self.assertEqual(rc, 2)
        self.assertIn("cannot write --out", err.getvalue())


class TestCliHalves(TempDirCase):
    """`--builtins-only` and `--disk-only` each run one half of the report."""

    PAGES: ClassVar[dict[str, str]] = {
        "--docs-file": "## All commands\n\n"
        "| `/add-dir` | Add a directory |\n"
        "| `/verify` | **[Skill](/s).** Check a change |\n"
        "| `/deep-research` | **[Workflow](/w).** Search widely |\n",
        "--tools-docs-file": "| Tool | Description |\n| :- | :- |\n| `Bash` | Runs |\n",
        "--agents-docs-file": "## Built-in subagents\n\n[tab] Explore\n\nSearches.\n\n"
        "| Agent | Model | Use |\n| :- | :- | :- |\n| claude | Any | Other work |\n",
        "--changelog-file": "## 9.9.9\n\n- Added `/add-dir`\n",
    }

    def run_main(self, *argv: str) -> dict[str, Any]:
        out = io.StringIO()
        with (
            mock.patch.object(report, "managed_policy_dir", return_value=None),
            contextlib.redirect_stdout(out),
        ):
            self.assertEqual(inv.main(list(argv)), 0)
        return json.loads(out.getvalue())

    def test_the_two_halves_are_mutually_exclusive(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = inv.main(["--builtins-only", "--disk-only"])
        self.assertEqual(code, 2)
        self.assertIn("mutually exclusive", err.getvalue())

    def test_builtins_only_reads_each_page_from_its_own_flag(self) -> None:
        argv = ["--builtins-only"]
        for flag, text in self.PAGES.items():
            path = self.base / f"{flag.strip('-')}.md"
            path.write_text(text, encoding="utf-8")
            argv += [flag, str(path)]
        got = self.run_main(*argv)
        self.assertEqual(
            {k: v["file"] for k, v in got["sources"]["docs"].items()},
            dict(
                zip(
                    ("commands", "tools", "agents", "changelog"),
                    argv[2::2],
                    strict=True,
                )
            ),
        )
        self.assertEqual(
            {
                lane: sorted(got[lane])
                for lane in (
                    "builtin_commands",
                    "bundled_skills",
                    "bundled_workflows",
                    "builtin_tools",
                    "builtin_agents",
                )
            },
            {
                "builtin_commands": ["add-dir"],
                "bundled_skills": ["verify"],
                "bundled_workflows": ["deep-research"],
                "builtin_tools": ["Bash"],
                "builtin_agents": ["Explore", "claude"],
            },
        )
        history = got["builtin_commands"]["add-dir"]["changelog"]
        self.assertEqual(history["first_mentioned"], "9.9.9")
        self.assertNotIn("disk", got)
        self.assertNotIn("disk", got["sources"])

    def test_disk_only_reads_no_docs_page_and_writes_nothing(self) -> None:
        for name in ("config", "project"):
            (self.base / name).mkdir()
        with mock.patch.object(report, "read_builtins") as read:
            got = self.run_main(
                "--disk-only",
                "--config-dir",
                str(self.base / "config"),
                "--project-dir",
                str(self.base / "project"),
            )
        read.assert_not_called()
        self.assertEqual(got["sources"], {"disk": {"available": True}})
        self.assertNotIn("integrity", got)
        self.assertEqual(
            sorted(p.name for p in self.base.rglob("*")), ["config", "project"]
        )


class TestInstructionFiles(TempDirCase):
    """Instruction files Claude Code loads, per the memory page's file table:
    user CLAUDE.md and rules, project CLAUDE.md and rules, CLAUDE.local.md,
    AGENTS.md, and the subdirectory files that load on demand."""

    USER_FILES: ClassVar[dict[str, str]] = {
        ".claude/CLAUDE.md": "Prefer short answers.\n",
        ".claude/rules/style.md": "Use plain words.\n",
    }
    REPO_FILES: ClassVar[dict[str, str]] = {
        "CLAUDE.md": "@AGENTS.md\n",
        "AGENTS.md": "Run the tests before committing.\n",
        "CLAUDE.local.md": "My sandbox is at port 8081.\n",
        ".gitignore": "CLAUDE.local.md\n",
        ".claude/rules/general.md": "Write tests first.\n",
        ".claude/rules/api.md": '---\npaths:\n  - "src/api/**/*.ts"\n---\nValidate input.\n',
        "billing/CLAUDE.md": "Amounts are integer cents.\n",
        "billing/invoice.py": "TOTAL = 0\n",
    }

    def setUp(self) -> None:
        super().setUp()
        self.repo = self.base / "repo"
        self.make_repo(self.repo, self.REPO_FILES)

    def make_repo(self, root: pathlib.Path, files: dict[str, str]) -> None:
        write_files(root, files)
        git_exe = shutil.which("git") or "git"
        subprocess.run(  # noqa: S603  # trusted git executable resolved via shutil.which
            [git_exe, "init", "-q", str(root)], check=True
        )

    def make_home(self, name: str) -> pathlib.Path:
        home = self.base / name
        write_files(home, self.USER_FILES)
        return home

    def empty_home(self) -> pathlib.Path:
        home = self.base / "empty-home"
        home.mkdir()
        return home

    def run_from(
        self, cwd: pathlib.Path, home: pathlib.Path, managed: str = "no-managed"
    ) -> list[dict[str, Any]]:
        return disk_instructions.instruction_files(
            disk_instructions.git_toplevel(cwd),
            home / ".claude",
            home,
            self.base / managed,
        )

    def listed(
        self, home: str = "home-a", managed: str = "no-managed"
    ) -> list[dict[str, Any]]:
        return self.run_from(self.repo, self.make_home(home), managed)

    EXPECTED: ClassVar[list[tuple[str, str, str, str, int, str]]] = [
        ("~/.claude/CLAUDE.md", "user", "claude-md", "launch", 22,
         "b68bf5a3bf6cd7ba582425bfa8d49cf8f22274c6ab92ce82a060860084744e06"),
        ("~/.claude/rules/style.md", "user", "rule", "launch", 17,
         "aac69e8e34486d0c1e5dc6c5bd0ad96e5f7f994d0212ac1b194fbe3e6b83d5dc"),
        (".claude/rules/api.md", "project", "rule", "path-scoped", 53,
         "4f532acd73cb3980b86f34ae91a293877f0521776c06603e9cbdb4f7a0107e8d"),
        (".claude/rules/general.md", "project", "rule", "launch", 19,
         "72d433284afca5119020b3d9fcb4a5cbba7a427b645ea239f6fbee61fd51aad3"),
        ("AGENTS.md", "project", "agents-md", "not-by-default", 33,
         "1f28c803a7e8f7bb3e5a8c6f7308d4d8d417ab690e22963cabee6831b8a22616"),
        ("CLAUDE.md", "project", "claude-md", "launch", 11,
         "336cc4fbf19beaada7ccf9986414fa91851a8d7a07dfb3ccbe800a69eed0ab49"),
        ("billing/CLAUDE.md", "project", "claude-md", "on-demand", 27,
         "c66a90ea02aa40c8d27920a5b65ff06bc509214556e106ef47690ac401d98eca"),
        ("CLAUDE.local.md", "local", "claude-local-md", "launch", 28,
         "940e71b8e94998d85dae0ee7a5d61edcabd1f411876e48a0c40469e385d6b0f8"),
    ]  # fmt: skip
    FIELDS = ("path", "scope", "kind", "loads", "bytes", "sha256")

    def test_every_documented_kind_is_listed_with_its_scope_and_loading(self) -> None:
        got = self.listed()
        self.assertEqual(
            got, [dict(zip(self.FIELDS, row, strict=True)) for row in self.EXPECTED]
        )

    def test_an_ignored_tree_is_not_listed(self) -> None:
        write_files(
            self.repo,
            {
                ".gitignore": "CLAUDE.local.md\nnode_modules/\n",
                "node_modules/pkg/CLAUDE.md": "Vendored notes.\n",
                "node_modules/pkg/AGENTS.md": "Vendored agents.\n",
            },
        )
        paths = [e["path"] for e in self.listed()]
        self.assertNotIn("node_modules/pkg/CLAUDE.md", paths)
        self.assertNotIn("node_modules/pkg/AGENTS.md", paths)
        self.assertIn("CLAUDE.local.md", paths)

    def test_a_claude_md_in_any_ancestor_folder_counts_against_agents_md(self) -> None:
        repo = self.base / "nested"
        self.make_repo(
            repo, {"a/CLAUDE.md": "Area notes.\n", "a/b/AGENTS.md": "Deep rules.\n"}
        )
        got = {e["path"]: e["loads"] for e in self.run_from(repo, self.empty_home())}
        self.assertEqual(
            got, {"a/CLAUDE.md": "on-demand", "a/b/AGENTS.md": "not-by-default"}
        )

    @unittest.skipUnless(os.name == "posix", "needs a filesystem that takes raw bytes")
    def test_a_non_utf8_path_drops_only_itself(self) -> None:
        odd = self.repo / os.fsdecode(b"latin1-\xe9")
        try:
            odd.mkdir(parents=True)
        except OSError as exc:
            self.skipTest(f"filesystem refuses a non-UTF-8 name: {exc}")
        with (odd / "CLAUDE.md").open("wb") as fh:
            fh.write(b"Latin-1 folder.\n")
        paths = [e["path"] for e in self.listed()]
        self.assertIn("billing/CLAUDE.md", paths)
        self.assertIn(".claude/rules/api.md", paths)
        self.assertFalse(any(p.startswith("latin1-") for p in paths), paths)

    def test_managed_policy_claude_md_is_listed_under_a_symbolic_prefix(self) -> None:
        write_files(
            self.base, {"managed/CLAUDE.md": "Follow the org security policy.\n"}
        )
        got = self.listed(managed="managed")
        self.assertEqual(
            got[0],
            {
                "path": "$MANAGED_POLICY_DIR/CLAUDE.md",
                "scope": "managed",
                "kind": "claude-md",
                "loads": "launch",
                "bytes": 32,
                "sha256": "0738965e30e4c9b125a4074ab0b3d3db368dd6bc611071770c3fa1bfe8682dec",
            },
        )

    def test_no_path_is_absolute(self) -> None:
        got = self.listed()
        for item in got:
            self.assertFalse(pathlib.PurePath(item["path"]).is_absolute(), item)
        self.assertNotIn(str(self.base), json.dumps(got))

    def test_project_root_is_the_git_toplevel_of_a_subdirectory(self) -> None:
        home = self.make_home("home-a")
        self.assertEqual(
            self.run_from(self.repo / "billing", home), self.run_from(self.repo, home)
        )

    def test_two_homes_over_one_repository_produce_no_diff(self) -> None:
        first = {"instruction_files": self.listed("home-a")}
        second = {"instruction_files": self.listed("home-b")}
        result = cr.compare(first, second)
        self.assertEqual(result["changes"], [])
        self.assertFalse(result["failed"])

    def test_agents_md_loads_at_launch_when_no_claude_md_counts(self) -> None:
        repo = self.base / "agents-only"
        self.make_repo(
            repo, {"AGENTS.md": "Use tabs.\n", "docs/AGENTS.md": "Docs rules.\n"}
        )
        got = self.run_from(repo, self.empty_home())
        self.assertEqual(
            [(e["path"], e["loads"]) for e in got],
            [("AGENTS.md", "launch"), ("docs/AGENTS.md", "on-demand")],
        )

    def test_report_carries_the_array_on_a_disk_run(self) -> None:
        home = self.make_home("home-a")
        with mock.patch.object(pathlib.Path, "home", return_value=home):
            built = build_disk_report(
                config_dir=str(home / ".claude"), project_dir=str(self.repo)
            )
        self.assertEqual(
            [e["path"] for e in built["instruction_files"]][:2],
            ["~/.claude/CLAUDE.md", "~/.claude/rules/style.md"],
        )


class CollectionHeaderTest(TempDirCase):
    """The resolver-backed root and the report header's lookup gap, with invented hosts."""

    def setUp(self) -> None:
        super().setUp()
        (self.base / "wsl" / "projects").mkdir(parents=True)
        (self.base / "windows").mkdir()
        (self.base / "windows" / "projects").write_text(
            "not a directory", encoding="utf-8"
        )
        self.sources = self.base / "sources.json"
        self.sources.write_text(
            json.dumps(
                {
                    "schema": "transcript-sources/v1",
                    "sources": [
                        {
                            "name": "host-b-wsl",
                            "host": "host-b",
                            "platform": "wsl",
                            "config_dir": "/srv/user-b/.claude",
                            "via": ["ssh", "host-b"],
                        },
                        {
                            "name": "host-a-wsl",
                            "host": "host-a",
                            "platform": "wsl",
                            "config_dir": str(self.base / "wsl"),
                        },
                        {
                            "name": "host-a-windows",
                            "host": "host-a",
                            "platform": "windows",
                            "config_dir": str(self.base / "windows"),
                        },
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.argv = [
            "--sources-file",
            str(self.sources),
            "--diagnostics-dir",
            str(self.base / "diag"),
        ]

    def expected_header(self) -> list[str]:
        (record,) = (self.base / "diag").glob("*.json")
        script = pathlib.Path(inv.__file__).resolve()
        return [
            "Gap: host-a-windows unreadable: its projects directory could not be listed (NotADirectoryError). "
            f"Retry: python3 {script} {' '.join(self.argv)}",
            f"Diagnostics: {record}",
        ]

    def test_header_lookup_gap(self) -> None:
        built = build_disk_report(
            project_dir=str(self.base),
            sources_file=str(self.sources),
            diagnostics_dir=str(self.base / "diag"),
            argv=self.argv,
        )
        self.assertEqual(built["disk"]["config_dir"], str(self.base / "wsl"))
        self.assertEqual(built["header"], self.expected_header())

    def test_a_missing_sources_file_warns_on_stderr(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            built = build_disk_report(
                config_dir=str(self.base / "wsl"),
                project_dir=str(self.base),
                sources_file=str(self.base / "absent.json"),
            )
        self.assertEqual((err.getvalue().count("not found"), built["header"]), (1, []))


if __name__ == "__main__":
    unittest.main(verbosity=2)
