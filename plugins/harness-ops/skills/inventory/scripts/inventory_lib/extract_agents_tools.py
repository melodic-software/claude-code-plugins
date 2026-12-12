"""Built-in subagent and built-in tool extraction from the JS bundle."""

from __future__ import annotations

import bisect
import re
from typing import Any

from inventory_lib.brace_map import BraceMap
from inventory_lib.constants import (
    AGENT_NAME_RE,
    SHORT_IDENT_LOCALITY_BYTES,
    TOOL_NAME_RE,
)
from inventory_lib.field_resolver import _apply_field, resolve_field
from inventory_lib.js_eval_types import _object_fields
from inventory_lib.js_literals import (
    _IDENT,
    _STR,
    _split_args,
    _unescape,
)
from inventory_lib.js_writes import _spread_array
from inventory_lib.skill_registrations import (
    _name_expr,
    _scoped_constant,
    build_const_index,
    resolve_name_ident,
)

_PASCAL_RE = re.compile(r"[A-Z][A-Za-z0-9]*")
_BINDING_HEAD_RE = re.compile(r"(?<![\w$.])(" + _IDENT + r")\s*=\s*$")
_EXPORT_RE = re.compile(r"export\{([^{}]*)\}")
_ELEM_LITERAL_RE = re.compile(_STR + r"(?=\s*[,\]])")
_ELEM_SPREAD_RE = re.compile(r"\.\.\.(" + _IDENT + r")(?=\s*[,\]])")
_ELEM_IDENT_RE = re.compile(_IDENT + r"(?=\s*[,\]])")
_ROSTER_INIT_RE = re.compile(r"(?<![\w$.])(" + _IDENT + r")=\[([^\[\]]*)\]")
_DESTRUCT_REF_RE = re.compile(r"\{(" + _IDENT + r"):(" + _IDENT + r")\}")
_AGENT_ANCHOR_RE = re.compile(r"[{,]agentType:")
_TOOL_ANCHOR_RE = re.compile(r"[{,](?:(?:get\s+)?maxResultSizeChars|registryToolId:\")")
_DIGITS_RE = re.compile(r"\d+")
_BINDING_LOOKBACK = 80
_EXPORT_LOOKAHEAD = 262_144
_MAX_ROSTER_BODY_BYTES = 8_192
_MAX_TURNS_LOOKAHEAD = 8
_ARRAY_SPREAD_MAX_HOPS = 2


def resolve_tool_ident(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    index: dict[str, list[tuple[int, str]]],
) -> str | None:
    """Resolve a tool-name identifier by its nearest preceding PascalCase binding."""
    bindings = index.get(ident)
    if not bindings:
        return None
    before = bindings[: bisect.bisect_left(bindings, (at, ""))]
    if len(ident) == 1:
        before = [b for b in before if at - b[0] <= SHORT_IDENT_LOCALITY_BYTES]
    value = next(
        (v for _, v in reversed(before) if _PASCAL_RE.fullmatch(v)),
        before[-1][1] if before else None,
    )
    return None if value is None else _scoped_constant(src, braces, ident, at, value)


def _literal_flag(
    src: str, fields: dict[str, tuple[str, int]], key: str, default: bool
) -> bool | None:
    entry = fields.get(key)
    if entry is None:
        return default
    if entry[0] == "value" and src.startswith(("!0", "!1"), entry[1]):
        return src.startswith("!0", entry[1])
    return None


def _array_names(
    src: str,
    braces: BraceMap,
    span_info: tuple[int, int, int],
    index: dict[str, list[tuple[int, str]]],
) -> tuple[list[str], bool]:
    open_i, at, hops = span_info
    names: list[str] = []
    complete = True
    for start in _split_args(src, braces, open_i + 1):
        if src.startswith("]", start):
            continue
        lit = _ELEM_LITERAL_RE.match(src, start)
        spread = _ELEM_SPREAD_RE.match(src, start)
        ident = _ELEM_IDENT_RE.match(src, start)
        if lit:
            names.append(_unescape(lit.group(1)))
        elif spread and hops > 0:
            v = _spread_array(src, braces, spread.group(1), start)
            if v is not None:
                more, ok = _array_names(src, braces, (v, v, hops - 1), index)
                names.extend(more)
                complete = complete and ok
            else:
                complete = False
        elif ident and not spread:
            value = resolve_tool_ident(src, braces, ident.group(0), at, index)
            if value is None:
                complete = False
            else:
                names.append(value)
        else:
            complete = False
    return names, complete


