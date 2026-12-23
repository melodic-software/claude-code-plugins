"""Line-based YAML entry and flow-mapping scanner for `babysit_workflow_yaml`."""

from __future__ import annotations

import json
import re
from collections import Counter
from dataclasses import dataclass

ENTRY_RE = re.compile(r"""(['"]?)([^\s'":#{}\[\],]+)\1\s*:(?:\s+(.*))?$""")
BLOCK_SCALAR_RE = re.compile(r"[|>][0-9+-]*")
_FLOW_KEY = re.compile(r"""(['"]?)([^\s'":#{}\[\],]+)\1\s*:\s*""")
_FLOW_START = re.compile(r"""(?:-\s+)*(?:(['"]?)[^\s'":#{}\[\],]+\1\s*:\s+)?[\[{]""")


def strip_scalar(value: str) -> str:
    """Strip inline comment, outer whitespace, and matching single/double quotes."""
    return value.split(" #", 1)[0].strip().strip("'\"")


def join_flow(content: str, lines: list[str], i: int) -> tuple[str, int]:
    """Join continuation lines of a multi-line flow sequence or mapping."""
    if not _FLOW_START.match(content.lstrip()):
        return content, i
    depth = sum(map(content.count, "[{")) - sum(map(content.count, "]}"))
    while depth > 0 and i < len(lines):
        more = lines[i].split(" #", 1)[0].strip()
        depth += sum(map(more.count, "[{")) - sum(map(more.count, "]}"))
        content += " " + more
        i += 1
    return content, i


@dataclass
class _EntryState:
    lines: list[str]
    scalars: bool
    entries: list[tuple[tuple[str, ...], str]]
    stack: list[tuple[int, str]]
    items: Counter[tuple[str, ...]]


def _pop_stack(stack: list[tuple[int, str]], indent: int, dash: bool) -> None:
    while stack and (
        stack[-1][0] > indent
        or (stack[-1][0] == indent and (not dash or stack[-1][1].startswith("[")))
    ):
        stack.pop()


def _consume_dashes(state: _EntryState, stripped: str, indent: int) -> tuple[str, int]:
    while stripped == "-" or stripped.startswith("- "):
        parent = tuple(s for _, s in state.stack)
        state.stack.append((indent, f"[{state.items[parent]}]"))
        state.items[parent] += 1
        rest = stripped[1:].lstrip()
        indent += len(stripped) - len(rest)
        stripped = rest
    return stripped, indent


def _append_entry(state: _EntryState, i: int, indent: int, stripped: str) -> int:
    path = tuple(s for _, s in state.stack)
    m = ENTRY_RE.match(stripped)
    if not m and stripped.startswith("{"):
        state.entries += flow_pairs(path, stripped)
        return -1
    if not m:
        state.entries.append((path, strip_scalar(stripped)))
        return -1
    key, value = m[2], strip_scalar(m[3] or "")
    state.entries.append(((*path, key), value))
    if not value or BLOCK_SCALAR_RE.fullmatch(value):
        state.stack.append((indent, key))
        if value:
            state.entries[-1] = (
                (*path, key),
                block_text(state.lines, i, indent) if state.scalars else value,
            )
            return indent
    elif value.startswith("{"):
        state.entries += flow_pairs((*path, key), value)
    return -1


def yaml_entries(text: str, scalars: bool = False) -> list[tuple[tuple[str, ...], str]]:
    """Each key's path and value. With `scalars`, a block scalar's value is
    its text, folded to one line, and not its `|` or `>` marker."""
    lines = text.split("\n")
    state = _EntryState(
        lines=lines,
        scalars=scalars,
        entries=[],
        stack=[],
        items=Counter(),
    )
    scalar_at = -1
    i = 0
    while i < len(lines):
        content = lines[i].split(" #", 1)[0].rstrip()
        i += 1
        stripped = content.lstrip()
        indent = len(content) - len(stripped)
        if not stripped or stripped.startswith("#"):
            continue
        if scalar_at >= 0 and indent > scalar_at:
            continue
        scalar_at = -1
        content, i = join_flow(content, lines, i)
        stripped = content.lstrip()
        dash = stripped == "-" or stripped.startswith("- ")
        _pop_stack(state.stack, indent, dash)
        stripped, indent = _consume_dashes(state, stripped, indent)
        if not stripped:
            continue
        scalar_at = _append_entry(state, i, indent, stripped)
    return state.entries


