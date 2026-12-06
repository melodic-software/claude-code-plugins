"""Static field value resolution across bindings, calls, getters, and tables."""

from __future__ import annotations

import re
from typing import Any

from inventory_lib.brace_map import BraceMap
from inventory_lib.js_eval_types import _ChainStep, _EvalCtx, _object_fields, _Values
from inventory_lib.js_expr import _scan, _sub_value
from inventory_lib.js_literals import (
    _ELLIPSIS,
    _IDENT,
    _MAX_HOPS,
    NO_SCOPE,
    Scope,
    _mask_strings,
    _match_close,
    _params_before,
    _skip_ws,
    _split_args,
)
from inventory_lib.js_scope import _binding_value, _function_body
from inventory_lib.js_writes import _reassigned

_TABLE_NAME = r"[A-Za-z_$][A-Za-z0-9_$]*"
_TABLE_READ_RE = re.compile(
    r"(" + _TABLE_NAME + r")\(\)\.(" + _TABLE_NAME + r")(?:\(\))?\s*(?=[,;})\]]|\Z)"
)
_TABLE_LOCAL_RE = re.compile(r"\(\)\s*=>\s*(" + _TABLE_NAME + r")\[")
_TABLE_DEFAULT_RE = re.compile(r"\?\?\s*([\"'])([^\"'\\]*)\1\s*\Z")
_ALIAS_IDENT_RE = re.compile(_IDENT + r"(?=[;,)\s])")
_ALIAS_LOOKAHEAD = 64
_SOURCE_PRIORITY = ("arrow", "call", "constant", "template")


def _bound_arguments(
    ctx: _EvalCtx, params: str, open_paren: int
) -> dict[str, list[str]]:
    src, braces = ctx.src, ctx.braces
    names = [p.strip() for p in params.split(",")] if params.strip() else []
    if ctx.hops <= 0 or not all(re.fullmatch(_IDENT, p) for p in names):
        return {}
    close = _match_close(src, braces, open_paren, len(src)) - 1
    starts = _split_args(src, braces, open_paren + 1)
    arg_ctx = ctx.derive(anchor=None)
    out: dict[str, list[str]] = {}
    for k, name in enumerate(names[: len(starts)]):
        stop = (starts[k + 1] if k + 1 < len(starts) else close) - 1
        while stop >= starts[k] and src[stop] in " \t\r\n,":
            stop -= 1
        if stop < starts[k]:
            continue
        value = _sub_value(arg_ctx, (starts[k], stop + 1), _Values())
        if value:
            out[name] = ([_ELLIPSIS] if value.partial else []) + list(value)
    return out


def _resolve_single_binding(
    ctx: _EvalCtx, val_pos: int, sub: _Values, acc: _Values
) -> list[str] | None:
    is_local = ctx.braces.enclosing(val_pos) is not None
    next_ctx = ctx.derive(
        hops=ctx.hops - 1,
        anchor=None,
        shadow=ctx.shadow if is_local else NO_SCOPE,
        deferred=ctx.deferred and is_local,
    )
    _scan(next_ctx, (val_pos, len(ctx.src)), sub, block=False)
    acc.via.add("constant")
    return sub.variants or None


def _resolve_call_chain(
    ctx: _EvalCtx,
    chain: list[_ChainStep],
    fn: tuple[int, Scope, str],
    sub: _Values,
    acc: _Values,
) -> list[str] | None:
    src, braces = ctx.src, ctx.braces
    close = braces.pairs.get(fn[0])
    if close is None:
        return None
    is_nested = braces.enclosing(fn[0] - 1) is not None
    scope: dict[str, list[str] | None] = (
        {**ctx.shadow, **fn[1]} if is_nested else dict(fn[1])
    )
    if len(chain) == 2:
        body = _mask_strings(src[fn[0] : close])
        bound = _bound_arguments(
            ctx.derive(hops=ctx.hops - 1), fn[2], chain[1].open_paren
        )
        scope.update(
            {
                name: values
                for name, values in bound.items()
                if not _reassigned(src, name, (fn[0], close), body)
            }
        )
    single = len(chain) == 1
    call_ctx = ctx.derive(
        hops=ctx.hops - 1,
        anchor=None,
        shadow=scope,
        deferred=ctx.deferred or single,
    )
    _scan(call_ctx, (fn[0] + 1, close), sub, block=True)
    acc.via.add("call")
    return sub.variants or None


