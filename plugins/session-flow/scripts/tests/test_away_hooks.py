# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh
# test-scope: plugins/session-flow/scripts/away.py plugins/session-flow/scripts/away_*.py plugins/session-flow/scripts/dialect.py plugins/session-flow/scripts/plugin_paths.py plugins/session-flow/vendor/gitleaks/gitleaks-rules.json
"""Hook, refusal, data-root, and stop-gate tests split from test_away.py."""

from __future__ import annotations

import importlib
import json
import os
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any

import test_away as _parent
from test_away import ctx as ctx

_p: Any = _parent
Away: Any = _p.Away
DEFAULTS: Any = _p.DEFAULTS
HEADINGS: Any = _p.HEADINGS
HOOK_INPUTS: Any = _p.HOOK_INPUTS
RULES_TAIL: Any = _p.RULES_TAIL
SCRIPTS: Any = _p.SCRIPTS
SESSION: Any = _p.SESSION
STRIPE_KEY: Any = _p.STRIPE_KEY
away: Any = _p.away
away_launch: Any = importlib.import_module("away_launch")
block: Any = _p.block
check_lines: Any = _p.check_lines
fill_report: Any = _p.fill_report
started_with_tasks: Any = _p.started_with_tasks


def test_start_until_overrides_settings(ctx: Any) -> None:
    out = ctx.start("--kind", "until", "--until", "2099-01-02T07:30:00+00:00").stdout
    assert ctx.state()["report_by"] == "2099-01-02T07:30:00+00:00"
    assert "report_by=2099-01-02T07:30:00+00:00" in out
    trip = Away(ctx.root / "second")
    trip.start("--kind", "trip")
    assert trip.state()["report_by"] is None, "a trip lasts until the person is back"


def test_data_root(tmp_path: Any) -> None:
    cache_root = tmp_path / "plugins" / "cache" / "my.market" / "session-flow" / "1.2.3"
    own = {"CLAUDE_PLUGIN_DATA": "/x/data/session-flow-my-market"}
    assert away.data_root(own, str(cache_root)) == Path(
        "/x/data/session-flow-my-market"
    ), "its own env value wins"
    inline = {"CLAUDE_PLUGIN_DATA": "/x/data/session-flow-inline"}
    assert away.data_root(inline, None) == Path("/x/data/session-flow-inline"), (
        "a --plugin-dir run is accepted"
    )
    foreign = {"CLAUDE_PLUGIN_DATA": "/x/data/disk-hygiene-my-market"}
    assert (
        away.data_root(foreign, str(cache_root))
        == tmp_path / "plugins" / "data" / "session-flow-my-market"
    ), "another plugin's data dir exported under the same name is ignored"
    assert away.data_root(foreign, None) is None
    assert (
        away.data_root({}, str(cache_root))
        == tmp_path / "plugins" / "data" / "session-flow-my-market"
    ), "<plugins>/data/<name@marketplace with disallowed characters as ->"
    assert away.data_root({}, str(tmp_path / "loose" / "session-flow")) is None, (
        "no cache marker, no guess"
    )
    assert away.data_root({}, None) is None


def test_data_root_flag_wins(ctx: Any) -> None:
    flag_root = ctx.root / "flag-data" / "session-flow-inline"
    ctx.start("--kind", "trip", "--data-root", str(flag_root))
    assert (flag_root / "away" / SESSION / "state.json").is_file(), (
        "the --data-root directory holds the state"
    )
    assert not ctx.state_dir.exists(), (
        "CLAUDE_PLUGIN_DATA is not used when --data-root is given"
    )


def test_data_root_flag_foreign_rejected(ctx: Any) -> None:
    foreign = ctx.root / "flag-data" / "disk-hygiene-inline"
    result = ctx.cli("start", "--kind", "trip", "--data-root", str(foreign))
    assert result.returncode == 2, "another plugin's data directory is a usage error"
    assert "--data-root" in result.stderr, "the error names the flag"
    assert "is not a session-flow data directory" in result.stderr, (
        "the error says why the flag is refused"
    )
    assert not foreign.exists(), "nothing is written under the refused directory"
    assert not ctx.state_dir.exists(), "a refused flag never falls back to another root"


