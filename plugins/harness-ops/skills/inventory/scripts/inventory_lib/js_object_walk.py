"""JavaScript object-spread merging, array splitting, and frontmatter parsing."""

from __future__ import annotations

import re
from collections.abc import Mapping
from dataclasses import dataclass
from types import MappingProxyType
from typing import Any

from inventory_lib.brace_map import BraceMap
from inventory_lib.constants import SHORT_IDENT_LOCALITY_BYTES
from inventory_lib.field_resolver import resolve_field
from inventory_lib.js_eval_types import _object_fields
from inventory_lib.js_literals import (
    _IDENT,
    _QUOTES,
    _STR,
    _match_close,
    _read_literal,
    _unescape,
)
from inventory_lib.js_scope import _binding_value_window, _function_body
from inventory_lib.skill_registrations import _CONST_VALUE_RE

_PLAIN_PART_RE = re.compile(r"(?:(?:get|set|async)\s+)?" + _IDENT + r"\s*[:(]")
_OBJECT_FREEZE_RE = re.compile(r"Object\.freeze\(\s*")
_OBJ_ALIAS_RE = re.compile(_IDENT + r"(?=\s*[;,)}\n])")
_SPREAD_IDENT_RE = re.compile(r"\.\.\.(" + _IDENT + r")")
_COND_SPREAD_RE = re.compile(r"&&\s*\{")
_COND_EXPR_RE = re.compile(r"[^|?,{}]+")
_FIELD_IDENT_RE = re.compile(_IDENT + r"(?=\s*[,}])")
_FIELD_MEMBER_RE = re.compile("(" + _IDENT + r")\.(" + _IDENT + r")(?=\s*[,}])")
_FN_RETURN_STR_RE = re.compile(r"\{\s*return\s*" + _STR + r"\s*;?\s*\}")
_ARROW_OR_STR_RE = re.compile(r"(?:\(\)\s*=>\s*)?" + _STR + r"(?=\s*[;,)}\n])")
_BOOL_CALL_RE = re.compile(r"(" + _IDENT + r")(\(\))?")
_FRONTMATTER_RE = re.compile(r"---\n(.*?)\n---", re.DOTALL)
_FRONTMATTER_KV_RE = re.compile(r"([A-Za-z][\w-]*):\s*(.*)$")
_BLOCK_SCALAR_RE = re.compile(r"[|>][+-]?")
_OBJECT_VALUE_HOPS = 4
_FREEZE_LOOKAHEAD = 32
_IDENT_LOOKAHEAD = 64
_MEMBER_LOOKAHEAD = 128
_STR_LOOKAHEAD = 256
_BOOL_LOOKAHEAD = 16


@dataclass(frozen=True)
class _MergeOptions:
    deferred: bool
    bound: Mapping[str, int] = MappingProxyType({})
    depth: int = 3
    conditional: bool = False


def _skip_nested(src: str, braces: BraceMap, i: int, hi: int) -> int | None:
    ch = src[i]
    if ch in _QUOTES:
        return _read_literal(src, i, hi)[1]
    if ch == "{":
        close = braces.pairs.get(i)
        if close is None:
            raise ValueError("unmatched brace")
        return close + 1
    if ch in "([":
        return _match_close(src, braces, i, hi)
    return None


def _split_top(src: str, braces: BraceMap, lo: int, hi: int) -> list[tuple[int, int]]:
    parts: list[tuple[int, int]] = []
    start, i = lo, lo
    while i < hi:
        if (nxt := _skip_nested(src, braces, i, hi)) is not None:
            i = nxt
        elif src[i] == ",":
            parts.append((start, i))
            start, i = i + 1, i + 1
        else:
            i += 1
    parts.append((start, hi))
    return [(a, b) for a, b in parts if src[a:b].strip()]


def _statement_end(src: str, braces: BraceMap, i: int, hi: int) -> int:
    while i < hi:
        if (nxt := _skip_nested(src, braces, i, hi)) is not None:
            i = nxt
        elif src[i] == ";":
            return i
        else:
            i += 1
    return hi


def _expr_end(src: str, braces: BraceMap, i: int) -> int:
    n = len(src)
    while i < n:
        if (nxt := _skip_nested(src, braces, i, n)) is not None:
            i = nxt
        elif src[i] in ",;)]}":
            return i
        else:
            i += 1
    return n


def _strip_span(src: str, a: int, b: int) -> tuple[int, int]:
    while a < b and src[a] in " \t\r\n":
        a += 1
    while b > a and src[b - 1] in " \t\r\n":
        b -= 1
    return a, b


