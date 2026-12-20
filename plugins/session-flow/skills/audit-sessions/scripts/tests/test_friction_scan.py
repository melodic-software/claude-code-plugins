# test-scope: plugins/session-flow/.claude-plugin/plugin.json
"""Unit tests for the friction parsing: transcript_reader's permission helpers and friction_scan's shapes.

Records are synthetic, written from the transcript shapes the reader documents, except two captured
fixtures replayed with ids and paths replaced: the observer refusal (Claude Code 2.1.332,
`fixtures/friction/observer-denial.jsonl`), and three `user-rejected` denials (2.1.319 to 2.1.330,
`fixtures/friction/user-rejected-kinds.jsonl`): a headless no-rule-match refusal, a headless hook
refusal, and a person declining at a prompt. The end-to-end path
(collect.py writing a record's `friction` block) is covered by the audit-friction suite.
"""

from __future__ import annotations

import json
import time
from typing import Any, cast

import friction_scan
import pytest
import redact
import session_record
import transcript_reader
from conftest import FIXTURES, PLUGIN_ROOT


def denial_record(
    text: str,
    *,
    kind: str | None,
    decision: dict[str, object] | None,
    use_id: str = "toolu_1",
) -> dict[str, object]:
    record: dict[str, object] = {
        "type": "user",
        "toolUseResult": text,
        "message": {
            "role": "user",
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": use_id,
                    "is_error": True,
                    "content": text,
                }
            ],
        },
    }
    if kind is not None:
        record["toolDenialKind"] = kind
    if decision is not None:
        record["permissionDecision"] = decision
    return record


def denied_event(record: dict[str, object]) -> dict[str, object]:
    event = transcript_reader.permission_event(record)
    assert event is not None
    return event


CLASSIFIER_TEXT = (
    "Error: Permission for this action was denied by the Claude Code auto mode classifier. "
    "Reason: [Git Destructive]. If you have other tasks that don't depend on this action, continue."
)


def test_classifier_denial_keeps_the_bracketed_category():
    record = denial_record(
        CLASSIFIER_TEXT,
        kind="automode-blocked",
        decision={"decision": "reject", "source": "config", "reasonType": "classifier"},
    )
    event = transcript_reader.permission_event(record)
    assert event == {
        "tool_use_id": "toolu_1",
        "outcome": "denied",
        "source": "config",
        "reason_type": "classifier",
        "denial_kind": "automode-blocked",
        "cause": "classifier",
        "reason": "Git Destructive",
        "hook": None,
    }


def test_classifier_denial_without_a_category_reads_unexplained():
    text = (
        "Error: Permission for this action was denied by the Claude Code auto mode classifier. "
        "Reason: The server-side auto mode classifier judged this action dangerous (it gave no explanation)."
    )
    event = denied_event(denial_record(text, kind="automode-blocked", decision=None))
    assert (event["cause"], event["reason"]) == ("classifier", "unexplained")


def test_hook_denial_names_the_plugin_and_drops_the_command_line():
    text = (
        "Error: PreToolUse:Bash hook error: [node /opt/hooks/run.mjs guard-a guard-b]: BLOCKED: file write through "
        "the shell. Use the Write tool.\n\nThis hook comes from the shellguard@example-market plugin."
    )
    record = denial_record(
        text,
        kind="permission-rule",
        decision={"decision": "reject", "source": "hook", "reasonType": "hook"},
    )
    event = denied_event(record)
    assert (event["cause"], event["hook"], event["reason"]) == (
        "hook",
        "shellguard",
        "BLOCKED: file write through the shell. Use the Write tool.",
    )


def test_hook_denial_without_a_plugin_line_takes_the_leading_label():
    text = "Error: PreToolUse:Bash hook error: disk-tidy: denied: the command contains an '&'."
    record = denial_record(
        text,
        kind="permission-rule",
        decision={"decision": "reject", "source": "hook", "reasonType": "hook"},
    )
    event = denied_event(record)
    assert (event["hook"], event["reason"]) == (
        "disk-tidy",
        "disk-tidy: denied: the command contains an '&'.",
    )


def test_hook_denial_with_no_label_is_unattributed():
    text = "Error: PreToolUse:Bash hook error: Blocked: the command sets an arming variable."
    record = denial_record(
        text,
        kind="permission-rule",
        decision={"decision": "reject", "source": "hook", "reasonType": "hook"},
    )
    assert denied_event(record)["hook"] == "unattributed"


def test_rule_denial_reports_its_reason_type():
    text = (
        "Error: Permission to use Bash with command git branch -D old has been denied."
    )
    record = denial_record(
        text,
        kind="permission-rule",
        decision={"decision": "reject", "source": "config", "reasonType": "rule"},
    )
    event = denied_event(record)
    assert (event["cause"], event["reason"], event["hook"]) == ("rule", "rule", None)


