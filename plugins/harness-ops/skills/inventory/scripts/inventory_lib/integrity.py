"""Per-lane extraction integrity checks and canary verification."""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any

from inventory_lib.binary_bundle import detect_cli_version
from inventory_lib.constants import (
    AGENT_CANARY,
    AGENT_LANE,
    CANARY_COMMANDS,
    KNOWN_REGISTRAR_EXPORTS,
    LANES,
    MIN_COMMAND_YIELD,
    MIN_RUN_BYTES,
    PLUGIN_BACKED_CANARY,
    PLUGIN_CANARY,
    PLUGIN_LANE,
    TOOL_CANARY,
    TOOL_LANE,
    VALIDATED_AGAINST,
    WORKFLOW_CANARY,
    WORKFLOW_LANE,
)
from inventory_lib.extract_commands import _TYPE_RE
from inventory_lib.js_literals import _IDENT

_REGISTRAR_EXPORT_MAP_RE = re.compile(r"\b(register[A-Z][A-Za-z]*)\s*:\(\)=>")
_REGISTRAR_ESM_RE = re.compile(
    r"\b" + _IDENT + r" as (register[A-Z][A-Za-z]*(?:Skill|Command|Agent))\b"
)
_REGISTRAR_NOUN_RE = re.compile(r"(Skill|Command|Agent)")
_INTEGRITY_EXTRA_KEYS = frozenset(
    {
        "plugin_backed",
        "runs_below_floor",
        "workflows",
        "workflow_notes",
        "agents",
        "agent_notes",
        "tools",
        "tool_notes",
        "plugins",
        "plugin_notes",
    }
)


@dataclass(frozen=True)
class IntegrityInput:
    src: str
    commands: dict[str, Any]
    skills: dict[str, Any]
    skill_notes: dict[str, Any]
    plugin_backed: dict[str, str] | None = None
    runs_below_floor: int = 0
    workflows: dict[str, Any] | None = None
    workflow_notes: dict[str, Any] | None = None
    agents: dict[str, Any] | None = None
    agent_notes: dict[str, Any] | None = None
    tools: dict[str, Any] | None = None
    tool_notes: dict[str, Any] | None = None
    plugins: dict[str, Any] | None = None
    plugin_notes: dict[str, Any] | None = None


def _lane_status(problems: list[str], advisories: list[str]) -> str:
    return "broken" if problems else ("degraded" if advisories else "ok")


def _check_cli_version(src: str, top_advisories: list[str]) -> str | None:
    version = detect_cli_version(src)
    if version is None:
        top_advisories.append(
            "could not read a CLI version from the bundle; drift against the last "
            f"validated build {VALIDATED_AGAINST} cannot be checked"
        )
    elif version != VALIDATED_AGAINST:
        top_advisories.append(
            f"cli {version} differs from the last validated build {VALIDATED_AGAINST}; "
            "counts are believed, not verified - re-run the skill's evals to revalidate"
        )
    return version


def _check_commands_lane(
    src: str, commands: dict[str, Any], lane: dict[str, Any]
) -> tuple[int, float]:
    missing = [c for c in CANARY_COMMANDS if c not in commands]
    if missing:
        lane["problems"].append(
            f"canary commands absent: {', '.join(missing)} - extraction is broken, "
            "not merely drifted"
        )
    type_tokens = len(_TYPE_RE.findall(src))
    yield_ratio = (len(commands) / type_tokens) if type_tokens else 0.0
    if type_tokens and yield_ratio < MIN_COMMAND_YIELD:
        lane["problems"].append(
            f"resolved {len(commands)} commands from {type_tokens} type tokens "
            f"({yield_ratio:.0%}); the brace reader is not resolving enclosing objects"
        )
    return type_tokens, yield_ratio


def _check_skills_lane(inp: IntegrityInput, lane: dict[str, Any]) -> set[str]:
    found_registrars = set(_REGISTRAR_EXPORT_MAP_RE.findall(inp.src))
    found_registrars |= set(_REGISTRAR_ESM_RE.findall(inp.src))
    registrar_like = {r for r in found_registrars if _REGISTRAR_NOUN_RE.search(r)}
    unknown = sorted(registrar_like - KNOWN_REGISTRAR_EXPORTS)
    if unknown:
        lane["advisories"].append(
            "unrecognized registrar-shaped exports: "
            + ", ".join(unknown)
            + " - a new registration path may exist and this run may under-report"
        )
    seen = inp.skill_notes.get("registrations_seen")
    resolved = inp.skill_notes.get("resolved")
    dynamic = inp.skill_notes.get("dynamic_roster", 0)
    if isinstance(seen, int) and isinstance(resolved, int):
        gap = seen - resolved - (dynamic if isinstance(dynamic, int) else 0)
        if gap > 0:
            lane["advisories"].append(
                f"{gap} bundled-skill registration(s) used a computed name and "
                "were not resolved; the bundled-skill list is a floor, not a total"
            )
    if isinstance(dynamic, int) and dynamic > 0:
        lane["advisories"].append(
            f"{dynamic} registration(s) register a dynamic roster (a loop over a "
            "table); those names are not enumerable statically and the "
            "bundled-skill list is a floor, not a total"
        )
    if not inp.skills:
        lane["problems"].append(
            "no bundled skills resolved - the registrar lookup failed"
        )
    if inp.runs_below_floor > 0:
        lane["advisories"].append(
            f"{inp.runs_below_floor} registration literal(s) sit in printable runs shorter "
            f"than the {MIN_RUN_BYTES}-byte floor and were not read; the bundled-skill "
            "list (and possibly the command list) is a floor, not a total"
        )
    return registrar_like


