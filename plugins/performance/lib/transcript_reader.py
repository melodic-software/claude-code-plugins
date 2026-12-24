# GENERATED from lib/transcript_reader.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
from __future__ import annotations

import gzip
import json
import re
import zlib
from collections.abc import Iterator
from pathlib import Path
from typing import NamedTuple

TOKEN_FIELDS = (
    "input",
    "output",
    "cache_read",
    "cache_creation",
    "cache_creation_1h",
    "cache_creation_5m",
)

INJECTED_PREFIXES = (
    "<local-command-caveat>",
    "<local-command-stdout>",
    "<local-command-stderr>",
    "<command-name>",
    "<command-message>",
    "<bash-input>",
    "<bash-stdout>",
    "<bash-stderr>",
    "<task-notification>",
    "<system-reminder>",
    "Another Claude session sent",
    "[Cross-session idle notice]",
    "[Usage limit",
    "[Earlier usage-limit",
    "Your claude.ai usage limit",
    "(Re-invocation of",
    "Base directory for this skill",
    "Caveat:",
    "<user-prompt-submit-hook>",
)
CLASSIFIER_DENIAL = "denied by the Claude Code auto mode classifier"
CLASSIFIER_REASON_RE = re.compile(r"Reason: \[([^\]\n]{1,80})\]")
UNEXPLAINED_RE = re.compile(r"gave no explanation", re.I)
HOOK_ERROR_RE = re.compile(r"\b[A-Za-z]+:[\w.-]+ hook error: ")
HOOK_PLUGIN_RE = re.compile(r"This hook comes from the ([\w.-]+?)(?:@[\w.-]+)? plugin")
HOOK_COMMAND_RE = re.compile(r"^\[[^\]\n]*\]:?\s*")
HOOK_LABEL_RE = re.compile(r"^([a-z0-9][\w.-]{1,40}): ")
INTERRUPT_RE = re.compile(r"^\[Request interrupted by user( for tool use)?\]")
LEADING_REMINDER_RE = re.compile(r"<system-reminder>.*?</system-reminder>\s*", re.S)
TYPED_PROMPT_SOURCES = {"typed", "queued"}
IGNORED_RECORD_TYPES = frozenset(
    {
        "atis-latch",
        "mode",
        "bridge-session",
        "relocated",
        "file-history-delta",
        "cost-state",
        "fork-context-ref",
        "frame-link",
        "artifact-comment-monitor",
        "artifact-autoreact-ledger",
    }
)
STREAM_RECORD_TYPES = frozenset(
    {
        "rate_limit_event",
        "stream_event",
        "tool_progress",
        "tool_use_summary",
        "auth_status",
        "prompt_suggestion",
        "conversation_reset",
    }
)
RECORD_TYPES = (
    IGNORED_RECORD_TYPES
    | STREAM_RECORD_TYPES
    | frozenset(
        {
            "ai-title",
            "user",
            "assistant",
            "system",
            "attachment",
            "progress",
            "queue-operation",
            "last-prompt",
            "custom-title",
            "agent-name",
            "pr-link",
            "worktree-state",
            "permission-mode",
            "file-history-snapshot",
            "result",
        }
    )
)


def record_kind(record: dict) -> str:
    kind = record.get("type")
    return kind if isinstance(kind, str) and kind in RECORD_TYPES else "unknown"


def _init_stats(stats: dict[str, int] | None) -> dict[str, int]:
    counts = stats if stats is not None else {}
    for key in ("records", "bad_lines", "incomplete", "unknown"):
        counts.setdefault(key, 0)
    return counts


def _count_record(record: dict[str, object], counts: dict[str, int]) -> None:
    counts["records"] += 1
    if record_kind(record) == "unknown":
        counts["unknown"] += 1


def decode_line(line: str, stats: dict[str, int] | None = None) -> dict | None:
    counts = _init_stats(stats)
    if not line.strip():
        return None
    try:
        record = json.loads(line)
    except json.JSONDecodeError:
        record = None
    if not isinstance(record, dict):
        counts["bad_lines" if line.endswith("\n") else "incomplete"] += 1
        return None
    _count_record(record, counts)
    return record


GZIP_MAGIC = b"\x1f\x8b"


def _first_text_char(path: Path) -> str:
    with Path(path).open(encoding="utf-8", errors="replace") as handle:
        return handle.read(64).lstrip()[:1]


