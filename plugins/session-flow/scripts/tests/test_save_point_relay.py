# test-scope: plugins/session-flow/scripts/save_point.py plugins/session-flow/skills/handoff/SKILL.md plugins/session-flow/reference/sibling-session-delivery.md
"""Unit tests for opt-in --relay sibling handoff auto-launch in save_point.py."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "save_point.py"


def run_sp(*args: str, cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, "-X", "utf8", str(SCRIPT), *args],
        cwd=cwd,
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=30,
        check=False,
    )


def write_handoff(root: Path, prompt_body: str = "Next: finish verification.") -> Path:
    handoff = root / "20261203T120000Z-handoff-relay-check.md"
    handoff.write_text(
        f"""---
type: handoff
shape: 5
session_id: 11111111-2222-3333-4444-555555555555
created: 2026-12-03T12:00:00Z
---

# Handoff: relay-check

## Resume prompt

`/clear`, then copy everything between the dashed lines:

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


def test_emit_with_relay_writes_prompt_file_and_stdin_launch_command(
    tmp_path: Path,
) -> None:
    handoff = write_handoff(tmp_path)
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
    prompt_file = handoff.with_suffix(".prompt.txt")
    assert prompt_file.is_file()
    prompt_text = prompt_file.read_text(encoding="utf-8")
    assert "Next: finish verification." in prompt_text
    assert "Sibling relay (--relay):" in posix.stdout
    assert f"< {prompt_file.as_posix()}" in posix.stdout or "< '" in posix.stdout
    assert "$(cat" not in posix.stdout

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
    assert "| claude" in pwsh.stdout
    assert "Get-Content -LiteralPath" in pwsh.stdout


def test_emit_relay_handles_multi_kb_prompt_without_inlining_argv(
    tmp_path: Path,
) -> None:
    large_body = "\n".join(f"- item {i}: " + ("x" * 120) for i in range(400))
    handoff = write_handoff(tmp_path, prompt_body=large_body)
    result = run_sp(
        "emit",
        str(handoff),
        "--relay",
        "--checkout",
        str(tmp_path),
        "--shell",
        "powershell",
        cwd=tmp_path,
    )
    assert result.returncode == 0, result.stderr
    prompt_file = handoff.with_suffix(".prompt.txt")
    assert len(prompt_file.read_text(encoding="utf-8")) > 40_000
    launch_line = result.stdout.splitlines()[1]
    assert len(launch_line) < 512, (
        "launch line references the prompt file, never inlines 40 KB in argv"
    )
    assert "| claude" in launch_line


def test_launch_relay_pipes_stdin_and_rejects_bad_inputs(tmp_path: Path) -> None:
    prompt_file = tmp_path / "prompt.txt"
    prompt_file.write_text("Continue work.\n", encoding="utf-8")
    ok = run_sp(
        "launch",
        str(prompt_file),
        "--checkout",
        str(tmp_path),
        "--start-command",
        "claude -p",
        "--shell",
        "posix",
        "--relay",
        cwd=tmp_path,
    )
    assert ok.returncode == 0, ok.stderr
    assert "claude -p <" in ok.stdout
    assert "$(cat" not in ok.stdout

    bad = run_sp(
        "launch",
        str(prompt_file),
        "--checkout",
        str(tmp_path / "does-not-exist"),
        "--relay",
        cwd=tmp_path,
    )
    assert bad.returncode == 1