def _check_workflows_lane(
    workflows: dict[str, Any],
    workflow_notes: dict[str, Any] | None,
    lane: dict[str, Any],
) -> None:
    wnotes = workflow_notes or {}
    if wnotes.get("error"):
        lane["problems"].append(wnotes["error"])
    missing_flows = [w for w in WORKFLOW_CANARY if w not in workflows]
    if missing_flows and not wnotes.get("error"):
        lane["problems"].append(
            f"canary bundled workflow(s) absent: {', '.join(missing_flows)} - the "
            "workflow scan resolved nothing it should have"
        )
    if wnotes.get("unresolved"):
        lane["advisories"].append(
            f"{len(wnotes['unresolved'])} bundled-workflow registration(s) did not "
            "resolve a name; the bundled-workflow list is a floor, not a total"
        )


def _check_named_lane(
    payload: dict[str, Any],
    lane_notes: dict[str, Any] | None,
    canary: tuple[str, ...],
    noun: str,
    lane: dict[str, Any],
) -> None:
    lnotes = lane_notes or {}
    if not payload:
        lane["problems"].append(
            f"no {noun} definition resolved - the {noun} scan found nothing"
        )
    else:
        missing_names = [c for c in canary if c not in payload]
        if missing_names:
            lane["problems"].append(
                f"canary {noun}(s) absent: {', '.join(missing_names)} - the scan "
                "resolved nothing it should have"
            )
    if lnotes.get("unresolved_names"):
        lane["advisories"].append(
            f"{len(lnotes['unresolved_names'])} {noun} definition(s) did not "
            f"resolve a name; the {noun} list is a floor, not a total"
        )


def _check_plugins_lane(
    plugins: dict[str, Any],
    plugin_notes: dict[str, Any] | None,
    lane: dict[str, Any],
) -> None:
    pnotes = plugin_notes or {}
    if pnotes.get("error"):
        lane["problems"].append(pnotes["error"])
    elif not plugins:
        lane["problems"].append(
            "no built-in plugin registration resolved - the plugin scan found nothing"
        )
    else:
        missing_plugins = [c for c in PLUGIN_CANARY if c not in plugins]
        if missing_plugins:
            lane["problems"].append(
                f"canary built-in plugin(s) absent: {', '.join(missing_plugins)} - "
                "the scan resolved nothing it should have"
            )
    if plugins and not pnotes.get("loader_found"):
        lane["advisories"].append(
            "the built-in plugin loader was not located; every plugin's load "
            "condition is unknown"
        )
    if pnotes.get("unresolved_names"):
        lane["advisories"].append(
            f"{len(pnotes['unresolved_names'])} built-in plugin registration(s) did "
            "not resolve a name; the built-in plugin list is a floor, not a total"
        )
    if pnotes.get("loaded_not_registered"):
        lane["advisories"].append(
            "the loader requires plugin(s) no registration was resolved for: "
            + ", ".join(pnotes["loaded_not_registered"])
            + "; the built-in plugin list is a floor, not a total"
        )
    if pnotes.get("duplicate_registrations"):
        lane["advisories"].append(
            "built-in plugin name(s) registered more than once; only the first "
            "registration is reported: "
            + ", ".join(sorted(set(pnotes["duplicate_registrations"])))
        )
    if pnotes.get("registered_not_loaded"):
        lane["advisories"].append(
            "registration(s) the loader never requires: "
            + ", ".join(pnotes["registered_not_loaded"])
            + "; they are not proven live, carry `in_loader: false`, and are "
            "left out of overlap detection"
        )
    partial = sorted(n for n, r in plugins.items() if r.get("partial"))
    if partial:
        lane["advisories"].append(
            "built-in plugin(s) with fields or components this read could not "
            "resolve: " + ", ".join(partial) + "; their component lists are floors"
        )


def _rollup_lane_statuses(
    present: tuple[str, ...],
    lanes: dict[str, dict[str, Any]],
    top_advisories: list[str],
) -> tuple[list[str], list[str]]:
    problems: list[str] = []
    advisories: list[str] = list(top_advisories)
    for lane in present:
        lanes[lane]["status"] = _lane_status(
            lanes[lane]["problems"], lanes[lane]["advisories"]
        )
    all_broken = all(lanes[lane]["status"] == "broken" for lane in present)
    for lane in present:
        entry = lanes[lane]
        if entry["status"] == "broken" and all_broken:
            problems.extend(f"{lane}: {p}" for p in entry["problems"])
        elif entry["status"] == "broken":
            advisories.extend(
                f"{lane} lane broken: {p} (its counts are not reportable; the other "
                "lanes' counts stand)"
                for p in entry["problems"]
            )
        advisories.extend(f"{lane}: {a}" for a in entry["advisories"])
    return problems, advisories


