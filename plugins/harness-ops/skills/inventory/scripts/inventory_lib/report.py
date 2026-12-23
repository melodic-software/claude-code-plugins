"""Assemble the inventory report from the docs pages and this machine's disk."""

from __future__ import annotations

import argparse
import platform
from importlib import import_module
from pathlib import Path
from typing import Any

from docs_builtins import read_builtins

from inventory_lib.disk_instructions import (
    git_toplevel,
    instruction_files,
    managed_policy_dir,
)
from inventory_lib.disk_plugins import scan_config_scope, scan_disk

transcript_sources: Any = import_module("transcript_sources")

_SCRIPT = Path(__file__).resolve().parents[1] / "inventory.py"


def _add_disk(report: dict[str, Any], args: argparse.Namespace) -> None:
    lookup = transcript_sources.lookup_report(
        args.sources_file,
        transcript_sources.retry_argv(str(_SCRIPT), args.argv),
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
    present = project_claude.is_dir()
    report["project"] = {
        "root": str(project_root),
        "present": present,
        "components": scan_config_scope(project_claude) if present else {},
    }
    report["instruction_files"] = instruction_files(
        git_toplevel(project_root), root, Path.home(), managed_policy_dir()
    )


def build_report(args: argparse.Namespace) -> dict[str, Any]:
    """Build the inventory report: built-in lanes from the docs, the rest from disk."""
    report: dict[str, Any] = {
        "schema": 1,
        "host": {
            "platform": platform.system(),
            "python": platform.python_version(),
        },
        "sources": {},
    }
    if not args.disk_only:
        builtins = read_builtins(
            {
                "commands": args.docs_file,
                "tools": args.tools_docs_file,
                "agents": args.agents_docs_file,
                "changelog": args.changelog_file,
            }
        )
        report["sources"]["docs"] = builtins.pop("sources")
        report.update(builtins)
    if not args.builtins_only:
        _add_disk(report, args)
    return report
