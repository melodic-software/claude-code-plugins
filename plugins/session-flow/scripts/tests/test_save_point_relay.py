# test-scope: plugins/session-flow/scripts/save_point.py plugins/session-flow/scripts/save_point_*.py plugins/session-flow/skills/handoff/SKILL.md plugins/session-flow/reference/sibling-session-delivery.md
# test-scope: plugins/session-flow/scripts/dialect.py plugins/session-flow/scripts/handoff_chain.py plugins/session-flow/scripts/claude_cli.py plugins/session-flow/scripts/handoff_fit.py plugins/session-flow/scripts/io_streams.py plugins/session-flow/scripts/plugin_paths.py
"""Unit tests for opt-in --relay sibling handoff auto-launch in save_point.py."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "save_point.py"


def run_sp(*args: str, cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [sys.executable, "-X", "utf8", str(SCRIPT), *args],
        cwd=cwd,
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=30,
        check=False,
    )


def write_handoff(
    root: Path,
    prompt_body: str = "Next: finish verification.",
    *,
    launch: list[str] | None = None,
    launch_lines: bool = False,
) -> Path:
    handoff = root / "20261203T120000Z-handoff-relay-check.md"
    launch_fm = f"launch: {json.dumps(launch)}\n" if launch is not None else ""
    header = ""
    if launch_lines and launch and len(launch) == 2:
        header = (
            f"New session checkout: {launch[0]}\nNew session command: {launch[1]}\n\n"
        )
    handoff.write_text(
        f"""---
type: handoff
shape: 5
session_id: 11111111-2222-3333-4444-555555555555
created: 2026-12-03T12:00:00Z
{launch_fm}---

# Handoff: relay-check

## Resume prompt

{header}`/clear`, then copy everything between the dashed lines:

────────────────────────────────────────
Read @{handoff.as_posix()}

