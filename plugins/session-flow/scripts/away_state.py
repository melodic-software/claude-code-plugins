from __future__ import annotations

import contextlib
import json
import os
import re
import subprocess
from collections.abc import Callable, Iterator, Mapping
from datetime import datetime, timedelta, timezone
from enum import Enum
from pathlib import Path
from typing import Any, NamedTuple, TypeVar

import plugin_paths
from away_schedule import AwayError, parse_instant

DEFAULT_PLUGIN_ROOT = Path(__file__).resolve().parent.parent
RULES = Path("skills") / "step-away" / "reference" / "rules.md"
REPORTS_DIR = "away-reports"
SESSION_RE = re.compile(r"[A-Za-z0-9_-]{1,128}")
LOCK_WAIT_SECONDS = 10.0
GIT_TIMEOUT_SECONDS = 10
DETAIL_LIMIT = 300
FIELD_LIMIT = 200
LIST_LIMIT = 10
SCAN_BUDGET_SECONDS = 60.0
TRANSCRIPT_BUDGET_SECONDS = 20.0
LISTING_RESERVE_SECONDS = 5.0
COMMAND_READ_LIMIT = 4096
EXPIRES_AFTER = timedelta(days=1)


class Status(str, Enum):
    ACTIVE = "active"
    ENDED = "ended"
    DELIVERED = "delivered"


MOVES: dict[Status | None, frozenset[Status]] = {
    None: frozenset({Status.ACTIVE}),
    Status.ACTIVE: frozenset({Status.ACTIVE, Status.ENDED}),
    Status.ENDED: frozenset({Status.ACTIVE, Status.ENDED, Status.DELIVERED}),
    Status.DELIVERED: frozenset({Status.ACTIVE, Status.DELIVERED}),
}

T = TypeVar("T")


class Paths(NamedTuple):
    dir: Path
    state: Path
    refused: Path
    lock: Path
    plugin_root: Path
    root: Path

    @property
    def rules(self) -> Path:
        return self.plugin_root / RULES


def session_paths(root: Path, session: str, plugin_root: Path) -> Paths:
    directory = root / "away" / session
    return Paths(
        directory,
        directory / "state.json",
        directory / "refused.jsonl",
        directory / "lock",
        plugin_root,
        root,
    )


def valid_session(value: object) -> bool:
    return isinstance(value, str) and SESSION_RE.fullmatch(value) is not None


@contextlib.contextmanager
def locked(path: Path, wait: float = LOCK_WAIT_SECONDS) -> Iterator[None]:
    with plugin_paths.file_lock(path, wait) as held:
        if not held:
            raise TimeoutError(f"{path} stayed locked for {wait} seconds")
        yield


def write_atomic(path: Path, text: str) -> None:
    if not plugin_paths.write_atomic(path, text):
        raise OSError(
            f"{path} stayed held by another reader through every replace retry"
        )


def write_state(paths: Paths, state: Mapping[str, Any]) -> None:
    write_atomic(paths.state, json.dumps(state, indent=2) + "\n")


def read_state(paths: Paths) -> dict[str, Any] | None:
    try:
        state: object = json.loads(paths.state.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return None
    return state if isinstance(state, dict) else None


def update_state(paths: Paths, change: Callable[[dict[str, Any]], T]) -> T:
    with locked(paths.lock):
        state = read_state(paths)
        if state is None:
            raise AwayError("no away state for this session")
        result = change(state)
        write_state(paths, state)
        return result


def status_of(state: Mapping[str, Any] | None) -> Status | None:
    return Status(state["status"]) if state else None


def expired(state: Mapping[str, Any], now: datetime) -> bool:
    """Active with a report-by time more than EXPIRES_AFTER past; hooks/away-gate.mjs mirrors this."""
    report_by = state.get("report_by")
    if state.get("status") != Status.ACTIVE.value or not isinstance(report_by, str):
        return False
    try:
        return parse_instant(report_by) + EXPIRES_AFTER < now
    except ValueError:
        return False


def move(state: Mapping[str, Any] | None, target: Status) -> None:
    current = status_of(state)
    if target not in MOVES[current]:
        raise AwayError(
            f"cannot move an absence from {current.value if current else 'none'} to {target.value}"
        )


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def read_refused(paths: Paths) -> list[dict[str, Any]]:
    try:
        lines = paths.refused.read_text(encoding="utf-8").splitlines()
    except FileNotFoundError:
        return []
    entries: list[dict[str, Any]] = []
    for line in lines:
        with contextlib.suppress(ValueError):
            entry: object = json.loads(line)
            if isinstance(entry, dict) and isinstance(entry.get("id"), str):
                entries.append(entry)
    return entries


def _id_number(entry: Mapping[str, Any]) -> int:
    match = re.fullmatch(r"R(\d+)", str(entry.get("id", "")))
    return int(match[1]) if match else 0


def append_refusals(
    paths: Paths, entries: list[dict[str, Any]], unless_seen: str | None = None
) -> list[str]:
    with locked(paths.lock):
        existing = read_refused(paths)
        seen = {entry.get(unless_seen) for entry in existing} if unless_seen else set()
        number = max((_id_number(entry) for entry in existing), default=0)
        ids: list[str] = []
        lines: list[str] = []
        for entry in entries:
            if unless_seen and entry.get(unless_seen) in seen:
                continue
            number += 1
            record = {"id": f"R{number}", "ts": now_iso(), **entry}
            ids.append(record["id"])
            lines.append(json.dumps(record) + "\n")
        if lines:
            if not paths.refused.exists():
                write_atomic(paths.refused, "")
            with paths.refused.open("a", encoding="utf-8") as handle:
                handle.write("".join(lines))
                handle.flush()
                os.fsync(handle.fileno())
        return ids


def run_git(
    directory: str | Path, *args: str
) -> subprocess.CompletedProcess[str] | None:
    return plugin_paths.run_git(directory, *args, timeout=GIT_TIMEOUT_SECONDS)


def git_toplevel(cwd: Path) -> Path | None:
    result = run_git(cwd, "rev-parse", "--show-toplevel")
    if result is None or result.returncode != 0 or not result.stdout.strip():
        return None
    return Path(result.stdout.strip())


def report_name(session: str) -> str:
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    return f"{stamp}-{session[:8]}.md"


def config_dir(env: Mapping[str, str]) -> Path:
    configured = env.get("CLAUDE_CONFIG_DIR", "")
    return Path(configured) if configured else Path.home() / ".claude"


def realpath(path: Path) -> str:
    try:
        return str(path.resolve())
    except (OSError, RuntimeError):
        return str(path)


def clear_held(paths: Paths, state: Mapping[str, Any]) -> Path:
    report, beside = Path(state["report_path"]), paths.dir / "report.md"
    inside = realpath(report.parent) == realpath(paths.dir)
    if (inside or not report.exists()) and beside.exists():
        lasting = paths.root / REPORTS_DIR / report_name(paths.dir.name)
        lasting.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        write_state(paths, {**state, "report_path": str(lasting)})
        Path(beside).replace(lasting)
        report = lasting
    for path in (
        beside,
        paths.refused,
        paths.state,
        *(() if os.name == "nt" else (paths.lock,)),
    ):
        with contextlib.suppress(FileNotFoundError):
            path.unlink()
    return report


def remove_dirs(paths: Paths) -> None:
    if os.name == "nt":
        with contextlib.suppress(OSError):
            paths.lock.unlink()
    for directory in (paths.dir, paths.dir.parent):
        with contextlib.suppress(OSError):
            directory.rmdir()
