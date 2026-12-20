"""Binary extraction orchestration, parser-reader wiring, and report assembly."""

from __future__ import annotations

import argparse
import platform
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import parser_reader
import transcript_sources
from compare_reports import compare as compare_reports
from docs_crosscheck import build_crosscheck
from registrations import registrations_of

from inventory_lib.binary_bundle import pick_binary, read_bundle
from inventory_lib.brace_map import build_brace_map
from inventory_lib.constants import (
    _BINARY_LANES,
    AGENT_LANE,
    MODS_ROLLOUT_FLAG,
    PLUGIN_LANE,
    TOOL_LANE,
)
from inventory_lib.disk_instructions import (
    builtin_plugin_state,
    custom_config_dir,
    git_toplevel,
    instruction_files,
    managed_policy_dir,
)
from inventory_lib.disk_plugins import scan_config_scope, scan_disk
from inventory_lib.extract_agents_tools import (
    extract_builtin_agents,
    extract_builtin_tools,
)
from inventory_lib.extract_commands import extract_builtin_commands
from inventory_lib.extract_plugins import extract_builtin_plugins
from inventory_lib.extract_skills import extract_bundled_skills, extract_plugin_backed
from inventory_lib.extract_workflows import extract_bundled_workflows
from inventory_lib.integrity import IntegrityInput, evaluate_integrity
from inventory_lib.runtime import resolve_hook, script_path, use_reader


@dataclass(frozen=True)
class _ParserReadRequest:
    src: str
    meta: dict[str, Any]
    spans: list[tuple[int, int]]
    paths: dict[int, str] | None = None


def undetermined_fields(report: dict[str, Any]) -> dict[str, Any]:
    """Summarize fields left null or unresolved across non-internal binary lanes."""
    out: dict[str, list[str]] = {
        "model_invocable_null": [],
        "user_invocable_null": [],
        "description_unresolved": [],
        "argument_hint_unresolved": [],
    }
    for lane, _ in _BINARY_LANES:
        for name, entry in (report.get(lane) or {}).items():
            for rec in registrations_of(entry):
                if rec.get("internal"):
                    continue
                if rec.get("model_invocable") is None:
                    out["model_invocable_null"].append(name)
                if rec.get("user_invocable") is None:
                    out["user_invocable_null"].append(name)
                if rec.get("description_source") == "unresolved":
                    out["description_unresolved"].append(name)
                if rec.get("argument_hint_source") == "unresolved":
                    out["argument_hint_unresolved"].append(name)
    return {k: {"count": len(v), "names": sorted(set(v))} for k, v in out.items()}


def extract_binary(src: str, meta: dict[str, Any]) -> dict[str, Any]:
    """Run all binary extraction lanes and evaluate extraction integrity."""
    brace_fn = resolve_hook("build_brace_map", build_brace_map)
    braces = brace_fn(src)
    meta["brace_pairs"] = len(braces.pairs)
    commands = extract_builtin_commands(src, braces)
    skills, skill_notes = extract_bundled_skills(src, braces)
    workflows, workflow_notes = extract_bundled_workflows(src, braces)
    agents, agent_notes = extract_builtin_agents(src, braces)
    tools, tool_notes = extract_builtin_tools(src, braces)
    plugins, plugin_notes = extract_builtin_plugins(src, braces)
    plugin_notes["mods_flag_in_bundle"] = MODS_ROLLOUT_FLAG in src
    plugin_backed = extract_plugin_backed(src, braces)

    for name, plugin in plugin_backed.items():
        if name in commands:
            commands[name]["plugin_name"] = plugin
            commands[name]["source"] = "plugin-backed-builtin"
        elif name in skills:
            for registration in registrations_of(skills[name]):
                registration["plugin_name"] = plugin
                registration["source"] = "plugin-backed-builtin"

    for name in commands.keys() & skills.keys():
        del commands[name]

    out: dict[str, Any] = {
        "builtin_commands": commands,
        "bundled_skills": skills,
        "bundled_skill_notes": skill_notes,
        "bundled_workflows": workflows,
        "bundled_workflow_notes": workflow_notes,
        AGENT_LANE: agents,
        "builtin_agent_notes": agent_notes,
        TOOL_LANE: tools,
        "builtin_tool_notes": tool_notes,
        PLUGIN_LANE: plugins,
        "builtin_plugin_notes": plugin_notes,
        "plugin_backed": plugin_backed,
    }
    out["integrity"] = evaluate_integrity(
        IntegrityInput(
            src=src,
            commands=commands,
            skills=skills,
            skill_notes=skill_notes,
            plugin_backed=plugin_backed,
            runs_below_floor=int(meta.get("runs_below_floor", 0) or 0),
            workflows=workflows,
            workflow_notes=workflow_notes,
            agents=agents,
            agent_notes=agent_notes,
            tools=tools,
            tool_notes=tool_notes,
            plugins=plugins,
            plugin_notes=plugin_notes,
        )
    )
    out["integrity"]["undetermined"] = undetermined_fields(out)
    return out


