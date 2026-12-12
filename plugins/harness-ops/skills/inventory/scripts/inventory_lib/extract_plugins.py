"""Built-in plugin registration discovery and record assembly."""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any

from inventory_lib.brace_map import BraceMap, _chunk_span
from inventory_lib.field_resolver import _apply_field
from inventory_lib.js_literals import _IDENT
from inventory_lib.js_object_walk import (
    _frontmatter,
    _merged_fields,
    _merged_flag,
    _merged_string,
    _MergeOptions,
    _object_keys,
    _string_of,
)
from inventory_lib.js_scope import (
    _chunk_imports,
    _export_index,
    _function_block,
)
from inventory_lib.plugin_components import (
    _plugin_commands,
    _plugin_manifest,
    _plugin_skills,
)
from inventory_lib.plugin_loader_guards import (
    _PLUGIN_ALIAS_RE,
    _PLUGIN_REGISTRAR_RE,
    _builtin_plugin_loader,
    _called_functions,
    _gate_flags,
)

_IMPORT_BRACES_RE = re.compile(r"import\{([^{}]*)\}")
_MARKETPLACE_TMPL_RE = re.compile(r"`\$\{" + _IDENT + r"\}@\$\{(" + _IDENT + r")\}`")
_DEFAULT_ENABLED_RE = re.compile(r"\.defaultEnabled\?\?(!0|!1|[\w$]+)")
_EMBEDDED_AGENT_OR_CMD_RE = re.compile(r"(agents|commands)/([^/]+)\.md$")
_EMBEDDED_SKILL_RE = re.compile(r"(skills)/([^/]+)/SKILL\.md$")
_PARAM_IDENT_RE = re.compile(_IDENT + r"(?=\s*[,}])")
_NAME_SAMPLE_LOOKAHEAD = 32


@dataclass(frozen=True)
class _PluginContext:
    src: str
    braces: BraceMap
    loader: dict[str, dict[str, Any]]
    callees: list[str]
    marketplace: str | None
    default_rule: bool
    aliases: dict[str, set[str]]


def _plugin_registrations(
    src: str,
) -> tuple[list[tuple[str, int]], list[re.Match[str]]]:
    registrars = [
        (m.group(1), _chunk_span(src, m.start())[0])
        for m in _PLUGIN_REGISTRAR_RE.finditer(src)
    ]
    if not registrars:
        return [], []
    exported = {
        exp
        for exp, homes in _export_index(src).items()
        for home, local in homes
        if (local, home) in registrars
    }
    local_names = {name for name, _ in registrars} | exported
    for m in _IMPORT_BRACES_RE.finditer(src):
        for part in m.group(1).split(","):
            exp, _, local = part.strip().partition(" as ")
            if local and exp.strip() in exported:
                local_names.add(local.strip())
    call_re = re.compile(
        r"(?<![\w$.])(" + "|".join(sorted(map(re.escape, local_names))) + r")\(\{"
    )
    calls = []
    for m in call_re.finditer(src):
        lo, hi = _chunk_span(src, m.start())
        callee = m.group(1)
        if (callee, lo) in registrars or (
            _chunk_imports(src, lo, hi).get(callee) in exported
        ):
            calls.append(m)
    return registrars, calls


def _discover_marketplace_and_default(
    src: str, braces: BraceMap, registrars: list[tuple[str, int]]
) -> tuple[str | None, bool]:
    walkers: set[tuple[int, int]] = set()
    helpers: set[tuple[int, int]] = set()
    for _, home in registrars:
        chunk_lo, end = _chunk_span(src, home)
        for m in re.finditer(re.escape(".builtinPlugins"), src[home:end]):
            block = _function_block(src, braces, home + m.start())
            if block:
                walkers.add(block)
                helpers.update(_called_functions(src, braces, block, (chunk_lo, end)))
    found: set[str | None] = set()
    defaults: set[str] = set()
    for lo_, hi_ in walkers:
        for m in _MARKETPLACE_TMPL_RE.finditer(src[lo_:hi_]):
            found.add(_string_of(src, braces, m.group(1), lo_ + m.start()))
    for lo_, hi_ in walkers | helpers:
        defaults.update(_DEFAULT_ENABLED_RE.findall(src[lo_:hi_]))
    marketplace = found.pop() if len(found) == 1 else None
    return marketplace, defaults == {"!0"}