def _tool_list(
    src: str,
    braces: BraceMap,
    open_i: int,
    entry: tuple[str, int] | None,
    index: dict[str, list[tuple[int, str]]],
) -> tuple[list[str] | None, str]:
    """Read a subagent's tool list and classify how it was resolved."""
    if entry is None:
        return None, "absent"
    if entry[0] != "value":
        return None, "getter"
    if not src.startswith("[", entry[1]):
        return None, "reference"
    try:
        names, complete = _array_names(
            src, braces, (entry[1], open_i, _ARRAY_SPREAD_MAX_HOPS), index
        )
    except (ValueError, IndexError):
        return None, "partial"
    return names, "literal" if complete else "partial"


def _binding_ident(src: str, open_i: int) -> str | None:
    m = _BINDING_HEAD_RE.search(src, max(0, open_i - _BINDING_LOOKBACK), open_i)
    return m.group(1) if m else None


def _export_names(src: str, ident: str, close_i: int) -> list[str]:
    """Return every export name bound to `ident` in its chunk or re-exports."""
    statements: list[str] = []
    first = _EXPORT_RE.search(src, close_i, close_i + _EXPORT_LOOKAHEAD)
    if first:
        statements.append(first.group(1))
    if len(ident) > 2:
        pattern = re.compile(
            r"export\{([^{}]*(?<![\w$])" + re.escape(ident) + r"(?![\w$])[^{}]*)\}"
        )
        statements.extend(m.group(1) for m in pattern.finditer(src))
    out: list[str] = []
    for statement in statements:
        for part in statement.split(","):
            local, _, exported = part.strip().partition(" as ")
            if local == ident and (exported or local) not in out:
                out.append(exported or local)
    return out


def _agent_roster(
    src: str, braces: BraceMap, refs: dict[str, str]
) -> tuple[dict[str, str], bool]:
    """Determine which built-in agents the default roster registers and how."""
    best: tuple[int, dict[str, str]] | None = None
    long_refs = {r: n for r, n in refs.items() if len(r) > 1}
    if not long_refs:
        return {}, False
    for m in _ROSTER_INIT_RE.finditer(src):
        elems = [e.strip() for e in m.group(2).split(",") if e.strip()]
        if not elems or not any(e in long_refs for e in elems):
            continue
        enc = braces.enclosing(m.start())
        if enc is None or enc[1] - enc[0] > _MAX_ROSTER_BODY_BYTES:
            continue
        body = src[enc[0] : enc[1] + 1]
        status = {long_refs[e]: "default" for e in elems if e in long_refs}
        local = {
            d.group(2): long_refs[d.group(1)]
            for d in _DESTRUCT_REF_RE.finditer(body)
            if d.group(1) in long_refs
        }
        push_re = re.compile(re.escape(m.group(1)) + r"\.push\(([^()]*)\)")
        for push in push_re.finditer(body):
            for raw_arg in push.group(1).split(","):
                arg = raw_arg.strip()
                name = local.get(arg) or long_refs.get(arg)
                if name:
                    status.setdefault(name, "conditional")
        if len(status) >= 2 and (best is None or len(status) > best[0]):
            best = (len(status), status)
    return (best[1], True) if best else ({}, False)


def _find_builtin_agent_literals(
    src: str, braces: BraceMap
) -> list[tuple[int, dict[str, tuple[str, int]]]]:
    found: list[tuple[int, dict[str, tuple[str, int]]]] = []
    opens: set[int] = set()
    for m in _AGENT_ANCHOR_RE.finditer(src):
        enc = braces.enclosing(m.start() + 1)
        if enc is None or enc[0] in opens:
            continue
        fields = _object_fields(src, braces, enc[0], methods=True)
        if "agentType" not in fields or not {"whenToUse", "getSystemPrompt"} & set(
            fields
        ):
            continue
        origin = resolve_field(src, braces, enc[0], "source")
        if not origin or origin["value"] != "built-in":
            continue
        opens.add(enc[0])
        found.append((enc[0], fields))
    return found


