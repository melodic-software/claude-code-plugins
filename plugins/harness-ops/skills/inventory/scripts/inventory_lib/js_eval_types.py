"""JavaScript evaluation data structures, object-field indexing, and chain reading."""

from __future__ import annotations

import itertools
import math
import re
from dataclasses import dataclass, field, replace
from typing import Any, Protocol

from inventory_lib.brace_map import BraceMap
from inventory_lib.js_literals import (
    _ELLIPSIS,
    _ID_START,
    _IDENT,
    _MAX_COMBINATIONS,
    _MAX_HOPS,
    _QUOTES,
    NO_SCOPE,
    Scope,
    _ident_end,
    _match_close,
    _read_literal,
    _skip_ws,
)

_STATIC_WORD_RE = re.compile(r"[A-Za-z0-9]")
_OBJECT_FIELD_HEAD_RE = re.compile(r"(?:(get|set|async)\s+)?(" + _IDENT + r")\s*(:|\()")


@dataclass
class _Values:
    """String values an expression can take, collected in source order."""

    variants: list[str] = field(default_factory=list)
    unresolved: int = 0
    via: set[str] = field(default_factory=set)

    def add(self, value: str) -> None:
        if value in self.variants:
            self.variants.remove(value)
        self.variants.append(value)


class _Alternatives(list[str]):
    """An expression's string values; `partial` flags unrecorded alternatives."""

    partial: bool = False


@dataclass(frozen=True)
class _ChainStep:
    kind: str
    text: str
    open_paren: int = 0


class _ExprResolver(Protocol):
    def resolve_chain(
        self,
        ctx: _EvalCtx,
        chain: list[_ChainStep],
        pos: int,
        acc: _Values,
    ) -> list[str] | None: ...

    def table_arrow(
        self,
        ctx: _EvalCtx,
        k: int,
        n: int,
        acc: _Values,
    ) -> int | None: ...


@dataclass(frozen=True)
class _EvalCtx:
    src: str
    braces: BraceMap
    resolver: _ExprResolver
    hops: int = _MAX_HOPS
    anchor: int | None = None
    shadow: Scope = NO_SCOPE
    deferred: bool = False

    def derive(self, **changes: Any) -> _EvalCtx:
        return replace(self, **changes)


def _combine(choices: list[list[str]], sep: str = "") -> list[str]:
    if math.prod(len(c) for c in choices) > _MAX_COMBINATIONS:
        choices = [[c[-1]] for c in choices]
    return [sep.join(combo) for combo in itertools.product(*choices)]


def _add_static(acc: _Values, text: str) -> None:
    if _ELLIPSIS in text and not _STATIC_WORD_RE.search(text.replace(_ELLIPSIS, "")):
        acc.unresolved += 1
    else:
        acc.add(text)


def _advance_object_value(src: str, braces: BraceMap, i: int, close: int) -> int | None:
    ch = src[i]
    if ch in _QUOTES:
        return _read_literal(src, i, close)[1]
    if ch == "{":
        end = braces.pairs.get(i)
        return None if end is None else end + 1
    if ch in "([":
        return _match_close(src, braces, i, close)
    return i + 1


def _record_object_field(
    src: str,
    braces: BraceMap,
    match: re.Match[str],
    close: int,
    *,
    methods: bool,
) -> tuple[tuple[str, tuple[str, int]] | None, int]:
    key = match.group(2)
    if match.group(3) == ":" and not match.group(1):
        return (key, ("value", match.end())), match.end()
    j = _skip_ws(src, _match_close(src, braces, match.end() - 1, close), close)
    if match.group(1) == "get" and src.startswith("{", j):
        return (key, ("getter", j)), j
    if methods and match.group(1) != "set" and src.startswith("{", j):
        return (key, ("method", j)), j
    return None, j


def _object_fields(
    src: str, braces: BraceMap, open_i: int, *, methods: bool = False
) -> dict[str, tuple[str, int]]:
    close = braces.pairs.get(open_i)
    if close is None:
        return {}
    fields: dict[str, tuple[str, int]] = {}
    i, expect_key = open_i + 1, True
    while i < close:
        ch = src[i]
        if ch in " \t\r\n":
            i += 1
            continue
        if ch == ",":
            expect_key = True
            i += 1
            continue
        if expect_key and ch in _ID_START:
            match = _OBJECT_FIELD_HEAD_RE.match(src, i, close)
            if match:
                entry, i = _record_object_field(
                    src, braces, match, close, methods=methods
                )
                if entry is not None:
                    fields.setdefault(entry[0], entry[1])
                expect_key = False
                continue
        expect_key = False
        nxt = _advance_object_value(src, braces, i, close)
        if nxt is None:
            break
        i = nxt
    return fields


def _read_chain(
    src: str, braces: BraceMap, i: int, n: int
) -> tuple[list[_ChainStep], int]:
    j = _ident_end(src, i)
    chain = [_ChainStep("id", src[i:j])]
    i = j
    while i < n:
        if src.startswith("?.", i):
            i += 1
        if src.startswith(".", i) and i + 1 < n and src[i + 1] in _ID_START:
            j = _ident_end(src, i + 1)
            chain.append(_ChainStep("prop", src[i + 1 : j]))
            i = j
        elif src.startswith("(", i):
            j = _match_close(src, braces, i, n)
            chain.append(_ChainStep("call", src[i + 1 : j - 1].strip(), i))
            i = j
        elif src.startswith("[", i):
            j = _match_close(src, braces, i, n)
            chain.append(_ChainStep("index", ""))
            i = j
        else:
            break
    return chain, i