def _populate_plugin_gates(
    ctx: _PluginContext,
    fields: dict[str, tuple[int, str, int]],
    rec: dict[str, Any],
    partial: list[str],
    *,
    complete: bool,
) -> None:
    default = _merged_flag(ctx.src, fields, "defaultEnabled")
    if default is not None:
        rec["default_enabled"], rec["default_enabled_source"] = default, "literal"
    elif "defaultEnabled" in fields or not complete or not ctx.default_rule:
        rec["default_enabled"], rec["default_enabled_source"] = None, "unresolved"
        partial.append("default_enabled")
    else:
        rec["default_enabled"], rec["default_enabled_source"] = True, "absent-default"
    for key, out_key in (
        ("enabledFromPolicyOnly", "enabled_from_policy_only"),
        ("enabledFromTrustedSettingsOnly", "enabled_from_trusted_settings_only"),
    ):
        flag = _merged_flag(ctx.src, fields, key)
        if flag is None and (key in fields or not complete):
            partial.append(out_key)
        elif flag is None:
            flag = False
        rec[out_key] = flag
    gate = fields.get("isAvailable")
    rec["gated"] = gate is not None if (gate is not None or complete) else None
    if rec["gated"] is None:
        partial.append("gated")
    if gate is None:
        rec["gate_flags"] = [] if complete else None
    else:
        rec["gate_flags"] = (
            _gate_flags(ctx.src, ctx.braces, gate[2]) if gate[1] == "value" else None
        )
    if rec["gate_flags"] is None or any(
        f["default"] is None for f in rec["gate_flags"]
    ):
        partial.append("gate_flags")


def _ingest_manifest_files(
    manifest: dict[str, Any],
    buckets: dict[str, list[dict[str, Any]]],
    partial: list[str],
) -> None:
    for path, text in sorted(manifest["files"].items()):
        kind = _EMBEDDED_AGENT_OR_CMD_RE.match(path) or _EMBEDDED_SKILL_RE.match(path)
        if not kind:
            continue
        fm = _frontmatter(text or "")
        entry = {
            "name": fm.get("name") or kind.group(2),
            "name_source": "frontmatter" if fm.get("name") else "file-name",
            "description": fm.get("description"),
            "description_source": (
                "frontmatter" if fm.get("description") else "unresolved"
            ),
            "file": path,
            "source": "embedded-file",
        }
        incomplete_entry = (
            text is None
            or entry["name_source"] != "frontmatter"
            or entry["description_source"] != "frontmatter"
        )
        if incomplete_entry:
            partial.append(kind.group(1))
        buckets[kind.group(1)].append(entry)


def _ingest_manifest_into_record(
    ctx: _PluginContext,
    span: tuple[int, int],
    manifest: dict[str, Any],
    buckets: dict[str, list[dict[str, Any]]],
    partial: list[str],
) -> Any:
    if not manifest["files_complete"]:
        partial.extend(("agents", "commands", "skills"))
    _ingest_manifest_files(manifest, buckets, partial)
    if manifest["calls"] is None:
        partial.append("commands")
    elif "command.register" in manifest["calls"]:
        registered, ok = _plugin_commands(ctx.src, ctx.braces, span[0], span[1])
        buckets["commands"].extend(registered)
        if not ok or not registered:
            partial.append("commands")
    return manifest["hooks"]