def block_text(lines: list[str], start: int, indent: int) -> str:
    """A block scalar's text from line `start` on, folded to one line: each
    line indented more than `indent`, up to the first that is not."""
    text: list[str] = []
    for line in lines[start:]:
        stripped = line.strip()
        if stripped and len(line) - len(line.lstrip()) <= indent:
            break
        if stripped:
            text.append(stripped)
    return " ".join(text)


def _flow_value(value: str) -> str:
    value = value.strip()
    if len(value) > 1 and value[0] == value[-1] == '"':
        try:
            return str(json.loads(value))
        except ValueError:
            return strip_scalar(value)
    if len(value) > 1 and value[0] == value[-1] == "'":
        return value[1:-1].replace("''", "'")
    return strip_scalar(value)


def _scan_quoted(text: str, i: int) -> int:
    quote = text[i]
    n = len(text)
    i += 1
    while i < n:
        if quote == "'" and text[i] == "'":
            if i + 1 < n and text[i + 1] == "'":
                i += 2
                continue
            return i + 1
        if quote == '"' and text[i] == "\\":
            i += 2
            continue
        if quote == '"' and text[i] == '"':
            return i + 1
        i += 1
    return n


def _scan_expr(text: str, i: int) -> tuple[int, bool]:
    close = text.find("}}", i + 3)
    if close == -1:
        return i + 3, True
    if "\n" in text[i:close]:
        return i + 3, False
    return close + 2, False


def _step_bracket(
    text: str, i: int, brackets: int, braces: int
) -> tuple[int, int, int] | None:
    c = text[i]
    if c in "'\"" and text[i - 1] in "[, \t\r\n":
        return _scan_quoted(text, i), brackets, braces
    if c == "[":
        return i + 1, brackets + 1, braces
    if c == "]":
        return i + 1, brackets - 1, braces
    if c == "{":
        return i + 1, brackets, braces + 1
    if c == "}":
        if braces == 0:
            return None
        return i + 1, brackets, braces - 1
    return i + 1, brackets, braces


def _scan_flow_value(text: str, i: int, no_expr_close: bool) -> tuple[int, bool]:
    n = len(text)
    if i < n and text[i] in "'\"":
        return _scan_quoted(text, i), no_expr_close
    brackets = 0
    braces = 0
    while i < n:
        if not no_expr_close and text.startswith("${{", i):
            i, no_expr_close = _scan_expr(text, i)
            continue
        if brackets > 0:
            stepped = _step_bracket(text, i, brackets, braces)
            if stepped is None:
                break
            i, brackets, braces = stepped
            continue
        c = text[i]
        if c == "[":
            brackets = 1
        elif c in ",{}":
            break
        i += 1
    return i, no_expr_close


def _skip_unmatched_flow(text: str, i: int) -> int:
    n = len(text)
    while i < n and text[i] not in ",{}":
        i += 1
    return i


def flow_pairs(path: tuple[str, ...], text: str) -> list[tuple[tuple[str, ...], str]]:
    """Extract nested `(key_path, value)` pairs from a YAML flow mapping."""
    out: list[tuple[tuple[str, ...], str]] = []
    stack: list[tuple[str, ...]] = []
    n = len(text)
    i = 0
    no_expr_close = False
    while i < n:
        ch = text[i]
        if ch in " \t\r\n,":
            i += 1
            continue
        if ch == "{":
            stack.append(stack[-1] if stack else path)
            i += 1
            continue
        if ch == "}":
            if stack:
                stack.pop()
            i += 1
            continue
        m = _FLOW_KEY.match(text, i)
        if not m:
            i = _skip_unmatched_flow(text, i)
            continue
        key, i = m[2], m.end()
        base = stack[-1] if stack else path
        if i < n and text[i] == "{":
            child = (*base, key)
            out.append((child, ""))
            stack.append(child)
            i += 1
            continue
        start = i
        i, no_expr_close = _scan_flow_value(text, i, no_expr_close)
        out.append(((*base, key), _flow_value(text[start:i])))
    return out