{prompt_body}
────────────────────────────────────────
""",
        encoding="utf-8",
    )
    return handoff


def test_emit_without_relay_leaves_default_behavior_unchanged(tmp_path: Path) -> None:
    handoff = write_handoff(tmp_path)
    result = run_sp("emit", str(handoff), cwd=tmp_path)
    assert result.returncode == 0, result.stderr
    assert "Sibling relay (--relay)" not in result.stdout
    assert not handoff.with_suffix(".prompt.txt").exists()


def test_emit_with_relay_writes_prompt_file_and_pointer_launch_command(
    tmp_path: Path,
) -> None:
    handoff = write_handoff(tmp_path)
    prompt_file = handoff.with_suffix(".prompt.txt")
    pointer = f"Read {prompt_file.absolute().as_posix()} and resume from that handoff."

    posix = run_sp(
        "emit",
        str(handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "posix",
        cwd=tmp_path,
    )
    assert posix.returncode == 0, posix.stderr
    assert prompt_file.is_file()
    prompt_text = prompt_file.read_text(encoding="utf-8")
    assert "Next: finish verification." in prompt_text
    assert "Sibling relay (--relay):" in posix.stdout
    posix_line = posix.stdout.splitlines()[1]
    assert f"claude '{pointer}'" in posix_line or f'claude "{pointer}"' in posix_line
    assert f": < {prompt_file.as_posix()}" in posix_line or ": < '" in posix_line
    assert "$(cat" not in posix_line
    assert " -p" not in posix_line

    pwsh = run_sp(
        "emit",
        str(handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "powershell",
        cwd=tmp_path,
    )
    assert pwsh.returncode == 0, pwsh.stderr
    pwsh_line = pwsh.stdout.splitlines()[1]
    assert "PSVersionTable.PSVersion" not in pwsh_line
    assert "[.](cmd|bat)" not in pwsh_line
    assert f"claude '{pointer}'" in pwsh_line
    assert "Get-Item -LiteralPath" in pwsh_line
    assert "Get-Content" not in pwsh_line


def test_emit_relay_preserves_saved_launch_frontmatter_and_strips_headers(
    tmp_path: Path,
) -> None:
    checkout = tmp_path / "target-repo"
    checkout.mkdir()
    profile = "Remove-Item Env:PLUGIN_PROFILES_SESSION -ErrorAction Ignore; claude --settings 'review.json'"
    handoff = write_handoff(
        tmp_path, launch=[str(checkout), profile], launch_lines=True
    )
    prompt_file = handoff.with_suffix(".prompt.txt")
    pointer = f"Read {prompt_file.absolute().as_posix()} and resume from that handoff."

    pwsh = run_sp(
        "emit", str(handoff), "--relay", "--shell", "powershell", cwd=tmp_path
    )
    assert pwsh.returncode == 0, pwsh.stderr
    assert "New session checkout:" not in pwsh.stdout
    assert "New session command:" not in pwsh.stdout
    launch_line = pwsh.stdout.splitlines()[1]
    assert f"{profile} '{pointer}'" in launch_line
    assert " -p" not in launch_line

    posix = run_sp("emit", str(handoff), "--relay", "--shell", "posix", cwd=tmp_path)
    assert posix.returncode == 0, posix.stderr
    assert "pwsh -NoProfile -Command" in posix.stdout.splitlines()[1]


def test_emit_relay_wraps_env_command_for_powershell(tmp_path: Path) -> None:
    checkout = tmp_path / "env-repo"
    checkout.mkdir()
    handoff = write_handoff(
        tmp_path,
        launch=[
            str(checkout),
            "env -u PLUGIN_PROFILES_SESSION claude --settings 's.json'",
        ],
        launch_lines=True,
    )
    prompt_file = handoff.with_suffix(".prompt.txt")
    pointer = f"Read {prompt_file.absolute().as_posix()} and resume from that handoff."

    pwsh = run_sp(
        "emit", str(handoff), "--relay", "--shell", "powershell", cwd=tmp_path
    )
    assert pwsh.returncode == 0, pwsh.stderr
    assert (
        f"sh -c 'env -u PLUGIN_PROFILES_SESSION claude --settings ''s.json'' \"$1\"' sh '{pointer}'"
        in pwsh.stdout
    )


def test_emit_relay_respects_empty_launch_frontmatter_and_rejects_missing_checkout(
    tmp_path: Path,
) -> None:
    empty = write_handoff(tmp_path, launch=[])
    suppressed = run_sp("emit", str(empty), "--relay", "--shell", "posix", cwd=tmp_path)
    assert suppressed.returncode == 0, suppressed.stderr
    assert "Sibling relay (--relay):" not in suppressed.stdout
    assert not empty.with_suffix(".prompt.txt").exists()

    outside = tmp_path / "no-repo"
    outside.mkdir()
    bare = write_handoff(outside)
    missing = run_sp("emit", str(bare), "--relay", "--shell", "posix", cwd=outside)
    assert missing.returncode == 1
    assert "No launch command:" in missing.stdout
    assert "pass --checkout" in missing.stdout
    assert not bare.with_suffix(".prompt.txt").exists()


def test_emit_relay_handles_multi_kb_prompt_with_tiny_pointer_argv_and_tty_stdin(
    tmp_path: Path,
) -> None:
    large_body = "\n".join(f"- item {i}: " + ("x" * 120) for i in range(400))
    handoff = write_handoff(tmp_path, prompt_body=large_body)
    pwsh = run_sp(
        "emit",
        str(handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "powershell",
        cwd=tmp_path,
    )
    assert pwsh.returncode == 0, pwsh.stderr
    prompt_file = handoff.with_suffix(".prompt.txt")
    expected = prompt_file.read_text(encoding="utf-8")
    assert len(expected) > 40_000
    launch_line = pwsh.stdout.splitlines()[1]
    assert len(launch_line) < 512, (
        "launch line passes a short pointer, never inlines 40 KB in argv"
    )

    bash = shutil.which("bash")
    if bash:
        posix = run_sp(
            "emit",
            str(handoff),
            "--relay",
            "--checkout",
            str(tmp_path),
            "--shell",
            "posix",
            cwd=tmp_path,
        )
        assert posix.returncode == 0, posix.stderr
        stub = tmp_path / "claude"
        stub.write_text('#!/bin/sh\nprintf "%s\\0" "$@"\ncat\n', encoding="utf-8")
        stub.chmod(0o755)
        env = {**os.environ, "PATH": str(tmp_path) + os.pathsep + os.environ["PATH"]}
        ran = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [bash, "-c", posix.stdout.splitlines()[1]],
            cwd=tmp_path,
            env=env,
            input="interactive-tty-input\n",
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )
        assert ran.returncode == 0, ran.stderr
        pointer = (
            f"Read {prompt_file.absolute().as_posix()} and resume from that handoff."
        )
        assert ran.stdout == f"{pointer}\0interactive-tty-input\n"


def test_relay_handles_windows_paths_quoted_semicolons_and_legacy_profile_checkout(
    tmp_path: Path,
) -> None:
    prompt_file = tmp_path / "prompt.txt"
    prompt_file.write_text("Continue work.\n", encoding="utf-8")
    pointer = f"Read {prompt_file.absolute().as_posix()} and resume from that handoff."

    for cmd in (
        r"C:\Tools\bin\claude.exe --model sonnet",
        r'"C:\Tools\claude.cmd" --permission-mode auto',
        "npx -y @anthropic-ai/claude-code",
        "claude --append-system-prompt 'a; b'",
        "Remove-Item Env:PLUGIN_PROFILES_SESSION -ErrorAction Ignore; claude --append-system-prompt 'a; b'",
    ):
        res = run_sp(
            "launch",
            str(prompt_file),
            "--checkout",
            str(tmp_path),
            "--start-command",
            cmd,
            "--shell",
            "powershell",
            "--relay",
            cwd=tmp_path,
        )
        assert res.returncode == 0, res.stderr
        line = res.stdout.strip()
        expected_cmd = f"& {cmd}" if cmd.startswith(('"', "'")) else cmd
        assert f"{expected_cmd} '{pointer}'" in line
        assert "PSVersionTable.PSVersion" not in line
        pwsh_bin = shutil.which("pwsh")
        if pwsh_bin:
            probe = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
                [pwsh_bin, "-NoProfile", "-Command", "exit 0"],
                capture_output=True,
                check=False,
            )
            if probe.returncode == 0:
                parsed = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
                    [
                        pwsh_bin,
                        "-NoProfile",
                        "-Command",
                        (
                            "$errs = $null; "
                            "[System.Management.Automation.Language.Parser]::ParseInput("
                            "@'\n" + line + "\n'@, [ref]$null, [ref]$errs) | Out-Null; "
                            "if ($errs.Count -gt 0) { $errs | ForEach-Object { $_.Message }; exit 1 }"
                        ),
                    ],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                assert parsed.returncode == 0, parsed.stderr + parsed.stdout

    goal_handoff = tmp_path / "20261203T120000Z-handoff-goal-relay.md"
    goal_handoff.write_text(
        f"""---