def test_user_rejection_is_its_own_cause():
    record = denial_record(
        "User rejected tool use", kind="user-rejected", decision=None
    )
    assert denied_event(record)["cause"] == "user-rejected"


@pytest.mark.parametrize(
    "decision",
    [None, {"decision": "reject", "source": "config", "reasonType": "rule"}],
)
def test_a_cancelled_call_is_its_own_cause(
    decision: dict[str, str] | None,
) -> None:
    record = denial_record(
        "User rejected tool use", kind="cancelled", decision=decision
    )
    event = denied_event(record)
    assert (event["outcome"], event["cause"], event["reason"], event["hook"]) == (
        "denied",
        "cancelled",
        None,
        None,
    )


def test_only_the_persons_own_rejection_counts_as_user_rejected():
    lines = (
        (FIXTURES / "friction" / "user-rejected-kinds.jsonl")
        .read_text(encoding="utf-8")
        .splitlines()
    )
    no_rule, hook, person = (json.loads(line) for line in lines)
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("sub", "a")
    for n, record in enumerate((no_rule, hook, person), 1):
        scan.add(call(f"toolu_01Example00000000000{n}", "Bash", command="git diff"))
        scan.add(record)
    assert [(e["cause"], e["hook"]) for e in scan.events] == [
        ("rule", None),
        ("hook", "unattributed"),
        ("user-rejected", None),
    ]
    assert scan.events[0]["reason"] == "bashMiss:no-rule-match"
    assert scan.counts[("sub", "denied/user-rejected")] == 1


def test_a_prompt_the_person_approved_is_an_allowed_event():
    record: dict[str, object] = {
        "type": "user",
        "permissionDecision": {"decision": "accept", "source": "user_temporary"},
        "message": {
            "content": [
                {"type": "tool_result", "tool_use_id": "toolu_9", "content": "ok"}
            ]
        },
    }
    assert transcript_reader.permission_event(record) == {
        "tool_use_id": "toolu_9",
        "outcome": "allowed",
        "source": "user_temporary",
        "reason_type": None,
        "denial_kind": None,
    }


def test_a_record_without_a_decision_has_no_event():
    record: dict[str, object] = {
        "type": "user",
        "message": {
            "content": [{"type": "tool_result", "tool_use_id": "t", "content": "ok"}]
        },
    }
    assert transcript_reader.permission_event(record) is None
    assert (
        transcript_reader.permission_event({"type": "assistant", "toolDenialKind": "x"})
        is None
    )


def test_tool_result_text_reads_block_text_when_tool_use_result_is_not_a_string():
    record: dict[str, object] = {
        "type": "user",
        "toolUseResult": {"stdout": "x"},
        "message": {
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": "t7",
                    "content": [{"type": "text", "text": "line one"}],
                }
            ]
        },
    }
    assert transcript_reader.tool_result_id(record) == "t7"
    assert transcript_reader.tool_result_text(record) == "line one"


def test_permission_denials_reads_a_stream_json_result_record():
    record: dict[str, object] = {
        "type": "result",
        "permission_denials": [
            {
                "tool_name": "Bash",
                "tool_use_id": "t1",
                "tool_input": {"command": "git push --force"},
                "decision_reason_type": "rule",
            },
            {"tool_name": "Write", "tool_use_id": "t2"},
            "not a denial",
        ],
    }
    assert transcript_reader.permission_denials(record) == [
        {
            "tool_name": "Bash",
            "tool_use_id": "t1",
            "tool_input": {"command": "git push --force"},
            "reason_type": "rule",
        },
        {
            "tool_name": "Write",
            "tool_use_id": "t2",
            "tool_input": {},
            "reason_type": None,
        },
    ]
    assert (
        transcript_reader.permission_denials(
            {"type": "user", "permission_denials": [{}]}
        )
        == []
    )
    assert transcript_reader.record_kind(record) == "result"


@pytest.mark.parametrize(
    ("command", "shape", "flags"),
    [
        ("git push origin main", "git push origin", []),
        ("git -C /w/repo push", "git push", []),
        ("cd /w/repo && npm test", "npm test", ["cd-prefix"]),
        ("FOO=1 BAR=2 make build", "make build", ["env-prefix"]),
        ("gh pr merge 12 --squash", "gh pr merge", []),
        ("python3 tools/run.py --fast", "python3", []),
        ("cat > out.txt <<'EOF'\nx\nEOF", "cat", ["multiline", "heredoc", "redirect"]),
        ("echo $(date) | tee log", "echo", ["substitution", "compound"]),
        ("/usr/bin/rg -n pattern", "rg", []),
        ("", "", []),
    ],
)
def test_command_shape(command: str, shape: str, flags: list[str]):
    assert friction_scan.command_shape(command) == (shape, flags)


