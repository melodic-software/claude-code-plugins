# GENERATED from lib/transcript_limits.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# -*- coding: utf-8 -*-
"""The per-host reader locks and the resource limits a reading child enforces on itself.

`transcript_run` re-exports every name here and documents them; the reading child loads this
module before it (`transcript_run.MODULES`). Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import errno
import json
import math
import os
import re
import shutil
import socket
import stat
import struct
import subprocess
import sys
import threading
import time
from collections.abc import Callable, Iterable, Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, TypeGuard, cast

import session_record
import transcript_sources
from transcript_sources import (
    DEFAULT_CLEANUP_DAYS,
    PLATFORMS,
    Gap,
    HostLimits,
    SourceEntry,
)

__all__ = [
    "COUNT_KEYS",
    "DRIFT_KEYS",
    "ENFORCEMENT",
    "HELLO_KEY_NAMES",
    "IONICE_TIMEOUT_S",
    "LINUX_PLATFORMS",
    "LOCK_BACKLOG",
    "LOCK_NAME",
    "PROBE_BACKOFF_S",
    "PROBE_TIMEOUT_S",
    "SANDBOX_ERRNOS",
    "SEGMENT",
    "SESSION_ID",
    "V1_BLOCKERS",
    "V1_PENDING",
    "V1_TALLY",
    "AppliedLimits",
    "CeilingReached",
    "DeadlineReached",
    "HostLock",
    "RemoteRead",
    "RemoteReadConfig",
    "RunConfig",
    "RunResult",
    "Window",
    "_CarryOverContext",
    "_Meter",
    "_ShippedFile",
    "_carry_over",
    "_count",
    "_count_arg",
    "_emit",
    "_epoch_arg",
    "_floored_cutoff",
    "_is_count",
    "_is_days",
    "_list_transcripts",
    "_mtime",
    "_prior_peaks",
    "_prior_sources",
    "_safe_segment",
    "_safe_session_id",
    "_source_diag",
    "_stopped",
    "apply_limits",
    "cleanup_days",
    "cleanup_period_days",
    "current_rss",
    "data_dir_lock",
    "last_cleanup_days",
    "local_lock",
    "peak_rss_bytes",
    "v1_entries",
]

try:
    import fcntl
except ImportError:
    fcntl = None
try:
    import resource
except ImportError:
    resource = None

LOCK_NAME = "claude-transcript-run"
LOCK_BACKLOG = 128
IONICE_TIMEOUT_S = 10
LINUX_PLATFORMS = frozenset({"linux", "wsl"})
PROBE_TIMEOUT_S = 0.5
PROBE_BACKOFF_S = 0.005
SANDBOX_ERRNOS = frozenset({errno.EACCES, errno.EPERM, errno.EROFS})
ENFORCEMENT: dict[str, dict[str, str]] = {
    "memory_ceiling": dict.fromkeys(PLATFORMS, "rss-check"),
    "backstop": dict.fromkeys(LINUX_PLATFORMS, "rlimit-as"),
    "cpu_priority": {"linux": "nice", "wsl": "nice", "macos": "nice"},
    "disk_priority": dict.fromkeys(LINUX_PLATFORMS, "ionice"),
}


@dataclass
class HostLock:
    """One lock a reader holds: `mechanism` is `abstract-socket`, `data-dir-flock` or `missing`.

    A lock not acquired names the gap it means in `gap` (None for `busy`) and why in `detail`.
    """

    mechanism: str
    acquired: bool
    holder_pid: int | None = None
    handle: object = None
    gap: str | None = None
    detail: str | None = None
    prober: threading.Thread | None = None

    def release(self) -> None:
        if isinstance(self.handle, socket.socket):
            try:
                self.handle.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            self.handle.close()
            if self.prober is not None:
                self.prober.join(timeout=PROBE_TIMEOUT_S * 4)
        elif isinstance(self.handle, int):
            os.close(self.handle)
        self.handle = None


def local_lock(name: str = LOCK_NAME, platform: str = sys.platform) -> HostLock:
    """Linux holds an abstract-namespace socket (no file, gone when the process exits).

    Elsewhere the lock is `missing`, declared in diagnostics: no file is created, so a remote read
    writes nothing, and a local read still holds `data_dir_lock`.
    """
    if platform.startswith("linux"):
        name = f"{name}.{os.getuid()}"
        holder = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            holder.bind("\0" + name)
            holder.listen(min(socket.SOMAXCONN, LOCK_BACKLOG))
        except OSError:
            holder.close()
            return HostLock("abstract-socket", False, _holder_pid(name))
        prober = threading.Thread(target=_answer_probes, args=(holder,), daemon=True)
        prober.start()
        return HostLock("abstract-socket", True, handle=holder, prober=prober)
    return HostLock("missing", True)


def data_dir_lock(path: str) -> HostLock:
    if fcntl is None:
        return HostLock("missing", True)
    try:
        fd = os.open(path, os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
    except OSError as exc:
        return _data_lock_refused(exc)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(fd)
        return HostLock(
            "data-dir-flock",
            False,
            detail="another local reader holds the data-dir lock",
        )
    except OSError as exc:
        os.close(fd)
        return _data_lock_refused(exc)
    return HostLock("data-dir-flock", True, handle=fd)


def _data_lock_refused(exc: OSError) -> HostLock:
    if exc.errno in SANDBOX_ERRNOS:
        detail = "the data-dir lock cannot be created or locked here; rerun outside the sandbox"
        return HostLock("data-dir-flock", False, gap="sandboxed", detail=detail)
    return HostLock(
        "data-dir-flock",
        False,
        gap="unreadable",
        detail=f"the data-dir lock could not be opened ({type(exc).__name__})",
    )


def _answer_probes(holder: socket.socket) -> None:
    """Accept and close each probe, so a queue of waiting readers never fills the backlog."""
    while True:
        try:
            conn, _ = holder.accept()
        except OSError:
            return
        conn.close()


def _holder_pid(name: str) -> int | None:
    peercred = getattr(socket, "SO_PEERCRED", None)
    if peercred is None:
        return None
    deadline = time.monotonic() + PROBE_TIMEOUT_S
    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return None
        probe = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        probe.settimeout(remaining)
        try:
            probe.connect("\0" + name)
            pid, _uid, _gid = struct.unpack(
                "3i",
                probe.getsockopt(socket.SOL_SOCKET, peercred, struct.calcsize("3i")),
            )
            return pid or None
        except OSError as exc:
            if exc.errno != errno.EAGAIN:
                return None
        finally:
            probe.close()
        sleep_s = min(PROBE_BACKOFF_S, deadline - time.monotonic())
        if sleep_s <= 0:
            return None
        time.sleep(sleep_s)


def peak_rss_bytes() -> int | None:
    """This process's peak resident memory.

    Linux's `VmHWM` comes first: `ru_maxrss` survives `execve`, so a child spawned from a large
    parent reports the parent's peak.
    """
    peak = _proc_bytes("/proc/self/status", "VmHWM")
    if peak is not None:
        return peak
    if resource is None:
        return _win_process_memory()[0]
    peak = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return peak if sys.platform == "darwin" else peak * 1024


def _proc_bytes(path: str, field_name: str) -> int | None:
    """A `<field>: <n> kB` line of a /proc file, in bytes."""
    try:
        text = Path(path).read_text(encoding="ascii", errors="replace")
    except OSError:
        return None
    for line in text.splitlines():
        name, _, value = line.partition(":")
        if name == field_name:
            words = value.split()
            return int(words[0]) * 1024 if words and words[0].isdigit() else None
    return None


def current_rss() -> int | None:
    """This process's resident memory; where only the peak is reported (macOS), the peak."""
    rss = _proc_bytes("/proc/self/status", "VmRSS")
    if rss is not None:
        return rss
    if sys.platform == "win32":
        return _win_process_memory()[1]
    return peak_rss_bytes()