def _local_binding(
    src: str, braces: BraceMap, ident: str, at: int, *, deferred: bool = False
) -> int | None:
    try:
        return _binding_value_window(
            src, braces, ident, at, (deferred, SHORT_IDENT_LOCALITY_BYTES)
        )
    except (ValueError, IndexError, RecursionError):
        return None


def _object_value(
    src: str, braces: BraceMap, ident: str, at: int, *, deferred: bool
) -> int | None:
    for _ in range(_OBJECT_VALUE_HOPS):
        v = _local_binding(src, braces, ident, at, deferred=deferred)
        if v is None:
            return None
        frozen = _OBJECT_FREEZE_RE.match(src[v : v + _FREEZE_LOOKAHEAD])
        if frozen:
            v += frozen.end()
        if src.startswith("{", v):
            return v if v in braces.pairs else None
        alias = _OBJ_ALIAS_RE.match(src[v : v + _IDENT_LOOKAHEAD])
        if not alias or frozen:
            return None
        ident, at = alias.group(0), v
    return None


def _object_keys(src: str, braces: BraceMap, open_i: int) -> tuple[list[str], bool]:
    keys = sorted(_object_fields(src, braces, open_i, methods=True))
    close = braces.pairs.get(open_i)
    if close is None:
        return keys, False
    try:
        parts = _split_top(src, braces, open_i + 1, close)
    except (ValueError, IndexError):
        return keys, False
    for a, b in parts:
        a, b = _strip_span(src, a, b)
        if src.startswith("...", a) or not _PLAIN_PART_RE.match(src, a, b):
            return keys, False
    return keys, True


def _conditional_spread(src: str, braces: BraceMap, a: int, b: int) -> int | None:
    if not src.startswith("...", a) or src[b - 1] != "}":
        return None
    for m in _COND_SPREAD_RE.finditer(src[a:b]):
        open_pos = a + m.end() - 1
        if braces.pairs.get(open_pos) == b - 1:
            cond = src[a + 3 : a + m.start()]
            return open_pos if _COND_EXPR_RE.fullmatch(cond) else None
    return None


def _merge_part_entries(
    src: str,
    braces: BraceMap,
    part: tuple[int, int],
    opts: _MergeOptions,
) -> tuple[dict[str, tuple[int, str, int]] | None, bool]:
    a, b = _strip_span(src, part[0], part[1])
    lit = _conditional_spread(src, braces, a, b) if opts.conditional else None
    if lit is not None:
        inner, ok = _merged_fields(
            src,
            braces,
            lit,
            _MergeOptions(deferred=opts.deferred, depth=opts.depth - 1),
        )
        return {k: (v[0], "conditional", v[2]) for k, v in inner.items()}, ok
    spread_match = _SPREAD_IDENT_RE.fullmatch(src[a:b])
    if not spread_match:
        is_plain = not src.startswith("...", a) and bool(
            _PLAIN_PART_RE.match(src, a, b)
        )
        return None, is_plain
    target = opts.bound.get(spread_match.group(1))
    if target is None and opts.depth > 0:
        target = _object_value(
            src, braces, spread_match.group(1), a, deferred=opts.deferred
        )
    if target is None:
        return None, False
    return _merged_fields(
        src, braces, target, _MergeOptions(deferred=opts.deferred, depth=opts.depth - 1)
    )


def _merged_fields(
    src: str,
    braces: BraceMap,
    open_i: int,
    opts: _MergeOptions,
) -> tuple[dict[str, tuple[int, str, int]], bool]:
    close = braces.pairs.get(open_i)
    if close is None:
        return {}, False
    complete = True
    last_unresolved = -1
    entries: list[tuple[int, dict[str, tuple[int, str, int]]]] = [
        (pos, {key: (open_i, form, pos)})
        for key, (form, pos) in _object_fields(
            src, braces, open_i, methods=True
        ).items()
    ]
    for a, b in _split_top(src, braces, open_i + 1, close):
        stripped_a, stripped_b = _strip_span(src, a, b)
        inner, ok = _merge_part_entries(src, braces, (stripped_a, stripped_b), opts)
        if not ok:
            complete, last_unresolved = False, stripped_a
        if inner is not None:
            entries.append((stripped_a, inner))
    merged: dict[str, tuple[int, str, int]] = {}
    for _, fields in sorted(entries, key=lambda e: e[0]):
        merged.update(fields)
    if last_unresolved >= 0:
        keep = {k for at, fields in entries if at >= last_unresolved for k in fields}
        merged = {k: v for k, v in merged.items() if k in keep}
    return merged, complete


