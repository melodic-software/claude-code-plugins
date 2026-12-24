#!/usr/bin/env python3
# test-scope: scripts/guardrails-replay/*

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

import judge
import replay

for leaked in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(leaked, None)

SAMPLES = {"<user>", "<name>", "user", "user1"}
PEOPLE = SAMPLES | {"dev", "node", "ubuntu", "vscode", "runner"}
OWNERS = {"o", "example-org", "demo"}
PERSON = re.compile(r"(?:/(?:home|Users)/|\bUsers\\+)([^/\\\s'\"]+)")
OWNER = re.compile(
    r"(?:\brepos/(?:github\.com/)?|\bgithub\.com[/:](?!repos/)|\bworktrees/"
    r"|(?:-R|--repo)[ =]['\"]?)([\w.-]+)"
)

MERGE_NOTICE = (
    "guardrails merge-guard: could not check o/r#5 for unresolved review threads"
    " (gh is not on PATH), so this merge will run unchecked."
)
DISABLE_NOTICE = (
    "guardrails block-lane-pr-disable-auto: gh is not on PATH, so the author of the"
    " pull request this auto-merge disable targets was not checked."
)


def private_names(text: str) -> set[str]:
    people = {name.rstrip(".") for name in PERSON.findall(text)}
    owners = {name.rstrip(".") for name in OWNER.findall(text)}
    return (people - PEOPLE) | (owners - OWNERS)


def bash(command: str, cwd: str = "/tmp") -> dict[str, Any]:
    return {"tool": "Bash", "cwd": cwd, "input": {"command": command}}


class MadeUpCallsTest(unittest.TestCase):
    def test_holds_no_home_folder_and_no_repository_name(self) -> None:
        text = replay.MADE_UP.read_text(encoding="utf-8").replace(replay.SPLIT, "")
        self.assertEqual(private_names(text), set())

    def test_the_check_fails_on_planted_names(self) -> None:
        homes = [f"cat {root}/jane/x" for root in ("/home", "/Users", "C:/Users")]
        for planted in (
            *homes,
            "gh pr view 5 -R acme/secret",
            "gh pr view 5 --repo=acme/secret",
            "gh api repos/acme/secret/pulls",
            "git clone git@github.com:acme/secret",
            "cd ~/repos/github.com/acme/secret",
            "cd ~/worktrees/secret-topic",
        ):
            with self.subTest(planted):
                self.assertEqual(len(private_names(planted)), 1)

    def test_every_call_names_its_wanted_verdict_once(self) -> None:
        calls, given = replay.read_made_up()
        self.assertEqual(
            given["cwd"], f"{given['home']}/repos/github.com/example-org/demo"
        )
        self.assertEqual({call["want"] for call in calls}, {"allow", "refuse"})
        seen = [json.dumps([call["tool"], call["input"]]) for call in calls]
        self.assertEqual(len(seen), len(set(seen)))


class TranscriptTest(unittest.TestCase):
    def test_reads_new_calls_of_the_judged_tools_once(self) -> None:
        def entry(time: str, name: str, command: str) -> str:
            block = {"type": "tool_use", "name": name, "input": {"command": command}}
            content = [{"type": "text", "text": "x"}, block]
            line = {"timestamp": time, "cwd": "/tmp", "message": {"content": content}}
            return json.dumps(line)

        lines = [
            entry("2026-01-01T00:00:00Z", "Bash", "old"),
            entry("2026-01-02T00:00:00Z", "Bash", "new"),
            entry("2026-01-02T00:00:01Z", "Bash", "new"),
            entry("2026-01-02T00:00:02Z", "Read", "other tool"),
            entry("2026-01-02T00:00:03Z", "Monitor", "watch"),
            entry("2026-01-02T00:00:04Z", "mcp__github__push_files", "push"),
            '{"message": {"content": "tool_use"}}',
            '{"type": "tool_use" cut off',
        ]
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, "project").mkdir()
            path = Path(folder, "project/session.jsonl")
            path.write_text("\n".join(lines), encoding="utf-8")
            calls = replay.read_transcripts(Path(folder), "2026-01-02")
        self.assertEqual(
            calls,
            [
                bash("new"),
                {**bash("watch"), "tool": "Monitor"},
                {**bash("push"), "tool": "mcp__github__push_files"},
            ],
        )


