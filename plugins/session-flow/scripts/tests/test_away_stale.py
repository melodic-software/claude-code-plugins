# test-scope: plugins/session-flow/scripts/away_stale.py plugins/session-flow/hooks/away-gate.mjs plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/hooks/exec-bash.mjs plugins/session-flow/lib/python-probe.sh
"""Expired away states and the stale-entry listing: an absence whose report-by time passed more
than a day ago is silent in the gate and in away.py, a live absence decides as before, and
`away.py stale` clears leftover entries only with --yes. Every run uses test_away's temp HOME,
config dir and plugin data root."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest
from test_away import SESSION, Away, started_with_tasks
from test_away_gate import HOOK_EVENTS, HOOKS, OTHER_SESSION, payload_for, run_gate

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import away  # noqa: E402
import away_stale  # noqa: E402

DAY = 24 * 3600


@pytest.fixture
def ctx(tmp_path: Path) -> Away:
    return Away(tmp_path)


def set_report_by(
    away_ctx: Away, when: datetime | None, session: str = SESSION
) -> None:
    path = away_ctx.data / "away" / session / "state.json"
    state = json.loads(path.read_text(encoding="utf-8"))
    state["report_by"] = when.astimezone().isoformat() if when else None
    path.write_text(json.dumps(state), encoding="utf-8")


def age_dir(directory: Path, seconds: float) -> None:
    then = time.time() - seconds
    for path in directory.iterdir():
        os.utime(path, (then, then))
    os.utime(directory, (then, then))


def gate_started_hook(ctx: Away, event: str) -> bool:
    recorded = ctx.root / "recorded.bin"
    recorded.unlink(missing_ok=True)
    recorder = [
        "-e",
        f"process.stdin.pipe(require('fs').createWriteStream({json.dumps(str(recorded))}))",
    ]
    result = run_gate(
        ctx, [*recorder, event], payload_for(ctx, HOOK_EVENTS[event], SESSION)
    )
    assert result.returncode == 0, result.stderr
    return recorded.exists()


def test_expired_absence_starts_no_process_after_the_gate(ctx):
    ctx.start()
    set_report_by(ctx, datetime.now(timezone.utc) - timedelta(days=8))
    for event in HOOK_EVENTS:
        assert not gate_started_hook(ctx, event), (
            f"{event}: an expired absence starts nothing"
        )

    set_report_by(ctx, datetime.now(timezone.utc) - timedelta(hours=1))
    assert gate_started_hook(ctx, "Stop"), (
        "within a day of report-by the absence is still live"
    )
    set_report_by(ctx, None)
    assert gate_started_hook(ctx, "Stop"), "an absence with no report-by never expires"

    set_report_by(ctx, datetime.now(timezone.utc) - timedelta(days=8))
    ctx.cli("end")
    assert gate_started_hook(ctx, "UserPromptSubmit"), (
        "an ended absence has a report pending"
    )


def test_expired_absence_is_silent_in_away_py(ctx):
    ctx.start()
    set_report_by(ctx, datetime.now(timezone.utc) - timedelta(days=8))
    for event, fixture in HOOK_EVENTS.items():
        assert ctx.hook(event, fixture) == "", (
            f"{event}: an expired absence decides nothing"
        )
    assert ctx.state()["status"] == "active", "a hook never clears state"
    assert ctx.refused() == []


def test_live_absence_decides_the_same_through_the_gate(ctx):
    started_with_tasks(ctx, "# Tasks\n\n- [ ] write the docs\n")
    set_report_by(ctx, datetime.now(timezone.utc) - timedelta(hours=2))
    tail = [str(HOOKS / "exec-bash.mjs"), str(HOOKS / "run-away-hook.sh")]
    for event in ("UserPromptSubmit", "Stop"):
        payload = payload_for(ctx, HOOK_EVENTS[event], SESSION)
        # The same launcher without the gate: the decision text names the interpreter the launcher
        # picks, which need not be the one running pytest.
        direct = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [shutil.which("node"), *tail, event],
            input=payload,
            capture_output=True,
            cwd=str(ctx.repo),
            env=ctx.env(),
            timeout=60,
        )
        gated = run_gate(ctx, [*tail, event], payload)
        assert direct.returncode == 0, direct.stderr
        assert gated.returncode == 0, gated.stderr
        assert direct.stdout.strip(), f"{event}: the live absence decides"
        assert json.loads(gated.stdout) == json.loads(direct.stdout), (
            f"{event}: the gate relays the same decision"
        )


def stale_lines(result) -> dict[str, str]:
    return {
        fields["session"]: fields
        for fields in (
            dict(part.split("=", 1) for part in line.split())
            for line in result.stdout.splitlines()
        )
        if "session" in fields
    }


def test_stale_lists_and_clears_only_with_yes(ctx):
    ctx.start()
    set_report_by(ctx, datetime.now(timezone.utc) - timedelta(days=8))
    assert (
        ctx.run("start", "--session", OTHER_SESSION, "--kind", "trip").returncode == 0
    )
    orphan = ctx.data / "away" / "orphan-session"
    orphan.mkdir()
    (orphan / "lock").write_text("", encoding="utf-8")
    (orphan / "report.md").write_text("# Away report\n", encoding="utf-8")
    age_dir(orphan, 3 * DAY)

    listed = ctx.run("stale")
    assert listed.returncode == 0, listed.stderr
    entries = stale_lines(listed)
    assert set(entries) == {SESSION, "orphan-session"}, listed.stdout
    assert entries[SESSION]["status"] == "active"
    assert entries[SESSION]["reason"] == "report-by-passed"
    assert entries["orphan-session"]["status"] == "none"
    assert entries["orphan-session"]["age"] == "3d"

    refused = ctx.run("stale", "--clear")
    assert refused.returncode == 1
    assert "--yes" in refused.stderr
    assert (ctx.state_dir / "state.json").exists() and orphan.exists(), (
        "nothing is cleared without --yes"
    )

    cleared = ctx.run("stale", "--clear", "--yes")
    assert cleared.returncode == 0, cleared.stderr
    assert not ctx.state_dir.exists() and not orphan.exists()
    assert (ctx.data / "away" / OTHER_SESSION / "state.json").exists(), (
        "a live absence is kept"
    )
    kept = list((ctx.data / "away-reports").glob("*.md"))
    texts = sorted(path.read_text(encoding="utf-8") for path in kept)
    assert len(kept) == 2 and "# Away report\n" in texts, (
        "both reports kept beside their state are kept"
    )
    assert ctx.run("stale").stdout.strip() == "stale=0"


def write_entry(ctx: Away, session: str, state_text: str, age_seconds: float) -> Path:
    directory = ctx.data / "away" / session
    directory.mkdir(parents=True)
    (directory / "lock").write_text("", encoding="utf-8")
    (directory / "state.json").write_text(state_text, encoding="utf-8")
    age_dir(directory, age_seconds)
    return directory


def test_stale_lists_left_entries_by_reason_and_skips_recent_ones(ctx):
    (ctx.data / "away").mkdir(parents=True)
    old, recent = 2 * DAY, 3600
    write_entry(ctx, "old-delivered", json.dumps({"status": "delivered"}), old)
    write_entry(ctx, "old-ended", json.dumps({"status": "ended"}), old)
    write_entry(ctx, "no-status", json.dumps({"report_path": None}), old)
    write_entry(ctx, "recent-delivered", json.dumps({"status": "delivered"}), recent)
    write_entry(ctx, "recent-ended", json.dumps({"status": "ended"}), recent)

    listed = ctx.run("stale")
    assert listed.returncode == 0, listed.stderr
    entries = stale_lines(listed)
    assert set(entries) == {"old-delivered", "old-ended", "no-status"}, listed.stdout
    assert entries["old-delivered"]["reason"] == "untouched"
    assert entries["old-ended"]["reason"] == "report-not-shown"
    assert entries["no-status"]["status"] == "none"

    cleared = ctx.run("stale", "--clear", "--yes")
    assert cleared.returncode == 0, cleared.stdout + cleared.stderr
    for session in ("old-delivered", "old-ended", "no-status"):
        assert not (ctx.data / "away" / session).exists(), session
    for session in ("recent-delivered", "recent-ended"):
        assert (ctx.data / "away" / session / "state.json").exists(), session


def test_stale_lists_and_clears_an_unreadable_state(ctx):
    (ctx.data / "away").mkdir(parents=True)
    corrupt = write_entry(ctx, "corrupt-state", "{not json", 2 * DAY)
    fresh_corrupt = write_entry(ctx, "fresh-corrupt", "{not json", 0)

    entries = stale_lines(ctx.run("stale"))
    assert set(entries) == {"corrupt-state"}, entries
    assert entries["corrupt-state"]["reason"] == "unreadable-state"
    assert entries["corrupt-state"]["status"] == "unreadable"
    assert entries["corrupt-state"]["age"] == "2d"

    cleared = ctx.run("stale", "--clear", "--yes")
    assert cleared.returncode == 0, cleared.stdout + cleared.stderr
    assert not corrupt.exists(), "the corrupt state.json is removed with its folder"
    assert fresh_corrupt.exists(), "a fresh unreadable folder is left alone"


def test_stale_skips_brand_new_folder_without_state_and_clears_old_orphan(ctx):
    away_root = ctx.data / "away"
    starting = away_root / "starting-session"
    starting.mkdir(parents=True)
    locking = away_root / "locking-session"
    locking.mkdir()
    (locking / "lock").write_text("", encoding="utf-8")
    old_orphan = away_root / "old-orphan"
    old_orphan.mkdir()
    age_dir(old_orphan, 2 * DAY)

    listed = ctx.run("stale")
    assert listed.returncode == 0, listed.stderr
    entries = stale_lines(listed)
    assert set(entries) == {"old-orphan"}, listed.stdout
    assert entries["old-orphan"]["status"] == "none"
    assert entries["old-orphan"]["reason"] == "no-state"
    assert entries["old-orphan"]["age"] == "2d"

    cleared = ctx.run("stale", "--clear", "--yes")
    assert cleared.returncode == 0, cleared.stdout + cleared.stderr
    assert not old_orphan.exists(), "the old orphan folder is removed"
    assert starting.exists(), "a brand-new empty folder is left alone"
    assert locking.exists(), "a brand-new locking folder is left alone"
    assert (
        away_stale.clear_entry(ctx.data, away.DEFAULT_PLUGIN_ROOT, "starting-session")
        is None
    )
    assert starting.exists(), "clear_entry keeps a brand-new folder without state"


def test_stale_skips_disappeared_folder(ctx, monkeypatch):
    away_root = ctx.data / "away"
    vanished = away_root / "vanished-session"
    vanished.mkdir(parents=True)
    old_orphan = away_root / "old-orphan"
    old_orphan.mkdir()
    age_dir(old_orphan, 2 * DAY)

    real_age = away_stale._age

    def age_removing_vanished(directory: Path, now: float) -> timedelta:
        if directory == vanished:
            shutil.rmtree(directory)
        return real_age(directory, now)

    monkeypatch.setattr(away_stale, "_age", age_removing_vanished)

    entries = away_stale.stale_entries(ctx.data, away.DEFAULT_PLUGIN_ROOT)
    assert [entry.session for entry in entries] == ["old-orphan"], entries
