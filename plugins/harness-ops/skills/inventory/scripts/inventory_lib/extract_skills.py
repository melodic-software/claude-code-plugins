"""Bundled skill and plugin-backed command extraction from the JS bundle."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Any

from registrations import registrations_of

from inventory_lib.brace_map import BraceMap, _chunk_span
from inventory_lib.field_resolver import _apply_field, resolve_field
from inventory_lib.js_literals import _IDENT, _STR, _unescape
from inventory_lib.js_scope import _export_index
from inventory_lib.skill_registrations import (
    _INVOCATION_FIELDS,
    _NAME_OK,
    _factory_registration,
    _nearest_binding,
    _read_aliases,
    _resolve_descriptor_name,
    _wrapper_registrations,
    build_const_index,
    discover_registrar_route,
    read_invocation_fields,
    resolve_name_ident,
    skill_invocability,
)

_ROSTER_HEAD_RE = re.compile(
    r"for\(\s*(?:let|const|var)\s*\{(?P<pattern>[^{}]*)\}\s*of\s*(?P<table>"
    + _IDENT
    + r")\s*\)\s*\{?\s*$"
)
_FOR_HEAD_RE = re.compile(r"for\((?P<head>[^()]*)\)\s*\{?\s*$")
_CALL_NAME_RE = re.compile(
    r"\bname:(?:" + _STR + r"|(" + _IDENT + r")(\.name\b)?|(`[^`]*`))"
)
_PLUGIN_NAME_RE = re.compile(r'(?<![\w$])pluginName:"([a-z0-9-]+)"')
_LOOP_LOOKBACK = 300
_REGISTRATION_IDENTITY = (
    "description",
    "argument_hint",
    "aliases",
    "gated",
    "hidden",
    "flag_driven",
    *(k for k, _ in _INVOCATION_FIELDS),
)


@dataclass
class _SkillScanState:
    out: dict[str, Any] = field(default_factory=dict)
    unresolved: list[str] = field(default_factory=list)
    dynamic_rosters: int = 0
    dynamic_patterns: list[str] = field(default_factory=list)
    rosters: dict[str, int] = field(default_factory=dict)
    seen: int = 0
    resolved_calls: int = 0
    collisions: list[str] = field(default_factory=list)

    def add(self, rec: dict[str, Any]) -> None:
        name = rec["name"]
        prev = self.out.get(name)
        if prev is None:
            self.out[name] = rec
            return
        existing = registrations_of(prev)
        if any(_same_registration(e, rec) for e in existing):
            return
        for item in existing:
            item["collision"] = True
        rec["collision"] = True
        self.out[name] = [*existing, rec]
        if name not in self.collisions:
            self.collisions.append(name)


@dataclass(frozen=True)
class _SkillRecordOpts:
    descriptor: int | None = None
    row: dict[str, str | None] | None = None
    spread: bool = False


def _resolve_roster(
    src: str, braces: BraceMap, call_start: int
) -> tuple[str, dict[str, str], list[str]] | None:
    pre = src[max(0, call_start - _LOOP_LOOKBACK) : call_start]
    head = _ROSTER_HEAD_RE.search(pre)
    if not head:
        return None
    var_to_key: dict[str, str] = {}
    for part in head.group("pattern").split(","):
        key, _, var = part.strip().partition(":")
        if not re.fullmatch(_IDENT, key) or (var and not re.fullmatch(_IDENT, var)):
            return None
        var_to_key[var or key] = key
    table = head.group("table")
    v = _nearest_binding(src, table, call_start - len(pre) + head.start())
    if v is None or not src.startswith("[", v):
        return None
    rows: list[str] = []
    i = v + 1
    while True:
        while i < len(src) and src[i] in " \t\r\n,":
            i += 1
        if src.startswith("]", i):
            return table, var_to_key, rows
        close = braces.pairs.get(i) if src.startswith("{", i) else None
        if close is None:
            return None
        rows.append(src[i : close + 1])
        i = close + 1


def _row_field(row: str, key: str) -> str | None:
    m = re.search(r"(?:^\{|,)" + re.escape(key) + ":" + _STR, row)
    return _unescape(m.group(1)) if m else None


def _is_loop_registration(src: str, call_start: int, ident: str) -> bool:
    pre = src[max(0, call_start - _LOOP_LOOKBACK) : call_start]
    m = _FOR_HEAD_RE.search(pre)
    if not m:
        return False
    head = m.group("head")
    return bool(
        re.search(r"\bof\b", head) and re.search(r"\b" + re.escape(ident) + r"\b", head)
    )


def _collect_skill_calls(
    src: str, braces: BraceMap, fn: str
) -> tuple[list[tuple[int, int, str, re.Match[str]]], int, int]:
    calls: list[tuple[int, int, str, re.Match[str]]] = []
    unbounded = 0
    same_ident_calls = 0
    for m in re.finditer(r"(?<![\w$.])" + re.escape(fn) + r"\(\{", src):
        open_i = m.end() - 1
        close_i = braces.pairs.get(open_i)
        if close_i is None:
            unbounded += 1
            continue
        body = src[open_i : close_i + 1]
        nm = _CALL_NAME_RE.search(body)
        if not nm:
            same_ident_calls += 1
            continue
        calls.append((m.start(), open_i, body, nm))
    return calls, unbounded, same_ident_calls


def _handle_roster_call(
    src: str,
    braces: BraceMap,
    call: tuple[int, int, re.Match[str]],
    state: _SkillScanState,
) -> None:
    call_start, open_i, nm = call
    roster = _resolve_roster(src, braces, call_start)
    rows = _roster_records(src, braces, open_i, nm, roster) if roster else None
    if roster is None or rows is None:
        state.dynamic_rosters += 1
        state.dynamic_patterns.append(
            nm.group(4) or f"for(... of ...) over {nm.group(2)}"
        )
        return
    state.resolved_calls += 1
    state.rosters[roster[0]] = len(rows)
    for rec in rows:
        state.add(rec)


def _handle_ident_call(
    src: str,
    braces: BraceMap,
    call: tuple[int, int, re.Match[str]],
    index: dict[str, list[tuple[int, str]]],
    state: _SkillScanState,
) -> None:
    call_start, open_i, nm = call
    member = nm.group(3) is not None
    if member:
        found = _resolve_descriptor_name(src, braces, nm.group(2), call_start)
    else:
        ident_name = resolve_name_ident(src, braces, nm.group(2), call_start, index)
        found = None if ident_name is None else (ident_name, None)
    if found is not None:
        state.resolved_calls += 1
        state.add(
            _skill_record(
                src, braces, found[0], open_i, _SkillRecordOpts(descriptor=found[1])
            )
        )
        return
    fanned = _wrapper_registrations(src, braces, nm.group(2), member, call_start)
    if fanned is None:
        state.unresolved.append(nm.group(2) + (".name" if member else ""))
        return
    state.resolved_calls += 1
    for name, descriptor, spread in fanned:
        opts = _SkillRecordOpts(descriptor=descriptor, spread=spread)
        state.add(_skill_record(src, braces, name, open_i, opts))


def _scan_factory_skill_calls(
    src: str,
    braces: BraceMap,
    fn: str,
    home: int,
    state: _SkillScanState,
) -> None:
    local_shadow_re = re.compile(
        r"function\s+"
        + re.escape(fn)
        + r"\s*\(|(?<![\w$.])"
        + re.escape(fn)
        + r"\s*=(?![=>])"
    )
    for m in re.finditer(
        r"(?<![\w$.])" + re.escape(fn) + r"\((" + _IDENT + r")\(", src
    ):
        lo, hi = _chunk_span(src, m.start())
        if lo != home and local_shadow_re.search(src[lo:hi]):
            continue
        state.seen += 1
        got = _factory_registration(src, braces, m.group(1), m.start())
        if got is None:
            state.unresolved.append(m.group(1) + "(...)")
            continue
        state.resolved_calls += 1
        state.add(_skill_record(src, braces, got[0], got[1]))


def _populate_skill_notes(
    notes: dict[str, Any],
    state: _SkillScanState,
    unbounded: int,
    same_ident_calls: int,
) -> None:
    notes["registrations_seen"] = state.seen
    notes["resolved"] = state.resolved_calls
    if state.rosters:
        notes["rosters_resolved"] = state.rosters
    if state.unresolved:
        notes["unresolved_dynamic_names"] = sorted(set(state.unresolved))
    if state.dynamic_rosters:
        notes["dynamic_roster"] = state.dynamic_rosters
        notes["dynamic_roster_patterns"] = state.dynamic_patterns
    if unbounded:
        notes["unbounded_registrations"] = unbounded
    if same_ident_calls:
        notes["same_identifier_calls_skipped"] = same_ident_calls
    if state.collisions:
        notes["collisions"] = sorted(state.collisions)


def extract_bundled_skills(
    src: str, braces: BraceMap
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Extract bundled skills keyed by name plus resolution notes."""
    notes: dict[str, Any] = {}
    fn, route = discover_registrar_route(src, "registerBundledSkill")
    notes["registrar"] = fn
    notes["registrar_route"] = route
    if not fn:
        notes["error"] = "registerBundledSkill export not found - build layout changed"
        return {}, notes
    homes = [
        lo
        for lo, local in _export_index(src).get("registerBundledSkill", [])
        if local == fn
    ]
    home = homes[0] if homes else 0
    calls, unbounded, same_ident_calls = _collect_skill_calls(src, braces, fn)
    idents = {nm.group(2) for *_, nm in calls if nm.group(2) and not nm.group(3)}
    index = build_const_index(src, idents)
    state = _SkillScanState()

    for call_start, open_i, _body, nm in calls:
        state.seen += 1
        if nm.group(1) is not None:
            state.resolved_calls += 1
            state.add(_skill_record(src, braces, _unescape(nm.group(1)), open_i))
        elif nm.group(4) is not None or _is_loop_registration(
            src, call_start, nm.group(2)
        ):
            _handle_roster_call(src, braces, (call_start, open_i, nm), state)
        else:
            _handle_ident_call(src, braces, (call_start, open_i, nm), index, state)

    _scan_factory_skill_calls(src, braces, fn, home, state)
    _populate_skill_notes(notes, state, unbounded, same_ident_calls)
    return state.out, notes


