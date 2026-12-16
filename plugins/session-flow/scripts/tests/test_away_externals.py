# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh plugins/session-flow/scripts/tests/fixtures/workflow-agent-denied-call.jsonl
"""Contract tests for the away report's external actions: which commands count, and which agents'
transcripts are read."""

from __future__ import annotations

import itertools
import json
import os
import sys
import tempfile
import time
import unittest
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import away  # noqa: E402
import away_report  # noqa: E402
from test_away import (  # noqa: E402
    CLASSIFIER_TEXT,
    MAIN_TRANSCRIPT,
    SESSION,
    Away,
    block,
    refreshed,
    tool_use,
    write_jsonl,
)

EXTERNAL = [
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
]

REPETITIVE = [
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
    "curl" + ' -u \\"a' * 6000,
    "curl" + " -u \\'a" * 6000,
    'curl -u \\"' + " -u a" * 6000,
]

HIDDEN = [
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
    "curl --oauth2-bearer {pw} https://example.invalid",
    "curl --key k.pem --pass {pw} https://example.invalid",
    "curl --cert c.pem:{pw} https://example.invalid",
    "curl -sE c.pem:{pw} https://example.invalid",
    "curl --proxy-cert c.pem:x --proxy-pass {pw} https://example.invalid",
    "sshpass -vp {pw} ssh host",
    "helm registry login -u bob -p {pw} r.io",
    "sshpass -p $$'x\\'' {pw}' ssh host",
    'ssh host "curl -u \\"alice:abc {pw}\\" https://example.invalid"',
    'ssh host "curl -u alice:\\"abc {pw}\\" https://example.invalid"',
    "ssh host \"curl -u \\'alice:abc {pw}\\' https://example.invalid\"",
    'ssh host "curl -u \\"alice:abc {pw}" https://example.invalid',
    "curl --tlspassword {pw} https://example.invalid",
    "curl --proxy-tlspassword {pw} https://example.invalid",
    "sshpass -vvvvp {pw} ssh host",
]

READABLE = [
    "curl -XPUT https://example.invalid",
    "curl --cert-type PEM https://example.invalid",
    "docker run -p 8080:80 o/r:1",
    "docker login --password-stdin reg",
    "git push -u origin topic && curl -s https://example.invalid",
]


def workflow_call(uid: str, time: str, command: str) -> list[dict[str, Any]]:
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


class ReportTests(unittest.TestCase):
    """What a refreshed report lists, from a session's own files."""

    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.ctx = Away(Path(folder.name))

    def test_externals_subagent(self) -> None:
        externals = block(refreshed(self.ctx), "externals")
        assert "git push origin feat-from-subagent" in externals
        assert "general-purpose" in externals
        assert "gh pr create" in externals
        assert "before-the-absence" not in externals, (
            "records before the absence started are not listed"
        )
        assert "ls -la" not in externals

    def test_a_subagent_file_finished_before_the_absence_is_not_read(self) -> None:
        target = self.ctx.install_transcript()
        self.ctx.start()
        command = {"command": "git push origin from-a-file-finished-earlier"}
        finished = target.with_suffix("") / "subagents" / "agent-old.jsonl"
        write_jsonl(
            finished, [tool_use("s0", "2099-01-01T00:02:00Z", "st0", "Bash", command)]
        )
        self.ctx.hook("UserPromptSubmit", "user_prompt_loop")
        assert self.ctx.cli("refresh").returncode == 0
        assert "finished-earlier" in self.ctx.report().read_text(encoding="utf-8")
        os.utime(finished, (946684800, 946684800))
        assert self.ctx.cli("refresh").returncode == 0
        assert "finished-earlier" not in self.ctx.report().read_text(encoding="utf-8")

    def test_externals_mcp(self) -> None:
        externals = block(refreshed(self.ctx), "externals")
        assert "mcp__tracker__create_issue" in externals
        assert "README.md" not in externals, (
            "a read-only tool is not an external action"
        )

    def test_externals_and_denials_from_workflow_agents(self) -> None:
        target = self.ctx.install_transcript()
        self.ctx.start()
        workflow = target.with_suffix("") / "subagents" / "workflows" / "wf_x"
        finished = workflow / "agent-a.jsonl"
        write_jsonl(
            finished,
            workflow_call(
                "w0", "00:02:00", "git push origin from-a-file-finished-earlier"
            ),
        )
        os.utime(finished, (946684800, 946684800))
        write_jsonl(
            workflow / "agent-b.jsonl",
            [
                workflow_call("w1", "00:02:00", "git push origin feat-from-workflow")[
                    0
                ],
                *workflow_call("w2", "00:02:01", "gh release create v9"),
            ],
        )
        self.ctx.hook("UserPromptSubmit", "user_prompt_loop")
        assert self.ctx.cli("refresh").returncode == 0
        text = self.ctx.report().read_text(encoding="utf-8")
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

    def test_a_scan_past_its_budget_names_what_it_did_not_read(self) -> None:
        target = self.ctx.install_transcript()
        self.ctx.start()
        self.ctx.hook("UserPromptSubmit", "user_prompt_loop")
        ticks = itertools.chain([0.0], itertools.repeat(1e9))
        with mock.patch.object(away_report.time, "monotonic", lambda: next(ticks)):
            scan = away_report.scan_transcripts(
                target, datetime(2000, 1, 1, tzinfo=timezone.utc), 20.0
            )
        assert scan.uses == []
        assert scan.unread[0] == "main" and "subagent" in scan.unread[1]
        env = {"CLAUDE_PLUGIN_DATA": str(self.ctx.data), "HOME": str(self.ctx.home)}
        with (
            mock.patch.dict(os.environ, env),
            mock.patch.object(away_report, "scan_transcripts", return_value=scan),
        ):
            assert away.main(["refresh", "--session", SESSION]) == 0
        text = self.ctx.report().read_text(encoding="utf-8")
        stopped = "incomplete. Not read to the end: main; subagent"
        for name in ("externals", "refused"):
            assert stopped in block(text, name)

    def test_the_stop_digest_ignores_what_the_hook_writes(self) -> None:
        self.ctx.start()
        report = self.ctx.report()
        tasks = self.ctx.root / "tasks.md"
        tasks.write_text("intro\n- [ ] a\n", encoding="utf-8")
        before = away_report.digest(str(report), str(tasks))
        text = report.read_text(encoding="utf-8")
        listed = away_report.render_block("externals", ["- 00:01 main: git push"])
        report.write_text(away_report.replace_block(text, "externals", listed))
        assert away_report.digest(str(report), str(tasks)) == before
        report.write_text(text.replace("## Done", "## Done\n\n- one item"))
        assert away_report.digest(str(report), str(tasks)) != before
        tasks.write_text("intro, edited\n- [ ] a\n", encoding="utf-8")
        assert away_report.digest(str(report), str(tasks)) != before

    def test_the_transcript_budget_leaves_room_in_the_stop_hook(self) -> None:
        waits = away.LOCK_WAIT_SECONDS + 2 * away.GIT_TIMEOUT_SECONDS
        assert away.TRANSCRIPT_BUDGET_SECONDS + waits < 60

    def test_externals_say_they_come_from_known_patterns(self) -> None:
        write_jsonl(self.ctx.root / "t.jsonl", [MAIN_TRANSCRIPT[3]])
        self.ctx.start()
        self.ctx.hook("UserPromptSubmit", "user_prompt_loop")
        assert self.ctx.cli("refresh").returncode == 0
        externals = block(self.ctx.report().read_text(encoding="utf-8"), "externals")
        assert "known command patterns" in externals
        assert externals.rstrip().endswith("\nNone.")


