"""JavaScript module imports/exports, lexical scope, and binding declarations."""

from __future__ import annotations

import functools
import re
from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

from inventory_lib.brace_map import BraceMap, _chunk_span, _chunk_starts
from inventory_lib.constants import SHORT_VALUE_LOCALITY_BYTES
from inventory_lib.js_literals import (
    Scope,
    _head_open,
    _mask_strings,
    _match_close,
    _param_names,
    _skip_ws,
)
from inventory_lib.runtime import active_parser

_HEADER_LINE_RE = re.compile(r"[ \t]*(?://[^\n]*)?\n")
_IMPORT_STMT_RE = re.compile(r'\s*import\s*(?:\{([^{}]*)\}\s*from\s*)?"[^"\n]*"\s*;?')
_EXPORT_TAIL_RE = re.compile(r"export\s*\{([^{}]*)\}\s*;?\s*\Z")
_CONTROL_HEAD_RE = re.compile(r"(?<![\w$.])(?:if|for|while|switch|catch|with)\s*\Z")
_KEYWORD_START_RE = re.compile(r"\s*(var|let|const)\s")
_FOR_PREFIX_RE = re.compile(r"\bfor\s*(?:await\s*)?$")
_DECL_KEYWORD_HEAD_RE = re.compile(r"\b(?:var|let|const)\s+$")
_COMMA_HEAD_RE = re.compile(r",\s*$")
_CATCH_OPEN_RE = re.compile(r"catch\s*\(\s*$")
_ASSIGN_AHEAD_RE = re.compile(r"\s*=(?![=>])")
_DECL_OR_COMMA_HEAD_RE = re.compile(r"(?:\b(?:var|let|const)\s+|,\s*)$")
_EXPORT_TAIL_LOOKBACK = 65_536
_STATEMENT_LOOKBACK = 4096
_HEAD_LOOKBACK = 16
_DECL_HEAD_LOOKBACK = 8
_CATCH_HEAD_LOOKBACK = 12


@functools.lru_cache(maxsize=4096)
def _chunk_imports(src: str, lo: int, hi: int) -> dict[str, str]:
    """Return a module's imported names mapped from local name to exported name."""
    i = lo
    while (m := _HEADER_LINE_RE.match(src, i, hi)) and m.end() > i:
        i = m.end()
    out: dict[str, str] = {}
    while (m := _IMPORT_STMT_RE.match(src, i, hi)) and m.end() > i:
        i = m.end()
        for part in (m.group(1) or "").split(","):
            exported, _, local = part.strip().partition(" as ")
            if exported := exported.strip():
                out[local.strip() or exported] = exported
    return out


@functools.lru_cache(maxsize=4)
def _export_index(src: str) -> dict[str, list[tuple[int, str]]]:
    """Map every exported name to `(module_start, local_name)` pairs."""
    out: dict[str, list[tuple[int, str]]] = {}
    starts = _chunk_starts(src)
    ends = (*starts[1:], len(src))
    for lo, hi in zip(starts, ends, strict=True):
        m = _EXPORT_TAIL_RE.search(src[max(lo, hi - _EXPORT_TAIL_LOOKBACK) : hi])
        if not m:
            continue
        for part in m.group(1).split(","):
            local, _, exported = part.strip().partition(" as ")
            if local := local.strip():
                out.setdefault(exported.strip() or local, []).append((lo, local))
    return out


def _function_block(src: str, braces: BraceMap, pos: int) -> tuple[int, int] | None:
    block = braces.enclosing(max(pos - 1, 0))
    while block is not None:
        j = block[0] - 1
        while j >= 0 and src[j] in " \t\r\n":
            j -= 1
        if src.startswith("=>", j - 1):
            return block
        if j >= 0 and src[j] == ")":
            try:
                k = _head_open(src, braces, j)
            except ValueError:
                return block
            if not _CONTROL_HEAD_RE.search(src, max(0, k - _HEAD_LOOKBACK), k):
                return block
        block = braces.enclosing(block[0] - 1) if block[0] > 0 else None
    return None


