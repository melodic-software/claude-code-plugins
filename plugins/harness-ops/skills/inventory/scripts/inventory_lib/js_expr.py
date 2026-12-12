"""JavaScript expression scanning, string/template evaluation, and array joins."""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any

from inventory_lib.brace_map import _ID_CHARS
from inventory_lib.js_eval_types import (
    _add_static,
    _Alternatives,
    _combine,
    _EvalCtx,
    _read_chain,
    _Values,
)
from inventory_lib.js_literals import (
    _ELLIPSIS,
    _ID_START,
    _NON_STRING_WORDS,
    _NONSTRING,
    _NUMBER_RE,
    _QUOTES,
    NO_SCOPE,
    Scope,
    _catch_params,
    _for_head_names,
    _for_params,
    _ident_end,
    _literal_nullish,
    _literal_truthy,
    _match_close,
    _opens_function,
    _param_names,
    _read_literal,
    _skip_ws,
)
from inventory_lib.js_strings import _array_join, _read_string

_BLOCK_CONTINUATION_RE = re.compile(r"\s*(?:else|catch|finally)(?![\w$])")
_CONTINUATION_LOOKAHEAD = 17
_UNARY_WORD_OPS = frozenset({"void", "typeof", "new", "await"})


@dataclass
class _ScanState:
    active: bool
    at_value: bool
    depth: int = 0
    prev: str = ""
    prev_word: str = ""
    loop: Scope = NO_SCOPE


@dataclass
class _OperandParts:
    parts: list[Any]
    computed: bool
    quoted: bool
    end: int


def _starts_operand(src: str, i: int, n: int) -> bool:
    ch = src[i]
    return (
        ch in _QUOTES
        or ch in _ID_START
        or ch in "([!"
        or _NUMBER_RE.match(src, i, n) is not None
    )


def _scan_nested_block(
    ctx: _EvalCtx, i: int, acc: _Values, state: _ScanState, *, block: bool
) -> int:
    src, braces = ctx.src, ctx.braces
    close = braces.pairs.get(i)
    if close is None:
        raise ValueError("unmatched brace")
    enters_control_block = (
        block
        and state.depth == 0
        and (state.prev == ")" or state.prev_word in ("else", "try", "finally"))
        and not _opens_function(src, braces, i)
    )
    if enters_control_block:
        nested_shadow: Scope = {
            **ctx.shadow,
            **state.loop,
            **_catch_params(src, braces, i),
            **_for_params(src, braces, i),
        }
        _scan(
            ctx.derive(shadow=nested_shadow),
            (i + 1, close),
            acc,
            block=True,
        )
        continues_clause = bool(
            _BLOCK_CONTINUATION_RE.match(
                src[close + 1 : close + _CONTINUATION_LOOKAHEAD]
            )
        )
        if not continues_clause:
            state.loop = NO_SCOPE
    state.at_value = False
    state.prev = "}"
    state.prev_word = ""
    return close + 1


def _scan_fallback_or_ternary(src: str, i: int, n: int, state: _ScanState) -> int:
    if src.startswith(("??", "||"), i):
        i = _skip_ws(src, i + 2, n)
        after = _skip_ws(src, i + 2, n)
        is_empty_fallback = src[i : i + 2] in ('""', "''", "``") and (
            after >= n or src[after] in ",;})]:"
        )
        state.at_value = state.active and not is_empty_fallback
        state.prev = "?"
        return i
    if src.startswith("?.", i):
        state.at_value = False
        state.prev = "?"
        return i + 2
    state.at_value = state.active
    state.prev = src[i]
    return i + 1


def _step_close_delim(
    ctx: _EvalCtx, i: int, n: int, state: _ScanState, *, block: bool
) -> bool:
    if state.depth == 0:
        return True
    state.depth -= 1
    if state.depth == 0 and ctx.src[i] == ")" and block:
        nxt = _skip_ws(ctx.src, i + 1, n)
        if not ctx.src.startswith("{", nxt):
            state.loop = {**state.loop, **_for_head_names(ctx.src, ctx.braces, i)}
    return False


def _step_scan_word(src: str, i: int, state: _ScanState, *, block: bool) -> int:
    j = _ident_end(src, i)
    word = src[i:j]
    if block and state.depth == 0 and word == "return":
        state.active = state.at_value = True
    else:
        state.at_value = False
    state.prev = "x"
    state.prev_word = word
    return j


