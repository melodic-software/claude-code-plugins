# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh plugins/session-flow/scripts/tests/fixtures/workflow-agent-denied-call.jsonl
"""Contract tests for the away report's external actions: which commands count, and which agents'
transcripts are read."""

from __future__ import annotations

import json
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


def test_a_subagent_file_finished_before_the_absence_is_not_read(ctx):
    target = ctx.install_transcript()
    ctx.start()
    command = {"command": "git push origin from-a-file-finished-earlier"}
    finished = target.with_suffix("") / "subagents" / "agent-old.jsonl"
    write_jsonl(
        finished, [tool_use("s0", "2099-01-01T00:02:00Z", "st0", "Bash", command)]
    )
    ctx.hook("UserPromptSubmit", "user_prompt_loop")
    assert ctx.cli("refresh").returncode == 0
    assert "finished-earlier" in ctx.report().read_text(encoding="utf-8")
    os.utime(finished, (946684800, 946684800))
    assert ctx.cli("refresh").returncode == 0
    assert "finished-earlier" not in ctx.report().read_text(encoding="utf-8")


def test_externals_mcp(ctx):
    externals = block(refreshed(ctx), "externals")
    assert "mcp__tracker__create_issue" in externals
    assert "README.md" not in externals, "a read-only tool is not an external action"


def workflow_call(uid: str, time: str, command: str) -> list[dict]:
    """A Bash call and its denial, from a real Workflow agent's transcript: the
    fixture keeps Claude Code's fields and has its values replaced."""
    text = (
        Path(__file__).parent / "fixtures" / "workflow-agent-denied-call.jsonl"
    ).read_text(encoding="utf-8")
    for name, value in {
        "uuid": uid,
        "tool_use_id": f"t-{uid}",
        "timestamp": f"2099-01-01T{time}Z",
        "command": command,
        "content": CLASSIFIER_TEXT,
    }.items():
        text = text.replace(f"<{name}>", json.dumps(value)[1:-1])
    return [json.loads(line) for line in text.splitlines()]


def test_externals_and_denials_from_workflow_agents(ctx):
    target = ctx.install_transcript()
    ctx.start()
    workflow = target.with_suffix("") / "subagents" / "workflows" / "wf_x"
    finished = workflow / "agent-a.jsonl"
    write_jsonl(
        finished,
        workflow_call("w0", "00:02:00", "git push origin from-a-file-finished-earlier"),
    )
    os.utime(finished, (946684800, 946684800))
    write_jsonl(
        workflow / "agent-b.jsonl",
        [
            workflow_call("w1", "00:02:00", "git push origin feat-from-workflow")[0],
            *workflow_call("w2", "00:02:01", "gh release create v9"),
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
        ("# a note \\\nssh host reboot", True),
        ("# a note\\\nssh host reboot", True),
        ("# a note\\\ndocker buildx build \\\n  --push .", True),
        ("ls # a note\\\ndocker buildx build \\\n  --push .", True),
        ('docker buildx build --label "a #1" \\\n  -t o/r:1 \\\n  --push .', True),
        ("echo a\\\\\nssh host reboot", True),
        ("gh pr mer\\\nge 5", True),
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
        "rsync " * 2600,
        "docker login " * 1200,
        "sshpass -p ' " * 2600,
        'sshpass -p "\\" ' * 2600,
        "curl -u 'a" + " curl \\" * 400,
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
        "sshpass -p {pw} ssh admin@host",
        "sshpass -p{pw} scp a host:/b",
        "docker login -u bob -p {pw} && docker push o/r:1",
        "docker login --password {pw} reg && docker push o/r:1",
        "docker login \\\n  -u bob \\\n  -p {pw} && docker push o/r:1",
        "docker --config /c login -u bob -p {pw}",
        "sshpass -v -p 'first '{pw} ssh admin@host",
        "sshpass -p $'first\\' {pw}' ssh admin@host",
        "cargo publish --token a$'first\\' {pw}'",
        "cargo publish --token {pw}",
        "cargo publish --token \\\n  {pw}",
        'cargo publish --token=first"{pw}"',
        "npm publish --auth-token {pw}",
        "curl --proxy-user admin:{pw} -d a=1 https://example.invalid",
        "curl -su 'admin:first {pw}' -d a=1 https://example.invalid",
        "npm publish --otp={pw}",
        "curl -su admin:{pw} -sd a=1 https://example.invalid",
        "curl -sSu 'admin:{pw}' -T f https://example.invalid",
        "curl -U admin:{pw} -d a=1 https://example.invalid",
        "curl -u a:b --proxy-user c:{pw} -d a=1 https://example.invalid",
        "curl -u a:b -U c:{pw} -d a=1 https://example.invalid",
        "curl 'https://example.invalid/?a=1&b=2' -su admin:{pw} -d a=1",
        "npm publish --otp first\\\n{pw}",
        "npm publish --to\\\nken {pw}",
        "true; cu\\\nrl -s\\\nu admin:{pw} -d a=1 https://example.invalid",
        "docker exec app curl -su admin:{pw} -d a=1 https://example.invalid",
        "docker run --rm img sshpass -p {pw} ssh host",
        "sshpass -p one ssh host curl -su admin:{pw} https://example.invalid",
        'echo "docker login" && docker login -u bob -p "{pw}" reg',
        'echo "using curl" && sshpass -p {pw} ssh "host"',
        "curl -d $'it\\'s' -su admin:{pw} https://example.invalid",
        "# a note\\\nsshpass -p {pw} ssh host",
        "ls # a note\\\nsshpass -p {pw} ssh host",
        'echo "docker login" && docker login -u bob -p "{pw};x" reg',
        "bash -c 'docker login -u a -p x' && docker login -u b -p 'my {pw}'",
        "bash -c 'curl https://x -u a:b' && docker login -u 'bob' -p {pw}",
        "ssh h 'curl x -u a:b' && sshpass -p 'my {pw}' ssh h",
        "curl -s h; foo -u\ndocker login -p {pw} r.io",
        'docker -H "x #1" \\\n  login -u bob -p {pw}',
        'cargo publish --config "a #1" --token \\\n{pw}',
        'curl -d "fix #12" -su \\\nadmin:{pw} https://example.invalid',
    ],
)
def test_a_credential_passed_by_flag_stays_out_of_the_report(command):
    filler = "zqzq"
    shown = away.describe_tool("Bash", {"command": command.replace("{pw}", filler)})
    assert filler not in shown
    assert command.split()[0] in shown
    assert "redacted" in shown


@pytest.mark.parametrize(
    "command",
    [
        "curl -XPUT https://example.invalid",
        "docker run -p 8080:80 o/r:1",
        "docker login --password-stdin reg",
        "git push -u origin topic && curl -s https://example.invalid",
    ],
)
def test_a_flag_that_carries_no_credential_stays_readable(command):
    assert away.describe_tool("Bash", {"command": command}) == command


def test_a_short_flag_after_a_named_tool_is_hidden_even_when_harmless():
    command = "curl -s https://example.invalid && git push -u origin topic"
    shown = away.describe_tool("Bash", {"command": command})
    assert shown == command.replace("origin", "<redacted:flag-credential>")
