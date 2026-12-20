"""Lightweight structural JSONC parser preserving 1-based source line numbers."""

from __future__ import annotations

import json
from typing import Any

MIN_PYTHON = (3, 9)


class JsoncParseError(Exception):
    pass


def _skip_comment(text: str, i: int, line: int) -> tuple[int, int] | None:
    if text.startswith("//", i):
        nl = text.find("\n", i + 2)
        return (len(text), line) if nl < 0 else (nl, line)
    if text.startswith("/*", i):
        end = text.find("*/", i + 2)
        if end < 0:
            raise JsoncParseError(f"unterminated block comment at line {line}")
        return end + 2, line + text.count("\n", i + 2, end)
    return None


def _read_string(text: str, i: int, line: int) -> tuple[tuple[str, Any, int], int, int]:
    start_line = line
    n = len(text)
    j = i + 1
    escaped = False
    while j < n:
        c = text[j]
        if c == "\n":
            line += 1
        if escaped:
            escaped = False
        elif c == "\\":
            escaped = True
        elif c == '"':
            break
        j += 1
    if j >= n:
        raise JsoncParseError(f"unterminated string at line {start_line}")
    raw = text[i : j + 1]
    try:
        val = json.loads(raw)
    except ValueError:
        val = raw[1:-1]
    return ("STRING", val, start_line), j + 1, line


def _read_word(text: str, i: int, line: int) -> tuple[tuple[str, Any, int], int]:
    n = len(text)
    j = i
    while j < n and text[j] not in " \t\r\n{}[]:,":
        if text[j] == "/" and j + 1 < n and text[j + 1] in "/*":
            break
        j += 1
    word = text[i:j]
    if word == "true":
        return ("BOOL", True, line), j
    if word == "false":
        return ("BOOL", False, line), j
    if word == "null":
        return ("NULL", None, line), j
    try:
        num = json.loads(word)
    except ValueError as exc:
        raise JsoncParseError(f"unexpected token {word!r} at line {line}") from exc
    if isinstance(num, (int, float)) and not isinstance(num, bool):
        return ("NUMBER", num, line), j
    raise JsoncParseError(f"unexpected token {word!r} at line {line}")


def tokenize_jsonc(text: str) -> list[tuple[str, Any, int]]:
    tokens: list[tuple[str, Any, int]] = []
    n = len(text)
    i = 0
    line = 1
    while i < n:
        ch = text[i]
        if ch in " \t\r":
            i += 1
        elif ch == "\n":
            line += 1
            i += 1
        elif ch == "/" and (comment := _skip_comment(text, i, line)) is not None:
            i, line = comment
        elif ch in "{}[]:,":
            tokens.append((ch, ch, line))
            i += 1
        elif ch == '"':
            tok, i, line = _read_string(text, i, line)
            tokens.append(tok)
        else:
            tok, i = _read_word(text, i, line)
            tokens.append(tok)
    return tokens


class _JsoncParser:
    def __init__(self, tokens: list[tuple[str, Any, int]]) -> None:
        self.tokens = tokens
        self.pos = 0

    def _peek(self) -> tuple[str, Any, int] | None:
        return self.tokens[self.pos] if self.pos < len(self.tokens) else None

    def _next(self) -> tuple[str, Any, int]:
        tok = self.tokens[self.pos]
        self.pos += 1
        return tok

    def parse(self) -> tuple[str, Any, int]:
        node = self._value()
        extra = self._peek()
        if extra is not None:
            raise JsoncParseError(
                f"unexpected trailing token {extra[1]!r} at line {extra[2]}"
            )
        return node

    def _value(self) -> tuple[str, Any, int]:
        tok = self._peek()
        if tok is None:
            raise JsoncParseError("unexpected end of JSONC input")
        kind, val, line = tok
        if kind == "{":
            return self._object()
        if kind == "[":
            return self._array()
        if kind in ("STRING", "BOOL", "NUMBER", "NULL"):
            self.pos += 1
            return (kind.lower(), val, line)
        raise JsoncParseError(f"unexpected token {val!r} at line {line}")

    def _object(
        self,
    ) -> tuple[str, list[tuple[str, int, tuple[str, Any, int]]], int]:
        _, _, start_line = self._next()
        pairs: list[tuple[str, int, tuple[str, Any, int]]] = []
        while True:
            tok = self._peek()
            if tok is None:
                raise JsoncParseError(
                    f"unterminated object starting at line {start_line}"
                )
            if tok[0] == "}":
                self.pos += 1
                return ("object", pairs, start_line)
            if tok[0] != "STRING":
                raise JsoncParseError(f"expected object key at line {tok[2]}")
            _, key, key_line = self._next()
            colon = self._peek()
            if colon is None or colon[0] != ":":
                raise JsoncParseError(
                    f"expected ':' after key {key!r} at line {key_line}"
                )
            self.pos += 1
            value = self._value()
            pairs.append((key, key_line, value))
            sep = self._peek()
            if sep is not None and sep[0] == ",":
                self.pos += 1
                continue
            if sep is not None and sep[0] == "}":
                continue
            raise JsoncParseError(
                f"expected ',' or '}}' after value at line {key_line}"
            )

    def _array(self) -> tuple[str, list[tuple[str, Any, int]], int]:
        _, _, start_line = self._next()
        items: list[tuple[str, Any, int]] = []
        while True:
            tok = self._peek()
            if tok is None:
                raise JsoncParseError(
                    f"unterminated array starting at line {start_line}"
                )
            if tok[0] == "]":
                self.pos += 1
                return ("array", items, start_line)
            items.append(self._value())
            sep = self._peek()
            if sep is not None and sep[0] == ",":
                self.pos += 1
                continue
            if sep is not None and sep[0] == "]":
                continue
            raise JsoncParseError(
                f"expected ',' or ']' in array starting at line {start_line}"
            )


def parse_jsonc(text: str) -> tuple[str, Any, int] | None:
    tokens = tokenize_jsonc(text)
    if not tokens:
        return None
    return _JsoncParser(tokens).parse()
