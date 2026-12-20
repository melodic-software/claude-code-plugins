"""Read-only deep-inventory streaming runner, partial sweeps, and report pruning."""

from __future__ import annotations

import datetime as dt
import json
import os
import secrets
import signal
from pathlib import Path
from typing import Any

import deep_inventory

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    INVENTORY_PARTIAL,
    INVENTORY_REPORT_KIND,
    INVENTORY_REPORTS_KEPT,
    INVENTORY_STEM,
    INVENTORY_VALIDATION_FAILED,
    MAX_SUMMARY_BOUNDED_ROWS,
    HygieneError,
)
from hygiene_lib.platform_fs import has_linkish_component
from hygiene_lib.policy_rules import baseline_policy
from hygiene_lib.state_io import emit, state_output_path, write_text_atomic

_INVENTORY_NOTE = (
    "Report only: rows are findings, never a deletion plan, and preview "
    "and apply do not accept this report. Removing a candidate goes "
    "through scan, preview and apply with their confirmation gates. "
    "A bounded row (bounded_rows, and a coverage field on the row) is a "
    "known-large store summed without listing its entries; one with "
    "size_is_lower_bound true was cut off by its entry budget or an "
    "unreadable part. Neither it nor a not-walked row is inventoried: "
    "report both as coverage gaps, never as clean or empty."
)
_SIGTERM_EXIT_BASE = 128


def sweep_orphaned_inventory_partials(directory: Path) -> None:
    for path in directory.iterdir():
        match = INVENTORY_PARTIAL.fullmatch(path.name)
        if match and not engine.process_alive(int(match.group(1))):
            try:
                path.unlink(missing_ok=True)
            except OSError:
                continue


def prune_inventory_reports(directory: Path) -> None:
    stems = sorted(
        (
            path.stem
            for path in directory.iterdir()
            if path.suffix == ".jsonl" and INVENTORY_STEM.fullmatch(path.stem)
        ),
        reverse=True,
    )
    for stem in stems[INVENTORY_REPORTS_KEPT:]:
        for suffix in (".jsonl", ".json"):
            try:
                (directory / f"{stem}{suffix}").unlink(missing_ok=True)
            except OSError:
                continue


def _exit_on_sigterm(signum: int, _frame: object) -> None:
    raise SystemExit(_SIGTERM_EXIT_BASE + signum)


def bounded_rows_summary(rows: list[dict[str, Any]]) -> dict[str, Any]:
    """Summary fields naming every bounded-store row, largest first, capped."""
    ordered = sorted(rows, key=lambda row: (-int(row.get("size") or 0), row["name"]))
    return {
        "bounded_row_count": len(rows),
        "bounded_lower_bound_count": sum(
            1 for row in rows if row["coverage"]["size_is_lower_bound"]
        ),
        "bounded_rows": [
            {
                "name": row["name"],
                "size": row["size"],
                "store_glob": row["coverage"]["store_glob"],
                "entries_counted": row["coverage"]["entries_counted"],
                "size_is_lower_bound": row["coverage"]["size_is_lower_bound"],
            }
            for row in ordered[:MAX_SUMMARY_BOUNDED_ROWS]
        ],
        "bounded_rows_truncated": len(rows) > MAX_SUMMARY_BOUNDED_ROWS,
    }


def run_inventory(
    target_arg: str, deep_flag: bool, policy: dict[str, Any] | None = None
) -> int:
    """List a target into a JSONL report under the data root, then validate it."""
    if policy is None:
        policy = baseline_policy()
    target_input = Path(target_arg).expanduser().absolute()
    if not target_input.is_dir() or has_linkish_component(target_input):
        raise HygieneError(
            "target must be an existing directory with no link or reparse-point component"
        )
    target = target_input.resolve(strict=True)
    if engine.is_os_managed_target(target):
        raise HygieneError("OS-managed roots are not valid inventory targets")
    home = Path.home().resolve()
    deep = deep_flag or target == home
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    data_root_override = engine.get("DATA_ROOT_OVERRIDE") or ""
    rows_path = state_output_path(
        Path(data_root_override) / "inventory" / f"inventory-{stamp}.jsonl"
    )
    summary_path = state_output_path(rows_path.with_suffix(".json"))
    rows_path.parent.mkdir(parents=True, exist_ok=True)
    sweep_orphaned_inventory_partials(rows_path.parent)
    dispositions: dict[str, int] = {}
    failures: list[str] = []
    bounded_rows: list[dict[str, Any]] = []
    not_walked = 0
    partial = rows_path.with_name(
        f"{rows_path.name}.{os.getpid()}.{secrets.token_hex(4)}.tmp"
    )
    mount_points, mount_error = engine.linux_mount_points()
    mounts = frozenset(str(point) for point in mount_points)
    try:
        previous_sigterm = signal.signal(signal.SIGTERM, _exit_on_sigterm)
    except ValueError:
        previous_sigterm = None
    try:
        with partial.open("w", encoding="utf-8") as out:
            for row in deep_inventory.inventory_rows(
                target,
                deep_inventory.InventoryOptions(
                    deep=deep,
                    home=home,
                    tmp_dir=deep_inventory.tmp_root(),
                    now=dt.datetime.now(dt.timezone.utc).timestamp(),
                    running=deep_inventory.running_paths(),
                    skip=frozenset({str(rows_path), str(summary_path), str(partial)}),
                    mounts=mounts,
                    bounded_stores=policy["inventory_bounded_stores"],
                ),
            ):
                out.write(json.dumps(row, sort_keys=True) + "\n")
                key = str(row.get("disposition"))
                dispositions[key] = dispositions.get(key, 0) + 1
                if "coverage" in row:
                    bounded_rows.append(row)
                elif row.get("category") == "not-walked":
                    not_walked += 1
                failures.extend(deep_inventory.validate_report([row]))
        os.replace(partial, rows_path)
    finally:
        partial.unlink(missing_ok=True)
        if previous_sigterm is not None:
            signal.signal(signal.SIGTERM, previous_sigterm)
    summary = {
        "kind": INVENTORY_REPORT_KIND,
        "status": "inventory-failed" if failures else "inventory-complete",
        "target": str(target),
        "deep": deep,
        "rows": str(rows_path),
        "row_count": sum(dispositions.values()),
        "dispositions": dispositions,
        "validation_failures": failures,
        "mount_state_error": mount_error,
        "fully_inventoried": not bounded_rows and not not_walked and not mount_error,
        "not_walked_row_count": not_walked,
        **bounded_rows_summary(bounded_rows),
        "policy_sources": policy["policy_sources"],
        "note": _INVENTORY_NOTE,
    }
    write_text_atomic(
        summary_path, json.dumps(summary, indent=2, sort_keys=True) + "\n"
    )
    if not failures:
        prune_inventory_reports(rows_path.parent)
    return emit(summary, INVENTORY_VALIDATION_FAILED if failures else 0)