def physical_memory() -> int | None:
    if sys.platform == "win32":
        return _win_physical_memory()
    try:
        return os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
    except (ValueError, OSError):
        return None


def _win_process_memory() -> tuple[int | None, int | None]:
    """The (peak, current) working set of this process, from `K32GetProcessMemoryInfo`.

    Layout: https://learn.microsoft.com/en-us/windows/win32/api/psapi/ns-psapi-process_memory_counters
    """
    if sys.platform != "win32":
        return None, None
    import ctypes
    from ctypes import wintypes

    class Counters(ctypes.Structure):
        _fields_ = [
            ("cb", wintypes.DWORD),
            ("PageFaultCount", wintypes.DWORD),
            *(
                (name, ctypes.c_size_t)
                for name in (
                    "PeakWorkingSetSize",
                    "WorkingSetSize",
                    "QuotaPeakPagedPoolUsage",
                    "QuotaPagedPoolUsage",
                    "QuotaPeakNonPagedPoolUsage",
                    "QuotaNonPagedPoolUsage",
                    "PagefileUsage",
                    "PeakPagefileUsage",
                )
            ),
        ]

    kernel32 = ctypes.WinDLL("kernel32")
    kernel32.GetCurrentProcess.restype = wintypes.HANDLE
    kernel32.K32GetProcessMemoryInfo.argtypes = [
        wintypes.HANDLE,
        ctypes.POINTER(Counters),
        wintypes.DWORD,
    ]
    counters = Counters(cb=ctypes.sizeof(Counters))
    if not kernel32.K32GetProcessMemoryInfo(
        kernel32.GetCurrentProcess(), ctypes.byref(counters), counters.cb
    ):
        return None, None
    return counters.PeakWorkingSetSize, counters.WorkingSetSize