def _merged_string(
    src: str, braces: BraceMap, fields: dict[str, tuple[int, str, int]], key: str
) -> dict[str, Any] | None:
    entry = fields.get(key)
    if entry is None:
        return None
    if entry[1] == "conditional":
        return {"value": None, "source": "unresolved"}
    resolved = resolve_field(src, braces, entry[0], key, methods=entry[1] == "method")
    if resolved and resolved["source"] != "unresolved":
        return resolved
    ident = _FIELD_IDENT_RE.match(src[entry[2] : entry[2] + _IDENT_LOOKAHEAD])
    if entry[1] == "value" and ident:
        v = _local_binding(src, braces, ident.group(0), entry[2])
        m = _CONST_VALUE_RE.match(src, v) if v is not None else None
        if m:
            return {"value": _unescape(m.group(1)), "source": "constant"}
    member = _FIELD_MEMBER_RE.match(src[entry[2] : entry[2] + _MEMBER_LOOKAHEAD])
    if entry[1] == "value" and member:
        obj = _object_value(src, braces, member.group(1), entry[2], deferred=True)
        inner = (
            _object_fields(src, braces, obj).get(member.group(2))
            if obj is not None
            else None
        )
        m = (
            _CONST_VALUE_RE.match(src, inner[1])
            if inner and inner[0] == "value"
            else None
        )
        if m:
            return {"value": _unescape(m.group(1)), "source": "constant"}
    return resolved


def _merged_flag(
    src: str, fields: dict[str, tuple[int, str, int]], key: str
) -> bool | None:
    entry = fields.get(key)
    if entry is None:
        return None
    if entry[1] == "value" and src.startswith(("!0", "!1"), entry[2]):
        return src.startswith("!0", entry[2])
    return None


def _string_of(src: str, braces: BraceMap, ident: str, at: int) -> str | None:
    v = _local_binding(src, braces, ident, at, deferred=True)
    if v is None:
        fn = _function_body(src, braces, ident, at)
        m = _FN_RETURN_STR_RE.match(src[fn[0] : fn[0] + _STR_LOOKAHEAD]) if fn else None
        return _unescape(m.group(1)) if m else None
    m = _ARROW_OR_STR_RE.match(src[v : v + _STR_LOOKAHEAD])
    return _unescape(m.group(1)) if m else None


def _bool_of(src: str, braces: BraceMap, text: str, at: int) -> bool | None:
    text = text.strip()
    if text in ("!0", "!1"):
        return text == "!0"
    ident = _BOOL_CALL_RE.fullmatch(text)
    if not ident:
        return None
    v = _local_binding(src, braces, ident.group(1), at, deferred=True)
    arrow = r"\(\)\s*=>\s*" if ident.group(2) else ""
    m = (
        re.match(arrow + r"!([01])(?=\s*[;,)}\n])", src[v : v + _BOOL_LOOKAHEAD])
        if v is not None
        else None
    )
    return m.group(1) == "0" if m else None


def _array_elements(
    src: str, braces: BraceMap, pos: int, *, deferred: bool
) -> list[tuple[int, int]] | None:
    if not src.startswith("[", pos):
        m = _FIELD_IDENT_RE.match(src[pos : pos + _IDENT_LOOKAHEAD])
        if not m:
            return None
        v = _local_binding(src, braces, m.group(0), pos, deferred=deferred)
        if v is None or not src.startswith("[", v):
            return None
        pos = v
    close = _match_close(src, braces, pos, len(src)) - 1
    return [_strip_span(src, a, b) for a, b in _split_top(src, braces, pos + 1, close)]


def _read_block_scalar(lines: list[str], i: int, indicator: str) -> tuple[str, int]:
    block: list[str] = []
    while i < len(lines) and (lines[i].startswith((" ", "\t")) or not lines[i].strip()):
        block.append(lines[i].strip())
        i += 1
    text = (
        "\n".join(block).strip()
        if indicator.startswith("|")
        else " ".join(b for b in block if b)
    )
    return text, i


def _frontmatter(text: str) -> dict[str, str]:
    match = _FRONTMATTER_RE.match(text)
    lines = (match.group(1) if match else "").splitlines()
    out: dict[str, str] = {}
    i = 0
    while i < len(lines):
        kv = _FRONTMATTER_KV_RE.match(lines[i])
        i += 1
        if not kv:
            continue
        value = kv.group(2).strip()
        if _BLOCK_SCALAR_RE.fullmatch(value):
            scalar, i = _read_block_scalar(lines, i, value)
            if scalar:
                out[kv.group(1)] = scalar
        elif value and not value.startswith(("{", "[", "&", "*", "!")):
            more: list[str] = []
            while (
                i < len(lines) and lines[i].startswith((" ", "\t")) and lines[i].strip()
            ):
                more.append(lines[i].strip())
                i += 1
            if more and value.startswith(("'", '"')):
                continue
            out[kv.group(1)] = " ".join([value, *more]).strip("\"'")
    return out