def _resolve_skill_field(
    src: str,
    braces: BraceMap,
    open_i: int,
    key: str,
    opts: _SkillRecordOpts,
) -> dict[str, Any] | None:
    body = src[open_i : braces.pairs[open_i] + 1]
    if opts.row:
        m = re.search(r"(?:^\{|,)" + key + r":(" + _IDENT + r")(?=[,}])", body)
        if m and m.group(1) in opts.row:
            value = opts.row[m.group(1)]
            return {"value": value, "source": "roster"} if value else None
    found = resolve_field(src, braces, open_i, key)
    if (found is None or found["value"] is None) and opts.descriptor is not None:
        found = resolve_field(src, braces, opts.descriptor, key) or found
    return found


def _skill_record(
    src: str,
    braces: BraceMap,
    name: str,
    open_i: int,
    opts: _SkillRecordOpts | None = None,
) -> dict[str, Any]:
    """Build one bundled skill record from its registration object literal."""
    options = opts or _SkillRecordOpts()
    close = braces.pairs[open_i]
    body = src[open_i : close + 1]
    carried = ""
    if (
        options.spread
        and options.descriptor is not None
        and options.descriptor in braces.pairs
    ):
        carried = src[options.descriptor : braces.pairs[options.descriptor] + 1]
    rec: dict[str, Any] = {
        "name": name,
        "source": "bundled-skill",
        "aliases": _read_aliases(body) or (_read_aliases(carried) if carried else []),
        "gated": "isEnabled" in body or "isEnabled" in carried,
        "hidden": "isHidden" in body or "isHidden" in carried,
    }
    desc = _resolve_skill_field(src, braces, open_i, "description", options)
    menu = _resolve_skill_field(src, braces, open_i, "menuDescription", options)
    if (desc is None or desc["value"] is None) and menu and menu["value"]:
        desc = menu
    _apply_field(rec, "description", desc)
    rec["description"] = rec["description"] or ""
    if menu and menu["value"]:
        rec["menu_description"] = menu["value"]
    _apply_field(
        rec,
        "argument_hint",
        _resolve_skill_field(src, braces, open_i, "argumentHint", options),
    )
    fields = read_invocation_fields(carried) if carried else {}
    own = read_invocation_fields(body)
    flagged = [k for k in fields.get("flag_driven", []) if k not in own] + own.get(
        "flag_driven", []
    )
    fields.update(own)
    fields.pop("flag_driven", None)
    if flagged:
        fields["flag_driven"] = flagged
    rec.update(fields)
    rec.update(skill_invocability(rec))
    return rec


