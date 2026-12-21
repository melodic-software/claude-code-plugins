"""Bundled workflow extraction from the Claude Code JS bundle."""

from __future__ import annotations

import re
from typing import Any

from inventory_lib.brace_map import BraceMap
from inventory_lib.field_resolver import _apply_field, resolve_field
from inventory_lib.js_eval_types import _object_fields
from inventory_lib.js_literals import (
    _ID_START,
    _IDENT,
    _ident_end,
    _skip_ws,
    _split_args,
)
from inventory_lib.js_scope import _binding_value
from inventory_lib.skill_registrations import _NAME_OK, _resolve_object

_WORKFLOW_PUSH = ".bundledWorkflows.push("
_FUNC_HEAD_RE = re.compile(r"function\s+(" + _IDENT + r")\s*\(([^()]*)\)\s*\{")
_REGISTRAR_LOOKBACK = 400
_FUNC_PREFIX_LOOKBACK = 9


def _workflow_registrars(
    src: str, braces: BraceMap
) -> dict[str, tuple[int | None, int | None]]:
    """Find functions pushing onto `bundledWorkflows` and their argument indices."""
    out: dict[str, tuple[int | None, int | None]] = {}
    for m in re.finditer(re.escape(_WORKFLOW_PUSH), src):
        heads = list(
            _FUNC_HEAD_RE.finditer(
                src, max(0, m.start() - _REGISTRAR_LOOKBACK), m.start()
            )
        )
        if not heads:
            continue
        head = heads[-1]
        params = [p.strip() for p in head.group(2).split(",")]
        close = braces.pairs.get(m.end())
        tail = src[
            m.end() : close if close is not None else m.end() + _REGISTRAR_LOOKBACK
        ]
        spreads = [
            params.index(s)
            for s in re.findall(r"\.\.\.(" + _IDENT + r")", tail)
            if s in params
        ]
        opts = re.search(r"(" + _IDENT + r")\?\.disableModelInvocation", tail)
        if opts and opts.group(1) in params:
            opts_i: int | None = params.index(opts.group(1))
        else:
            opts_i = spreads[1] if len(spreads) > 1 else None
        out[head.group(1)] = (spreads[0] if spreads else None, opts_i)
    return out


def _array_titles(src: str, braces: BraceMap, ident: str, at: int) -> list[str] | None:
    v = _binding_value(src, braces, ident, at)
    if v is None or not src.startswith("[", v):
        return None
    titles: list[str] = []
    i = v + 1
    while True:
        i = _skip_ws(src, i, len(src))
        if src.startswith(",", i):
            i += 1
            continue
        if src.startswith("]", i):
            return titles
        close = braces.pairs.get(i) if src.startswith("{", i) else None
        if close is None:
            return None
        title = resolve_field(src, braces, i, "title")
        if title and title["value"]:
            titles.append(title["value"])
        i = close + 1


def _resolve_workflow_meta(
    src: str, braces: BraceMap, args: list[int], meta_i: int | None, at: int
) -> int:
    meta = args[meta_i] if meta_i is not None and meta_i < len(args) else -1
    if meta >= 0 and not src.startswith("{", meta):
        ident = src[meta : _ident_end(src, meta)]
        obj = _resolve_object(src, braces, ident, at)
        meta = obj[0] if obj else -1
    return meta


def _build_workflow_record(
    src: str,
    braces: BraceMap,
    meta: int,
    at: int,
    opts_args: tuple[list[int], int | None],
) -> dict[str, Any] | None:
    args, opts_i = opts_args
    name = resolve_field(src, braces, meta, "name", anchor=at) if meta >= 0 else None
    if not name or not name["value"] or not _NAME_OK.fullmatch(name["value"]):
        return None
    rec: dict[str, Any] = {"name": name["value"], "source": "bundled-workflow"}
    _apply_field(
        rec, "description", resolve_field(src, braces, meta, "description", anchor=at)
    )
    rec["description"] = rec["description"] or ""
    when = resolve_field(src, braces, meta, "whenToUse", anchor=at)
    rec["when_to_use"] = when["value"] if when else None
    _apply_field(
        rec,
        "argument_hint",
        resolve_field(src, braces, meta, "argumentHint", anchor=at),
    )
    phases = _object_fields(src, braces, meta).get("phases")
    if phases and phases[0] == "value" and src[phases[1]] in _ID_START:
        ident = src[phases[1] : _ident_end(src, phases[1])]
        rec["phases"] = _array_titles(src, braces, ident, at)
    rec.update(_workflow_invocation(src, braces, args, opts_i))
    return rec


def extract_bundled_workflows(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Extract bundled workflows keyed by name plus resolution notes."""
    notes: dict[str, Any] = {"registrar": None, "registrar_route": None}
    registrars = _workflow_registrars(src, braces)
    if not registrars:
        notes["error"] = (
            "no function pushes onto bundledWorkflows - build layout changed"
        )
        return {}, notes
    callees = {r: r for r in registrars}
    for r in registrars:
        for alias in re.findall(r"\b" + re.escape(r) + r" as (" + _IDENT + r")\b", src):
            callees[alias] = r
    notes["registrar"] = sorted(registrars)
    notes["registrar_route"] = "push-site"

    out: dict[str, dict[str, Any]] = {}
    seen = 0
    unresolved: list[str] = []
    for callee, target in callees.items():
        meta_i, opts_i = registrars[target]
        for m in re.finditer(r"(?<![\w$.])" + re.escape(callee) + r"\(", src):
            at = m.start()
            if src[max(0, at - _FUNC_PREFIX_LOOKBACK) : at].endswith("function "):
                continue
            seen += 1
            try:
                args = _split_args(src, braces, m.end())
            except (ValueError, IndexError):
                args = []
            meta = _resolve_workflow_meta(src, braces, args, meta_i, at)
            rec = _build_workflow_record(src, braces, meta, at, (args, opts_i))
            if rec is None:
                unresolved.append(f"{callee}(...) at {at}")
                continue
            out[rec["name"]] = rec
    notes["registrations_seen"] = seen
    notes["resolved"] = len(out)
    if unresolved:
        notes["unresolved"] = unresolved
    return out, notes


def _workflow_invocation(
    src: str, braces: BraceMap, args: list[int], opts_i: int | None
) -> dict[str, Any]:
    """Read invocation fields for a bundled workflow registration."""
    rec: dict[str, Any] = {"user_invocable": True, "model_invocable": True}
    if opts_i is None or opts_i >= len(args) or not src.startswith("{", args[opts_i]):
        return rec
    entry = _object_fields(src, braces, args[opts_i]).get("disableModelInvocation")
    if entry is None:
        return rec
    flag_lit = src[entry[1] : entry[1] + 2]
    if entry[0] == "value" and flag_lit in ("!0", "!1"):
        rec["disable_model_invocation"] = flag_lit == "!0"
        rec["model_invocable"] = flag_lit == "!1"
    else:
        rec["disable_model_invocation"] = True
        rec["flag_driven"] = ["disable_model_invocation"]
        rec["model_invocable"] = None
    return rec