def test_cli_without_plugin_data_fails(ctx: Any) -> None:
    env = ctx.env()
    env.pop("CLAUDE_PLUGIN_DATA")
    result = ctx.run("start", "--session", SESSION, "--kind", "trip", env=env)
    assert result.returncode == 2
    assert "data root" in result.stderr


def test_start_twice_reconciles(ctx: Any) -> None:
    task = ctx.repo / "tasks.md"
    task.write_text("- [ ] one\n", encoding="utf-8")
    ctx.start("--kind", "trip", "--task-file", str(task), "--scope", "the widget")
    first = ctx.state()
    report = ctx.report()
    report.write_text(
        report.read_text(encoding="utf-8") + "\nhand-written note\n", encoding="utf-8"
    )
    time.sleep(0.01)
    ctx.start("--kind", "bed")
    second = ctx.state()
    assert second["started"] == first["started"]
    assert second["report_path"] == first["report_path"]
    assert second["task_file"] == str(task), "a bare second start keeps the task file"
    assert second["scope"] == "the widget"
    assert second["kind"] == "bed"
    assert "hand-written note" in report.read_text(encoding="utf-8"), (
        "the report is not rewritten"
    )


def test_start_twice_rewrites_header(ctx: Any) -> None:
    first_task, second_task = ctx.repo / "tasks.md", ctx.repo / "later.md"
    first_task.write_text("- [ ] one\n", encoding="utf-8")
    second_task.write_text("- [ ] two\n", encoding="utf-8")
    ctx.start("--kind", "trip", "--task-file", str(first_task), "--scope", "the widget")
    report = ctx.report()
    report.write_text(
        report.read_text(encoding="utf-8") + "\nhand-written note\n", encoding="utf-8"
    )
    ctx.start(
        "--kind",
        "until",
        "--until",
        "2099-01-02T07:30:00+00:00",
        "--task-file",
        str(second_task),
        "--scope",
        "the gadget",
    )
    lines = report.read_text(encoding="utf-8").splitlines()
    assert "- Report by: 2099-01-02T07:30:00+00:00" in lines, (
        "the header shows the new report-by time"
    )
    assert "- Kind: until" in lines
    assert "- Scope: the gadget" in lines
    assert f"- Task file: {second_task}" in lines, (
        "the header names the task file the second start gave"
    )
    assert "- Report by: until you are back" not in lines, (
        "the stale report-by line is gone"
    )
    assert f"- Task file: {first_task}" not in lines, "the stale task-file line is gone"
    assert "hand-written note" in lines, "the rest of the report is kept"


def test_new_absence_starts_a_fresh_report(ctx: Any) -> None:
    ctx.start()
    report = ctx.report()
    report.write_text(
        report.read_text(encoding="utf-8") + "\nleft over from the last absence\n",
        encoding="utf-8",
    )
    assert ctx.cli("end").returncode == 0
    assert ctx.cli("deliver").returncode == 0
    ctx.start("--kind", "until", "--until", "2099-01-02T07:30:00+00:00")
    assert ctx.report() == report, "the session-local report path is reused"
    text = report.read_text(encoding="utf-8")
    assert "left over from the last absence" not in text, (
        "a new absence does not inherit the delivered report"
    )
    assert f"- Started: {ctx.state()['started']}" in text.splitlines(), (
        "the header names the new absence's start"
    )


def test_report_path_not_ignored(ctx: Any) -> None:
    ctx.start()
    assert ctx.report() == ctx.state_dir / "report.md", (
        "not git-ignored: the report stays beside the state"
    )
    assert ctx.report().exists()

    ignored = Away(ctx.root / "ignored")
    (ignored.repo / ".gitignore").write_text(".work/\n", encoding="utf-8")
    out = ignored.start().stdout
    report = ignored.report()
    assert report.parent == ignored.repo / ".work" / "away"
    assert report.name.endswith(f"-{SESSION[:8]}.md")
    assert report.exists()
    assert f"report={report}" in out


def test_report_skeleton_headings(ctx: Any) -> None:
    ctx.start()
    text = ctx.report().read_text(encoding="utf-8")
    positions = [text.index(f"\n## {h}\n") for h in HEADINGS]
    assert positions == sorted(positions)


