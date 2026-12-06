#!/usr/bin/env python3
"""Enumerate the Claude Code ecosystem on this machine.

Emits one JSON document describing what this machine can actually invoke:
built-in CLI commands, bundled skills, and every installed plugin component.

Two independent evidence sources, never conflated in the output:

  binary  - the shipped Claude Code executable (read-only).
  disk    - settings, marketplaces, and plugin trees under the config dir.
"""

from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path

_LIB_DIR = Path(__file__).resolve().parents[3] / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))

import parser_reader  # noqa: E402
import transcript_sources  # noqa: E402
from compare_reports import compare as compare_reports  # noqa: E402
from docs_crosscheck import build_crosscheck  # noqa: E402
from inventory_lib.binary_bundle import (  # noqa: E402
    _GRAPH_TRAILER,
    _graph_modules,
    _graph_sources,
    candidate_binaries,
    detect_cli_version,
    detect_container,
    pick_binary,
    read_bundle,
)
from inventory_lib.binary_report import (  # noqa: E402
    build_report,
    extract_binary,
    undetermined_fields,
)
from inventory_lib.brace_map import (  # noqa: E402
    BraceMap,
    _chunk_span,
    _chunk_starts,
    build_brace_map,
)
from inventory_lib.cli import _emit, main  # noqa: E402
from inventory_lib.constants import (  # noqa: E402
    AGENT_CANARY,
    AGENT_LANE,
    AGENT_NAME_RE,
    BUILTIN_STATE_CAVEATS,
    BUNDLE_MARKERS,
    CANARY_COMMANDS,
    INTERNAL_NAMES,
    KNOWN_REGISTRAR_EXPORTS,
    LANES,
    MIN_COMMAND_YIELD,
    MIN_PYTHON,
    MIN_RUN_BYTES,
    MODS_ROLLOUT_FLAG,
    MODULE_RUN_RE,
    PLUGIN_BACKED_CANARY,
    PLUGIN_CANARY,
    PLUGIN_COMPONENTS,
    PLUGIN_LANE,
    REGISTRATION_TOKEN_RE,
    RUN_RE,
    SHORT_IDENT_LOCALITY_BYTES,
    SHORT_VALUE_LOCALITY_BYTES,
    SKILL_STATES,
    TOOL_CANARY,
    TOOL_LANE,
    TOOL_NAME_RE,
    VALIDATED_AGAINST,
    WORKFLOW_CANARY,
    WORKFLOW_LANE,
)
from inventory_lib.disk_instructions import (  # noqa: E402
    builtin_plugin_state,
    custom_config_dir,
    git_toplevel,
    global_config_path,
    instruction_files,
    managed_policy_dir,
)
from inventory_lib.disk_plugins import (  # noqa: E402
    _manifest_paths,
    _scan_component,
    scan_config_scope,
    scan_disk,
    scan_installed,
    scan_marketplace,
    scan_plugin,
)
from inventory_lib.extract_agents_tools import (  # noqa: E402
    extract_builtin_agents,
    extract_builtin_tools,
    resolve_tool_ident,
)
from inventory_lib.extract_commands import (  # noqa: E402
    command_invocability,
    extract_builtin_commands,
)
from inventory_lib.extract_plugins import extract_builtin_plugins  # noqa: E402
from inventory_lib.extract_skills import (  # noqa: E402
    extract_bundled_skills,
    extract_plugin_backed,
)
from inventory_lib.extract_workflows import extract_bundled_workflows  # noqa: E402
from inventory_lib.field_resolver import resolve_field  # noqa: E402
from inventory_lib.integrity import check_integrity  # noqa: E402
from inventory_lib.runtime import bind_facade, use_reader  # noqa: E402
from inventory_lib.skill_registrations import (  # noqa: E402
    _nearest_binding,
    build_const_index,
    discover_registrar,
    discover_registrar_route,
    read_invocation_fields,
    resolve_name_ident,
    skill_invocability,
)
from inventory_lib.skills_index import skills_index  # noqa: E402
from registrations import registrations_of  # noqa: E402

_PARSER: parser_reader.ParserReader | None = None
bind_facade(sys.modules[__name__])

__all__ = [
    "AGENT_CANARY",
    "AGENT_LANE",
    "AGENT_NAME_RE",
    "BUILTIN_STATE_CAVEATS",
    "BUNDLE_MARKERS",
    "CANARY_COMMANDS",
    "INTERNAL_NAMES",
    "KNOWN_REGISTRAR_EXPORTS",
    "LANES",
    "MIN_COMMAND_YIELD",
    "MIN_PYTHON",
    "MIN_RUN_BYTES",
    "MODS_ROLLOUT_FLAG",
    "MODULE_RUN_RE",
    "PLUGIN_BACKED_CANARY",
    "PLUGIN_CANARY",
    "PLUGIN_COMPONENTS",
    "PLUGIN_LANE",
    "REGISTRATION_TOKEN_RE",
    "RUN_RE",
    "SHORT_IDENT_LOCALITY_BYTES",
    "SHORT_VALUE_LOCALITY_BYTES",
    "SKILL_STATES",
    "TOOL_CANARY",
    "TOOL_LANE",
    "TOOL_NAME_RE",
    "VALIDATED_AGAINST",
    "WORKFLOW_CANARY",
    "WORKFLOW_LANE",
    "BraceMap",
    "Path",
    "_GRAPH_TRAILER",
    "_PARSER",
    "_chunk_span",
    "_chunk_starts",
    "_emit",
    "_graph_modules",
    "_graph_sources",
    "_manifest_paths",
    "_nearest_binding",
    "_scan_component",
    "build_brace_map",
    "build_const_index",
    "build_crosscheck",
    "build_report",
    "builtin_plugin_state",
    "candidate_binaries",
    "check_integrity",
    "command_invocability",
    "compare_reports",
    "custom_config_dir",
    "detect_cli_version",
    "detect_container",
    "discover_registrar",
    "discover_registrar_route",
    "extract_binary",
    "extract_builtin_agents",
    "extract_builtin_commands",
    "extract_builtin_plugins",
    "extract_builtin_tools",
    "extract_bundled_skills",
    "extract_bundled_workflows",
    "extract_plugin_backed",
    "git_toplevel",
    "global_config_path",
    "instruction_files",
    "main",
    "managed_policy_dir",
    "os",
    "parser_reader",
    "pick_binary",
    "read_bundle",
    "read_invocation_fields",
    "registrations_of",
    "resolve_field",
    "resolve_name_ident",
    "resolve_tool_ident",
    "scan_config_scope",
    "scan_disk",
    "scan_installed",
    "scan_marketplace",
    "scan_plugin",
    "shutil",
    "skill_invocability",
    "skills_index",
    "transcript_sources",
    "undetermined_fields",
    "use_reader",
]

if __name__ == "__main__":
    raise SystemExit(main())
