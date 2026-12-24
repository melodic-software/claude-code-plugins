from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, cast

UNKNOWN_PHASE = 9
PHASES = {
    "delete-merged-local-branches": 1,
    "cleanup-worktrees": 2,
    "delete-remote-branches": 3,
}
PREAMBLE = """\
Repo Fleet Hygiene — apply-plan dry-run (no mutations)
Mode: read-only approval artifact; re-derive OIDs at execution time
Confirmation model: ONE gate for this entire plan (not per repository)
Order rule: delete/clean branches before pruning worktrees"""
REMOTE_NOTE = (
    "Remote branch rows are outside that gate: apply-plan.sh --remote-branches prompts once "
    "per branch in an interactive terminal and --yes does not answer it."
)
SUMMARY_COUNTS = (
    "repositories_audited",
    "high",
    "medium",
    "low",
    "unknown",
    "acknowledged",
)

WRONG_SCHEMA = "action plan schema_version must be 1"


class PlanError(Exception):
    pass


def load_plan(path: str) -> dict[str, Any]:
    try:
        plan = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        message = f"invalid action plan JSON: {error}"
        raise PlanError(message) from error
    if not isinstance(plan, dict):
        raise PlanError(WRONG_SCHEMA)
    plan = cast("dict[str, Any]", plan)
    if plan.get("schema_version") != 1:
        raise PlanError(WRONG_SCHEMA)
    if not isinstance(plan.get("actions"), list):
        message = "action plan missing actions list"
        raise PlanError(message)
    return plan


def execution_order(action: dict[str, Any]) -> tuple[int, str]:
    phase = PHASES.get(str(action.get("operation", "")), UNKNOWN_PHASE)
    return phase, str(action.get("canonical", ""))


def print_action(step: int, action: dict[str, Any]) -> None:
    print(f"{step}. {action.get('skill', '?')}")
    print(f"   repository: {action.get('canonical', '?')}")
    print(f"   operation: {action.get('operation', '?')}")
    kinds: list[object] = action.get("kinds") or []
    targets: list[object] = action.get("targets") or []
    if kinds:
        print(f"   kinds: {', '.join(map(str, kinds))}")
    if targets:
        print(f"   targets ({len(targets)}):")
        for target in targets:
            print(f"     - {target}")
    rows: list[object] = action.get("remote_branches") or []
    for row in rows:
        if isinstance(row, dict):
            branch = cast("dict[str, Any]", row)
            print(
                f"   remote branch: {branch.get('remote')}/{branch.get('branch')} "
                f"class={branch.get('class')} expected_oid={branch.get('expected_oid')}"
            )
    print("   note: re-derive OIDs at execution time; do not trust plan tips")
    print()


def print_plan(path: str, plan: dict[str, Any]) -> None:
    print(PREAMBLE)
    print(f"Plan: {path}")
    summary: object = plan.get("summary")
    if isinstance(summary, dict) and summary:
        summary = cast("dict[str, Any]", summary)
        counts = (f"{name}={summary.get(name, '?')}" for name in SUMMARY_COUNTS)
        print("Summary:", *counts)
    print()
    actions: list[dict[str, Any]] = sorted(plan["actions"], key=execution_order)
    print(f"Actions: {len(actions) or 'none'}")
    for step, action in enumerate(actions, 1):
        print_action(step, action)
    if any(action.get("remote_branches") for action in actions):
        print(REMOTE_NOTE)
    print("Mutations: none; this invocation only renders the approval artifact.")


def main(path: str) -> int:
    try:
        print_plan(path, load_plan(path))
    except PlanError as error:
        print(f"Error: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
