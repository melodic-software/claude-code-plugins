"""Registrar discovery, constant indexes, descriptor wrappers, and invocation fields."""

from __future__ import annotations

import bisect
import re
from typing import Any, Literal

from inventory_lib.brace_map import BraceMap, _chunk_span
from inventory_lib.constants import SHORT_IDENT_LOCALITY_BYTES
from inventory_lib.js_eval_types import _object_fields
from inventory_lib.js_literals import (
    _IDENT,
    _QUOTES,
    _STR,
    _mask_strings,
    _read_literal,
    _skip_ws,
    _split_args,
    _unescape,
)
from inventory_lib.js_scope import (
    _binding_pattern,
    _binding_value_window,
    _function_block,
    _function_body,
    _name_re,
    _parsed_candidates,
)
from inventory_lib.runtime import active_parser

_ALIAS_RE = re.compile(r"aliases:\[([^\]]*)\]")
_NAME_OK = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9:_-]{0,40}")
_CANARY_REGISTRATION = r'\(\{name:"doctor",aliases:\["checkup"\]'
_KEBAB_BINDING_RE = re.compile(
    r"\b(" + _IDENT + r')\s*=\s*"([a-z][a-z0-9]*(?:-[a-z0-9]+)*)"'
)
_CONST_VALUE_RE = re.compile(_STR + r"(?=[ \t]*(?:[,;)}\n]|\Z))")
_NAME_EXPR_RE = re.compile(_STR + r"|(" + _IDENT + r")(\.[A-Za-z_$][\w$]*)?(?=\s*[,}])")
_FUNC_DECL_END_RE = re.compile(r"function\s+(" + _IDENT + r")\s*\(([^()]*)\)\s*\Z")
_ARG_IDENT_RE = re.compile(_IDENT + r"(?=\s*[,)])")
_ALIAS_REF_RE = re.compile(_IDENT + r"(?=[;,)\s])")
_INLINE_ALIAS_RE = re.compile(_IDENT + r"(?=\s*[,;\n])")
_DESC_NAME_RE = re.compile(r"(?:^\{|,)name:(?:" + _STR + r"|(" + _IDENT + r")\b)")
_RETURN_HEAD_RE = re.compile(r"\s*return\b")
_FACTORY_OBJ_RE = re.compile(r"\{name:")
_ARG_HEAD_LOOKBACK = 256
_WRAPPER_HEAD_LOOKBACK = 512
_ALIAS_LOOKAHEAD = 64
_STR_LOOKAHEAD = 256
_OBJECT_NAME_MAX_HOPS = 4

_INVOCATION_FIELDS: tuple[tuple[str, str], ...] = (
    ("user_invocable", "userInvocable"),
    ("disable_model_invocation", "disableModelInvocation"),
    ("terminal_oriented", "terminalOriented"),
    ("survives_kill_switch", "survivesBundledKillSwitch"),
)


def _read_aliases(body: str) -> list[str]:
    m = _ALIAS_RE.search(body)
    if not m:
        return []
    return re.findall(r'"([^"]+)"', m.group(1))


def read_invocation_fields(body: str) -> dict[str, Any]:
    """Read invocation-control fields from a minified registration body."""
    out: dict[str, Any] = {}
    for key, field_name in _INVOCATION_FIELDS:
        m = re.search(
            r"\b" + field_name + r":(!0|!1|\(\)=>|function\b|[A-Za-z_$])", body
        )
        if not m:
            continue
        flag_lit = m.group(1)
        if flag_lit == "!0":
            out[key] = True
        elif flag_lit == "!1":
            out[key] = False
        else:
            out[key] = True
            out.setdefault("flag_driven", []).append(key)
    return out


def skill_invocability(rec: dict[str, Any]) -> dict[str, Any]:
    """Compute user and model invocability for a bundled skill record."""
    flag_driven = set(rec.get("flag_driven") or [])
    user = None if "user_invocable" in flag_driven else rec.get("user_invocable", True)
    if "disable_model_invocation" in flag_driven:
        model = None
    else:
        model = not rec.get("disable_model_invocation", False)
    return {"user_invocable": user, "model_invocable": model}


def _name_expr(
    src: str, fields: dict[str, tuple[str, int]], key: str
) -> tuple[str, str | None]:
    entry = fields.get(key)
    if entry is None or entry[0] != "value":
        return "expr", None
    m = _NAME_EXPR_RE.match(src, entry[1])
    if not m:
        return "expr", None
    if m.group(1) is not None:
        return "literal", _unescape(m.group(1))
    return ("member" if m.group(3) else "ident"), m.group(2)