type: handoff
shape: 5
session_id: 11111111-2222-3333-4444-555555555555
created: 2026-12-03T12:00:00Z
---

# Handoff: goal-relay

## Resume prompt

Type `/goal ` (with a trailing space), then paste everything between the dashed lines. Confirm the `◎ /goal active` indicator appears after you send it; if it is missing, redo it:

────────────────────────────────────────
All tests pass on PR #1.

Read @{goal_handoff.as_posix()}

Next: merge after green.
────────────────────────────────────────
""",
        encoding="utf-8",
    )
    goal_emit = run_sp(
        "emit",
        str(goal_handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "posix",
        cwd=tmp_path,
    )
    assert goal_emit.returncode == 0, goal_emit.stderr
    goal_prompt_file = goal_handoff.with_suffix(".prompt.txt")
    assert goal_prompt_file.read_text(encoding="utf-8").startswith(
        "/goal All tests pass on PR #1."
    )
    goal_pointer = (
        "/goal All tests pass on PR #1. "
        f"(Read {goal_prompt_file.absolute().as_posix()} and resume from that handoff.)"
    )
    assert f"claude '{goal_pointer}'" in goal_emit.stdout

    goal_launch = run_sp(
        "launch",
        str(goal_prompt_file),
        "--checkout",
        str(tmp_path),
        "--shell",
        "powershell",
        "--relay",
        cwd=tmp_path,
    )
    assert goal_launch.returncode == 0, goal_launch.stderr
    assert f"claude '{goal_pointer}'" in goal_launch.stdout

    multi_handoff = tmp_path / "20261203T120001Z-handoff-goal-multi.md"
    multi_handoff.write_text(
        f"""---
type: handoff
shape: 5
session_id: 11111111-2222-3333-4444-555555555555
created: 2026-12-03T12:00:00Z
---

# Handoff: goal-multi

## Resume prompt

Type `/goal ` (with a trailing space), then paste everything between the dashed lines. Confirm the `◎ /goal active` indicator appears after you send it; if it is missing, redo it:

────────────────────────────────────────
All tests pass on PR #1.
CI is green on main.

Read @{multi_handoff.as_posix()}

