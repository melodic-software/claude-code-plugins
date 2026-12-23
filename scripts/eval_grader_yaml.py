"""Lightweight stdlib YAML-subset and markdown-grader parser for eval checks."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any, cast

JUDGED_GRADER_TYPES = frozenset({"llm", "baseline"})
KEY_LINE_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_.\-]*)[ \t]*:(?:[ \t]+(.*))?$")
BLOCK_HEADER_RE = re.compile(
    r"^(?P<style>[|>])"
    r"(?:(?P<indent_a>[1-9])(?P<chomp_a>[-+])?|(?P<chomp_b>[-+])(?P<indent_b>[1-9])?)?"
    r"(?:[ \t]+#.*)?$"
)
INT_RE = re.compile(r"^[-+]?[0-9]+$")
FLOAT_RE = re.compile(r"^[-+]?[0-9]*\.[0-9]+$")
YAML_ESCAPES = {"\\": "\\", '"': '"', "/": "/", "n": "\n", "t": "\t", "r": "\r"}


class ParseError(Exception):
    """Raised when an eval YAML or JSON file cannot be parsed."""


def _double_quoted(text: str) -> str:
    escaped = (
        text.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("\t", "\\t")
    )
    return f'"{escaped}"'


def _strip_comment(raw: str) -> str:
    in_single = False
    in_double = False
    idx = 0
    while idx < len(raw):
        ch = raw[idx]
        if in_single:
            if ch == "'":
                if idx + 1 < len(raw) and raw[idx + 1] == "'":
                    idx += 2
                    continue
                in_single = False
        elif in_double:
            if ch == "\\" and idx + 1 < len(raw):
                idx += 2
                continue
            if ch == '"':
                in_double = False
        elif ch == "'":
            in_single = True
        elif ch == '"':
            in_double = True
        elif ch == "#" and (idx == 0 or raw[idx - 1] in (" ", "\t")):
            return raw[:idx].rstrip(" \t")
        idx += 1
    return raw.rstrip(" \t")


def _parse_double_quoted(text: str) -> str:
    out: list[str] = []
    idx = 1
    end = len(text) - 1
    while idx < end:
        ch = text[idx]
        if ch == "\\" and idx + 1 < end:
            nxt = text[idx + 1]
            out.append(YAML_ESCAPES.get(nxt, "\\" + nxt))
            idx += 2
        else:
            out.append(ch)
            idx += 1
    return "".join(out)


def _consume_quoted(inner: str, idx: int, quote: str) -> tuple[str, int]:
    start = idx
    idx += 1
    while idx < len(inner):
        ch = inner[idx]
        if quote == "'" and ch == "'":
            if idx + 1 < len(inner) and inner[idx + 1] == "'":
                idx += 2
                continue
            return inner[start : idx + 1], idx + 1
        if quote == '"':
            if ch == "\\" and idx + 1 < len(inner):
                idx += 2
                continue
            if ch == '"':
                return inner[start : idx + 1], idx + 1
        idx += 1
    return inner[start:], idx


def _split_flow_items(inner: str) -> list[str]:
    items: list[str] = []
    buf: list[str] = []
    depth = 0
    idx = 0
    while idx < len(inner):
        ch = inner[idx]
        if ch in ("'", '"'):
            seg, idx = _consume_quoted(inner, idx, ch)
            buf.append(seg)
            continue
        if ch in "[{":
            depth += 1
            buf.append(ch)
        elif ch in "]}":
            depth -= 1
            buf.append(ch)
        elif ch == "," and depth == 0:
            items.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
        idx += 1
    tail = "".join(buf).strip()
    if tail:
        items.append(tail)
    return items


def _parse_scalar(raw: str) -> Any:
    text = _strip_comment(raw).strip()
    if not text or text in ("null", "~", "Null", "NULL"):
        return None
    if text in ("true", "True", "TRUE"):
        return True
    if text in ("false", "False", "FALSE"):
        return False
    if len(text) >= 2 and text[0] == "'" and text[-1] == "'":
        return text[1:-1].replace("''", "'")
    if len(text) >= 2 and text[0] == '"' and text[-1] == '"':
        return _parse_double_quoted(text)
    if text.startswith("[") and text.endswith("]"):
        inner = text[1:-1].strip()
        return (
            [_parse_scalar(item) for item in _split_flow_items(inner)] if inner else []
        )
    if text.startswith("{") and text.endswith("}"):
        return _parse_flow_mapping(text[1:-1].strip())
    if INT_RE.match(text):
        return int(text)
    if FLOAT_RE.match(text):
        return float(text)
    return text


def _parse_flow_mapping(inner: str) -> dict[str, Any]:
    result: dict[str, Any] = {}
    if not inner:
        return result
    for part in _split_flow_items(inner):
        if ":" not in part:
            continue
        k, v = part.split(":", 1)
        result[str(_parse_scalar(k))] = _parse_scalar(v)
    return result


def _fold_block_lines(lines: list[str]) -> str:
    if not lines:
        return ""
    parts: list[str] = []
    for idx, line in enumerate(lines):
        if idx == 0:
            parts.append(line)
        elif line == "" or lines[idx - 1] == "":
            parts.append("\n" + line)
        else:
            parts.append(" " + line)
    return "".join(parts)


def _read_block_scalar(
    lines: list[str], start: int, parent_indent: int, header: re.Match[str]
) -> tuple[str, int]:
    style = header.group("style")
    chomp = header.group("chomp_a") or header.group("chomp_b") or ""
    explicit_indent = header.group("indent_a") or header.group("indent_b")
    content_indent = (
        parent_indent + int(explicit_indent) if explicit_indent is not None else None
    )
    end = start
    while end < len(lines):
        line = lines[end]
        if line.strip():
            width = len(line) - len(line.lstrip(" "))
            if content_indent is None:
                if width <= parent_indent:
                    break
                content_indent = width
            elif width < content_indent:
                break
        end += 1
    if content_indent is None:
        return "", end
    body_lines = [
        line[content_indent:] if len(line) >= content_indent else ""
        for line in lines[start:end]
    ]
    while body_lines and body_lines[-1] == "":
        body_lines.pop()
    text = "\n".join(body_lines) if style == "|" else _fold_block_lines(body_lines)
    if chomp == "-":
        return text, end
    return (text + "\n") if text else "", end


def _match_block_header(
    indent: int, stripped: str
) -> tuple[str, re.Match[str], int] | None:
    head, rest, parent = "", stripped, indent
    if stripped == "-" or stripped.startswith("- "):
        rest = stripped[1:].lstrip(" ")
        head = stripped[: len(stripped) - len(rest)]
    key_m = KEY_LINE_RE.match(rest)
    if key_m:
        if key_m.group(2) is None:
            return None
        if head:
            parent = indent + len(head)
        head += rest[: key_m.start(2)]
        rest = key_m.group(2)
    hdr = BLOCK_HEADER_RE.match(rest)
    if hdr is None:
        return None
    return head, hdr, parent


def _prepare_yaml_lines(text: str) -> list[tuple[int, str]]:
    raw_lines = text.splitlines()
    prepared: list[tuple[int, str]] = []
    idx = 0
    while idx < len(raw_lines):
        raw = raw_lines[idx]
        idx += 1
        stripped = raw.strip()
        if not stripped or stripped.startswith("#") or stripped in ("---", "..."):
            continue
        body = raw.lstrip(" ")
        indent = len(raw) - len(body)
        blk = _match_block_header(indent, stripped)
        if blk is not None:
            head, hdr, parent = blk
            val, idx = _read_block_scalar(raw_lines, idx, parent, hdr)
            stripped = head + _double_quoted(val)
        prepared.append((indent, stripped))
    return prepared


def _parse_block(
    lines: list[tuple[int, str]], idx: int, min_indent: int
) -> tuple[Any, int]:
    if idx >= len(lines):
        return None, idx
    indent, content = lines[idx]
    if indent < min_indent:
        return None, idx
    if content == "-" or content.startswith("- "):
        return _parse_list(lines, idx, indent)
    return _parse_mapping(lines, idx, indent)


def _parse_list(
    lines: list[tuple[int, str]], idx: int, list_indent: int
) -> tuple[list[Any], int]:
    items: list[Any] = []
    while idx < len(lines):
        indent, content = lines[idx]
        if indent != list_indent or not (content == "-" or content.startswith("- ")):
            break
        rest = content[1:].lstrip(" ")
        item_indent = indent + len(content) - len(rest) if rest else indent + 1
        idx += 1
        if not rest:
            val, idx = _parse_block(lines, idx, list_indent + 1)
            items.append(val)
            continue
        key_m = KEY_LINE_RE.match(rest)
        if key_m:
            entry: dict[str, Any] = {}
            k = key_m.group(1)
            v_str = key_m.group(2)
            if v_str is None or not _strip_comment(v_str):
                entry[k], idx = _parse_block(lines, idx, item_indent + 1)
            else:
                entry[k] = _parse_scalar(v_str)
            if idx < len(lines) and lines[idx][0] >= item_indent:
                more, idx = _parse_mapping(lines, idx, lines[idx][0])
                entry.update(more)
            items.append(entry)
        else:
            items.append(_parse_scalar(rest))
    return items, idx


def _parse_mapping(
    lines: list[tuple[int, str]], idx: int, map_indent: int
) -> tuple[dict[str, Any], int]:
    mapping: dict[str, Any] = {}
    while idx < len(lines):
        indent, content = lines[idx]
        if indent != map_indent or content == "-" or content.startswith("- "):
            break
        key_m = KEY_LINE_RE.match(content)
        if not key_m:
            raise ParseError(f"unsupported YAML line: {content!r}")
        k = key_m.group(1)
        v_str = key_m.group(2)
        idx += 1
        if v_str is None or not _strip_comment(v_str):
            if idx < len(lines) and lines[idx][0] >= map_indent:
                next_indent, next_content = lines[idx]
                is_seq = next_content == "-" or next_content.startswith("- ")
                if next_indent > map_indent or (next_indent == map_indent and is_seq):
                    mapping[k], idx = _parse_block(lines, idx, next_indent)
                else:
                    mapping[k] = None
            else:
                mapping[k] = None
        else:
            mapping[k] = _parse_scalar(v_str)
    return mapping, idx


def parse_yaml_mapping(text: str, rel_path: str) -> dict[str, Any]:
    prepared = _prepare_yaml_lines(text)
    if not prepared:
        return {}
    try:
        value, next_idx = _parse_block(prepared, 0, 0)
    except ParseError as exc:
        raise ParseError(f"{rel_path}: {exc}") from exc
    if next_idx < len(prepared):
        raise ParseError(
            f"{rel_path}: unparsed trailing YAML near {prepared[next_idx][1]!r}"
        )
    if not isinstance(value, dict):
        raise ParseError(f"{rel_path}: expected YAML mapping")
    return cast(dict[str, Any], value)


def parse_frontmatter_mapping(text: str, rel_path: str) -> dict[str, Any]:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return {}
    end_idx = next((i for i in range(1, len(lines)) if lines[i].strip() == "---"), -1)
    if end_idx == -1:
        raise ParseError(f"{rel_path}: unterminated YAML frontmatter")
    return parse_yaml_mapping("\n".join(lines[1:end_idx]), rel_path)


def parse_markdown_grader(text: str, rel_path: str) -> dict[str, Any]:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        raise ParseError(f"{rel_path}: missing YAML frontmatter delimiter")
    end_idx = next((i for i in range(1, len(lines)) if lines[i].strip() == "---"), -1)
    if end_idx == -1:
        raise ParseError(f"{rel_path}: unterminated YAML frontmatter")
    fm = parse_yaml_mapping("\n".join(lines[1:end_idx]), rel_path)
    body = "\n".join(lines[end_idx + 1 :]).strip()
    gtype = str(fm.get("type", "")).strip()
    if body:
        if gtype == "regex" and not fm.get("pattern"):
            fm["pattern"] = body
        elif gtype in JUDGED_GRADER_TYPES and not fm.get("criteria"):
            fm["criteria"] = body
    if not fm.get("name"):
        fm["name"] = Path(rel_path).stem
    return fm