def discover_registrar_route(
    src: str, export_name: str
) -> tuple[str | None, str | None]:
    """Resolve a minified registrar function identifier and the route used."""
    m = re.search(re.escape(export_name) + r":\(\)=>(" + _IDENT + ")", src)
    if m:
        return m.group(1), "export-map"
    m = re.search(r"\b(" + _IDENT + r") as " + re.escape(export_name) + r"\b", src)
    if m:
        return m.group(1), "esm-export"
    if export_name == "registerBundledSkill":
        m = re.search(r"\b(" + _IDENT + r")" + _CANARY_REGISTRATION, src)
        if m:
            return m.group(1), "canary"
    return None, None


def discover_registrar(src: str, export_name: str) -> str | None:
    return discover_registrar_route(src, export_name)[0]


def build_const_index(
    src: str, idents: set[str] | None = None, value_re: str | None = None
) -> dict[str, list[tuple[int, str]]]:
    """Index string constant bindings in source order, keyed by identifier."""
    value = value_re or r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*"
    if idents is not None:
        if not idents:
            return {}
        pattern = re.compile(
            r"(?<![\w$])("
            + "|".join(re.escape(i) for i in sorted(idents, key=len, reverse=True))
            + r')\s*=\s*"('
            + value
            + r')"'
        )
    elif value_re:
        pattern = re.compile(r"(?<![\w$])(" + _IDENT + r')\s*=\s*"(' + value + r')"')
    else:
        pattern = _KEBAB_BINDING_RE
    index: dict[str, list[tuple[int, str]]] = {}
    for m in pattern.finditer(src):
        index.setdefault(m.group(1), []).append((m.start(), m.group(2)))
    return index


def resolve_name_ident(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    index: dict[str, list[tuple[int, str]]],
) -> str | None:
    """Resolve a registration's name identifier by its nearest preceding binding."""
    bindings = index.get(ident)
    if not bindings:
        return None
    k = bisect.bisect_left(bindings, (at, "")) - 1
    if k < 0:
        return None
    pos, value = bindings[k]
    if len(ident) == 1 and at - pos > SHORT_IDENT_LOCALITY_BYTES:
        return None
    return _scoped_constant(src, braces, ident, at, value)


def _scoped_constant(
    src: str, braces: BraceMap, ident: str, at: int, candidate: str
) -> str | None:
    """Verify `candidate` matches the binding visible to `ident` at `at`."""
    try:
        v = _binding_value_window(
            src, braces, ident, at, (False, SHORT_IDENT_LOCALITY_BYTES)
        )
    except (ValueError, IndexError, RecursionError):
        return None
    m = _CONST_VALUE_RE.match(src, v) if v is not None else None
    return candidate if m and _unescape(m.group(1)) == candidate else None


def _nearest_binding(src: str, ident: str, at: int) -> int | None:
    lo = max(0, at - SHORT_IDENT_LOCALITY_BYTES) if len(ident) == 1 else 0
    if active_parser() is not None:
        resolved = _parsed_candidates(src, ident, at, _binding_pattern)
        if resolved is None:
            return None
        sites, imported = resolved
        if imported:
            top = [m for m, is_top in sites if is_top]
            return top[0].end() if len(top) == 1 and len(ident) > 1 else None
        before = [m for m, _ in sites if lo <= m.start() < at]
        return before[-1].end() if before else None
    last = None
    for m in _binding_pattern(ident).finditer(src, lo, at):
        last = m
    return last.end() if last else None


def _resolve_object(
    src: str, braces: BraceMap, ident: str, at: int, hops: int = 4
) -> tuple[int, str] | None:
    for _ in range(hops):
        v = _nearest_binding(src, ident, at)
        if v is None:
            return None
        if src.startswith("{", v):
            close = braces.pairs.get(v)
            return None if close is None else (v, src[v : close + 1])
        alias = _ALIAS_REF_RE.match(src[v : v + _ALIAS_LOOKAHEAD])
        if not alias:
            return None
        ident, at = alias.group(0), v
    return None