def test_warn_sandbox(ctx: Any) -> None:
    out = ctx.start().stdout
    assert not any(
        line.startswith("warning=") and "sandbox" in line.lower()
        for line in out.splitlines()
    ), out
    sandboxed = Away(ctx.root / "sandboxed")
    (sandboxed.repo / ".claude").mkdir()
    (sandboxed.repo / ".claude" / "settings.local.json").write_text(
        '{"sandbox": {"enabled": true}}', encoding="utf-8"
    )
    out = sandboxed.start().stdout
    assert any(
        line.startswith("warning=") and "sandbox" in line.lower()
        for line in out.splitlines()
    ), out


def test_warn_auto_continue_off(ctx: Any) -> None:
    out = ctx.start().stdout
    assert "autoContinueAtUsageLimit" not in out, "the default is on"
    assert any(
        line.startswith("warning=") and "awake" in line for line in out.splitlines()
    ), "always warned"

    off = Away(ctx.root / "off")
    (off.config / "settings.json").write_text(
        '{"autoContinueAtUsageLimit": false}', encoding="utf-8"
    )
    out = off.start().stdout
    assert any(
        line.startswith("warning=") and "autoContinueAtUsageLimit" in line
        for line in out.splitlines()
    ), out

    project = Away(ctx.root / "project")
    (project.repo / ".claude").mkdir()
    (project.repo / ".claude" / "settings.json").write_text(
        '{"autoContinueAtUsageLimit": true}', encoding="utf-8"
    )
    out = project.start().stdout
    assert "autoContinueAtUsageLimit" in out, (
        "a project file that sets the key turns the feature off"
    )


def test_hook_inactive_silent(ctx: Any) -> None:
    events = {
        "PermissionRequest": "permission_request_bash",
        "Elicitation": "elicitation_form",
        "Stop": "stop",
        "UserPromptSubmit": "user_prompt_typed",
    }
    for event, fixture in events.items():
        assert ctx.hook(event, fixture) == "", f"{event} with no state prints nothing"
    assert not ctx.data.exists(), "a lookup creates nothing"

    ctx.start()
    assert ctx.hook("PermissionRequest", "permission_request_bash") != "", (
        "active: the paired case prints"
    )
    ctx.cli("end")
    for event in ("PermissionRequest", "Elicitation", "Stop"):
        assert ctx.hook(event, events[event]) == "", f"{event} after end prints nothing"
    ctx.cli("deliver")
    for event, fixture in events.items():
        assert ctx.hook(event, fixture) == "", f"{event} after deliver prints nothing"


def test_hook_rejects_unsafe_session_id(ctx: Any) -> None:
    ctx.start()
    assert (
        ctx.hook(
            "PermissionRequest", "permission_request_bash", session=f"../away/{SESSION}"
        )
        == ""
    )
    result = ctx.run("status", "--session", "../x")
    assert result.returncode == 2


def test_hook_bad_input_exits_zero(ctx: Any) -> None:
    for stdin in ("", "not json", "[]"):
        result = ctx.run("hook", "PermissionRequest", stdin=stdin)
        assert (result.returncode, result.stdout) == (0, "")
    result = ctx.run("hook", "NoSuchEvent", stdin="{}")
    assert (result.returncode, result.stdout) == (0, "")


def test_hook_finds_state_without_plugin_data_env(ctx: Any) -> None:
    """A skill-frontmatter hook gets no CLAUDE_PLUGIN_DATA; under --plugin-dir the root is not derivable."""
    ctx.data = ctx.config / "plugins" / "data" / "session-flow-inline"
    ctx.start()
    payload = dict(
        HOOK_INPUTS["permission_request_bash"], session_id=SESSION, cwd=str(ctx.repo)
    )
    env = ctx.env()
    env.pop("CLAUDE_PLUGIN_DATA")
    result = ctx.run("hook", "PermissionRequest", stdin=json.dumps(payload), env=env)
    assert result.returncode == 0, result.stderr
    decision = json.loads(result.stdout)["hookSpecificOutput"]["decision"]
    assert decision["behavior"] == "deny", (
        "the hook finds this session's state under the config dir's session-flow data dirs"
    )


