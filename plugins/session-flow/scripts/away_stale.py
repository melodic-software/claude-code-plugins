"""`away.py stale`: list the leftover entries under `<plugin data>/away/`, and clear them,
keeping each report as `deliver` does, only when the caller passes --yes."""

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
    if state is not None and away.expired(state, now):
        return "report-by-passed"
    if age <= away.EXPIRES_AFTER:
        return None
    if state is None:
        return "no-state"
    status = state.get("status")
    if status == away.Status.ACTIVE.value:
        return None
    return "report-not-shown" if status == away.Status.ENDED.value else "untouched"


def _status_text(state: Mapping | None) -> str:
    return str(state.get("status", "none")) if state else "none"


def stale_entries(root: Path, plugin_root: Path) -> list[StaleEntry]:
    """Leftover entries under away/: an expired absence, or any non-live entry untouched for over
    a day (no or unreadable state, ended without showing the report, or delivered). A live absence
    is never listed."""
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
        except FileNotFoundError:
            continue
        except OSError:
            found.append(
                StaleEntry(
                    directory.name, "unreadable", "unreadable-state", timedelta(0)
                )
            )
            continue
        try:
            state = away.read_state(
                away.session_paths(root, directory.name, plugin_root)
            )
        except (OSError, ValueError):
            if age > away.EXPIRES_AFTER:
                found.append(
                    StaleEntry(directory.name, "unreadable", "unreadable-state", age)
                )
            continue
        if state is None and not directory.exists():
            continue
        reason = _stale_reason(state, age, now)
        if reason:
            found.append(
                StaleEntry(
                    directory.name,
                    _status_text(state),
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
    moves to away-reports/ through the same path. None, and nothing removed, when the entry is no
    longer stale under the lock (live again, or touched since it was listed)."""
    paths = away.session_paths(root, session, plugin_root)
    now = datetime.now(timezone.utc)
    try:
        age_before_lock_resets_it = _age(paths.dir, now.timestamp())
    except FileNotFoundError:
        return None
    with away.locked(paths.lock, wait=0):
        try:
            state = away.read_state(paths)
        except (OSError, ValueError):
            state = None
        if _stale_reason(state, age_before_lock_resets_it, now) is None:
            return None
        beside = str(paths.dir / "report.md")
        report_path = state.get("report_path") if state else None
        held = dict(
            state or {},
            report_path=report_path
            if isinstance(report_path, str) and report_path
            else beside,
        )
        report = away._clear_held(paths, held)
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
        except (OSError, TimeoutError, KeyError, TypeError, ValueError) as exc:
            failed += 1
            print(f"kept={entry.session} error={type(exc).__name__}")
            continue
        if report is None:
            print(f"kept={entry.session} reason=no-longer-stale")
            continue
        print(f"cleared={entry.session} report={report}")
    return 1 if failed else 0