def test_tool_shape_flags_claude_config_and_paths_outside_the_working_directory():
    shape, flags, target = friction_scan.tool_shape(
        "Edit", {"file_path": "/srv/u/.claude/settings.json"}, "/w/repo"
    )
    assert (shape, flags, target) == (
        "Edit .json",
        ["claude-config", "outside-cwd"],
        "/srv/u/.claude/settings.json",
    )
    shape, flags, _ = friction_scan.tool_shape(
        "Write", {"file_path": "/w/repo/src/a.py"}, "/w/repo"
    )
    assert (shape, flags) == ("Write .py", [])
    assert friction_scan.tool_shape(
        "WebFetch", {"url": "https://docs.example.com/a/b"}, None
    ) == ("WebFetch docs.example.com", [], None)
    assert friction_scan.tool_shape("Agent", {"subagent_type": "Explore"}, None) == (
        "Agent Explore",
        [],
        None,
    )


def test_event_key_skips_empty_parts():
    assert (
        friction_scan.event_key(
            {"kind": "denied", "cause": "hook", "hook": "g", "reason": "BLOCKED: x"}
        )
        == "denied/hook/g/BLOCKED: x"
    )
    assert (
        friction_scan.event_key({"kind": "agent-ask", "reply": "approve"})
        == "agent-ask/approve"
    )


def test_block_redacts_tool_agent_source_and_reason_type_and_keeps_plain_values():
    secret = "dev@example.com"
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("sub", secret)
    for use_id, name, source, reason_type in (
        ("t1", secret, secret, secret),
        ("t2", "Bash", "config", "rule"),
    ):
        scan.add(
            {
                "type": "assistant",
                "message": {
                    "content": [
                        {
                            "type": "tool_use",
                            "id": use_id,
                            "name": name,
                            "input": {"command": "git status"},
                        }
                    ]
                },
            }
        )
        scan.add(
            denial_record(
                "Permission denied by rule.",
                kind=None,
                use_id=use_id,
                decision={
                    "decision": "reject",
                    "source": source,
                    "reasonType": reason_type,
                },
            )
        )
    block = scan.block(session_record.Scrubber(redact.load_redactor(), 200), 200)
    redacted, plain = block["events"]
    assert {
        k: redacted[k]
        for k in ("kind", "side", "tool", "agent", "source", "reason_type")
    } == {
        "kind": "denied",
        "side": "sub",
        "tool": "<email>",
        "agent": "<email>",
        "source": "<email>",
        "reason_type": "<email>",
    }
    assert {k: plain[k] for k in ("tool", "source", "reason_type")} == {
        "tool": "Bash",
        "source": "config",
        "reason_type": "rule",
    }


HOOK_DECISION = {"decision": "reject", "source": "hook", "reasonType": "hook"}
HOOK_TEXT = "Error: PreToolUse:Bash hook error: [guard]: BLOCKED: file write. Use the Write or Edit tool.\n\nThis hook comes from the guardrails@m plugin."


def call(use_id: str, name: str, **tool_input: object) -> dict[str, object]:
    return {
        "type": "assistant",
        "message": {
            "content": [
                {"type": "tool_use", "id": use_id, "name": name, "input": tool_input}
            ]
        },
    }


def result(use_id: str, *, error: bool = False) -> dict[str, object]:
    return {
        "type": "user",
        "message": {
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": use_id,
                    "is_error": error,
                    "content": "x",
                }
            ]
        },
    }


def hook_denial_scan(*records: dict[str, object]) -> friction_scan.FrictionScan:
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("t1", "Bash", command="echo hi > a.txt"))
    scan.add(
        denial_record(
            HOOK_TEXT, kind="permission-rule", decision=HOOK_DECISION, use_id="t1"
        )
    )
    for record in records:
        scan.add(record)
    return scan


def test_hook_denial_followed_by_write_records_the_next_tool_and_its_success():
    scan = hook_denial_scan(
        call("t2", "Write", file_path="/w/repo/a.txt", content="hi"), result("t2")
    )
    assert [(e["next_tool"], e["next_ok"]) for e in scan.events] == [("Write", True)]


def test_hook_denial_followed_by_the_same_shell_form_records_a_failed_retry():
    scan = hook_denial_scan(
        call("t2", "Bash", command="echo hi > a.txt"),
        denial_record(
            HOOK_TEXT, kind="permission-rule", decision=HOOK_DECISION, use_id="t2"
        ),
    )
    assert [(e["next_tool"], e["next_ok"]) for e in scan.events] == [
        ("Bash", False),
        (None, None),
    ]


