"""Built-in plugin skill factories, function-hooks manifests, and command registers."""

from __future__ import annotations

import re
from typing import Any

from inventory_lib.brace_map import _ID_CHARS, BraceMap
from inventory_lib.field_resolver import _apply_field, resolve_field
from inventory_lib.js_eval_types import _object_fields
from inventory_lib.js_literals import (
    _IDENT,
    _QUOTES,
    _STR,
    _match_close,
    _read_literal,
    _unescape,
)
from inventory_lib.js_object_walk import (
    _PLAIN_PART_RE,
    _array_elements,
    _merged_fields,
    _merged_flag,
    _merged_string,
    _MergeOptions,
    _object_value,
    _split_top,
    _strip_span,
)
from inventory_lib.js_scope import _function_body
from inventory_lib.plugin_loader_guards import _MANIFEST_RE

_FACTORY_CALL_RE = re.compile(r"(" + _IDENT + r")\(")
_FACTORY_RET_RE = re.compile(r"\{\s*return\s*\{")
_FACTORY_NAME_EXPR_RE = re.compile(
    r"(" + _IDENT + r")(?:\[(" + _IDENT + r")\])?(?=\s*[,}])"
)
_MANIFEST_FILE_KEY_RE = re.compile(_STR + r"\s*:\s*")
_CMD_REGISTER_RE = re.compile(r"\.(?:command\.register|registerCommand)\(")
_SPREAD_OBJ_START_RE = re.compile(r"\{\s*\.\.\.(" + _IDENT + r")\s*[,}]")
_FACTORY_RET_LOOKAHEAD = 32
_FACTORY_NAME_LOOKAHEAD = 64
_CMD_HEAD_LOOKBACK = 64


def _resolve_factory_name(
    src: str,
    braces: BraceMap,
    obj: int,
    literal: dict[str, str],
    fields: dict[str, tuple[int, str, int]],
) -> str | None:
    name = None
    entry = _object_fields(src, braces, obj).get("name")
    if entry and entry[0] == "value":
        expr = _FACTORY_NAME_EXPR_RE.match(
            src[entry[1] : entry[1] + _FACTORY_NAME_LOOKAHEAD]
        )
        if expr and expr.group(2) is None:
            name = literal.get(expr.group(1))
        elif expr and expr.group(2) in literal:
            table = _object_value(src, braces, expr.group(1), entry[1], deferred=True)
            if table is not None:
                row = resolve_field(src, braces, table, literal[expr.group(2)])
                name = row["value"] if row and row["source"] == "literal" else None
    merged = fields.get("name")
    if entry and merged is not None and merged[1:] != (entry[0], entry[1]):
        return None
    return name


def _factory_skill(
    src: str, braces: BraceMap, span: tuple[int, int], *, deferred: bool
) -> tuple[dict[str, tuple[int, str, int]], bool, str | None] | None:
    a, b = span
    m = _FACTORY_CALL_RE.match(src[a:b])
    if not m:
        return None
    paren = a + m.end() - 1
    if _match_close(src, braces, paren, b) != b:
        return None
    found = _function_body(src, braces, m.group(1), a)
    if found is None:
        return None
    body, _, params_text = found
    params = [p.strip() for p in params_text.split(",") if p.strip()]
    ret = _FACTORY_RET_RE.match(src[body : body + _FACTORY_RET_LOOKAHEAD])
    if not ret or not all(re.fullmatch(_IDENT, p) for p in params):
        return None
    obj = body + ret.end() - 1
    args = [
        _strip_span(src, x, y) for x, y in _split_top(src, braces, paren + 1, b - 1)
    ]
    literal: dict[str, str] = {}
    bound: dict[str, int] = {}
    for param, (x, y) in zip(params, args, strict=False):
        lit = re.fullmatch(_STR, src[x:y])
        if lit:
            literal[param] = _unescape(lit.group(1))
        elif src.startswith("{", x) and braces.pairs.get(x) == y - 1:
            bound[param] = x
    fields, complete = _merged_fields(
        src,
        braces,
        obj,
        _MergeOptions(deferred=deferred, bound=bound, conditional=True),
    )
    name = _resolve_factory_name(src, braces, obj, literal, fields)
    remaining = {k: v for k, v in fields.items() if k != "name"}
    return remaining, complete, name