class SettingTest(unittest.TestCase):
    def test_finds_clones_worktrees_and_moved_files_in_the_calls(self) -> None:
        with tempfile.TemporaryDirectory() as home:
            demo = f"{home}/repos/github.com/example-org/demo"
            setting = replay.make_setting(
                [
                    bash("cd docs && mv notes.md ~/new.md", demo),
                    bash("cd ~/worktrees/demo/topic; ls", demo),
                    bash("cd ~/worktrees/demo-fix && ls", demo),
                    bash(f"rm -rf {demo}/.claude/worktrees/a", demo),
                ],
                {"home": home},
            )
            self.assertEqual(setting["clones"], [demo])
            tops = ["worktrees/demo/topic", "worktrees/demo-fix"]
            wanted = {f"{home}/{top}": demo for top in tops}
            wanted[f"{demo}/.claude/worktrees/a"] = demo
            self.assertEqual(setting["trees"], wanted)
            files = ("docs/notes.md", "keep.txt", "notes.md")
            self.assertEqual(setting["files"], [f"{demo}/{name}" for name in files])

            setting["dirty"] = [demo]
            judge.prepare(setting, f"{home}/seed")
            for top in (demo, *wanted):
                state = subprocess.run(
                    [shutil.which("git") or "git", "-C", top, "status", "--porcelain"],
                    capture_output=True,
                    text=True,
                    check=True,
                ).stdout
                changed = " M a.txt\n?? new.txt\n" if top == demo else ""
                self.assertEqual(state, changed)
            self.assertTrue(Path(demo, ".work/notes.md").exists())
            self.assertTrue(Path(demo, "docs/notes.md").exists())

    def test_a_call_in_a_repository_outside_the_home_folder_is_lost(self) -> None:
        with tempfile.TemporaryDirectory() as folder, patch.object(replay, "TMP", "/x"):
            home, repo = f"{folder}/home", f"{folder}/workspace/demo"
            Path(repo, ".git").mkdir(parents=True)
            Path(repo, "docs").mkdir()
            locked = Path(folder, "locked")
            locked.mkdir(mode=0)
            edit = {"tool": "Edit", "cwd": home, "input": {"file_path": f"{repo}/a"}}
            for call, wanted in (
                (edit, True),
                (bash("ls", f"{repo}/docs"), True),
                (bash(f"cd {repo} && ls", home), True),
                (bash(f"env -C {repo} git log", home), True),
                (bash(f"git -C {repo} log", home), True),
                (bash(f"git -P -c 'a.b=c d' -C {repo} log", home), True),
                (bash("git --no-pager -C ../workspace/demo log", home), True),
                (bash(f"git --git-dir={repo}/.git log", home), True),
                (bash(f"git --work-tree '{repo}' log", home), True),
                (bash(f"git -c a.b=c -C {home}/gone log", folder), False),
                (bash("ls", f"{folder}/gone"), True),
                (bash("ls", f"{locked}/a"), True),
                (bash(f"cd {locked}/a && ls", home), False),
                (bash("ls", folder), False),
                (bash("ls", home), False),
                (bash("ls", f"{home}/gone"), False),
            ):
                with self.subTest(call):
                    setting = replay.make_setting([call], {"home": home})
                    self.assertEqual(setting["calls"], [{**call, "lost": wanted}])

    def test_finds_a_clone_that_only_git_options_name(self) -> None:
        with tempfile.TemporaryDirectory() as home:
            Path(home, "demo/.git").mkdir(parents=True)
            Path(home, "demo/a.md").touch()
            for command in (
                "git --git-dir=demo/.git log a.md",
                "git -c a.b=c -C demo log a.md",
            ):
                with self.subTest(command):
                    call = bash(command, home)
                    setting = replay.make_setting([call], {"home": home})
                    self.assertEqual(setting["clones"], [f"{home}/demo"])
                    self.assertIn(f"{home}/demo/a.md", setting["files"])

    def test_reads_only_text_as_a_command(self) -> None:
        call = {"tool": "mcp__x__run", "cwd": "/tmp", "input": {"command": ["ls"]}}
        self.assertEqual(replay.make_setting([call], {"home": "/x"})["trees"], {})