def test_hook_denial_with_no_next_call_keeps_the_fields_empty():
    scan = hook_denial_scan()
    assert [(e["next_tool"], e["next_ok"]) for e in scan.events] == [(None, None)]
    block = scan.block(session_record.Scrubber(redact.load_redactor(), 200), 200)
    assert block["events"][0]["next_tool"] is None


def test_an_observer_flag_is_keyed_as_its_own_cause_not_a_rule():
    line = (FIXTURES / "friction" / "observer-denial.jsonl").read_text(encoding="utf-8")
    record = json.loads(line)
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(
        call("toolu_01XHHBEqfwdojBzJSuktYX9U", "Bash", command="gh pr create --draft")
    )
    scan.add(record)
    assert [friction_scan.event_key(e) for e in scan.events] == ["denied/observer"]
    assert scan.counts == {("main", "denied/observer"): 1}


def test_the_shipped_observer_lead_opens_with_the_sentence_the_scan_matches():
    manifest = json.loads(
        (PLUGIN_ROOT / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8")
    )
    lead = manifest["userConfig"]["observer_auto_note"]["default"]
    assert lead.startswith(friction_scan.OBSERVER_FLAG)


def test_a_rule_denial_without_the_observer_lead_stays_a_rule():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("t1", "Bash", command="git branch -D old"))
    scan.add(
        denial_record(
            "Error: Permission to use Bash has been denied.",
            kind="permission-rule",
            decision=None,
            use_id="t1",
        )
    )
    assert [friction_scan.event_key(e) for e in scan.events] == ["denied/rule"]


def reply_after(
    text: str, reply: str = "thanks", *, correction: bool = False
) -> list[str]:
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(
        {"type": "assistant", "message": {"content": [{"type": "text", "text": text}]}}
    )
    scan.typed_turn(reply, None, correction=correction)
    return [friction_scan.event_key(e) for e in scan.events]


@pytest.mark.parametrize(
    "text",
    [
        "PR merged.\n\n**Needs you**: None. Nothing is waiting on you.",
        "Done. Nothing's waiting on you.",
        "All green; nothing waiting on you right now.",
    ],
)
def test_a_reply_saying_nothing_is_waiting_on_you_is_not_a_handoff(text: str):
    assert reply_after(text) == []


@pytest.mark.parametrize(
    "text",
    [
        "Nothing else is waiting on you.",
        "Nothing new is waiting on you.",
        "Nothing needs your action.",
        "Nothing else needs your review.",
    ],
)
def test_a_negated_waiting_or_needs_your_phrase_is_not_a_handoff(text: str):
    assert reply_after(text) == []


@pytest.mark.parametrize(
    "text",
    ["The approval step is waiting on you.", "Still waiting on you:\n- merge PR 7"],
)
def test_a_reply_saying_a_step_is_waiting_on_you_is_a_handoff(text: str):
    assert reply_after(text) == ["handoff/other"]


@pytest.mark.parametrize(
    "text",
    [
        "**Needs you:** No decision is waiting on you.",
        "**Needs you:** No questions are waiting on you right now.",
        "## Needs you\n\n- No question is waiting on you.",
        "**Needs you:** Nothing is open or waiting on you.",
        "PR merged. No decision is waiting on you.",
        "**Needs you:** No decision is waiting on you. CI is still running on PR 5.",
        "**Needs you:** No decision is waiting on you, CI is still running on PR 5.",
        "**Needs you:** No decision is waiting on you (CI is still running on PR 5).",
        "**Needs you:** No decision is waiting on you - CI is still running on PR 5.",
    ],
)
def test_a_status_line_saying_no_decision_is_waiting_on_you_is_not_a_handoff(text: str):
    assert reply_after(text) == []


@pytest.mark.parametrize(
    "text",
    [
        "**Needs you:** No decision is waiting on you until CI is green, then approve PR 5.",
        "**Needs you:** No decision is waiting on you, but the PR 5 merge is yours after CI.",
        "**Needs you:** No decision is waiting on you; the PR 5 merge is yours after CI.",
        "**Needs you:** No decision is waiting on you when PR 5 merges, so approve it.",
        "**Needs you:** No decision is waiting on you (the PR 5 merge is yours after CI).",
        "**Needs you:** No decision is waiting on you, though PR 5 needs a rebase.",
        "**Needs you:** No decision is waiting on you - run the migration after CI.",
    ],
)
def test_a_needs_you_status_line_that_goes_on_to_a_step_is_a_handoff(text: str):
    assert reply_after(text) == ["handoff/other"]


STATUS_TAIL = "\n\n**Also running:**\n" + "".join(
    f"- Worker {n} is rebasing its branch on main and rerunning the affected checks.\n"
    for n in range(1, 11)
)
HANDOFF = ["handoff/other"]