def _single_call_arg_object(
    src: str,
    braces: BraceMap,
    fn_info: tuple[str, int, int],
    at: int,
) -> tuple[int, str] | Literal[False]:
    fn, defined_at, param_index = fn_info
    lo, hi = _chunk_span(src, at)
    refs = {lo + m.start() for m in _name_re(fn).finditer(_mask_strings(src[lo:hi]))}
    calls = refs - {defined_at}
    call = min(calls) if len(calls) == 1 else -1
    if len(refs) != 2 or not src.startswith("(", call + len(fn)):
        return False
    try:
        starts = _split_args(src, braces, call + len(fn) + 1)
    except ValueError:
        return False
    arg = (
        _ARG_IDENT_RE.match(src, starts[param_index])
        if param_index < len(starts)
        else None
    )
    if arg is None:
        return False
    try:
        v = _binding_value_window(
            src, braces, arg.group(0), call, (False, SHORT_IDENT_LOCALITY_BYTES)
        )
    except (ValueError, IndexError, RecursionError):
        return False
    if v is None:
        return False
    close = braces.pairs.get(v)
    return False if close is None else (v, src[v : close + 1])


def _argument_object(
    src: str, braces: BraceMap, ident: str, at: int
) -> tuple[int, str] | Literal[False] | None:
    body = _function_block(src, braces, at)
    if body is None:
        return None
    head_lo = max(0, body[0] - _ARG_HEAD_LOOKBACK)
    head = _FUNC_DECL_END_RE.search(src[head_lo : body[0]])
    params = [p.strip() for p in head.group(2).split(",")] if head else []
    if head is None or ident not in params:
        return None
    name = re.escape(ident)
    reassigned_in_body = bool(
        re.search(
            r"(?<![\w$.])" + name + r"\s*[-+*/%&|^?]*=(?![=>])",
            _mask_strings(src[body[0] : at]),
        )
    )
    if reassigned_in_body:
        return False
    fn_info = (head.group(1), head_lo + head.start(1), params.index(ident))
    return _single_call_arg_object(src, braces, fn_info, at)


def _resolve_descriptor_name(
    src: str, braces: BraceMap, ident: str, at: int
) -> tuple[str, int] | None:
    obj = _argument_object(src, braces, ident, at)
    if obj is None:
        obj = _resolve_object(src, braces, ident, at)
    elif obj is False:
        return None
    if obj is None:
        return None
    open_i, body = obj
    m = _DESC_NAME_RE.search(body)
    if not m:
        return None
    if m.group(1) is not None:
        return _unescape(m.group(1)), open_i
    v = _nearest_binding(src, m.group(2), open_i)
    lit = re.match(_STR, src[v : v + _STR_LOOKAHEAD]) if v is not None else None
    return (_unescape(lit.group(1)), open_i) if lit else None


def _object_name(src: str, braces: BraceMap, open_i: int) -> str | None:
    """Resolve a descriptor object's `name` field across aliases and imports."""
    close = braces.pairs.get(open_i)
    if close is None:
        return None
    fields = _object_fields(src, braces, open_i)
    if "name" not in fields:
        return None
    kind, text = _name_expr(src, fields, "name")
    if kind == "literal":
        return text
    if kind != "ident" or not text:
        return None
    at = open_i
    for _ in range(_OBJECT_NAME_MAX_HOPS):
        try:
            v = _binding_value_window(
                src, braces, text, at, (False, SHORT_IDENT_LOCALITY_BYTES)
            )
        except (ValueError, IndexError, RecursionError):
            return None
        if v is None:
            return None
        if m := _CONST_VALUE_RE.match(src, v):
            return _unescape(m.group(1))
        alias = _INLINE_ALIAS_RE.match(src, v)
        if alias is None:
            return None
        text, at = alias.group(0), v
    return None


def _top_level_params(text: str) -> list[str]:
    out: list[str] = []
    depth, start = 0, 0
    for i, ch in enumerate(text):
        if ch in "{[":
            depth += 1
        elif ch in "}]":
            depth -= 1
        elif ch == "," and depth == 0:
            out.append(text[start:i].strip())
            start = i + 1
    out.append(text[start:].strip())
    return out


def _wrapper_param_index(params: list[str], ident: str, *, member: bool) -> int:
    if member:
        return params.index(ident) if ident in params else -1
    named = re.compile(r"(?:^\{|,)\s*name\s*:\s*" + re.escape(ident) + r"\s*[,}=]")
    return next(
        (i for i, p in enumerate(params) if p.startswith("{") and named.search(p)),
        -1,
    )