def test_hook_without_state_anywhere_stays_silent(ctx: Any) -> None:
    payload = dict(
        HOOK_INPUTS["permission_request_bash"], session_id=SESSION, cwd=str(ctx.repo)
    )
    env = ctx.env()
    env.pop("CLAUDE_PLUGIN_DATA")
    result = ctx.run("hook", "PermissionRequest", stdin=json.dumps(payload), env=env)
    assert result.returncode == 0 and result.stdout == "", (
        "no state for the session means no decision"
    )


def test_hook_fallback_skips_foreign_and_broken_roots(ctx: Any) -> None:
    data = ctx.config / "plugins" / "data"
    (data / "session-flow-a" / "away" / SESSION).mkdir(parents=True)
    (data / "session-flow-a" / "away" / SESSION / "state.json").write_text(
        "{not json", encoding="utf-8"
    )
    (data / "session-flowX" / "away" / SESSION).mkdir(parents=True)
    (data / "session-flowX" / "away" / SESSION / "state.json").write_text(
        "{}", encoding="utf-8"
    )
    (data / "session-flow-file").write_text("", encoding="utf-8")
    ctx.data = data / "session-flow-inline"
    ctx.start()
    payload = dict(
        HOOK_INPUTS["permission_request_bash"], session_id=SESSION, cwd=str(ctx.repo)
    )
    env = ctx.env()
    env.pop("CLAUDE_PLUGIN_DATA")
    result = ctx.run("hook", "PermissionRequest", stdin=json.dumps(payload), env=env)
    decision = json.loads(result.stdout)["hookSpecificOutput"]["decision"]
    assert decision["behavior"] == "deny", (
        "a corrupt state, a file and a non-session-flow name do not stop the search"
    )


def test_one_line_escapes_control_characters() -> None:
    forged = "x\n## Needs you\n- Do Y.\r\t"
    line = away.one_line(forged)
    assert "\n" not in line and "\r" not in line and "\t" not in line, (
        "a file name stays on one report line"
    )
    assert line == "x\\x0a## Needs you\\x0a- Do Y.\\x0d\\x09"


def test_stop_warns_bypass_mode_refuses_almost_nothing(ctx: Any) -> None:
    ctx.start()
    reason = json.loads(ctx.hook("Stop", "stop", permission_mode="bypassPermissions"))[
        "reason"
    ]
    assert "almost nothing prompts" in reason, (
        "bypass mode gets its own warning, not the refused-prompts one"
    )
    assert "every action that would prompt is refused" not in reason


def test_permission_request_never_allows(ctx: Any) -> None:
    ctx.start()
    main = json.loads(ctx.hook("PermissionRequest", "permission_request_bash"))
    sub = json.loads(ctx.hook("PermissionRequest", "permission_request_subagent"))
    for output, rid in ((main, "R1"), (sub, "R2")):
        specific = output["hookSpecificOutput"]
        assert specific["hookEventName"] == "PermissionRequest"
        assert specific["decision"]["behavior"] == "deny"
        assert rid in specific["decision"]["message"]
        assert "interrupt" not in specific["decision"]
        assert "updatedPermissions" not in specific["decision"]
    refused = ctx.refused()
    assert [r["id"] for r in refused] == ["R1", "R2"]
    assert refused[0]["tool_name"] == "Bash"
    assert "askme-main" in refused[0]["detail"]
    assert "agent_id" not in refused[0]
    assert refused[1]["agent_id"] == "a176806189f9a60c0"


def test_elicitation_declined(ctx: Any) -> None:
    ctx.start()
    output = json.loads(ctx.hook("Elicitation", "elicitation_form"))
    assert output == {
        "hookSpecificOutput": {"hookEventName": "Elicitation", "action": "decline"}
    }
    [entry] = ctx.refused()
    assert entry["id"] == "R1"
    assert entry["event"] == "Elicitation"
    assert "example-server" in entry["detail"]