Next: merge after green.
────────────────────────────────────────
""",
        encoding="utf-8",
    )
    multi_emit = run_sp(
        "emit",
        str(multi_handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "posix",
        cwd=tmp_path,
    )
    assert multi_emit.returncode == 0, multi_emit.stderr
    multi_prompt_file = multi_handoff.with_suffix(".prompt.txt")
    multi_pointer = (
        "/goal All tests pass on PR #1. CI is green on main. "
        f"(Read {multi_prompt_file.absolute().as_posix()} and resume from that handoff.)"
    )
    assert f"claude '{multi_pointer}'" in multi_emit.stdout

    unsafe_prompt = tmp_path / "unsafe-goal.prompt.txt"
    unsafe_prompt.write_text(
        '/goal Tests pass "a & calc & b" %USERNAME%\n\nRead @/tmp/h.md\n',
        encoding="utf-8",
    )
    unsafe_pwsh = run_sp(
        "launch",
        str(unsafe_prompt),
        "--checkout",
        str(tmp_path),
        "--start-command",
        "claude.cmd",
        "--shell",
        "powershell",
        "--relay",
        cwd=tmp_path,
    )
    assert unsafe_pwsh.returncode == 0, unsafe_pwsh.stderr
    fallback_pointer = (
        f"Read {unsafe_prompt.absolute().as_posix()} and resume from that handoff."
    )
    assert f"claude.cmd '{fallback_pointer}'" in unsafe_pwsh.stdout
    assert "calc" not in unsafe_pwsh.stdout
    assert "%USERNAME%" not in unsafe_pwsh.stdout
    assert "WARN:" in unsafe_pwsh.stderr
    assert "run `/goal" in unsafe_pwsh.stderr

    posix_pct_handoff = tmp_path / "20261203T120002Z-handoff-goal-pct.md"
    posix_pct_handoff.write_text(
        f"""---
type: handoff
shape: 5
session_id: 11111111-2222-3333-4444-555555555555
created: 2026-12-03T12:00:00Z
---

# Handoff: goal-pct

## Resume prompt

Type `/goal ` (with a trailing space), then paste everything between the dashed lines. Confirm the `◎ /goal active` indicator appears after you send it; if it is missing, redo it:

────────────────────────────────────────
Coverage > 90% on main & CI green.

Read @{posix_pct_handoff.as_posix()}

Next: merge after green.
────────────────────────────────────────
""",
        encoding="utf-8",
    )
    pct_prompt_file = posix_pct_handoff.with_suffix(".prompt.txt")
    pwsh_pct = run_sp(
        "emit",
        str(posix_pct_handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "powershell",
        cwd=tmp_path,
    )
    assert pwsh_pct.returncode == 0, pwsh_pct.stderr
    assert "WARN:" in pwsh_pct.stderr
    assert "/goal was not armed" in pwsh_pct.stdout
    assert "run `/goal Coverage > 90% on main & CI green.`" in pwsh_pct.stdout
    assert (
        f"claude 'Read {pct_prompt_file.absolute().as_posix()} and resume from that handoff.'"
        in pwsh_pct.stdout
    )

    posix_pct = run_sp(
        "emit",
        str(posix_pct_handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "posix",
        cwd=tmp_path,
    )
    assert posix_pct.returncode == 0, posix_pct.stderr
    if sys.platform == "win32":
        assert "WARN:" in posix_pct.stderr
        assert "/goal was not armed" in posix_pct.stdout
        assert (
            f"Read {pct_prompt_file.absolute().as_posix()} and resume from that handoff."
            in posix_pct.stdout
        )
    else:
        assert "WARN:" not in posix_pct.stderr
        assert "/goal was not armed" not in posix_pct.stdout
        pct_pointer = (
            "/goal Coverage > 90% on main & CI green. "
            f"(Read {pct_prompt_file.absolute().as_posix()} and resume from that handoff.)"
        )
        assert f"claude '{pct_pointer}'" in posix_pct.stdout

    outside = tmp_path / "outside-git"
    outside.mkdir()
    checkout = tmp_path / "explicit-checkout"
    checkout.mkdir()
    legacy = outside / "20261203T120000Z-handoff-legacy-profile.md"
    legacy.write_text(
        f"""---
type: handoff
shape: 5
session_id: 11111111-2222-3333-4444-555555555555
created: 2026-12-03T12:00:00Z
---

# Handoff: legacy-profile

## Resume prompt

The next phase runs in another plugin profile: exit this session, start the next one with `claude --settings review.json`, then in it:
`/clear`, then copy everything between the dashed lines:

────────────────────────────────────────
Read @{legacy.as_posix()}

Next: continue in review profile.
────────────────────────────────────────
""",
        encoding="utf-8",
    )
    relayed = run_sp(
        "emit",
        str(legacy),
        "--relay",
        "--checkout",
        str(checkout),
        "--shell",
        "posix",
        cwd=outside,
    )
    assert relayed.returncode == 0, relayed.stderr
    assert "The next phase runs in another plugin profile:" not in relayed.stdout
    legacy_pointer = f"Read {legacy.with_suffix('.prompt.txt').absolute().as_posix()} and resume from that handoff."
    assert f"claude --settings review.json '{legacy_pointer}'" in relayed.stdout

    bad = run_sp(
        "launch",
        str(prompt_file),
        "--checkout",
        str(tmp_path / "does-not-exist"),
        "--relay",
        cwd=tmp_path,
    )
    assert bad.returncode == 1