@pytest.mark.parametrize(
    ("text", "keys"),
    [
        (
            "Status below.\n\n**Decision needed: approve PR #12 at head `abc1234`?**\n"
            "- Basis: the hold only lifts on a person's approval.",
            HANDOFF,
        ),
        (
            "**Rule R1:** the classifier refused the worker I sent to edit the shared "
            'instructions file. Either:\n- type the words "open the PR for R1", or\n'
            "- add the line yourself to the Pushing section of the instructions source.",
            HANDOFF,
        ),
        (
            "**Decision needed: may I resolve the review thread on PR #7?**\n"
            "  - (a) I resolve it now.\n  - (b) Resolve thread T1 yourself on GitHub.",
            HANDOFF,
        ),
        (
            "The permission check blocked the edit, so the change did not happen.\n\n"
            "Needs you\n- The rule edit. It goes in the instructions template.",
            HANDOFF,
        ),
        (
            "**Needs you**\n1. Click Resolve conversation on the review thread.\n\n"
            "**Waiting on me**\n- CI on PR 9.",
            HANDOFF,
        ),
        (
            "**Needs you:** the token setup steps.\n"
            "1. Reply OK token-setup and I'll run the setup script.",
            HANDOFF,
        ),
        (
            "**Still running:** the comparison eval.\n\n**Needs you:** run "
            "`provision apply`, then `provision host-b apply`, each on its own.",
            HANDOFF,
        ),
        (
            "**What's needed:** add four rows to the settings data file.\n\n"
            "**Options:**\n1. **You make the edit (recommended).** Save it and tell me.",
            HANDOFF,
        ),
        (
            "**Needs you** (nothing new since my last message)\n"
            "1. Approve the policy wording below.",
            HANDOFF,
        ),
        ("If you don't see the variable, run `! env` to check it.", HANDOFF),
        (
            "The gate blocks a turn whose cited file doesn't exist, which is why it "
            "needs your approval.",
            HANDOFF,
        ),
        (
            "Merged PR #5. Tests pass: 12 of 12.\n\n**Done**\n- Fixed the parser.\n"
            "- Rebased the docs branch.",
            [],
        ),
        ("**Needs you:** nothing.", []),
        ("## Needs you\n\nNone.", []),
        ("**Decision needed:** none; the evidence settled both questions.", []),
        ("I ran both checks; you don't need to run anything yourself.", []),
        ("Both PRs merged. No step is waiting on you.", []),
        (
            "**Done**\n- Merged.\n\n**Needs you**\n- None.\n\n**Waiting on me**\n- nothing",
            [],
        ),
        ("## Needs you\n\n1. Nothing.", []),
        ("**Needs you**\n\n**Waiting on me**\n- CI on PR 9.", []),
        ("**Needs you:** (none)", []),
        ("I'll run the migration myself, not yourself.", []),
        ("No rush - run `make deploy` yourself when ready.", HANDOFF),
        ("Don't forget: you'll need to run the migration.", HANDOFF),
        ("**Needs you:** nothing until CI is green, then approve PR 5.", HANDOFF),
        ("**Needs you**\n**Approve PR #12 at head abc1234.**", HANDOFF),
        ("**Needs you:** no action needed.", []),
        ("**Needs you:** No.", []),
        ("I'll open the PR and merge it, you don't need to do anything yourself.", []),
        ("You shouldn't need to run anything yourself.", []),
        ("This step is not waiting on you.", []),
        ("Needs you, Waiting on me, Done and Found are the report headings.", []),
        ("The report template:\n```\n## Needs you\n- <step>\n```", []),
        (
            "The report template:\n```\n## Needs you\n- Add the line yourself to the "
            "instructions.\n- You'll need to run `make deploy`.\n```",
            [],
        ),
    ],
    ids=[
        "decision-heading",
        "add-it-yourself",
        "resolve-it-yourself",
        "plain-heading",
        "bold-heading-alone",
        "heading-with-reply-ok",
        "heading-run-commands",
        "you-make-the-edit",
        "heading-nothing-new",
        "earlier-clause-negation-command",
        "earlier-clause-negation-approval",
        "plain-summary",
        "heading-says-nothing",
        "heading-then-none",
        "decision-heading-none",
        "negated-yourself",
        "negated-waiting",
        "bulleted-none",
        "numbered-nothing",
        "heading-then-next-heading",
        "parenthesized-none",
        "not-yourself",
        "dash-clause-negation",
        "colon-clause-negation",
        "heading-nothing-until",
        "heading-then-bold-step",
        "heading-no-action-needed",
        "heading-no",
        "negation-after-comma-yourself",
        "contracted-negation",
        "not-waiting",
        "heading-words-in-a-sentence",
        "fenced-template-heading",
        "fenced-template-actionable-example",
    ],
)
def test_a_handoff_is_read_from_the_whole_final_message(text: str, keys: list[str]):
    assert reply_after(text + STATUS_TAIL) == keys