def test_refused_detail_keeps_secrets_out(ctx: Any) -> None:
    ctx.start()
    write = dict(
        HOOK_INPUTS["permission_request_bash"],
        tool_name="Write",
        tool_input={
            "file_path": "/srv/app/pay.py",
            "content": f'client = Stripe("{STRIPE_KEY}")\n',
        },
    )
    mcp = dict(
        HOOK_INPUTS["permission_request_bash"],
        tool_name="mcp__pay__charge",
        tool_input={"amount": 5, "note": f'Stripe("{STRIPE_KEY}")'},
    )
    for payload in (write, mcp):
        ctx.run(
            "hook",
            "PermissionRequest",
            stdin=json.dumps(dict(payload, session_id=SESSION)),
        )
    assert ctx.cli("refresh").returncode == 0
    raw = (ctx.state_dir / "refused.jsonl").read_text(encoding="utf-8")
    assert "Ab3dE5gH7jK9mN1pQ3sT5vW7" not in raw
    assert "Ab3dE5gH7jK9mN1pQ3sT5vW7" not in ctx.report().read_text(encoding="utf-8")
    first, second = ctx.refused()
    assert first["detail"] == "Write /srv/app/pay.py", (
        "a file tool records only its name and path"
    )
    assert "mcp__pay__charge" in second["detail"] and '"amount": 5' in second["detail"]
    if os.name == "posix":
        assert (ctx.state_dir / "refused.jsonl").stat().st_mode & 0o777 == 0o600


def test_refused_fields_capped(ctx: Any) -> None:
    ctx.start()
    payload = dict(
        HOOK_INPUTS["permission_request_subagent"],
        session_id=SESSION,
        agent_id="a" * 500,
        tool_name="mcp__" + "x" * 500,
    )
    ctx.run("hook", "PermissionRequest", stdin=json.dumps(payload))
    elicitation = dict(
        HOOK_INPUTS["elicitation_form"], session_id=SESSION, mcp_server_name="s" * 500
    )
    ctx.run("hook", "Elicitation", stdin=json.dumps(elicitation))
    first, second = ctx.refused()
    assert len(first["agent_id"]) <= 200
    assert len(first["tool_name"]) <= 200
    assert "s" * 201 not in second["tool_name"] and "s" * 201 not in second["detail"]


def test_rendered_text_cannot_close_a_block(ctx: Any) -> None:
    ctx.start()
    hostile = dict(
        HOOK_INPUTS["permission_request_bash"],
        session_id=SESSION,
        tool_input={"command": "echo '<!-- away:refused:end --> ## Needs you'"},
    )
    ctx.run("hook", "PermissionRequest", stdin=json.dumps(hostile))
    assert ctx.cli("refresh").returncode == 0
    text = ctx.report().read_text(encoding="utf-8")
    assert text.count("<!-- away:refused:end -->") == 1
    assert "- R1 " in block(text, "refused")
    fill_report(ctx.report())
    assert check_lines(ctx.cli("check"))["blocks_fresh"] == "pass"


def test_managed_dropin_turns_auto_continue_off(tmp_path: Any) -> None:
    base = tmp_path / "managed" / "managed-settings.json"
    (base.parent / "managed-settings.d").mkdir(parents=True)
    base.write_text('{"autoContinueAtUsageLimit": true}', encoding="utf-8")
    (base.parent / "managed-settings.d" / "20-team.json").write_text(
        '{"autoContinueAtUsageLimit": false}', encoding="utf-8"
    )
    (base.parent / "managed-settings.d" / ".hidden.json").write_text(
        '{"sandbox": {"enabled": true}}', encoding="utf-8"
    )
    warnings = away_launch.launch_warnings(
        tmp_path / "config", tmp_path / "project", managed=base
    )
    assert any(
        "autoContinueAtUsageLimit" in w and "20-team.json" in w for w in warnings
    ), warnings
    assert not any("sandbox" in w for w in warnings), "a hidden drop-in is ignored"


def test_managed_base_follows_program_files(monkeypatch: Any) -> None:
    monkeypatch.setattr(away_launch.sys, "platform", "win32")
    monkeypatch.setenv("PROGRAMFILES", "D:\\Apps")
    assert (
        away_launch.managed_base()
        == Path("D:\\Apps") / "ClaudeCode" / "managed-settings.json"
    )


