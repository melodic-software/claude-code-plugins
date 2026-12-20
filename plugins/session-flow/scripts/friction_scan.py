# GENERATED from lib/friction_scan.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# -*- coding: utf-8 -*-
"""Per-event friction records for one session, built while session_record.py scans it.

`FrictionScan` sees every record session_record.py reads, main transcript first, then each subagent,
then each Workflow agent, and keeps one event per friction moment:

- `denied`: a tool call refused by the classifier, a hook, a permission rule, the session-flow
  observer, or the person (`cause`); a stream-json `result` record's `permission_denials` count
  once per tool call.
  A hook-block denial also carries `next_tool` (the next tool call in the same transcript file, `None`
  when none follows) and `next_ok` (whether that call succeeded, `None` while unknown).
- `prompt-approved`: a call the person approved at a permission prompt.
- `agent-ask`: the agent asked the person something (an `AskUserQuestion` call, or a turn whose last
  text asks), with the person's `reply` classed `approve`, `correction`, `rejected` or `other`.
- `handoff`: the agent handed a step to the person (a command to run, text to paste, a `Needs you`
  or `Decision needed` section, a step to do "yourself") anywhere in its last text, with `reply`;
  when that text ends in an ask, a generic hand-off phrase outranks it only within the ask's tail.
  A reply whose first line asks the agent to do the step itself ("do it for me") is `rejected`.
- `user-command`: the person ran a `!` shell command.
- `correction` and `approve-reply`: a short typed turn of that class that answered no detected ask.
- `interrupt`: the person interrupted a main-transcript turn, or a `system` `agents_killed` record
  stopped running agents.
- `subagent-stop`: an interrupt marker inside a subagent or Workflow agent transcript.

A Workflow agent's events carry side `sub` and `workflow`, its `wf_*` directory name.
A `denied` or `prompt-approved` event carries the call's `tool_use_id`, and a session keeps one such
event per call and kind: a repeated result record is skipped and counted in `duplicates_dropped`.

The ask, hand-off and approve patterns are English heuristics: high precision, low recall. Events
past `EVENT_CAP` per session are counted in `events_dropped`; `counts` always covers every event.
Secondary performance signals are counts in `perf`.

`permission_log(scrub, input_chars)` is every `denied` and `prompt-approved` event, uncapped, as
one condensed row each: `ts`, `side` (`main`, `subagent` or `workflow`), `kind`, `cause`, `tool`,
`input` (the call's command line or path, redacted and cut to `input_chars`; None at 0), the
decision's `source`, `reason_type` and `reason_code`, `denial_kind`, and `category` (the
classifier's bracketed category); a field with no value is left out. It holds no typed text.
`block` carries it as `permission_log`, each input cut to at most `PERMISSION_INPUT_CHARS`, for a
collector to store apart from the record under a longer retention. Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import json
import posixpath
import re
from collections import Counter
from datetime import datetime, timezone
from typing import Any, cast

import transcript_reader
from transcript_values import AUTOMATED_ENTRYPOINTS, epoch

EVENT_CAP = 200
PERMISSION_INPUT_CHARS = 80
TOOL_WAIT_S = 300
ASK_TAIL_CHARS = 600
NEGATION_WINDOW_CHARS = 40

ASK_RE = re.compile(
    r"\b(shall i|should i|do you want me to|want me to|would you like me to|ok(ay)? to (proceed|continue|go ahead)|"
    r"can i (proceed|go ahead)|which (option|one) (do you|would you|should)|(pick|choose) (one|between|an option)|"
    r"let me know (if|which|whether|how)|reply ['\"“`]|say ['\"“`]?go)\b",
    re.I,
)
HANDOFF_RE = re.compile(
    r"\b((you('ll| will)? )?need to (run|paste|apply|approve|merge|click)|please (run|paste|apply|approve|merge|click)|"
    r"run (this|these|it|the (following|command|script)) yourself|your step\b|paste (this|it|the following) into|"
    r"(in|from) your (own )?(terminal|shell)|on your side|you('ll| will)? have to (run|do)|"
    r"(?<!nothing )(?<!nothing is )(?<!nothing's )(?<!nothing else is )(?<!nothing new is )waiting on you|"
    r"(?<!nothing )(?<!nothing else )needs? your (approval|review|action))"
    r"|`!\s?[\w./~-]",
    re.I,
)
HANDOFF_HEADING_RE = re.compile(
    r"^[ \t>]*(?:[-*+][ \t]+)?(?:#{1,6}[ \t]*)?(?:\*\*|__)?[ \t]*(?:needs you|decisions? needed)"
    r"(?=[ \t]*(?:$|[:*_(—–-]))(?P<rest>.*)$",
    re.I | re.M,
)
FENCE_RE = re.compile(r"^[ \t]*(`{3,}|~{3,})[^\n]*\n.*?^[ \t]*\1[ \t]*$", re.M | re.S)
EMPTY_SECTION_RE = re.compile(
    r"(?:(?:none|nothing|n/?a)\b|\([ \t]*(?:none|nothing|n/?a)[ \t]*\.?[ \t]*\)|"
    r"no(?:[ \t]+\w+){0,2}[ \t]+(?:needed|required|pending)\b|"
    r"no(?:[ \t]+\w+){1,3}[ \t]+(?:is|are)[ \t]+waiting[ \t]+on[ \t]+you"
    r"(?:[ \t]+right[ \t]+now)?[ \t]*(?:[.!]|$|(?:[,(—–]|-+)"
    r"(?![^\n]*\b(?:but|though|however|yet|yours|approve|merge|run|after)\b))|no[ \t.!]*$)"
    r"(?![^\n]*\b(?:until|unless|then|once|except)\b)",
    re.I,
)
LIST_MARKER_RE = re.compile(r"^(?:[-*+>]|\d+[.)])[ \t]+")
SECTION_HEADING_RE = re.compile(
    r"^(?:#{1,6}[ \t]|(?:\*\*|__)[^\n]*:(?:\*\*|__)?$|(?:\*\*|__)[^\n.!?]{1,40}(?:\*\*|__)$)"
)
YOURSELF_RE = re.compile(
    r"\b(?:run|make|add|apply|merge|approve|click|resolve|edit|paste|type|open|set|install|change)\b"
    r"[^\n.;,]{0,80}?\byourself\b|\byou make the (?:edit|change)s?\b",
    re.I,
)
NEGATED_RE = re.compile(r"\b(?:no|none|nothing|never|not|\w+n['’]t)\b", re.I)
CLAUSE_SEPARATORS = ("\n", ". ", "; ", ", ", ": ", " - ", "—", "–")
DO_IT_FOR_ME_RE = re.compile(
    r"\b(?:do|make|add|run|apply|resolve|fix|handle|merge|open|edit)[ \t]+(?:it|this|that|these|them)[ \t]+for me\b|"
    r"(?<!\bwhen )(?<!\bif )(?<!\bonce )(?<!\bafter )(?<!\bbefore )(?<!\buntil )"
    r"\byou do (?:it|this|that|these|them)\b|"
    r"\bi want you to (?:do|make|add|run|apply|resolve|fix|handle|merge|open|edit)\b",
    re.I,
)
APPROVE_RE = re.compile(
    r"^\W*(y(es|ep|eah)?|sure|ok(ay)?|approved?|lgtm|sounds good|do it|go( ahead| for it)?|proceed|continue|"
    r"keep going)\b|\b(go(ing)?|went) with (the |your |my )?recommend\w*|\b(as )?recommended\b",
    re.I,
)
POLL_RE = re.compile(
    r"\bsleep\s+\d|\buntil\b.*\bdo\b|"
    r"\bwhile\b(?!\s+(?:IFS=(?:'[^']*'|\"[^\"]*\"|\S*)\s+)?read\b).*\bdo\b|--watch\b|\bwatch\s",
    re.S,
)
RECOMMEND_RE = re.compile(r"recom+e?n?d", re.I)
CI_WAIT_RE = re.compile(
    r"\bgh\s+(run\s+watch|pr\s+checks\b.*--watch)|\bglab\s+ci\s+status\b.*--live", re.S
)
CONFLICT_RE = re.compile(r"^CONFLICT \(|Automatic merge failed", re.M)
CONFLICT_COMMAND_RE = re.compile(
    r"\bgit(?:\.exe)?[\"']?"
    r"(?:\s+(?:-[Cc]\s+(?:\"[^\"]*\"|'[^']*'|[^\s\"'])\S*|-[pP]|--(?:git-dir|work-tree|namespace|config-env)\s+\S+"
    r"|--(?!(?:git-dir|work-tree|namespace|config-env)\s)[\w-]+(?:=\S+)?))*\s+"
    r"(?:merge|rebase|pull|cherry-pick|revert|am|stash\s+(?:pop|apply))(?![\w-])"
)
OBSERVER_FLAG = (
    "The session-flow observer, a side reviewer beside this session, flagged this."
)
PERF_COUNTS = ("tool_waits_gt5m", "polling_calls", "ci_wait_calls", "merge_conflicts")
# Older transcripts carry the legacy MultiEdit tool: https://code.claude.com/docs/en/permissions#read-and-edit
FILE_TOOLS = frozenset({"Edit", "Write", "MultiEdit", "NotebookEdit", "Read"})
SHELL_TOOLS = frozenset({"Bash", "PowerShell"})
SUBCOMMAND = re.compile(r"[a-z][a-z0-9-]{0,30}")
GIT_ARG_FLAGS = frozenset({"-C", "-c"})
SCRUBBED_FIELDS = (
    "reason",
    "hook",
    "shape",
    "tool",
    "agent",
    "source",
    "reason_type",
    "reason_code",
    "next_tool",
    "tool_use_id",
)


def _attachment_asked(attachment: dict[str, Any]) -> bool:
    for field in ("stdout", "content"):
        raw = attachment.get(field)
        if not isinstance(raw, str) or "ask" not in raw:
            continue
        start = raw.find("{")
        if start == -1:
            continue
        try:
            parsed: Any = json.loads(raw[start:])
        except ValueError:
            continue
        if not isinstance(parsed, dict):
            continue
        parsed_map = cast(dict[str, Any], parsed)
        specific = parsed_map.get("hookSpecificOutput")
        if (
            isinstance(specific, dict)
            and cast(dict[str, Any], specific).get("permissionDecision") == "ask"
        ):
            return True
        if parsed_map.get("decision") == "ask":
            return True
    return False


def _attachment_hook_name(attachment: dict[str, Any]) -> str | None:
    for field in ("stdout", "content"):
        raw = attachment.get(field)
        if isinstance(raw, str):
            plugin = transcript_reader.HOOK_PLUGIN_RE.search(raw)
            if plugin:
                return plugin.group(1)
    for field in ("command", "hookName"):
        raw = attachment.get(field)
        if isinstance(raw, str) and raw.strip():
            return raw.strip()
    return None


def _errored(record: dict) -> bool:
    message = record.get("message")
    content = message.get("content") if isinstance(message, dict) else None
    return any(
        isinstance(b, dict)
        and b.get("type") == "tool_result"
        and b.get("is_error") is True
        for b in (content if isinstance(content, list) else ())
    )


def command_shape(command: str) -> tuple[str, list[str]]:
    """`<program>[ <subcommand>[ <subcommand>]]` of a shell command, and the shape flags that take a
    command off a plain-prefix rule match: cd-prefix, env-prefix, compound, redirect, heredoc,
    substitution, multiline."""
    text = command.strip()
    flags = []
    if "\n" in text:
        flags.append("multiline")
    if "<<" in text:
        flags.append("heredoc")
    if "$(" in text or "`" in text:
        flags.append("substitution")
    head = text.splitlines()[0] if text else ""
    if re.match(r"cd\s+\S+\s*(&&|;)", head):
        flags.append("cd-prefix")
        head = re.sub(r"^cd\s+\S+\s*(&&|;)\s*", "", head)
    if re.match(r"([A-Za-z_]\w*=\S*\s+)+", head):
        flags.append("env-prefix")
        head = re.sub(r"^([A-Za-z_]\w*=\S*\s+)+", "", head)
    if re.search(r"&&|\|\||;|\|", head):
        flags.append("compound")
    if re.search(r"(^|[^<>&0-9-])>{1,2}\s*[^&>\s]", head):
        flags.append("redirect")
    words = head.split()
    if not words:
        return "", flags
    program = posixpath.basename(words[0].replace("\\", "/"))
    parts = [program]
    rest = iter(words[1:])
    for word in rest:
        if program == "git" and word in GIT_ARG_FLAGS:
            next(rest, None)
            continue
        if len(parts) == 3 or not SUBCOMMAND.fullmatch(word):
            break
        parts.append(word)
    return " ".join(parts), flags


def tool_shape(
    name: str, tool_input: dict, cwd: str | None
) -> tuple[str | None, list[str], str | None]:
    """(shape, flags, target text) of one tool call; the target is what an excerpt may show."""
    command = tool_input.get("command")
    if name in SHELL_TOOLS and isinstance(command, str):
        shape, flags = command_shape(command)
        lines = command.strip().splitlines()
        return shape, flags, lines[0] if lines else None
    path = (
        tool_input.get("file_path")
        or tool_input.get("notebook_path")
        or tool_input.get("path")
    )
    if name in FILE_TOOLS and isinstance(path, str):
        norm = path.replace("\\", "/")
        flags = (
            ["claude-config"]
            if "/.claude/" in f"/{norm}" or norm.endswith("CLAUDE.md")
            else []
        )
        if cwd and not norm.startswith(cwd.replace("\\", "/").rstrip("/") + "/"):
            flags.append("outside-cwd")
        ext = posixpath.splitext(norm)[1] or posixpath.basename(norm)
        return f"{name} {ext}", flags, path
    for key in ("subagent_type", "skill", "url"):
        value = tool_input.get(key)
        if isinstance(value, str) and value:
            if key == "url":
                value = re.sub(r"^\w+://([^/]+).*$", r"\1", value)
            return f"{name} {value}", [], None
    return name, [], None


def event_key(event: dict) -> str:
    """`kind[/cause][/hook][/reason][/reply]`, the aggregation key of one event; the reason is cut to 100 characters."""
    parts = [
        event.get("kind"),
        event.get("cause"),
        event.get("hook"),
        (event.get("reason") or "")[:100],
        event.get("reply"),
    ]
    return "/".join(str(p) for p in parts if p)


def _matched_line(text: str, match: re.Match) -> str:
    start = text.rfind("\n", 0, match.start()) + 1
    end = text.find("\n", match.end())
    return text[start : end if end != -1 else len(text)].strip()


def handoff_line(text: str, phrases_from: int = 0) -> str | None:
    """The line that hands the person a step anywhere in `text`, or None: a `Needs you` or
    `Decision needed` heading outside a code fence whose section is not empty (none, nothing, or
    the next heading), an unnegated "... yourself" or "you make the edit" phrase outside a code
    fence, or an unnegated `HANDOFF_RE` phrase outside a code fence at or after `phrases_from`."""
    fences = [m.span() for m in FENCE_RE.finditer(text)]
    for match in HANDOFF_HEADING_RE.finditer(text):
        if any(start <= match.start() < end for start, end in fences):
            continue
        line = _matched_line(text, match)
        body = match["rest"].strip(" \t*_:-–—")
        if not body:
            body = next(
                (ln.strip() for ln in text[match.end() :].splitlines() if ln.strip()),
                "",
            )
            line = f"{line} {body}".strip()
            if SECTION_HEADING_RE.match(body):
                continue
            body = LIST_MARKER_RE.sub("", body).strip(" \t*_:-–—")
        if body and not EMPTY_SECTION_RE.match(body):
            return line
    for pattern, pos in ((YOURSELF_RE, 0), (HANDOFF_RE, max(phrases_from, 0))):
        for match in pattern.finditer(text, pos):
            if any(start <= match.start() < end for start, end in fences):
                continue
            if not _negated(text, match):
                return _matched_line(text, match)
    return None


def _negated(text: str, match: re.Match) -> bool:
    """Whether the words just before `match`, within its clause, negate it."""
    start = max(
        match.start() - NEGATION_WINDOW_CHARS,
        *(
            found + len(sep)
            for sep in CLAUSE_SEPARATORS
            if (found := text.rfind(sep, 0, match.start())) != -1
        ),
        0,
    )
    return bool(NEGATED_RE.search(text, start, match.start()))


class FrictionScan:
    def __init__(self, cwd_hint: str | None = None) -> None:
        self.events: list[dict] = []
        self.counts: Counter[tuple[str, str]] = Counter()
        self.dropped = 0
        self.calls: dict[str, tuple[str, dict, float | None, str]] = {}
        self.denied_ids: set[str] = set()
        self.seen: set[tuple[str, str]] = set()
        self.duplicates = 0
        self.awaiting_next: list[dict] = []
        self.next_calls: dict[str, list[dict]] = {}
        self.side = "main"
        self.agent: str | None = None
        self.workflow: str | None = None
        self.headless = False
        self.cwd = cwd_hint
        self.last_text: str | None = None
        self.perf = Counter(dict.fromkeys(PERF_COUNTS, 0))
        self.max_tool_wait_s = 0.0
        self.logged: list[tuple[dict, dict]] = []
        self.pre_tool_hooks: dict[str, list[tuple[str, bool]]] = {}

    def start_file(
        self, side: str, agent: str | None, workflow: str | None = None
    ) -> None:
        self.side, self.agent, self.workflow = side, agent, workflow
        self.awaiting_next = []

    def _event(
        self, kind: str, ts: float | None, **fields: object
    ) -> dict[str, object]:
        event = {
            "ts": datetime.fromtimestamp(ts, timezone.utc).strftime(
                "%Y-%m-%dT%H:%M:%SZ"
            )
            if ts
            else None,
            "side": self.side,
            "agent": self.agent,
            "kind": kind,
            "no_prompt_host": self.headless,
            **({"workflow": self.workflow} if self.workflow else {}),
            **fields,
        }
        self.counts[(self.side, event_key(event))] += 1
        if len(self.events) < EVENT_CAP:
            self.events.append(event)
        else:
            self.dropped += 1
        return event

    def _first(self, use_id: str | None, kind: str) -> bool:
        """Whether this is the session's first `kind` event for the call; a repeat is counted as a duplicate."""
        if use_id is None:
            return True
        if (use_id, kind) in self.seen:
            self.duplicates += 1
            return False
        self.seen.add((use_id, kind))
        return True

    def add(self, record: dict) -> None:
        if self.cwd is None and isinstance(record.get("cwd"), str):
            self.cwd = record["cwd"]
        if record.get("entrypoint") in AUTOMATED_ENTRYPOINTS:
            self.headless = True
        ts = epoch(record.get("timestamp"))
        kind = record.get("type")
        if kind == "assistant":
            self._assistant(record, ts)
        elif kind == "user":
            self._user(record, ts)
        elif kind == "attachment":
            self._attachment(record)
        elif kind == "system" and record.get("subtype") == "agents_killed":
            self._event("interrupt", ts)
        elif kind == "result":
            for denial in transcript_reader.permission_denials(record):
                if denial["tool_use_id"] in self.denied_ids:
                    self.duplicates += 1
                    continue
                if not self._first(denial["tool_use_id"], "denied/result"):
                    continue
                cause = (
                    denial["reason_type"]
                    if denial["reason_type"] in ("classifier", "hook")
                    else "rule"
                )
                shape, flags, target = tool_shape(
                    denial["tool_name"] or "?", denial["tool_input"], self.cwd
                )
                event = self._event(
                    "denied",
                    ts,
                    tool_use_id=denial["tool_use_id"],
                    tool=denial["tool_name"],
                    shape=shape,
                    flags=flags,
                    target=target,
                    cause=cause,
                    reason=denial["reason_type"],
                    hook=None,
                    source="result",
                )
                self.logged.append(
                    (
                        event,
                        {
                            "reason_type": denial["reason_type"],
                            "reason_code": None,
                            "denial_kind": None,
                        },
                    )
                )

    def _attachment(self, record: dict[str, Any]) -> None:
        attachment: Any = record.get("attachment")
        if not isinstance(attachment, dict):
            return
        att = cast(dict[str, Any], attachment)
        if att.get("type") not in ("hook_success", "hook_non_blocking_error"):
            return
        use_id = att.get("toolUseID")
        if not isinstance(use_id, str) or not use_id:
            return
        hook_event = att.get("hookEvent")
        hook_name = att.get("hookName")
        is_pre = hook_event == "PreToolUse" or (
            isinstance(hook_name, str) and hook_name.startswith("PreToolUse")
        )
        if not is_pre:
            return
        name = _attachment_hook_name(att)
        if name:
            self.pre_tool_hooks.setdefault(use_id, []).append(
                (name, _attachment_asked(att))
            )

    def _asking_hook(
        self, use_id: str, decision: object, reason_code: str | None
    ) -> str | None:
        if not reason_code or not reason_code.startswith("hook"):
            return None
        if isinstance(decision, dict):
            dec = cast(dict[str, Any], decision)
            for field in ("hook", "hookName"):
                value = dec.get(field)
                if isinstance(value, str) and value.strip():
                    return value.strip()
        hooks = self.pre_tool_hooks.get(use_id, ())
        for name, asked in hooks:
            if asked:
                return name
        return hooks[0][0] if len(hooks) == 1 else None

    def _assistant(self, record: dict, ts: float | None) -> None:
        message = record.get("message")
        content = message.get("content") if isinstance(message, dict) else None
        for block in content if isinstance(content, list) else ():
            if not isinstance(block, dict):
                continue
            if (
                block.get("type") == "text"
                and isinstance(block.get("text"), str)
                and block["text"].strip()
            ):
                self.last_text = block["text"]
            elif block.get("type") == "tool_use" and isinstance(block.get("id"), str):
                self.last_text = None
                name = str(block.get("name", "?"))
                tool_input = block.get("input")
                if not isinstance(tool_input, dict):
                    tool_input = {}
                self.calls.setdefault(block["id"], (name, tool_input, ts, self.side))
                if self.awaiting_next:
                    for denial in self.awaiting_next:
                        denial["next_tool"] = name
                    self.next_calls[block["id"]] = self.awaiting_next
                    self.awaiting_next = []
                command = (
                    tool_input.get("command")
                    if name in SHELL_TOOLS or name == "Monitor"
                    else None
                )
                if isinstance(command, str):
                    self.perf["ci_wait_calls"] += bool(CI_WAIT_RE.search(command))
                    self.perf["polling_calls"] += bool(
                        POLL_RE.search(command)
                    ) and not CI_WAIT_RE.search(command)

    def _user(self, record: dict, ts: float | None) -> None:
        use_id = transcript_reader.tool_result_id(record)
        if use_id is not None:
            self._tool_result(record, use_id, ts)
            return
        text = transcript_reader.user_text(record)
        if text is None:
            return
        if transcript_reader.INTERRUPT_RE.match(text):
            self._event("interrupt" if self.side == "main" else "subagent-stop", ts)
            return
        if self.side != "main":
            return
        if text.startswith("<bash-input>"):
            command = re.sub(r"</?bash-input>", "", text).strip()
            shape, flags = command_shape(command)
            self._event(
                "user-command",
                ts,
                shape=shape,
                flags=flags,
                target=command.splitlines()[0] if command else None,
            )

    def typed_turn(self, text: str, ts: float | None, correction: bool) -> None:
        """Called by session_record.py for each typed turn of the main transcript, with its correction flag."""
        words = text.split()
        approve = (
            len(words) <= 60
            and APPROVE_RE.search(text)
            and (
                (len(words) <= 12 and not text.rstrip().endswith("?"))
                or RECOMMEND_RE.search(text)
            )
        )
        reply = "correction" if correction else "approve" if approve else "other"
        asked = self.last_text
        self.last_text = None
        tail = asked[-ASK_TAIL_CHARS:] if asked else ""
        ask = ASK_RE.search(tail)
        asks = bool(
            ask and ("?" in tail or re.search(r"let me know|reply", tail, re.I))
        )
        handoff = (
            handoff_line(asked, len(asked) - len(tail) if asks else 0)
            if asked
            else None
        )
        if handoff is not None:
            first_line = text.strip().split("\n", 1)[0]
            if any(
                not _negated(first_line, m)
                for m in DO_IT_FOR_ME_RE.finditer(first_line)
            ):
                reply = "rejected"
            self._event("handoff", ts, reply=reply, target=handoff)
        elif ask and asks:
            self._event("agent-ask", ts, reply=reply, target=_matched_line(tail, ask))
        elif reply == "correction":
            self._event("correction", ts, target=text)
        elif reply == "approve":
            self._event("approve-reply", ts, target=text)

    def _tool_result(self, record: dict, use_id: str, ts: float | None) -> None:
        name, tool_input, started, _side = self.calls.get(
            use_id, ("?", {}, None, self.side)
        )
        if started is not None and ts is not None and ts - started > 0:
            wait = ts - started
            self.max_tool_wait_s = max(self.max_tool_wait_s, wait)
            self.perf["tool_waits_gt5m"] += wait > TOOL_WAIT_S
        text = transcript_reader.tool_result_text(record)
        command = tool_input.get("command") if name in SHELL_TOOLS else None
        if (
            isinstance(command, str)
            and CONFLICT_COMMAND_RE.search(command)
            and CONFLICT_RE.search(text[:20000])
        ):
            self.perf["merge_conflicts"] += 1
        permission = transcript_reader.permission_event(record)
        denied = permission is not None and permission["outcome"] == "denied"
        for denial in self.next_calls.pop(use_id, ()):
            denial["next_ok"] = not (_errored(record) or denied)
        if name == "AskUserQuestion":
            reply = (
                "rejected"
                if denied
                else "approve"
                if "(Recommended)" in text
                else "other"
            )
            self._event("agent-ask", ts, tool=name, reply=reply)
            return
        if permission is None:
            return
        shape, flags, target = tool_shape(name, tool_input, self.cwd)
        decision = record.get("permissionDecision")
        code = decision.get("reasonCode") if isinstance(decision, dict) else None
        extras = {
            "reason_type": permission["reason_type"],
            "reason_code": code if isinstance(code, str) else None,
            "denial_kind": permission["denial_kind"],
        }
        if denied:
            if not self._first(use_id, "denied"):
                return
            self.denied_ids.add(use_id)
            if OBSERVER_FLAG in text[:200]:
                permission.update(cause="observer", reason=None)
            event = self._event(
                "denied",
                ts,
                tool_use_id=use_id,
                tool=name,
                shape=shape,
                flags=flags,
                target=target,
                cause=permission["cause"],
                reason=permission["reason"],
                hook=permission["hook"],
                source=permission["source"],
                reason_type=permission["reason_type"],
            )
            self.logged.append((event, extras))
            if permission["cause"] == "hook":
                event["next_tool"] = event["next_ok"] = None
                self.awaiting_next.append(event)
        elif (
            (permission["source"] or "").startswith("user")
            and permission["reason_type"] != "rule"
            and self._first(use_id, "prompt-approved")
        ):
            reason_code = code if isinstance(code, str) else None
            hook = self._asking_hook(use_id, decision, reason_code)
            event = self._event(
                "prompt-approved",
                ts,
                tool_use_id=use_id,
                tool=name,
                shape=shape,
                flags=flags,
                target=target,
                source=permission["source"],
                **({"reason_code": reason_code} if reason_code else {}),
                **({"hook": hook} if hook else {}),
            )
            self.logged.append((event, extras))

    def permission_log(self, scrub, input_chars: int) -> list[dict]:
        """Every `denied` and `prompt-approved` event as a condensed row, strings through `scrub`."""
        rows = []
        for event, extras in self.logged:
            fields = {
                "tool": event.get("tool"),
                "source": event.get("source"),
                "category": event.get("reason")
                if event.get("cause") == "classifier"
                else None,
                **extras,
            }
            target = event.get("target")
            row = {
                "ts": event["ts"],
                "side": "workflow"
                if event.get("workflow")
                else "subagent"
                if event["side"] == "sub"
                else "main",
                "kind": event["kind"],
                "cause": event.get("cause"),
                "input": scrub.excerpt(target, input_chars)
                if input_chars and target
                else None,
                **{
                    k: scrub.key(v) if isinstance(v, str) else v
                    for k, v in fields.items()
                },
            }
            rows.append({k: v for k, v in row.items() if v is not None})
        return rows

    def block(self, scrub, excerpt_chars: int) -> dict:
        """The record's `friction` block; every transcript string goes through `scrub` (session_record.Scrubber)."""
        events = []
        for event in self.events:
            stored = {k: v for k, v in event.items() if k != "target"}
            for key in SCRUBBED_FIELDS:
                if isinstance(stored.get(key), str):
                    stored[key] = scrub.key(stored[key])
            target = event.get("target")
            stored["excerpt"] = (
                scrub.excerpt(target, excerpt_chars)
                if excerpt_chars and target
                else None
            )
            if "next_tool" in event:
                stored["key"] = scrub.key(event_key(event))
            events.append(stored)
        return {
            "events": events,
            "events_dropped": self.dropped,
            "duplicates_dropped": self.duplicates,
            "counts": {
                side: scrub.keys(
                    Counter(
                        {key: n for (s, key), n in self.counts.items() if s == side}
                    )
                )
                for side in ("main", "sub")
            },
            "perf": {
                **{k: int(v) for k, v in self.perf.items()},
                "max_tool_wait_s": round(self.max_tool_wait_s),
            },
            "permission_log": self.permission_log(
                scrub, min(excerpt_chars, PERMISSION_INPUT_CHARS)
            ),
        }