def _populate_plugin_components(
    ctx: _PluginContext,
    span: tuple[int, int],
    fields: dict[str, tuple[int, str, int]],
    rec: dict[str, Any],
    flags: tuple[bool, bool],
) -> list[str]:
    lo, hi = span
    complete, deferred = flags
    partial: list[str] = []
    skills_entry = fields.get("skills")
    if skills_entry and skills_entry[1] == "value":
        skills, ok = _plugin_skills(
            ctx.src, ctx.braces, skills_entry[2], deferred=deferred
        )
        if not ok:
            partial.append("skills")
    else:
        skills = []
        if skills_entry or not complete:
            partial.append("skills")

    manifest, _ = _plugin_manifest(ctx.src, ctx.braces, lo, hi)
    buckets: dict[str, list[dict[str, Any]]] = {
        "agents": [],
        "commands": [],
        "skills": skills,
    }
    hooks_module = "hooksModule" in fields
    rec["hook_events"] = [] if complete and not hooks_module else None
    if manifest is None and (hooks_module or not complete):
        partial.extend(("agents", "commands", "skills"))
    elif manifest is not None:
        rec["hook_events"] = _ingest_manifest_into_record(
            ctx, span, manifest, buckets, partial
        )
    if rec["hook_events"] is None:
        partial.append("hook_events")
    rec["skills"] = buckets["skills"]
    rec["agents"] = buckets["agents"]
    rec["commands"] = buckets["commands"]
    return partial


def _populate_plugin_hooks_and_mcp(
    ctx: _PluginContext,
    fields: dict[str, tuple[int, str, int]],
    rec: dict[str, Any],
    partial: list[str],
    *,
    complete: bool,
) -> None:
    rec["hooks_module"] = "hooksModule" in fields or (False if complete else None)
    rec["user_config"] = "userConfig" in fields or (False if complete else None)
    classic = fields.get("hooks")
    classic_read = True
    if classic and classic[1] == "value" and ctx.src.startswith("{", classic[2]):
        rec["classic_hooks"], classic_read = _object_keys(
            ctx.src, ctx.braces, classic[2]
        )
    else:
        rec["classic_hooks"] = None if classic is None else "unresolved"
    mcp = fields.get("mcpServers")
    rec["mcp_servers"] = None if mcp is None else mcp[1]
    partial.extend(k for k in ("hooks_module", "user_config") if rec[k] is None)
    if not complete:
        partial.extend(k for k in ("classic_hooks", "mcp_servers") if rec[k] is None)
    if rec["classic_hooks"] == "unresolved" or not classic_read:
        partial.append("classic_hooks")


def _build_plugin_record(
    ctx: _PluginContext,
    call: re.Match[str],
    named: dict[str, Any],
    fields: dict[str, tuple[int, str, int]],
    flags: tuple[bool, bool],
) -> dict[str, Any]:
    complete, _deferred = flags
    name = named["value"]
    span = _chunk_span(ctx.src, call.start())
    rec: dict[str, Any] = {
        "name": name,
        "name_source": named["source"],
        "id": f"{name}@{ctx.marketplace}" if ctx.marketplace else None,
        "aliases": sorted(ctx.aliases.get(name, ())),
        "source": "builtin-plugin",
    }
    partial: list[str] = []
    if rec["id"] is None:
        partial.append("id")
    _apply_field(
        rec,
        "description",
        _merged_string(ctx.src, ctx.braces, fields, "description"),
    )
    _apply_field(rec, "version", _merged_string(ctx.src, ctx.braces, fields, "version"))
    for key in ("description", "version"):
        if rec[f"{key}_source"] == "absent" and not complete:
            rec[f"{key}_source"] = "unresolved"
        if rec[f"{key}_source"] == "unresolved":
            partial.append(key)
    load = ctx.loader.get(name)
    rec["load"] = load["load"] if load else None
    rec["load_guards"] = load["load_guards"] if load else None
    rec["in_loader"] = (load is not None) if ctx.callees else None
    if rec["in_loader"] and rec["load"] is None:
        partial.append("load")
    _populate_plugin_gates(ctx, fields, rec, partial, complete=complete)
    partial.extend(_populate_plugin_components(ctx, span, fields, rec, flags))
    _populate_plugin_hooks_and_mcp(ctx, fields, rec, partial, complete=complete)
    rec["partial"] = sorted(set(partial))
    return rec