def _stream_array(path: Path, gzipped: bool, counts: dict[str, int]) -> Iterator[dict]:
    try:
        raw = gzip.decompress(path.read_bytes()) if gzipped else path.read_bytes()
        messages = json.loads(raw.decode("utf-8", errors="replace"))
    except (OSError, EOFError, ValueError, zlib.error):
        messages = None
    if not isinstance(messages, list):
        counts["bad_lines"] += 1
        return
    for message in messages:
        if not isinstance(message, dict):
            counts["bad_lines"] += 1
            continue
        _count_record(message, counts)
        yield stream_record(message)


def stream_record(message: dict) -> dict:
    record = dict(message)
    aliases = {"session_id": "sessionId", "tool_use_result": "toolUseResult"}
    for stream_name, transcript_name in aliases.items():
        if stream_name in message and transcript_name not in message:
            record[transcript_name] = message[stream_name]
    if (
        message.get("type") == "system"
        and message.get("subtype") == "init"
        and "claude_code_version" in message
    ):
        record.setdefault("version", message["claude_code_version"])
    compact = message.get("compact_metadata")
    if isinstance(compact, dict) and "compactMetadata" not in message:
        record["compactMetadata"] = {
            "trigger": compact.get("trigger"),
            "preTokens": compact.get("pre_tokens"),
        }
    if message.get("type") in {"user", "assistant"} and "isSidechain" not in message:
        record["isSidechain"] = message.get("parent_tool_use_id") is not None
    return record


def iter_records(path: Path, stats: dict[str, int] | None = None) -> Iterator[dict]:
    counts = _init_stats(stats)
    path = Path(path)
    with path.open("rb") as handle:
        gzipped = handle.read(2) == GZIP_MAGIC
    if gzipped or _first_text_char(path) == "[":
        yield from _stream_array(path, gzipped, counts)
        return
    with path.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            record = decode_line(line, counts)
            if record is not None:
                yield record


def first_cwd(path: Path) -> str | None:
    records = iter_records(path)
    try:
        for record in records:
            cwd = record.get("cwd")
            if isinstance(cwd, str) and cwd:
                return cwd
        return None
    finally:
        records.close()


class Subagent(NamedTuple):
    path: Path
    meta: dict | None


def iter_subagents(main_path: Path) -> Iterator[Subagent]:
    for path in sorted(
        (Path(main_path).with_suffix("") / "subagents").glob("agent-*.jsonl")
    ):
        try:
            meta = json.loads(
                path.with_suffix(".meta.json").read_text(
                    encoding="utf-8", errors="replace"
                )
            )
        except (OSError, ValueError):
            meta = None
        yield Subagent(path, meta if isinstance(meta, dict) else None)


class WorkflowAgent(NamedTuple):
    workflow: str
    path: Path


def iter_workflow_agents(main_path: Path) -> Iterator[WorkflowAgent]:
    workflows = Path(main_path).with_suffix("") / "subagents" / "workflows"
    for path in sorted(workflows.glob("wf_*/agent-*.jsonl")):
        yield WorkflowAgent(path.parent.name, path)


def _obj(value: object) -> dict:
    return value if isinstance(value, dict) else {}


def _str(value: object) -> str | None:
    return value if isinstance(value, str) else None


def _count(value: object) -> int:
    return value if isinstance(value, int) and not isinstance(value, bool) else 0


def _usage_tokens(usage: dict) -> dict[str, int]:
    creation = _obj(usage.get("cache_creation"))
    return {
        "input": _count(usage.get("input_tokens")),
        "output": _count(usage.get("output_tokens")),
        "cache_read": _count(usage.get("cache_read_input_tokens")),
        "cache_creation": _count(usage.get("cache_creation_input_tokens")),
        "cache_creation_1h": _count(creation.get("ephemeral_1h_input_tokens")),
        "cache_creation_5m": _count(creation.get("ephemeral_5m_input_tokens")),
    }


class UsageLedger:
    def __init__(self) -> None:
        self._by_message: dict[str, dict[str, int]] = {}

    def add(self, record: dict) -> None:
        message = _obj(record.get("message"))
        usage = message.get("usage")
        key = next(
            (
                k
                for k in (message.get("id"), record.get("uuid"))
                if isinstance(k, str) and k
            ),
            None,
        )
        if not isinstance(usage, dict) or key is None:
            return
        self._by_message[key] = _usage_tokens(usage)

    def totals(self) -> dict[str, int]:
        totals = {
            field: sum(u[field] for u in self._by_message.values())
            for field in TOKEN_FIELDS
        }
        totals["unique_messages"] = len(self._by_message)
        return totals


def user_text(record: dict) -> str | None:
    content = _obj(record.get("message")).get("content")
    if isinstance(content, list):
        blocks = [b for b in content if isinstance(b, dict)]
        if any(b.get("type") == "tool_result" for b in blocks):
            return None
        texts = (b.get("text") for b in blocks if b.get("type") == "text")
        content = "\n".join(t for t in texts if isinstance(t, str))
    return content.strip() if isinstance(content, str) else None