class CommandTests(unittest.TestCase):
    """Which commands count as external actions, and what is hidden in them."""

    def test_is_external(self) -> None:
        for command, external in EXTERNAL:
            with self.subTest(command):
                use = away_report.ToolUse(
                    "main", "2099-01-01T00:00:00Z", "t", "Bash", {"command": command}
                )
                assert away_report.is_external(use) is external

    def test_a_repetitive_command_is_classified_quickly(self) -> None:
        for command in REPETITIVE:
            with self.subTest(command):
                use = away_report.ToolUse("main", "", "t", "Bash", {"command": command})
                started = time.process_time()
                assert away_report.is_external(use) is False
                away.describe_tool("Bash", {"command": command})
                assert time.process_time() - started < 5

    def test_a_credential_passed_by_flag_stays_out_of_the_report(self) -> None:
        for command in HIDDEN:
            with self.subTest(command):
                filler = "zqzq"
                shown = away.describe_tool(
                    "Bash", {"command": command.replace("{pw}", filler)}
                )
                assert filler not in shown
                assert command.split()[0] in shown
                assert "redacted" in shown

    def test_a_flag_that_carries_no_credential_stays_readable(self) -> None:
        for command in READABLE:
            with self.subTest(command):
                assert away.describe_tool("Bash", {"command": command}) == command

    def test_a_short_flag_after_a_named_tool_is_hidden_even_when_harmless(self) -> None:
        command = "curl -s https://example.invalid && git push -u origin topic"
        shown = away.describe_tool("Bash", {"command": command})
        assert shown == command.replace("origin", "<redacted:flag-credential>")

    def test_a_long_hostile_command_is_read_quickly(self) -> None:
        command = "curl \\\n" * 9400
        assert len(command) > 64 * 1024
        use = away_report.ToolUse("main", "", "t", "Bash", {"command": command})
        started = time.process_time()
        away_report.is_external(use)
        away.describe_tool("Bash", {"command": command})
        assert time.process_time() - started < 1

    def test_an_action_at_the_end_of_a_long_command_is_listed(self) -> None:
        command = (
            "cat > notes.md <<'EOF'\n" + "x\n" * 2500 + "EOF\ngit push origin topic"
        )
        use = away_report.ToolUse("main", "", "t", "Bash", {"command": command})
        assert away_report.is_external(use) is True

    def test_text_past_the_read_limit_is_withheld(self) -> None:
        for command in (
            "echo" + " " * 8192 + "zqzq",
            "curl -u alice:zqzq" + " " * 8192 + "tail",
        ):
            with self.subTest(command[:18]):
                shown = away.describe_tool("Bash", {"command": command})
                assert "zqzq" not in shown and "tail" not in shown
                assert "withheld" in shown