def _win_physical_memory() -> int | None:
    """Total physical memory, from `GlobalMemoryStatusEx`.

    Layout: https://learn.microsoft.com/en-us/windows/win32/api/sysinfoapi/ns-sysinfoapi-memorystatusex
    """
    if sys.platform != "win32":
        return None
    import ctypes
    from ctypes import wintypes

    class Status(ctypes.Structure):
        _fields_ = [
            ("dwLength", wintypes.DWORD),
            ("dwMemoryLoad", wintypes.DWORD),
            *(
                (name, ctypes.c_ulonglong)
                for name in (
                    "ullTotalPhys",
                    "ullAvailPhys",
                    "ullTotalPageFile",
                    "ullAvailPageFile",
                    "ullTotalVirtual",
                    "ullAvailVirtual",
                    "ullAvailExtendedVirtual",
                )
            ),
        ]

    kernel32 = ctypes.WinDLL("kernel32")
    kernel32.GlobalMemoryStatusEx.argtypes = [ctypes.POINTER(Status)]
    status = Status(dwLength=ctypes.sizeof(Status))
    return (
        status.ullTotalPhys
        if kernel32.GlobalMemoryStatusEx(ctypes.byref(status))
        else None
    )


def memory_ceiling(
    platform: str, limits: HostLimits, prior_peak: int | None
) -> tuple[int | None, str]:
    """The resident-memory ceiling for one read and its basis.

    The configured ceiling is `memory_bytes`, else `memory_fraction` of `MemAvailable` on Linux and
    of physical memory elsewhere; a prior peak times `peak_headroom` replaces it when lower.
    """
    if limits.memory_bytes is not None:
        configured, basis = limits.memory_bytes, "configured"
    elif limits.memory_fraction is None:
        return None, "unset"
    else:
        available = (
            _proc_bytes("/proc/meminfo", "MemAvailable")
            if platform in LINUX_PLATFORMS
            else None
        )
        total = available if available is not None else physical_memory()
        if total is None:
            return None, "unknown"
        configured = int(total * limits.memory_fraction)
        basis = (
            "fraction-of-MemAvailable"
            if available is not None
            else "fraction-of-physical"
        )
    if prior_peak is not None and int(prior_peak * limits.peak_headroom) < configured:
        return int(prior_peak * limits.peak_headroom), "prior-peak"
    return configured, basis


@dataclass(frozen=True)
class AppliedLimits:
    applied: dict
    missing: dict[str, str]
    ceiling: int | None