def typed_text(record: dict) -> str | None:
    if record.get("type") != "user":
        return None
    if (
        record.get("isMeta")
        or record.get("isCompactSummary")
        or record.get("isVisibleInTranscriptOnly")
    ):
        return None
    kind = _obj(record.get("origin")).get("kind")
    if kind and kind != "human":
        return None
    source = record.get("promptSource")
    if (
        kind != "human"
        and source
        and not (isinstance(source, str) and source in TYPED_PROMPT_SOURCES)
    ):
        return None
    text = user_text(record)
    if text and kind == "human" and (reminder := LEADING_REMINDER_RE.match(text)):
        text = text[reminder.end() :]
    if not text or INTERRUPT_RE.match(text) or text.startswith(INJECTED_PREFIXES):
        return None
    return text


def is_typed_turn(record: dict) -> bool:
    return typed_text(record) is not None


def _tool_results(record: dict[str, object]) -> Iterator[dict[str, object]]:
    content = _obj(record.get("message")).get("content")
    for block in content if isinstance(content, list) else ():
        if isinstance(block, dict) and block.get("type") == "tool_result":
            yield block


def tool_result_text(record: dict) -> str:
    result = record.get("toolUseResult")
    if isinstance(result, str):
        return result
    inner = next(_tool_results(record), {}).get("content")
    if isinstance(inner, list):
        inner = "\n".join(
            b.get("text", "")
            for b in inner
            if isinstance(b, dict) and isinstance(b.get("text"), str)
        )
    return inner if isinstance(inner, str) else ""


def tool_result_id(record: dict) -> str | None:
    ids = (block.get("tool_use_id") for block in _tool_results(record))
    return next((i for i in ids if isinstance(i, str)), None)


def _hook_cause(text: str) -> tuple[str, str]:
    plugin = HOOK_PLUGIN_RE.search(text)
    match = HOOK_ERROR_RE.search(text)
    message = HOOK_COMMAND_RE.sub("", text[match.end() :] if match else text, count=1)
    label = HOOK_LABEL_RE.match(message)
    hook = plugin.group(1) if plugin else label.group(1) if label else "unattributed"
    first = next((line.strip() for line in message.splitlines() if line.strip()), "")
    return hook, first[:160]


def permission_event(record: dict) -> dict | None:
    if record.get("type") != "user":
        return None
    decision = _obj(record.get("permissionDecision"))
    kind = _str(record.get("toolDenialKind"))
    if not decision and kind is None:
        return None
    reason_type = _str(decision.get("reasonType"))
    event = {
        "tool_use_id": tool_result_id(record),
        "outcome": "denied"
        if kind is not None or decision.get("decision") == "reject"
        else "allowed",
        "source": _str(decision.get("source")),
        "reason_type": reason_type,
        "denial_kind": kind,
    }
    if event["outcome"] == "allowed":
        return event
    text = tool_result_text(record)
    reason_code = _str(decision.get("reasonCode")) or ""
    cause, reason, hook = "rule", reason_type or reason_code or None, None
    if kind == "cancelled":
        cause, reason = "cancelled", None
    elif (kind == "user-rejected" and event["source"] != "config") or text.startswith(
        "User rejected"
    ):
        cause, reason = "user-rejected", None
    elif (
        reason_type == "classifier"
        or kind == "automode-blocked"
        or (reason_type is None and CLASSIFIER_DENIAL in text)
    ):
        category = CLASSIFIER_REASON_RE.search(text)
        cause = "classifier"
        reason = (
            category.group(1)
            if category
            else "unexplained"
            if UNEXPLAINED_RE.search(text)
            else None
        )
    elif (
        reason_type == "hook"
        or reason_code.startswith("hook:")
        or (reason_type is None and HOOK_ERROR_RE.search(text))
    ):
        cause = "hook"
        hook, reason = _hook_cause(text)
    event.update(cause=cause, reason=reason, hook=hook)
    return event


def permission_denials(record: dict) -> list[dict]:
    if record.get("type") != "result" or not isinstance(
        record.get("permission_denials"), list
    ):
        return []
    return [
        {
            "tool_name": _str(denial.get("tool_name")),
            "tool_use_id": _str(denial.get("tool_use_id")),
            "tool_input": _obj(denial.get("tool_input")),
            "reason_type": _str(denial.get("decision_reason_type")),
        }
        for denial in record["permission_denials"]
        if isinstance(denial, dict)
    ]
