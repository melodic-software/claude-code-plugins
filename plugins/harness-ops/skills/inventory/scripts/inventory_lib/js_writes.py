"""JavaScript binding write/reassignment detection and spread-array validation."""

from __future__ import annotations

import re
from typing import Any

from inventory_lib.brace_map import BraceMap, _chunk_span
from inventory_lib.constants import SHORT_IDENT_LOCALITY_BYTES
from inventory_lib.js_flow import _flow_holds
from inventory_lib.js_literals import _IDENT, _STR, _mask_strings
from inventory_lib.js_scope import (
    _DECL_HEAD_LOOKBACK,
    _STATEMENT_LOOKBACK,
    _binding_value_window,
    _declares,
    _function_block,
    _is_var,
    _name_re,
    _statement_start,
    _visible,
)
from inventory_lib.runtime import active_parser

_VAR_HEAD_RE = re.compile(r"\bvar\s+$")
_SIMPLE_INIT_RE = r"(?:" + _STR + r"|[\w$.]+|\[(?:" + _STR + r'|[^\[\]"])*\])'
_DECL_CHAIN_RE = re.compile(
    r"(?<![\w$.])(?:var|let|const)\s+(?:"
    + _IDENT
    + r"\s*=\s*"
    + _SIMPLE_INIT_RE
    + r"\s*,\s*)*$"
)
_SPREAD_HEAD_LOOKBACK = 256


def _write_pattern(ident: str) -> re.Pattern[str]:
    name = re.escape(ident)
    return re.compile(
        r"(?<![\w$.])(?:(?:\+\+|--)\s*"
        + name
        + r"(?![\w$])|"
        + name
        + r"\s*(?:\+\+|--|(?:\*\*|<<|>>>?|&&|\|\||\?\?|[-+*/%&|^])?=(?![=>])))"
        + r"|(?<![\w$.])"
        + name
        + r"(?![\w$])[^;]*?[\]}]\s*=(?![=>])"
        + r"|for\s*\(\s*"
        + name
        + r"\s+(?:of|in)\b"
    )


def _spread_array(src: str, braces: BraceMap, ident: str, at: int) -> int | None:
    try:
        v = _binding_value_window(
            src, braces, ident, at, (False, SHORT_IDENT_LOCALITY_BYTES)
        )
    except (ValueError, IndexError, RecursionError):
        return None
    if v is None or not src.startswith("[", v):
        return None
    head_lo = max(0, v - _SPREAD_HEAD_LOOKBACK)
    head = re.search(r"(?<![\w$.])" + re.escape(ident) + r"\s*=\s*$", src[head_lo:v])
    if head is None or _written_elsewhere(src, braces, ident, head_lo + head.start()):
        return None
    return v


def _in_expression_arrow(src: str, lo: int, at: int) -> bool:
    head = _statement_start(src, at)
    start = max(lo, at - _STATEMENT_LOOKBACK) if head is None else head
    return "=>" in _mask_strings(src[start:at])


def _is_separate_declaration(
    src: str,
    braces: BraceMap,
    pos: int,
    decl_pos: int,
    home: tuple[tuple[int, int] | None, tuple[int, int] | None],
) -> bool:
    if decl_pos == pos or not _declares(src, decl_pos):
        return False
    home_fn, home_block = home
    head = src[max(0, decl_pos - _DECL_HEAD_LOOKBACK) : decl_pos]
    if _is_var(src, decl_pos) or _VAR_HEAD_RE.search(head):
        return _function_block(src, braces, decl_pos) != home_fn
    return braces.enclosing(decl_pos) != home_block


def _written_elsewhere(src: str, braces: BraceMap, ident: str, pos: int) -> bool:
    """Return True if the binding at `pos` may not hold its initializer when read."""
    if active_parser() is not None:
        return _parsed_written_elsewhere(src, ident, pos)
    is_declared = _declares(src, pos) or bool(
        _DECL_CHAIN_RE.search(src, max(0, pos - _STATEMENT_LOOKBACK), pos)
    )
    if not is_declared:
        return True
    lo, hi = _chunk_span(src, pos)
    if _in_expression_arrow(src, lo, pos):
        return True
    home = (_function_block(src, braces, pos), braces.enclosing(pos))
    name = _name_re(ident)
    for m in _write_pattern(ident).finditer(src, lo, hi):
        found = name.search(src, m.start(), m.end())
        if found is None or found.start() == pos:
            continue
        w = found.start()
        if _is_separate_declaration(src, braces, pos, w, home) or not _visible(
            braces, pos, w, src
        ):
            continue
        scope = _function_block(src, braces, w) or braces.enclosing(w)
        if scope is None or not any(
            _is_separate_declaration(src, braces, pos, d.start(), home)
            and _visible(braces, d.start(), w, src)
            for d in name.finditer(src, scope[0], scope[1])
        ):
            return True
    return False


def _parsed_written_elsewhere(src: str, ident: str, pos: int) -> bool:
    """AST-backed `_written_elsewhere` including cross-module array mutation flow."""
    reader = active_parser()
    if reader is None:
        raise RuntimeError("parser reader is not active")
    found = reader.writes(src, *_chunk_span(src, pos), ident, pos)
    if found is None or not found["declares"]:
        return True
    if any(w != pos for _, w, _ in found["writes"]):
        return True
    if not (found["mutations"] or found["reads"]):
        return False
    return not _flow_holds(src, ident, pos)


def _reassigned(src: str, ident: str, body: tuple[int, int], masked: str) -> bool:
    reader = active_parser()
    if reader is None:
        return _write_pattern(ident).search(masked) is not None
    found: Any = reader.writes(src, *_chunk_span(src, body[0]), ident, body[0])
    return found is None or any(body[0] < w < body[1] for _, w, _ in found["writes"])