class _Unavailable(Exception):
    """A limit this process cannot enforce; the message says why."""


def _rss_check(limits: HostLimits, ceiling: int | None, basis: str) -> dict:
    if ceiling is None:
        raise _Unavailable(f"no memory figure to set the ceiling from ({basis})")
    if current_rss() is None:
        raise _Unavailable("this host reports no resident memory for the reader")
    return {
        "memory_bytes": ceiling,
        "memory_basis": basis,
        "check_every_records": limits.check_every_records,
    }


def _rlimit_as(limits: HostLimits, ceiling: int | None, _basis: str) -> dict:
    if resource is None:
        raise _Unavailable("the resource module is missing")
    size = _proc_bytes("/proc/self/status", "VmSize")
    if ceiling is None or size is None:
        raise _Unavailable("no ceiling, or no address-space size, to set it from")
    cap = size + int(ceiling * limits.backstop_ratio)
    _soft, hard = resource.getrlimit(resource.RLIMIT_AS)
    if hard != resource.RLIM_INFINITY:
        cap = min(cap, hard)
    try:
        resource.setrlimit(resource.RLIMIT_AS, (cap, hard))
    except (OSError, ValueError) as exc:
        raise _Unavailable(
            f"RLIMIT_AS could not be set ({type(exc).__name__})"
        ) from None
    return {"backstop_bytes": cap}


def _nice(limits: HostLimits, _ceiling: int | None, _basis: str) -> dict:
    if not hasattr(os, "nice"):
        raise _Unavailable("os.nice is missing")
    try:
        os.nice(limits.nice)
    except OSError as exc:
        raise _Unavailable(f"nice failed ({type(exc).__name__})") from None
    return {"nice": limits.nice}


def _ionice(_limits: HostLimits, _ceiling: int | None, _basis: str) -> dict:
    exe = shutil.which("ionice")
    if exe is None:
        raise _Unavailable("ionice is not installed")
    try:
        done = subprocess.run(
            [exe, "-c", "2", "-n", "7", "-p", str(os.getpid())],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            timeout=IONICE_TIMEOUT_S,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        raise _Unavailable(f"ionice failed ({type(exc).__name__})") from None
    if done.returncode != 0:
        raise _Unavailable(f"ionice exited {done.returncode}")
    return {"ionice": "best-effort 7"}


ENFORCERS: dict[str, Callable[[HostLimits, int | None, str], dict]] = {
    "rss-check": _rss_check,
    "rlimit-as": _rlimit_as,
    "nice": _nice,
    "ionice": _ionice,
}


def apply_limits(
    platform: str, limits: HostLimits, *, prior_peak: int | None = None
) -> AppliedLimits:
    """Process-wide and irreversible, so only the reading child calls it."""
    ceiling, basis = memory_ceiling(platform, limits, prior_peak)
    applied: dict[str, object] = {
        "read_timeout_s": limits.read_timeout_s,
        "slow_read_s": limits.slow_read_s,
    }
    missing: dict[str, str] = {}
    for limit, mechanisms in ENFORCEMENT.items():
        mechanism = mechanisms.get(platform)
        if mechanism is None:
            missing[limit] = f"not enforceable on {platform}"
            continue
        try:
            applied.update(ENFORCERS[mechanism](limits, ceiling, basis))
        except _Unavailable as why:
            missing[limit] = str(why)
    return AppliedLimits(
        applied, missing, None if "memory_ceiling" in missing else ceiling
    )


class CeilingReached(Exception):
    def __init__(self, rss: int) -> None:
        super().__init__(rss)
        self.rss = rss


class DeadlineReached(Exception):
    pass


class _Meter:
    """Checks the deadline, then resident memory against the ceiling, at each file's start and every `every` records."""

    def __init__(
        self, ceiling: int | None, every: int, deadline: float | None = None
    ) -> None:
        self.ceiling = ceiling
        self.every = max(1, every)
        self.deadline = deadline
        self.count = 0

    def check_deadline(self) -> None:
        if self.deadline is not None and time.monotonic() > self.deadline:
            raise DeadlineReached

    def check(self) -> None:
        self.check_deadline()
        if self.ceiling is None:
            return
        rss = current_rss()
        if rss is not None and rss > self.ceiling:
            raise CeilingReached(rss)

    def tick(self) -> None:
        self.count += 1
        if self.count % self.every == 0:
            self.check()


V1_TALLY = (
    "records",
    "held",
    "orphans",
    "aged",
    "carried",
    "rebuild",
    "filtered",
    "unverified",
    "unreadable",
    "other_schema",
    "unrecognized",
    "set_aside",
)
V1_BLOCKERS = ("unverified", "unreadable", "other_schema", "unrecognized")
V1_PENDING = "old store pending local migration"
SEGMENT = re.compile(r"p-[0-9a-f]{12}")
SESSION_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,199}")
DRIFT_KEYS = ("bad_lines", "incomplete", "unknown")
COUNT_KEYS = (
    "scanned",
    "ingested",
    "skipped_unchanged",
    "skipped_expired",
    "skipped_orphaned",
    "history_prompts",
    "files",
    "bytes",
    "drift",
)
HELLO_KEY_NAMES = (
    "host",
    "platform",
    "config_dir",
    "cc_version",
    "cleanup_period_days",
)