@pytest.mark.parametrize(
    ("reply", "correction", "key"),
    [
        ("do it for me", False, "handoff/rejected"),
        ("resolve the thread - do it for me", True, "handoff/rejected"),
        (
            "YOU DO THIS FOR ME WHEN READY: run provision apply.",
            True,
            "handoff/rejected",
        ),
        (
            "go w/ recommendations, you do this:\n\n<pasted_content>1. the wording</pasted_content>",
            False,
            "handoff/rejected",
        ),
        (
            "I want you to add these rows:\n\n<pasted_content>rows</pasted_content>",
            False,
            "handoff/rejected",
        ),
        ("ok", False, "handoff/approve"),
        ("thanks, when you do that, ping me", False, "handoff/other"),
        ("if you do this, tag the release too", False, "handoff/other"),
        ("I did it. Do you have anything else for me?", False, "handoff/other"),
        ("done - can you open the log for me?", False, "handoff/other"),
        ("Don't do it for me; I'll handle it myself", False, "handoff/other"),
        ("No need to do it for me, I'll run it", False, "handoff/other"),
        (
            "ok\n\n<pasted_content>I can do it for me later</pasted_content>",
            False,
            "handoff/approve",
        ),
    ],
)
def test_the_reply_to_a_handoff_sets_its_key(reply: str, correction: bool, key: str):
    handoff = "**Needs you:** run `provision apply`."
    assert reply_after(handoff, reply, correction=correction) == [key]


@pytest.mark.parametrize(
    ("text", "key"),
    [
        (
            "The hook runs in your shell before each commit." + STATUS_TAIL,
            "agent-ask/approve",
        ),
        (
            "Add the bullet yourself to the policy file." + STATUS_TAIL,
            "handoff/approve",
        ),
        (
            STATUS_TAIL + "\nThe hook runs in your shell before each commit.",
            "handoff/approve",
        ),
    ],
    ids=["phrase-before-the-tail", "yourself-before-the-tail", "phrase-in-the-tail"],
)
def test_a_tail_ask_outranks_a_generic_handoff_phrase_only_outside_the_tail(
    text: str, key: str
):
    assert reply_after(text + "\n\nShall I merge PR 5?", "yes") == [key]


@pytest.mark.parametrize(
    ("text", "kinds"),
    [
        ("OK so which ones am I launching in order?", []),
        ("go with your recommendation", ["approve-reply"]),
        ("ok", ["approve-reply"]),
    ],
)
def test_a_typed_turn_is_an_approve_reply_only_when_short_and_not_a_question(
    text: str, kinds: list[str]
):
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.typed_turn(text, None, correction=False)
    assert [e["kind"] for e in scan.events] == kinds


def interrupt_record() -> dict[str, object]:
    return {
        "type": "user",
        "message": {"role": "user", "content": "[Request interrupted by user]"},
    }


def test_a_subagent_side_interrupt_records_a_subagent_stop():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(interrupt_record())
    scan.start_file("sub", "a")
    scan.add(interrupt_record())
    assert [(e["side"], e["kind"]) for e in scan.events] == [
        ("main", "interrupt"),
        ("sub", "subagent-stop"),
    ]


def test_an_agents_killed_system_record_records_an_interrupt():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add({"type": "system", "subtype": "agents_killed"})
    scan.add({"type": "system", "subtype": "other"})
    assert [e["kind"] for e in scan.events] == ["interrupt"]


def test_next_tool_is_read_per_file_and_only_for_hook_denials():
    scan = hook_denial_scan()
    scan.start_file("sub", "a")
    scan.add(call("s1", "Read", file_path="/w/repo/a.txt"))
    assert scan.events[0]["next_tool"] is None
    rule = friction_scan.FrictionScan("/w/repo")
    rule.start_file("main", None)
    rule.add(call("t1", "Bash", command="git push"))
    rule.add(
        denial_record(
            "denied",
            kind=None,
            decision={"decision": "reject", "source": "config", "reasonType": "rule"},
            use_id="t1",
        )
    )
    assert "next_tool" not in rule.events[0]


