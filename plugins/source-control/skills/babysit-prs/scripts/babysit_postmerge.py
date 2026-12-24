#!/usr/bin/env python3
from __future__ import annotations

import argparse
import os
import sys
from datetime import datetime
from typing import Any

import babysit_gh
import babysit_merge_policy as policy
import babysit_postmerge_check as _check
import babysit_postmerge_cli as _cli
import babysit_postmerge_cli_modes as _cli_modes
import babysit_postmerge_constants as _constants
import babysit_postmerge_context as _context
import babysit_postmerge_gate as _gate
import babysit_postmerge_gh as _gh
import babysit_postmerge_issues as _issues
import babysit_postmerge_judge as _judge
import babysit_postmerge_models as _models
import babysit_postmerge_pins as _pins
import babysit_postmerge_queue as _queue
import babysit_postmerge_remediate as _remediate
import babysit_postmerge_runs as _runs
import babysit_postmerge_shared as _shared
import babysit_postmerge_suites as _suites
import babysit_run_cache as run_cache
import babysit_tracker_binding as tracker_binding
import babysit_util

_EXTERNAL_MODULES = (datetime, os, policy, run_cache, tracker_binding)

_REEXPORT_MAP = (
    (
        babysit_gh,
        "RUN_SEARCH_CAP flatten_paginated_items gh_capture gh_http_status "
        "is_owner_repo_pair run_search_capped split_created_window",
    ),
    (
        babysit_util,
        "is_json_array is_json_object json_array json_object run_command",
    ),
)

_SLICES = (
    _constants,
    _models,
    _gh,
    _runs,
    _suites,
    _context,
    _judge,
    _check,
    _pins,
    _queue,
    _issues,
    _remediate,
    _gate,
    _shared,
    _cli_modes,
    _cli,
)

for _mod, _names in _REEXPORT_MAP:
    for _name in _names.split():
        globals()[_name] = getattr(_mod, _name)

for _slice in _SLICES:
    for _name in _slice.__all__:
        globals()[_name] = getattr(_slice, _name)


def _new_parser() -> argparse.ArgumentParser:
    return argparse.ArgumentParser(
        prog="babysit_postmerge.py",
        description="Check every unattended merge since a floor; read-only unless --remediate.",
        allow_abbrev=False,
    )


def _apply_judge_quarantine(
    args: argparse.Namespace,
    report: dict[str, Any],
    quarantines: list[_models.Quarantine],
    state: tuple[_context._Context, _models.Run, str, int],
) -> int:
    ctx, run, identity, code = state
    if args.file_quarantine and quarantines:
        report["quarantine"] = {"issues": [], "comments": []}
        try:
            sys.modules[__name__].file_quarantines(
                args.repo,
                quarantines,
                agent_identity=identity,
                branch=ctx.branch,
                days=ctx._quarantine_days(run),
                report=report["quarantine"],
            )
        except (_models.PostMergeReadError, _models.PostMergeWriteError) as exc:
            report["error"] = f"quarantine issue: {exc}"
            code = code or _constants.EXIT_WRITE_FAILED
    return code


def _finish_check_verdict(
    args: argparse.Namespace,
    verdict: _models.PostMergeVerdict,
    report: dict[str, Any],
) -> int:
    code = sys.modules[__name__].verdict_exit(verdict)
    branch = verdict.branch
    if verdict.readable and not branch:
        report["reason"] = "branch-unknown"
        code = _constants.EXIT_UNREADABLE
    elif args.remediate and verdict.readable and branch:
        code = _cli._run_remediation(args, verdict, report, branch, code)
    return code


if __name__ == "__main__":
    sys.modules.setdefault("babysit_postmerge", sys.modules[__name__])
    sys.exit(_cli.main())
