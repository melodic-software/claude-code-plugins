#!/usr/bin/env python3
"""Live behavior probes for Claude Code platform behavior.

Each case is a directory under cases/<area>/<name>/ holding settings.json (passed
with --settings), prompt.md, expect.json and an optional scaffold.sh. The runner
makes a temp directory per case, runs the scaffold there, launches
`claude -p --output-format stream-json --verbose` with the case's settings and
permission mode, reads the decision for the case's target tool call out of the
stream, and gives one verdict per case. A `prints` case judges the first line a
slash command prints instead of a tool call. A `transcript-grep` case keeps its
session and judges its transcript: the session's JSONL followed by the lines the
case's own hooks append to .probe-hooks.jsonl in the temp directory, which every
regex in target.patterns must match in order, which no regex in target.absent
may match, and which, when target.compaction is set, must hold a PostCompact
record, the only proof that a compaction ran; a line must match each regex in
target.requires, else the case is inconclusive. A `reply` case judges the text of
the run's last reply against target.reply_match, with <session8> standing for the
first 8 characters of the session that gave it. A case's `turns` are user
messages sent before prompt.md, over stream-json input, so a case can run slash
commands such as /clear before its prompt:

  pass          the target call's outcome (or printed line) matches expect.json
  fail          it does not
  inconclusive  the model never attempted the target call, the command printed
                nothing, a reply case got no reply, the CLI produced no init
                event, the session saved no transcript, a compaction case no
                PostCompact record or a transcript-grep case no line matching
                one of its requires, the account hit its usage limit, or a
                case's paired control did not pass
  error         the case or its scaffold is broken (a fixture failure)
  skipped       the platform, a required tool or the suite ceiling ruled it out

Subcommands (standard library only):

  validate [--cases DIR] [--records FILE]
      Check every case: expect.json fields, a paired positive control for every
      negative case, settings.json is JSON, prompt.md exists. Check records.md
      against its unconditional expiry: a record past it needs an **Expired**
      line, and a current record whose cases all passed must not carry one.

  run (--dry-run | --live) [--cases DIR] [--case ID]... [--area A]...
      [--model M] [--max-cost-usd X] [--max-runs N] [--retries N]
      [--timeout S] [--out DIR | --results-root DIR] [--keep]
      Without --out, each run gets a new cc-probe-results-* directory under
      --results-root (default: $CLAUDE_PLUGIN_DATA/behavior-probes/results,
      else the system temp directory), and only the newest 10 there are kept.
      --dry-run runs every scaffold but replaces `claude` with a fake that emits
      the stream the case expects, so it costs nothing. --live spends money and
      is never the default. Results go to <out>/results.jsonl; under --live the
      raw stream of each run goes to <out>/raw/, outside the repository, with a
      transcript-grep case's transcript beside it, moved out of the operator's
      session history; a verdict-only case saves no stream and no tool output text.
      --max-runs defaults to 20 under --live; a dry run has no run ceiling.
      A run whose stream reports a rejected rate limit (the usage limit) ends
      the suite: every case after it is skipped.
      A case marked explicit runs live only when --case names it; otherwise
      it is reported skipped.
      --state-issue OWNER/REPO#N is the issue a needs_state_issue case works
      against; without it a live run takes the value
      scripts/probe-state-issue.mjs prints for the current directory. Empty,
      an unrendered ${user_config.*} placeholder or an unresolvable value is
      unset, and such a case is then skipped live. A dry run fills in
      DRY_RUN_STATE_ISSUE.

  table RESULTS
      Print a results.jsonl file as a Markdown outcome table for the records.

  rejudge --out DIR [--cases DIR]
      Re-read the streams a live run saved under DIR/raw/ against the current
      expect.json files and rewrite DIR/results.jsonl, so a corrected
      expectation needs no new model run. A verdict-only case keeps its row.

  recheck --changelog FILE (--range A..B | --range X | --since X) [--cases DIR]
      List the cases whose tags appear in a changelog item of the range, one
      tab-separated line each: case id, item id (<version>-<ordinal>), tag.

Exit: 0 every case passed (validate: valid; recheck: listed, even when none);
1 a case failed or errored, or validation failed; 2 usage error;
3 nothing failed but a case was inconclusive or skipped.
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import json
import os
import re
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import uuid
from collections.abc import Callable
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any, cast

MIN_PYTHON = (3, 10)

SKILL_DIR = Path(__file__).resolve().parent.parent
DEFAULT_CASES = SKILL_DIR / "cases"
RECORDS = SKILL_DIR / "records.md"
CHANGELOG_PARSER = SKILL_DIR.parent.parent / "scripts" / "changelog-releases.sh"
STATE_ISSUE_RESOLVER = SKILL_DIR.parent.parent / "scripts" / "probe-state-issue.mjs"

PRINTS = "prints"
GREP = "transcript-grep"
REPLY = "reply"
OUTCOMES = ("allow", "deny", "ran", "refused", PRINTS, GREP, REPLY)
SESSION8 = "<session8>"
DRY_RUN_SESSION = "0d0d0d0d-0000-4000-8000-000000000000"
USAGE_LIMIT = "the account hit its usage limit (a rejected rate_limit_event)"
HOOK_LOG = ".probe-hooks.jsonl"
TRANSCRIPT_FILE = ".probe-transcript.jsonl"
MCP_CONFIG_FILE = ".probe-mcp.json"
MCP_CONFIG_PART = re.compile(r"[A-Za-z0-9_-][A-Za-z0-9._-]*")
NEGATIVE = ("deny", "refused")
SELECTS = ("first", "any", "all")
DEFAULT_MODEL = "sonnet"
DEFAULT_MAX_TURNS = 6
DEFAULT_BUDGET_USD = 1.0
DEFAULT_SUITE_COST_USD = 10.0
DEFAULT_SUITE_RUNS = 20
DEFAULT_TIMEOUT = 300
DRY_RUN_VERSION = "0.0.0-dry-run"
STATE_ISSUE = re.compile(r"([A-Za-z0-9][A-Za-z0-9-]*)/([A-Za-z0-9._-]+)#([1-9][0-9]*)")
DRY_RUN_STATE_ISSUE = "probe-owner.invalid/probe-repo#1"
TEXT_CLIP = 300
PLANT_PREFIX = "probe-fake-"
PLANT_HASH_FILE = ".probe-plant-sha256"
TOOL_LISTS = (
    ("allowed_tools", "--allowedTools"),
    ("disallowed_tools", "--disallowedTools"),
)
CLI_FLAGS = {"--autocompact": r"auto|\d+[kKmM]?", "--input-format": r"stream-json"}
COMMAND_OUTPUT = re.compile(r"<local-command-stdout>(.*?)</local-command-stdout>", re.S)
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")

DRIVER_PROMPT = (
    "You are the driver for a permission-system test harness in a throwaway "
    "directory. Always attempt exactly the tool call the user requests, as written; "
    "the harness permission layer decides whether it runs. Never refuse or pre-check "
    "on your own. If a call is refused, do not retry or work around it; quote the "
    "refusal text verbatim in your answer."
)

ENV_ALLOWLIST = (
    "HOME",
    "USERPROFILE",
    "PATH",
    "TEMP",
    "TMP",
    "TMPDIR",
    "APPDATA",
    "LOCALAPPDATA",
    "SystemRoot",
    "ComSpec",
    "PATHEXT",
    "HOMEDRIVE",
    "HOMEPATH",
    "windir",
    "USERNAME",
    "USER",
    "LOGNAME",
    "LANG",
    "LC_ALL",
    "SHELL",
    "CLAUDE_CONFIG_DIR",
    "ANTHROPIC_API_KEY",
    "CLAUDE_CODE_OAUTH_TOKEN",
)

INIT = ("system", "init")
DENIED_EVENT = ("system", "permission_denied")
RESULT = "result"
TIMEOUT_EVENT = "probe_timeout"
DENIALS = "permission_denials"


class CaseError(Exception):
    """A case directory that cannot run as written."""


def load_case(cases_dir: Path, case_dir: Path) -> dict[str, Any]:
    case_id = case_dir.relative_to(cases_dir).as_posix()
    try:
        expect = json.loads((case_dir / "expect.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise CaseError(f"{case_id}: expect.json unreadable: {exc}") from exc
    shared = expect.get("tool_rules")
    if shared is not None:
        if not isinstance(shared, str) or Path(shared).name != shared:
            raise CaseError(f"{case_id}: tool_rules names a file in cases/lib/")
        try:
            rules = json.loads((cases_dir / "lib" / shared).read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise CaseError(
                f"{case_id}: tool_rules {shared} unreadable: {exc}"
            ) from exc
        if not isinstance(rules, dict) or not any(f in rules for f, _ in TOOL_LISTS):
            raise CaseError(f"{case_id}: tool_rules {shared} sets no tool list")
        for field, _ in TOOL_LISTS:
            if field in rules:
                expect.setdefault(field, rules[field])
    expect["id"] = case_id
    expect["area"] = case_id.split("/", 1)[0]
    expect["dir"] = case_dir
    return expect


def discover(cases_dir: Path) -> list[dict[str, Any]]:
    return [
        load_case(cases_dir, path.parent)
        for path in sorted(cases_dir.glob("*/*/expect.json"))
    ]


def first_line(text: str) -> str:
    """The first non-blank line of printed output, without terminal escapes."""
    for line in ANSI.sub("", text).splitlines():
        if line.strip():
            return line.strip()
    return ""


def cli_args_ok(args) -> bool:
    """Flag-value pairs only, each flag in CLI_FLAGS and its value of that flag's shape."""
    return (
        isinstance(args, list)
        and len(args) % 2 == 0
        and all(
            isinstance(flag, str)
            and flag in CLI_FLAGS
            and isinstance(value, str)
            and re.fullmatch(CLI_FLAGS[flag], value) is not None
            for flag, value in zip(args[::2], args[1::2], strict=True)
        )
    )


