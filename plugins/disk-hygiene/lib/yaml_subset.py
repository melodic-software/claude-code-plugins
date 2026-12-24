#!/usr/bin/env python3
# GENERATED from lib/yaml_subset.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""A parser for the YAML subset this plugin reads (design thread T22).

The standard library has no YAML parser and the plugin forbids a third-party
one, so every surface it reads is written in this subset:

- block mappings (`key: value`, nested by indentation, two or more spaces);
- block sequences (`- item`, scalar or mapping items, a mapping item may start
  on the dash line);
- flow sequences of scalars (`[a, "b", 3]`), including the empty `[]`;
- scalars: single- and double-quoted strings, plain strings, integers,
  floats, `true`/`false`, `null`/`~`, and an empty value meaning `null`;
- `#` comments outside quotes, and blank lines.

This reader stays its own implementation instead of retiring onto the shared
`lib/yaml-subset.mjs`: the plugin requires Python 3 and treats Node as optional
(`prerequisites.json`), so a config read cannot depend on a node runtime. It
follows the shared reader's quoting rules, including a backslash-escaped quote
inside a double-quoted string, which does not end the string.

Everything else is outside the subset and is reported with its line number
rather than parsed partially: flow mappings (`{`), anchors and aliases (`&`,
`*`), tags (`!`), block scalars (`|`, `>`), multi-document markers (`---`),
tab indentation, and duplicate keys.

Command line: `yaml_subset.py <file>` prints the parsed document as JSON and
exits 0; exit 2 on a usage error or a construct outside the subset (the message
names the construct and the line).
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any

MIN_PYTHON = (3, 10)
MAX_DEPTH = 64


class YamlSubsetError(ValueError):
    def __init__(self, line: int, message: str) -> None:
        super().__init__(f"line {line}: {message}")
        self.line = line


_INT = re.compile(r"^[-+]?\d+$")
_FLOAT = re.compile(r"^[-+]?(\d+\.\d*|\.\d+|\d+)([eE][-+]?\d+)?$")
_ESCAPES = {"n": "\n", "t": "\t", '"': '"', "\\": "\\", "/": "/"}
_SCALAR_LITERALS: dict[str, bool | None] = {
    **dict.fromkeys(("null", "Null", "NULL", "~"), None),
    **dict.fromkeys(("true", "True", "TRUE"), True),
    **dict.fromkeys(("false", "False", "FALSE"), False),
}


def _quote_step(text: str, i: int, quote: str) -> int:
    """Return index increment inside a quoted string, or 0 if text[i] closes it."""
    if quote == '"' and text[i] == "\\" and i + 1 < len(text):
        return 2
    if quote == "'" and text[i] == "'" and i + 1 < len(text) and text[i + 1] == "'":
        return 2
    return 0 if text[i] == quote else 1


def _is_item(content: str) -> bool:
    return content == "-" or content.startswith("- ")


def _value_starts_at(text: str, index: int) -> bool:
    before = text[:index].rstrip()
    if before == "" or before.lstrip() == "-" or before[-1] in "[,":
        return True
    return before.endswith(":") and text[index - 1] in " \t"


def _strip_comment(text: str) -> str:
    quote: str | None = None
    i = 0
    while i < len(text):
        ch = text[i]
        if quote:
            step = _quote_step(text, i, quote)
            if step == 0:
                quote = None
                i += 1
            else:
                i += step
            continue
        if ch in ("'", '"') and _value_starts_at(text, i):
            quote = ch
        elif ch == "#" and (i == 0 or text[i - 1] in " \t"):
            return text[:i].rstrip()
        i += 1
    return text.rstrip()


def _closing_quote(text: str) -> int:
    quote = text[0]
    i = 1
    while i < len(text):
        step = _quote_step(text, i, quote)
        if step == 0:
            return i
        i += step
    return -1