def _resolve_plugin_skill_entry(
    src: str, braces: BraceMap, span: tuple[int, int], *, deferred: bool
) -> tuple[dict[str, tuple[int, str, int]], bool, str | None, str] | None:
    a, b = span
    if src.startswith("{", a) and braces.pairs.get(a) == b - 1:
        fields, ok = _merged_fields(src, braces, a, _MergeOptions(deferred=deferred))
        return fields, ok, None, "skills-field"
    if re.fullmatch(_IDENT, src[a:b]):
        obj = _object_value(src, braces, src[a:b], a, deferred=deferred)
        if obj is None:
            return None
        fields, ok = _merged_fields(src, braces, obj, _MergeOptions(deferred=deferred))
        return fields, ok, None, "skills-field"
    built = _factory_skill(src, braces, (a, b), deferred=deferred)
    if built is None:
        return None
    fields, ok, name_value = built
    return fields, ok, name_value, "factory"


def _plugin_skills(
    src: str, braces: BraceMap, pos: int, *, deferred: bool
) -> tuple[list[dict[str, Any]], bool]:
    elements = _array_elements(src, braces, pos, deferred=deferred)
    if elements is None:
        return [], False
    skills: list[dict[str, Any]] = []
    complete = True
    for span in elements:
        resolved = _resolve_plugin_skill_entry(src, braces, span, deferred=deferred)
        if resolved is None:
            complete = False
            continue
        fields, ok, name_value, source = resolved
        rec: dict[str, Any] = {"source": source}
        if name_value is not None:
            rec["name"], rec["name_source"] = name_value, "factory"
        else:
            _apply_field(rec, "name", _merged_string(src, braces, fields, "name"))
        if not rec.get("name") or rec.get("name_source") == "template":
            complete = False
            continue
        _apply_field(
            rec, "description", _merged_string(src, braces, fields, "description")
        )
        if rec["description_source"] == "absent" and not ok:
            rec["description_source"] = "unresolved"
        flag = _merged_flag(src, fields, "userInvocable")
        rec["user_invocable"] = (
            flag
            if flag is not None
            else (True if ok and "userInvocable" not in fields else None)
        )
        complete = (
            complete
            and ok
            and rec["description_source"] != "unresolved"
            and rec["user_invocable"] is not None
        )
        skills.append(rec)
    return skills, complete


def _object_has_spread(src: str, braces: BraceMap, open_i: int) -> bool:
    close = braces.pairs.get(open_i)
    return close is None or any(
        not _PLAIN_PART_RE.match(src, *_strip_span(src, a, b))
        for a, b in _split_top(src, braces, open_i + 1, close)
    )


def _read_manifest_string_list(
    src: str,
    braces: BraceMap,
    entry: tuple[str, int] | None,
    hi: int,
    *,
    blocked: bool,
) -> list[str] | None:
    if blocked:
        return None
    if entry is None:
        return []
    if entry[0] != "value" or not src.startswith("[", entry[1]):
        return None
    close = _match_close(src, braces, entry[1], hi) - 1
    values: list[str] = []
    for a, b in _split_top(src, braces, entry[1] + 1, close):
        a, b = _strip_span(src, a, b)
        lit = re.fullmatch(_STR, src[a:b])
        if not lit:
            return None
        values.append(_unescape(lit.group(1)))
    return values


def _read_manifest_files(
    src: str, braces: BraceMap, files_at: int
) -> tuple[dict[str, str | None], bool]:
    files: dict[str, str | None] = {}
    complete = True
    for a, b in _split_top(src, braces, files_at + 1, braces.pairs[files_at]):
        a, b = _strip_span(src, a, b)
        key = _MANIFEST_FILE_KEY_RE.match(src[a:b])
        if not key:
            complete = False
            continue
        val_pos = a + key.end()
        text = None
        if src[val_pos : val_pos + 1] in _QUOTES:
            text, end, subst = _read_literal(src, val_pos, b)
            text = text if end == b and not subst else None
        files[_unescape(key.group(1))] = text
    return files, complete