def _classify_unreadable_plugin_call(
    src: str,
    name_entry: tuple[int, str, int] | None,
    open_i: int,
    *,
    complete: bool,
) -> tuple[str, str]:
    if name_entry is None:
        return ("skipped", "") if complete else ("unresolved", f"spread at {open_i}")
    text = src[name_entry[2] : name_entry[2] + _NAME_SAMPLE_LOOKAHEAD]
    ident = _PARAM_IDENT_RE.match(text)
    if ident and len(ident.group(0)) == 1:
        return "factory", ""
    return "unresolved", text.split(",")[0]


def extract_builtin_plugins(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Extract built-in plugins keyed by name plus resolution notes."""
    notes: dict[str, Any] = {"registrar_route": "builtinPlugins.set"}
    loader, callees = _builtin_plugin_loader(src, braces)
    notes["loader_found"] = bool(callees)
    registrars, calls = _plugin_registrations(src)
    notes["registrars"] = sorted({name for name, _ in registrars})
    if not registrars:
        notes["error"] = (
            "no function stores a plugin in `builtinPlugins` - the built-in "
            "plugin registrar was not found"
        )
        return {}, notes

    marketplace, default_rule = _discover_marketplace_and_default(
        src, braces, registrars
    )
    notes["marketplace"] = marketplace
    notes["default_enabled_rule_found"] = default_rule
    aliases: dict[str, set[str]] = {}
    for m in _PLUGIN_ALIAS_RE.finditer(src):
        aliases.setdefault(m.group(2), set()).add(m.group(1))
    ctx = _PluginContext(
        src=src,
        braces=braces,
        loader=loader,
        callees=callees,
        marketplace=marketplace,
        default_rule=default_rule,
        aliases=aliases,
    )

    out: dict[str, dict[str, Any]] = {}
    unresolved: list[str] = []
    factories = 0
    for call in calls:
        open_i = call.end() - 1
        deferred = _function_block(src, braces, call.start()) is not None
        fields, complete = _merged_fields(
            src, braces, open_i, _MergeOptions(deferred=deferred)
        )
        name_entry = fields.get("name")
        named = (
            _merged_string(src, braces, fields, "name")
            if name_entry is not None
            else None
        )
        if not named or named["source"] not in ("literal", "constant"):
            kind, detail = _classify_unreadable_plugin_call(
                src, name_entry, open_i, complete=complete
            )
            if kind == "skipped":
                notes["same_identifier_calls_skipped"] = (
                    notes.get("same_identifier_calls_skipped", 0) + 1
                )
            elif kind == "factory":
                factories += 1
            else:
                unresolved.append(detail)
            continue
        rec = _build_plugin_record(ctx, call, named, fields, (complete, deferred))
        name = rec["name"]
        if name in out:
            notes.setdefault("duplicate_registrations", []).append(name)
            out[name]["partial"] = sorted({*out[name]["partial"], "registration"})
            continue
        out[name] = rec

    notes["registrations_seen"] = len(calls)
    notes["resolved"] = len(out)
    notes["floors"] = ["aliases", "gate_flags"]
    if factories:
        notes["factory_registrations"] = factories
    if unresolved:
        notes["unresolved_names"] = sorted(set(unresolved))
    notes["loader_callees"] = callees
    notes["loaded_not_registered"] = sorted(set(loader) - set(out))
    notes["registered_not_loaded"] = sorted(set(out) - set(loader)) if callees else []
    return out, notes