@dataclass(frozen=True)
class RunResult:
    gaps: tuple[Gap, ...]
    diagnostics_path: Path | None
    sources_done: tuple[str, ...]

    @property
    def exit_code(self) -> int:
        return 1 if self.gaps else 0


def _empty_dict_list() -> list[dict[str, Any]]:
    return []


def _empty_key_list() -> list[tuple[str, str]]:
    return []


def _empty_gap_list() -> list[Gap]:
    return []


@dataclass
class RemoteRead:
    hello: dict[str, Any] | None = None
    records: list[dict[str, Any]] = field(default_factory=_empty_dict_list)
    gone: list[tuple[str, str]] = field(default_factory=_empty_key_list)
    diags: list[dict[str, Any]] = field(default_factory=_empty_dict_list)
    gaps: list[Gap] = field(default_factory=_empty_gap_list)
    end: dict[str, Any] | None = None
    v1: dict[str, Any] | None = None
    returncode: int | None = None


@dataclass(frozen=True)
class RemoteReadConfig:
    fingerprints: Iterable[dict[str, Any]] = ()
    options: dict[str, Any] | None = None
    data_dir: str | None = None
    timeout_s: float | None = None
    on_message: Callable[[dict[str, Any]], None] | None = None


@dataclass(frozen=True)
class RunConfig:
    store_dir: str | Path
    retry_argv: Sequence[str]
    retention_days: float
    kind: str = "ingest"
    only: Iterable[str] | None = None
    fingerprints: Callable[[SourceEntry], Iterable[dict[str, Any]]] | None = None
    options: dict[str, Any] | None = None
    source_options: Callable[[SourceEntry], dict[str, Any]] | None = None
    data_dir: str | Path | None = None
    lock_name: str = LOCK_NAME


def cleanup_period_days(config_dir: Path) -> int | None:
    """The configured `cleanupPeriodDays`, the default when unset, None when settings.json cannot be read."""
    try:
        settings: object = json.loads(
            (config_dir / "settings.json").read_text(encoding="utf-8")
        )
    except FileNotFoundError:
        return DEFAULT_CLEANUP_DAYS
    except (OSError, ValueError):
        return None
    if not isinstance(settings, dict):
        return DEFAULT_CLEANUP_DAYS
    mapping = cast(dict[str, object], settings)
    if "cleanupPeriodDays" not in mapping:
        return DEFAULT_CLEANUP_DAYS
    days = mapping["cleanupPeriodDays"]
    return (
        days
        if isinstance(days, int) and not isinstance(days, bool) and days >= 1
        else None
    )


def _safe_session_id(value: object) -> bool:
    return (
        isinstance(value, str)
        and SESSION_ID.fullmatch(value) is not None
        and ".." not in value
    )


def _safe_segment(value: object) -> bool:
    return isinstance(value, str) and SEGMENT.fullmatch(value) is not None


