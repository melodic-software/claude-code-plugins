"""Pure Bash command lexer, variable expander, and opening-assignment tracker.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import re
import shlex
from collections.abc import Sequence
from dataclasses import dataclass, field
from typing import List, Literal, Optional, Tuple, Union  # noqa: UP035  # Python 3.8 runtime type aliases

WordPart = Tuple[str, Optional[str]]  # noqa: UP006, UP045  # Python 3.8 runtime type alias
OpToken = Tuple[Literal["op"], str]  # noqa: UP006  # Python 3.8 runtime type alias
WordToken = Tuple[Literal["word"], List[WordPart]]  # noqa: UP006  # Python 3.8 runtime type alias
Token = Union[OpToken, WordToken]  # noqa: UP007  # Python 3.8 runtime type alias
ShellWord = Tuple[str, bool, Optional[int]]  # noqa: UP006, UP045  # Python 3.8 runtime type alias
InlineItem = Tuple[str, str]  # noqa: UP006  # Python 3.8 runtime type alias
SegmentWord = Union[str, Tuple[WordPart, ...], None]  # noqa: UP006, UP007  # Python 3.8 runtime type alias
CommandSegment = Tuple[Tuple[SegmentWord, ...], bool, bool]  # noqa: UP006  # Python 3.8 runtime type alias

BASH_READERS: dict[str, tuple[str, str, bool]] = {
    "cat": ("nbsvetAET", "", False),
    "head": ("qv", "nc", False),
    "wc": ("lcwmL", "", False),
    "grep": ("nicvwxoqszHhlLEFGPaI", "ABCm", True),
    "egrep": ("nicvwxoqszHhlLEFGPaI", "ABCm", True),
    "fgrep": ("nicvwxoqszHhlLEFGPaI", "ABCm", True),
    "sed": ("nEr", "", True),
}

PIPE = "|"
STDERR_REDIRECT = re.compile(r"2>(?:&1|/dev/null)")
STDERR_TO = "2>"
UNQUOTED_EXPANSION = re.compile(r"[{*?\[$\\]")
QUOTED_EXPANSION = re.compile(r"[$`]")

SHELL_NAME = r"[A-Za-z_][A-Za-z0-9_]*"
ASSIGNMENT = re.compile(rf"({SHELL_NAME})=")
EXPANSION = re.compile(rf"\$(?:({SHELL_NAME})|\{{({SHELL_NAME})\}})")
UNRECORDED_VALUE = re.compile(rf"\A\Z|[\s$`*?\[{{<>]|\A~|:~|\A{SHELL_NAME}\Z")
BARE_NAME = re.compile(rf"\A{SHELL_NAME}\Z")
NO_RESOLVE = ("`", "<<", "IFS")
SHELL_SET = frozenset(
    {"_", "PWD", "OLDPWD", "RANDOM", "SRANDOM", "SECONDS", "LINENO", "REPLY"}
    | {"OPTARG", "OPTIND", "HISTCMD", "EPOCHSECONDS", "EPOCHREALTIME", "BASHPID"}
    | {"PPID", "UID", "EUID", "GROUPS", "FUNCNAME", "SHELLOPTS", "MAPFILE"}
    | {"PIPESTATUS", "DIRSTACK", "COPROC"}
)
RESETS = ("eval", "source", ".")
COMPOUND = frozenset(
    {"if", "then", "else", "elif", "fi", "while", "until", "for", "select"}
    | {"do", "done", "case", "esac", "function", "{", "}"}
)
KEEPS_ASSIGNMENT: tuple[str | None, ...] = (None, ";", "\n", "&&")
REDIRECT = re.compile(r"(?:\d*|&)(?:>>?|<)(&(?:\d+|-)|/dev/null)?")
DEV_NULL = "/dev/null"
BARE_WORD = re.compile(r"\A\w[\w.,:@%+-]*\Z")
SEPARATORS = (";", "&&", "||", "\n")
NOT_SPLIT = ("&", "(", ")")
GLOBBING = re.compile(r"[*?\[\]{}~]")
EXPANDING = re.compile(r"[*?\[\]{}~$]")
SUBSTITUTION = re.compile(r"\$\(|`")


def _append_part(parts: list[WordPart], text: str, quote: str | None) -> None:
    if parts and parts[-1][1] == quote:
        parts[-1] = (parts[-1][0] + text, quote)
    else:
        parts.append((text, quote))


def _scan_double_quote(command: str, index: int, parts: list[WordPart]) -> int | None:
    n = len(command)
    i = index + 1
    _append_part(parts, "", '"')
    while i < n and command[i] != '"':
        escaped = command[i + 1 : i + 2]
        if command[i] == "\\" and escaped in ("$", "`", '"', "\\", "\n"):
            if escaped != "\n":
                _append_part(parts, escaped, "'")
            i += 2
        else:
            _append_part(parts, command[i], '"')
            i += 1
    return None if i >= n else i + 1


def _scan_quoted_or_escape(
    command: str, index: int, parts: list[WordPart]
) -> int | None:
    char = command[index]
    if char == "\\":
        if index + 1 == len(command):
            return None
        if command[index + 1] != "\n":
            _append_part(parts, command[index + 1], "'")
        return index + 2
    if char == "'":
        close = command.find("'", index + 1)
        if close < 0:
            return None
        _append_part(parts, command[index + 1 : close], "'")
        return close + 1
    return _scan_double_quote(command, index, parts)


def _is_redirect_operator(command: str, index: int, parts: list[WordPart]) -> bool:
    char = command[index]
    attached = (
        char in "&|"
        and bool(parts)
        and parts[-1][1] is None
        and parts[-1][0].endswith(("<", ">"))
    )
    return attached or command.startswith("&>", index)


def shell_tokens(command: str) -> list[Token] | None:
    """A Bash command as tokens: ("op", text) for an unquoted ;, &, &&, |, ||, (,
    ) or newline, else ("word", parts), each part (text, quote), quote None for
    unquoted text, '"' for double-quoted text and "'" for text the shell takes as
    written (single quotes or a backslash escape). A & or | right after < or >,
    or a & before >, stays in its redirect's word. None when a quote is left open
    or a backslash ends the command."""
    tokens: list[Token] = []
    parts: list[WordPart] = []
    i, n = 0, len(command)

    def end_word() -> None:
        if parts:
            tokens.append(("word", parts[:]))
            parts.clear()

    while i < n:
        char = command[i]
        if char in "\\'\"":
            next_i = _scan_quoted_or_escape(command, i, parts)
            if next_i is None:
                return None
            i = next_i
        elif char in " \t":
            end_word()
            i += 1
        elif char in "\n;&|()" and not _is_redirect_operator(command, i, parts):
            end_word()
            op = command[i : i + 2] if command[i : i + 2] in ("&&", "||") else char
            tokens.append(("op", op))
            i += len(op)
        else:
            _append_part(parts, char, None)
            i += 1
    end_word()
    return tokens


def assignment(parts: Sequence[WordPart]) -> re.Match[str] | None:
    return ASSIGNMENT.match(parts[0][0]) if parts[0][1] is None else None


def expand(parts: Sequence[WordPart], names: dict[str, str]) -> str:
    return "".join(
        text
        if quote == "'"
        else EXPANSION.sub(
            lambda m: names.get(m.group(1) or m.group(2), m.group(0)), text
        )
        for text, quote in parts
    )


def _empty_names() -> dict[str, str]:
    return {}


def _empty_words() -> list[ShellWord]:
    return []


@dataclass
class _ShellWordState:
    recording: bool
    names: dict[str, str] = field(default_factory=_empty_names)
    words: list[ShellWord] = field(default_factory=_empty_words)
    depth: int = 0
    certain: bool = True
    at_command: bool = True
    piped: bool = False
    count: int = 0


def _drop_mentioned(names: dict[str, str], text: str) -> None:
    mentions = EXPANSION.sub("", text)
    for other in [other for other in names if other in mentions]:
        del names[other]


def _apply_assignment(
    state: _ShellWordState,
    parts: list[WordPart],
    match: re.Match[str],
    number: int | None,
    sure: bool,
) -> None:
    name = match.group(1)
    raw = "".join(text for text, _ in parts)
    _drop_mentioned(state.names, raw[match.end() :])
    expanded = expand([(parts[0][0][match.end() :], None), *parts[1:]], state.names)
    state.words.append((name + "=" + expanded, True, number))
    state.names.pop(name, None)
    if (
        sure
        and name not in SHELL_SET
        and not name.startswith("BASH")
        and not UNRECORDED_VALUE.search(expanded)
    ):
        state.names[name] = expanded


def _flush_simple(
    state: _ShellWordState,
    simple: list[list[WordPart]],
    op: str | None,
) -> None:
    lead = state.at_command
    verb = next(
        ("".join(t for t, _ in p) for p in simple if not assignment(p)),
        None,
    )
    number = (
        state.count
        if state.at_command and not (state.piped and verb in BASH_READERS)
        else None
    )
    alone = bool(simple) and state.at_command and all(assignment(p) for p in simple)
    sure = (
        alone
        and state.recording
        and state.depth == 0
        and state.certain
        and op in KEEPS_ASSIGNMENT
    )
    for parts in simple:
        match = assignment(parts) if lead else None
        if match is not None:
            _apply_assignment(state, parts, match, number, sure)
            continue
        raw = "".join(text for text, _ in parts)
        if lead and raw in RESETS:
            state.names.clear()
        if (lead and raw in COMPOUND) or (parts[0][1] is None and raw[:1] == "#"):
            state.recording = False
        _drop_mentioned(state.names, raw)
        state.words.append((expand(parts, state.names), lead, number))
        lead = False
    state.certain = op in (";", "\n", None) or (op == "&&" and state.certain and sure)
    if op == "(":
        state.depth += 1
    elif op == ")":
        state.depth = max(state.depth - 1, 0)
    state.at_command = op != ")"
    state.piped = op == "|"
    state.count += 1


def shell_words(command: str) -> list[ShellWord] | None:
    """A Bash command's words as (text, lead, simple) triples, quotes removed.

    Expands same-command top-level literal NAME=value assignments, tracks
    command-head markers and simple command numbers, and returns None when the
    command does not parse."""
    tokens = shell_tokens(command)
    if tokens is None:
        return None
    state = _ShellWordState(recording=not any(mark in command for mark in NO_RESOLVE))
    simple: list[list[WordPart]] = []
    for token in tokens:
        if token[0] == "word":
            simple.append(token[1])
            continue
        _flush_simple(state, simple, token[1])
        simple = []
    _flush_simple(state, simple, None)
    return state.words


def _parse_opening_assignments(
    tokens: list[Token], bare_names: bool
) -> tuple[dict[str, str], int] | None:
    names: dict[str, str] = {}
    start = 0
    while True:
        end = next(
            (k for k in range(start, len(tokens)) if tokens[k][0] == "op"),
            None,
        )
        if end is None:
            break
        end_token = tokens[end]
        if end_token[0] != "op" or end_token[1] not in (";", "\n", "&&"):
            break
        words = [tok[1] for tok in tokens[start:end] if tok[0] == "word"]
        if not words or not all(assignment(parts) for parts in words):
            break
        for parts in words:
            match = assignment(parts)
            if match is None:
                return None
            name = match.group(1)
            value = parts[0][0][match.end() :] + "".join(t for t, _ in parts[1:])
            unrecorded = bool(UNRECORDED_VALUE.search(value)) and not (
                bare_names and bool(BARE_NAME.match(value))
            )
            if unrecorded or name in SHELL_SET or name.startswith("BASH"):
                return None
            names[name] = value
        start = end + 1
    return names, start


def _expand_inline_word(parts: list[WordPart], names: dict[str, str]) -> str | None:
    text = ""
    for part, quote in parts:
        if quote is None and ("<" in part or ">" in part):
            return None
        if quote != "'":
            part = EXPANSION.sub(
                lambda m: names.get(m.group(1) or m.group(2), m.group(0)), part
            )
            pattern = UNQUOTED_EXPANSION if quote is None else QUOTED_EXPANSION
            if pattern.search(part):
                return None
        text += part
    return text


def inline_assignments(
    command: str, bare_names: bool = False, drop_stderr: bool = False
) -> tuple[dict[str, str], list[InlineItem]] | None:
    """Return (names, items) for opening standalone NAME=value assignments and
    the expanded remaining tokens, or None if the command cannot be reduced to
    literal tokens."""
    tokens = shell_tokens(command)
    if tokens is None:
        return None
    parsed = _parse_opening_assignments(tokens, bare_names)
    if parsed is None:
        return None
    names, start = parsed
    if names and any(mark in command for mark in NO_RESOLVE):
        return None
    items: list[InlineItem] = []
    pending = False
    for token in tokens[start:]:
        raw = (
            "".join(t for t, _ in token[1])
            if token[0] == "word" and all(q is None for _, q in token[1])
            else None
        )
        if pending:
            if raw != DEV_NULL:
                return None
            pending = False
            continue
        if drop_stderr and raw is not None:
            if raw == STDERR_TO:
                pending = True
                continue
            if STDERR_REDIRECT.fullmatch(raw):
                continue
        if token[0] == "op":
            items.append(("op", token[1]))
            continue
        expanded = _expand_inline_word(token[1], names)
        if expanded is None:
            return None
        items.append(("word", expanded))
    return None if pending else (names, items)


def joined(items: Sequence[InlineItem]) -> str:
    return " ".join(text if kind == "op" else shlex.quote(text) for kind, text in items)