def _unquote(text: str, line: int) -> str:
    quote = text[0]
    if len(text) < 2 or text[-1] != quote:
        raise YamlSubsetError(line, "unterminated quoted string")
    body = text[1:-1]
    if quote == "'":
        return body.replace("''", "'")
    out: list[str] = []
    i = 0
    while i < len(body):
        ch = body[i]
        if ch == "\\" and i + 1 < len(body):
            nxt = body[i + 1]
            if nxt in _ESCAPES:
                out.append(_ESCAPES[nxt])
                i += 2
                continue
            raise YamlSubsetError(
                line, f"unsupported escape \\{nxt} in double-quoted string"
            )
        out.append(ch)
        i += 1
    return "".join(out)


def _reject_unsupported_scalar(text: str, line: int) -> None:
    if text[0] == "{":
        raise YamlSubsetError(
            line, "flow mapping ({...}) is outside the subset; use block style"
        )
    if text[0] in ("&", "*"):
        raise YamlSubsetError(line, "anchors and aliases are outside the subset")
    if text[0] == "!":
        raise YamlSubsetError(line, "tags are outside the subset")
    if text in ("|", ">", "|-", ">-", "|+", ">+"):
        raise YamlSubsetError(line, "block scalars (| and >) are outside the subset")
    if re.search(r":[ \t]", text):
        raise YamlSubsetError(line, "a plain value may not hold `: `; quote it")


def _scalar(text: str, line: int) -> Any:
    text = text.strip()
    if text == "":
        return None
    if text[0] in ("'", '"'):
        return _unquote(text, line)
    if text[0] == "[":
        return _flow_sequence(text, line)
    _reject_unsupported_scalar(text, line)
    if text in _SCALAR_LITERALS:
        return _SCALAR_LITERALS[text]
    if _INT.match(text):
        return int(text)
    if _FLOAT.match(text):
        return float(text)
    return text


def _split_flow_items(body: str) -> list[str]:
    items: list[str] = []
    current = ""
    quote: str | None = None
    depth = 0
    i = 0
    while i < len(body):
        ch = body[i]
        if quote:
            step = _quote_step(body, i, quote)
            if step == 0:
                current += ch
                quote = None
                i += 1
            else:
                current += body[i : i + step]
                i += step
            continue
        if ch in ("'", '"'):
            quote = ch
        elif ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
        elif ch == "," and depth == 0:
            items.append(current)
            current = ""
            i += 1
            continue
        current += ch
        i += 1
    items.append(current)
    return items


def _flow_sequence(text: str, line: int) -> list[Any]:
    if not text.endswith("]"):
        raise YamlSubsetError(line, "unterminated flow sequence")
    body = text[1:-1].strip()
    if body == "":
        return []
    result: list[Any] = []
    for raw_item in _split_flow_items(body):
        item = raw_item.strip()
        if item.startswith("["):
            raise YamlSubsetError(line, "nested flow sequences are outside the subset")
        result.append(_scalar(item, line))
    return result


def _split_key(content: str, line: int) -> tuple[str, str] | None:
    if content.startswith(("'", '"')):
        close = _closing_quote(content)
        if close == -1:
            raise YamlSubsetError(line, "unterminated quoted key")
        key = _unquote(content[: close + 1], line)
        rest = content[close + 1 :]
        if rest.startswith(":") and (len(rest) == 1 or rest[1] in " \t"):
            return key, rest[1:].strip()
        return None
    match = re.match(r"^([^\s:\[\]{}#][^:#]*?):(?:\s+([^\u2028\u2029]*))?$", content)
    if match:
        key, rest = match.group(1).strip(), (match.group(2) or "").strip()
    elif content.endswith(":"):
        key, rest = content[:-1].strip(), ""
    else:
        return None
    if re.search(r"[\s$.]", key):
        raise YamlSubsetError(
            line,
            f"a plain key may not hold a space, `$` or `.`; quote it: {key!r}",
        )
    return key, rest


