#!/usr/bin/env python3
"""`away.py stale`: list the entries under `<plugin data>/away/` that no hook acts on, and clear
them, keeping each report as `deliver` does, only when the caller passes --yes."""

from __future__ import annotations

import argparse
import contextlib
import sys
from collections.abc import Mapping
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import NamedTuple

import away


class StaleEntry(NamedTuple):
    session: str
    status: str
    reason: str
    age: timedelta


def _age(directory: Path, now: float) -> timedelta:
    times = []
    for path in directory.iterdir():
        with contextlib.suppress(OSError):
            times.append(path.stat().st_mtime)
    return timedelta(seconds=max(0.0, now - max(times or [directory.stat().st_mtime])))


def _stale_reason(state: Mapping | None, age: timedelta, now: datetime) -> str | None:
    if state is None:
        return "no-state"
    if away.expired(state, now):
        return "report-by-passed"
    if state.get("status") != away.Status.ACTIVE.value and age > away.EXPIRES_AFTER:
        return "untouched"
    return None


def stale_entries(root: Path, plugin_root: Path) -> list[StaleEntry]:
    """Entries under away/ no hook acts on: no state, an expired absence, or an ended or delivered
    one untouched for over a day. A live absence is never listed."""
    try:
        directories = sorted(
            p
            for p in (root / "away").iterdir()
            if p.is_dir() and away.valid_session(p.name)
        )
    except OSError:
        return []
    now = datetime.now(timezone.utc)
    found = []
    for directory in directories:
        try:
            age = _age(directory, now.timestamp())
            state = away.read_state(
                away.session_paths(root, directory.name, plugin_root)
            )
        except (OSError, ValueError):
            found.append(
                StaleEntry(
                    directory.name, "unreadable", "unreadable-state", timedelta(0)
                )
            )
            continue
        reason = _stale_reason(state, age, now)
        if reason:
            found.append(
                StaleEntry(
                    directory.name,
                    str(state["status"]) if state else "none",
                    reason,
                    age,
                )
            )
    return found


def _age_text(age: timedelta) -> str:
    if age >= timedelta(days=1):
        return f"{age.days}d"
    return (
        f"{int(age.total_seconds() // 3600)}h"
        if age >= timedelta(hours=1)
        else f"{int(age.total_seconds() // 60)}m"
    )


def clear_entry(root: Path, plugin_root: Path, session: str) -> Path | None:
    """Remove one stale entry, keeping its report as `deliver` does; a report.md with no state
    moves to away-reports/ through the same path. None, and nothing removed, when the absence is
    live again."""
    paths = away.session_paths(root, session, plugin_root)
    with away.locked(paths.lock, wait=0):
        try:
            state = away.read_state(paths)
        except ValueError:
            state = None
        live = state is not None and state.get("status") == away.Status.ACTIVE.value
        if live and not away.expired(state, datetime.now(timezone.utc)):
            return None
        report = away._clear_held(
            paths, state or {"report_path": str(paths.dir / "report.md")}
        )
    away._remove_dirs(paths)
    return report


def cmd_stale(args: argparse.Namespace, root: Path) -> int:
    entries = stale_entries(root, away.DEFAULT_PLUGIN_ROOT)
    for entry in entries:
        print(
            f"session={entry.session} status={entry.status} age={_age_text(entry.age)} reason={entry.reason}"
        )
    print(f"stale={len(entries)}")
    if not args.clear or not entries:
        return 0
    if not args.yes:
        print(
            "away.py stale: nothing cleared; pass --yes once the person has confirmed",
            file=sys.stderr,
        )
        return 1
    failed = 0
    for entry in entries:
        try:
            report = clear_entry(root, away.DEFAULT_PLUGIN_ROOT, entry.session)
        except (OSError, TimeoutError) as exc:
            failed += 1
            print(f"kept={entry.session} error={type(exc).__name__}")
            continue
        if report is None:
            print(f"kept={entry.session} reason=live")
            continue
        print(f"cleared={entry.session} report={report}")
    return 1 if failed else 0