def _follow_object_alias(ctx: _EvalCtx, ident: str, at: int) -> tuple[int, str] | None:
    src, braces = ctx.src, ctx.braces
    target, where, hop_deferred = ident, at, ctx.deferred
    for _ in range(_MAX_HOPS):
        val_pos = _binding_value(src, braces, target, where, deferred=hop_deferred)
        if val_pos is None:
            return None
        close_v = braces.pairs.get(val_pos)
        if close_v is not None:
            return val_pos, src[val_pos : close_v + 1]
        alias = _ALIAS_IDENT_RE.match(src[val_pos : val_pos + _ALIAS_LOOKAHEAD])
        if not alias:
            return None
        hop_deferred = hop_deferred and braces.enclosing(val_pos) is not None
        target, where = alias.group(0), val_pos
    return None


def _resolve_prop_chain(
    ctx: _EvalCtx,
    chain: list[_ChainStep],
    at: int,
    sub: _Values,
    acc: _Values,
) -> list[str] | None:
    ident = chain[0].text
    if len(ident) == 1:
        return None
    obj = _follow_object_alias(ctx, ident, at)
    if obj is None:
        return None
    nested = ctx.braces.enclosing(obj[0] - 1) is not None
    found = _eval_field(
        ctx.derive(
            hops=ctx.hops - 1,
            anchor=None,
            shadow=ctx.shadow if nested else NO_SCOPE,
        ),
        obj[0],
        chain[1].text,
        sub,
    )
    if found is None:
        return None
    acc.via.add("constant")
    return sub.variants or None


class _FieldResolver:
    """Resolver implementation injected into `_EvalCtx` for chain/table lookups."""

    def resolve_chain(
        self,
        ctx: _EvalCtx,
        chain: list[_ChainStep],
        pos: int,
        acc: _Values,
    ) -> list[str] | None:
        ident = chain[0].text
        if ident in ctx.shadow:
            bound = ctx.shadow[ident]
            return bound if bound is not None and len(chain) == 1 else None
        if ctx.hops <= 0:
            return None
        at = ctx.anchor if ctx.anchor is not None else pos
        sub = _Values()
        single = len(chain) == 1
        val_pos = (
            _binding_value(ctx.src, ctx.braces, ident, at, deferred=ctx.deferred)
            if single
            else None
        )
        fn = _function_body(ctx.src, ctx.braces, ident, at) if single else None
        if fn is not None and val_pos is not None and (fn[0] > at or fn[0] < val_pos):
            fn = None
        if single and fn is None:
            if val_pos is None:
                return None
            result = _resolve_single_binding(ctx, val_pos, sub, acc)
        elif (len(chain) == 2 and chain[1].kind == "call") or fn is not None:
            resolved_fn = fn or _function_body(ctx.src, ctx.braces, ident, at)
            if resolved_fn is None:
                return None
            result = _resolve_call_chain(ctx, chain, resolved_fn, sub, acc)
        elif len(chain) == 2 and chain[1].kind == "prop":
            result = _resolve_prop_chain(ctx, chain, at, sub, acc)
        else:
            return None
        if result is None and not sub.variants and not sub.via and not sub.unresolved:
            return None
        acc.via |= sub.via
        acc.unresolved += sub.unresolved
        return sub.variants or None

    def table_arrow(
        self,
        ctx: _EvalCtx,
        k: int,
        n: int,
        acc: _Values,
    ) -> int | None:
        src, braces = ctx.src, ctx.braces
        read = _TABLE_READ_RE.match(src, k, n)
        if read is None or ctx.hops <= 0 or read.group(1) in ctx.shadow:
            return None
        at = ctx.anchor if ctx.anchor is not None else k
        local = _binding_value(src, braces, read.group(1), at, deferred=True)
        head = None if local is None else _TABLE_LOCAL_RE.match(src, local)
        if head is None or head.group(1) in ctx.shadow:
            return None
        bracket = head.end() - 1
        close = _match_close(src, braces, bracket, n) - 1
        after = _skip_ws(src, close + 1, n)
        if after < n and src[after] not in ",;})]":
            return None
        default = _TABLE_DEFAULT_RE.search(src[bracket + 1 : close])
        table = _binding_value(src, braces, head.group(1), at, deferred=True)
        table_close = None if table is None else braces.pairs.get(table)
        if default is None or table is None or table_close is None:
            return None
        collected = _collect_table_variants(
            ctx,
            (table, table_close),
            read.group(2),
            default.group(2),
        )
        if collected is None:
            return None
        acc.via.add("arrow")
        for value in collected:
            acc.add(value)
        return read.end()


