#!/usr/bin/env python3
# test-scope: plugins/harness-ops/scripts/docs-cache.sh plugins/harness-ops/scripts/docs-cache-notes.sh plugins/harness-ops/scripts/fetch-docs.sh plugins/harness-ops/scripts/fetch-docs-generic.sh
"""Tests for the built-in lanes read from the docs pages, with fixture pages only."""

from __future__ import annotations

import json
import os
import pathlib
import subprocess
import tempfile
import time
import unittest
from typing import Any, ClassVar
from unittest import mock

import docs_builtins as dc

DOCS = """# Commands

## All commands

| Command | Purpose |
| :- | :- |
| `/add-dir <path>` | Add a working directory |
| `/code-review [low\\|high] [--fix]` | **[Skill](/docs/en/skills#bundled-skills).** Review the current diff |
| `/cost` | Alias for `/usage` |
| `/deep-research <question>` | **[Workflow](/docs/en/workflows#bundled-workflows).** Fan out web searches |
| `/exit` | Exit the CLI. Alias: `/quit` |
| `/feedback [report]` | Send feedback. Alias: `/bug`. Before v2.1.212, `/bug` and `/share` were aliases of `/feedback` |
| `/mobile` | Show a QR code. Aliases: `/ios`, `/android` |
| `/reload-skills` | Re-scan skills. Reports how many were added or removed |
| `/review [pr]` | Alias of [`/code-review`](/docs/en/code-review): reviews the diff |
| `/schedule [description]` | Create routines |
| `/ultraplan <prompt>` | Removed. Use plan mode instead |
| `/ultrareview [PR]` | Run a cloud review. The preferred invocation is `/code-review ultra`, and `/ultrareview` is an alias |
| `/usage` | Show usage. `/cost` and `/stats` are aliases |
| `/vim` | Removed in v2.1.92. Use `/config` |

## How the command menu matches

| `/not-a-row` | outside the table section |
"""

TOOLS_DOCS = """# Tools reference

| Tool | Description | Permission required |
| :- | :- | :- |
| `Bash` | Executes shell commands. See [Bash tool behavior](#bash) | Yes |
| `Read` | Reads the contents of files | No |
| `Task` | Legacy spelling | No |
| `TaskOutput` | Retrieves output from a background task | No |

## Configure tools

| `NotATool` | outside the table | No |
"""

AGENTS_DOCS = """# Create custom subagents

## Built-in subagents

Claude Code includes built-in subagents.

> [tab] Explore
>
> A fast agent for [searching](#x) codebases.
>
> * **Model**: inherits

> [tab] General-purpose
>
> A capable agent for complex tasks.

> [tab] Other
>
> Claude Code includes additional helper agents.
>
> | Agent | Model | When Claude uses it |
> | :- | :- | :- |
> | claude | None of its own | When a task fits no other agent |
> | statusline-setup | Sonnet | When you run `/statusline` |

## Configure subagents

| Agent | Model | When |
| not-built-in | x | y |
"""