class _ShippedFile:
    """A data entry read where `redact.load_redactor` expects a path."""

    def __init__(self, name: str, data: bytes) -> None:
        self.name = name
        self._data = data

    def read_text(self, encoding: str = "utf-8") -> str:
        return self._data.decode(encoding)


def _emit(message: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(message) + "\n")
    sys.stdout.flush()


def _is_count(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 0


def _is_days(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 1


def _count_arg(args: dict[str, Any], key: str) -> int:
    """A non-negative count the caller sets; 0, which stores no excerpt and flags no turn, when unset."""
    value = args.get(key)
    return (
        value
        if isinstance(value, int) and not isinstance(value, bool) and value >= 0
        else 0
    )


def _epoch_arg(args: dict[str, Any], key: str) -> float | None:
    value = args.get(key)
    return (
        float(value)
        if isinstance(value, (int, float)) and not isinstance(value, bool)
        else None
    )


def _floored_cutoff(args: dict[str, Any], cleanup_days_val: object) -> float | None:
    """The `cutoff`, moved back to this source's own `cleanupPeriodDays` when `retention_floor` is set."""
    cutoff = _epoch_arg(args, "cutoff")
    if (
        cutoff is None
        or not args.get("retention_floor")
        or not _is_days(cleanup_days_val)
    ):
        return cutoff
    return min(cutoff, time.time() - cleanup_days_val * 86400)


def _mtime(path: Path) -> float:
    try:
        return path.stat().st_mtime
    except OSError:
        return math.inf


@dataclass(frozen=True)
class Window:
    """Which transcripts an ingest reads: none modified before `cutoff` or `since`, and only `sessions` when set."""

    cutoff: float | None
    since: float | None
    sessions: set[str]

    def expires(self, main: Path) -> bool:
        return self.cutoff is not None and _mtime(main) < self.cutoff

    def passes_over(self, main: Path) -> bool:
        return (bool(self.sessions) and main.stem not in self.sessions) or (
            self.since is not None and _mtime(main) < self.since
        )


@dataclass(frozen=True)
class _CarryOverContext:
    mains: dict[tuple[str, str], Path]
    known: set[tuple[str, str]]
    unlisted: set[str]
    window: Window
    meter: _Meter


def _carry_over_record(
    key: tuple[str, str],
    record: dict[str, Any],
    ctx: _CarryOverContext,
    tally: dict[str, int],
    rebuild: list[list[str]],
) -> None:
    tally["records"] += 1
    main = ctx.mains.get(key)
    if key in ctx.known:
        tally["held"] += 1
    elif main is None and key[0] in ctx.unlisted:
        tally["unverified"] += 1
    elif main is not None and not ctx.window.expires(main):
        rebuild.append(list(key))
        tally["filtered"] += int(ctx.window.passes_over(main))
    else:
        tally["orphans" if main is None else "aged"] += 1
        tally["carried"] += 1
        _emit(
            {
                "kind": "carried_over",
                "project": key[0],
                "session_id": key[1],
                "record": record,
            }
        )


def _carry_over_entry(
    entry: tuple[str, str],
    store: Path,
    schema: object,
    ctx: _CarryOverContext,
    out: tuple[dict[str, int], list[list[str]]],
) -> None:
    rel, kind = entry
    tally, rebuild = out
    ctx.meter.tick()
    path = store / rel
    parts = Path(rel).parts
    if kind == "dir" and len(parts) == 1 and _safe_segment(parts[0]):
        return
    plain = kind == "file" and len(parts) == 2 and path.suffix == ".json"
    key = (parts[0], path.stem) if plain else ("", "")
    if not (_safe_segment(key[0]) and _safe_session_id(key[1])):
        tally["unrecognized"] += 1
        return
    if session_record.ORPHANED in key[1]:
        tally["set_aside"] += 1
        return
    try:
        raw_record = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        tally["unreadable"] += 1
        return
    if not isinstance(raw_record, dict):
        tally["unreadable"] += 1
        return
    record = cast(dict[str, Any], raw_record)
    if record.get("schema") != schema:
        tally["other_schema"] += 1
        return
    _carry_over_record(key, record, ctx, tally, rebuild)


def _carry_over(v1: dict[str, Any], ctx: _CarryOverContext) -> None:
    """Account for every file of the old store at `v1["store"]`, reading only, and send what the caller must keep."""
    store = Path(str(v1.get("store", ""))).expanduser()
    linked = store.is_symlink() or store.parent.is_symlink()
    if not (linked or store.is_dir()):
        return
    if not v1.get("own"):
        _emit({"kind": "diag", "event": "info", "message": V1_PENDING})
    tally: dict[str, int] = dict.fromkeys(V1_TALLY, 0)
    rebuild: list[list[str]] = []
    if linked:
        tally["unrecognized"] = 1
        _emit({"kind": "v1", **tally, "rebuild_keys": rebuild, "entries": []})
        return
    entries = v1_entries(store)
    schema = v1.get("schema")
    for entry in entries:
        _carry_over_entry(entry, store, schema, ctx, (tally, rebuild))
    tally["rebuild"] = len(rebuild)
    _emit(
        {
            "kind": "v1",
            **tally,
            "rebuild_keys": rebuild,
            "entries": [list(entry) for entry in entries],
        }
    )


def v1_entries(store: Path) -> list[tuple[str, str]]:
    """Every entry under `store`, sorted: its POSIX path relative to `store` and its lstat type."""
    found: list[tuple[str, str]] = []

    def unlistable(exc: OSError) -> None:
        found.append(
            (Path(str(exc.filename)).relative_to(store).as_posix(), "unlistable")
        )

    for top, dirs, files in os.walk(store, onerror=unlistable, followlinks=False):
        base = Path(top)
        for name in (*files, *dirs):
            path = base / name
            try:
                mode = path.lstat().st_mode
            except OSError:
                continue
            kind = (
                "link"
                if stat.S_ISLNK(mode)
                else "file"
                if stat.S_ISREG(mode)
                else "dir"
                if stat.S_ISDIR(mode)
                else "other"
            )
            found.append((path.relative_to(store).as_posix(), kind))
    return sorted(found)


def _list_transcripts(projects: Path) -> tuple[list[Path], set[str]] | None:
    """Every `<project>/<session>.jsonl` under `projects`, in path order, and unlisted project segments."""
    try:
        with os.scandir(projects) as entries:
            dirs = [
                entry
                for entry in entries
                if not entry.name.startswith(".") and entry.is_dir()
            ]
    except OSError:
        return None
    mains: list[Path] = []
    unlisted: set[str] = set()
    for project in dirs:
        try:
            with os.scandir(project.path) as entries:
                mains.extend(
                    Path(entry.path)
                    for entry in entries
                    if entry.name.endswith(".jsonl")
                    and not entry.name.startswith(".")
                    and entry.is_file()
                )
        except OSError:
            unlisted.add(session_record.project_segment(project.name))
    return sorted(mains), unlisted


def _stopped(
    stop: Exception, meter: _Meter, counts: dict[str, Any], timeout_s: float
) -> None:
    if isinstance(stop, CeilingReached):
        detail = (
            f"stopped at {stop.rss} bytes resident, over the {meter.ceiling}-byte memory ceiling, "
            f"after {counts['ingested']} sessions"
        )
    else:
        detail = f"stopped at its own {timeout_s:g} s read time limit, after {counts['ingested']} sessions"
    _emit({"kind": "gap", "gap": "partial", "detail": detail})


def _count(counts: dict[str, Any], fp: dict[str, Any], record: dict[str, Any]) -> None:
    parse = cast(dict[str, Any], record.get("parse") or {})
    counts["ingested"] += 1
    counts["files"] += int(parse.get("files", 0))
    counts["bytes"] += sum(
        int(fp.get(key, 0)) for key in ("main_size", "sub_size", "wf_size")
    )
    for key in DRIFT_KEYS:
        counts["drift"][key] += int(parse.get(key, 0))


def cleanup_days(read: RemoteRead, last_cleanup: int | None) -> tuple[int, str]:
    """A source's `cleanupPeriodDays` and its basis."""
    reported = (read.hello or {}).get("cleanup_period_days")
    if _is_days(reported):
        return reported, "hello"
    if last_cleanup is not None:
        return last_cleanup, "prior-diagnostics"
    return DEFAULT_CLEANUP_DAYS, "default"


def _source_diag(
    entry: SourceEntry,
    read: RemoteRead,
    elapsed: float,
    gap_count: int,
    last_cleanup: int | None,
) -> dict[str, Any]:
    """One source's diagnostics; the reader's own figures are data from that host, kept as sent."""
    end = read.end or {}
    cleanup, basis = cleanup_days(read, last_cleanup)
    empty_limits: dict[str, Any] = {}
    limits = next((d for d in read.diags if d.get("event") == "limits"), empty_limits)
    hello = read.hello or {}
    stamped: dict[str, Any] | None = (
        cast(
            dict[str, Any],
            cast(Any, session_record).provenance(entry.name, hello, entry.platform),
        )
        if read.hello is not None
        else None
    )
    drift = end.get("drift")
    if isinstance(drift, dict):
        drift = {
            **cast(dict[str, Any], drift),
            "platform_mismatch": int(
                stamped is not None and stamped["platform"] != entry.platform
            ),
        }
    return {
        "name": entry.name,
        "host": entry.host,
        "platform": entry.platform,
        "remote": entry.via is not None,
        "reported": {
            key: hello.get(key) for key in (*HELLO_KEY_NAMES, "mounted_platform")
        },
        "provenance": stamped,
        "duration_s": round(elapsed, 3),
        "lock": end.get("lock"),
        **{key: end.get(key) for key in COUNT_KEYS},
        "drift": drift,
        "peak_rss": end.get("peak_rss_bytes"),
        "limits_applied": limits.get("applied", {}),
        "limits_missing": limits.get("missing", {}),
        "warnings": [
            str(d.get("message")) for d in read.diags if d.get("event") == "warning"
        ],
        "info": [str(d.get("message")) for d in read.diags if d.get("event") == "info"],
        "v1": {key: read.v1[key] for key in V1_TALLY} if read.v1 else None,
        "cleanup_period_days": cleanup,
        "cleanup_period_days_basis": basis,
        "gaps": gap_count,
    }


def _prior_sources(diagnostics_dir: Path) -> Iterable[tuple[str, dict[str, Any]]]:
    """(started_at, source) for each named source entry of each retained diagnostics record."""
    reader: Any = cast(Any, transcript_sources).read_diagnostics
    for _path, raw_record in reader(diagnostics_dir):
        record = cast(dict[str, Any], raw_record)
        sources = record.get("sources")
        for raw_source in (
            cast(list[object], sources) if isinstance(sources, list) else ()
        ):
            if isinstance(raw_source, dict):
                source = cast(dict[str, Any], raw_source)
                if isinstance(source.get("name"), str):
                    yield str(record.get("started_at") or ""), source


def _prior_peaks(diagnostics_dir: Path) -> dict[str, int]:
    """The highest `peak_rss` each source reached in the retained diagnostics records."""
    peaks: dict[str, int] = {}
    for _started, source in _prior_sources(diagnostics_dir):
        name, peak = str(source["name"]), source.get("peak_rss")
        if isinstance(peak, int) and not isinstance(peak, bool) and peak > 0:
            peaks[name] = max(peaks.get(name, 0), peak)
    return peaks


def last_cleanup_days(diagnostics_dir: str | Path) -> dict[str, int]:
    """Each source's `cleanupPeriodDays` as its own reader last reported it in the retained diagnostics records."""
    latest: dict[str, tuple[str, int]] = {}
    for started, source in _prior_sources(Path(diagnostics_dir)):
        reported = source.get("reported")
        days = (
            cast(dict[str, Any], reported).get("cleanup_period_days")
            if isinstance(reported, dict)
            else None
        )
        name = str(source["name"])
        if _is_days(days) and started >= latest.get(name, ("", 0))[0]:
            latest[name] = (started, days)
    return {name: days for name, (_started, days) in latest.items()}
