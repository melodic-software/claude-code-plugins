# test-scope: plugins/session-flow/hooks/away-gate.mjs plugins/session-flow/hooks/hooks.json plugins/session-flow/hooks/exec-bash.mjs plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh
"""The away hooks' node gate: no process after the gate for a session with no away state, and the
unchanged away.py decisions for an away one. Every run uses test_away's temp HOME, config dir and
plugin data root."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest
from test_away import HOOK_INPUTS, SCRIPTS, SESSION, Away, away, started_with_tasks

HOOK_EVENTS = {
    "PermissionRequest": "permission_request_bash",
    "Elicitation": "elicitation_form",
    "Stop": "stop",
    "UserPromptSubmit": "user_prompt_typed",
}
OTHER_SESSION = "99999999-8888-7777-6666-555555555555"
HOOKS = SCRIPTS.parent / "hooks"


@pytest.fixture
def home(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Away:
    ctx = Away(tmp_path)
    monkeypatch.setenv("USERPROFILE", str(ctx.home))
    return ctx


def payload_for(ctx: Away, fixture: str, session: str) -> bytes:
    payload = dict(
        HOOK_INPUTS[fixture],
        session_id=session,
        cwd=str(ctx.repo),
        transcript_path=str(ctx.root / "t.jsonl"),
    )
    return json.dumps(payload).encode("utf-8")


def run_node(
    ctx: Away, argv: list[str], payload: bytes, env: dict[str, str] | None = None
) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [shutil.which("node") or "node", *argv],
        input=payload,
        capture_output=True,
        cwd=str(ctx.repo),
        env=env or ctx.env(),
        timeout=60,
    )


def run_gate(
    ctx: Away, tail: list[str], payload: bytes, env: dict[str, str] | None = None
) -> subprocess.CompletedProcess[bytes]:
    return run_node(ctx, [str(HOOKS / "away-gate.mjs"), *tail], payload, env)


def test_gate_starts_nothing_for_a_session_with_no_away_state(home):
    ctx = home
    ctx.start()
    recorded = ctx.root / "recorded.bin"
    recorder = [
        "-e",
        f"process.stdin.pipe(require('fs').createWriteStream({json.dumps(str(recorded))}))",
    ]
    for event, fixture in HOOK_EVENTS.items():
        payload = payload_for(ctx, fixture, OTHER_SESSION)
        skipped = run_gate(ctx, [*recorder, event], payload)
        assert (skipped.returncode, skipped.stdout) == (0, b""), (
            f"{event}: no output for an unrelated session"
        )
        assert not recorded.exists(), (
            f"{event}: an unrelated session starts nothing after the gate"
        )

        payload = payload_for(ctx, fixture, SESSION)
        forwarded = run_gate(ctx, [*recorder, event], payload)
        assert forwarded.returncode == 0, forwarded.stderr
        assert recorded.read_bytes() == payload, (
            f"{event}: the away session's payload reaches the hook unchanged"
        )
        recorded.unlink()

    unscoped = ctx.env()
    del unscoped["CLAUDE_PLUGIN_DATA"]
    run_gate(
        ctx, [*recorder, "Stop"], payload_for(ctx, "stop", OTHER_SESSION), env=unscoped
    )
    assert recorded.exists(), (
        "with no plugin data root the gate cannot prove absence, so the hook runs"
    )


def recorder_ran(ctx: Away, session: str, data: str | None) -> bool:
    recorded = ctx.root / "recorded.bin"
    recorded.unlink(missing_ok=True)
    recorder = [
        "-e",
        f"process.stdin.pipe(require('fs').createWriteStream({json.dumps(str(recorded))}))",
    ]
    env = ctx.env()
    if data is None:
        del env["CLAUDE_PLUGIN_DATA"]
    else:
        env["CLAUDE_PLUGIN_DATA"] = data
    run_gate(ctx, [*recorder, "Stop"], payload_for(ctx, "stop", session), env=env)
    return recorded.exists()


def test_gate_runs_the_hook_wherever_it_cannot_prove_absence(home):
    ctx = home
    assert not recorder_ran(ctx, SESSION, str(ctx.data)), "no away/ yet: nothing starts"
    ctx.start()
    foreign = ctx.root / "plugin-data" / "another-plugin"
    (foreign / "away").mkdir(parents=True)
    cases = {
        "a data root not named session-flow": (OTHER_SESSION, str(foreign)),
        "a data root starting with ~": (OTHER_SESSION, "~/session-flow-test"),
        "a session id away.py rejects": ("bad id!", str(ctx.data)),
    }
    for case, (session, data) in cases.items():
        assert recorder_ran(ctx, session, data), f"{case}: the hook runs"


def test_gate_forwards_every_root_where_away_py_finds_state(home):
    ctx = home
    ctx.start()
    fallback = ctx.config / "plugins" / "data" / "session-flow-test"
    shutil.copytree(ctx.data, fallback)
    roots = {
        "named": str(ctx.data),
        "named with a trailing separator": str(ctx.data) + "/",
        "named exactly session-flow": str(ctx.data.parent / "session-flow"),
        "unset, found under the config dir": None,
    }
    shutil.copytree(ctx.data, ctx.data.parent / "session-flow")
    for case, data in roots.items():
        env = ctx.env()
        if data is None:
            del env["CLAUDE_PLUGIN_DATA"]
        else:
            env["CLAUDE_PLUGIN_DATA"] = data
        assert away.hook_state(env, SESSION) is not None, (
            f"{case}: away.py finds the state"
        )
        assert recorder_ran(ctx, SESSION, data), f"{case}: the gate passes the event on"
        if data is not None:
            assert not recorder_ran(ctx, OTHER_SESSION, data), (
                f"{case}: the gate recognizes the root and skips an unrelated session"
            )


def test_gate_relays_every_away_decision(home):
    ctx = home
    started_with_tasks(ctx, "# Tasks\n\n- [ ] write the docs\n")
    tail = [str(HOOKS / "exec-bash.mjs"), str(HOOKS / "run-away-hook.sh")]

    def decide(event: str, session: str) -> dict | None:
        result = run_gate(
            ctx, [*tail, event], payload_for(ctx, HOOK_EVENTS[event], session)
        )
        assert result.returncode == 0, result.stderr
        return json.loads(result.stdout) if result.stdout.strip() else None

    assert (
        decide("PermissionRequest", SESSION)["hookSpecificOutput"]["decision"][
            "behavior"
        ]
        == "deny"
    )
    assert decide("Elicitation", SESSION)["hookSpecificOutput"]["action"] == "decline"
    stop = decide("Stop", SESSION)
    assert stop["decision"] == "block"
    assert "write the docs" in stop["reason"]
    prompt = decide("UserPromptSubmit", SESSION)
    assert "Away mode is on" in prompt["hookSpecificOutput"]["additionalContext"]
    for event in HOOK_EVENTS:
        assert decide(event, OTHER_SESSION) is None, (
            f"{event}: an unrelated session proceeds"
        )
    assert [entry["event"] for entry in ctx.refused()] == [
        "PermissionRequest",
        "Elicitation",
    ]