def _step_scan_delim(
    ctx: _EvalCtx, i: int, n: int, state: _ScanState, *, block: bool
) -> tuple[int, bool]:
    src = ctx.src
    ch = src[i]
    if ch in "([":
        state.depth += 1
    elif ch in ")]":
        if _step_close_delim(ctx, i, n, state, block=block):
            return i, True
    elif state.depth == 0 and ch in ",;":
        state.loop = NO_SCOPE
        if not block:
            return i, True
        if ch == ";":
            state.active = False
    elif state.depth == 0 and (ch == "?" or src.startswith("||", i)):
        return _scan_fallback_or_ternary(src, i, n, state), False
    elif state.depth == 0 and ch == ":":
        state.at_value = state.active
        state.prev = ch
        return i + 1, False
    elif ch in _ID_START:
        return _step_scan_word(src, i, state, block=block), False
    state.at_value = False
    state.prev = ch
    state.prev_word = ""
    return i + 1, False


def _scan(ctx: _EvalCtx, span: tuple[int, int], acc: _Values, *, block: bool) -> int:
    src = ctx.src
    i, end = span
    n = min(end, len(src))
    state = _ScanState(active=not block, at_value=not block)
    while i < n:
        ch = src[i]
        if ch in " \t\r\n":
            i += 1
            continue
        if (
            state.active
            and state.at_value
            and state.depth == 0
            and _starts_operand(src, i, n)
        ):
            merged_shadow: Scope = {**ctx.shadow, **state.loop}
            i = _operand(ctx.derive(shadow=merged_shadow), (i, n), acc)
            state.at_value = False
            state.prev = "x"
            state.prev_word = ""
            continue
        if ch in _QUOTES:
            i = _read_literal(src, i, n)[1]
            state.at_value = False
            state.prev = ch
            continue
        if ch == "{":
            i = _scan_nested_block(ctx, i, acc, state, block=block)
            continue
        if ch == "}":
            break
        i, done = _step_scan_delim(ctx, i, n, state, block=block)
        if done:
            break
    return i


def _try_paren_arrow(ctx: _EvalCtx, i: int, n: int, acc: _Values) -> int | None:
    src, braces = ctx.src, ctx.braces
    if src[i] != "(":
        return None
    close = _match_close(src, braces, i, n)
    k = _skip_ws(src, close, n)
    if not src.startswith("=>", k):
        return None
    param_text = src[i + 1 : close - 1]
    params: Scope = {**ctx.shadow, **_param_names(param_text)}
    if not param_text.strip():
        body = _skip_ws(src, k + 2, n)
        tabled = ctx.resolver.table_arrow(ctx.derive(shadow=params), body, n, acc)
        if tabled is not None:
            return tabled
    return _arrow_body(ctx.derive(shadow=params), (k + 2, n), acc)


def _read_ident_part(
    ctx: _EvalCtx, i: int, n: int, acc: _Values
) -> tuple[Any, int, bool, int | None]:
    src = ctx.src
    j = _ident_end(src, i)
    word = src[i:j]
    k = _skip_ws(src, j, n)
    if word == "async" and k < n and (src[k] == "(" or src[k] in _ID_START):
        return None, i, False, _operand(ctx, (k, n), acc)
    if src.startswith("=>", k):
        arrow_ctx = ctx.derive(shadow={**ctx.shadow, word: None})
        return None, i, False, _arrow_body(arrow_ctx, (k + 2, n), acc)
    if word in _NON_STRING_WORDS:
        pos = _skip_ws(src, j, n)
        if word in _UNARY_WORD_OPS and pos < n and src[pos] in _ID_CHARS:
            pos = _ident_end(src, pos)
        return _NONSTRING, pos, False, None
    chain, end_pos = _read_chain(src, ctx.braces, i, n)
    has_call = any(step.kind == "call" for step in chain)
    resolved = ctx.resolver.resolve_chain(ctx, chain, end_pos, acc)
    return resolved, end_pos, has_call, None


def _read_single_part(
    ctx: _EvalCtx, i: int, n: int, acc: _Values
) -> tuple[Any, int, bool, bool, int | None]:
    src = ctx.src
    ch = src[i]
    if ch in _QUOTES:
        texts, end_pos, via = _read_string(ctx, (i, n), _sub_value)
        acc.via |= via
        return (texts if len(texts) > 1 else texts[0]), end_pos, False, True, None
    if ch == "(":
        close = _match_close(src, ctx.braces, i, n)
        group = _sub_value(ctx, (i + 1, close - 1), acc)
        is_partial = bool(group and group.partial)
        inner = src[i + 1 : close - 1]
        is_known_nonstring = (
            _literal_truthy(inner) is not None or _literal_nullish(inner) is not None
        )
        part: Any = _NONSTRING if group is None and is_known_nonstring else group
        return part, close, is_partial, True, None
    if ch == "[":
        joined, end_pos = _array_join(ctx, (i, n), acc, _sub_value)
        return joined, end_pos, False, True, None
    if ch in _ID_START:
        part, end_pos, has_call, early = _read_ident_part(ctx, i, n, acc)
        return part, end_pos, has_call, True, early
    if number := _NUMBER_RE.match(src, i, n):
        return _NONSTRING, number.end(), False, True, None
    if ch == "!":
        j = i
        while src.startswith("!", j):
            j += 1
        number = _NUMBER_RE.match(src, j, n)
        end_pos = number.end() if number else _ident_end(src, j)
        return _NONSTRING, end_pos, False, True, None
    return None, i, False, False, None