def _statement_start(src: str, pos: int) -> int | None:
    lo = max(0, pos - _STATEMENT_LOOKBACK)
    text = _mask_strings(src[lo:pos])
    depth, k = 0, len(text) - 1
    while k >= 0:
        ch = text[k]
        if ch in ")]}":
            depth += 1
        elif ch in "([{":
            if depth == 0:
                break
            depth -= 1
        elif ch == ";" and depth == 0:
            break
        k -= 1
    if k < 0 and lo > 0:
        return None
    return lo + k + 1


def _statement_keyword(src: str, pos: int) -> str | None:
    start = _statement_start(src, pos)
    m = None if start is None else _KEYWORD_START_RE.match(src, start)
    return m.group(1) if m else None


def _for_scope(src: str, braces: BraceMap, pos: int) -> tuple[int, int] | None:
    start = _statement_start(src, pos)
    if not start or src[start - 1] != "(":
        return None
    if not _FOR_PREFIX_RE.search(src[max(0, start - _HEAD_LOOKBACK) : start - 1]):
        return None
    if _statement_keyword(src, pos) not in ("let", "const"):
        return None
    body = _skip_ws(src, _match_close(src, braces, start - 1, len(src)), len(src))
    end = braces.pairs.get(body) if body < len(src) and src[body] == "{" else None
    if end is None:
        raise ValueError("unbraced loop body")
    return start - 1, end


def _is_var(src: str, pos: int) -> bool:
    return _statement_keyword(src, pos) == "var"


def _declares(src: str, pos: int) -> bool:
    head = src[max(0, pos - _DECL_HEAD_LOOKBACK) : pos]
    if _DECL_KEYWORD_HEAD_RE.search(head):
        return True
    return (
        bool(_COMMA_HEAD_RE.search(head)) and _statement_keyword(src, pos) is not None
    )


def _name_re(ident: str) -> re.Pattern[str]:
    return re.compile(r"(?<![\w$.])" + re.escape(ident) + r"(?![\w$])")


def _visible(braces: BraceMap, pos: int, at: int, src: str | None = None) -> bool:
    if src is not None and (loop := _for_scope(src, braces, pos)) is not None:
        return loop[0] < at <= loop[1]
    block = braces.enclosing(pos)
    if block is None or block[0] < at <= block[1]:
        return True
    if src is None or not _is_var(src, pos):
        return False
    scope = _function_block(src, braces, pos)
    return scope is not None and scope[0] < at <= scope[1]


def _redeclared_later(src: str, braces: BraceMap, ident: str, at: int) -> bool:
    reader = _function_block(src, braces, at)
    if reader is None:
        return False
    for m in _name_re(ident).finditer(_mask_strings(src[at : reader[1]])):
        pos = at + m.start()
        if not _declares(src, pos):
            continue
        if _is_var(src, pos):
            if _function_block(src, braces, pos) == reader:
                return True
        elif _visible(braces, pos, at):
            return True
    return False


def _unset_between(src: str, braces: BraceMap, ident: str, lo: int, at: int) -> bool:
    for m in _name_re(ident).finditer(_mask_strings(src[lo:at]), 1):
        pos = lo + m.start()
        if _CATCH_OPEN_RE.search(src[max(0, pos - _CATCH_HEAD_LOOKBACK) : pos]):
            if _visible(braces, pos, at):
                return True
        elif (
            _declares(src, pos)
            and not _ASSIGN_AHEAD_RE.match(src[m.end() + lo : m.end() + lo + 8])
            and _visible(braces, pos, at, src)
        ):
            return True
    return False


def _function_pattern(ident: str) -> re.Pattern[str]:
    return re.compile(r"function\s+" + re.escape(ident) + r"\s*\(([^()]*)\)\s*\{")


def _allow_later(_match: re.Match[str]) -> bool:
    return True


@dataclass(frozen=True)
class _DeclQuery:
    ident: str
    at: int
    pattern_for: Callable[[str], re.Pattern[str]]
    later_ok: Callable[[re.Match[str]], bool] = _allow_later


def _collect_parsed_sites(
    src: str,
    found: dict[str, Any],
    ident: str,
    pattern_for: Callable[[str], re.Pattern[str]],
) -> list[tuple[re.Match[str], bool]]:
    pattern = pattern_for(ident)
    out: list[tuple[re.Match[str], bool]] = []
    if pattern_for is _function_pattern:
        for kind, name_at, node_at, top in found["defs"]:
            if kind == "FunctionName":
                m = pattern.match(src, src.rfind("function", node_at, name_at))
                if m:
                    out.append((m, top))
        return out
    for write_pos, top in found["writes"]:
        if m := pattern.match(src, write_pos):
            out.append((m, top))
    return out