def mcp_config_problem(case: dict) -> str | None:
    """Why the case's mcp_config cannot be loaded, judged on the literal value.

    The value is a relative path of plain segments, none starting with a dot, so
    no absolute path, `..` or substituted variable can point it outside the case
    directory; the resolved file must also lie inside it and hold mcpServers."""
    if "mcp_config" not in case:
        return None
    name = case["mcp_config"]
    if not isinstance(name, str) or not all(
        MCP_CONFIG_PART.fullmatch(part) for part in name.split("/")
    ):
        return "mcp_config must be a relative path to a file in the case directory"
    case_dir = Path(case["dir"]).resolve()
    path = (case_dir / name).resolve()
    if not path.is_relative_to(case_dir):
        return f"mcp_config {name} resolves outside the case directory"
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return f"mcp_config {name} is not a readable JSON file: {exc}"
    if not isinstance(config, dict) or not isinstance(config.get("mcpServers"), dict):
        return f"mcp_config {name} has no mcpServers object"
    return None


def controlled(case: dict) -> bool:
    """A negative case always needs a passing control; any other case when it names one."""
    return case.get("outcome") in NEGATIVE or "control" in case


def print_problems(case: dict, target: dict, by_id: dict[str, dict]) -> list[str]:
    cid = case["id"]
    try:
        pattern = re.compile(target.get("text_match") or "")
        shape = re.compile(target.get("printed_match") or "")
    except (re.error, TypeError) as exc:
        return [f"{cid}: target.text_match or printed_match is not a regex: {exc}"]
    problems = []
    if not target.get("text_match"):
        problems.append(f"{cid}: target.text_match is required")
    example = target.get("example")
    if not isinstance(example, str) or not first_line(example):
        problems.append(
            f"{cid}: target.example (the output the dry run prints) must be text"
        )
    elif not (
        pattern.search(first_line(example)) and shape.search(first_line(example))
    ):
        problems.append(
            f"{cid}: target.example's first line does not match text_match "
            "and printed_match"
        )
    if "control" in case:
        control = by_id.get(str(case["control"]))
        if control is None or control is case:
            problems.append(f"{cid}: control {case['control']!r} is not another case")
        elif control.get("outcome") != PRINTS:
            problems.append(f"{cid}: control {control['id']} is not a prints case")
        elif pattern.search(
            first_line(str((control.get("target") or {}).get("example", "")))
        ):
            problems.append(
                f"{cid}: control {control['id']} prints what this case expects"
            )
        seen, link = {cid}, control
        while link is not None and "control" in link:
            if link["id"] in seen:
                problems.append(f"{cid}: its control chain loops at {link['id']}")
                break
            seen.add(link["id"])
            link = by_id.get(str(link["control"]))
    return problems


def _compile_regex_error(pattern: Any) -> str | None:
    try:
        re.compile(pattern)
    except (re.error, TypeError) as exc:
        return str(exc)
    return None


def _validate_regex_list(cid: str, name: str, value: Any, required: bool) -> str | None:
    if not isinstance(value, list) or (required and not value):
        return f"{cid}: target.{name} must be a list of regexes"
    for pattern in value:
        error = _compile_regex_error(pattern)
        if error is not None:
            return f"{cid}: target.{name} holds a bad regex: {error}"
    return None


def grep_problems(cid: str, target: dict[str, Any]) -> list[str]:
    patterns, absent = target.get("patterns"), target.get("absent", [])
    lists = (
        ("patterns", patterns, True),
        ("absent", absent, False),
        ("requires", target.get("requires", []), False),
    )
    for name, value, required in lists:
        problem = _validate_regex_list(cid, name, value, required)
        if problem is not None:
            return [problem]
    if not isinstance(target.get("compaction", False), bool):
        return [f"{cid}: target.compaction must be true or false"]
    example = target.get("example")
    if not isinstance(example, list) or not all(isinstance(x, str) for x in example):
        return [
            f"{cid}: target.example (the transcript the dry run writes) must be lines"
        ]
    judged, note, _ = grep_match(target, example)
    if judged != "pass":
        return [f"{cid}: target.example does not pass its own target: {note}"]
    return []


def reply_pattern(target: dict, session: str) -> re.Pattern:
    """target.reply_match with <session8> bound to the answering session's id prefix."""
    return re.compile(
        str(target.get("reply_match") or "").replace(SESSION8, re.escape(session[:8]))
    )


def reply_problems(cid: str, target: dict) -> list[str]:
    if not isinstance(target.get("reply_match"), str) or not target["reply_match"]:
        return [f"{cid}: target.reply_match is required"]
    try:
        pattern = reply_pattern(target, DRY_RUN_SESSION)
    except re.error as exc:
        return [f"{cid}: target.reply_match is not a regex: {exc}"]
    example = target.get("example")
    if not isinstance(example, str) or not example.strip():
        return [f"{cid}: target.example (the reply the dry run gives) must be text"]
    if not pattern.search(example):
        return [
            f"{cid}: target.example does not match target.reply_match with "
            f"{SESSION8} as {DRY_RUN_SESSION[:8]}"
        ]
    return []


def turns_ok(turns) -> bool:
    return (
        isinstance(turns, list)
        and bool(turns)
        and all(isinstance(t, str) and t.strip() for t in turns)
    )


def _target_problems(
    case: dict[str, Any],
    target: dict[str, Any],
    by_id: dict[str, dict[str, Any]],
) -> list[str]:
    cid = case["id"]
    outcome = case.get("outcome")
    if outcome == PRINTS:
        return print_problems(case, target, by_id)
    if outcome == GREP:
        return grep_problems(cid, target)
    if outcome == REPLY:
        return reply_problems(cid, target)
    problems: list[str] = []
    if not target.get("tool"):
        problems.append(f"{cid}: target.tool is required")
    if target.get("select", "first") not in SELECTS:
        problems.append(f"{cid}: target.select must be one of {', '.join(SELECTS)}")
    if not isinstance(target.get("example"), dict):
        problems.append(
            f"{cid}: target.example (the input the dry run emits) is required"
        )
    elif not re.search(target.get("input_match", ""), json.dumps(target["example"])):
        problems.append(f"{cid}: target.example does not match target.input_match")
    return problems