@pytest.mark.parametrize(
    "decision",
    [
        {"decision": "accept", "source": "user_temporary"},
        {"decision": "reject", "source": "config", "reasonType": "rule"},
    ],
)
def test_a_repeated_tool_result_record_is_one_event_and_counts_as_a_duplicate(
    decision: dict[str, str],
):
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("t1", "Bash", command="git push"))
    repeated = denial_record("x", kind=None, decision=decision, use_id="t1")
    scan.add(repeated)
    scan.add(repeated)
    assert [(e["kind"], e["tool_use_id"]) for e in scan.events] == [
        ("prompt-approved" if decision["decision"] == "accept" else "denied", "t1"),
    ]
    assert sum(scan.counts.values()) == 1
    block = scan.block(session_record.Scrubber(redact.load_redactor(), 200), 200)
    assert (block["duplicates_dropped"], block["events"][0]["tool_use_id"]) == (1, "t1")


def test_a_denial_repeated_across_result_records_is_one_event():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    record: dict[str, object] = {
        "type": "result",
        "permission_denials": [
            {
                "tool_name": "Bash",
                "tool_use_id": "h1",
                "tool_input": {"command": "rm -rf b"},
            }
        ],
    }
    scan.add(record)
    scan.add(record)
    assert [(e["kind"], e["tool_use_id"]) for e in scan.events] == [("denied", "h1")]
    assert scan.duplicates == 1


def test_a_result_denial_after_its_tool_result_denial_counts_as_a_duplicate():
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("h2", "Bash", command="git push"))
    scan.add(
        denial_record(
            "denied",
            kind=None,
            decision={"decision": "reject", "source": "config", "reasonType": "rule"},
            use_id="h2",
        )
    )
    scan.add(
        {
            "type": "result",
            "permission_denials": [
                {
                    "tool_name": "Bash",
                    "tool_use_id": "h2",
                    "tool_input": {"command": "git push"},
                }
            ],
        }
    )
    assert [(e["kind"], e["tool_use_id"]) for e in scan.events] == [("denied", "h2")]
    assert scan.duplicates == 1


@pytest.mark.parametrize(
    ("name", "command", "polling"),
    [
        ("Monitor", "tail -f /tmp/task-output.log", 0),
        ("Monitor", "gh run watch 123 --exit-status", 0),
        ("Monitor", "while true; do gh pr view 7 --json state; sleep 30; done", 1),
        ("Bash", "sleep 60; gh pr view 7 --json state", 1),
        ("Bash", "gh pr view 7 --json state", 0),
        ("Bash", "ls | while read p; do echo $p; done", 0),
        ("Bash", "while IFS=' ' read -r a; do :; done", 0),
        (
            "Bash",
            "x | while read -r a; do :; done; while true; do gh pr view 7; sleep 5; done",
            1,
        ),
    ],
)
def test_polling_calls_counts_poll_loops_not_event_waits(
    name: str, command: str, polling: int
):
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("t1", name, command=command))
    assert scan.perf["polling_calls"] == polling


CONFLICT_TEXT = "Auto-merging a.py\nCONFLICT (content): Merge conflict in a.py\nAutomatic merge failed; fix conflicts and then commit the result."


@pytest.mark.parametrize(
    ("name", "tool_input", "conflicts"),
    [
        ("Bash", {"command": "git merge origin/main"}, 1),
        (
            "Bash",
            {"command": "git fetch origin && git -C /w/repo rebase origin/main"},
            1,
        ),
        ("Bash", {"command": "git --no-pager stash pop"}, 1),
        ("PowerShell", {"command": "git cherry-pick abc123"}, 1),
        (
            "PowerShell",
            {
                "command": '& "C:\\Program Files\\Git\\bin\\git.exe" -C "my repo" merge main'
            },
            1,
        ),
        ("Bash", {"command": "git -c rebase.autoStash=true pull --rebase"}, 1),
        ("Bash", {"command": "git -P --git-dir /w/repo/.git revert HEAD"}, 1),
        ("Bash", {"command": "/usr/bin/git am 0001.patch"}, 1),
        (
            "Bash",
            {"command": "git --git-dir=/w/repo/.git --work-tree /w/repo merge main"},
            1,
        ),
        ("Bash", {"command": "git -C '/w/my repo' -C /w/repo rebase main"}, 1),
        ("Bash", {"command": 'git -C "$repo"/sub merge main'}, 1),
        ("Bash", {"command": "git -C '/w/my repo'/sub rebase main"}, 1),
        ("Monitor", {"command": "git merge origin/main"}, 0),
        ("Bash", {"command": "git-lfs pull"}, 0),
        ("Bash", {"command": "gh pr merge 7 --squash"}, 0),
        ("Bash", {"command": "cat merge.log"}, 0),
        ("Bash", {"command": "grep -n CONFLICT notes.md"}, 0),
        ("Bash", {"command": "git merge-base HEAD origin/main"}, 0),
        ("Bash", {"command": "gh run view 123 --log"}, 0),
        ("Read", {"file_path": "/w/repo/merge.log"}, 0),
    ],
)
def test_merge_conflicts_counts_only_git_commands_that_can_conflict(
    name: str, tool_input: dict[str, str], conflicts: int
):
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("main", None)
    scan.add(call("t1", name, **tool_input))
    scan.add(
        {
            "type": "user",
            "message": {
                "content": [
                    {
                        "type": "tool_result",
                        "tool_use_id": "t1",
                        "content": CONFLICT_TEXT,
                    }
                ]
            },
        }
    )
    assert scan.perf["merge_conflicts"] == conflicts