def _build_agent_record(
    src: str,
    braces: BraceMap,
    name: str,
    literal: tuple[int, dict[str, tuple[str, int]]],
    tools_index: dict[str, list[tuple[int, str]]],
) -> dict[str, Any]:
    open_i, fields = literal
    rec: dict[str, Any] = {"name": name, "source": "builtin-agent"}
    _apply_field(rec, "description", resolve_field(src, braces, open_i, "whenToUse"))
    rec["description"] = rec["description"] or ""
    for key, field_name in (
        ("tools", "tools"),
        ("disallowed_tools", "disallowedTools"),
    ):
        names, how = _tool_list(
            src, braces, open_i, fields.get(field_name), tools_index
        )
        rec[key], rec[f"{key}_source"] = names, how
    for key, field_name in (
        ("model", "model"),
        ("permission_mode", "permissionMode"),
    ):
        got = resolve_field(src, braces, open_i, field_name)
        rec[key] = (
            got["value"] if got and got["source"] in ("literal", "constant") else None
        )
    turns = fields.get("maxTurns")
    digits = (
        _DIGITS_RE.match(src[turns[1] : turns[1] + _MAX_TURNS_LOOKAHEAD])
        if turns
        else None
    )
    rec["max_turns"] = int(digits.group(0)) if digits else None
    rec["omit_claude_md"] = _literal_flag(src, fields, "omitClaudeMd", False)
    rec["definitions"] = 1
    return rec