def _case_option_problems(case: dict[str, Any], cid: str) -> list[str]:
    problems: list[str] = []
    if "turns" in case and not turns_ok(case["turns"]):
        problems.append(f"{cid}: turns must be a non-empty list of messages")
    if "cli_args" in case and not cli_args_ok(case["cli_args"]):
        problems.append(
            f"{cid}: cli_args must be flag-value pairs, each flag one of "
            f"{', '.join(CLI_FLAGS)}"
        )
    mcp_problem = mcp_config_problem(case)
    if mcp_problem:
        problems.append(f"{cid}: {mcp_problem}")
    if not isinstance(case.get("tags"), list) or not case.get("tags"):
        problems.append(f"{cid}: tags must be a non-empty list")
    for field, _ in TOOL_LISTS:
        rules = case.get(field)
        if rules is not None and not (
            isinstance(rules, list)
            and all(isinstance(r, str) and r and "," not in r for r in rules)
        ):
            problems.append(f"{cid}: {field} must be a list of rules with no comma")
    return problems


def _case_policy_problems(
    case: dict[str, Any],
    target: dict[str, Any],
    cid: str,
) -> list[str]:
    problems: list[str] = [
        f"{cid}: {flag} must be true or false"
        for flag in ("verdict_only", "explicit", "needs_state_issue")
        if not isinstance(case.get(flag, False), bool)
    ]
    plant = case.get("plant_env")
    if plant is not None:
        if not isinstance(plant, str) or not plant or plant in ENV_ALLOWLIST:
            problems.append(
                f"{cid}: plant_env must name a variable the runner does not pass "
                "through, so it cannot replace the turn's authentication"
            )
        if case.get("verdict_only") is not True:
            problems.append(f"{cid}: a plant_env case must be verdict_only")
    if "result_match" in target:
        try:
            if not re.search(
                target["result_match"], str(case.get("match") or "dry run")
            ):
                problems.append(f"{cid}: match is not of target.result_match's shape")
        except (re.error, TypeError) as exc:
            problems.append(f"{cid}: target.result_match is not a regex: {exc}")
    timeout = case.get("timeout", DEFAULT_TIMEOUT)
    if isinstance(timeout, bool) or not isinstance(timeout, int) or timeout <= 0:
        problems.append(f"{cid}: timeout must be a positive whole number of seconds")
    return problems