def _read_with_parser(
    report: dict[str, Any],
    args: argparse.Namespace,
    req: _ParserReadRequest,
) -> None:
    mode = args.reader
    block: dict[str, Any] = {"name": mode}
    report["reader"] = block
    extract_fn = resolve_hook("extract_binary", extract_binary)
    try:
        reader, info = parser_reader.open_reader(getattr(args, "deps_dir", None))
        with reader:
            started = time.perf_counter()
            unparsed: list[dict[str, Any]] = []
            reader.set_module_paths(req.src, req.paths or {})
            for start, end in req.spans:
                ok, error = reader.parse_module(req.src, start, end)
                if not ok:
                    unparsed.append({"offset": start, "error": error})
            info["parse_seconds"] = round(time.perf_counter() - started, 3)
            baseline = (
                extract_fn(req.src, dict(req.meta)) if mode == "compare" else None
            )
            started = time.perf_counter()
            with use_reader(reader):
                sections = extract_fn(req.src, req.meta)
            info["extract_seconds"] = round(time.perf_counter() - started, 3)
            info["binding_lookups"] = reader.lookups
            info["write_lookups"] = reader.write_lookups
            info["flow_lookups"] = reader.flow_lookups
    except parser_reader.ReaderBrokenError as exc:
        block.update(status="broken", reason=exc.reason, remediation=exc.command)
        report["sources"]["binary"] = {
            "available": False,
            **req.meta,
            "error": f"parser reader broken: {exc}",
        }
        return
    block.update(info, modules=len(req.spans), unparsed=unparsed)
    report.update(sections)
    report["sources"]["binary"] = {"available": True, **req.meta}
    problems: list[str] = []
    if unparsed:
        problems.append(
            f"parser reader: {len(unparsed)} of {len(req.spans)} bundle modules do not "
            "parse, so the parser cannot answer for them"
        )
    if baseline is not None:
        block["compare"] = compare_reports(baseline, sections)
        if block["compare"]["failed"]:
            problems.append(
                f"reader compare: {block['compare']['disallowed']} value(s) differ "
                "between the regex and parser readers (value->value)"
            )
    block["status"] = "broken" if problems else "ok"
    if problems:
        report["integrity"]["problems"].extend(problems)
        report["integrity"]["status"] = "broken"


def _populate_binary_section(report: dict[str, Any], args: argparse.Namespace) -> None:
    binary, how = pick_binary(args.binary)
    reader = getattr(args, "reader", "regex")
    if binary is None:
        report["sources"]["binary"] = {"available": False, "reason": how}
        return
    spans: list[tuple[int, int]] | None = [] if reader != "regex" else None
    paths: dict[int, str] = {}
    src, meta = read_bundle(binary, spans, paths)
    meta["selected_by"] = how
    if src is None:
        report["sources"]["binary"] = {"available": False, **meta}
        return
    if spans is None:
        extract_fn = resolve_hook("extract_binary", extract_binary)
        report.update(extract_fn(src, meta))
        report["sources"]["binary"] = {"available": True, **meta}
        return
    _read_with_parser(
        report,
        args,
        _ParserReadRequest(src=src, meta=meta, spans=spans, paths=paths),
    )


def _populate_disk_section(report: dict[str, Any], args: argparse.Namespace) -> None:
    inv_script = str(script_path(Path(__file__).resolve().parents[1] / "inventory.py"))
    lookup = transcript_sources.lookup_report(
        args.sources_file,
        transcript_sources.retry_argv(inv_script, args.argv),
        args.diagnostics_dir,
    )
    root = (
        Path(args.config_dir)
        if args.config_dir
        else transcript_sources.first_local_config_dir(lookup.sources)
    )
    report["header"] = lookup.header
    report["sources"]["disk"] = {"available": True}
    report["disk"] = scan_disk(root)

    project_root = Path(args.project_dir) if args.project_dir else Path.cwd()
    project_claude = project_root / ".claude"
    report["project"] = {
        "root": str(project_root),
        "present": project_claude.is_dir(),
        "components": scan_config_scope(project_claude)
        if project_claude.is_dir()
        else {},
    }
    managed_fn = resolve_hook("managed_policy_dir", managed_policy_dir)
    report["instruction_files"] = instruction_files(
        git_toplevel(project_root), root, Path.home(), managed_fn()
    )
    if PLUGIN_LANE in report:
        report["builtin_plugin_state"] = builtin_plugin_state(
            report[PLUGIN_LANE],
            root,
            project_root,
            report["builtin_plugin_notes"].get("mods_flag_in_bundle"),
            custom_config_dir(args.config_dir, lookup.sources, root),
        )


def build_report(args: argparse.Namespace) -> dict[str, Any]:
    """Build the full inventory report combining binary, docs, and disk evidence."""
    report: dict[str, Any] = {
        "schema": 1,
        "host": {
            "platform": platform.system(),
            "python": platform.python_version(),
        },
        "sources": {},
    }
    if not args.disk_only:
        _populate_binary_section(report, args)
    if getattr(args, "docs", False):
        report["docs_crosscheck"] = build_crosscheck(
            report,
            docs_file=args.docs_file,
            changelog_file=args.changelog_file,
            tools_file=getattr(args, "tools_docs_file", None),
        )
    if not args.binary_only:
        _populate_disk_section(report, args)
    return report