class TestCommandsPage(unittest.TestCase):
    def setUp(self) -> None:
        self.rows = dc.parse_commands_table(DOCS)

    def test_rows_come_only_from_the_all_commands_table(self) -> None:
        self.assertIn("vim", self.rows)
        self.assertNotIn("not-a-row", self.rows)
        self.assertEqual(self.rows["code-review"]["args"], "[low|high] [--fix]")

    def test_a_fetcher_that_writes_no_manifest_degrades_instead_of_raising(
        self,
    ) -> None:
        with mock.patch.object(dc, "_FETCHER", pathlib.Path("missing-fetcher.sh")):
            body, error, _ = dc.fetch_text("anthropic", dc.COMMANDS_URL)
        self.assertIsNone(body)
        self.assertTrue((error or "").startswith("fetch-failed"))

    def _fetch_cached(self, record: dict[str, Any]) -> dict[str, Any]:
        """fetch_text's extra fields for a fetcher whose one page record is
        `record`, served from the cache."""

        def fake_run(
            cmd: list[str], **_kwargs: object
        ) -> subprocess.CompletedProcess[str]:
            out = pathlib.Path(cmd[cmd.index("--out") + 1])
            page = out / "commands.md"
            page.write_text("# Commands\n", encoding="utf-8")
            rec = {"state": "read", "source": "cache", "file": str(page), **record}
            (out / "manifest.json").write_text(
                json.dumps({"pages": [rec]}), encoding="utf-8"
            )
            return subprocess.CompletedProcess(cmd, 0, "", "")

        with (
            mock.patch.object(dc, "find_bash", return_value="bash"),
            mock.patch.object(dc.subprocess, "run", side_effect=fake_run),
        ):
            body, error, extra = dc.fetch_text("anthropic", dc.COMMANDS_URL)
        self.assertEqual((body, error), ("# Commands\n", None))
        return extra

    def test_a_stale_cache_serve_carries_stale_and_its_reason(self) -> None:
        extra = self._fetch_cached(
            {"age_seconds": 90000, "stale": True, "reason": "fetch-failed"}
        )
        self.assertEqual(
            extra, {"age_seconds": 90000, "stale": True, "reason": "fetch-failed"}
        )

    def test_a_fresh_cache_serve_is_not_stale_and_has_no_reason(self) -> None:
        extra = self._fetch_cached({"age_seconds": 100, "stale": False, "reason": None})
        self.assertEqual(extra, {"age_seconds": 100, "stale": False})

    def test_an_oversized_row_is_skipped_not_backtracked(self) -> None:
        hostile = "## All commands\n\n| `/a` | " + " " * 40_000 + "\n| `/b` | ok |\n"
        began = time.monotonic()
        rows = dc.parse_commands_table(hostile)
        self.assertLess(time.monotonic() - began, 1.0)
        self.assertEqual(set(rows), {"b"})

    def test_whitespace_runs_under_the_row_cap_parse_in_linear_time(self) -> None:
        run = " " * (dc.ROW_MAX // 2 - 10)
        lines = [
            "| `/a` |" + run + "|" + run + "| x",
            "| `/a` |" + run + "|" + run,
            "| `/a` |" + " |" * (len(run) - 1) + "x",
        ]
        for line in lines:
            self.assertLessEqual(len(line), dc.ROW_MAX)
            began = time.monotonic()
            dc.parse_commands_table("## All commands\n\n" + line + "\n")
            self.assertLess(time.monotonic() - began, 1.0)
        valid = "| `/a` |" + run + "|" + run + "|"
        rows = dc.parse_commands_table("## All commands\n\n" + valid + "\n")
        self.assertEqual(rows["a"]["summary"], "|")

    def test_markers_and_alias_phrasings(self) -> None:
        self.assertEqual(self.rows["code-review"]["kind"], "skill")
        self.assertEqual(self.rows["deep-research"]["kind"], "workflow")
        self.assertEqual(self.rows["cost"]["alias_of"], "usage")
        self.assertEqual(self.rows["review"]["alias_of"], "code-review")
        self.assertEqual(self.rows["exit"]["aliases"], ["quit"])
        self.assertEqual(self.rows["mobile"]["aliases"], ["android", "ios"])
        self.assertEqual(self.rows["usage"]["aliases"], ["cost", "stats"])
        self.assertTrue(self.rows["ultrareview"]["is_alias"])

    def test_a_past_tense_alias_mention_is_not_a_declaration(self) -> None:
        self.assertEqual(self.rows["feedback"]["aliases"], ["bug"])

    def test_changelog_first_mention_and_events(self) -> None:
        text = (
            "# Changelog\n\n## 2.1.5\n\n- Added `/foo` command\n- Fixed ~/.claude/foo path\n"
            "\n## 2.1.3\n\n- Fixed /foo crash\n- Renamed `/bar` to `/baz`\n"
        )
        got = dc.parse_changelog(text, {"foo", "bar", "baz"})
        self.assertEqual(got["foo"]["first_mentioned"], "2.1.3")
        self.assertEqual(got["foo"]["mentions"], 2)
        self.assertEqual([e["kinds"] for e in got["foo"]["events"]], [["added"]])
        self.assertEqual(got["baz"]["events"][0]["kinds"], ["renamed"])

    def test_bash_and_git_planted_in_the_cwd_are_never_selected(self) -> None:
        exe = ".exe" if os.name == "nt" else ""
        with tempfile.TemporaryDirectory() as d:
            checkout = pathlib.Path(d) / "checkout"
            trusted = pathlib.Path(d) / "trusted"
            for path in (
                checkout / f"bash{exe}",
                checkout / f"git{exe}",
                checkout / "bin" / f"bash{exe}",
                trusted / f"bash{exe}",
            ):
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("#!/bin/sh\n", encoding="utf-8")
                path.chmod(0o755)
            path_env = os.pathsep.join(["", ".", "bin", str(trusted)])
            cwd = pathlib.Path.cwd()
            os.chdir(checkout)
            try:
                with mock.patch.dict(os.environ, {"PATH": path_env}):
                    found = dc.find_bash()
            finally:
                os.chdir(cwd)
        self.assertEqual(found, str(trusted / f"bash{exe}"))


class TestToolsPage(unittest.TestCase):
    def test_rows_come_only_from_the_tools_table(self) -> None:
        rows = dc.parse_tools_table(TOOLS_DOCS)
        self.assertEqual(sorted(rows), ["Bash", "Read", "Task", "TaskOutput"])
        self.assertEqual(
            rows["Bash"]["summary"], "Executes shell commands. See Bash tool behavior"
        )
        self.assertEqual(rows["Read"]["permission_required"], "No")

    def test_a_pipe_in_the_description_stays_in_the_summary(self) -> None:
        header = "| Tool | Description | Permission required |\n|:--|:--|:--|\n"
        rows = dc.parse_tools_table(header + "| `X` | a \\| b | c |  Yes  |  \n")
        self.assertEqual(rows["X"]["summary"], "a \\| b | c")
        self.assertEqual(rows["X"]["permission_required"], "Yes")

    def test_whitespace_runs_under_the_row_cap_parse_in_linear_time(self) -> None:
        header = "| Tool | Description | Permission required |\n|:--|:--|:--|\n"
        run = " " * (dc.ROW_MAX // 2 - 10)
        lines = [
            "| `A` |" + run + "|" + run + "| x",
            "| `A` |" + run + "|" + run,
            "| `A` |" + run + "|" + run + "|",
            "| `A` |" + " |" * (len(run) - 1) + "x",
        ]
        rows: dict[str, dict[str, Any]] = {}
        for line in lines:
            self.assertLessEqual(len(line), dc.ROW_MAX)
            began = time.monotonic()
            rows = dc.parse_tools_table(header + line + "\n")
            self.assertLess(time.monotonic() - began, 1.0)
        self.assertEqual(rows, {})
        valid = "| `A` |" + run + "|" + run + "|" + " No |"
        self.assertEqual(
            dc.parse_tools_table(header + valid + "\n")["A"],
            {"summary": "|", "permission_required": "No"},
        )

    def test_unmatched_table_rows_never_reach_a_later_section(self) -> None:
        unwrapped = TOOLS_DOCS.replace("`Bash`", "Bash").replace("`Read`", "Read")
        unwrapped = unwrapped.replace("`Task`", "Task").replace(
            "`TaskOutput`", "TaskOutput"
        )
        self.assertEqual(dc.parse_tools_table(unwrapped), {})

    def test_a_table_without_the_permission_column_parses(self) -> None:
        table = "| Tool | Description |\n| :- | :- |\n| `Bash` | Runs a \\| b |\n"
        self.assertEqual(
            dc.parse_tools_table(table),
            {"Bash": {"summary": "Runs a \\| b", "permission_required": None}},
        )


class TestAgentsPage(unittest.TestCase):
    def test_tabs_and_the_helper_table_are_read_and_later_sections_are_not(
        self,
    ) -> None:
        self.assertEqual(
            dc.parse_builtin_agents(AGENTS_DOCS),
            {
                "Explore": {
                    "summary": "A fast agent for searching codebases.",
                    "part": "tabs",
                },
                "general-purpose": {
                    "summary": "A capable agent for complex tasks.",
                    "part": "tabs",
                },
                "claude": {
                    "summary": "When a task fits no other agent",
                    "part": "helper table",
                },
                "statusline-setup": {
                    "summary": "When you run `/statusline`",
                    "part": "helper table",
                },
            },
        )


class TestReadBuiltins(unittest.TestCase):
    PAGES: ClassVar[dict[str, str]] = {
        "commands": DOCS,
        "tools": TOOLS_DOCS,
        "agents": AGENTS_DOCS,
        "changelog": "## 9.9.9\n\n- Added `/add-dir` for extra directories\n",
    }

    def read(self, **swap: str | None) -> dict[str, Any]:
        """read_builtins over the fixture pages; a None page is a missing file."""
        with tempfile.TemporaryDirectory() as d:
            files: dict[str, str | None] = {}
            for key, text in {**self.PAGES, **swap}.items():
                path = pathlib.Path(d) / f"{key}.md"
                if text is not None:
                    path.write_text(text, encoding="utf-8")
                files[key] = str(path)
            return dc.read_builtins(files)

    def test_each_kind_lands_in_its_lane_and_every_lane_is_a_floor(self) -> None:
        got = self.read()
        self.assertEqual(sorted(got["bundled_skills"]), ["code-review"])
        self.assertEqual(sorted(got["bundled_workflows"]), ["deep-research"])
        self.assertIn("add-dir", got["builtin_commands"])
        self.assertEqual(
            {name: row["version"] for name, row in got["removed_commands"].items()},
            {"ultraplan": None, "vim": "2.1.92"},
        )
        self.assertNotIn("vim", got["builtin_commands"])
        self.assertEqual(len(got["builtin_tools"]), 4)
        self.assertEqual(len(got["builtin_agents"]), 4)
        self.assertEqual(got["integrity"]["status"], "degraded")
        self.assertEqual(got["integrity"]["advisories"], [dc.FLOOR])
        self.assertEqual(
            {state["status"] for state in got["integrity"]["lanes"].values()},
            {"degraded"},
        )

    def test_alias_rows_fold_into_the_command_they_name(self) -> None:
        got = self.read()
        self.assertEqual(got["builtin_commands"]["usage"]["aliases"], ["cost", "stats"])
        self.assertEqual(got["bundled_skills"]["code-review"]["aliases"], ["review"])
        self.assertNotIn("cost", got["builtin_commands"])
        self.assertIn("ultrareview", got["builtin_commands"])

    def test_the_changelog_history_is_attached_or_said_to_be_missing(self) -> None:
        got = self.read()
        history = got["builtin_commands"]["add-dir"]["changelog"]
        self.assertEqual(history["first_mentioned"], "9.9.9")
        got = self.read(changelog=None)
        self.assertIsNone(got["builtin_commands"]["add-dir"]["changelog"])
        self.assertIn("changelog unread", got["integrity"]["advisories"][1])

    def test_an_unread_or_reshaped_page_breaks_only_its_own_lanes(self) -> None:
        got = self.read(tools=None, agents="# No such section\n")
        lanes = got["integrity"]["lanes"]
        self.assertEqual(lanes["builtin_tools"]["status"], "broken")
        self.assertIn("tools page unread", lanes["builtin_tools"]["problems"][0])
        self.assertIn("layout changed", lanes["builtin_agents"]["problems"][0])
        self.assertEqual(lanes["builtin_commands"]["status"], "degraded")
        self.assertEqual(got["integrity"]["status"], "degraded")

    def test_a_changed_marker_breaks_its_lane_and_is_named_on_the_commands(
        self,
    ) -> None:
        got = self.read(commands=DOCS.replace("**[Skill]", "**[Bundled skill]"))
        lanes = got["integrity"]["lanes"]
        self.assertIn("code-review", got["builtin_commands"])
        self.assertEqual(lanes["bundled_skills"]["status"], "broken")
        self.assertIn("no bundled_skills row", lanes["bundled_skills"]["problems"][0])
        self.assertEqual(lanes["bundled_workflows"]["status"], "degraded")
        self.assertEqual(lanes["builtin_commands"]["status"], "degraded")
        self.assertEqual(
            lanes["builtin_commands"]["advisories"],
            ["no bundled_skills row parsed, so this lane may include theirs"],
        )

    def test_either_half_of_the_agent_list_missing_breaks_the_lane(self) -> None:
        for part, page in (
            ("tabs", AGENTS_DOCS.replace("[tab]", "[panel]")),
            ("helper table", AGENTS_DOCS.replace("| Agent | Model", "| Name | Model")),
        ):
            with self.subTest(missing=part):
                lane = self.read(agents=page)["integrity"]["lanes"]["builtin_agents"]
                self.assertEqual(lane["status"], "broken")
                self.assertIn(f"from the {part} of", lane["problems"][0])

    def test_one_page_failure_is_one_top_level_problem(self) -> None:
        got = self.read(commands="# No such section\n")
        self.assertEqual(
            got["integrity"]["problems"],
            ["no rows parsed from the commands page - its layout changed"],
        )

    def test_nothing_read_is_broken_at_the_top(self) -> None:
        with mock.patch.object(dc, "find_bash", return_value=None):
            got = dc.read_builtins()
        self.assertEqual(got["integrity"]["status"], "broken")
        self.assertIn("no-bash", got["integrity"]["problems"][0])

    def test_a_stale_page_is_named_on_its_lanes(self) -> None:
        stale = {"age_seconds": 90000, "stale": True, "reason": "http-503"}
        with mock.patch.object(dc, "fetch_text", return_value=(DOCS, None, stale)):
            got = dc.read_builtins()
        self.assertEqual(
            got["integrity"]["lanes"]["bundled_skills"]["advisories"],
            ["commands page served stale (http-503)"],
        )

    def test_pages_come_through_the_shared_fetcher(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            base = pathlib.Path(d)
            (base / "llms.txt").write_text(
                f"- [Commands]({dc.COMMANDS_URL})\n", encoding="utf-8"
            )
            (base / "commands.md").write_text(DOCS, encoding="utf-8")
            with mock.patch.dict(os.environ, {"FETCH_DOCS_FIXTURE_DIR": d}):
                got = dc.read_builtins()
        self.assertEqual(got["sources"]["commands"]["url"], dc.COMMANDS_URL)
        self.assertIn("add-dir", got["builtin_commands"])
        self.assertEqual(got["integrity"]["lanes"]["builtin_tools"]["status"], "broken")


if __name__ == "__main__":
    unittest.main()