def _roster_records(
    src: str,
    braces: BraceMap,
    open_i: int,
    nm: re.Match[str],
    roster: tuple[str, dict[str, str], list[str]],
) -> list[dict[str, Any]] | None:
    _, var_to_key, rows = roster
    template = nm.group(4)
    out: list[dict[str, Any]] = []
    for row in rows:
        values = {var: _row_field(row, key) for var, key in var_to_key.items()}
        if template:
            parts = re.split(r"\$\{(" + _IDENT + r")\}", template[1:-1])
            if any(values.get(v) is None for v in parts[1::2]):
                return None
            name = "".join(
                p if k % 2 == 0 else str(values[p]) for k, p in enumerate(parts)
            )
        else:
            name = values.get(nm.group(2)) or ""
        if not _NAME_OK.fullmatch(name):
            return None
        out.append(
            _skill_record(src, braces, name, open_i, _SkillRecordOpts(row=values))
        )
    return out


def _same_registration(a: dict[str, Any], b: dict[str, Any]) -> bool:
    return all(a.get(k) == b.get(k) for k in _REGISTRATION_IDENTITY)


def extract_plugin_backed(src: str, braces: BraceMap) -> dict[str, str]:
    """Extract commands registered as plugin-backed (`pluginName`)."""
    out: dict[str, str] = {}
    for m in _PLUGIN_NAME_RE.finditer(src):
        enc = braces.enclosing(m.start())
        if enc is None:
            continue
        name = resolve_field(src, braces, enc[0], "name")
        if name and name["value"] and _NAME_OK.fullmatch(name["value"]):
            out[name["value"]] = m.group(1)
    return out