_DEFAULT_RESOLVER = _FieldResolver()


def _collect_table_variants(
    ctx: _EvalCtx,
    table_span: tuple[int, int],
    field_name: str,
    default_key: str,
) -> list[str] | None:
    src, braces = ctx.src, ctx.braces
    table, table_close = table_span
    variants: list[str] = []
    default_value: str | None = None
    row_ctx = ctx.derive(
        hops=ctx.hops - 1, anchor=None, shadow=NO_SCOPE, deferred=False
    )
    for key, (kind, pos) in _object_fields(src, braces, table).items():
        row = _skip_ws(src, pos, table_close)
        if kind != "value" or not src.startswith("{", row):
            return None
        sub = _Values()
        found = _eval_field(row_ctx, row, field_name, sub, methods=True)
        if found is None or not sub.variants or sub.unresolved:
            continue
        if key == default_key:
            default_value = sub.variants[-1]
        elif sub.variants[-1] not in variants:
            variants.append(sub.variants[-1])
    if default_value is None:
        return None
    return [*variants, default_value]


def _eval_field(
    ctx: _EvalCtx,
    open_i: int,
    key: str,
    acc: _Values,
    *,
    methods: bool = False,
) -> str | None:
    src, braces = ctx.src, ctx.braces
    entry = _object_fields(src, braces, open_i, methods=methods).get(key)
    if entry is None:
        return None
    kind, pos = entry
    if kind in ("getter", "method"):
        if kind == "method":
            acc.via.add("call")
        close = braces.pairs.get(pos)
        if close is None:
            return kind
        fn_ctx = ctx.derive(
            shadow={**ctx.shadow, **_params_before(src, braces, pos)},
            deferred=True,
        )
        _scan(fn_ctx, (pos + 1, close), acc, block=True)
        return kind
    close = braces.pairs.get(open_i, len(src))
    _scan(ctx, (pos, close), acc, block=False)
    return "value"


def resolve_field(
    src: str,
    braces: BraceMap,
    open_i: int,
    key: str,
    **options: Any,
) -> dict[str, Any] | None:
    """Statically resolve one string field of an object literal."""
    unknown = set(options) - {"anchor", "methods"}
    if unknown:
        raise TypeError(f"unexpected keyword arguments: {', '.join(sorted(unknown))}")
    anchor: int | None = options.get("anchor")
    methods = bool(options.get("methods", False))
    acc = _Values()
    ctx = _EvalCtx(
        src=src,
        braces=braces,
        resolver=_DEFAULT_RESOLVER,
        hops=_MAX_HOPS,
        anchor=anchor,
    )
    try:
        form = _eval_field(ctx, open_i, key, acc, methods=methods)
    except (ValueError, IndexError, RecursionError):
        form, acc = "value", _Values()
    if form is None:
        return None
    if not acc.variants:
        source = "unresolved"
    elif form == "getter":
        source = "getter"
    else:
        source = next((s for s in _SOURCE_PRIORITY if s in acc.via), "literal")
    out: dict[str, Any] = {
        "value": acc.variants[-1] if acc.variants else None,
        "source": source,
    }
    if len(acc.variants) > 1:
        out["variants"] = acc.variants
    return out


def _apply_field(
    rec: dict[str, Any], key: str, resolved: dict[str, Any] | None
) -> None:
    rec[key] = resolved["value"] if resolved else None
    rec[f"{key}_source"] = resolved["source"] if resolved else "absent"
    if resolved and "variants" in resolved:
        rec[f"{key}_variants"] = resolved["variants"]
