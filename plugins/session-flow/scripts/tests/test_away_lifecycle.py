# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh plugins/session-flow/scripts/tests/test_away.py plugins/session-flow/scripts/away*.py plugins/session-flow/scripts/dialect.py plugins/session-flow/scripts/plugin_paths.py plugins/session-flow/scripts/redact.py plugins/session-flow/scripts/transcript_reader.py plugins/session-flow/vendor/gitleaks/gitleaks-rules.json

from __future__ import annotations

import json
import os
import shlex
import subprocess
import sys
import tempfile
import time
import unittest
from collections.abc import Callable
from pathlib import Path
from typing import Any
from unittest import mock

import test_away
from test_away import (
    MAIN_TRANSCRIPT,
    RULES_TAIL,
    SCRIPT,
    SCRIPTS,
    SESSION,
    SUBAGENT_TRANSCRIPT,
    Away,
    block,
    check_lines,
    fill_report,
    git,
    refreshed,
    started_with_tasks,
    write_jsonl,
)

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

_base: Any = test_away
_away: Any = test_away.away


def context_of(output: str) -> str:
    specific: dict[str, Any] = json.loads(output)["hookSpecificOutput"]
    assert specific["hookEventName"] == "UserPromptSubmit"
    return str(specific["additionalContext"])


def _active_note(ctx: Away) -> str:
    ctx.start()
    return context_of(ctx.hook("UserPromptSubmit", "user_prompt_typed"))


def _back_note(ctx: Away) -> str:
    ctx.start()
    assert ctx.cli("end").returncode == 0
    return context_of(ctx.hook("UserPromptSubmit", "user_prompt_typed"))


def delivered_report(result: subprocess.CompletedProcess[str]) -> Path:
    assert result.returncode == 0, result.stderr
    [line] = [line for line in result.stdout.splitlines() if line.startswith("report=")]
    return Path(line[len("report=") :])