def _wrapper_spreads_descriptor(
    src: str, braces: BraceMap, param: str, ident: str, reg_at: tuple[int, bool]
) -> bool:
    at, member = reg_at
    rest = ident if member else None
    if not member:
        tail = re.search(r"\.\.\.\s*(" + _IDENT + r")\s*\}\s*(?:=[^,]*)?$", param)
        rest = tail.group(1) if tail else None
    reg_open = src.find("{", at)
    reg_close = braces.pairs.get(reg_open)
    return bool(
        rest
        and reg_close is not None
        and re.search(
            r"\.\.\." + re.escape(rest) + r"(?![\w$])", src[reg_open:reg_close]
        )
    )


def _resolve_wrapper_call_arg(
    src: str, braces: BraceMap, call: int, fn_len: int, param_index: int
) -> int | None:
    if not src.startswith("(", call + fn_len):
        return None
    try:
        starts = _split_args(src, braces, call + fn_len + 1)
    except ValueError:
        return None
    if param_index >= len(starts):
        return None
    arg_pos = starts[param_index]
    if src.startswith("{", arg_pos):
        return arg_pos
    arg = _ARG_IDENT_RE.match(src, arg_pos)
    if arg is None:
        return None
    try:
        resolved = _binding_value_window(
            src, braces, arg.group(0), call, (False, SHORT_IDENT_LOCALITY_BYTES)
        )
    except (ValueError, IndexError, RecursionError):
        return None
    return resolved if resolved is not None and src.startswith("{", resolved) else None


def _wrapper_registrations(
    src: str, braces: BraceMap, ident: str, member: bool, at: int
) -> list[tuple[str, int, bool]] | None:
    """Resolve descriptor registrations fanned out through a wrapper function."""
    body = _function_block(src, braces, at)
    if body is None:
        return None
    head_lo = max(0, body[0] - _WRAPPER_HEAD_LOOKBACK)
    head = _FUNC_DECL_END_RE.search(src[head_lo : body[0]])
    if head is None:
        return None
    params = _top_level_params(head.group(2))
    k = _wrapper_param_index(params, ident, member=member)
    reassigned = bool(
        re.search(
            r"(?<![\w$.])" + re.escape(ident) + r"\s*[-+*/%&|^?]*=(?![=>])",
            _mask_strings(src[body[0] : at]),
        )
    )
    if k < 0 or reassigned:
        return None
    spread = _wrapper_spreads_descriptor(src, braces, params[k], ident, (at, member))
    fn = head.group(1)
    lo, hi = _chunk_span(src, at)
    defined_at = head_lo + head.start(1)
    calls = sorted(
        lo + m.start()
        for m in _name_re(fn).finditer(_mask_strings(src[lo:hi]))
        if lo + m.start() != defined_at
    )
    out: list[tuple[str, int, bool]] = []
    for call in calls:
        obj_pos = _resolve_wrapper_call_arg(src, braces, call, len(fn), k)
        if obj_pos is None:
            return None
        name = _object_name(src, braces, obj_pos)
        if name is None or not _NAME_OK.fullmatch(name):
            return None
        out.append((name, obj_pos, spread))
    return out or None


def _factory_registration(
    src: str, braces: BraceMap, factory: str, at: int
) -> tuple[str, int] | None:
    """Resolve a descriptor returned directly by a registrar factory call."""
    found = _function_body(src, braces, factory, at)
    if found is None:
        return None
    body_open = found[0]
    close = braces.pairs.get(body_open)
    if close is None:
        return None
    objs = [
        m.start()
        for m in _FACTORY_OBJ_RE.finditer(src, body_open + 1, close)
        if braces.enclosing(m.start() - 1) == (body_open, close)
    ]
    if len(objs) != 1 or not _returned_last(src, braces, body_open, objs[0]):
        return None
    name = _object_name(src, braces, objs[0])
    return (name, objs[0]) if name and _NAME_OK.fullmatch(name) else None


def _returned_last(src: str, braces: BraceMap, body_open: int, obj: int) -> bool:
    """Return True when `obj` is the final operand of a top-level return."""
    stmt, depth, i = body_open + 1, 0, body_open + 1
    while i < obj:
        ch = src[i]
        if ch in _QUOTES:
            i = _read_literal(src, i, obj)[1]
            continue
        if ch == "{" and i in braces.pairs:
            i = braces.pairs[i] + 1
            continue
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == ";" and depth == 0:
            stmt = i + 1
        i += 1
    if depth != 0 or not _RETURN_HEAD_RE.match(src[stmt:obj]):
        return False
    after = _skip_ws(src, braces.pairs[obj] + 1, len(src))
    return src.startswith((";", "}"), after)
