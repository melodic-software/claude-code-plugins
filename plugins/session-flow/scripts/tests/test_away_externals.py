# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh
"""Contract tests for the away report's external actions: which commands count, and which agents'
transcripts are read."""

from __future__ import annotations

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
    write_jsonl(
        target.with_suffix("") / "subagents" / "workflows" / "wf_x" / "agent-b.jsonl",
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
    ctx.start()
    ctx.hook("UserPromptSubmit", "user_prompt_loop")
    assert ctx.cli("refresh").returncode == 0
    text = ctx.report().read_text(encoding="utf-8")
    assert "workflow wf_x agent-b: " in block(text, "externals")
    assert "git push origin feat-from-workflow" in block(text, "externals")
    assert "gh release create v9" in block(text, "refused")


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
        ("curl -fsSL https://example.invalid", False),
        ("curl -sSf https://example.invalid", False),
        ("gh pr merge 5", True),
        ("gh pr -R o/r merge 5", True),
        ("gh pr --repo=o/r merge 5", True),
        ("gh -R o/r pr merge 5", True),
        ("gh pr -R o/r view 5", False),
        ("gh pr -R o/r list --search merge", False),
        ("npm publish", True),
        ("npm --workspace pkg publish", True),
        ("npm test", False),
        ("docker push o/r:1", True),
        ("docker buildx build --push -t o/r:1 .", True),
        ("docker build -t o/r:1 .", False),
        ("ssh host systemctl restart app", True),
        ("scp build.tgz host:/srv", True),
        ("ssh-keygen -l -f key.pub", False),
        ("ls -la ~/.ssh src", False),
    ],
)
def test_is_external(command, external):
    use = away_report.ToolUse(
        "main", "2099-01-01T00:00:00Z", "t", "Bash", {"command": command}
    )
    assert away_report.is_external(use) is external