def _collect_concat_parts(
    ctx: _EvalCtx, i: int, n: int, acc: _Values
) -> _OperandParts | int:
    src = ctx.src
    parts: list[Any] = []
    computed = False
    quoted = True
    while True:
        i = _skip_ws(src, i, n)
        if i >= n:
            break
        quoted = quoted and src[i] in _QUOTES
        part, end_pos, part_computed, matched, early = _read_single_part(ctx, i, n, acc)
        if early is not None:
            return early
        if not matched:
            break
        parts.append(part)
        computed = computed or part_computed
        k = _skip_ws(src, end_pos, n)
        if src.startswith("+", k) and not src.startswith(("++", "+="), k):
            i = k + 1
            continue
        i = k
        break
    return _OperandParts(parts=parts, computed=computed, quoted=quoted, end=i)


def _parts_to_values(parts: list[Any], acc: _Values) -> list[str] | None:
    if len(parts) == 1:
        only = parts[0]
        if only is _NONSTRING:
            acc.unresolved += 1
            return []
        if isinstance(only, list):
            return only
        return [only] if isinstance(only, str) else None
    if len(parts) > 1 and any(isinstance(p, (str, list)) and p for p in parts):
        choices = [
            [p]
            if isinstance(p, str)
            else (p if isinstance(p, list) and p else [_ELLIPSIS])
            for p in parts
        ]
        return _combine(choices)
    return []


def _handle_fallback_operator(
    ctx: _EvalCtx,
    span: tuple[int, int],
    collected: _OperandParts,
    values: list[str] | None,
    acc: _Values,
) -> tuple[int, list[str] | None, bool]:
    src = ctx.src
    start, n = span
    i = collected.end
    literal = src[start:i].strip() if collected.parts == [_NONSTRING] else None
    is_or_op = src.startswith("||", i)
    kept_non_fallback = (
        not is_or_op and collected.quoted and bool(collected.parts)
    ) or (
        bool(literal)
        and (
            _literal_truthy(literal) is True
            if is_or_op
            else _literal_nullish(literal) is False
        )
    )
    if kept_non_fallback:
        values = values if collected.quoted else []
    elif (
        collected.computed
        or not values
        or _ELLIPSIS in values
        or (is_or_op and not all(values))
    ):
        for v in values or []:
            if v:
                _add_static(acc, v)
        return i, None, True
    while src.startswith(("||", "??"), i):
        i = _operand(ctx, (_skip_ws(src, i + 2, n), n), _Values())
        i = _skip_ws(src, i, n)
    return i, values, False


def _operand(ctx: _EvalCtx, span: tuple[int, int], acc: _Values) -> int:
    src = ctx.src
    start, n = span
    arrow_end = _try_paren_arrow(ctx, start, n, acc)
    if arrow_end is not None:
        return arrow_end
    collected = _collect_concat_parts(ctx, start, n, acc)
    if isinstance(collected, int):
        return collected
    i = collected.end
    tail = src[i] if i < n else ""
    if tail == "?" and not src.startswith(("??", "?."), i):
        return i
    is_fallback = src.startswith(("||", "??"), i)
    if tail and tail not in ":,;})]" and not is_fallback:
        return i
    values = _parts_to_values(collected.parts, acc)
    if is_fallback:
        i, values, returned_early = _handle_fallback_operator(
            ctx, (start, n), collected, values, acc
        )
        if returned_early:
            return i
    if values is None:
        acc.unresolved += 1
    for v in values or []:
        _add_static(acc, v)
    return i


def _sub_value(
    ctx: _EvalCtx, span: tuple[int, int], acc: _Values
) -> _Alternatives | None:
    start, end = span
    sub = _Values()
    stop = _scan(ctx, (start, end), sub, block=False)
    if not sub.variants or _skip_ws(ctx.src, stop, end) < end:
        return None
    acc.via |= sub.via
    out = _Alternatives(sub.variants)
    out.partial = sub.unresolved > 0
    return out


def _arrow_body(ctx: _EvalCtx, span: tuple[int, int], acc: _Values) -> int:
    src, braces = ctx.src, ctx.braces
    k, n = span
    acc.via.add("arrow")
    deferred_ctx = ctx.derive(deferred=True)
    k = _skip_ws(src, k, n)
    if src.startswith("{", k):
        close = braces.pairs.get(k)
        if close is None:
            raise ValueError("unmatched brace")
        _scan(deferred_ctx, (k + 1, close), acc, block=True)
        return close + 1
    return _scan(deferred_ctx, (k, n), acc, block=False)