def _parsed_candidates(
    src: str, ident: str, at: int, pattern_for: Callable[[str], re.Pattern[str]]
) -> tuple[list[tuple[re.Match[str], bool]], bool] | None:
    reader = active_parser()
    if reader is None:
        raise RuntimeError("parser reader is not active")
    found = reader.binding(src, *_chunk_span(src, at), ident, at)
    imported = False
    if found is not None and found["kind"] == "import":
        homes = _export_index(src).get(found["imported"], [])
        if len(homes) != 1:
            return None
        home, ident = homes[0]
        found = reader.binding(src, *_chunk_span(src, home), ident, None)
        imported = True
    if found is None:
        return None
    return _collect_parsed_sites(src, found, ident, pattern_for), imported


def _parsed_declaration(
    src: str, braces: BraceMap, query: _DeclQuery
) -> re.Match[str] | None:
    resolved = _parsed_candidates(src, query.ident, query.at, query.pattern_for)
    if resolved is None:
        return None
    sites, imported = resolved
    if imported:
        top = [m for m, is_top in sites if is_top]
        return top[0] if len(top) == 1 else None
    if query.pattern_for is _function_pattern:
        return sites[-1][0] if sites else None
    visible = [m for m, _ in sites if _visible(braces, m.start(), query.at, src)]
    before = [m for m in visible if m.start() < query.at]
    if before:
        return before[-1]
    after = next((m for m in visible if m.start() >= query.at), None)
    return after if after is not None and query.later_ok(after) else None


def _resolve_imported_declaration(
    src: str,
    braces: BraceMap,
    exported: str,
    pattern_for: Callable[[str], re.Pattern[str]],
) -> re.Match[str] | None:
    homes = _export_index(src).get(exported, [])
    if len(homes) != 1:
        return None
    home, local = homes[0]
    top = [
        m
        for m in pattern_for(local).finditer(src, home, _chunk_span(src, home)[1])
        if braces.enclosing(m.start()) is None
    ]
    return top[0] if len(top) == 1 else None


def _resolve_function_declaration(
    src: str,
    braces: BraceMap,
    pattern: re.Pattern[str],
    span: tuple[int, int],
    at: int,
) -> re.Match[str] | None:
    lo, hi = span
    visible = [
        m for m in pattern.finditer(src, lo, hi) if _visible(braces, m.start(), at)
    ]
    if not visible:
        return None

    def rank(m: re.Match[str]) -> tuple[int, int]:
        block = braces.enclosing(m.start())
        return (block[0] if block else -1, -abs(m.start() - at))

    return max(visible, key=rank)


def _shadowed_by_later_local(
    src: str,
    braces: BraceMap,
    pattern: re.Pattern[str],
    found: re.Match[str],
    span_after: tuple[int, int],
) -> bool:
    at, hi = span_after
    outer = braces.enclosing(found.start())
    outer_open = outer[0] if outer else -1
    reader = _function_block(src, braces, at)
    for m in pattern.finditer(src, at, hi):
        block = braces.enclosing(m.start())
        in_inner_block = block is not None and block[0] > outer_open
        hoisted_var = (
            reader is not None
            and reader[0] < m.start() < reader[1]
            and _is_var(src, m.start())
        )
        reaches_reader = _visible(braces, m.start(), at, src) or hoisted_var
        is_decl_head = bool(
            _DECL_OR_COMMA_HEAD_RE.search(
                src[max(0, m.start() - _DECL_HEAD_LOOKBACK) : m.start()]
            )
        )
        if in_inner_block and reaches_reader and is_decl_head:
            return True
    return False


def _find_chunk_declaration(
    src: str,
    braces: BraceMap,
    pattern: re.Pattern[str],
    span: tuple[int, int],
    query: _DeclQuery,
) -> re.Match[str] | None:
    lo, hi = span
    found = None
    for m in pattern.finditer(src, lo, query.at):
        if _visible(braces, m.start(), query.at, src):
            found = m
    if found is not None:
        if _shadowed_by_later_local(src, braces, pattern, found, (query.at, hi)):
            return None
        return found
    after = next(
        (
            m
            for m in pattern.finditer(src, query.at, hi)
            if _visible(braces, m.start(), query.at, src)
        ),
        None,
    )
    return after if after is not None and query.later_ok(after) else None


