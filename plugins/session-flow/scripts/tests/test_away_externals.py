# test-scope: plugins/session-flow/hooks/run-away-hook.sh plugins/session-flow/lib/python-probe.sh plugins/session-flow/scripts/tests/fixtures/workflow-agent-denied-call.jsonl plugins/session-flow/scripts/tests/test_away.py
"""Contract tests for the away report's external actions: which commands count, and which agents'
transcripts are read."""

from __future__ import annotations

import itertools
import json
import os
import re
import sys
import tempfile
import time
import unittest
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
for _leaked_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE"):
    os.environ.pop(_leaked_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_var

import away  # noqa: E402
import away_report  # noqa: E402
from test_away import (  # noqa: E402
    CLASSIFIER_TEXT,
    MAIN_TRANSCRIPT,
    SESSION,
    Away,
    ToolCall,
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
    "curl -u " + "${" * 4000,
    "curl -u " + "$(" * 4000,
    "curl -u " + "$('" * 2700,
    "gh secret " * 800,
    "curl -u " + "$(" * 2000 + ")" * 2000,
    "curl" + "${ -u x}" * 600,
    "curl" + " -u \\\\;" * 800,
    "curl -u " + "${'" * 1360,
    "curl -u " + '${"' * 1360,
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
    "npm publish --token ${T:-a;{pw}}",
    "npm publish --token ${T:-a {pw}'x}",
    'npm publish --token ${T:-"a}b {pw}"}',
    "npm publish --token ${T:-'a}b;{pw}'}",
    "npm publish --token a\\;{pw}",
    "npm publish --token 'a;{pw}'",
    'ssh h "curl -u u:ab\\\\;{pw}"',
    "gh secret set NAME --body {pw}",
    "gh secret set NAME -b {pw}",
    "gh secret set NAME -b{pw}",
    "gh secret -R o/r set NAME --body {pw}",
    "gh secret --repo o/r set NAME -b {pw}",
    "gh secret -b {pw}" + " -x" * 100 + " set NAME",
    'npm publish --password " my {pw}"',
    'gh secret set K --body "\n-----BEGIN KEY-----\n{pw}\n"',
    'npm publish --token=" a {pw}"',
    'curl -u" alice {pw}" https://example.invalid',
    'npm publish "--password" " my {pw}"',
    "ssh host 'curl -u $(printf %s $(printf alice:) {pw}) https://example.invalid'",
    "ssh host 'curl -u $( (printf alice:); printf {pw}) https://example.invalid'",
    "ssh host 'curl -u $(case x in x) printf alice:{pw};; esac) https://example.invalid'",
    "curl -u ${T:-$(printf %s {a,b} {pw})} https://example.invalid",
    "curl -u 'a b'${T:-\"alice:" + "a" * 210 + '}b {pw}"} https://example.invalid',
    'curl -u "a ${T:-"b c {pw}"}" https://example.invalid',
    'curl \\\n-\\\nu ${T:-"}"$(printf %s {a,b} {pw})} https://example.invalid',
    'ssh host \'curl -u "${T:-"alice:abc {pw}"}" https://example.invalid\'',
    'curl -u ${T:-"}"$(printf %s {a,b} {pw})} https://example.invalid',
    'ssh host "curl -u \\"$(printf %s \\"a b\\" {pw})\\" https://example.invalid"',
    "ssh host 'curl -u ${T:-\"alice:"
    + "a" * 210
    + "}b {pw}\"} https://example.invalid'",
    "curl -u $(printf\nalice:{pw}) https://example.invalid",
    'ssh host \'curl -u "$(printf "%s" "alice:abc {pw}")" https://example.invalid\'',
    'curl -u "`printf "%s" "alice:abc {pw}"`" https://example.invalid',
    "ssh host 'curl -u `printf alice:\\`printf {pw}\\`` https://example.invalid'",
    'ssh host \'curl "--user" "alice:{pw}" https://example.invalid\'',
    "curl '-u' 'alice:{pw}' https://example.invalid",
    'npm publish "--token"={pw}',
    'az keyvault secret set "--secrets" a={pw}',
    "curl -u `printf\nalice:{pw}` -d a=1 https://example.invalid",
    "npm publish --token ${T:-\n{pw}} --tag n",
    "kubectl create -n ns secret generic s --from-literal=p={pw}",
    "oc create --dry-run=client secret generic s --from-literal p={pw}",
    "kubectl create --from-literal=p={pw}" + " -x" * 100 + " secret generic s",
    "ssh host 'curl -u $(printf alice:{pw}) https://example.invalid'",
    "curl -u $(printf '%s' \"a b:{pw}\") -d a=1 https://example.invalid",
    "curl -u `printf alice:{pw}` -d a=1 https://example.invalid",
    "npm publish --token $(cat t | tr -d x{pw}) --tag n",
    "az login -u bob -p {pw}",
    "oc login -u bob -p {pw} https://example.invalid",
    "cf login -u bob -p {pw}",
    "tool --api-key {pw}",
    "tool --access-key {pw}",
    "tool --account-key {pw}",
    "tool --secret-key {pw}",
    "tool --key {pw}",
    "tool --client-secret {pw}",
    "tool --passphrase {pw}",
    "tool --apikey {pw}",
    "tool --authtoken {pw}",
    "tool --api_key {pw}",
    "tool --apiKey {pw}",
    "tool --clientSecret {pw}",
    "az keyvault secret set --vault-name v --name n --value {pw}",
    "aws secretsmanager create-secret --name n --secret-string {pw}",
    "aws ssm put-parameter --name n --type SecureString --value {pw}",
    "kubectl create secret generic s --from-literal=password={pw}",
    "kubectl create secret generic s --from-literal=dsn={pw}",
    "oc create secret generic s --from-literal=a={pw}",
    "az containerapp secret set -n app --secrets name={pw}",
    "az containerapp secret set -n app --secrets a=x b={pw}",
    'aws ssm put-parameter --cli-input-json \'{"Value": "{pw}"}\'',
    "aws configure set aws_secret_access_key {pw}",
    "aws configure set aws_session_token {pw}",
]

READABLE = [
    "curl -XPUT https://example.invalid",
    "curl --cert-type PEM https://example.invalid",
    "docker run -p 8080:80 o/r:1",
    "docker login --password-stdin reg",
    "git push -u origin topic && curl -s https://example.invalid",
    "aws configure set region us-east-1",
    "gh secret list --repo o/r",
    "gh secret set NAME --app actions < f",
    "az keyvault secret show --vault-name v --name n",
    "aws ssm get-parameter --name n",
    "kubectl create secret generic s --type Opaque",
    "tool --keyboard us",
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
            finished,
            [tool_use("s0", "2099-01-01T00:02:00Z", ToolCall("st0", "Bash", command))],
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
        with mock.patch.object(away_report.time, "monotonic", lambda: 1e9):
            scan = away_report.scan_transcripts(
                target, datetime(2000, 1, 1, tzinfo=timezone.utc), 20.0, {}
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

    def test_a_scan_that_used_its_time_still_lists_what_it_read(self) -> None:
        self.ctx.install_transcript()
        self.ctx.start()
        self.ctx.hook("UserPromptSubmit", "user_prompt_loop")
        clock = [0.0]
        push = away_report.ToolUse(
            "main", "t", "t", "Bash", {"command": "git push origin x"}
        )

        def scan(_transcript: Path, _since: Any, deadline: float, _offsets: Any) -> Any:
            clock[0] = deadline + 0.001
            return away_report.Scan([push], [], set(), [], {})

        env = {"CLAUDE_PLUGIN_DATA": str(self.ctx.data), "HOME": str(self.ctx.home)}
        with (
            mock.patch.dict(os.environ, env),
            mock.patch.object(away_report, "scan_transcripts", scan),
            mock.patch.object(away_report.time, "monotonic", lambda: clock[0]),
        ):
            assert away.main(["refresh", "--session", SESSION]) == 0
        externals = block(self.ctx.report().read_text(encoding="utf-8"), "externals")
        assert "git push origin x" in externals and "incomplete" not in externals

    def test_a_scan_offset_ends_at_a_whole_line(self) -> None:
        main = self.ctx.root / "m.jsonl"
        main.write_bytes(b'{"a": 1}\n{"b": 2}\n{"partial')
        assert away_report.start_offsets(main) == {str(main): 18}

    def test_a_scan_starts_where_the_absence_started(self) -> None:
        main = self.ctx.root / "m.jsonl"
        before = {"command": "git push origin before-the-absence"}
        write_jsonl(
            main,
            [
                tool_use(
                    f"p{n}", "2099-01-01T00:00:00Z", ToolCall(f"tp{n}", "Bash", before)
                )
                for n in range(400)
            ],
        )
        offsets = away_report.start_offsets(main)
        during = tool_use(
            "d0",
            "2099-01-01T00:02:00Z",
            ToolCall("td0", "Bash", {"command": "git push origin during"}),
        )
        with main.open("a", encoding="utf-8") as handle:
            handle.write(json.dumps(during) + "\n")
        since = datetime(2099, 1, 1, 0, 1, tzinfo=timezone.utc)
        for start, read in (({}, False), (offsets, True)):
            with self.subTest(start=bool(start)):
                clock = mock.Mock(side_effect=itertools.count())
                with mock.patch.object(away_report.time, "monotonic", clock):
                    scan = away_report.scan_transcripts(main, since, 50.0, start)
                assert any("during" in str(use.input) for use in scan.uses) is read
                assert (scan.unread == []) is read
        ticks = itertools.count()
        with mock.patch.object(away_report.time, "monotonic", lambda: next(ticks)):
            cut = away_report.scan_transcripts(main, since, 50.0, {})
        assert 0 < cut.offsets[str(main)] < offsets[str(main)]

    def test_classification_stops_at_the_deadline(self) -> None:
        hostile = "curl \\\n" * 600
        uses = [
            away_report.ToolUse(
                f"agent {n % 3}",
                f"2099-01-01T00:02:{n:02d}Z",
                "t",
                "Bash",
                {"command": hostile},
            )
            for n in range(50)
        ]
        ticks = itertools.count()
        with mock.patch.object(away_report.time, "monotonic", lambda: next(ticks)):
            lines, unchecked = away_report.external_lines(uses, 10.0)
        assert len(lines) < 50 and set(unchecked) == {"agent 0", "agent 1", "agent 2"}
        push = {"command": "git push origin x"}
        many = [
            away_report.ToolUse("main", f"t{n:03d}", "t", "Bash", push)
            for n in range(9)
        ]
        described = mock.Mock(return_value="git push origin x")
        with (
            mock.patch.object(away_report, "FILES_LIMIT", 3),
            mock.patch.object(away, "describe_tool", described),
        ):
            lines, unchecked = away_report.external_lines(many, float("inf"))
        assert described.call_count == 3 and lines[-1] == "- … and 6 more"
        assert unchecked == []

    def test_a_tail_only_match_shows_the_tail(self) -> None:
        heredoc = "cat > notes.md <<'EOF'\n" + "x\n" * 2500 + "EOF\n"
        for command, shown, hidden in (
            (heredoc + "git push origin topic", "git push origin topic", None),
            (
                heredoc
                + "curl -u "
                + "alice"
                + ":"
                + "zqzq"
                + " -X POST https://e.invalid",
                "-X POST",
                "zqzq",
            ),
        ):
            with self.subTest(shown):
                use = away_report.ToolUse(
                    "main", "t", "t", "Bash", {"command": command}
                )
                lines, _ = away_report.external_lines([use], float("inf"))
                assert len(lines) == 1 and ": …" in lines[0] and shown in lines[0]
                assert hidden is None or hidden not in lines[0]

    def test_a_value_cut_by_the_tail_is_not_shown(self) -> None:
        for command in (
            "y " * 2030
            + " echo --token `printf a zqzq "
            + "b" * 5000
            + " c`"
            + " " * 4200
            + "&& git push origin topic",
            "y " * 2030
            + " echo --token ${T:-a zqzq "
            + "b" * 5000
            + " c}"
            + " " * 4200
            + "&& git push origin topic",
            "x" * 5000
            + " npm publish --t"
            + ("oken a\\ zqzq" + " " * 4096)[
                : away.COMMAND_READ_LIMIT - len(" && git push origin topic")
            ]
            + " && git push origin topic",
            "x" * 5000
            + " npm publish --token $(c"
            + ("at t | tr -d xzqzq) --tag n" + " " * 4096)[
                : away.COMMAND_READ_LIMIT - len(" && git push origin topic")
            ]
            + " && git push origin topic",
            "x" * 5000
            + " npm publish --t"
            + ("oken $(printf a zqzq)" + " " * 4096)[
                : away.COMMAND_READ_LIMIT - len(" && git push origin topic")
            ]
            + " && git push origin topic",
            "y " * 2030
            + " echo --token $(printf a zqzq "
            + "b" * 5000
            + " c)"
            + " " * 4200
            + "&& git push origin topic",
            "echo start\n"
            + "x\n" * 2500
            + "docker login -u u -p"
            + " " * 4100
            + "\\\n  zqzq && docker push x",
            "x" * 5000
            + " npm publish --t"
            + ("oken zqzq" + " " * 4096)[
                : away.COMMAND_READ_LIMIT - len(" && git push origin topic")
            ]
            + " && git push origin topic",
            "x" * 5000
            + " docker login -"
            + ("p zqzq" + " " * 4096)[
                : away.COMMAND_READ_LIMIT - len(" && docker push x")
            ]
            + " && docker push x",
            "curl -u " + "zq" * 4600 + " && git push origin topic",
            "echo start\n"
            + "x\n" * 2500
            + "npm publish --token 'abc zqzq'"
            + " " * 4060
            + " && git push origin topic",
            "\x1e"
            + "x" * 4100
            + " docker login -p"
            + " " * 4200
            + "zqzq && docker push x",
            "docker login -u b -p" + " " * 4200 + "zqzq && docker push x",
            "echo start\ndocker login -p" + " " * 4200 + "zqzq\ngit push origin topic",
            "echo start\n"
            + "x\n" * 2500
            + "curl https://example.invalid "
            + " " * 200
            + "-u alice:zqzq"
            + " " * 3940
            + " && git push origin topic",
            "echo start\n"
            + "x\n" * 2500
            + "npm publish --token '"
            + "a" * 1000
            + "\nzqzq"
            + " " * 4050
            + "' && git push origin topic",
            "x" * 8200
            + ' curl -u "a: '
            + "w " * 20
            + '\nzqzq" && git push origin topic',
        ):
            with self.subTest(command[:20]):
                use = away_report.ToolUse(
                    "main", "t", "t", "Bash", {"command": command}
                )
                lines, _ = away_report.external_lines([use], float("inf"))
                assert len(lines) == 1 and "zq" not in lines[0]
                action = re.split(r"&& |\n", command)[-1]
                assert action in lines[0] or "b" * 5000 in command

    def test_a_long_command_is_described_in_time(self) -> None:
        for command in (
            "kubectl create " * 540,
            "kubectl create " * 600,
            "gh secret " * 810,
            "gh secret " * 900,
            "curl -u " + "${" * 5000,
            "curl -u " + "`" * 9000,
            "curl -u " + "`a\\" * 3000,
            "curl -u " + '"a' * 4000,
            "curl" + " -u ${" * 1300,
            "curl" + " -u a$" * 1300,
            "curl -u " + "$(a" * 3000 + ")" * 3000,
            "curl -u \\ " * 1500,
        ):
            with self.subTest(command[:20]):
                started = time.process_time()
                away.describe_tail(command)
                assert time.process_time() - started < 5

    def test_a_start_shown_alone_hides_every_tools_flags(self) -> None:
        command = (
            "gh secret -b zqzq && mkdir -p ${D}"
            + " " * 4200
            + "set NAME "
            + "y " * 2500
            + "&& git push origin topic"
        )
        assert "set" not in command[: away.COMMAND_READ_LIMIT]
        use = away_report.ToolUse("main", "t", "t", "Bash", {"command": command})
        lines, _ = away_report.external_lines([use], float("inf"))
        assert len(lines) == 1 and "zq" not in lines[0]
        assert "gh secret <redacted:flag-credential>" in lines[0]

    def test_a_word_cut_at_the_end_of_the_read_start_is_not_shown(self) -> None:
        command = (
            "echo " + "y " * 2044 + "zqzq" + " " * 4200 + "&& git push origin topic"
        )
        assert command.index("zqzq") + 3 == away.COMMAND_READ_LIMIT
        use = away_report.ToolUse("main", "t", "t", "Bash", {"command": command})
        lines, _ = away_report.external_lines([use], float("inf"))
        assert len(lines) == 1 and "git push origin topic" in lines[0]
        assert "zq" not in lines[0]

    def test_a_url_login_cut_by_the_read_is_not_shown(self) -> None:
        for login in (
            "alice:",
            "",
            "alice:ab/",
            "alice:p@ss",
            "alice:pw@ok.invalid/ https://bob:",
        ):
            with self.subTest(login=login):
                command = f"curl -X POST https://{login}" + "zq" * 2200 + "@x.invalid/"
                shown = away.describe_tool("Bash", {"command": command})
                assert "zq" not in shown
                labels = shown.count("<redacted:url-credential>")
                assert labels == 1 + login.count(" ")

    def test_a_cut_command_hides_every_tools_flags(self) -> None:
        command = "ssh host 'gh secret -b zqzq" + " " * 4200 + "set NAME'"
        assert away.COMMAND_READ_LIMIT < len(command) <= 2 * away.COMMAND_READ_LIMIT
        assert "zq" not in away.describe_tool("Bash", {"command": command})
        use = away_report.ToolUse("main", "t", "t", "Bash", {"command": command})
        lines, _ = away_report.external_lines([use], float("inf"))
        assert len(lines) == 1 and "zq" not in lines[0]

    def test_a_url_login_cut_after_a_continued_line_is_not_shown(self) -> None:
        start = "curl -X POST https://alice:"
        start += "zq" * ((away.COMMAND_READ_LIMIT - len(start) - 2) // 2)
        start += "z" * (away.COMMAND_READ_LIMIT - len(start) - 2) + "\\\n"
        assert len(start) == away.COMMAND_READ_LIMIT
        command = start + "x" * 3000 + "@x.invalid/"
        assert "zq" not in away.describe_tool("Bash", {"command": command})

    def test_a_url_login_spanning_a_continued_line_and_cut_is_not_shown(self) -> None:
        for prefix in (
            "https://alice:\\\nzqzq",
            "https://\\\nalice:zqzq",
            "ht\\\ntps://alice:zqzq",
            "https://alice:zq\\\nzq",
        ):
            with self.subTest(prefix=prefix):
                command = f"curl -X POST {prefix}" + "x" * 5000 + "@example.invalid/"
                shown = away.describe_tool("Bash", {"command": command})
                assert "zq" not in shown
                assert "<redacted:url-credential>" in shown

    def test_an_escaped_quoted_value_over_lines_is_not_shown(self) -> None:
        for command in (
            'ssh host "curl -u \\"alice:abc\nzqzq\\" https://example.invalid"',
            "ssh host 'curl -u \\'alice:abc\nzqzq\\' https://example.invalid'",
        ):
            with self.subTest(command=command[:20]):
                use = away_report.ToolUse(
                    "main", "t", "t", "Bash", {"command": command}
                )
                lines, _ = away_report.external_lines([use], float("inf"))
                assert len(lines) == 1 and "zq" not in lines[0]

    def test_a_quoted_value_cut_by_the_read_is_not_shown(self) -> None:
        for start, close in (
            ("curl -X POST https://example.invalid -u $'abc\\' zqzq", "'"),
            ('curl -X POST https://example.invalid -u "abc zqzq', '"'),
        ):
            pad = "x" * (away.COMMAND_READ_LIMIT - len(start) - 1)
            for value in (start, start + pad + "\\"):
                with self.subTest(close=close, cut_on_backslash=value != start):
                    command = value + " " * 5000 + close
                    use = away_report.ToolUse(
                        "main", "t", "t", "Bash", {"command": command}
                    )
                    lines, _ = away_report.external_lines([use], float("inf"))
                    assert len(lines) == 1 and "zq" not in lines[0]

    def test_an_action_across_both_ends_of_a_command_both_hold_is_listed(self) -> None:
        command = "curl https://example.invalid -H '" + "x" * 4500 + "' -X POST"
        assert away.COMMAND_READ_LIMIT < len(command) <= 2 * away.COMMAND_READ_LIMIT
        use = away_report.ToolUse("main", "t", "t", "Bash", {"command": command})
        assert away_report.is_external(use)

    def test_a_command_longer_than_both_ends_is_flagged(self) -> None:
        middle = (
            "echo start\n" + "x\n" * 2500 + "git push origin hidden\n" + "y\n" * 2500
        )
        use = away_report.ToolUse("main", "t", "t", "Bash", {"command": middle})
        lines, _ = away_report.external_lines([use], float("inf"))
        assert len(lines) == 1
        assert lines[0].endswith("(long command; only its start and end were read)")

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

    def test_an_az_secret_is_hidden_up_to_the_next_command(self) -> None:
        for command, shown in (
            (
                "az keyvault secret set --name n --value zqzq b && git push origin main",
                "az keyvault secret set --name n --value <redacted:flag-credential>"
                " b && git push origin main",
            ),
            (
                "az containerapp secret set --secrets a=x b=zqzq && git push origin main",
                "az containerapp secret set --secrets <redacted:flag-credential>"
                " && git push origin main",
            ),
            (
                "az containerapp secret set --secrets a=x b=zqzq; git push origin main",
                "az containerapp secret set --secrets <redacted:flag-credential>"
                "; git push origin main",
            ),
            (
                "az containerapp secret set --secrets a=zqzq|tee f && git push origin main",
                "az containerapp secret set --secrets <redacted:flag-credential>"
                "|tee f && git push origin main",
            ),
            (
                "az containerapp secret set --secrets a=zqzq\ngit push origin main",
                "az containerapp secret set --secrets <redacted:flag-credential>"
                " git push origin main",
            ),
            (
                "az containerapp secret set --secrets a=zqzq --yes",
                "az containerapp secret set --secrets <redacted:flag-credential> --yes",
            ),
        ):
            with self.subTest(command):
                assert away.describe_tool("Bash", {"command": command}) == shown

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
            "curl -u " + "alice" + ":" + "zqzq" + " " * 8192 + "tail",
            "npm publish --token '" + "zqzq" * 1100 + "'",
        ):
            with self.subTest(command[:18]):
                shown = away.describe_tool("Bash", {"command": command})
                assert "zqzq" not in shown and "tail" not in shown
                assert "withheld" in shown