class _Parser:
    def __init__(self, text: str) -> None:
        self.lines: list[tuple[int, int, str]] = []
        self.depth = 0
        for number, raw in enumerate(
            re.split(r"\r\n|\r|\n", text.removeprefix("\ufeff")), 1
        ):
            if raw.startswith(("---", "...")):
                raise YamlSubsetError(number, "document markers are outside the subset")
            stripped = _strip_comment(raw)
            if not stripped.strip():
                continue
            indent = len(stripped) - len(stripped.lstrip(" "))
            if stripped[indent] == "\t":
                raise YamlSubsetError(number, "tab indentation is outside the subset")
            self.lines.append((indent, number, stripped[indent:]))
        self.pos = 0

    def parse(self) -> Any:
        if not self.lines:
            return None
        value = self._block(self.lines[0][0])
        if self.pos < len(self.lines):
            indent, number, content = self.lines[self.pos]
            raise YamlSubsetError(
                number, f"unexpected content at indent {indent}: {content!r}"
            )
        return value

    def _block(self, indent: int) -> Any:
        _, number, content = self.lines[self.pos]
        if _is_item(content):
            return self._sequence(indent)
        if _split_key(content, number) is None:
            raise YamlSubsetError(
                number, f"expected a mapping entry or sequence item, got {content!r}"
            )
        return self._mapping(indent)

    def _mapping(
        self, indent: int, seed: dict[str, Any] | None = None
    ) -> dict[str, Any]:
        result: dict[str, Any] = {} if seed is None else seed
        while self.pos < len(self.lines):
            line_indent, number, content = self.lines[self.pos]
            if line_indent < indent:
                break
            if line_indent > indent:
                raise YamlSubsetError(
                    number, f"unexpected indent {line_indent} (expected {indent})"
                )
            split = _split_key(content, number)
            if split is None:
                raise YamlSubsetError(
                    number, f"expected a mapping entry, got {content!r}"
                )
            key, rest = split
            if key in result:
                raise YamlSubsetError(number, f"duplicate key {key!r}")
            self.pos += 1
            if rest == "":
                result[key] = self._nested(indent)
            else:
                result[key] = _scalar(rest, number)
        return result

    def _nested(self, parent_indent: int) -> Any:
        if self.pos >= len(self.lines):
            return None
        child_indent, child_line, content = self.lines[self.pos]
        if child_indent < parent_indent or (
            child_indent == parent_indent and not _is_item(content)
        ):
            return None
        if self.depth == MAX_DEPTH:
            raise YamlSubsetError(
                child_line,
                f"nesting deeper than {MAX_DEPTH} levels is outside the subset",
            )
        self.depth += 1
        try:
            return (
                self._block(child_indent)
                if child_indent > parent_indent
                else self._sequence(child_indent)
            )
        finally:
            self.depth -= 1

    def _sequence(self, indent: int) -> list[Any]:
        result: list[Any] = []
        while self.pos < len(self.lines):
            line_indent, number, content = self.lines[self.pos]
            if line_indent < indent or not _is_item(content):
                break
            if line_indent > indent:
                raise YamlSubsetError(
                    number, f"unexpected indent {line_indent} (expected {indent})"
                )
            item = content[1:].strip()
            self.pos += 1
            if item == "":
                has_child = (
                    self.pos < len(self.lines) and self.lines[self.pos][0] > indent
                )
                result.append(self._nested(indent) if has_child else None)
                continue
            unclosed = item[0] in ("'", '"') and _closing_quote(item) == -1
            split = None if unclosed else _split_key(item, number)
            if split is None:
                result.append(_scalar(item, number))
                continue
            item_indent = indent + 2
            key, rest = split
            first = self._nested(item_indent) if rest == "" else _scalar(rest, number)
            has_more = (
                self.pos < len(self.lines) and self.lines[self.pos][0] == item_indent
            )
            result.append(
                self._mapping(item_indent, {key: first}) if has_more else {key: first}
            )
        return result


def parse(text: str) -> Any:
    """Parse a document written in the subset; raise YamlSubsetError otherwise."""
    return _Parser(text).parse()


def load(path: str) -> Any:
    with Path(path).open(encoding="utf-8") as handle:
        return parse(handle.read())


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: yaml_subset.py <file>", file=sys.stderr)
        return 2
    try:
        value = load(argv[0])
    except YamlSubsetError as exc:
        print(f"yaml_subset.py: {argv[0]}: {exc}", file=sys.stderr)
        return 2
    except OSError as exc:
        print(f"yaml_subset.py: {exc}", file=sys.stderr)
        return 2
    print(json.dumps(value, indent=2))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"yaml_subset.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