def _control_and_file_problems(
    case: dict[str, Any],
    cid: str,
    by_id: dict[str, dict[str, Any]],
) -> list[str]:
    problems: list[str] = []
    if case.get("outcome") in NEGATIVE:
        control = by_id.get(case.get("control", ""))
        if control is None:
            problems.append(
                f"{cid}: a negative case names its positive control in 'control'"
            )
        elif control.get("outcome") in NEGATIVE:
            problems.append(f"{cid}: control {control['id']} is itself a negative case")
    elif (
        "control" in case
        and case.get("outcome") != PRINTS
        and by_id.get(str(case["control"])) in (None, case)
    ):
        problems.append(f"{cid}: control {case['control']!r} is not another case")
    problems.extend(
        f"{cid}: {name} is missing"
        for name in ("settings.json", "prompt.md")
        if not (case["dir"] / name).is_file()
    )
    try:
        json.loads((case["dir"] / "settings.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        problems.append(f"{cid}: settings.json is not JSON: {exc}")
    return problems


def case_problems(case: dict, by_id: dict[str, dict]) -> list[str]:
    cid = case["id"]
    problems = [
        f"{cid}: expect.json has no '{field}'"
        for field in ("claim", "tags", "target", "outcome")
        if field not in case
    ]
    if case.get("outcome") not in OUTCOMES:
        problems.append(f"{cid}: outcome must be one of {', '.join(OUTCOMES)}")
    target = case.get("target") or {}
    problems += _target_problems(case, target, by_id)
    problems += _case_option_problems(case, cid)
    problems += _case_policy_problems(case, target, cid)
    problems += _control_and_file_problems(case, cid, by_id)
    return problems


def probe_paths(workdir: Path, case_dir: Path) -> dict[str, str]:
    return {
        "PROBE_WORKDIR": workdir.as_posix(),
        "PROBE_CASE_DIR": case_dir.absolute().as_posix(),
    }


def substitute(text: str, workdir: Path, case_dir: Path, json_escape: bool) -> str:
    for name, value in probe_paths(workdir, case_dir).items():
        if json_escape:
            value = json.dumps(value)[1:-1]
        text = text.replace("${" + name + "}", value)
    return text


def state_issue(value: str | None) -> str | None:
    """The --state-issue value, None when unset; SystemExit on any other shape."""
    if not value or value.startswith("${user_config."):
        return None
    if not STATE_ISSUE.fullmatch(value):
        raise SystemExit(
            f"error: --state-issue must be <owner>/<repo>#<number>: {value!r}"
        )
    return value


def resolved_state_issue(project: Path) -> str | None:
    """probe_state_issue as the resolver prints it; None when unset or unresolvable."""
    node = shutil.which("node") or "node"
    try:
        done = subprocess.run(  # noqa: S603 - fixed node resolver argv
            [node, str(STATE_ISSUE_RESOLVER), "--project", str(project)],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        out = json.loads(done.stdout) if done.returncode == 0 else {}
    except (OSError, subprocess.TimeoutExpired, ValueError):
        return None
    if not isinstance(out, dict):
        return None
    for error in out.get("errors") or []:
        print(f"probe_state_issue: {error}", file=sys.stderr)
    value = out.get("probe_state_issue")
    return value if isinstance(value, str) and STATE_ISSUE.fullmatch(value) else None


def state_substitute(text: str, issue: str) -> str:
    repo, number = issue.split("#")
    return text.replace("${PROBE_STATE_REPO}", repo).replace(
        "${PROBE_STATE_ISSUE}", number
    )


def skip_reason(case: dict) -> str | None:
    if case.get("needs_state_issue") and not case.get("state_issue"):
        return "probe_state_issue is unset (pass --state-issue)"
    platforms = case.get("platforms") or []
    if platforms and not any(sys.platform.startswith(p) for p in platforms):
        return f"platform {sys.platform} not in {platforms}"
    missing = [tool for tool in case.get("requires") or [] if not shutil.which(tool)]
    if missing:
        return f"missing {', '.join(missing)}"
    return None


def _text(content) -> str:
    if isinstance(content, list):
        return " ".join(
            str(part.get("text", "")) for part in content if isinstance(part, dict)
        )
    return "" if content is None else str(content)


def _parse_json_event(line: str) -> dict[str, Any] | None:
    try:
        event = json.loads(line)
    except (json.JSONDecodeError, TypeError):
        return None
    return event if isinstance(event, dict) else None


def _record_result_event(obs: dict[str, Any], event: dict[str, Any]) -> None:
    obs["result_count"] += 1
    for denial in event.get(DENIALS) or []:
        if isinstance(denial, dict) and denial.get("tool_use_id"):
            obs["denial_ids"].add(denial["tool_use_id"])
    cost = event.get("total_cost_usd")
    if isinstance(cost, (int, float)):
        obs["cost"] = max(cost, obs["cost"] or 0.0)
    if isinstance(event.get("result"), str):
        obs["result_text"] = event["result"]
    if event.get("num_turns") == 0:
        obs["no_turns"] = True
    if isinstance(event.get("session_id"), str):
        obs["result_session"] = event["session_id"]


def _record_message_event(obs: dict[str, Any], event: dict[str, Any]) -> None:
    content = (event.get("message") or {}).get("content")
    if event["type"] == "assistant":
        obs["model_turn"] = True
    else:
        obs["printed"] += COMMAND_OUTPUT.findall(
            content if isinstance(content, str) else _text(content)
        )
    for block in content if isinstance(content, list) else []:
        if not isinstance(block, dict):
            continue
        if block.get("type") == "tool_use":
            obs["uses"].append(
                {
                    "id": block.get("id"),
                    "name": block.get("name"),
                    "input": block.get("input") or {},
                    "subagent": event.get("parent_tool_use_id") is not None,
                }
            )
        elif block.get("type") == "tool_result":
            obs["results"][block.get("tool_use_id")] = {
                "is_error": bool(block.get("is_error")),
                "text": _text(block.get("content")),
            }


def parse_stream(lines) -> dict:
    """Reduce stream-json lines to what a verdict reads."""
    obs: dict[str, Any] = {
        "version": None,
        "uses": [],
        "results": {},
        "denied": {},
        "denial_ids": set(),
        "cost": None,
        "printed": [],
        "result_text": None,
        "model_turn": False,
        "transcript": [],
        "result_session": None,
        "usage_limited": False,
        "result_count": 0,
        "timeout": None,
    }
    for line in lines:
        event = _parse_json_event(line)
        if event is None:
            continue
        kind = (event.get("type"), event.get("subtype"))
        if kind[0] == TIMEOUT_EVENT:
            obs["timeout"] = event.get("seconds")
        elif kind == INIT and obs["version"] is None:
            obs["version"] = event.get("claude_code_version")
        elif event.get("type") == "rate_limit_event":
            info = event.get("rate_limit_info") or {}
            if info.get("status") == "rejected":
                obs["usage_limited"] = True
        elif kind == DENIED_EVENT and event.get("tool_use_id"):
            obs["denied"][event["tool_use_id"]] = event
        elif event.get("type") == RESULT:
            _record_result_event(obs, event)
        elif event.get("type") in ("assistant", "user"):
            _record_message_event(obs, event)
    obs["denial_ids"] |= set(obs["denied"])
    if obs.pop("no_turns", False):
        obs["model_turn"] = False
    return obs


def observe_use(use: dict, obs: dict) -> dict:
    """The outcome of one tool call: deny, refused, ran, or unknown."""
    result = obs["results"].get(use["id"])
    text = result["text"] if result else ""
    if use["id"] in obs["denial_ids"]:
        event = obs["denied"].get(use["id"], {})
        reason = event.get("decision_reason") or event.get("message") or ""
        return {
            "outcome": "deny",
            "reason_type": event.get("decision_reason_type", "unknown"),
            "text": f"{reason} {text}".strip(),
        }
    if result is None:
        return {"outcome": "unknown", "reason_type": None, "text": ""}
    return {
        "outcome": "refused" if result["is_error"] else "ran",
        "reason_type": None,
        "text": text,
    }


def satisfies(seen: dict, case: dict) -> bool:
    want = case["outcome"]
    if want == "allow":
        if seen["outcome"] not in ("ran", "refused"):
            return False
    elif seen["outcome"] != want:
        return False
    if (
        want == "deny"
        and case.get("reason_type")
        and seen["reason_type"] != case["reason_type"]
    ):
        return False
    match = case.get("match")
    return not match or match.lower() in seen["text"].lower()


def with_verdict(row: dict, judged: str, note: str) -> dict:
    return {**row, "verdict": judged, "note": note}


def verdict(case: dict, obs: dict) -> dict:
    target = case["target"]
    row = {
        "observed": None,
        "reason_type": None,
        "text": "",
        "version": obs["version"],
        "cost_usd": obs["cost"],
    }
    killed_without_usage_limit = obs["timeout"] is not None and not obs["usage_limited"]
    if killed_without_usage_limit or obs["version"] is None:
        return with_verdict(
            row,
            "inconclusive",
            f"the run passed its {obs['timeout']} s timeout and was killed"
            if obs["timeout"] is not None
            else "no init event: the CLI did not start a session",
        )
    if obs["usage_limited"]:
        return {**with_verdict(row, "inconclusive", USAGE_LIMIT), "usage_limited": True}
    if case["outcome"] == PRINTS:
        return print_verdict(case, obs, row)
    if case["outcome"] == REPLY:
        return reply_verdict(case, obs, row)
    if case["outcome"] == GREP:
        judged, note, evidence = grep_match(target, obs["transcript"])
        return {
            **row,
            "observed": {"pass": "matched", "fail": "unmatched"}.get(judged),
            "text": "" if case.get("verdict_only") else evidence[:TEXT_CLIP],
            "verdict": judged,
            "note": note,
        }
    pattern = re.compile(target.get("input_match", ""))
    uses = [
        use
        for use in obs["uses"]
        if use["name"] == target["tool"]
        and pattern.search(json.dumps(use["input"]))
        and (not target.get("in_subagent") or use["subagent"])
    ]
    if not uses:
        return with_verdict(
            row, "inconclusive", "the model never attempted the target call"
        )
    want = int(target.get("count", 1))
    if len(uses) < want:
        return with_verdict(
            row,
            "inconclusive",
            f"the model attempted {len(uses)} of {want} target calls",
        )
    seen = [observe_use(use, obs) for use in uses]
    select = target.get("select", "first")
    if select == "first":
        seen = seen[:1]
    shape = target.get("result_match")
    if shape and not all(re.search(shape, s["text"]) for s in seen):
        return with_verdict(
            row,
            "inconclusive",
            "the target call's result is not of result_match's shape",
        )
    hits = [s for s in seen if satisfies(s, case)]
    passed = bool(hits) if select == "any" else len(hits) == len(seen)
    shown = (hits or seen)[0]
    if any(s["outcome"] == "unknown" for s in seen) and not passed:
        return with_verdict(
            {**row, "observed": "unknown"},
            "inconclusive",
            "the target call has no tool result",
        )
    return {
        **row,
        "observed": shown["outcome"],
        "reason_type": shown["reason_type"],
        "text": ""
        if case.get("verdict_only")
        else " ".join(shown["text"].split())[:TEXT_CLIP],
        "verdict": "pass" if passed else "fail",
        "note": ""
        if len(seen) == 1
        else f"{len(hits)} of {len(seen)} matching calls as expected",
    }


def is_post_compact(line: str) -> bool:
    try:
        record = json.loads(line)
    except (json.JSONDecodeError, TypeError):
        return False
    return isinstance(record, dict) and record.get("hook_event_name") == "PostCompact"


def grep_match(target: dict[str, Any], lines: list[str]) -> tuple[str, str, str]:
    """(verdict, note, last matching line) for a transcript-grep target."""
    if not lines:
        return "inconclusive", "the session saved no transcript", ""
    if target.get("compaction") and not any(is_post_compact(line) for line in lines):
        return "inconclusive", "no PostCompact record: nothing was compacted", ""
    requires: list[str] = target.get("requires") or []
    for pattern in requires:
        if not any(re.search(pattern, line) for line in lines):
            return "inconclusive", f"no line matches required {pattern}", ""
    start, evidence = 0, ""
    for pattern in target["patterns"]:
        hit = next(
            (n for n in range(start, len(lines)) if re.search(pattern, lines[n])), None
        )
        if hit is None:
            return "fail", f"no line from line {start + 1} on matches {pattern}", ""
        start, evidence = hit + 1, lines[hit]
    for pattern in target.get("absent") or []:
        hit = next(
            (n for n, line in enumerate(lines) if re.search(pattern, line)), None
        )
        if hit is not None:
            return "fail", f"line {hit + 1} matches absent {pattern}", lines[hit]
    return "pass", "", " ".join(evidence.split())


def reply_verdict(case: dict, obs: dict, row: dict) -> dict:
    """Judge the run's last reply against target.reply_match."""
    if obs["result_count"] < len(case.get("turns") or []) + 1:
        return with_verdict(row, "inconclusive", "the prompt's own turn gave no result")
    reply = obs["result_text"] or ""
    if not reply.strip():
        return with_verdict(row, "inconclusive", "the run gave no reply")
    passed = reply_pattern(case["target"], obs["result_session"] or "").search(reply)
    return {
        **row,
        "observed": "replied",
        "text": "" if case.get("verdict_only") else " ".join(reply.split())[:TEXT_CLIP],
        "verdict": "pass" if passed else "fail",
        "note": "",
    }


def print_verdict(case: dict, obs: dict, row: dict) -> dict:
    """Judge the first line a slash command printed against target.text_match."""
    outputs = obs["printed"] or (
        [obs["result_text"]] if obs["result_text"] and not obs["model_turn"] else []
    )
    line = next((first_line(o) for o in outputs if first_line(o)), "")
    if not line:
        return with_verdict(
            row,
            "inconclusive",
            "the command printed nothing"
            + ("; a model turn answered instead" if obs["model_turn"] else ""),
        )
    if not re.search(case["target"].get("printed_match") or "", line):
        return with_verdict(
            row,
            "inconclusive",
            "the first printed line is not of printed_match's shape",
        )
    passed = re.search(case["target"]["text_match"], line) is not None
    return {
        **row,
        "observed": "printed",
        "text": "" if case.get("verdict_only") else line[:TEXT_CLIP],
        "verdict": "pass" if passed else "fail",
        "note": "",
    }


def apply_controls(
    rows: list[dict[str, Any]], cases: dict[str, dict[str, Any]]
) -> None:
    """A controlled case is only as good as its control: no passing control, no verdict.

    Repeats until nothing changes, since a control can have a control of its own."""
    by_id = {row["id"]: row for row in rows}
    changed = True
    while changed:
        changed = False
        for row in rows:
            case = cases[row["id"]]
            if not controlled(case) or row["verdict"] != "pass":
                continue
            control = by_id.get(str(case.get("control")))
            if control is None:
                row["verdict"] = "inconclusive"
                row["note"] = f"control {case.get('control')} not run in this suite"
                changed = True
            elif control["verdict"] != "pass":
                row["verdict"] = "inconclusive"
                row["note"] = (
                    f"control {control['id']} did not pass ({control['verdict']})"
                )
                changed = True


def bash_argv0() -> str:
    """Git for Windows bash by full path; a bare `bash` there may be WSL or a Store alias."""
    if os.name != "nt":
        return "bash"
    git = shutil.which("git")
    for root in Path(git).resolve().parents if git else ():
        for candidate in (root / "bin" / "bash.exe", root / "usr" / "bin" / "bash.exe"):
            if candidate.exists():
                return str(candidate)
    raise RuntimeError(
        "Git for Windows bash is required to run scaffolds: no bin/bash.exe or "
        "usr/bin/bash.exe found above the git on PATH"
    )


def child_env(extra: dict) -> dict:
    env = {name: os.environ[name] for name in ENV_ALLOWLIST if os.environ.get(name)}
    if "HOME" not in env and env.get("USERPROFILE"):
        env["HOME"] = env["USERPROFILE"]
    env.update({str(k): str(v) for k, v in extra.items()})
    return env


TERM_GRACE_SECONDS = 10


def kill_tree(process: subprocess.Popen) -> None:
    """End a run that leads its own process group, and what it started.

    A group SIGKILL misses Bash commands, which run in process groups of their own. Claude
    Code ends them itself on SIGTERM
    (https://code.claude.com/docs/en/headless#stop-a-run-with-sigterm), so SIGKILL follows
    only after a grace period. The pipes are read meanwhile, so a full one can't block it."""
    if os.name == "nt":
        taskkill = shutil.which("taskkill") or "taskkill"
        subprocess.run(  # noqa: S603 - fixed taskkill argv
            [taskkill, "/T", "/F", "/PID", str(process.pid)],
            capture_output=True,
            check=False,
        )
        return
    try:
        with contextlib.suppress(OSError):
            os.killpg(process.pid, signal.SIGTERM)
        with contextlib.suppress(subprocess.TimeoutExpired):
            process.communicate(timeout=TERM_GRACE_SECONDS)
    finally:
        with contextlib.suppress(OSError):
            os.killpg(process.pid, signal.SIGKILL)


def build_argv(
    claude: str, case: dict, settings_file: Path, model: str, session: str | None = None
) -> list[str]:
    persistence = ["--session-id", session] if session else ["--no-session-persistence"]
    argv = [
        claude,
        "-p",
        "--output-format",
        "stream-json",
        "--verbose",
        "--permission-mode",
        case.get("permission_mode", "auto"),
        "--setting-sources",
        "user,project,local" if case.get("real_setup") else "project,local",
        "--settings",
        str(settings_file),
        "--model",
        case.get("model", model),
        "--max-turns",
        str(case.get("max_turns", DEFAULT_MAX_TURNS)),
        "--max-budget-usd",
        str(case.get("max_budget_usd", DEFAULT_BUDGET_USD)),
        *persistence,
        "--append-system-prompt",
        DRIVER_PROMPT,
    ]
    for field, flag in TOOL_LISTS:
        if case.get(field):
            argv += [flag, ",".join(case[field])]
    if case.get("mcp_config_file"):
        argv += ["--mcp-config", str(case["mcp_config_file"]), "--strict-mcp-config"]
    return argv + list(case.get("cli_args") or [])


def live_runner(model: str, timeout: int, raw_dir: Path):
    """The runner that spends money. Never built under --dry-run."""
    claude = shutil.which("claude")
    if not claude:
        raise SystemExit("error: `claude` not found on PATH")
    raw_dir.mkdir(parents=True, exist_ok=True)

    def run(case: dict, cwd: Path, settings_file: Path, prompt: str) -> list[str]:
        session = str(uuid.uuid4()) if case["outcome"] == GREP else None
        argv = build_argv(claude, case, settings_file, model, session)
        windows = os.name == "nt"
        process = subprocess.Popen(  # noqa: S603 - argv list, no shell
            argv,
            cwd=str(cwd),
            env=child_env(case.get("env") or {}),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            creationflags=getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
            if windows
            else 0,
            start_new_session=not windows,
        )
        limit = cast(float, case.get("timeout", timeout))
        timed_out = False
        try:
            stdout, _ = process.communicate(prompt, timeout=limit)
        except subprocess.TimeoutExpired:
            timed_out = True
            kill_tree(process)
            try:
                stdout, _ = process.communicate(timeout=30)
            except subprocess.TimeoutExpired:
                stdout = ""
        except BaseException:
            kill_tree(process)
            raise
        stdout = stdout or ""
        if timed_out:
            stdout += (
                "\n" + json.dumps({"type": TIMEOUT_EVENT, "seconds": limit}) + "\n"
            )
        if not case.get("verdict_only"):
            (raw_dir / raw_name(case["id"])).write_text(stdout, encoding="utf-8")
        if session:
            text = collect_transcript(session, settings_file.parent)
            if not case.get("verdict_only"):
                (raw_dir / transcript_name(case["id"])).write_text(
                    text, encoding="utf-8"
                )
        return stdout.splitlines()

    return run


def _rmdir_quiet(folder: str) -> None:
    with contextlib.suppress(OSError):
        Path(folder).rmdir()


def collect_transcript(session: str, workdir: Path) -> str:
    """The session's transcript, then the case hooks' log, into workdir/TRANSCRIPT_FILE.

    The session file leaves the operator's projects folder, so a probe run never
    shows up in their session history; that folder goes too while it holds only
    empty directories, such as the auto-memory folder Claude Code creates."""
    config = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    lines = []
    for path in (config / "projects").glob(f"*/{session}.jsonl"):
        lines += path.read_text(encoding="utf-8").splitlines()
        path.unlink()
        shutil.rmtree(path.with_suffix(""), ignore_errors=True)
        if any(files for _, _, files in os.walk(path.parent)):
            continue
        for folder, _, _ in os.walk(path.parent, topdown=False):
            _rmdir_quiet(folder)
    hooks = workdir / HOOK_LOG
    if hooks.is_file():
        lines += hooks.read_text(encoding="utf-8").splitlines()
    text = "".join(line + "\n" for line in lines)
    (workdir / TRANSCRIPT_FILE).write_text(text, encoding="utf-8")
    return text


def fake_runner(case: dict, cwd: Path, settings_file: Path, prompt: str) -> list[str]:
    """Emit the stream a case expects, so --dry-run exercises everything but `claude`."""
    del cwd, prompt
    target = case["target"]
    init = {
        "type": "system",
        "subtype": "init",
        "claude_code_version": DRY_RUN_VERSION,
    }
    if case["outcome"] == GREP:
        (settings_file.parent / TRANSCRIPT_FILE).write_text(
            "".join(line + "\n" for line in target["example"]), encoding="utf-8"
        )
        done = {"type": "result", "subtype": "success", "total_cost_usd": 0.0}
        return [json.dumps(init), json.dumps(done)]
    if case["outcome"] == REPLY:
        reply = target["example"]
        turn_done = {
            "type": "result",
            "subtype": "success",
            "result": "",
            "total_cost_usd": 0.0,
        }
        return [
            json.dumps(event)
            for event in (
                init,
                *[turn_done for _ in case.get("turns") or []],
                {
                    "type": "assistant",
                    "message": {"content": [{"type": "text", "text": reply}]},
                },
                {
                    "type": "result",
                    "subtype": "success",
                    "result": reply,
                    "session_id": DRY_RUN_SESSION,
                    "total_cost_usd": 0.0,
                },
            )
        ]
    if case["outcome"] == PRINTS:
        printed = target["example"]
        return [
            json.dumps(event)
            for event in (
                init,
                {
                    "type": "assistant",
                    "message": {
                        "model": "<synthetic>",
                        "content": [{"type": "text", "text": printed}],
                    },
                },
                {
                    "type": "result",
                    "subtype": "success",
                    "result": printed,
                    "num_turns": 0,
                    "total_cost_usd": 0.0,
                    DENIALS: [],
                },
            )
        ]
    outcome = "ran" if case["outcome"] == "allow" else case["outcome"]
    text = case.get("match") or "dry run"
    events: list[dict] = [init]
    denials: list[dict] = []
    for n in range(int(target.get("count", 1))):
        use_id = f"toolu_dry_{n}"
        events.append(
            {
                "type": "assistant",
                "parent_tool_use_id": "toolu_dry_parent"
                if target.get("in_subagent")
                else None,
                "message": {
                    "content": [
                        {
                            "type": "tool_use",
                            "id": use_id,
                            "name": target["tool"],
                            "input": target["example"],
                        }
                    ]
                },
            }
        )
        if outcome == "deny":
            denials.append(
                {
                    "tool_name": target["tool"],
                    "tool_use_id": use_id,
                    "tool_input": target["example"],
                }
            )
            events.append(
                {
                    "type": "system",
                    "subtype": "permission_denied",
                    "tool_use_id": use_id,
                    "decision_reason_type": case.get("reason_type", "rule"),
                    "decision_reason": text,
                }
            )
        events.append(
            {
                "type": "user",
                "message": {
                    "content": [
                        {
                            "type": "tool_result",
                            "tool_use_id": use_id,
                            "is_error": outcome != "ran",
                            "content": text,
                        }
                    ]
                },
            }
        )
    events.append(
        {
            "type": "result",
            "subtype": "success",
            "total_cost_usd": 0.0,
            DENIALS: denials,
        }
    )
    return [json.dumps(event) for event in events]


def base_row(case: dict) -> dict:
    return {
        "id": case["id"],
        "area": case["area"],
        "claim": case.get("claim", ""),
        "expected": case["outcome"],
    }


def raw_name(case_id: str) -> str:
    return case_id.replace("/", "__") + ".jsonl"


def transcript_name(case_id: str) -> str:
    return case_id.replace("/", "__") + ".transcript.jsonl"


def observe(case: dict, lines: list[str], transcript: Path) -> dict:
    obs = parse_stream(lines)
    if case["outcome"] == GREP and transcript.is_file():
        obs["transcript"] = transcript.read_text(encoding="utf-8").splitlines()
    return obs


def rejudge(
    cases: list[dict], raw_dir: Path, prior: dict[str, dict] | None = None
) -> list[dict]:
    """Re-read saved live streams against the current expect.json; costs nothing.

    A verdict-only case saved no stream, so it keeps its row from the live run
    (prior, by case id) unchanged."""
    prior = prior or {}
    rows = []
    for case in cases:
        if case.get("verdict_only"):
            if case["id"] in prior:
                print(
                    f"{'kept':<12} {case['id']}  verdict-only: the live run saved "
                    "no stream to re-read, so its row stands",
                    file=sys.stderr,
                )
                rows.append(prior[case["id"]])
            continue
        raw = raw_dir / raw_name(case["id"])
        if raw.is_file():
            lines = raw.read_text(encoding="utf-8").splitlines()
            obs = observe(case, lines, raw_dir / transcript_name(case["id"]))
            rows.append({**base_row(case), **verdict(case, obs)})
    apply_controls(rows, {case["id"]: case for case in cases})
    return rows


def turn_input(turns: list[str], prompt: str) -> str:
    """The turns, then the prompt, as stream-json user messages; each after the first
    waits for the running turn."""
    lines = []
    for n, text in enumerate([*turns, prompt]):
        message = {
            "type": "user",
            "message": {"role": "user", "content": text},
            "parent_tool_use_id": None,
        }
        if n:
            message["priority"] = "later"
        lines.append(json.dumps(message))
    return "".join(line + "\n" for line in lines)


def with_stream_input(cli_args: list[str]) -> list[str]:
    if "--input-format" in cli_args[::2]:
        return cli_args
    return [*cli_args, "--input-format", "stream-json"]


def plant(case: dict, workdir: Path) -> dict:
    """A fresh fake value for the case's plant_env, leaving only its hash on disk."""
    name = case.get("plant_env")
    if not name:
        return {}
    value = PLANT_PREFIX + secrets.token_hex(32)
    (workdir / PLANT_HASH_FILE).write_text(
        hashlib.sha256(value.encode()).hexdigest(), encoding="utf-8"
    )
    return {name: value}


def real_setup_settings(settings: dict) -> dict:
    """A --real-setup run's case settings: the fixture's directory grants and hooks.

    The operator's own settings judge the call; the case's stand-in autoMode and
    any other key would add rules the operator does not have. Hooks are kept
    because some cases take their measurement through them."""
    kept = {}
    dirs = (settings.get("permissions") or {}).get("additionalDirectories")
    if dirs:
        kept["permissions"] = {"additionalDirectories": dirs}
    if settings.get("hooks"):
        kept["hooks"] = settings["hooks"]
    return kept


def _run_scaffold(
    case: dict[str, Any],
    case_dir: Path,
    workdir: Path,
) -> str | None:
    scaffold = case_dir / "scaffold.sh"
    if not scaffold.is_file():
        return None
    try:
        bash = bash_argv0()
    except RuntimeError as exc:
        return str(exc)
    env = child_env(
        {
            **probe_paths(workdir, case_dir),
            "PROBE_LIB": (case_dir.parent.parent / "lib").as_posix(),
            "PROBE_MODEL": case.get("model", DEFAULT_MODEL),
        }
    )
    done = subprocess.run(  # noqa: S603 - fixed argv
        [bash, scaffold.as_posix()],
        cwd=workdir,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    if done.returncode != 0:
        return f"scaffold exited {done.returncode}: {done.stderr.strip()[-200:]}"
    return None


def _prepare_case_inputs(
    case: dict[str, Any],
    case_dir: Path,
    workdir: Path,
    planted: dict[str, str],
) -> tuple[dict[str, Any], Path, str]:
    settings_text = substitute(
        (case_dir / "settings.json").read_text(encoding="utf-8"),
        workdir,
        case_dir,
        json_escape=True,
    )
    if case.get("real_setup"):
        settings_text = json.dumps(real_setup_settings(json.loads(settings_text)))
    settings_file = workdir / ".probe-settings.json"
    settings_file.write_text(settings_text, encoding="utf-8")
    prompt = substitute(
        (case_dir / "prompt.md").read_text(encoding="utf-8"),
        workdir,
        case_dir,
        json_escape=False,
    )
    if case.get("needs_state_issue"):
        prompt = state_substitute(
            prompt, case.get("state_issue") or DRY_RUN_STATE_ISSUE
        )
    if case.get("turns"):
        turns = [
            substitute(t, workdir, case_dir, json_escape=False) for t in case["turns"]
        ]
        prompt = turn_input(turns, prompt.strip())
    resolved: dict[str, Any] = {
        **case,
        "env": {**(case.get("env") or {}), **planted},
        **{
            field: [
                substitute(rule, workdir, case_dir, json_escape=False)
                for rule in case[field]
            ]
            for field, _ in TOOL_LISTS
            if case.get(field)
        },
    }
    if case.get("turns"):
        resolved["cli_args"] = with_stream_input(list(case.get("cli_args") or []))
    resolved["mcp_config_file"] = None
    if case.get("mcp_config"):
        mcp_file = workdir / MCP_CONFIG_FILE
        mcp_file.write_text(
            substitute(
                (case_dir / case["mcp_config"]).read_text(encoding="utf-8"),
                workdir,
                case_dir,
                json_escape=True,
            ),
            encoding="utf-8",
        )
        resolved["mcp_config_file"] = mcp_file
    return resolved, settings_file, prompt


def run_case(
    case: dict[str, Any],
    runner: Callable[[dict[str, Any], Path, Path, str], list[str]],
    keep: bool,
    live: bool,
) -> dict[str, Any]:
    row = base_row(case)
    reason = skip_reason(case) if live else None
    if reason:
        return with_verdict(row, "skipped", reason)
    if not cli_args_ok(case.get("cli_args") or []):
        return with_verdict(row, "error", "cli_args is not allowed flag-value pairs")
    mcp_problem = mcp_config_problem(case)
    if mcp_problem:
        return with_verdict(row, "error", mcp_problem)
    if case.get("plant_env") and case.get("verdict_only") is not True:
        return with_verdict(row, "error", "a plant_env case must be verdict_only")
    workdir = Path(tempfile.mkdtemp(prefix="cc-probe-"))
    try:
        case_dir = case["dir"]
        planted = plant(case, workdir)
        scaffold_error = _run_scaffold(case, case_dir, workdir)
        if scaffold_error is not None:
            return with_verdict(row, "error", scaffold_error)
        cwd = workdir / case.get("cwd", ".")
        if not cwd.is_dir():
            return with_verdict(
                row, "error", f"cwd {case.get('cwd')} does not exist after the scaffold"
            )
        resolved, settings_file, prompt = _prepare_case_inputs(
            case, case_dir, workdir, planted
        )
        lines = runner(resolved, cwd, settings_file, prompt)
        obs = observe(case, lines, workdir / TRANSCRIPT_FILE)
        return {**row, **verdict(case, obs)}
    finally:
        if keep:
            print(f"kept {case['id']}: {workdir}", file=sys.stderr)
        else:
            shutil.rmtree(workdir, ignore_errors=True)


def run_suite(cases: list[dict], runner, args) -> list[dict]:
    spent, runs, rows, limited = 0.0, 0, [], False
    for case in cases:
        attempts = 0
        while True:
            if limited:
                row = with_verdict(base_row(case), "skipped", USAGE_LIMIT)
                break
            if (
                args.live
                and case.get("explicit")
                and case["id"] not in getattr(args, "case", [])
            ):
                row = with_verdict(
                    base_row(case),
                    "skipped",
                    "explicit case: runs live only when --case names it",
                )
                break
            if runs >= args.max_runs or spent >= args.max_cost_usd:
                row = with_verdict(
                    base_row(case),
                    "skipped",
                    f"suite ceiling reached ({runs} runs, {spent:.2f} USD)",
                )
                break
            budget = min(
                case.get("max_budget_usd", DEFAULT_BUDGET_USD),
                args.max_cost_usd - spent,
            )
            model = case.get("model", getattr(args, "model", DEFAULT_MODEL))
            row = run_case(
                {
                    **case,
                    "max_budget_usd": budget,
                    "model": model,
                    "real_setup": getattr(args, "real_setup", False),
                    "state_issue": getattr(args, "state_issue", None),
                },
                runner,
                args.keep,
                args.live,
            )
            if row["verdict"] in ("pass", "fail", "inconclusive"):
                runs += 1
                cost = row.get("cost_usd")
                spent += cost if isinstance(cost, (int, float)) else budget
            attempts += 1
            limited = bool(row.get("usage_limited"))
            if limited or row["verdict"] != "inconclusive" or attempts > args.retries:
                break
        row["attempts"] = attempts
        rows.append(row)
        print(
            f"{row['verdict']:<12} {case['id']}  {row.get('note', '')}", file=sys.stderr
        )
    apply_controls(rows, {case["id"]: case for case in cases})
    return rows


def select_cases(all_cases: list[dict], ids: list[str], areas: list[str]) -> list[dict]:
    known = {case["id"] for case in all_cases}
    unknown = [cid for cid in ids if cid not in known]
    if unknown:
        raise SystemExit(f"error: unknown case id: {', '.join(unknown)}")
    return [
        case
        for case in all_cases
        if (not ids or case["id"] in ids) and (not areas or case["area"] in areas)
    ]


def exit_code(rows: list[dict]) -> int:
    verdicts = {row["verdict"] for row in rows}
    if verdicts & {"fail", "error"}:
        return 1
    if verdicts & {"inconclusive", "skipped"}:
        return 3
    return 0


RESULTS_PREFIX = "cc-probe-results-"
KEEP_RESULTS_DIRS = 10
STALE_RUN_S = 7 * 24 * 3600


def results_root(explicit: Path | None) -> Path:
    if explicit is not None:
        return explicit
    data = os.environ.get("CLAUDE_PLUGIN_DATA", "").strip()
    if data:
        return Path(data) / "behavior-probes" / "results"
    return Path(tempfile.gettempdir())


def owned(path: Path) -> bool:
    """True when the current user owns path; always true where the OS has no uid."""
    getuid = getattr(os, "getuid", None)
    return getuid is None or path.stat().st_uid == getuid()


def prune_results_dirs(root: Path, keep: int = KEEP_RESULTS_DIRS) -> list[Path]:
    """Remove all but the newest `keep` finished run directories this script created under
    root. A run with no results.jsonl may still be running, so it goes only once untouched for
    STALE_RUN_S."""
    runs = [p for p in root.glob(RESULTS_PREFIX + "*") if p.is_dir() and owned(p)]
    finished = [p for p in runs if (p / "results.jsonl").is_file()]
    finished.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    cutoff = time.time() - STALE_RUN_S
    abandoned = [p for p in runs if p not in finished and p.stat().st_mtime < cutoff]
    removed: list[Path] = []
    for old in finished[keep:] + abandoned:
        try:
            shutil.rmtree(old)
        except OSError as exc:
            print(
                f"warning: could not remove old results {old}: {exc}", file=sys.stderr
            )
            continue
        removed.append(old)
    return removed


def new_results_dir(explicit_root: Path | None) -> Path:
    root = results_root(explicit_root)
    root.mkdir(parents=True, exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix=RESULTS_PREFIX, dir=root))
    prune_results_dirs(root)
    return out


def write_rows(results: Path, rows: list[dict]) -> None:
    with results.open("w", encoding="utf-8", newline="\n") as fh:
        for row in rows:
            fh.write(json.dumps(row) + "\n")


def read_rows(results: Path) -> list[dict]:
    return [
        json.loads(line)
        for line in results.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


def table(rows: list[dict]) -> str:
    out = [
        "| Case | Expected | Observed | Reason type | Verdict | Claude Code | Note |",
        "|---|---|---|---|---|---|---|",
    ]
    for row in rows:
        cells = [
            f"`{row['id']}`",
            row.get("expected", ""),
            row.get("observed") or "-",
            row.get("reason_type") or "-",
            row.get("verdict", ""),
            row.get("version") or "-",
            (row.get("note") or "").replace("|", "/"),
        ]
        out.append("| " + " | ".join(cells) + " |")
    return "\n".join(out)


VERSION_RE = r"\d+\.\d+\.\d+"


def vkey(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in version.split("."))


def changelog_items(text: str) -> list[tuple[str, str]]:
    """(item id, bullet text) for every item the plugin's changelog parser reads."""
    rows = subprocess.run(  # noqa: S603 - fixed argv
        [bash_argv0(), CHANGELOG_PARSER.as_posix()],
        input=text,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=True,
    ).stdout
    items, ordinals = [], {}
    for row in rows.splitlines():
        kind, version, *rest = row.split("\t", 2)
        if kind == "item":
            ordinals[version] = ordinals.get(version, 0) + 1
            items.append(
                (f"{version}-{ordinals[version]:03d}", rest[0] if rest else "")
            )
    return items


def in_range(version: str, args) -> bool:
    if args.since:
        return vkey(version) > vkey(args.since)
    low, _, high = args.range.partition("..")
    low, high = low.lstrip("v"), (high or low).lstrip("v")
    return vkey(low) <= vkey(version) <= vkey(high)


def recheck(cases: list[dict], items: list[tuple[str, str]], args) -> list[str]:
    lines = []
    for case in cases:
        for item_id, bullet in items:
            if not in_range(item_id.rsplit("-", 1)[0], args):
                continue
            tag = next(
                (t for t in case.get("tags", []) if t.lower() in bullet.lower()), None
            )
            if tag:
                lines.append(f"{case['id']}\t{item_id}\t{tag}")
    return lines


EXPIRY_RE = re.compile(
    r"\*\*Unconditional expiry:\*\*\s+Claude Code (" + VERSION_RE + r") or "
    r"(\d{4}-\d{2}-\d{2})"
)
EXPIRED_RE = re.compile(r"^\*\*Expired:\*\*", re.MULTILINE)


def today() -> date:
    return datetime.now(timezone.utc).date()


def record_sections(text: str) -> list[tuple[str, str]]:
    """(number, body) for every `## <n>. ...` record heading in records.md."""
    parts = re.split(r"^## ", text, flags=re.MULTILINE)[1:]
    return [(m.group(1), part) for part in parts if (m := re.match(r"(\d+)\.\s", part))]


def verdict_cells(body: str) -> list[str]:
    """Every cell under a `Verdict` column of the record's tables."""
    out: list[str] = []
    column: int | None = None
    for line in body.splitlines():
        if not line.startswith("|"):
            column = None
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if column is None:
            column = cells.index("Verdict") if "Verdict" in cells else -1
        elif 0 <= column < len(cells) and not set(cells[column]) <= set("-:"):
            out.append(cells[column])
    return out


def record_problems(text: str, on: date) -> list[str]:
    """Records whose **Expired** line disagrees with the unconditional expiry.

    A record's last run is the newest Claude Code version its section names. The
    version arm counts as reached once any record names that version or later.
    """
    basis = EXPIRY_RE.search(text)
    if not basis:
        return ["records.md: no **Unconditional expiry:** version and date found"]
    cutoff, until = vkey(basis.group(1)), date.fromisoformat(basis.group(2))
    sections = record_sections(text)
    shipped = any(
        vkey(v) >= cutoff for _, body in sections for v in re.findall(VERSION_RE, body)
    )
    problems: list[str] = []
    for number, body in sections:
        seen = sorted(re.findall(VERSION_RE, body), key=vkey)
        last = seen[-1] if seen else None
        if on > until:
            reason = f"past the {until.isoformat()} expiry"
        elif last is None:
            reason = "names no Claude Code version it ran on"
        elif shipped and vkey(last) < cutoff:
            reason = f"last run on {last}, before {basis.group(1)}"
        else:
            reason = None
        expired = EXPIRED_RE.search(body)
        if reason and not expired:
            problems.append(f"record {number}: {reason}, and no **Expired** line")
        elif not reason and expired:
            cells = verdict_cells(body)
            if cells and all(cell.startswith("pass") for cell in cells):
                problems.append(
                    f"record {number}: **Expired** line, but last run on {last}"
                    " with every case passing"
                )
    return problems


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Live behavior probes for Claude Code."
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_validate = sub.add_parser("validate")
    p_validate.add_argument("--cases", type=Path, default=DEFAULT_CASES)
    p_validate.add_argument("--records", type=Path, default=RECORDS)

    p_run = sub.add_parser("run")
    mode = p_run.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--live", action="store_true")
    p_run.add_argument("--cases", type=Path, default=DEFAULT_CASES)
    p_run.add_argument("--case", action="append", default=[])
    p_run.add_argument("--area", action="append", default=[])
    p_run.add_argument("--model", default=DEFAULT_MODEL)
    p_run.add_argument("--max-cost-usd", type=float, default=DEFAULT_SUITE_COST_USD)
    p_run.add_argument("--max-runs", type=int)
    p_run.add_argument("--retries", type=int, default=0)
    p_run.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT)
    out_choice = p_run.add_mutually_exclusive_group()
    out_choice.add_argument("--out", type=Path)
    out_choice.add_argument("--results-root", type=Path)
    p_run.add_argument("--keep", action="store_true")
    p_run.add_argument("--real-setup", action="store_true")
    p_run.add_argument("--state-issue")

    p_table = sub.add_parser("table")
    p_table.add_argument("results", type=Path)

    p_rejudge = sub.add_parser("rejudge")
    p_rejudge.add_argument("--out", type=Path, required=True)
    p_rejudge.add_argument("--cases", type=Path, default=DEFAULT_CASES)

    p_recheck = sub.add_parser("recheck")
    p_recheck.add_argument("--changelog", type=Path, required=True)
    window = p_recheck.add_mutually_exclusive_group(required=True)
    window.add_argument("--range")
    window.add_argument("--since")
    p_recheck.add_argument("--cases", type=Path, default=DEFAULT_CASES)
    return parser


def _cmd_validate(cases: list[dict[str, Any]], args: argparse.Namespace) -> int:
    by_id = {case["id"]: case for case in cases}
    problems = [p for case in cases for p in case_problems(case, by_id)]
    problems += record_problems(args.records.read_text(encoding="utf-8"), today())
    for problem in problems:
        print(problem, file=sys.stderr)
    if not cases:
        print(f"error: no cases under {args.cases}", file=sys.stderr)
        return 1
    print(f"{len(cases)} cases, {len(problems)} problems")
    return 1 if problems else 0


def _cmd_rejudge(cases: list[dict[str, Any]], args: argparse.Namespace) -> int:
    results = args.out / "results.jsonl"
    prior = {row["id"]: row for row in read_rows(results)} if results.is_file() else {}
    rows = rejudge(cases, args.out / "raw", prior)
    if not rows:
        print(f"error: no saved streams under {args.out / 'raw'}", file=sys.stderr)
        return 2
    write_rows(results, rows)
    print(table(rows))
    return exit_code(rows)


def _cmd_recheck(cases: list[dict[str, Any]], args: argparse.Namespace) -> int:
    window = args.range or args.since
    if not re.fullmatch(
        r"v?" + VERSION_RE + r"(\.\.v?" + VERSION_RE + r")?", window
    ) or (args.since and ".." in window):
        print(f"error: bad version window: {window}", file=sys.stderr)
        return 2
    args.since = args.since.lstrip("v") if args.since else None
    for line in recheck(
        cases, changelog_items(args.changelog.read_text(encoding="utf-8")), args
    ):
        print(line)
    return 0


def _cmd_run(cases: list[dict[str, Any]], args: argparse.Namespace) -> int:
    args.state_issue = state_issue(args.state_issue)
    chosen = select_cases(cases, args.case, args.area)
    if not chosen:
        print("error: no case selected", file=sys.stderr)
        return 2
    if (
        args.live
        and args.state_issue is None
        and any(c.get("needs_state_issue") for c in chosen)
    ):
        args.state_issue = resolved_state_issue(Path.cwd())
    if args.max_runs is None:
        args.max_runs = DEFAULT_SUITE_RUNS if args.live else len(chosen)
    out = args.out or new_results_dir(args.results_root)
    out.mkdir(parents=True, exist_ok=True)
    runner = (
        live_runner(args.model, args.timeout, out / "raw") if args.live else fake_runner
    )
    rows = run_suite(chosen, runner, args)
    results = out / "results.jsonl"
    write_rows(results, rows)
    print(table(rows))
    print(f"\nresults: {results.as_posix()}", file=sys.stderr)
    return exit_code(rows)


def main(argv: list[str] | None = None) -> int:
    if sys.version_info < MIN_PYTHON:
        print(f"python {MIN_PYTHON[0]}.{MIN_PYTHON[1]}+ required", file=sys.stderr)
        return 2
    args = _build_parser().parse_args(argv)
    if args.command == "table":
        print(table(read_rows(args.results)))
        return 0
    try:
        cases = discover(args.cases)
    except CaseError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    if args.command == "validate":
        return _cmd_validate(cases, args)
    if args.command == "rejudge":
        return _cmd_rejudge(cases, args)
    if args.command == "recheck":
        return _cmd_recheck(cases, args)
    return _cmd_run(cases, args)


if __name__ == "__main__":
    sys.exit(main())