def extract_builtin_agents(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Extract built-in subagent definitions keyed by name plus notes."""
    notes: dict[str, Any] = {}
    found = _find_builtin_agent_literals(src, braces)
    exprs = [(o, f, _name_expr(src, f, "agentType")) for o, f in found]
    idents = {e[1] for *_, e in exprs if e[0] == "ident" and e[1]}
    name_index = build_const_index(src, idents, AGENT_NAME_RE)
    tools_index = build_const_index(src, None, TOOL_NAME_RE)

    out: dict[str, dict[str, Any]] = {}
    refs: dict[str, str] = {}
    unresolved: list[str] = []
    for open_i, fields, (kind, text) in exprs:
        if kind == "literal":
            name = text
        elif kind == "ident" and text:
            name = resolve_name_ident(src, braces, text, open_i, name_index)
        else:
            name = None
        if not name or not re.fullmatch(AGENT_NAME_RE, name):
            unresolved.append(text or f"agentType at {open_i}")
            continue
        if name in out:
            out[name]["definitions"] += 1
            continue
        ident = _binding_ident(src, open_i)
        if ident:
            refs.setdefault(ident, name)
            for exported in _export_names(src, ident, braces.pairs[open_i]):
                refs.setdefault(exported, name)
        out[name] = _build_agent_record(
            src, braces, name, (open_i, fields), tools_index
        )

    roster, roster_found = _agent_roster(src, braces, refs)
    for name, rec in out.items():
        status = roster.get(name, "absent")
        rec["roster"] = status
        rec["gated"] = status != "default"
        who: bool | None = None if status == "absent" else True
        rec["user_invocable"] = who
        rec["model_invocable"] = who

    notes["definitions_seen"] = len(found)
    notes["resolved"] = len(found) - len(unresolved)
    notes["roster_found"] = roster_found
    notes["roster"] = {
        s: sorted(n for n, r in out.items() if r["roster"] == s)
        for s in ("default", "conditional", "absent")
    }
    if unresolved:
        notes["unresolved_names"] = sorted(set(unresolved))
    return out, notes


def _tool_aliases(
    src: str,
    braces: BraceMap,
    entry: tuple[str, int] | None,
    index: dict[str, list[tuple[int, str]]],
    open_i: int,
) -> tuple[list[str], str | None]:
    """Read a tool's `aliases` array and classify how it was resolved."""
    if entry is None:
        return [], "absent"
    if entry[0] != "value" or not src.startswith("[", entry[1]):
        return [], "unresolved"
    try:
        names, complete = _array_names(
            src, braces, (entry[1], open_i, _ARRAY_SPREAD_MAX_HOPS), index
        )
    except (ValueError, IndexError):
        return [], "partial"
    return names, "literal" if complete else "partial"


def _find_builtin_tool_literals(
    src: str, braces: BraceMap
) -> tuple[list[tuple[int, dict[str, tuple[str, int]]]], int]:
    found: list[tuple[int, dict[str, tuple[str, int]]]] = []
    opens: set[int] = set()
    templates = 0
    for m in _TOOL_ANCHOR_RE.finditer(src):
        enc = braces.enclosing(m.start() + 1)
        if enc is None or enc[0] in opens:
            continue
        opens.add(enc[0])
        fields = _object_fields(src, braces, enc[0], methods=True)
        anchor = (
            "registryToolId"
            if src.startswith("registryToolId", m.start() + 1)
            else "maxResultSizeChars"
        )
        if anchor not in fields or "name" not in fields:
            continue
        if _literal_flag(src, fields, "isMcp", False):
            templates += 1
            continue
        found.append((enc[0], fields))
    return found, templates


def _build_tool_record(
    src: str,
    braces: BraceMap,
    name: str,
    literal: tuple[int, dict[str, tuple[str, int]]],
    index: dict[str, list[tuple[int, str]]],
) -> dict[str, Any]:
    open_i, fields = literal
    rec: dict[str, Any] = {"name": name, "source": "builtin-tool"}
    desc = resolve_field(src, braces, open_i, "description", methods=True)
    _apply_field(rec, "description", desc)
    rec["description"] = rec["description"] or ""
    hint = resolve_field(src, braces, open_i, "searchHint", methods=True)
    rec["search_hint"] = hint["value"] if hint else None
    ufn = resolve_field(src, braces, open_i, "userFacingName", methods=True)
    if ufn and ufn["value"] and ufn["value"] != name:
        rec["user_facing_name"] = ufn["value"]
    rec["aliases"], alias_source = _tool_aliases(
        src, braces, fields.get("aliases"), index, open_i
    )
    rec["aliases_source"] = alias_source
    rec["deferred"] = _literal_flag(src, fields, "shouldDefer", False)
    rec["always_load"] = _literal_flag(src, fields, "alwaysLoad", False)
    flag_driven = [k for k in ("deferred", "always_load") if rec[k] is None]
    if flag_driven:
        rec["flag_driven"] = flag_driven
    rec["gated"] = "isEnabled" in fields
    rec["user_invocable"] = False
    rec["model_invocable"] = True
    return rec


def _record_tool_definition(
    out: dict[str, dict[str, Any]], rec: dict[str, Any]
) -> None:
    name = rec["name"]
    prev = out.get(name)
    if prev is None:
        rec["definitions"] = 1
        out[name] = rec
        return
    prev["definitions"] += 1
    if not prev["description"] and rec["description"]:
        rec["definitions"] = prev["definitions"]
        out[name] = rec


def extract_builtin_tools(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Extract built-in tools keyed by name plus resolution notes."""
    notes: dict[str, Any] = {}
    found, templates = _find_builtin_tool_literals(src, braces)
    exprs = [(o, f, _name_expr(src, f, "name")) for o, f in found]
    index = build_const_index(src, None, TOOL_NAME_RE)
    out: dict[str, dict[str, Any]] = {}
    unresolved: list[str] = []
    factories = 0

    for open_i, fields, (kind, text) in exprs:
        name = None
        if kind == "literal":
            name = text
        elif kind == "ident" and text:
            name = resolve_tool_ident(src, braces, text, open_i, index)
        is_factory = name is None and (
            kind == "member" or (kind == "ident" and len(text or "") == 1)
        )
        if is_factory:
            factories += 1
            continue
        if not name or not re.fullmatch(TOOL_NAME_RE, name):
            unresolved.append(text or f"name at {open_i}")
            continue
        rec = _build_tool_record(src, braces, name, (open_i, fields), index)
        _record_tool_definition(out, rec)

    notes["definitions_seen"] = len(found)
    notes["resolved"] = len(found) - len(unresolved) - factories
    if factories:
        notes["factory_definitions"] = factories
    if templates:
        notes["templates_skipped"] = templates
    if unresolved:
        notes["unresolved_names"] = sorted(set(unresolved))
    notes["description_unresolved"] = sum(
        1 for r in out.values() if r["description_source"] in ("unresolved", "absent")
    )
    return out, notes