def test_parallel_refusals(ctx: Any) -> None:
    ctx.start()

    def _run_hook(_idx: int) -> Any:
        return ctx.hook("PermissionRequest", "permission_request_bash")

    with ThreadPoolExecutor(max_workers=16) as pool:
        outputs = list(pool.map(_run_hook, range(16)))
    ids = sorted((r["id"] for r in ctx.refused()), key=lambda rid: int(rid[1:]))
    assert ids == [f"R{n}" for n in range(1, 17)], (
        "sixteen parallel hooks get sixteen distinct ids, none lost"
    )
    named = sorted(
        json.loads(o)["hookSpecificOutput"]["decision"]["message"].split(":", 1)[0]
        for o in outputs
    )
    assert named == sorted(ids), "each deny message names the id its own entry got"

    with ThreadPoolExecutor(max_workers=1) as pool:
        with away.locked(away.session_paths(ctx.data, SESSION, SCRIPTS.parent).lock):
            waiting = pool.submit(
                ctx.hook, "PermissionRequest", "permission_request_bash"
            )
            time.sleep(1.0)
            assert len(ctx.refused()) == 16, (
                "a hook does not append while another process holds the lock"
            )
        waiting.result(timeout=30)
    assert len(ctx.refused()) == 17, "once the lock is free the waiting hook appends"


def test_stop_open_items(ctx: Any) -> None:
    started_with_tasks(
        ctx,
        "# Tasks\n\n- [x] shipped the widget\n- [ ] write the docs\n- [ ] fix the flaky test\n",
    )
    output = json.loads(ctx.hook("Stop", "stop"))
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


def test_stop_parked_counts_done(ctx: Any) -> None:
    started_with_tasks(
        ctx, "- [x] shipped the widget\n- [ ] pick the database (parked)\n"
    )
    assert ctx.hook("Stop", "stop") == ""
    check = ctx.cli("check")
    assert check.returncode == 0, check.stdout
    assert check_lines(check)["open"] == "0"


def test_stop_hook_active_unchanged(ctx: Any) -> None:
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


def test_stop_background_tasks(ctx: Any) -> None:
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


def test_stop_warns_not_auto_once(ctx: Any) -> None:
    started_with_tasks(ctx, "- [x] done\n")
    first = json.loads(ctx.hook("Stop", "stop", permission_mode="default"))
    assert first["decision"] == "block"
    assert "auto" in first["reason"].lower()
    assert ctx.hook("Stop", "stop", permission_mode="default") == "", "warned once only"
    assert ctx.state()["mode_warned"] is True


def test_stop_after_mode_warning_still_holds_open_items(ctx: Any) -> None:
    started_with_tasks(ctx, "- [ ] write the docs\n")
    first = json.loads(ctx.hook("Stop", "stop", permission_mode="default"))
    assert "auto" in first["reason"].lower(), "the first Stop warns about the mode"
    second = ctx.hook("Stop", "stop", permission_mode="default", stop_hook_active=True)
    assert second, "the continuation after the warning still checks the task file"
    assert "write the docs" in json.loads(second)["reason"]


def test_stop_lists_a_new_refusal_itself(ctx: Any) -> None:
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
    ctx: Any,
) -> None:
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
    assert [r["id"] for r in ctx.refused()] == ["R1"], "a second Stop adds no duplicate"


def test_stop_leaves_the_file_scan_to_end(ctx: Any) -> None:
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
    assert "written.txt" in block(ctx.report().read_text(encoding="utf-8"), "files"), (
        "end scans the watched folders"
    )


def test_stop_still_holds_open_items_when_the_report_cannot_be_written(
    ctx: Any,
) -> None:
    started_with_tasks(ctx, "- [ ] write the docs\n")
    blocker = ctx.root / "not-a-dir"
    blocker.write_text("", encoding="utf-8")
    state = ctx.state()
    (ctx.state_dir / "state.json").write_text(
        json.dumps(dict(state, report_path=str(blocker / "report.md"))),
        encoding="utf-8",
    )
    payload = dict(
        HOOK_INPUTS["stop"],
        session_id=SESSION,
        transcript_path=str(ctx.root / "t.jsonl"),
    )
    result = ctx.run("hook", "Stop", stdin=json.dumps(payload))
    assert result.returncode == 0
    output = json.loads(result.stdout)
    assert output["decision"] == "block" and "write the docs" in output["reason"], (
        "a failed rewrite keeps the open-items hold"
    )
    assert "stop refresh failed" in result.stderr
