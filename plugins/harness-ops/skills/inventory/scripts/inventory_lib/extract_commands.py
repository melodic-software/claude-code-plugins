"""Built-in CLI command extraction and invocability computation."""

from __future__ import annotations

import re
from typing import Any

from inventory_lib.brace_map import BraceMap
from inventory_lib.constants import INTERNAL_NAMES
from inventory_lib.field_resolver import _apply_field, resolve_field
from inventory_lib.js_literals import _STR, _unescape
from inventory_lib.skill_registrations import (
    _NAME_OK,
    _read_aliases,
    build_const_index,
    read_invocation_fields,
    resolve_name_ident,
)

_TYPE_RE = re.compile(r'type:"(local|local-jsx|prompt)"')
_NAME_RE = re.compile(r"(?:^|[,{])name:" + _STR)
_NAME_IDENT_RE = re.compile(r"(?:^\{|,)name:([A-Za-z_$][A-Za-z0-9_$]*)(?=[,}])")
_UFN_RE = re.compile(r"userFacingName\(\)\{return" + _STR)
_MAX_COMMAND_LITERAL_BYTES = 4000


def _collect_command_literals(
    src: str, braces: BraceMap
) -> list[tuple[re.Match[str], int, str]]:
    literals: list[tuple[re.Match[str], int, str]] = []
    for m in _TYPE_RE.finditer(src):
        enc = braces.enclosing(m.start())
        if not enc:
            continue
        open_i, close_i = enc
        if close_i - open_i > _MAX_COMMAND_LITERAL_BYTES:
            continue
        literals.append((m, open_i, src[open_i : close_i + 1]))
    return literals


def _resolve_command_name(
    src: str,
    braces: BraceMap,
    open_i: int,
    body: str,
    index: dict[str, list[tuple[int, str]]],
) -> str | None:
    nm = _NAME_RE.search(body) or _UFN_RE.search(body)
    if nm:
        return _unescape(nm.group(1))
    ident_match = _NAME_IDENT_RE.search(body)
    if not ident_match or ident_match.group(1) not in index:
        return None
    return resolve_name_ident(src, braces, ident_match.group(1), open_i, index)


def _merge_command_record(
    out: dict[str, dict[str, Any]], rec: dict[str, Any], aliases: list[str]
) -> None:
    name = rec["name"]
    prev = out.get(name)
    if prev is None or (not prev["description"] and rec["description"]):
        if prev is not None:
            rec["aliases"] = sorted(set(prev["aliases"]) | set(aliases))
        out[name] = rec
    elif aliases:
        prev["aliases"] = sorted(set(prev["aliases"]) | set(aliases))


def extract_builtin_commands(src: str, braces: BraceMap) -> dict[str, dict[str, Any]]:
    """Extract built-in CLI commands keyed by name."""
    literals = _collect_command_literals(src, braces)
    idents = {
        c.group(1)
        for _, _, body in literals
        if not _NAME_RE.search(body)
        for c in [_NAME_IDENT_RE.search(body)]
        if c and len(c.group(1)) > 1
    }
    index = build_const_index(src, idents)

    out: dict[str, dict[str, Any]] = {}
    for m, open_i, body in literals:
        name = _resolve_command_name(src, braces, open_i, body, index)
        if not name or not _NAME_OK.fullmatch(name):
            continue
        aliases = _read_aliases(body)
        rec: dict[str, Any] = {
            "name": name,
            "source": "builtin",
            "type": m.group(1),
            "aliases": aliases,
            "hidden": "isHidden" in body,
            "gated": "isEnabled" in body,
            "internal": name in INTERNAL_NAMES,
        }
        _apply_field(
            rec, "description", resolve_field(src, braces, open_i, "description")
        )
        rec["description"] = rec["description"] or ""
        _apply_field(
            rec, "argument_hint", resolve_field(src, braces, open_i, "argumentHint")
        )
        rec.update(read_invocation_fields(body))
        origin = resolve_field(src, braces, open_i, "source")
        rec.update(command_invocability(rec, origin["value"] if origin else None))
        _merge_command_record(out, rec, aliases)
    return out


def command_invocability(rec: dict[str, Any], origin: str | None) -> dict[str, Any]:
    """Compute user and model invocability for a built-in command."""
    flag_driven = set(rec.get("flag_driven") or [])
    user = None if "user_invocable" in flag_driven else rec.get("user_invocable", True)
    if rec["type"] != "prompt":
        model: bool | None = False
    elif "disable_model_invocation" in flag_driven:
        model = None
    elif rec.get("disable_model_invocation"):
        model = False
    elif origin == "builtin":
        model = True
    else:
        model = None
    return {"user_invocable": user, "model_invocable": model}
