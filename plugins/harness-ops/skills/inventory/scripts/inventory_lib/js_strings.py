"""JavaScript template-string evaluation and static `[...].join(...)` folding."""

from __future__ import annotations

import re
from collections.abc import Callable

from inventory_lib.js_eval_types import _Alternatives, _combine, _EvalCtx, _Values
from inventory_lib.js_literals import (
    _ELLIPSIS,
    _QUOTES,
    _js_unescape,
    _match_close,
    _primitive_text,
    _read_literal,
    _skip_substitution,
    _skip_ws,
    _split_args,
)

_JOIN_CALL_RE = re.compile(r"\s*\.join\(\s*")

SubEvalFn = Callable[[_EvalCtx, tuple[int, int], _Values], _Alternatives | None]


def _eval_template_substitution(
    ctx: _EvalCtx,
    sub_span: tuple[int, int],
    via: set[str],
    eval_sub: SubEvalFn,
) -> list[str]:
    start, end = sub_span
    acc = _Values()
    value = (
        eval_sub(ctx.derive(hops=ctx.hops - 1), (start, end), acc)
        if ctx.hops > 1
        else None
    )
    primitive = _primitive_text(ctx.src[start:end], joined=False)
    if value is None and primitive is not None:
        return [primitive]
    if value is None:
        via.add("template")
        return [_ELLIPSIS]
    if value.partial:
        via.add("template")
    via |= acc.via
    return ([_ELLIPSIS] if value.partial else []) + list(value)


def _read_string(
    ctx: _EvalCtx,
    span: tuple[int, int],
    eval_sub: SubEvalFn,
) -> tuple[list[str], int, set[str]]:
    src = ctx.src
    i, n = span
    if src[i] != "`":
        text, end, _ = _read_literal(src, i, n)
        return [text], end, {"literal"}
    via: set[str] = set()
    parts: list[list[str]] = []
    j = seg = i + 1
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 2
            continue
        if ch == "`":
            parts.append([_js_unescape(src[seg:j])])
            return _combine(parts), j + 1, via or {"literal"}
        if ch == "$" and src.startswith("{", j + 1):
            parts.append([_js_unescape(src[seg:j])])
            end = _skip_substitution(src, j + 2, n)
            parts.append(
                _eval_template_substitution(ctx, (j + 2, end - 1), via, eval_sub)
            )
            j = seg = end
            continue
        j += 1
    raise ValueError("unterminated template")


def _join_elements(
    ctx: _EvalCtx,
    bounds: tuple[int, int, int],
    acc: _Values,
    eval_sub: SubEvalFn,
) -> list[list[str]]:
    src, braces = ctx.src, ctx.braces
    open_i, end, limit = bounds
    out: list[list[str]] = []
    starts = _split_args(src, braces, open_i + 1)
    for idx, start in enumerate(starts):
        stop = (starts[idx + 1] if idx + 1 < len(starts) else end) - 1
        while stop > start and src[stop] in " \t\r\n,":
            stop -= 1
        if src.startswith("]", start):
            continue
        if start > stop or src.startswith(",", start):
            out.append([""])
            continue
        if src.startswith("...[", start):
            inner = _match_close(src, braces, start + 3, limit)
            out.extend(
                _join_elements(ctx, (start + 3, inner - 1, limit), acc, eval_sub)
            )
            continue
        value = eval_sub(ctx, (start, stop + 1), acc)
        primitive = _primitive_text(src[start : stop + 1], joined=True)
        if value is None and primitive is not None:
            out.append([primitive])
            continue
        partial = not value or value.partial
        out.append(([_ELLIPSIS] if partial else []) + list(value or []))
        if partial:
            acc.via.add("template")
    return out


def _array_join(
    ctx: _EvalCtx,
    span: tuple[int, int],
    acc: _Values,
    eval_sub: SubEvalFn,
) -> tuple[list[str] | None, int]:
    src, braces = ctx.src, ctx.braces
    i, n = span
    close = _match_close(src, braces, i, n)
    match = _JOIN_CALL_RE.match(src, close, n)
    if not match:
        return None, close
    k = match.end()
    sep = ","
    if k < n and src[k] in _QUOTES:
        sep, k, subst = _read_literal(src, k, n)
        if subst:
            return None, close
        k = _skip_ws(src, k, n)
    if not src.startswith(")", k):
        return None, close
    acc.via.add("literal")
    return _combine(_join_elements(ctx, (i, close - 1, n), acc, eval_sub), sep), k + 1