def evaluate_integrity(inp: IntegrityInput) -> dict[str, Any]:
    """Evaluate per-lane extraction integrity and roll up top-level status."""
    present = LANES + tuple(
        lane
        for lane, payload in (
            (WORKFLOW_LANE, inp.workflows),
            (AGENT_LANE, inp.agents),
            (TOOL_LANE, inp.tools),
            (PLUGIN_LANE, inp.plugins),
        )
        if payload is not None
    )
    lanes: dict[str, dict[str, Any]] = {
        lane: {"status": "ok", "problems": [], "advisories": []} for lane in present
    }
    top_advisories: list[str] = []
    version = _check_cli_version(inp.src, top_advisories)
    type_tokens, yield_ratio = _check_commands_lane(
        inp.src, inp.commands, lanes["builtin_commands"]
    )
    registrar_like = _check_skills_lane(inp, lanes["bundled_skills"])

    if inp.plugin_backed is not None:
        missing_backed = [c for c in PLUGIN_BACKED_CANARY if c not in inp.plugin_backed]
        if missing_backed:
            lanes["plugin_backed"]["problems"].append(
                f"canary plugin-backed built-in(s) absent: {', '.join(missing_backed)} - "
                "the pluginName scan resolved nothing it should have"
            )
    if inp.workflows is not None:
        _check_workflows_lane(inp.workflows, inp.workflow_notes, lanes[WORKFLOW_LANE])
    if inp.agents is not None:
        _check_named_lane(
            inp.agents,
            inp.agent_notes,
            AGENT_CANARY,
            "built-in agent",
            lanes[AGENT_LANE],
        )
        if inp.agents and not (inp.agent_notes or {}).get("roster_found"):
            lanes[AGENT_LANE]["advisories"].append(
                "the default agent roster was not located; every agent reads roster "
                "`absent`, so which agents a default session registers is unknown"
            )
    if inp.tools is not None:
        _check_named_lane(
            inp.tools, inp.tool_notes, TOOL_CANARY, "built-in tool", lanes[TOOL_LANE]
        )
    if inp.plugins is not None:
        _check_plugins_lane(inp.plugins, inp.plugin_notes, lanes[PLUGIN_LANE])

    problems, advisories = _rollup_lane_statuses(present, lanes, top_advisories)
    return {
        "status": _lane_status(problems, advisories),
        "lanes": lanes,
        "cli_version": version,
        "validated_against": VALIDATED_AGAINST,
        "command_yield": round(yield_ratio, 3),
        "type_tokens": type_tokens,
        "registrars_seen": sorted(registrar_like),
        "registrar_route": inp.skill_notes.get("registrar_route"),
        "problems": problems,
        "advisories": advisories,
    }


def check_integrity(
    src: str,
    commands: dict[str, Any],
    *extra_pos: Any,
    **extra_kw: Any,
) -> dict[str, Any]:
    """Compatibility entrypoint accepting legacy positional/keyword arguments."""
    pos_names = (
        "skills",
        "skill_notes",
        "plugin_backed",
        "runs_below_floor",
        "workflows",
        "workflow_notes",
    )
    if len(extra_pos) > len(pos_names):
        raise TypeError("check_integrity received too many positional arguments")
    merged: dict[str, Any] = dict(extra_kw)
    for name, value in zip(pos_names, extra_pos, strict=False):
        if name in merged:
            raise TypeError(
                f"check_integrity got multiple values for argument '{name}'"
            )
        merged[name] = value
    missing = [key for key in ("skills", "skill_notes") if key not in merged]
    if missing:
        raise TypeError(
            f"check_integrity missing required arguments: {', '.join(missing)}"
        )
    unknown = set(merged) - _INTEGRITY_EXTRA_KEYS - {"skills", "skill_notes"}
    if unknown:
        raise TypeError(f"unexpected keyword arguments: {', '.join(sorted(unknown))}")
    return evaluate_integrity(
        IntegrityInput(
            src=src,
            commands=commands,
            skills=merged["skills"],
            skill_notes=merged["skill_notes"],
            plugin_backed=merged.get("plugin_backed"),
            runs_below_floor=merged.get("runs_below_floor", 0),
            workflows=merged.get("workflows"),
            workflow_notes=merged.get("workflow_notes"),
            agents=merged.get("agents"),
            agent_notes=merged.get("agent_notes"),
            tools=merged.get("tools"),
            tool_notes=merged.get("tool_notes"),
            plugins=merged.get("plugins"),
            plugin_notes=merged.get("plugin_notes"),
        )
    )
