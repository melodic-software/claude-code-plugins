#!/usr/bin/env python3
"""Read-only inventory and fail-closed cleanup gate for disk-hygiene."""

from __future__ import annotations

import argparse
import ctypes
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

if str(_LIB_DIR := Path(__file__).resolve().parents[3] / "lib") not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))
if str(_SCRIPTS_DIR := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

import data_root_state
import deep_inventory
import engine_grammar
import hint_conditions
import investigated_catalog
import policy_cascade
import ranking_signals
import yaml_subset
from hygiene_lib import plan_preview as _plan_preview
from hygiene_lib import state_io as _state_io
from hygiene_lib._runtime import activate_facade, bind_facade
from hygiene_lib.cli_commands import build_parser as _build_parser
from hygiene_lib.cli_commands import (
    handle_catalog_command,
    handle_handoff_verify_command,
    handle_inventory_command,
    resolve_preview_plan,
)
from hygiene_lib.cli_scan import handle_scan_command
from hygiene_lib.constants import (
    SCHEMA_VERSION,
    HygieneError,
)
from hygiene_lib.facade_exports import build_public_exports
from hygiene_lib.handoff_apply import (
    handoff_apply,
    handoff_apply_report,
    recycle_handoff_path,
    unlink_handoff_path,
)
from hygiene_lib.plan_validation import validate_handoff_paths
from hygiene_lib.removal import (
    anchored_remove,
    apply_nothing_removed_report,
    apply_plan,
    opaque_contents_blocker,
    open_anchored_parent,
    protected_skip,
    purge_directory_contents,
    removal_failure_skip,
)
from hygiene_lib.rollup import entry_map
from hygiene_lib.state_io import (
    close_clean_runs,
    emit,
    load_input_json,
    model_output_path,
    write_json,
)
from hygiene_lib.vcs_evidence import validate_vcs_evidence
from hygiene_lib.windows_recycle import (
    _com_call,
    _guid,
    _hresult_text,
    _RecycleBinInfo,
    _RecycleProgressSink,
    recycle_bin_refusal,
    windows_recycle,
)

__all__ = [
    "_RecycleBinInfo",
    "_RecycleProgressSink",
    "_com_call",
    "_guid",
    "_hresult_text",
    "anchored_remove",
    "apply_nothing_removed_report",
    "ctypes",
    "data_root_state",
    "deep_inventory",
    "engine_grammar",
    "handoff_apply_report",
    "hint_conditions",
    "investigated_catalog",
    "json",
    "opaque_contents_blocker",
    "open_anchored_parent",
    "os",
    "platform",
    "policy_cascade",
    "protected_skip",
    "purge_directory_contents",
    "ranking_signals",
    "recycle_bin_refusal",
    "recycle_handoff_path",
    "removal_failure_skip",
    "shutil",
    "tempfile",
    "unlink_handoff_path",
    "windows_recycle",
    "yaml_subset",
]

MIN_PYTHON = (3, 11)
DATA_ROOT_OVERRIDE: str | None = None
_EXIT_INVALID_OR_BLOCKED = 2
_EXIT_BLOCKED_OR_UNVERIFIED = 3
_EXIT_COMPLETED_WITH_SKIPS = 4
_HANDOFF_EXIT_CODES = {
    "completed": 0,
    "completed-with-skips": _EXIT_COMPLETED_WITH_SKIPS,
}

globals().update(build_public_exports())


def build_parser() -> argparse.ArgumentParser:
    return _build_parser(__doc__)


def _prepare_handoff_apply(
    args: argparse.Namespace, snapshot: dict[str, Any]
) -> tuple[list[str], dict[str, Any] | None, Path]:
    if not args.execute:
        raise HygieneError("handoff-apply requires the explicit --execute flag")
    approved = validate_handoff_paths(
        {"version": SCHEMA_VERSION, "paths": args.path},
        entry_map(snapshot),
    )
    vcs_evidence = (
        validate_vcs_evidence(load_input_json(args.vcs_evidence), approved)
        if args.vcs_evidence
        else None
    )
    return approved, vcs_evidence, model_output_path(args.report)


def _prepare_preview_or_apply(
    args: argparse.Namespace, snapshot: dict[str, Any]
) -> int | tuple[dict[str, Any], dict[str, Any], Path]:
    plan, plan_path, inline = resolve_preview_plan(args, snapshot)
    checked = _plan_preview.preview(snapshot, plan)
    if inline:
        write_json(plan_path, plan)
    if args.command == "preview":
        if checked["outcome"] != "explicit-approval":
            close_clean_runs(plan_path)
        return emit(
            checked,
            _EXIT_BLOCKED_OR_UNVERIFIED if checked["outcome"] == "blocked" else 0,
        )
    if not args.execute:
        raise HygieneError("apply requires the explicit --execute flag")
    if checked["status"] != "ready-for-explicit-approval":
        return emit(checked, _EXIT_BLOCKED_OR_UNVERIFIED)
    if args.confirm_tier != plan.get("tier"):
        raise HygieneError("--confirm-tier must match the plan's single tier")
    if args.approval_token != checked["approval_token"]:
        raise HygieneError("approval token does not match the fresh preview")
    return plan, checked, model_output_path(args.report)


def _dispatch_readonly_or_load_snapshot(
    args: argparse.Namespace,
) -> int | dict[str, Any]:
    if sys.version_info < MIN_PYTHON:
        floor = ".".join(str(part) for part in MIN_PYTHON)
        raise HygieneError(f"disk-hygiene requires Python {floor} or newer")
    if args.command != "inventory":
        close_clean_runs()
    if args.command == "scan":
        return handle_scan_command(args)
    if args.command == "inventory":
        return handle_inventory_command(args)
    snapshot = load_input_json(args.snapshot)
    if args.command == "catalog":
        return handle_catalog_command(args, snapshot)
    if args.command == "handoff-verify":
        return handle_handoff_verify_command(args, snapshot)
    return snapshot


def main(argv: list[str] | None = None) -> int:
    global DATA_ROOT_OVERRIDE
    args = build_parser().parse_args(argv)
    DATA_ROOT_OVERRIDE = args.data_root
    _state_io.DATA_ROOT_OVERRIDE = args.data_root
    try:
        with activate_facade(globals()):
            snapshot = _dispatch_readonly_or_load_snapshot(args)
            if isinstance(snapshot, int):
                return snapshot
            if args.command == "handoff-apply":
                approved, vcs_evidence, report_path = _prepare_handoff_apply(
                    args, snapshot
                )
                report = handoff_apply(snapshot, approved, args.tier, vcs_evidence)
                write_json(report_path, report)
                close_clean_runs(report_path)
                return emit(
                    report,
                    _HANDOFF_EXIT_CODES.get(
                        report["status"], _EXIT_BLOCKED_OR_UNVERIFIED
                    ),
                )
            prepared = _prepare_preview_or_apply(args, snapshot)
            if isinstance(prepared, int):
                return prepared
            plan, checked, report_path = prepared
            report = apply_plan(snapshot, plan, checked)
            write_json(report_path, report)
            close_clean_runs(report_path)
            return emit(report, _EXIT_COMPLETED_WITH_SKIPS if report["skipped"] else 0)
    except HygieneError as exc:
        return emit(
            {"status": "invalid-or-blocked", "error": str(exc)},
            _EXIT_INVALID_OR_BLOCKED,
        )
    except PermissionError as exc:
        return emit(
            {"status": "needs-elevation", "error": str(exc)},
            _EXIT_BLOCKED_OR_UNVERIFIED,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        return emit(
            {"status": "filesystem-state-unverified", "error": str(exc)},
            _EXIT_BLOCKED_OR_UNVERIFIED,
        )
    finally:
        DATA_ROOT_OVERRIDE = None
        _state_io.DATA_ROOT_OVERRIDE = None


bind_facade(globals())


if __name__ == "__main__":
    raise SystemExit(main())