def _declaration(src: str, braces: BraceMap, query: _DeclQuery) -> re.Match[str] | None:
    if active_parser() is not None:
        return _parsed_declaration(src, braces, query)
    if len(_chunk_starts(src)) == 1:
        found = None
        for m in query.pattern_for(query.ident).finditer(src, 0, query.at):
            if _visible(braces, m.start(), query.at, src):
                found = m
        return found
    lo, hi = _chunk_span(src, query.at)
    exported = _chunk_imports(src, lo, hi).get(query.ident)
    has_local_shadow = exported is not None and any(
        braces.enclosing(m.start()) is not None
        and _visible(braces, m.start(), query.at, src)
        for m in query.pattern_for(query.ident).finditer(src, lo, hi)
    )
    if exported is not None and not has_local_shadow:
        return _resolve_imported_declaration(src, braces, exported, query.pattern_for)
    pattern = query.pattern_for(query.ident)
    if query.pattern_for is _function_pattern:
        return _resolve_function_declaration(src, braces, pattern, (lo, hi), query.at)
    return _find_chunk_declaration(src, braces, pattern, (lo, hi), query)


def _binding_pattern(ident: str) -> re.Pattern[str]:
    name = re.escape(ident)
    return re.compile(name + r"(?<![\w$.]" + name + r")\s*=(?![=>])\s*")


def _short_ident_binding(
    src: str, braces: BraceMap, ident: str, at: int, window: int
) -> re.Match[str] | None:
    lo = max(_chunk_span(src, at)[0], at - window)
    if active_parser() is not None:
        resolved = _parsed_candidates(src, ident, at, _binding_pattern)
        sites = [m for m, _ in resolved[0]] if resolved and not resolved[1] else []
    else:
        sites = list(_binding_pattern(ident).finditer(src, lo, at))
    found = None
    for m in sites:
        if lo <= m.start() < at and _visible(braces, m.start(), at, src):
            found = m
    return found


def _binding_value(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    *,
    deferred: bool = False,
) -> int | None:
    return _binding_value_window(
        src,
        braces,
        ident,
        at,
        (deferred, SHORT_VALUE_LOCALITY_BYTES),
    )


def _binding_value_window(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    opts: tuple[bool, int],
) -> int | None:
    deferred, window = opts
    if len(ident) == 1:
        found = _short_ident_binding(src, braces, ident, at, window)
    else:
        found = _declaration(
            src,
            braces,
            _DeclQuery(
                ident=ident,
                at=at,
                pattern_for=_binding_pattern,
                later_ok=lambda later: (
                    deferred and braces.enclosing(later.start()) is None
                ),
            ),
        )
    if found is None:
        return None
    if active_parser() is not None:
        return found.end()
    home = _chunk_span(src, at)[0]
    lo = found.start() if home <= found.start() < at else home
    if _redeclared_later(src, braces, ident, at) or _unset_between(
        src, braces, ident, lo, at
    ):
        return None
    return found.end()


def _function_body(
    src: str, braces: BraceMap, ident: str, at: int
) -> tuple[int, Scope, str] | None:
    lo, hi = _chunk_span(src, at)
    pattern = _function_pattern(ident)
    head = re.compile(r"function\s+" + re.escape(ident) + r"\s*\(")
    if len(head.findall(src, lo, hi)) != len(pattern.findall(src, lo, hi)):
        return None
    single_module = len(_chunk_starts(src)) == 1
    if len(ident) == 1:
        if single_module:
            return None
        top = [
            m
            for m in pattern.finditer(src, lo, hi)
            if braces.enclosing(m.start()) is None
        ]
        if len(top) != 1:
            return None
        found: re.Match[str] | None = top[0]
    else:
        found = _declaration(
            src, braces, _DeclQuery(ident=ident, at=at, pattern_for=_function_pattern)
        )
        if found is None and single_module:
            found = pattern.search(src, at)
        if found is None:
            return None
    return found.end() - 1, _param_names(found.group(1)), found.group(1)