@pytest.mark.parametrize("group", [" --git-dir -P", ' -C "a"', " -C 'a'"])
def test_conflict_command_match_stays_linear_on_long_option_runs(group: str):
    command = "git" + group * 40 + " status"
    start = time.perf_counter()
    assert friction_scan.CONFLICT_COMMAND_RE.search(command) is None
    assert friction_scan.CONFLICT_COMMAND_RE.search(
        command.replace(" status", " merge main")
    )
    assert time.perf_counter() - start < 1


@pytest.mark.parametrize(
    ("decision", "kinds"),
    [
        ({"decision": "accept", "source": "user_temporary"}, ["prompt-approved"]),
        ({"decision": "accept", "source": "user_permanent", "reasonType": "rule"}, []),
        ({"decision": "accept", "source": "user_temporary", "reasonType": "rule"}, []),
    ],
)
def test_an_allow_rule_match_is_not_an_approved_prompt(
    decision: dict[str, str], kinds: list[str]
):
    scan = friction_scan.FrictionScan("/w/repo")
    scan.start_file("sub", "a")
    scan.add(
        {
            "type": "assistant",
            "message": {
                "content": [
                    {
                        "type": "tool_use",
                        "id": "t1",
                        "name": "WebFetch",
                        "input": {"url": "https://example.com/docs"},
                    }
                ]
            },
        }
    )
    scan.add(
        {
            "type": "user",
            "permissionDecision": decision,
            "message": {
                "content": [
                    {"type": "tool_result", "tool_use_id": "t1", "content": "ok"}
                ]
            },
        }
    )
    assert [event["kind"] for event in scan.events] == kinds


def _scan_prompt_records(
    records: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], dict[tuple[str, str], int]]:
    scan: Any = cast(Any, friction_scan).FrictionScan("/w/repo")
    scan.start_file("main", None)
    for rec in records:
        scan.add(rec)
    return cast(list[dict[str, Any]], scan.events), cast(
        dict[tuple[str, str], int], scan.counts
    )


def test_prompt_approved_carries_reason_code_and_asking_hook_name() -> None:
    events, counts = _scan_prompt_records(
        [
            call("t1", "Bash", command="cd /w/repo && git push origin feat"),
            {
                "type": "attachment",
                "attachment": {
                    "type": "hook_success",
                    "hookName": "PreToolUse:Bash",
                    "hookEvent": "PreToolUse",
                    "command": "bash silent-check.sh",
                    "toolUseID": "t1",
                    "stdout": "",
                },
            },
            {
                "type": "attachment",
                "attachment": {
                    "type": "hook_success",
                    "hookName": "PreToolUse:Bash",
                    "hookEvent": "PreToolUse",
                    "command": "bash guard.sh",
                    "toolUseID": "t1",
                    "stdout": json.dumps(
                        {
                            "hookSpecificOutput": {
                                "hookEventName": "PreToolUse",
                                "permissionDecision": "ask",
                                "permissionDecisionReason": "Confirm push",
                            }
                        }
                    ),
                },
            },
            {
                "type": "user",
                "timestamp": "2026-11-01T10:00:05Z",
                "permissionDecision": {
                    "decision": "accept",
                    "source": "user_temporary",
                    "reasonCode": "hook:PreToolUse",
                },
                "message": {
                    "content": [
                        {"type": "tool_result", "tool_use_id": "t1", "content": "ok"}
                    ]
                },
            },
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert event["reason_code"] == "hook:PreToolUse"
    assert event["hook"] == "bash guard.sh"
    assert ("main", "prompt-approved/bash guard.sh") in counts


def test_prompt_approved_without_reason_code_omits_reason_code_and_hook() -> None:
    events, counts = _scan_prompt_records(
        [
            call("t1", "Bash", command="npm test"),
            {
                "type": "user",
                "timestamp": "2026-11-01T10:00:05Z",
                "permissionDecision": {
                    "decision": "accept",
                    "source": "user_temporary",
                },
                "message": {
                    "content": [
                        {"type": "tool_result", "tool_use_id": "t1", "content": "ok"}
                    ]
                },
            },
        ]
    )
    (event,) = events
    assert event["kind"] == "prompt-approved"
    assert "reason_code" not in event
    assert "hook" not in event
    assert ("main", "prompt-approved") in counts