class JudgeTest(unittest.TestCase):
    def judge_with(self, hook: str, call: dict[str, Any]) -> tuple[str | None, str]:
        with tempfile.TemporaryDirectory() as home:
            root = Path(home, "plugin")
            Path(root, "hooks").mkdir(parents=True)
            command = f"cat > {home}/seen; {hook}"
            row = {"matcher": "Bash", "hooks": [{"command": command, "timeout": 1}]}
            hooks = json.dumps({"hooks": {"PreToolUse": [row]}})
            Path(root, "hooks/hooks.json").write_text(hooks, encoding="utf-8")
            setting = {"home": home, "calls": [call]}
            ((reason, _),) = judge.judge_all(setting, str(root), 1)
            seen = Path(home, "seen")
            return reason, seen.read_text(encoding="utf-8") if seen.exists() else ""

    def test_the_hook_reads_the_call_as_json(self) -> None:
        reason, seen = self.judge_with(":", bash("touch planted"))
        self.assertIsNone(reason)
        self.assertEqual(json.loads(seen)["tool_input"], {"command": "touch planted"})

    def test_names_refusals_and_hooks_that_did_not_run(self) -> None:
        deny = {"permissionDecision": "deny", "permissionDecisionReason": "no"}
        said = json.dumps({"hookSpecificOutput": deny})
        for hook, reason, state in (
            ("echo no >&2; exit 2", "REFUSED no", "refuse"),
            (f"echo '{said}'", "REFUSED no", "refuse"),
            ("echo broken >&2; exit 1", "NOT RUN exit 1: broken", "not run"),
            ("echo the check did not run", None, "not run"),
            (f"echo '{MERGE_NOTICE}'", "gh is not on PATH", "not run"),
            (f"echo '{DISABLE_NOTICE}'", "was not checked", "not run"),
            ("exec sleep 9", "NOT RUN timeout", "not run"),
        ):
            with self.subTest(hook):
                found, _ = self.judge_with(hook, bash("ls"))
                self.assertEqual(replay.state(found), state)
                self.assertIn(reason or "NOT RUN", found or "")

    def test_a_call_without_its_folder_is_not_judged(self) -> None:
        for call in ({**bash("ls"), "lost": True}, bash("ls", "/no/such/folder")):
            with self.subTest(call):
                reason, seen = self.judge_with("exit 2", call)
                self.assertEqual(replay.state(reason), "not run")
                self.assertEqual(seen, "")

    def test_each_call_has_its_own_session(self) -> None:
        with tempfile.TemporaryDirectory() as root:
            Path(root, "hooks").mkdir()
            row = {"hooks": [{"command": "cat >&2; exit 2"}]}
            hooks = json.dumps({"hooks": {"PreToolUse": [row]}})
            Path(root, "hooks/hooks.json").write_text(hooks, encoding="utf-8")
            setting = {"home": root, "calls": [bash("ls"), bash("ls")]}
            found = judge.judge_all(setting, root, 2)
        said = [
            json.loads((reason or "").removeprefix("REFUSED ")) for reason, _ in found
        ]
        self.assertEqual(len({payload["session_id"] for payload in said}), 2)

    def test_a_row_for_another_tool_stays_out(self) -> None:
        reason, _ = self.judge_with("exit 2", {**bash("ls"), "tool": "Monitor"})
        self.assertIsNone(reason)


class BoxTest(unittest.TestCase):
    def test_the_container_is_sealed(self) -> None:
        argv = replay.box("/x", 2)
        line = " ".join(argv[: argv.index(replay.IMAGE)])
        for sealed in (
            "--network none",
            "--log-driver none",
            "--read-only",
            "--cap-drop ALL",
            "--security-opt no-new-privileges",
            "--user 1000:1000",
            "--memory 6g",
            "--pids-limit 2048",
        ):
            self.assertIn(sealed, line)
        self.assertNotRegex(line, r"(^| )(-v|--volume|--mount|-e|--env|--privileged)\b")


class ReportTest(unittest.TestCase):
    def test_compares_two_builds_and_lists_unwanted_verdicts(self) -> None:
        calls = [{**bash("a"), "want": "allow"}, {**bash("b"), "want": "refuse"}]
        refused = "REFUSED BLOCKED: delete of '/x' (y).\nFix: stop"
        before: list[replay.Result] = [(refused, 0.1), (refused, 0.2)]
        after: list[replay.Result] = [(refused, 0.1), (None, 2.0)]
        lines = replay.summary(["old", "new"], calls, [before, after])
        self.assertEqual(
            lines,
            [
                "2 calls",
                "refused  did not run  slowest  build",
                "      2            0    0.2 s  old",
                "      1            0    2.0 s  new",
                "1 calls changed from refuse to allow",
                "largest groups, calls per build:",
                "     2      1  delete of _ _.",
            ],
        )
        self.assertEqual(
            replay.unwanted(calls, after),
            [
                "[0] want allow, got refuse: 'a' ()",
                "[1] want refuse, got allow: 'b' ()",
            ],
        )


if __name__ == "__main__":
    unittest.main()
