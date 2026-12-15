# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh
"""Contract tests for the away report's external actions: which commands count, and which agents'
transcripts are read."""

from __future__ import annotations

import os
import time
from pathlib import Path

import pytest
from test_away import (
    CLASSIFIER_TEXT,
    MAIN_TRANSCRIPT,
    Away,
    block,
    refreshed,
    tool_result,
    tool_use,
    write_jsonl,
)

import away
import away_report


@pytest.fixture
def ctx(tmp_path: Path) -> Away:
    return Away(tmp_path)


def test_externals_subagent(ctx):
    externals = block(refreshed(ctx), "externals")
    assert "git push origin feat-from-subagent" in externals
    assert "general-purpose" in externals
    assert "gh pr create" in externals
    assert "before-the-absence" not in externals, (
        "records before the absence started are not listed"
    )
    assert "ls -la" not in externals


def test_externals_mcp(ctx):
    externals = block(refreshed(ctx), "externals")
    assert "mcp__tracker__create_issue" in externals
    assert "README.md" not in externals, "a read-only tool is not an external action"


def test_externals_and_denials_from_workflow_agents(ctx):
    target = ctx.install_transcript()
    ctx.start()
    workflow = target.with_suffix("") / "subagents" / "workflows" / "wf_x"
    finished = workflow / "agent-a.jsonl"
    command = {"command": "git push origin from-a-file-finished-earlier"}
    write_jsonl(
        finished, [tool_use("w0", "2099-01-01T00:02:00Z", "wt0", "Bash", command)]
    )
    os.utime(finished, (946684800, 946684800))
    write_jsonl(
        workflow / "agent-b.jsonl",
        [
            tool_use(
                "w1",
                "2099-01-01T00:02:00Z",
                "wt1",
                "Bash",
                {"command": "git push origin feat-from-workflow"},
            ),
            tool_use(
                "w2",
                "2099-01-01T00:02:01Z",
                "wt2",
                "Bash",
                {"command": "gh release create v9"},
            ),
            tool_result(
                "w3",
                "2099-01-01T00:02:02Z",
                "wt2",
                CLASSIFIER_TEXT,
                toolDenialKind="automode-blocked",
                permissionDecision={
                    "decision": "reject",
                    "source": "config",
                    "reasonType": "classifier",
                },
            ),
        ],
    )
    ctx.hook("UserPromptSubmit", "user_prompt_loop")
    assert ctx.cli("refresh").returncode == 0
    text = ctx.report().read_text(encoding="utf-8")
    assert "workflow wf_x agent-b: " in block(text, "externals")
    assert "git push origin feat-from-workflow" in block(text, "externals")
    assert "gh release create v9" in block(text, "refused")
    assert "finished-earlier" not in text, (
        "a Workflow file last written before the absence is not read"
    )
    stamps = [
        line.split()[1]
        for line in block(text, "externals").splitlines()
        if line.startswith("- ")
    ]
    assert stamps == sorted(stamps), "every agent's actions share one time order"


def test_externals_say_they_come_from_known_patterns(ctx):
    write_jsonl(ctx.root / "t.jsonl", [MAIN_TRANSCRIPT[3]])
    ctx.start()
    ctx.hook("UserPromptSubmit", "user_prompt_loop")
    assert ctx.cli("refresh").returncode == 0
    externals = block(ctx.report().read_text(encoding="utf-8"), "externals")
    assert "known command patterns" in externals
    assert externals.rstrip().endswith("\nNone.")


@pytest.mark.parametrize(
    ("command", "external"),
    [
        ("curl -X POST https://example.invalid", True),
        ("curl -sX POST https://example.invalid", True),
        ("curl -sXPOST https://example.invalid", True),
        ("curl -sSd a=1 https://example.invalid", True),
        ("curl -sT build.tgz https://example.invalid", True),
        ("curl -sFfile=@x https://example.invalid", True),
        ("curl -dfoo=1 https://example.invalid", True),
        ("curl -fsSL https://example.invalid", False),
        ("curl -sSf https://example.invalid", False),
        ("gh pr merge 5", True),
        ("gh pr -R o/r merge 5", True),
        ("gh pr --repo=o/r merge 5", True),
        ("gh -R o/r pr merge 5", True),
        ("gh pr \\\n  merge 5", True),
        ("gh workflow run deploy.yml", True),
        ("gh run view 5", False),
        ("gh pr -R o/r view 5", False),
        ("gh pr -R o/r list --search merge", False),
        ("npm publish", True),
        ("npm --workspace pkg publish", True),
        ("npm test", False),
        ("docker push o/r:1", True),
        ("docker buildx build --push -t o/r:1 .", True),
        ("docker buildx build \\\n  --platform linux/amd64 \\\n  --push .", True),
        ("docker build -t o/r:1 .", False),
        ("podman push o/r:1", True),
        ("cargo publish", True),
        ("git -c user.name=t --no-pager push origin x", True),
        ("git --no-pager log", False),
        ("ssh host systemctl restart app", True),
        ("scp build.tgz host:/srv", True),
        ('bash -c "ssh host reboot"', True),
        ("rsync -a dist/ host:/srv", True),
        ('rsync -a dist/ "${HOST}:/srv"', True),
        ("rsync -a dist/ /srv", False),
        ("ssh-keygen -l -f key.pub", False),
        ("ls -la ~/.ssh src", False),
    ],
)
def test_is_external(command, external):
    use = away_report.ToolUse(
        "main", "2099-01-01T00:00:00Z", "t", "Bash", {"command": command}
    )
    assert away_report.is_external(use) is external


@pytest.mark.parametrize(
    "command",
    [
        "gh" + " -gh -a pr" * 400,
        "npm run x " * 1600,
        "docker " * 2000,
        "git" + " --ab" * 40,
        "git" + " -c" * 60,
        "curl -s " * 400,
    ],
)
def test_a_repetitive_command_is_classified_quickly(command):
    use = away_report.ToolUse("main", "", "t", "Bash", {"command": command})
    started = time.process_time()
    assert away_report.is_external(use) is False
    away.describe_tool("Bash", {"command": command})
    assert time.process_time() - started < 5


@pytest.mark.parametrize(
    "command",
    [
        "sshpass -p hunterpw ssh admin@host",
        "sshpass -phunterpw scp a host:/b",
        "docker login -u bob -p hunterpw && docker push o/r:1",
        "docker login --password hunterpw reg && docker push o/r:1",
        "docker login \\\n  -u bob \\\n  -p hunterpw && docker push o/r:1",
        "docker --config /c login -u bob -p hunterpw",
        "sshpass -v -p 'first 'hunterpw ssh admin@host",
        "cargo publish --token hunterpw",
        "cargo publish --token \\\n  hunterpw",
        'cargo publish --token=first"hunterpw"',
        "npm publish --auth-token hunterpw",
        "curl --proxy-user admin:hunterpw -d a=1 https://example.invalid",
        "curl -su 'admin:first hunterpw' -d a=1 https://example.invalid",
        "npm publish --otp=hunterpw",
        "curl -su admin:hunterpw -sd a=1 https://example.invalid",
        "curl -sSu 'admin:hunterpw' -T f https://example.invalid",
    ],
)
def test_a_credential_passed_by_flag_stays_out_of_the_report(command):
    shown = away.describe_tool("Bash", {"command": command})
    assert "hunterpw" not in shown
    assert command.split()[0] in shown