class AwayLifecycleTests(unittest.TestCase):
    ctx: Away

    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.ctx = Away(Path(tmp.name))

    def test_stop_open_items(self) -> None:
        ctx = self.ctx
        started_with_tasks(
            ctx,
            "# Tasks\n\n- [x] shipped the widget\n- [ ] write the docs\n- [ ] fix the flaky test\n",
        )
        output: dict[str, Any] = json.loads(ctx.hook("Stop", "stop"))
        assert output["decision"] == "block"
        assert "write the docs" in output["reason"]
        assert "fix the flaky test" in output["reason"]
        assert RULES_TAIL.replace("/", os.sep) in output["reason"]
        assert " refresh " not in output["reason"], (
            "the hook keeps the blocks current, so it asks for no refresh"
        )
        check = ctx.cli("check")
        assert check.returncode == 1
        assert check_lines(check)["open"] == "2"

    def test_stop_parked_counts_done(self) -> None:
        ctx = self.ctx
        started_with_tasks(
            ctx, "- [x] shipped the widget\n- [ ] pick the database (parked)\n"
        )
        assert ctx.hook("Stop", "stop") == ""
        check = ctx.cli("check")
        assert check.returncode == 0, check.stdout
        assert check_lines(check)["open"] == "0"

    def test_stop_hook_active_unchanged(self) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [ ] write the docs\n")
        assert json.loads(ctx.hook("Stop", "stop"))["decision"] == "block"
        assert ctx.hook("Stop", "stop", stop_hook_active=True) == "", (
            "no progress since the block: let it stop"
        )
        report = ctx.report()
        report.write_text(
            report.read_text(encoding="utf-8") + "\nprogress\n", encoding="utf-8"
        )
        assert (
            json.loads(ctx.hook("Stop", "stop", stop_hook_active=True))["decision"]
            == "block"
        ), "the report changed, so the open item still holds the run"

    def test_stop_hook_active_task_file_progress(self) -> None:
        ctx = self.ctx
        task = started_with_tasks(
            ctx, "- [ ] write the docs\n- [ ] fix the flaky test\n"
        )
        assert json.loads(ctx.hook("Stop", "stop"))["decision"] == "block"
        task.write_text(
            "- [x] write the docs\n- [ ] fix the flaky test\n", encoding="utf-8"
        )
        second = ctx.hook("Stop", "stop", stop_hook_active=True)
        assert second, "a ticked item is progress even when the report is unchanged"
        assert "fix the flaky test" in json.loads(second)["reason"]
        assert ctx.hook("Stop", "stop", stop_hook_active=True) == "", (
            "nothing changed since that block: let it stop"
        )

    def test_stop_background_tasks(self) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [ ] write the docs\n")
        running = [
            {
                "id": "task-001",
                "type": "shell",
                "status": "running",
                "description": "ci watch",
            }
        ]
        assert ctx.hook("Stop", "stop", background_tasks=running) == ""

    def test_stop_warns_not_auto_once(self) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [x] done\n")
        first: dict[str, Any] = json.loads(
            ctx.hook("Stop", "stop", permission_mode="default")
        )
        assert first["decision"] == "block"
        assert "auto" in first["reason"].lower()
        assert ctx.hook("Stop", "stop", permission_mode="default") == "", (
            "warned once only"
        )
        assert ctx.state()["mode_warned"] is True

    def test_stop_after_mode_warning_still_holds_open_items(self) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [ ] write the docs\n")
        first: dict[str, Any] = json.loads(
            ctx.hook("Stop", "stop", permission_mode="default")
        )
        assert "auto" in first["reason"].lower(), "the first Stop warns about the mode"
        second = ctx.hook(
            "Stop", "stop", permission_mode="default", stop_hook_active=True
        )
        assert second, "the continuation after the warning still checks the task file"
        assert "write the docs" in json.loads(second)["reason"]

    def test_stop_lists_a_new_refusal_itself(self) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [x] done\n")
        ctx.hook("PermissionRequest", "permission_request_bash")
        assert ctx.hook("Stop", "stop") == "", (
            "the Stop hook lists the refusal, so no refresh is needed to stop"
        )
        assert "- R1 permission prompt" in block(
            ctx.report().read_text(encoding="utf-8"), "refused"
        )
        assert check_lines(ctx.cli("check"))["blocks_fresh"] == "pass"

    def test_stop_refreshes_blocks_from_the_transcript_and_keeps_the_agents_sections(
        self,
    ) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [x] done\n")
        fill_report(
            ctx.report(),
            "- **Decision:** which database.\n  **Options:** Postgres; SQLite.\n  **Recommendation:** Postgres.\n",
        )
        before = ctx.report().read_text(encoding="utf-8")
        ctx.install_transcript()
        assert ctx.hook("Stop", "stop") == ""
        text = ctx.report().read_text(encoding="utf-8")
        assert "gh pr create" in block(text, "externals"), (
            "the first Stop records the transcript and lists its external actions"
        )
        assert "curl -X POST https://example.invalid/api/deploy" in block(
            text, "refused"
        ), "an auto mode denial is listed"
        assert [r["id"] for r in ctx.refused()] == ["R1"]
        assert (
            text.split("<!-- away:refused:begin -->")[0]
            == before.split("<!-- away:refused:begin -->")[0]
        ), (
            "everything above the script-owned blocks, Needs you included, is left as the agent wrote it"
        )
        assert ctx.hook("Stop", "stop") == ""
        assert [r["id"] for r in ctx.refused()] == ["R1"], (
            "a second Stop adds no duplicate"
        )

    def test_stop_leaves_the_file_scan_to_end(self) -> None:
        ctx = self.ctx
        watched = ctx.root / "watched"
        watched.mkdir()
        task = ctx.repo / "tasks.md"
        task.write_text("- [x] done\n", encoding="utf-8")
        ctx.start(
            "--kind",
            "until",
            "--until",
            "2000-01-01T00:00:00+00:00",
            "--task-file",
            str(task),
            "--setting",
            f"away_watched_folders={watched}",
        )
        fill_report(ctx.report())
        (watched / "written.txt").write_text("x", encoding="utf-8")
        assert ctx.hook("Stop", "stop") == ""
        assert "written.txt" not in block(
            ctx.report().read_text(encoding="utf-8"), "files"
        ), "the Stop hook runs no file scan"
        assert ctx.cli("end").returncode == 0
        assert "written.txt" in block(
            ctx.report().read_text(encoding="utf-8"), "files"
        ), "end scans the watched folders"

    def test_stop_still_holds_open_items_when_the_report_cannot_be_written(
        self,
    ) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [ ] write the docs\n")
        blocker = ctx.root / "not-a-dir"
        blocker.write_text("", encoding="utf-8")
        state = ctx.state()
        (ctx.state_dir / "state.json").write_text(
            json.dumps(dict(state, report_path=str(blocker / "report.md"))),
            encoding="utf-8",
        )
        payload: dict[str, Any] = {
            **_base.HOOK_INPUTS["stop"],
            "session_id": SESSION,
            "transcript_path": str(ctx.root / "t.jsonl"),
        }
        result = ctx.run("hook", "Stop", stdin=json.dumps(payload))
        assert result.returncode == 0
        output: dict[str, Any] = json.loads(result.stdout)
        assert output["decision"] == "block" and "write the docs" in output["reason"], (
            "a failed rewrite keeps the open-items hold"
        )
        assert "stop refresh failed" in result.stderr

    @unittest.skipUnless(os.name == "posix", "symlinks need POSIX permissions")
    def test_stop_never_writes_through_a_link_planted_at_the_report(self) -> None:
        for swap in ("report", "folder"):
            with self.subTest(swap=swap), tempfile.TemporaryDirectory() as sub:
                ctx = Away(Path(sub))
                ignored = Away(ctx.root / "ignored")
                (ignored.repo / ".gitignore").write_text(".work/\n", encoding="utf-8")
                task = ignored.repo / "tasks.md"
                task.write_text("- [x] done\n", encoding="utf-8")
                ignored.start("--kind", "trip", "--task-file", str(task))
                report = ignored.report()
                sentinel = ctx.root / "secret.txt"
                sentinel.write_text("TOP-SECRET-VALUE\n", encoding="utf-8")
                outside = ctx.root / "outside"
                outside.mkdir()
                if swap == "report":
                    report.unlink()
                    report.symlink_to(sentinel)
                else:
                    moved = report.parent.with_name("away-real")
                    report.parent.rename(moved)
                    report.parent.symlink_to(outside)
                ignored.hook("PermissionRequest", "permission_request_bash")
                ignored.hook("Stop", "stop")
                assert sentinel.read_text(encoding="utf-8") == "TOP-SECRET-VALUE\n", (
                    "the linked file is left as it was"
                )
                assert list(outside.iterdir()) == [], (
                    "nothing is written into the linked folder"
                )
                if swap == "report":
                    assert report.is_symlink(), (
                        "the link is not replaced by a copy of what it points at"
                    )
                result = ignored.cli("end")
                assert result.returncode == 1 and "left untouched" in result.stderr, (
                    "end reports the refusal"
                )
                assert "Traceback" not in result.stderr
                assert (
                    sentinel.read_text(encoding="utf-8") == "TOP-SECRET-VALUE\n"
                    and list(outside.iterdir()) == []
                )

    @unittest.skipUnless(os.name == "posix", "symlinks need POSIX permissions")
    def test_end_writes_a_report_recorded_through_a_linked_folder_before_report_dir_existed(
        self,
    ) -> None:
        ctx = self.ctx
        ctx.start()
        via = ctx.root / "via"
        via.symlink_to(ctx.state_dir)
        state = ctx.state()
        state.pop("report_dir")
        state["report_path"] = str(via / "report.md")
        (ctx.state_dir / "state.json").write_text(json.dumps(state), encoding="utf-8")
        result = ctx.cli("end")
        assert result.returncode == 0, result.stderr
        assert "Watched:" in block(
            (ctx.state_dir / "report.md").read_text(encoding="utf-8"), "files"
        )

    def test_stop_records_transcript_path(self) -> None:
        ctx = self.ctx
        started_with_tasks(ctx, "- [x] done\n")
        ctx.hook("Stop", "stop")
        assert ctx.state()["transcript_path"] == str(ctx.root / "t.jsonl")

    def test_refresh_finds_an_unrecorded_transcript_under_projects(self) -> None:
        ctx = self.ctx
        ctx.start()
        assert ctx.state()["transcript_path"] is None
        assert ctx.cli("refresh").returncode == 0
        assert "not recorded yet" in block(
            ctx.report().read_text(encoding="utf-8"), "externals"
        ), "no transcript on disk yet"
        write_jsonl(
            ctx.config / "projects" / "-some-launch-folder" / f"{SESSION}.jsonl",
            MAIN_TRANSCRIPT,
        )
        write_jsonl(
            ctx.config / "projects" / "-other-folder" / "another-session.jsonl",
            SUBAGENT_TRANSCRIPT,
        )
        assert ctx.cli("refresh").returncode == 0
        externals = block(ctx.report().read_text(encoding="utf-8"), "externals")
        assert "gh pr create" in externals, (
            "a session armed from another one still lists its external actions"
        )
        assert "feat-from-subagent" not in externals, (
            "another session's transcript is not read"
        )

    def test_prompt_subagent_report_not_return(self) -> None:
        ctx = self.ctx
        ctx.start("--kind", "until", "--until", "2099-01-02T07:30:00+00:00")
        for fixture in (
            "user_prompt_subagent_report",
            "user_prompt_loop",
            "user_prompt_typed",
        ):
            text = context_of(ctx.hook("UserPromptSubmit", fixture))
            assert "2099-01-02T07:30:00+00:00" in text
            assert RULES_TAIL.replace("/", os.sep) in text
            assert "only when" in text
            assert "subagent" in text
            assert ctx.state()["status"] == "active", (
                f"{fixture}: the hook never ends the absence itself"
            )

    def test_hook_note_command_names_data_root(self) -> None:
        cases: list[tuple[str, Callable[[Away], str], str, str | None]] = [
            ("active-end", _active_note, "end", "ended"),
            ("back-deliver", _back_note, "deliver", None),
        ]
        for label, note, verb, status_after in cases:
            with self.subTest(case=label), tempfile.TemporaryDirectory() as sub:
                ctx = Away(Path(sub))
                text = note(ctx)
                python = _away.plugin_paths.python_name(sys.executable)
                command = f'{python} "{SCRIPT}" {verb} --session {SESSION} --data-root "{ctx.data}"'
                assert f"`{command}`" in text, (
                    "the note prints the command with its data root double-quoted"
                )
                env = ctx.env()
                env.pop("CLAUDE_PLUGIN_DATA")
                argv = shlex.split(command)
                assert argv[1] == str(SCRIPT)
                result = ctx.run(*argv[2:], env=env)
                assert result.returncode == 0, (
                    f"the printed command reaches the state without CLAUDE_PLUGIN_DATA: {result.stderr}"
                )
                if status_after is None:
                    assert not ctx.state_dir.exists(), "delivered: the state is gone"
                else:
                    assert ctx.state()["status"] == status_after

    def test_note_command_names_the_interpreter_the_hook_runs_under(self) -> None:
        for executable, name in (
            ("/usr/bin/python3", "python3"),
            ("/usr/bin/python3.12", "python3"),
            ("/opt/python/bin/python", "python"),
            ("python.exe", "python"),
        ):
            with self.subTest(executable=executable):
                assert _away.plugin_paths.python_name(executable) == name

    def test_deliver_once(self) -> None:
        ctx = self.ctx
        ctx.start()
        assert ctx.cli("deliver").returncode == 1, (
            "an active absence cannot be delivered before it ends"
        )
        assert ctx.cli("end").returncode == 0
        text = context_of(ctx.hook("UserPromptSubmit", "user_prompt_typed"))
        assert str(ctx.report()) in text
        assert "deliver" in text
        assert ctx.cli("deliver").returncode == 0
        assert not ctx.state_dir.exists(), "a delivered absence leaves no state behind"
        assert ctx.hook("UserPromptSubmit", "user_prompt_typed") == ""
        assert ctx.cli("deliver").returncode == 0, "a second deliver is a no-op"

    def test_deliver_moves_a_report_kept_beside_the_state(self) -> None:
        ctx = self.ctx
        ctx.start()
        assert ctx.report().parent == ctx.state_dir, (
            "not git-ignored: the report starts beside the state"
        )
        fill_report(ctx.report(), "the person's note\n")
        assert ctx.cli("end").returncode == 0
        report = delivered_report(ctx.cli("deliver"))
        assert "the person's note" in report.read_text(encoding="utf-8"), (
            "the report survives delivery"
        )
        assert ctx.data / "away" not in report.parents, (
            "the lasting report is outside the away state"
        )
        assert not (ctx.data / "away").exists(), (
            "the empty away dir goes, so the hook's shell gate exits early"
        )

    def test_retried_deliver_reports_where_an_interrupted_one_moved_the_report(
        self,
    ) -> None:
        ctx = self.ctx
        ctx.start()
        fill_report(ctx.report(), "the person's note\n")
        assert ctx.cli("end").returncode == 0
        paths: Any = _away.session_paths(ctx.data, SESSION, SCRIPTS.parent)

        def interrupted(_self: Path, _missing_ok: bool = False) -> None:
            raise KeyboardInterrupt

        with (
            mock.patch.object(Path, "unlink", interrupted),
            self.assertRaises(KeyboardInterrupt),
            _away.locked(paths.lock),
        ):
            _away._clear_held(paths, _away.read_state(paths))
        assert not (ctx.state_dir / "report.md").exists(), (
            "interrupted after the move, before any unlink"
        )
        report = delivered_report(ctx.cli("deliver"))
        assert "the person's note" in report.read_text(encoding="utf-8"), (
            "the retry names the moved report"
        )
        assert not ctx.state_dir.exists()

    def test_deliver_keeps_a_git_ignored_report_in_place(self) -> None:
        ctx = self.ctx
        ignored = Away(ctx.root / "ignored")
        (ignored.repo / ".gitignore").write_text(".work/\n", encoding="utf-8")
        ignored.start()
        report = ignored.report()
        assert ignored.cli("end").returncode == 0
        assert delivered_report(ignored.cli("deliver")) == report
        assert report.exists(), (
            "the report in the launch checkout stays where the person was told"
        )
        assert not (ignored.data / "away").exists()

    def test_deliver_keeps_another_sessions_absence(self) -> None:
        ctx = self.ctx
        other = "22222222-3333-4444-5555-666666666666"
        assert ctx.run("start", "--session", other, "--kind", "trip").returncode == 0
        ctx.start()
        ctx.cli("end")
        assert ctx.cli("deliver").returncode == 0
        assert not ctx.state_dir.exists()
        assert (
            ctx.hook("PermissionRequest", "permission_request_bash", session=other)
            != ""
        ), "the other absence still refuses"

    def test_deliver_sweeps_an_old_delivered_absence_unless_its_lock_is_held(
        self,
    ) -> None:
        ctx = self.ctx
        old = "99999999-8888-7777-6666-555555555555"
        old_paths: Any = _away.session_paths(ctx.data, old, SCRIPTS.parent)
        assert ctx.run("start", "--session", old, "--kind", "trip").returncode == 0
        state: dict[str, Any] = json.loads(old_paths.state.read_text(encoding="utf-8"))
        old_paths.state.write_text(
            json.dumps(dict(state, status="delivered")), encoding="utf-8"
        )

        ctx.start()
        ctx.cli("end")
        with _away.locked(old_paths.lock):
            assert ctx.cli("deliver").returncode == 0
            assert old_paths.state.exists(), (
                "a dir whose lock another process holds is left alone"
            )
        ctx.start()
        ctx.cli("end")
        assert ctx.cli("deliver").returncode == 0
        assert not old_paths.dir.exists(), (
            "a delivered absence left by an earlier version is cleared once its lock is free"
        )
        assert not (ctx.data / "away").exists()

    def test_end_keeps_a_copy_beside_state(self) -> None:
        ctx = self.ctx
        ignored = Away(ctx.root / "ignored")
        (ignored.repo / ".gitignore").write_text(".work/\n", encoding="utf-8")
        ignored.start()
        assert ignored.cli("end").returncode == 0
        assert (ignored.state_dir / "report.md").read_text(
            encoding="utf-8"
        ) == ignored.report().read_text(encoding="utf-8")
        if os.name == "posix":
            assert (ignored.state_dir / "report.md").stat().st_mode & 0o777 == 0o600, (
                "the copy is private to the user"
            )
        ctx.start()
        assert ctx.cli("end").returncode == 0, (
            "a report already beside the state is not copied onto itself"
        )

    def test_start_after_delivery_begins_new_absence(self) -> None:
        ctx = self.ctx
        ctx.start()
        first = ctx.state()
        ctx.hook("PermissionRequest", "permission_request_bash")
        assert len(ctx.refused()) == 1
        ctx.cli("end")
        ctx.cli("deliver")
        time.sleep(0.01)
        ctx.start()
        second = ctx.state()
        assert second["status"] == "active"
        assert second["started"] != first["started"]
        assert ctx.refused() == [], (
            "the new absence starts with no refusals from the last one"
        )

    def test_check_order(self) -> None:
        ctx = self.ctx
        ctx.start()
        report = ctx.report()
        fill_report(report)
        assert check_lines(ctx.cli("check"))["headings"] == "pass"
        text = report.read_text(encoding="utf-8")
        swapped = (
            text.replace("## Done\n", "## TMP\n")
            .replace("## Waiting on me\n", "## Done\n")
            .replace("## TMP\n", "## Waiting on me\n")
        )
        report.write_text(swapped, encoding="utf-8")
        result = ctx.cli("check")
        assert result.returncode == 1
        assert check_lines(result)["headings"] == "fail"

    def test_check_needs_you_items(self) -> None:
        ctx = self.ctx
        ctx.start()
        good = "- **Decision:** which database.\n  **Options:** Postgres; SQLite.\n  **Recommendation:** Postgres.\n"
        fill_report(ctx.report(), good)
        assert check_lines(ctx.cli("check"))["needs_you"] == "pass"
        fill_report(
            ctx.report(),
            "- **Decision:** which database.\n  **Options:** Postgres; SQLite.\n",
        )
        result = ctx.cli("check")
        assert check_lines(result)["needs_you"] == "fail"
        assert result.returncode == 1

    def test_check_needs_you_text_without_a_bullet(self) -> None:
        cases = (
            ("None.\n", "pass"),
            ("None\n", "pass"),
            ("none\n", "pass"),
            ("**None.**\n", "pass"),
            ("", "pass"),
            ("1. Choose the database.\n", "fail"),
            (
                "1. Choose the database.\n   - Options: Postgres; SQLite.\n   - Recommendation: Postgres.\n",
                "fail",
            ),
            ("Choose the database before the next release.\n", "fail"),
        )
        for section, status in cases:
            with self.subTest(section=section), tempfile.TemporaryDirectory() as sub:
                ctx = Away(Path(sub))
                ctx.start()
                fill_report(ctx.report(), section)
                assert check_lines(ctx.cli("check"))["needs_you"] == status
                stopped = ctx.hook("Stop", "stop")
                assert ("write `None.`" in stopped) is (status == "fail"), (
                    "the Stop note says how to fix the section"
                )

    def test_denials_from_transcript(self) -> None:
        ctx = self.ctx
        refused = block(refreshed(ctx), "refused")
        assert "- R1 " in refused
        assert "curl -X POST https://example.invalid/api/deploy" in refused
        assert "askme-main" not in refused, (
            "a hook denial in the transcript is already listed by its hook"
        )
        assert ctx.cli("refresh").returncode == 0
        assert [r["id"] for r in ctx.refused()] == ["R1"], (
            "a second refresh adds no duplicate"
        )

    def test_slow_file_scan_cut_short_keeps_refusals_and_end(self) -> None:
        ctx = self.ctx
        ctx.start()
        ctx.hook("PermissionRequest", "permission_request_bash")

        def interrupted(*_args: Any) -> None:
            raise KeyboardInterrupt("file scan cut short")

        with (
            mock.patch.dict(os.environ, {"CLAUDE_PLUGIN_DATA": str(ctx.data)}),
            mock.patch.object(_away, "scan_files", interrupted),
            self.assertRaises(KeyboardInterrupt),
        ):
            _away.main(["end", "--session", SESSION])
        assert ctx.state()["status"] == "ended", (
            "the absence ends before the slow scan starts"
        )
        assert "- R1 " in block(ctx.report().read_text(encoding="utf-8"), "refused"), (
            "the refused block is written before the file scan"
        )

    def test_files_prune(self) -> None:
        ctx = self.ctx
        old = ctx.home / "Documents" / "old.txt"
        old.parent.mkdir()
        old.write_text("old", encoding="utf-8")
        past = time.time() - 3600
        os.utime(old, (past, past))
        ctx.repo = ctx.home / "projects" / "launch"
        ctx.repo.mkdir(parents=True)
        git("init", "-q", str(ctx.repo))
        other = ctx.home / "projects" / "other"
        other.mkdir()
        git("init", "-q", str(other))
        ctx.start()
        new = ctx.home / "Documents" / "new.txt"
        new.write_text("new", encoding="utf-8")
        (ctx.home / ".cache").mkdir()
        (ctx.home / ".cache" / "hidden.bin").write_text("x", encoding="utf-8")
        (other / "stray.txt").write_text("x", encoding="utf-8")
        (ctx.repo / "work.txt").write_text("x", encoding="utf-8")
        worktree = ctx.home / "projects" / "wt"
        worktree.mkdir()
        (worktree / ".git").write_text("gitdir: /elsewhere\n", encoding="utf-8")
        (worktree / "wip.txt").write_text("x", encoding="utf-8")
        assert ctx.cli("refresh", "--files").returncode == 0
        files = block(ctx.report().read_text(encoding="utf-8"), "files")
        assert str(new) in files
        assert "stray.txt" not in files, "every git repository is pruned"
        assert "wip.txt" not in files, "a worktree's .git file prunes it too"
        assert "old.txt" not in files
        assert "hidden.bin" not in files
        assert "work.txt" not in files, "the run's own repository is pruned"
        assert files.split("\n\n", 1)[1].startswith(
            "The list can include files other sessions wrote"
        ), files

    def test_plain_refresh_keeps_the_files_block(self) -> None:
        ctx = self.ctx
        ctx.start()
        assert ctx.cli("refresh", "--files").returncode == 0
        first = ctx.home / "first.txt"
        first.write_text("x", encoding="utf-8")
        assert ctx.cli("refresh").returncode == 0
        assert "first.txt" not in block(
            ctx.report().read_text(encoding="utf-8"), "files"
        ), "no rescan on a plain refresh"
        fill_report(ctx.report())
        assert check_lines(ctx.cli("check"))["blocks_fresh"] == "pass", (
            "a kept files block still counts as fresh"
        )
        assert ctx.cli("refresh", "--files").returncode == 0
        assert str(first) in block(ctx.report().read_text(encoding="utf-8"), "files")
        second = ctx.home / "second.txt"
        second.write_text("x", encoding="utf-8")
        assert ctx.cli("end").returncode == 0
        assert str(second) in block(
            ctx.report().read_text(encoding="utf-8"), "files"
        ), "end always rescans"

    def test_file_walk_budget(self) -> None:
        ctx = self.ctx
        ctx.start()
        (ctx.home / "a" / "b").mkdir(parents=True)
        with (
            mock.patch.object(_away, "SCAN_BUDGET_SECONDS", 0.0),
            mock.patch.dict(
                os.environ,
                {"CLAUDE_PLUGIN_DATA": str(ctx.data), "HOME": str(ctx.home)},
            ),
        ):
            assert _away.scan_files([str(ctx.home)], 0.0, set(), 0.0).complete is False
            assert _away.main(["refresh", "--session", SESSION, "--files"]) == 0
            assert "- Scan stopped after 0 s; the list is incomplete." in block(
                ctx.report().read_text(encoding="utf-8"), "files"
            )
            assert _away.scan_files([str(ctx.home)], 0.0, set(), 120.0).complete is True

    def test_file_scan_passes_over_a_folder_it_cannot_enter(self) -> None:
        locked, inner = self.ctx.home / "locked", self.ctx.home / "locked" / "inner"
        inner.mkdir(parents=True)
        written = self.ctx.home / "written.md"
        written.write_text("x", encoding="utf-8")
        locked.chmod(0)
        self.addCleanup(locked.chmod, 0o700)
        scan = _away.scan_files([str(inner), str(self.ctx.home)], 0.0, set(), 120.0)
        assert scan.complete is True
        assert str(written.resolve()) in scan.files

    def test_file_scan_cut_short_leaves_an_honest_line(self) -> None:
        ctx = self.ctx
        ctx.start()

        def killed(*_args: Any) -> None:
            raise KeyboardInterrupt

        with (
            mock.patch.dict(
                os.environ,
                {"CLAUDE_PLUGIN_DATA": str(ctx.data), "HOME": str(ctx.home)},
            ),
            mock.patch.object(_away, "scan_files", killed),
            self.assertRaises(KeyboardInterrupt),
        ):
            _away.main(["refresh", "--session", SESSION, "--files"])
        files = block(ctx.report().read_text(encoding="utf-8"), "files")
        assert "Scan in progress" in files and "None." not in files

    def test_scan_budget_stays_under_the_bash_default_timeout(self) -> None:
        assert _away.SCAN_BUDGET_SECONDS <= 60, (
            "the walk plus transcript and git reads must finish inside two minutes"
        )