def _plugin_manifest(
    src: str, braces: BraceMap, lo: int, hi: int
) -> tuple[dict[str, Any] | None, int]:
    """Read a plugin module's `{scan|shipped:{...},files:{...}}` manifest."""
    found = [
        m.start()
        for m in _MANIFEST_RE.finditer(src, lo, hi)
        if "files" in _object_fields(src, braces, m.start())
    ]
    if len(found) != 1:
        return None, len(found)
    fields = _object_fields(src, braces, found[0])
    decl_key = "scan" if "scan" in fields else "shipped"
    decl_at = fields[decl_key][1]
    decl = _object_fields(src, braces, decl_at)
    manifest_spread = _object_has_spread(src, braces, found[0])
    decl_spread = (
        fields[decl_key][0] != "value"
        or not src.startswith("{", decl_at)
        or _object_has_spread(src, braces, decl_at)
    )
    blocked = manifest_spread or decl_spread
    files_readable = (
        not manifest_spread
        and fields["files"][0] == "value"
        and src.startswith("{", fields["files"][1])
    )
    if files_readable:
        files, files_complete = _read_manifest_files(src, braces, fields["files"][1])
    else:
        files, files_complete = {}, False
    return {
        "hooks": _read_manifest_string_list(
            src, braces, decl.get("hooks"), hi, blocked=blocked
        ),
        "calls": _read_manifest_string_list(
            src, braces, decl.get("calls"), hi, blocked=blocked
        ),
        "files": files,
        "files_complete": files_complete,
    }, 1


def _is_arrow_param(head: str, ident: str) -> bool:
    return bool(re.search(r"\(?\s*" + re.escape(ident) + r"\s*\)?\s*=>\s*$", head))


def _resolve_registered_command_obj(
    src: str, braces: BraceMap, arg_span: tuple[int, int], head: str
) -> tuple[int | None, bool]:
    a, b = arg_span
    if src.startswith("{", a) and braces.pairs.get(a) == b - 1:
        spread = _SPREAD_OBJ_START_RE.match(src[a:b])
        if spread and _is_arrow_param(head, spread.group(1)):
            return None, True
        return a, False
    if re.fullmatch(_IDENT, src[a:b]):
        if _is_arrow_param(head, src[a:b]):
            return None, True
        return _object_value(src, braces, src[a:b], a, deferred=True), False
    return None, False


def _plugin_commands(
    src: str, braces: BraceMap, lo: int, hi: int
) -> tuple[list[dict[str, Any]], bool]:
    """Extract commands registered through `command.register(...)` in a module."""
    out: list[dict[str, Any]] = []
    complete = True
    for m in _CMD_REGISTER_RE.finditer(src[lo:hi]):
        paren = lo + m.end() - 1
        try:
            close = _match_close(src, braces, paren, hi) - 1
        except (ValueError, IndexError):
            complete = False
            continue
        arg_span = _strip_span(src, paren + 1, close)
        start = lo + m.start()
        while start > lo and src[start - 1] in _ID_CHARS | {"."}:
            start -= 1
        head = src[max(lo, start - _CMD_HEAD_LOOKBACK) : start]
        obj, skipped = _resolve_registered_command_obj(src, braces, arg_span, head)
        if skipped:
            continue
        if obj is None:
            complete = False
            continue
        fields, ok = _merged_fields(src, braces, obj, _MergeOptions(deferred=True))
        rec: dict[str, Any] = {"source": "command.register"}
        _apply_field(rec, "name", _merged_string(src, braces, fields, "name"))
        if not rec["name"]:
            complete = False
            continue
        _apply_field(
            rec, "description", _merged_string(src, braces, fields, "description")
        )
        if rec["description_source"] == "absent" and not ok:
            rec["description_source"] = "unresolved"
        complete = complete and ok and rec["description_source"] != "unresolved"
        if rec in out:
            continue
        if any(r["name"] == rec["name"] for r in out):
            complete = False
        out.append(rec)
    return out, complete
