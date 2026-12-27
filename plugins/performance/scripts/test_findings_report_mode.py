# test-scope: lib/claude_config_dir.py lib/redact.py lib/transcript_sources.py vendor/gitleaks/gitleaks-rules.json
from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

FINDINGS = Path(__file__).resolve().parent / "findings.py"
OTHER_AREAS = [
    "how-you-work",
    "skills",
    "orchestration",
    "instructions",
    "hooks",
    "plugins-startup",
    "model-cache",
    "permissions",
    "gates",
    "ci-cd",
    "pr-review",
    "git",
    "bash-windows",
    "machine",
    "tests",
]
NOW_FINDING = {
    "id": "session-work-1",
    "key": "session-work/lint",
    "area": "session-work",
    "title": "the same lint run",
    "status": "measured",
    "tier": "E1",
    "unit": "elapsed-ms",
    "value": 5000,
    "command": "cmd",
    "fix_owner": "/performance:goal",
    "horizon": "now",
    "effect": "batching",
    "route": "next-run",
    "confidence": "HIGH",
    "guard_metric": "tool errors per turn",
    "revert_if": "a tool error after adoption",
    "conditions": {
        "repo": "r",
        "machine": "m",
        "harness_version": "2.1.0",
        "model": "m",
        "workload": "w",
    },
}


def _run(*args: str) -> str:
    done = subprocess.run(
        [sys.executable, str(FINDINGS), *args],
        capture_output=True,
        text=True,
        check=False,
    )
    assert done.returncode == 0, done.stdout + done.stderr
    return done.stdout.strip()


def _report(data: Path, mode: str) -> str:
    run = _run(
        "run-start",
        *("--data", str(data), "--session", "s1"),
        *("--mode", mode, "--session-evidence", "true"),
    )
    not_checked = [
        {
            "id": f"{area}-1",
            "key": f"{area}/none",
            "area": area,
            "title": area,
            "status": "not-checked",
            "reason_code": "no-data",
            "reason": "no data source",
        }
        for area in OTHER_AREAS
    ]
    _run("add", "--run", run, "--json", json.dumps([NOW_FINDING, *not_checked]))
    return Path(_run("finish", "--run", run)).read_text(encoding="utf-8")


def test_an_attended_report_asks_for_a_reply_per_item(tmp_path: Path) -> None:
    adopt_now = _report(tmp_path, "attended").split("## Adopt now", 1)[1]
    assert "Reply per item." in adopt_now
    assert "Guard: tool errors per turn" in adopt_now


def test_an_unattended_report_lists_the_items_and_asks_nothing(tmp_path: Path) -> None:
    report = _report(tmp_path, "unattended")
    assert "Guard: tool errors per turn" in report.split("## Adopt now", 1)[1]
    assert "Reply per item" not in report
