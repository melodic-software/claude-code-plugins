#!/usr/bin/env python3
"""Read-only slowness-diagnostic capture for a Claude Code installation.

Run at the moment a machine or session feels slow. Captures, in one JSON
report, the evidence needed to separate the four documented suspects behind
Claude Code slowness: accumulated install-tree state, a version regression,
component (plugin/MCP) bloat, and the fan-out layer (hooks, statusline,
spawn cost, and subagent concurrency ceilings). On Windows a kernel
object-type census adds the host-level floor beneath all four: a Token-object
leak that makes every process creation cost seconds whatever Claude Code
does. Retention-sweep health and environment facts come with it. Every
phase is timed, and the timings are
themselves measurements: a census walk that takes minutes on the live tree
is the same cost the product's own retention sweep pays on that tree.

Hard rules, enforced in code:

- **Reports; never mutates.** No file under any scanned root is written,
  renamed, deleted, or touched. The engine writes only its stdout.
- **Content reads are allowlisted** to `settings.json`, `.last-cleanup`, and
  the non-secret hook manifests named in ALLOWLISTED_READS. Everything else,
  including `~/.claude.json` and `history.jsonl`, whose values can carry
  tokens and prompts, is stat-only: name, size, mtime.
- **Never runs a discovered hook, statusline command, or MCP server.** Those
  are third-party commands with arbitrary side effects, so timing one by
  executing it would make this engine a mutator. The fan-out probes
  enumerate configured commands and measure a no-op spawn baseline instead;
  attribution of a specific hook's cost is the operator's step, not ours.
- **Never elevates.** Windows Defender guidance is emitted as advisory text.

Python 3.11+, standard library only.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
from collections.abc import Callable
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, NamedTuple, cast

_LIB_DIR = Path(__file__).resolve().parents[3] / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import transcript_sources  # noqa: E402  (path set above; plugin-bundled module)
from spawn_noise import (  # noqa: E402  (path set above; plugin-bundled module)
    BIMODAL_SPREAD_RATIO,
    NOOP_SPAWN,
    SLOW_SPAWN_FLOOR_MS,
    SPAWN_SAMPLES,
    spawn_probe,
    summarize_spawn_samples,
)

__all__ = [
    "BIMODAL_SPREAD_RATIO",
    "NOOP_SPAWN",
    "SLOW_SPAWN_FLOOR_MS",
    "SPAWN_SAMPLES",
    "spawn_probe",
    "summarize_spawn_samples",
]

MIN_PYTHON = (3, 11)

ACTIVE_SESSION_WINDOW_S = 3600
STALE_SWEEP_DAYS = 2.0
SUBPROCESS_TIMEOUT_S = 20

SCOPE_PRECEDENCE = ("local", "project", "user")

ALLOWLISTED_READS = (
    "settings.json",
    ".last-cleanup",
    "hooks.json",
    "installed_plugins.json",
)

PROC_TEXT_READS = frozenset({"status", "stat"})
PROC_LINK_READS = frozenset({"exe"})
PROC_ROOT = Path("/proc")
RUNTIME_IMAGE_NAMES = frozenset({"node", "node.exe", "bun", "bun.exe"})
SESSION_IMAGE_NAMES = frozenset({"claude", "claude.exe"})
PF_KTHREAD = 0x00200000
KTHREAD_CLASSIFY_CAP = 50
SHORTLIST_SIZE = 10

POPULATION_GAP_S = 3.0
ORPHAN_MIN_AGE_HOURS = 24.0
ORPHAN_CANDIDATE_NAMES = frozenset(
    {
        "bash",
        "bash.exe",
        "sh",
        "sh.exe",
        "zsh",
        "dash",
        "pwsh",
        "pwsh.exe",
        "powershell",
        "powershell.exe",
        "cmd",
        "cmd.exe",
        "conhost.exe",
        "node",
        "node.exe",
        "bun",
        "bun.exe",
        "cygwin-console-helper.exe",
    }
)
DEAD_PARENT_CENSUS_MIN_AGE_SECONDS = 5.0
DEAD_PARENT_CENSUS_EXTRA_NAMES = frozenset(
    {
        "tail.exe",
        "grep.exe",
        "sleep.exe",
        "cat.exe",
        "rm.exe",
        "du.exe",
    }
)
DEAD_PARENT_BY_CPU_SIZE = 10

CLAUDE_ON_PATH_NAMES = ("claude", "claude.exe", "claude.cmd")
DOCTOR_ROUTE = "run `claude doctor`"
UNCLASSIFIED_LAYOUT_NOTE = (
    "official docs publish a binary path only for the native installer; Homebrew, WinGet, "
    "apt/dnf/apk, npm-global and direct-download installs land wherever they land"
)

PER_TOOL_CALL_EVENTS = frozenset(
    {
        "PreToolUse",
        "PostToolUse",
        "PostToolUseFailure",
        "PermissionRequest",
        "PermissionDenied",
    }
)
PER_TURN_EVENTS = frozenset(
    {"Stop", "SubagentStop", "UserPromptSubmit", "Notification"}
)

MATCHER_EXACT_CHARS = re.compile(r"^[A-Za-z0-9_\- ,|]+$")
MATCHER_MATCH_ALL = frozenset({"*", ""})

PROJECTION_FILE_KINDS = (".md", ".py", ".sh", ".ts", ".json", "other")
PROJECTION_OTHER_KIND = "other"
FILE_WRITING_TOOLS = ("Write", "Edit", "NotebookEdit")
PROJECTION_TOOLS = (*FILE_WRITING_TOOLS, "Bash")
IF_EXTENSION_GATE = re.compile(
    r"^(?P<tool>Edit|Write)\((?P<dir>(?:\*\*/)?(?:[^()*{},\s/]+/)*)\*(?P<suffix>(?:\.[A-Za-z0-9_]+)+)\)$"
)

HOOK_PARALLEL_NOTE = (
    "Hooks on one event run in parallel, so wall-clock cost is roughly the slowest hook "
    "plus contention, NOT the sum of their timings. This engine enumerates configured "
    "hooks and never executes one; a hook is third-party code with arbitrary side "
    "effects, and running it would make this capture a mutation."
)
HOOK_ANCHOR_NOTE = (
    "An `if` rule matches only under its anchor, so an edit to a file outside the project "
    "directory never matches one; the projection counts those rows as firing and over-counts "
    "there."
)
SETTINGS_SOURCES = frozenset({"settings.json", "project settings.json"})
HOOK_DEDUP_NOTE = (
    "Handlers from settings files that spawn the same command and arguments count once toward "
    "the floor; each extra copy is listed in `unclassified_rows` and counted toward the "
    "ceiling only, because which fields make two handlers the same is not modeled. Plugin and "
    "skill copies are never collapsed."
)
SETTINGS_DUPLICATE_REASON = (
    "duplicate settings handler: an earlier settings-file handler spawns the same command and "
    "arguments, so this copy counts toward the ceiling only (see HOOK_DEDUP_NOTE)"
)
SHELL_TOKENS = ("bash", "sh", "zsh", "pwsh", "powershell", "cmd")
COMMAND_POSITION_PREDECESSORS = frozenset(
    {"exec", "env", "sudo", "nohup", "command", "|", "||", "&&", ";"}
)
SHELL_COMMAND_FLAG = "-c"
OPERATOR_RUN = re.compile(r"([;|&]+)")
QUOTED_SENTINELS = {" ": "\x00", ";": "\x01", "|": "\x02", "&": "\x03"}
SENTINEL_CHARACTERS = {sentinel: raw for raw, sentinel in QUOTED_SENTINELS.items()}
QUOTE_CHARACTERS = "\"'"
GIT_BASH_PATH_ENV = "CLAUDE_CODE_GIT_BASH_PATH"
ACCEPTED_GIT_BASH_NAMES = frozenset({"bash.exe", "sh.exe", "bash", "sh"})

HARNESS_WRAPPER_NOTE = (
    "Shell form (no `args`) hands the whole `command` string to a shell before its first word "
    "runs, and the statusline command runs in a shell the same way, so a shell-form command "
    "that then spells a shell of its own puts at least two shells in the chain. That is the "
    "`shell-form-hook-names-a-second-shell` finding. A shell-form command naming no shell is "
    "still run inside the harness's shell, so an empty finding list is not an unwrapped hook. "
    "The wrapping shell is `sh -c` on macOS and Linux, Git Bash on Windows, PowerShell when "
    'Git Bash is not installed, or, when a hook sets its own `shell` field ("bash" or '
    '"powershell"), the one that field names; this engine does not read that field. '
    "Exec form (`args` present) is spawned directly and has no shell. Which bash Windows "
    "resolves to is reported in `fan_out.shell_resolution`. This engine reads the configured "
    "string and never runs it, so it names the documented floor and counts nothing beyond it. "
    "(https://code.claude.com/docs/en/hooks.md and "
    "https://code.claude.com/docs/en/statusline.md, verified 2026-09-20; recheck when "
    "hooks.md's shell-form paragraph changes, when either of that statusline page's shell "
    "sentences changes, when the `shell` field's accepted-value list changes, or when `args` "
    "gains a documented no-shell variant for shell form.)"
)

CONCURRENCY_ENV_DEFAULTS = {
    "CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": 20,
    "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": 3,
    "CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS": None,
}
TRUTHINESS_GATED_ENV = frozenset({"CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS"})

KERNEL_OBJECT_TYPES = (
    "Token",
    "Process",
    "Thread",
    "Key",
    "File",
    "Section",
    "Event",
    "EtwRegistration",
)
TOKEN_LEAK_OBJECTS = 250_000
PAGED_POOL_HIGH_MB = 4096

_OBJECT_TYPES_INFORMATION = 3
_OBJECT_TYPES_HEADER_BYTES = 8
_OBJECT_TYPE_INFORMATION_BYTES = 0x68
_OTI_NAME_LENGTH = 0x00
_OTI_NAME_MAXIMUM_LENGTH = 0x02
_OTI_NAME_BUFFER = 0x08
_OTI_TOTAL_OBJECTS = 0x10
_OTI_TOTAL_HANDLES = 0x14
_OTI_HIGH_WATER_OBJECTS = 0x28
_OTI_HIGH_WATER_HANDLES = 0x2C


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def iso_utc(epoch: float) -> str:
    """An epoch timestamp as the UTC, second-precision string every section emits."""
    return datetime.fromtimestamp(epoch, timezone.utc).isoformat(timespec="seconds")


def timed(fn, *args, **kwargs):
    t0 = time.perf_counter()
    result = fn(*args, **kwargs)
    return result, round(time.perf_counter() - t0, 3)


def within(child: Path, base: Path) -> bool:
    """True when `child` resolves inside `base`.

    Both sides are resolved before the containment test, because a string prefix match calls
    `/srv/projects-old` a child of `/srv/projects`.
    """
    try:
        return child.resolve().is_relative_to(base.resolve())
    except (OSError, ValueError):
        return False


def claude_on_path(path_value: str | None = None) -> list[str]:
    """Every file named `claude` on the engine process PATH, in PATH order.

    More than one is the hazard the install docs name: the binary this engine probed is the
    first hit, which need not be the one the operator's shell runs.
    """
    raw = os.environ.get("PATH", os.defpath) if path_value is None else path_value
    hits: list[str] = []
    for entry in raw.split(os.pathsep):
        if not entry:
            continue
        for name in CLAUDE_ON_PATH_NAMES:
            candidate = Path(entry) / name
            candidate_str = str(candidate)
            if candidate.is_file() and candidate_str not in hits:
                hits.append(candidate_str)
    return hits


def cli_layout(probe_path: str, resolved_path: str, home: Path | None = None) -> str:
    """Classify the probed binary against the only install paths the docs publish."""
    base = home or Path.home()
    native_bin = base / ".local" / "bin"
    if within(Path(resolved_path), base / ".local" / "share" / "claude" / "versions"):
        return "documented-native"
    if Path(probe_path) in {native_bin / "claude", native_bin / "claude.exe"}:
        return "documented-native"
    legacy = base / ".claude" / "local"
    if within(Path(resolved_path), legacy) or within(Path(probe_path), legacy):
        return "legacy-local-npm"
    return "unclassified"


def cli_probe_provenance(
    probe_path: str,
    project_dir: Path | None = None,
    home: Path | None = None,
    cwd: Path | None = None,
    path_value: str | None = None,
) -> dict:
    """Say WHICH `claude` was measured and how it was found, never which installer put it there.

    `shutil.which` searches the engine process PATH, which is not the operator's login shell
    PATH, so a report naming only a version cannot be checked against the binary the operator
    actually runs. Everything here is a path observation; the verdict on a duplicated or
    misplaced install belongs to the first-party install diagnostics.
    """
    resolved_path = str(Path(probe_path).resolve())
    base = Path(project_dir) if project_dir is not None else Path(cwd or Path.cwd())
    layout = cli_layout(probe_path, resolved_path, home)
    resolved = Path(resolved_path)
    findings: list[dict] = []
    if within(resolved, base) or any(part == "node_modules" for part in resolved.parts):
        findings.append({"finding": "cli-probe-project-local", "route": DOCTOR_ROUTE})
    on_path = claude_on_path(path_value)
    if len(on_path) > 1:
        findings.append({"finding": "cli-multiple-on-path", "route": DOCTOR_ROUTE})
    block = {
        "probe_path": probe_path,
        "exe": probe_path,
        "resolved_path": resolved_path,
        "path_searched": "engine process PATH (not the operator's login shell)",
        "layout": layout,
        "containment_base": str(base),
        "containment_base_source": "project-dir" if project_dir is not None else "cwd",
        "on_path": on_path,
        "findings": findings,
    }
    if layout == "unclassified":
        block["layout_note"] = UNCLASSIFIED_LAYOUT_NOTE
    return block


def cli_version(project_dir: Path | None = None) -> dict:
    exe = shutil.which("claude")
    if not exe:
        return {"version": None, "error": "claude not on PATH"}
    provenance = cli_probe_provenance(exe, project_dir)
    try:
        out, elapsed = timed(
            subprocess.run,
            [exe, "--version"],
            capture_output=True,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_S,
        )
        version = out.stdout.strip() or None
        return {
            "version": version,
            **provenance,
            "seconds": elapsed,
            "slow_version_probe": elapsed > 5.0,
            "valid_for_version": version,
            "valid_for_version_note": (
                "outside the native layout the binary path changes on update, so the resolved "
                "path is valid for this version only; re-probe rather than trusting it later"
            ),
        }
    except subprocess.TimeoutExpired:
        return {
            "version": None,
            **provenance,
            "error": f"--version timed out after {SUBPROCESS_TIMEOUT_S}s (itself a finding)",
        }
    except OSError as exc:
        return {"version": None, **provenance, "error": str(exc)}


def sweep_health(root: Path) -> dict:
    health: dict = {
        "settings_parse_ok": None,
        "cleanup_period_days": None,
        "cleanup_evidence": None,
        "last_cleanup_age_days": None,
        "findings": [],
    }
    settings = root / "settings.json"
    if settings.is_file():
        try:
            parsed = json.loads(settings.read_text(encoding="utf-8"))
            health["settings_parse_ok"] = True
            if isinstance(parsed, dict) and "cleanupPeriodDays" in parsed:
                health["cleanup_period_days"] = parsed["cleanupPeriodDays"]
                health["cleanup_evidence"] = "measured"
            else:
                health["cleanup_period_days"] = 30
                health["cleanup_evidence"] = "documented-default"
        except (json.JSONDecodeError, OSError):
            health["settings_parse_ok"] = False
            health["findings"].append("settings-unparsable-pauses-sweep")
    else:
        health["cleanup_period_days"] = 30
        health["cleanup_evidence"] = "documented-default"
    sentinel = root / ".last-cleanup"
    if sentinel.is_file():
        try:
            age = (utc_now().timestamp() - sentinel.stat().st_mtime) / 86400.0
            health["last_cleanup_age_days"] = round(age, 2)
            if age > STALE_SWEEP_DAYS:
                health["findings"].append("last-cleanup-stale")
        except OSError:
            pass
    else:
        health["findings"].append("last-cleanup-sentinel-absent")
    return health


def _stat_size(path: Path) -> int:
    try:
        return path.stat().st_size
    except OSError:
        return 0


def tree_census(root: Path) -> dict:
    """Timed stat-walk of the whole tree. The duration IS the sweep-cost proxy."""
    entries: dict[str, dict] = {}
    total_files = 0
    total_bytes = 0
    t0 = time.perf_counter()
    for top in sorted(root.iterdir(), key=lambda p: p.name):
        files = 0
        size = 0
        if top.is_dir() and not top.is_symlink():
            for dirpath, _dirnames, filenames in os.walk(top, followlinks=False):
                files += len(filenames)
                base_dir = Path(dirpath)
                for name in filenames:
                    size += _stat_size(base_dir / name)
        elif top.is_file():
            files = 1
            size = _stat_size(top)
        entries[top.name] = {"files": files, "mb": round(size / 1048576, 2)}
        total_files += files
        total_bytes += size
    walk_seconds = round(time.perf_counter() - t0, 3)
    top_by_files = sorted(entries.items(), key=lambda kv: kv[1]["files"], reverse=True)[
        :5
    ]
    return {
        "walk_seconds": walk_seconds,
        "total_files": total_files,
        "total_mb": round(total_bytes / 1048576, 2),
        "files_per_second": round(total_files / walk_seconds, 0)
        if walk_seconds > 0
        else None,
        "top_entries_by_file_count": dict(top_by_files),
        "note": "walk_seconds approximates one retention-sweep stat pass over this tree on this volume right now",
    }


def home_root_state() -> dict:
    """Stat-only. Values inside these files are never read."""
    home = Path.home()
    out: dict = {"note": "stat-only by contract; values never read"}
    for name in (".claude.json", ".claude.json.backup"):
        p = home / name
        if p.is_file():
            st = p.stat()
            out[name] = {
                "kb": round(st.st_size / 1024, 1),
                "mtime": iso_utc(st.st_mtime),
            }
    remnants = [p.name for p in home.glob(".claude.json.tmp.*")]
    out["tmp_remnants"] = {"count": len(remnants), "sample": remnants[:5]}
    return out


def history_state(root: Path) -> dict:
    p = root / "history.jsonl"
    if not p.is_file():
        return {"present": False}
    st = p.stat()
    return {
        "present": True,
        "mb": round(st.st_size / 1048576, 2),
        "mtime": iso_utc(st.st_mtime),
        "note": (
            "stat-only (holds typed prompts); the age sweep does not remove it, but one documented "
            "configuration trims it, so read the claude-directory kept-paths row before saying it "
            "grows forever"
        ),
    }


def session_census(root: Path) -> dict:
    projects = root / "projects"
    if not projects.is_dir():
        return {"projects_present": False}
    now = utc_now().timestamp()
    transcripts = 0
    total_bytes = 0
    active: list[str] = []
    largest = {"path": None, "mb": 0.0}
    project_dirs = 0
    for proj in projects.iterdir():
        if not proj.is_dir():
            continue
        project_dirs += 1
        for p in proj.rglob("*.jsonl"):
            try:
                st = p.stat()
            except OSError:
                continue
            transcripts += 1
            total_bytes += st.st_size
            mb = st.st_size / 1048576
            if mb > largest["mb"]:
                largest = {
                    "path": p.relative_to(projects).as_posix(),
                    "mb": round(mb, 2),
                }
            if (
                now - st.st_mtime < ACTIVE_SESSION_WINDOW_S
                and "subagents" not in p.parts
            ):
                active.append(p.relative_to(projects).as_posix())
    return {
        "projects_present": True,
        "project_dirs": project_dirs,
        "transcript_files": transcripts,
        "transcript_mb": round(total_bytes / 1048576, 2),
        "largest_transcript": largest,
        "active_last_hour": {"count": len(active), "sample": active[:10]},
    }


def plugin_fleet(root: Path) -> dict:
    plugins = root / "plugins"
    if not plugins.is_dir():
        return {"present": False}
    out: dict = {"present": True}
    for sub in ("cache", "marketplaces", "data"):
        d = plugins / sub
        if d.is_dir():
            out[sub + "_entries"] = sum(1 for _ in d.iterdir())
    out["note"] = (
        "counts only; enablement and scope verdicts belong to /harness-ops:plugins-audit"
    )
    return out


def parse_object_types(base: int) -> dict[str, dict]:
    """Walk the OBJECT_TYPES_INFORMATION block at address `base` into {type name: counters}.

    Pure memory reads against the x64 layout, so a synthetic block exercises it on any
    platform. Names are decoded as UTF-16LE bytes rather than through `wstring_at`, whose
    `wchar_t` is four bytes on Linux and would misread the same block there.
    """
    import ctypes

    def u16(address: int) -> int:
        return ctypes.c_uint16.from_address(address).value

    def u32(address: int) -> int:
        return ctypes.c_uint32.from_address(address).value

    table: dict[str, dict] = {}
    offset = _OBJECT_TYPES_HEADER_BYTES
    for _ in range(u32(base)):
        entry = base + offset
        name_length = u16(entry + _OTI_NAME_LENGTH)
        name_maximum = u16(entry + _OTI_NAME_MAXIMUM_LENGTH)
        name_buffer = ctypes.c_void_p.from_address(entry + _OTI_NAME_BUFFER).value
        name = (
            ctypes.string_at(name_buffer, name_length).decode("utf-16-le")
            if name_buffer and name_length
            else ""
        )
        table[name] = {
            "objects": u32(entry + _OTI_TOTAL_OBJECTS),
            "handles": u32(entry + _OTI_TOTAL_HANDLES),
            "high_water_objects": u32(entry + _OTI_HIGH_WATER_OBJECTS),
            "high_water_handles": u32(entry + _OTI_HIGH_WATER_HANDLES),
        }
        offset += _OBJECT_TYPE_INFORMATION_BYTES + ((name_maximum + 7) & ~7)
    return table


def _windows_object_type_table() -> dict[str, dict]:
    """Query the kernel's object-type table. Read-only, unprivileged, one syscall."""
    import ctypes

    ntdll = ctypes.WinDLL("ntdll")
    ntdll.NtQueryObject.restype = ctypes.c_long
    ntdll.NtQueryObject.argtypes = [
        ctypes.c_void_p,
        ctypes.c_int,
        ctypes.c_void_p,
        ctypes.c_uint32,
        ctypes.POINTER(ctypes.c_uint32),
    ]
    size = 1 << 20
    block = ctypes.create_string_buffer(size)
    needed = ctypes.c_uint32(0)
    status = ntdll.NtQueryObject(
        None, _OBJECT_TYPES_INFORMATION, block, size, ctypes.byref(needed)
    )
    if status != 0:
        raise OSError(
            f"NtQueryObject(ObjectTypesInformation) failed: NTSTATUS 0x{status & 0xFFFFFFFF:08X}"
        )
    return parse_object_types(ctypes.addressof(block))


def _windows_performance_info() -> dict:
    """Pool usage, system-wide handle/process/thread totals, and uptime via GetPerformanceInfo."""
    import ctypes

    class PerformanceInformation(ctypes.Structure):
        _fields_ = [
            ("cb", ctypes.c_uint32),
            ("CommitTotal", ctypes.c_size_t),
            ("CommitLimit", ctypes.c_size_t),
            ("CommitPeak", ctypes.c_size_t),
            ("PhysicalTotal", ctypes.c_size_t),
            ("PhysicalAvailable", ctypes.c_size_t),
            ("SystemCache", ctypes.c_size_t),
            ("KernelTotal", ctypes.c_size_t),
            ("KernelPaged", ctypes.c_size_t),
            ("KernelNonpaged", ctypes.c_size_t),
            ("PageSize", ctypes.c_size_t),
            ("HandleCount", ctypes.c_uint32),
            ("ProcessCount", ctypes.c_uint32),
            ("ThreadCount", ctypes.c_uint32),
        ]

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    get_info = getattr(kernel32, "K32GetPerformanceInfo", None)
    if get_info is None:
        get_info = ctypes.WinDLL("psapi", use_last_error=True).GetPerformanceInfo
    info = PerformanceInformation()
    info.cb = ctypes.sizeof(info)
    if not get_info(ctypes.byref(info), info.cb):
        raise OSError(ctypes.get_last_error(), "GetPerformanceInfo failed")
    kernel32.GetTickCount64.restype = ctypes.c_uint64
    page = info.PageSize
    return {
        "paged_pool_mb": round(info.KernelPaged * page / 2**20),
        "nonpaged_pool_mb": round(info.KernelNonpaged * page / 2**20),
        "handles": info.HandleCount,
        "processes": info.ProcessCount,
        "threads": info.ThreadCount,
        "uptime_s": kernel32.GetTickCount64() / 1000,
    }


def summarize_kernel_objects(types: dict[str, dict], perf: dict) -> dict:
    """Turn the raw census into the report section, with its findings and label.

    The rate reported is live Token objects divided by uptime, a population ratio rather
    than a measured mint rate: it includes whatever population the boot started with (so it
    overstates the rate early in a boot, and the projection errs short) and it cannot see
    tokens created and destroyed in between. It is still the signal this engine reports
    because it needs no sleep and cannot be gamed by a quiet moment: on the audited host a
    3 s in-run window read 0/s while a 60 s window read 15/s, so any delta short enough for
    an engine pass under-reads bursty minting. The 60 s manual sample in the reference is the
    mint-rate measurement; this ratio's error shrinks as uptime grows.

    The Token-leak verdict rests on the object count alone. Paged pool is aggregate and
    unattributed, so `paged-pool-high` by itself is a separate finding with its own label.
    """
    token = types.get("Token") or {}
    objects = int(token.get("objects", 0))
    handles = int(token.get("handles", 0))
    uptime_s = float(perf.get("uptime_s") or 0)
    ratio = objects / uptime_s if uptime_s > 0 else None
    findings = []
    if objects >= TOKEN_LEAK_OBJECTS:
        findings.append("token-objects-leaked")
    if perf.get("paged_pool_mb", 0) >= PAGED_POOL_HIGH_MB:
        findings.append("paged-pool-high")
    hours_to_threshold = None
    if ratio and objects < TOKEN_LEAK_OBJECTS:
        hours_to_threshold = round((TOKEN_LEAK_OBJECTS - objects) / ratio / 3600, 1)
    if "token-objects-leaked" in findings:
        state_label = "token-leak"
    elif "paged-pool-high" in findings:
        state_label = "paged-pool-high"
    else:
        state_label = "nominal"
    return {
        "supported": True,
        "source": "NtQueryObject(ObjectTypesInformation) + GetPerformanceInfo",
        "uptime_hours": round(uptime_s / 3600, 2),
        "pool": {
            "paged_mb": perf.get("paged_pool_mb"),
            "nonpaged_mb": perf.get("nonpaged_pool_mb"),
        },
        "system": {
            "handles": perf.get("handles"),
            "processes": perf.get("processes"),
            "threads": perf.get("threads"),
        },
        "types": {name: types[name] for name in KERNEL_OBJECT_TYPES if name in types},
        "token": {
            "objects": objects,
            "handles": handles,
            "handleless_objects": objects - handles,
            "high_water_objects": token.get("high_water_objects"),
            "objects_per_uptime_second": round(ratio, 2) if ratio is not None else None,
            "hours_to_leak_threshold_at_uptime_ratio": hours_to_threshold,
            "basis": (
                "live objects / uptime: includes the boot population (overstates early in a "
                "boot, so the projection errs short) and cannot see destroyed tokens; the 60 s "
                "manual sample in known-performance-issues.md is the mint-rate measurement"
            ),
        },
        "thresholds": {
            "token_leak_objects": TOKEN_LEAK_OBJECTS,
            "paged_pool_high_mb": PAGED_POOL_HIGH_MB,
        },
        "findings": findings,
        "state_label": state_label,
    }


def kernel_objects() -> dict:
    """The host-level floor beneath the four suspects: a kernel object-type census (Windows).

    A leaking kernel reference to Token objects fills paged pool and makes every process
    creation on the host cost seconds, with CPU idle and memory free, before Claude Code
    spawns anything. No suspect the rest of this engine measures can see it, and clearing
    all four while it is present produces a confident and wrong diagnosis.
    """
    if sys.platform != "win32":
        return {
            "supported": False,
            "reason": (
                "the kernel object-type census is Windows-only (NtQueryObject); nothing "
                f"equivalent is probed on {sys.platform}"
            ),
        }
    import ctypes

    if ctypes.sizeof(ctypes.c_void_p) != 8:
        return {
            "supported": False,
            "reason": "the census reads the x64 OBJECT_TYPE_INFORMATION layout; this interpreter is 32-bit",
        }
    return summarize_kernel_objects(
        _windows_object_type_table(), _windows_performance_info()
    )


def _windows_process_table() -> list[dict]:
    """Snapshot pid, ppid, name, and start time via the Win32 toolhelp API.

    `tasklist` returns neither a parent pid nor a creation time, and both are
    load-bearing here: parent liveness is what separates an orphan from a
    working child, and a start time is what says whether a session predates a
    settings change. ctypes keeps the engine standard-library-only.
    """
    import ctypes
    import ctypes.wintypes as wt

    class PROCESSENTRY32W(ctypes.Structure):
        _fields_ = [
            ("dwSize", wt.DWORD),
            ("cntUsage", wt.DWORD),
            ("th32ProcessID", wt.DWORD),
            ("th32DefaultHeapID", ctypes.POINTER(ctypes.c_ulong)),
            ("th32ModuleID", wt.DWORD),
            ("cntThreads", wt.DWORD),
            ("th32ParentProcessID", wt.DWORD),
            ("pcPriClassBase", ctypes.c_long),
            ("dwFlags", wt.DWORD),
            ("szExeFile", wt.WCHAR * 260),
        ]

    class FILETIME(ctypes.Structure):
        _fields_ = [("dwLowDateTime", wt.DWORD), ("dwHighDateTime", wt.DWORD)]

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.CreateToolhelp32Snapshot.restype = wt.HANDLE
    kernel32.OpenProcess.restype = wt.HANDLE

    th32cs_snapprocess = 0x00000002
    query_limited_information = 0x1000
    epoch_offset_seconds = 11_644_473_600

    def process_times(pid: int) -> tuple[float | None, float | None]:
        handle = kernel32.OpenProcess(query_limited_information, False, pid)
        if not handle:
            return None, None
        try:
            times = [FILETIME() for _ in range(4)]
            if not kernel32.GetProcessTimes(handle, *map(ctypes.byref, times)):
                return None, None
            created, _exited, kernel, user = times

            def ticks(filetime: FILETIME) -> int:
                return (filetime.dwHighDateTime << 32) | filetime.dwLowDateTime

            cpu_seconds = (ticks(kernel) + ticks(user)) / 1e7
            created_ticks = ticks(created)
            if created_ticks == 0:
                return None, cpu_seconds
            return created_ticks / 1e7 - epoch_offset_seconds, cpu_seconds
        finally:
            kernel32.CloseHandle(handle)

    snapshot = kernel32.CreateToolhelp32Snapshot(th32cs_snapprocess, 0)
    if snapshot == ctypes.c_void_p(-1).value:
        raise OSError(ctypes.get_last_error(), "CreateToolhelp32Snapshot failed")
    entry = PROCESSENTRY32W()
    entry.dwSize = ctypes.sizeof(PROCESSENTRY32W)
    rows: list[dict] = []
    try:
        more = kernel32.Process32FirstW(snapshot, ctypes.byref(entry))
        while more:
            pid = int(entry.th32ProcessID)
            started, cpu_seconds = process_times(pid)
            rows.append(
                {
                    "pid": pid,
                    "ppid": int(entry.th32ParentProcessID),
                    "name": entry.szExeFile,
                    "started_epoch": started,
                    "cpu_seconds": cpu_seconds,
                }
            )
            more = kernel32.Process32NextW(snapshot, ctypes.byref(entry))
    finally:
        kernel32.CloseHandle(snapshot)
    return rows


def _posix_process_table() -> list[dict]:
    """Snapshot pid, ppid, name, and start time via `ps` elapsed time.

    Where `/proc` exists, each row also carries `exe`, the executable path: Linux comm is
    the thread or process title (Node 24 reports `MainThread`), not the program.
    """
    ps = shutil.which("ps") or "ps"
    out = subprocess.run(  # noqa: S603 - fixed ps process census argv
        [ps, "-eo", "pid=,ppid=,etime=,comm="],
        capture_output=True,
        text=True,
        timeout=SUBPROCESS_TIMEOUT_S,
    )
    now = utc_now().timestamp()
    has_proc = PROC_ROOT.is_dir()
    rows: list[dict] = []
    for line in out.stdout.splitlines():
        parts = line.split(None, 3)
        if len(parts) < 4:
            continue
        pid, ppid, etime, name = parts
        try:
            row = {
                "pid": int(pid),
                "ppid": int(ppid),
                "name": name.strip(),
                "started_epoch": now - parse_etime(etime),
            }
        except ValueError:
            continue
        if has_proc:
            row["exe"] = read_proc_link(row["pid"], "exe")
        rows.append(row)
    return rows


def parse_etime(etime: str) -> float:
    """Parse the `ps` elapsed-time field `[[dd-]hh:]mm:ss` into seconds."""
    days = 0
    text = etime.strip()
    if "-" in text:
        head, text = text.split("-", 1)
        days = int(head)
    parts = [int(p) for p in text.split(":")]
    if len(parts) == 2:
        hours, minutes, seconds = 0, parts[0], parts[1]
    elif len(parts) == 3:
        hours, minutes, seconds = parts
    else:
        raise ValueError(f"unparsable etime: {etime!r}")
    return days * 86400 + hours * 3600 + minutes * 60 + seconds


def process_table() -> tuple[list[dict], str | None]:
    """Return (records, error). Each record carries pid, ppid, name, started_epoch.

    A Windows record also carries cpu_seconds (kernel plus user time), None when unreadable.
    """
    try:
        rows = (
            _windows_process_table()
            if sys.platform == "win32"
            else _posix_process_table()
        )
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        return [], f"process table unavailable: {exc}"
    return rows, None


def image_path_parts(record: dict) -> list[str]:
    """Lowercased path components of the process image: the executable link when read, else
    the table name (a Windows image name, or the full path macOS `ps` reports as comm)."""
    return re.split(r"[\\/]", (record.get("exe") or record["name"]).lower())


def image_name(record: dict) -> str:
    return image_path_parts(record)[-1]


def is_runtime_process(record: dict) -> bool:
    return image_name(record) in RUNTIME_IMAGE_NAMES


def is_claude_session(record: dict) -> bool:
    """A Claude Code process: named `claude`, or a binary in a `claude/versions/` directory,
    whose file name is the version. Tools that merely contain `claude` in their name are not."""
    parts = image_path_parts(record)
    return parts[-1] in SESSION_IMAGE_NAMES or parts[-3:-1] == ["claude", "versions"]


def _parent_state(record: dict, by_pid: dict[int, dict], started: float) -> str:
    parent = by_pid.get(record["ppid"])
    if parent is None:
        return "dead"
    parent_started = parent.get("started_epoch")
    if parent_started is None:
        return "unknown"
    if parent_started > started:
        return "recycled"
    return "live"


def rank_dead_parent_by_cpu(
    records: list[dict],
    now_epoch: float,
    by_pid: dict[int, dict],
    size: int = DEAD_PARENT_BY_CPU_SIZE,
) -> list[dict]:
    ranked: list[dict] = []
    for record in records:
        if record.get("ppid", 0) <= 0:
            continue
        started = record.get("started_epoch")
        if started is None:
            continue
        age_seconds = now_epoch - started
        if age_seconds <= DEAD_PARENT_CENSUS_MIN_AGE_SECONDS:
            continue
        if _parent_state(record, by_pid, started) not in {"dead", "recycled"}:
            continue
        cpu = record.get("cpu_seconds")
        ranked.append(
            {
                "name": record["name"],
                "pid": record["pid"],
                "age_h": round(age_seconds / 3600.0, 1),
                "cpu_seconds": None if cpu is None else round(cpu, 1),
                "cpu_share": None if cpu is None else round(cpu / age_seconds, 3),
            }
        )
    ranked.sort(
        key=lambda row: (
            row["cpu_seconds"] is None,
            -(row["cpu_seconds"] or 0.0),
            row["pid"],
        )
    )
    return ranked[:size]


def _record_orphan_verdict(
    parent_state: str,
    summary: dict[str, Any],
    by_pid: dict[int, dict[str, Any]],
    record: dict[str, Any],
    buckets: tuple[list[dict[str, Any]], list[dict[str, Any]], list[dict[str, Any]]],
) -> None:
    orphans, live_parent, unknown = buckets
    if parent_state == "live":
        summary["parent_alive"] = True
        summary["parent_name"] = by_pid[record["ppid"]]["name"]
        live_parent.append(summary)
    elif parent_state == "unknown":
        summary["parent_alive"] = None
        summary["reason"] = "parent start time unreadable; PID reuse cannot be excluded"
        unknown.append(summary)
    else:
        summary["parent_alive"] = False
        if parent_state == "recycled":
            summary["reason"] = "parent pid recycled by a newer process"
        orphans.append(summary)


def _update_census_entry(
    census_by_name: dict[str, list[Any]],
    lowered: str,
    age_hours: float,
    cpu: Any,
) -> None:
    row = census_by_name.get(lowered)
    if row is None:
        census_by_name[lowered] = [1, age_hours, age_hours, cpu]
        return
    row[0] += 1
    row[1] = min(row[1], age_hours)
    row[2] = max(row[2], age_hours)
    row[3] = None if row[3] is None or cpu is None else row[3] + cpu


def attribute_orphans(
    records: list[dict],
    now_epoch: float,
    min_age_hours: float = ORPHAN_MIN_AGE_HOURS,
    candidate_names: frozenset[str] = ORPHAN_CANDIDATE_NAMES,
    platform: str | None = None,
) -> dict:
    """Classify long-lived fan-out debris by PARENT LIVENESS, never by age alone.

    Age alone produces false positives: a days-old console host whose parent is
    a running device manager is working software, not debris. A process is an
    orphan only when its parent is gone. PID reuse is guarded by comparing start
    times, and a parent whose start time cannot be read yields `unknown` rather
    than a guess, because a wrong orphan verdict routes a live process to a kill.

    A parent pid of 0 means no parent was recorded rather than a parent that
    died, so those are skipped instead of convicted.

    `dead_parent_any_age` is a census, not a kill list. It applies the same
    parent rules to the verdict names plus the MSYS coreutils names, at any age
    above a few seconds of teardown, and counts per name before any truncation.
    A census process whose parent start time is unreadable is counted in
    `dead_parent_any_age_unknown_count`; the verdict's `unknown_*` holds only
    verdict candidates. The orphan verdict, its age floor, and its candidate set
    are unchanged.

    `dead_parent_by_cpu` drops the name list: every dead-parent process under the
    census parent and age rules, ranked by CPU seconds. A detached-by-design process
    stays out of the census and surfaces there only when it burns CPU.

    The census and the ranking run only on a Windows table, whose parent pid is the creator's
    and stays so after the creator exits. POSIX reparents an orphan to init or
    the nearest child subreaper, so its ppid names a live adopter the table
    cannot tell from a real parent: there both are None, not [].
    The verdict reads the same table and is left as is, so off Windows
    `orphans_note` says it cannot see a reparented orphan; on Windows it is None.
    """
    creator_ppids = (platform or sys.platform) == "win32"
    by_pid = {r["pid"]: r for r in records}
    orphans: list[dict[str, Any]] = []
    live_parent: list[dict[str, Any]] = []
    unknown: list[dict[str, Any]] = []
    buckets = (orphans, live_parent, unknown)
    census_by_name: dict[str, list[Any]] = {}
    census_unknown = 0
    census_names = (
        candidate_names | DEAD_PARENT_CENSUS_EXTRA_NAMES
        if creator_ppids
        else frozenset()
    )
    for record in records:
        lowered = image_name(record)
        in_verdict = lowered in candidate_names
        in_census = lowered in census_names
        if (not in_verdict and not in_census) or record.get("ppid", 0) <= 0:
            continue
        started = record.get("started_epoch")
        if started is None:
            continue
        age_seconds = now_epoch - started
        age_hours = age_seconds / 3600.0
        verdict_aged = in_verdict and age_hours >= min_age_hours
        census_aged = in_census and age_seconds > DEAD_PARENT_CENSUS_MIN_AGE_SECONDS
        if not verdict_aged and not census_aged:
            continue
        parent_state = _parent_state(record, by_pid, started)
        summary: dict[str, Any] = {
            "name": record["name"],
            "pid": record["pid"],
            "ppid": record["ppid"],
            "age_hours": round(age_hours, 1),
        }
        if verdict_aged:
            _record_orphan_verdict(parent_state, summary, by_pid, record, buckets)
        if census_aged and parent_state in {"dead", "recycled"}:
            _update_census_entry(
                census_by_name, lowered, age_hours, record.get("cpu_seconds")
            )
        elif census_aged and parent_state == "unknown":
            census_unknown += 1
    dead_parent_any_age = [
        {
            "name": name,
            "count": count,
            "youngest_h": round(youngest, 1),
            "oldest_h": round(oldest, 1),
            "cpu_seconds": None if cpu is None else round(cpu, 1),
        }
        for name, (count, youngest, oldest, cpu) in sorted(census_by_name.items())
    ]
    if creator_ppids:
        census_note = (
            "Census, not a kill list. Per-name counts of processes whose parent is gone "
            "or whose parent pid was recycled, at any age above 5 seconds of teardown. "
            "The name set is the orphan candidate set plus tail.exe, grep.exe, sleep.exe, "
            "cat.exe, rm.exe, and du.exe. cpu_seconds sums kernel plus user time across the "
            "name and is null when any member's time is unreadable. A process whose parent "
            "start time is unreadable is not a row here; dead_parent_any_age_unknown_count "
            "counts every such census process, while the orphan verdict's unknown_count "
            "holds only its own 24-hour candidates. "
            "Counts are taken per name before any sample cap. This engine reports and "
            "never kills."
        )
    else:
        census_note = (
            "Census, not a kill list, and not measured on this platform. POSIX reparents "
            "an orphan to init or the nearest child subreaper, so its parent pid names a "
            "live adopter rather than the dead creator, and the table cannot tell an "
            "adopter from a real parent. The census needs a Windows process table, which "
            "keeps the creator's pid. This engine reports and never kills."
        )
    orphans_note = (
        None
        if creator_ppids
        else (
            "Cannot see a reparented orphan on this platform. POSIX reparents an orphan "
            "to init or the nearest child subreaper, so this verdict finds a live adopter "
            "and files the orphan under live_parent, not orphans. An orphan_count of 0 "
            "here is not a cleared suspect, and a live_parent row whose parent is init, "
            "launchd, or a subreaper is unresolved: it may be working software or adopted "
            "debris, and is not a kill candidate either way. This engine reports and "
            "never kills."
        )
    )
    return {
        "min_age_hours": min_age_hours,
        "candidate_names": sorted(candidate_names),
        "candidate_names_note": (
            "platform-agnostic set; executable-suffixed names are inert on POSIX process "
            "tables and retained for WSL interop processes"
        ),
        "orphans": orphans[:20],
        "orphan_count": len(orphans),
        "orphans_note": orphans_note,
        "live_parent_count": len(live_parent),
        "live_parent_sample": live_parent[:10],
        "unknown_count": len(unknown),
        "unknown_sample": unknown[:10],
        "dead_parent_any_age": dead_parent_any_age if creator_ppids else None,
        "dead_parent_any_age_unknown_count": census_unknown if creator_ppids else None,
        "dead_parent_any_age_note": census_note,
        "dead_parent_by_cpu": (
            rank_dead_parent_by_cpu(records, now_epoch, by_pid)
            if creator_ppids
            else None
        ),
        "dead_parent_by_cpu_note": (
            "Ranking, not a kill list. Every process of any name whose parent is gone or "
            "whose parent pid was recycled, older than 5 seconds, ranked by cpu_seconds "
            "(kernel plus user time), top 10. cpu_share is cpu_seconds over age; it can "
            "exceed 1.0 for a process using more than one core. A high cpu_share on a "
            "dead-parent process is the first thing to report. This engine reports and "
            "never kills."
            if creator_ppids
            else "Ranking not measured on this platform, for the reparenting reason "
            "dead_parent_any_age_note gives. This engine reports and never kills."
        ),
        "note": (
            "Only a dead-parent process is an orphan. Live-parent processes of the same age "
            "are working software; killing them breaks whatever owns them. Scoped to the shells, "
            "console hosts, and runtimes the fan-out layer spawns, because a top-level "
            "application normally outlives its launcher and is not debris for having done so. "
            "This engine reports and never kills."
        ),
    }


def read_proc_text(pid: int, name: str, proc_root: Path | None = None) -> str:
    """Read one allowlisted `/proc/<pid>/` text file. Raises on any other name.

    The allowlist is enforced here the way `read_json` enforces its own, so the engine's
    stated read surface and its code cannot drift apart.
    """
    if name not in PROC_TEXT_READS:
        raise AssertionError(f"proc read outside the allowlist: {name}")
    root = proc_root or PROC_ROOT
    return (root / str(pid) / name).read_text(encoding="utf-8", errors="replace")


def read_proc_link(pid: int, name: str, proc_root: Path | None = None) -> str | None:
    """Read one allowlisted `/proc/<pid>/` link target, None when unreadable.

    The target is a path the kernel records, not text the process supplies, unlike
    `cmdline`, which a process can rewrite and which can carry secrets.
    """
    if name not in PROC_LINK_READS:
        raise AssertionError(f"proc link read outside the allowlist: {name}")
    root = proc_root or PROC_ROOT
    try:
        target = str((root / str(pid) / name).readlink())
    except OSError:
        return None
    return target.removesuffix(" (deleted)")


def is_kernel_thread(pid: int, proc_root: Path | None = None) -> bool | None:
    """True for a kernel thread, False for a user process, None when unreadable.

    PF_KTHREAD is the kernel's own predicate, so it is the only classifier used here.
    `/proc/<pid>/status` carries it as a `Kthread:` line on kernels that publish one;
    otherwise it is bit 0x00200000 of the task flags word, field 9 of `/proc/<pid>/stat`.
    Field 2 of `stat` is the command in parentheses and may itself contain spaces and `)`,
    so the split runs from the LAST `)`.

    Neither a parent pid of 2 nor an empty `cmdline` is consulted. The kernel reparents
    user-space helpers onto kthreadd, so a ppid test convicts user processes, and a process
    can rewrite or relocate its own `cmdline`, so an empty read proves nothing. An
    unclassifiable process is user-space: under-exclusion surfaces as an investigable false
    alarm, over-exclusion hides a real user-space leak.
    """
    try:
        for line in read_proc_text(pid, "status", proc_root).splitlines():
            if line.startswith("Kthread:"):
                return line.split(":", 1)[1].strip() == "1"
    except OSError:
        return None
    try:
        stat = read_proc_text(pid, "stat", proc_root)
        remainder = stat[stat.rindex(")") + 1 :].split()
        return bool(int(remainder[6]) & PF_KTHREAD)
    except (OSError, ValueError, IndexError):
        return None


class KernelFilterOptions(NamedTuple):
    platform: str | None = None
    classify: Any = is_kernel_thread
    classify_cap: int = KTHREAD_CLASSIFY_CAP
    keep: int = SHORTLIST_SIZE


def population_trend(
    sample_a: list[dict],
    sample_b: list[dict],
    gap_seconds: float,
    kernel_filter: KernelFilterOptions | None = None,
) -> dict:
    """Separate accumulation from churn using two snapshots taken seconds apart.

    A rising count with nothing exiting is accumulation. A flat or falling count
    with many pids replaced is churn, which looks identical in a single sample
    and means something entirely different. A name absent from the first sample
    merely appeared, which is neither.

    On Linux the shortlist is filtered against PF_KTHREAD, because `ps -e` lists the
    kernel's own threads and a kworker renames its comm across queues, so the same worker
    reads as a new name arriving every few seconds.
    """
    opts = kernel_filter or KernelFilterOptions()

    def index(sample: list[dict]) -> dict[str, set[int]]:
        grouped: dict[str, set[int]] = {}
        for record in sample:
            grouped.setdefault(record["name"], set()).add(record["pid"])
        return grouped

    first, second = index(sample_a), index(sample_b)
    rows = []
    for name in sorted(set(first) | set(second)):
        pids_a, pids_b = first.get(name, set()), second.get(name, set())
        exited, started = len(pids_a - pids_b), len(pids_b - pids_a)
        delta = len(pids_b) - len(pids_a)
        if exited == 0 and started == 0:
            verdict = "steady"
        elif len(pids_a) == 0 and started > 0:
            verdict = "appeared"
        elif exited == 0 and delta > 0 and len(pids_a) > 0:
            verdict = "accumulating"
        elif exited > 0 and started > 0:
            verdict = "churn"
        else:
            verdict = "draining" if delta < 0 else "growing"
        rows.append(
            {
                "name": name,
                "count_first": len(pids_a),
                "count_second": len(pids_b),
                "delta": delta,
                "exited": exited,
                "started": started,
                "verdict": verdict,
            }
        )
    rows.sort(
        key=lambda r: (r["exited"] + r["started"], r["count_second"]), reverse=True
    )
    live = {
        row["name"]: second.get(row["name"]) or first.get(row["name"], set())
        for row in rows
    }
    kernel = exclude_kernel_threads(rows, live, opts._replace(keep=SHORTLIST_SIZE))
    return {
        "gap_seconds": gap_seconds,
        "most_active": kernel["rows"],
        "kernel_threads_excluded": kernel["excluded"],
        "kernel_thread_reads": kernel["reads"],
        "kernel_thread_read_cap": opts.classify_cap,
        "kernel_thread_note": kernel["note"],
        "note": (
            "A count that rises with nothing exiting is accumulation; a count that holds while "
            "pids turn over is churn. One sample cannot tell them apart. A name with no "
            "processes in the first sample reads `appeared`, not `accumulating`: one arrival "
            "of a name nothing was running seconds earlier is not evidence of a leak."
        ),
    }


def exclude_kernel_threads(
    rows: list[dict],
    pids_by_name: dict[str, set[int]],
    options: KernelFilterOptions | None = None,
) -> dict:
    opts = options or KernelFilterOptions()
    if (opts.platform or sys.platform) != "linux":
        return {
            "rows": rows[: opts.keep],
            "excluded": None,
            "reads": 0,
            "note": (
                "PF_KTHREAD classification is Linux-only. Other platforms have no analogue in "
                "the process table: kernel threads there belong to a single kernel process "
                "that a top-level census never enumerates separately."
            ),
        }
    kept: list[dict] = []
    reads = 0
    excluded = 0
    for row in rows:
        if len(kept) >= opts.keep:
            break
        verdicts = []
        complete = True
        for pid in sorted(pids_by_name.get(row["name"], set())):
            if reads >= opts.classify_cap:
                complete = False
                break
            verdicts.append(opts.classify(pid))
            reads += 1
        if complete and verdicts and all(verdict is True for verdict in verdicts):
            excluded += 1
            continue
        kept.append(row)
    return {
        "rows": kept,
        "excluded": excluded,
        "reads": reads,
        "note": (
            "Rows whose every process, all of them examined, carries PF_KTHREAD are excluded: they are the "
            "kernel's own threads, not workload. Classification reads `/proc/<pid>/status` and "
            "`/proc/<pid>/stat` for the ranked rows walked to fill the shortlist, and an unclassifiable or partially examined row counts as "
            "user-space."
        ),
    }


def process_census(records: list[dict] | None = None, error: str | None = None) -> dict:
    """Counts plus orphan attribution by parent liveness and a churn-vs-growth read."""
    if records is None:
        records, error = process_table()
    if error:
        return {"error": error}
    claude = [r for r in records if is_claude_session(r)]
    runtime = [r for r in records if is_runtime_process(r)]
    census: dict = {
        "total_processes": len(records),
        "claude_processes": len(claude),
        "claude_sample": [
            {"name": r["name"], "pid": r["pid"], "ppid": r["ppid"]} for r in claude[:10]
        ],
        "node_or_bun": len(runtime),
    }
    census["orphan_attribution"] = attribute_orphans(records, utc_now().timestamp())
    return census


def read_json(path: Path) -> tuple[dict | None, str | None]:
    """Read one allowlisted JSON config file. Returns (parsed, error)."""
    if path.name not in ALLOWLISTED_READS:
        raise AssertionError(f"content read outside the allowlist: {path.name}")
    if not path.is_file():
        return None, None
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError, UnicodeDecodeError) as exc:
        return None, f"{path.name}: {exc}"
    return parsed if isinstance(parsed, dict) else None, None


def flatten_hook_block(hooks_block: dict, source: str) -> list[dict]:
    """Flatten a settings-shaped `hooks` object into one record per configured command."""
    entries: list[dict] = []
    if not isinstance(hooks_block, dict):
        return entries
    for event, groups in hooks_block.items():
        if not isinstance(groups, list):
            continue
        for group in groups:
            if not isinstance(group, dict):
                continue
            matcher = group.get("matcher")
            for hook in group.get("hooks") or []:
                if not isinstance(hook, dict):
                    continue
                command = hook.get("command") or ""
                args = hook.get("args") or []
                entries.append(
                    {
                        "event": event,
                        "matcher": matcher,
                        "command": command,
                        "args": [str(a) for a in args]
                        if isinstance(args, list)
                        else [],
                        "exec_form": "args" in hook,
                        "timeout": hook.get("timeout"),
                        "if": hook.get("if"),
                        "source": source,
                    }
                )
    return entries


def command_key(entry: dict) -> str:
    args = entry.get("args") or []
    return " ".join([str(entry.get("command") or "")] + [str(a) for a in args])


def matcher_kind(matcher: object) -> str:
    """Classify a hook group's matcher by the documented character-class rule.

    Returns `all`, `exact`, or `regex`. The rule is a character class, not a guess: `*`, an
    empty string, or an absent matcher selects everything; a matcher built only from letters,
    digits, `_`, `-`, spaces, `,`, and `|` is an exact name or an alternation list of exact
    names; anything else is an unanchored regular expression.
    """
    if matcher is None:
        return "all"
    text = str(matcher)
    if text in MATCHER_MATCH_ALL:
        return "all"
    if MATCHER_EXACT_CHARS.match(text):
        return "exact"
    return "regex"


def matcher_compile_error(matcher: object) -> str | None:
    """The reason a regex matcher cannot be evaluated here, or None when it can.

    A JavaScript-only construct (a named group spelled `(?<name>...)`, a `\\p{...}` class, a
    lookbehind Python rejects) compiles upstream and not here. Such a matcher selects an
    unknown set of tools, so the projection counts it as selecting every tool and names it,
    the same over-count-and-report direction an unclassified `if` takes.
    """
    if matcher_kind(matcher) != "regex":
        return None
    try:
        re.compile(str(matcher))
    except re.error as exc:
        return f"matcher is not a Python-compilable regular expression ({exc})"
    return None


def matcher_matches(matcher: object, tool: str) -> bool:
    """True when a matcher selects `tool`, or when that cannot be decided here.

    Python's `re.search` stands in for JavaScript's `RegExp.prototype.test`. Both are
    unanchored, so `Edit.*` also selects `NotebookEdit`. An exact matcher is compared whole,
    which is why a bare `mcp__memory` selects nothing: the tool name is
    `mcp__memory__<tool>`, and server-wide matching needs `mcp__memory.*`. A matcher Python
    cannot compile is treated as selecting every tool, never as selecting nothing: the
    projection is a ceiling, and a spawn it cannot rule out stays counted.
    """
    kind = matcher_kind(matcher)
    if kind == "all":
        return True
    text = str(matcher)
    if kind == "exact":
        return any(part.strip() == tool for part in re.split(r"[|,]", text))
    if matcher_compile_error(matcher) is not None:
        return True
    return re.search(text, tool) is not None


def classify_if_gate(rule: object) -> dict:
    """Classify one handler `if` rule into what this projection can decide.

    Returns `{kind, extension, reason, rule_tool, narrowed}` where kind is `absent`,
    `extension`, or `unclassified`. One family is classifiable, `Edit(<dir>*.<ext>)` and
    `Write(<dir>*.<ext>)`: a single dotted suffix glob, optionally under `**/` or literal
    directories. It is decided by its last extension alone. A file of another extension never
    matches it, which is what removes a `.yml` gate from a `.md` edit. `narrowed` is true when
    the rule can match fewer files than every file of that extension (a directory prefix other
    than a bare `**/`, a multi-dot suffix such as `*.Tests.ps1`, or an upper-case letter), so the projection can
    count it at the extension's ceiling without presenting it as known to fire. Everything
    wider stays unclassified and is counted as firing, so an unmodeled rule over-counts the
    fan-out rather than hiding a spawn.
    """
    if rule is None or str(rule).strip() == "":
        return {"kind": "absent", "extension": None, "reason": None}
    text = str(rule).strip()
    match = IF_EXTENSION_GATE.match(text)
    if match:
        suffix = match.group("suffix")
        components = suffix.lower().split(".")[1:]
        return {
            "kind": "extension",
            "extension": "." + components[-1],
            "reason": None,
            "rule_tool": match.group("tool"),
            "narrowed": match.group("dir") not in ("", "**/")
            or len(components) > 1
            or suffix != suffix.lower(),
        }
    if not text.startswith(("Edit(", "Write(")):
        named = text.split("(", 1)[0] or text
        return {
            "kind": "unclassified",
            "extension": None,
            "reason": (
                f"rule names `{named}`; only `Edit(...)` and `Write(...)` are decided by "
                "file extension here"
            ),
        }
    if "**" in text:
        reason = "multi-segment `**` glob; this engine models no directory depth"
    elif "{" in text or "," in text:
        reason = "brace or list alternation; this engine models one extension per rule"
    else:
        reason = "not a bare `*.<ext>` pattern"
    return {"kind": "unclassified", "extension": None, "reason": reason}


def hooks_by_matcher(entries: list[dict]) -> list[dict]:
    """Row count, distinct commands, and if-gated rows per (event, matcher).

    `count` alone hides the shape the issue behind this block names: a bucket of 33 rows can be
    a handful of commands replicated once per extension behind an `if`, which is a very
    different fan-out from 33 unconditional spawns.
    """
    grouped: dict[tuple[str, str | None], dict] = {}
    for entry in entries:
        event = entry.get("event") or "unknown"
        matcher = entry.get("matcher")
        key = (event, None if matcher is None else str(matcher))
        row = grouped.setdefault(
            key,
            {
                "event": event,
                "matcher": key[1],
                "rows": 0,
                "commands": set(),
                "if_gated_rows": 0,
                "source_set": set(),
            },
        )
        row["rows"] += 1
        row["commands"].add(command_key(entry))
        row["source_set"].add(str(entry.get("source")))
        if classify_if_gate(entry.get("if"))["kind"] != "absent":
            row["if_gated_rows"] += 1
    out = []
    for key in sorted(grouped, key=lambda k: (k[0], k[1] or "")):
        row = grouped[key]
        out.append(
            {
                "event": row["event"],
                "matcher": row["matcher"],
                "matcher_kind": matcher_kind(row["matcher"]),
                "rows": row["rows"],
                "distinct_commands": len(row["commands"]),
                "if_gated_rows": row["if_gated_rows"],
                "sources": sorted(row["source_set"]),
            }
        )
    return out


def gate_is_uncertain(gate: dict, tool: str | None) -> bool:
    """Whether a classified extension gate matching a projection row is still not known to fire.

    A narrowed rule matches only some files of its extension. A `Write(...)` rule is
    modeled as reaching the other file-writing tools too, which the documentation does not
    state, so it is uncertain on any tool but `Write`. `tool` None asks only the tool-free
    question.
    """
    if gate["kind"] != "extension":
        return False
    if gate.get("narrowed"):
        return True
    return gate.get("rule_tool") == "Write" and tool is not None and tool != "Write"


def _fan_out_hook_row(entry: dict[str, Any]) -> dict[str, Any]:
    return {
        "event": entry.get("event") or "unknown",
        "matcher": entry.get("matcher"),
        "source": entry.get("source"),
        "if": entry.get("if"),
    }


def _unclassified_entry_reason(
    entry: dict[str, Any],
    gate: dict[str, Any],
    event: str,
    matcher_error: str | None,
) -> str | None:
    if gate["kind"] == "unclassified":
        return str(gate["reason"])
    if gate_is_uncertain(gate, None) or any(
        gate_is_uncertain(gate, tool) and matcher_matches(entry.get("matcher"), tool)
        for tool in FILE_WRITING_TOOLS
    ):
        reason = (
            "decided by extension only; its directory prefix, multi-dot suffix, "
            "letter case or `Write` tool is not modeled, so a matching extension is "
            "not known to fire"
        )
        return f"{reason}; {matcher_error}" if matcher_error is not None else reason
    if matcher_error is not None and event in PER_TOOL_CALL_EVENTS:
        return matcher_error
    return None


def _classify_fan_out_entries(
    entries: list[dict[str, Any]],
) -> tuple[
    dict[str, list[tuple[dict[str, Any], dict[str, Any], bool]]],
    list[dict[str, Any]],
    list[dict[str, Any]],
    set[str],
]:
    gated_by_event: dict[str, list[tuple[dict[str, Any], dict[str, Any], bool]]] = {}
    unclassified_rows: list[dict[str, Any]] = []
    if_on_non_tool_event: list[dict[str, Any]] = []
    gate_kinds: set[str] = set()
    for entry in entries:
        event = entry.get("event") or "unknown"
        gate = classify_if_gate(entry.get("if"))
        matcher_error = matcher_compile_error(entry.get("matcher"))
        row = _fan_out_hook_row(entry)
        if gate["kind"] != "absent" and event not in PER_TOOL_CALL_EVENTS:
            if_on_non_tool_event.append(
                {
                    **row,
                    "reason": (
                        "`if` is evaluated only on the five tool events; on any other event a "
                        "handler carrying one never runs"
                    ),
                }
            )
            continue
        reason = _unclassified_entry_reason(entry, gate, event, matcher_error)
        if reason is not None:
            unclassified_rows.append({**row, "reason": reason})
        if gate["kind"] == "extension":
            gate_kinds.add(gate["extension"])
        if event in PER_TOOL_CALL_EVENTS:
            gated_by_event.setdefault(event, []).append(
                (entry, gate, matcher_error is not None)
            )
    return gated_by_event, unclassified_rows, if_on_non_tool_event, gate_kinds


def _project_event_tool_row(
    event: str,
    tool: str,
    file_kind: str | None,
    event_entries: list[tuple[dict[str, Any], dict[str, Any], bool]],
    duplicate_ids: set[int],
) -> dict[str, Any]:
    firing: list[dict[str, Any]] = []
    fire_always = 0
    settings_seen: set[str] = set()
    for entry, gate, matcher_unknown in event_entries:
        if not matcher_matches(entry.get("matcher"), tool):
            continue
        if gate["kind"] == "extension" and (
            tool not in FILE_WRITING_TOOLS or gate["extension"] != file_kind
        ):
            continue
        if (
            gate["kind"] == "unclassified"
            or matcher_unknown
            or gate_is_uncertain(gate, tool)
        ):
            fire_always += 1
        elif entry.get("source") in SETTINGS_SOURCES:
            key = command_key(entry)
            if key in settings_seen:
                fire_always += 1
                duplicate_ids.add(id(entry))
            settings_seen.add(key)
        firing.append(entry)
    return {
        "event": event,
        "tool": tool,
        "file_kind": file_kind,
        "fires": len(firing),
        "distinct_commands": len({command_key(e) for e in firing}),
        "fire_always_unclassified": fire_always,
        "floor": len(firing) - fire_always,
        "ceiling": len(firing),
    }


def project_fan_out(entries: list[dict]) -> dict:
    """Project how many handlers actually fire per (tool, file kind), from the records alone.

    Three levels decide a row, and a registered-row count collapses all three. The event key
    says whether the row is per tool call at all; the group matcher says whether the tool is
    selected; the handler `if` is the only level that sees the call's arguments. A row whose
    `if` this engine cannot classify, or whose matcher it cannot compile, counts as firing and
    is listed, so the number is a ceiling with its uncertainty named rather than a false floor.

    The file kinds projected are the fixed baseline plus every extension a classified gate
    names, so a gate on `.go` gets a `.go` row rather than silently matching no kind at all.

    Pure: it reads the flattened records and touches no filesystem and no subprocess.
    """
    gated_by_event, unclassified_rows, if_on_non_tool_event, gate_kinds = (
        _classify_fan_out_entries(entries)
    )
    file_kinds = projected_file_kinds(gate_kinds)
    rows: list[dict[str, Any]] = []
    duplicate_ids: set[int] = set()
    for event in sorted(gated_by_event):
        event_entries = gated_by_event[event]
        for tool in PROJECTION_TOOLS:
            kinds: tuple[str | None, ...] = (
                file_kinds if tool in FILE_WRITING_TOOLS else (None,)
            )
            rows.extend(
                _project_event_tool_row(
                    event, tool, file_kind, event_entries, duplicate_ids
                )
                for file_kind in kinds
            )
    unclassified_rows.extend(
        {**_fan_out_hook_row(entry), "reason": SETTINGS_DUPLICATE_REASON}
        for entry in entries
        if id(entry) in duplicate_ids
    )
    return {
        "file_kinds": list(file_kinds),
        "baseline_file_kinds": list(PROJECTION_FILE_KINDS),
        "discovered_file_kinds": sorted(gate_kinds - set(PROJECTION_FILE_KINDS)),
        "tools": list(PROJECTION_TOOLS),
        "rows": rows,
        "unclassified_rows": unclassified_rows,
        "if_on_non_tool_event": if_on_non_tool_event,
        "note": (
            "Matcher evaluation follows the documented character-class rule, with Python's "
            "`re.search` standing in for JavaScript's `RegExp.prototype.test`: both are "
            "unanchored, so `Edit.*` also selects `NotebookEdit`. `file_kinds` is the fixed "
            "baseline plus every extension a classified `if` gate names; `other` is a file "
            "no gate names. `file_kind` is null on a tool that carries no single file path. "
            "`fires` is the `ceiling`: a row whose `if` could not be classified, whose "
            "matcher Python cannot compile, or whose extension gate is narrowed by a directory "
            "or multi-dot suffix is counted as firing and appears in "
            "`fire_always_unclassified`, as is each extra copy of a settings-file handler; "
            "`floor` is `fires` minus those rows, the count known to fire for an edit inside each "
            "handler's project anchor; an edit outside an anchor can fire fewer (HOOK_ANCHOR_NOTE). "
            "A `Write(...)` gate is decided "
            "by extension like an `Edit(...)` gate, and counts toward the floor only on the "
            "`Write` tool."
        ),
    }


def projected_file_kinds(gate_kinds: set[str]) -> tuple[str, ...]:
    baseline = tuple(k for k in PROJECTION_FILE_KINDS if k != PROJECTION_OTHER_KIND)
    extras = sorted(set(gate_kinds) - set(PROJECTION_FILE_KINDS))
    return baseline + tuple(extras) + (PROJECTION_OTHER_KIND,)


def shell_basename(token: str) -> str:
    basename = token.rsplit("/", 1)[-1]
    return basename[: -len(".exe")] if basename.endswith(".exe") else basename


def tokenize_honoring_quotes(
    lowered: str,
) -> list[str]:
    """Split a command line into tokens with quoted runs kept whole.

    One walk of the string tracking the active quote character. Inside a quoted run a space
    and the operator characters are mapped to sentinels, so `"C:/Program Files/.../pwsh.exe"`
    survives as one token and the `|` in `grep -e 'a|sh' f` is not a delimiter. Outside a
    quoted run both keep their meaning. The quote characters themselves become spaces, the
    way the legacy flatten treated them, so `bash"x.sh"` still splits. The sentinels stay in
    the returned tokens; `restore_sentinels` is what a caller applies before reading one.
    """
    protected: list[str] = []
    quote: str | None = None
    for character in lowered:
        if quote is None and character in QUOTE_CHARACTERS:
            quote = character
            protected.append(" ")
        elif quote is not None and character == quote:
            quote = None
            protected.append(" ")
        elif quote is not None:
            protected.append(QUOTED_SENTINELS.get(character, character))
        else:
            protected.append(character)
    padded = OPERATOR_RUN.sub(r" \1 ", "".join(protected))
    return padded.split()


def restore_sentinels(token: str) -> str:
    for sentinel, raw in SENTINEL_CHARACTERS.items():
        token = token.replace(sentinel, raw)
    return token


def names_a_shell_in_command_position(lowered: str) -> bool:
    """Does this command line START a shell, rather than pass one a shell's name?

    Command position is token 0, a token after one of COMMAND_POSITION_PREDECESSORS, or a
    token after `-c` whose own predecessor is a shell. The token list is padded around shell
    operators so `a&&bash b` reads the same as `a && bash b`, and it is deliberately SEPARATE
    from the list the two legacy findings read, so widening what counts as a delimiter here
    cannot move either of them. Quotes ARE honored here: a quoted executable containing
    spaces stays one token, and an operator inside a quoted argument (`grep -e 'a|sh' f`) is
    not a delimiter. The two legacy findings still flatten quotes and read their own token
    list, so that difference cannot move either of them. The predecessor test reads the
    UNRESTORED token, so a quoted lone `"|"` cannot grant command position. The rule errs
    in BOTH directions and is a floor, not a verdict. It misses a subshell, a runner that
    takes arguments of its own first (`timeout 5 bash x.sh`), and `xargs bash x.sh`. It
    over-reports a shell named in a trailing comment (`./x.sh # ; bash`), because comments are
    not parsed, and a `<tool> exec <shell>` form (`docker exec bash`, `npm exec sh`), because
    `exec` grants command position without knowing whose subcommand it is. Confirm a row
    against its own manifest before acting on it.
    """
    tokens = tokenize_honoring_quotes(lowered)
    for index, token in enumerate(tokens):
        if shell_basename(restore_sentinels(token)) not in SHELL_TOKENS:
            continue
        if index == 0 or tokens[index - 1] in COMMAND_POSITION_PREDECESSORS:
            return True
        if (
            tokens[index - 1] == SHELL_COMMAND_FLAG
            and index >= 2
            and shell_basename(restore_sentinels(tokens[index - 2])) in SHELL_TOKENS
        ):
            return True
    return False


def invocation_shape(entry: dict) -> list[str]:
    """Name the per-spawn overhead a hook's invocation shape carries.

    Two shapes cost extra process creations before the hook's own work starts,
    and on a contended machine each spawn is the dominant cost. The third names a
    shell-form command that spells a shell inside the shell the harness has already
    wrapped the string in, which is at least two shells in the chain.
    """
    findings: list[str] = []
    full = " ".join([str(entry.get("command") or ""), *list(entry.get("args") or [])])
    lowered = full.replace("\\", "/").lower()
    if "/git/bin/bash" in lowered or lowered.startswith("git/bin/bash"):
        findings.append("git-bin-bash-wrapper-costs-an-extra-spawn")
    tokens = lowered.replace('"', " ").replace("'", " ").split()
    basenames = [shell_basename(t) for t in tokens]
    if sum(1 for b in basenames if b in SHELL_TOKENS) >= 2:
        findings.append("nested-shell-invocation")
    exec_form = entry["exec_form"] if "exec_form" in entry else bool(entry.get("args"))
    if not exec_form and names_a_shell_in_command_position(lowered):
        findings.append("shell-form-hook-names-a-second-shell")
    return findings


def classify_hooks(entries: list[dict]) -> dict:
    """Bucket configured hooks by how often each event fires, never by executing one.

    Per-tool-call hooks scale with tool-call volume; per-turn hooks are what make
    a long conversation degrade, and they are the bucket a fleet audit most often
    overlooks. Hooks registered on the same event run in PARALLEL, so their
    wall-clock cost is roughly the slowest hook plus contention. Presenting hook
    cost as a sum overstates it, sometimes by several multiples.

    `count` stays the REGISTERED-ROW ceiling, and `projection` is what a single
    tool call of a given shape actually spawns. Both ship, because a bucket count
    alone cannot distinguish many unconditional handlers from one handler
    replicated per extension behind an `if` gate, and those cost differently.
    """
    buckets: dict[str, list[dict]] = {"per_tool_call": [], "per_turn": [], "other": []}
    by_event: dict[str, int] = {}
    shape_findings: list[dict] = []
    for entry in entries:
        event = entry.get("event") or "unknown"
        by_event[event] = by_event.get(event, 0) + 1
        if event in PER_TOOL_CALL_EVENTS:
            buckets["per_tool_call"].append(entry)
        elif event in PER_TURN_EVENTS:
            buckets["per_turn"].append(entry)
        else:
            buckets["other"].append(entry)
        findings = invocation_shape(entry)
        if findings:
            entry_map: dict[str, Any] = cast(dict[str, Any], entry)
            event_str = str(entry_map.get("event") or "unknown")
            source_val: Any = entry_map.get("source")
            matcher_val: Any = entry_map.get("matcher")
            hook_key = "\x00".join(
                (
                    event_str,
                    str(source_val or ""),
                    str(matcher_val or ""),
                    command_key(entry),
                )
            ).encode("utf-8")
            shape_findings.append(
                {
                    "event": event,
                    "matcher": matcher_val,
                    "source": source_val,
                    "hook_id": hashlib.sha256(hook_key).hexdigest()[:12],
                    "findings": findings,
                }
            )

    def summarize(name: str) -> dict:
        rows = buckets[name]
        return {
            "count": len(rows),
            "distinct_commands": len({command_key(r) for r in rows}),
            "if_gated_rows": sum(
                1 for r in rows if classify_if_gate(r.get("if"))["kind"] != "absent"
            ),
            "matchers": sorted(
                {str(r.get("matcher")) for r in rows if r.get("matcher")}
            ),
            "sources": sorted({str(r.get("source")) for r in rows}),
        }

    projection = project_fan_out(entries)
    return {
        "total": len(entries),
        "by_event": dict(sorted(by_event.items())),
        "by_matcher": hooks_by_matcher(entries),
        "per_tool_call": summarize("per_tool_call"),
        "per_turn": summarize("per_turn"),
        "other": summarize("other"),
        "projection": {
            key: value
            for key, value in projection.items()
            if key not in ("unclassified_rows", "if_on_non_tool_event")
        },
        "unclassified_rows": projection["unclassified_rows"],
        "if_on_non_tool_event": projection["if_on_non_tool_event"],
        "invocation_shape_findings": shape_findings,
        "notes": [
            HOOK_ANCHOR_NOTE,
            HOOK_DEDUP_NOTE,
            HOOK_PARALLEL_NOTE,
            HARNESS_WRAPPER_NOTE,
        ],
        "note": HOOK_PARALLEL_NOTE,
    }


def winning_install_path(installs: object) -> str | None:
    """Pick the install record that actually loads, by documented scope precedence.

    `installed_plugins.json` carries one record per (plugin, scope), so counting
    every record would double-count a plugin installed at two scopes and inflate
    the hook total. Local beats project beats user, matching how the product
    resolves a plugin it finds more than once.
    """
    if not isinstance(installs, list):
        return None
    ranked = sorted(
        (i for i in installs if isinstance(i, dict) and i.get("installPath")),
        key=lambda i: (
            SCOPE_PRECEDENCE.index(i.get("scope"))
            if i.get("scope") in SCOPE_PRECEDENCE
            else len(SCOPE_PRECEDENCE)
        ),
    )
    return str(ranked[0]["installPath"]) if ranked else None


def hook_inventory(root: Path, project_dir: Path | None = None) -> dict:
    """Resolve every hook that will fire, across settings and enabled plugins.

    Enumeration only. Reading a hook manifest is a content read, so `hooks.json`
    and `installed_plugins.json` are named in ALLOWLISTED_READS; both hold event,
    matcher, and command strings, and no credential material.
    """
    entries: list[dict] = []
    errors: list[str] = []

    def read(path: Path) -> dict | None:
        parsed, error = read_json(path)
        if error:
            errors.append(error)
        return parsed

    settings = read(root / "settings.json")
    if settings:
        entries += flatten_hook_block(settings.get("hooks") or {}, "settings.json")
    if project_dir:
        project_settings = read(project_dir / ".claude" / "settings.json")
        if project_settings:
            entries += flatten_hook_block(
                project_settings.get("hooks") or {}, "project settings.json"
            )

    enabled = (settings or {}).get("enabledPlugins") or {}
    installed = read(root / "plugins" / "installed_plugins.json")
    plugins_scanned = 0
    for key, installs in ((installed or {}).get("plugins") or {}).items():
        if enabled.get(key) is not True:
            continue
        install_path = winning_install_path(installs)
        if not install_path:
            continue
        manifest = read(Path(install_path) / "hooks" / "hooks.json")
        if manifest:
            plugins_scanned += 1
            entries += flatten_hook_block(manifest.get("hooks") or {}, key)

    inventory = classify_hooks(entries)
    inventory["enabled_plugins"] = sum(1 for v in enabled.values() if v is True)
    inventory["plugins_contributing_hooks"] = plugins_scanned
    if errors:
        inventory["errors"] = errors
    return inventory


def statusline_config(root: Path) -> dict:
    """Report the configured statusline. Never renders it.

    The statusline is the fan-out surface that fires most often, and a render
    that is cheap on a drained machine can cost tens of seconds under contention.
    Running the command to time it would execute operator-supplied code, so this
    reports the configuration and leaves timing to the operator.
    """
    settings, error = read_json(root / "settings.json")
    if error:
        return {"error": error}
    config = (settings or {}).get("statusLine")
    if not isinstance(config, dict):
        return {"configured": False}
    command = str(config.get("command") or "")
    note = (
        "refreshInterval is in SECONDS with a documented minimum of 1; renders are debounced "
        "300 ms and an in-flight render is cancelled when a new trigger arrives. Not executed "
        "by this engine: time it yourself against the spawn baseline in fan_out.spawn_cost. "
    )
    return {
        "configured": True,
        "type": config.get("type"),
        "command": command,
        "refresh_interval_seconds": config.get("refreshInterval"),
        "padding": config.get("padding"),
        "invocation_shape_findings": invocation_shape({"command": command, "args": []}),
        "note": note + HARNESS_WRAPPER_NOTE,
    }


def _configured_env(
    name: str, settings_env: dict, env: dict
) -> tuple[str | None, str | None]:
    """(value, source) for `name`: settings.json `env` first, then the engine's environment."""
    if name in settings_env:
        return str(settings_env[name]), "settings.json env"
    if name in env:
        return str(env[name]), "engine process environment"
    return None, None


def concurrency_ceilings(root: Path, process_env: dict | None = None) -> dict:
    """Report fan-out ceilings against their documented defaults.

    Spawn depth MULTIPLIES against the per-session concurrency limit, so two
    settings that each look modest can license a very large subagent population.
    An undocumented variable that is nonetheless live is reported as such rather
    than silently dropped.
    """
    env = os.environ if process_env is None else process_env
    settings, error = read_json(root / "settings.json")
    settings_env = (settings or {}).get("env") or {}
    ceilings: dict = {"variables": {}, "findings": []}
    if error:
        ceilings["error"] = error
    for name, documented_default in CONCURRENCY_ENV_DEFAULTS.items():
        value, source = _configured_env(name, settings_env, env)
        record: dict = {
            "value": value,
            "source": source,
            "documented_default": documented_default,
            "documented": documented_default is not None,
            "truthiness_gated": name in TRUTHINESS_GATED_ENV,
        }
        if value is not None and documented_default is None:
            ceilings["findings"].append(f"{name}: set but undocumented upstream")
        elif value is not None:
            try:
                above = int(value) > documented_default
            except ValueError:
                above = None
            record["above_documented_default"] = above
            if above:
                ceilings["findings"].append(f"{name}: above the documented default")
        if value == "0" and name in TRUTHINESS_GATED_ENV:
            record["zero_is_not_a_disable"] = True
            ceilings["findings"].append(
                f'{name}: set to "0", which is TRUTHY in JavaScript and does not disable it'
            )
        ceilings["variables"][name] = record

    def effective(name: str) -> int | str | None:
        record = ceilings["variables"][name]
        value = record["value"]
        if value is None:
            return record["documented_default"]
        try:
            return int(value)
        except ValueError:
            return value

    ceilings["effective"] = {
        "max_concurrent_subagents_per_session": effective(
            "CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"
        ),
        "max_subagent_spawn_depth": effective("CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"),
        "note": (
            "Depth multiplies against the per-session concurrency limit, and every subagent "
            "carries the same statusline and hook fan-out as its parent."
        ),
    }
    ceilings["trap"] = (
        "CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS is read through a JavaScript truthiness test on "
        'the raw string, and the string "0" is truthy. Setting it to 0 reads like a disable in a '
        "settings file and is a silent no-op; only removing the variable disables it. Never advise "
        "setting it to 0. The two numeric caps are compared as integers: never present any value "
        "or unsetting as disabling either cap."
    )
    return ceilings


def shell_resolution(root: Path, process_env: dict | None = None) -> dict:
    """Report WHICH bash a shell-form command would be handed to. Never runs either one.

    The wrapping shell is invisible in the command string, so a report that stops at the
    string cannot say which binary pays that spawn. Resolution here is a read of
    `settings.json`, a read of the environment, and one stat, which keeps the read-only
    contract whole. The two-step search the docs describe for an unset variable is REPORTED,
    never performed: walking the default install locations would assert a landing binary this
    engine cannot verify without running it.
    """
    env = os.environ if process_env is None else process_env
    settings, error = read_json(root / "settings.json")
    settings_env = (settings or {}).get("env") or {}
    value, source = _configured_env(GIT_BASH_PATH_ENV, settings_env, env)
    findings: list[str] = []
    record: dict = {
        "variable": GIT_BASH_PATH_ENV,
        "value": value,
        "source": source,
        "set": value is not None,
        "exists": None,
        "name_accepted": None,
        "resolves_to": "unset",
        "applies_to_this_host": sys.platform == "win32",
        "findings": findings,
        "observation": (
            "Git for Windows ships bin/bash.exe as a launcher that re-execs usr/bin/bash.exe. "
            "That is Git for Windows behavior, not anything Claude Code documents: it was "
            "observed on one Windows host by a Win32_Process census and is recorded with its "
            "evidence in reference/known-performance-issues.md. This engine does not measure it."
        ),
        "note": (
            "Resolved from settings.json `env`, then the engine's own environment, then stat. "
            "settings `env` ranks first because Claude Code applies those variables to every "
            "session it starts. Only the install-root settings.json is read, so a project or "
            "local .claude/settings.json `env` that outranks it is not seen here. The block "
            "answers only for rows the harness wraps with bash: a hook whose own `shell` "
            'field is "powershell", or a Windows host with no Git Bash installed, has '
            "PowerShell wrap that row and no bash.exe resolved for it. "
            "This engine never executes either bash.exe, so it reports the resolution and "
            "leaves per-binary timing to the operator. "
            "(https://code.claude.com/docs/en/troubleshoot-install#claude-code-on-windows-"
            "requires-either-git-for-windows-for-bash-or-powershell and "
            "https://code.claude.com/docs/en/settings-reference, the `env` section, verified "
            "2026-10-18; recheck when troubleshoot-install's resolution order, its step-2 skip "
            "rule or accepted-name list changes, when settings-reference changes what `env` "
            "applies to, or when hooks.md changes the `shell` field's accepted-value list.)"
        ),
    }
    if error:
        record["error"] = error
    if value is None:
        findings.append(
            f"On Windows, {GIT_BASH_PATH_ENV} is unset, so Claude Code looks for "
            "bash.exe in two documented "
            "steps: first the default install locations (C:\\Program Files\\Git and "
            "C:\\Program Files (x86)\\Git), then the git on PATH, taking bin\\bash.exe from that "
            "Git installation; the PATH step has documented skip rules for some locations (see "
            "the pointer). Which step wins on this host is not resolved here."
        )
        return record
    normalized = value.replace("\\", "/")
    basename = normalized.rsplit("/", 1)[-1].lower()
    lowered = normalized.lower()
    record["name_accepted"] = basename in ACCEPTED_GIT_BASH_NAMES
    record["exists"] = Path(value).is_file()
    if "/git/bin/bash" in lowered:
        record["resolves_to"] = "git-bin-launcher"
    elif "/git/usr/bin/bash" in lowered:
        record["resolves_to"] = "git-usr-bin"
    else:
        record["resolves_to"] = "other"
    if not record["name_accepted"]:
        findings.append(
            f"{GIT_BASH_PATH_ENV} names {basename}, which is not one of the accepted filenames "
            "(bash.exe, sh.exe, bash, sh). Claude Code ignores the variable and auto-detects "
            "Git Bash as if it were unset, logging a warning visible with --debug."
        )
    if not record["exists"]:
        findings.append(
            f"{GIT_BASH_PATH_ENV} points at a path that does not exist here, and a path that "
            "does not exist gets the same fallback and warning as a rejected filename, so the "
            "resolves_to above names a binary the harness will not use."
        )
    return record


def config_liveness(root: Path, records: list[dict]) -> dict:
    """Compare settings mtime against running session start times.

    Claude Code reads plugin enablement at startup, so a settings change made
    after a session started has not reached that session. Reading config off disk
    and describing it as the running state is how a confident and wrong report
    gets written: a toggle that looks disabled can still have every one of its
    hooks live in older sessions.
    """
    settings = root / "settings.json"
    if not settings.is_file():
        return {"settings_present": False}
    mtime = settings.stat().st_mtime
    sessions = [
        r
        for r in records
        if is_claude_session(r) and r.get("started_epoch") is not None
    ]
    stale = [r for r in sessions if r["started_epoch"] < mtime]
    result = {
        "settings_present": True,
        "settings_mtime": iso_utc(mtime),
        "candidate_sessions": len(sessions),
        "sessions_predating_settings": len(stale),
        "session_identification": (
            "executable-name heuristic (claude, or a claude/versions/ binary); not a session id, "
            "and a Claude Code run under node is not counted"
        ),
        "stale_sample": [
            {
                "name": r["name"],
                "pid": r["pid"],
                "started_at": iso_utc(r["started_epoch"]),
            }
            for r in sorted(stale, key=lambda r: r["started_epoch"])[:10]
        ],
    }
    if stale:
        result["advisory"] = (
            f"settings.json is newer than {len(stale)} running process(es) that match the session "
            "heuristic. Edits to permissions and hooks reach a running session on their own. "
            "If this edit enabled or disabled a plugin, that change stays pending in a running "
            "session, so unless /reload-plugins ran there, those sessions have NOT picked up the "
            "change and any hooks it disabled are still live in them. Run /reload-plugins in each "
            "one, or restart it, before this configuration describes what is actually running."
        )
    else:
        result["advisory"] = (
            "No matching running process predates settings.json, so the file on disk is "
            "consistent with what the running sessions loaded."
        )
    return result


def fan_out_layer(
    root: Path,
    records: list[dict],
    project_dir: Path | None,
    spawn_samples: int,
    timeout_s: float,
) -> dict:
    """The fourth suspect: what the machine pays per spawn, per hook, and per subagent."""
    return {
        "spawn_cost": spawn_probe(
            samples=spawn_samples,
            timeout_s=timeout_s,
            load_probe=lambda: len(records) or None,
        ),
        "hooks": hook_inventory(root, project_dir),
        "statusline": statusline_config(root),
        "config_liveness": config_liveness(root, records),
        "concurrency_ceilings": concurrency_ceilings(root),
        "shell_resolution": shell_resolution(root),
    }


def operator_context(notes: list[str] | None, source: str = "unspecified") -> dict:
    supplied = list(notes or [])
    return {
        "status": "present" if supplied else "absent",
        "notes": supplied,
        "source": source,
        "note": "supplied via --note by the invoker; the engine cannot verify origin",
    }


def advisories(root: Path) -> list[str]:
    notes = []
    if sys.platform == "win32":
        notes.append(
            "Windows Defender real-time scanning multiplies every stat/unlink under the "
            "install tree (the retention sweep pays it per file). Check Task Manager for "
            "'Antimalware Service Executable' CPU/disk while slow. Exclusion, if policy "
            f'allows, is operator-run and elevated: Add-MpPreference -ExclusionPath "{root}". '
            "Windows 11 hides exclusions from non-elevated Get-MpPreference; an empty "
            "non-admin read proves nothing. Durable home: the provisioning/dotfiles stack."
        )
    return notes


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "--root",
        type=Path,
        default=None,
        help="install root (else the first local source's config dir, else $CLAUDE_CONFIG_DIR, else ~/.claude)",
    )

    ap.add_argument(
        "--sources-file",
        default="",
        help="the transcript_sources_file option: the first local source is the config dir",
    )
    ap.add_argument(
        "--diagnostics-dir", help="write a lookup gap here as a diagnostics record"
    )
    ap.add_argument(
        "--session-id",
        default=None,
        help="current session id, for the report's capture context",
    )
    ap.add_argument(
        "--skip-processes",
        action="store_true",
        help="skip the process table and census",
    )
    ap.add_argument(
        "--skip-fan-out", action="store_true", help="skip the fan-out layer probes"
    )
    ap.add_argument(
        "--project-dir",
        "--repo",
        dest="project_dir",
        type=Path,
        default=None,
        help="project/repository root, so project-scope hooks in .claude/settings.json are counted too",
    )
    ap.add_argument(
        "--json",
        action="store_true",
        help="emit JSON output; with --unattended prints a candidate-handoff/v1 envelope",
    )
    ap.add_argument(
        "--unattended",
        action="store_true",
        help="strictly read-only unattended mode; omits interactive suggestions and reports missing/empty roots as gaps",
    )
    ap.add_argument(
        "--note",
        action="append",
        default=None,
        metavar="TEXT",
        help="Attach operator context; repeat for multiple notes.",
    )
    ap.add_argument(
        "--note-source",
        choices=("operator", "assistant"),
        default="unspecified",
        help="who supplied the notes; the engine cannot verify this and records it as declared",
    )
    ap.add_argument(
        "--spawn-samples",
        type=int,
        default=SPAWN_SAMPLES,
        help=f"no-op spawns to time for the spawn-cost baseline (default {SPAWN_SAMPLES})",
    )
    ap.add_argument(
        "--population-gap",
        type=float,
        default=POPULATION_GAP_S,
        help=(
            f"seconds between the two process-population samples that separate churn from "
            f"accumulation (default {POPULATION_GAP_S}; 0 disables the second sample)"
        ),
    )
    ap.add_argument(
        "--subprocess-timeout",
        type=float,
        default=SUBPROCESS_TIMEOUT_S,
        help=(
            f"timeout in seconds for each no-op spawn in the spawn-cost baseline (default "
            f"{SUBPROCESS_TIMEOUT_S}). Raise it on a machine so contended that those spawns time "
            "out; a timeout is recorded as a finding, never dropped. The `claude --version` and "
            f"`ps` probes keep their own {SUBPROCESS_TIMEOUT_S} s limit."
        ),
    )
    return ap


def resolve_repo_identity(project_dir: Path | None) -> str:
    target = (project_dir or Path.cwd()).resolve()
    git_exe = shutil.which("git")
    url = ""
    if git_exe:
        try:
            proc = subprocess.run(  # noqa: S603
                [git_exe, "-C", str(target), "remote", "get-url", "origin"],
                capture_output=True,
                text=True,
                timeout=5,
                check=False,
            )
            url = proc.stdout.strip()
        except (OSError, subprocess.SubprocessError):
            url = ""
    if url.endswith(".git"):
        url = url[:-4]
    http_match = re.match(r"^(?:https?|ssh)://[^/]+/(.+)$", url)
    if http_match:
        return http_match.group(1)
    scp_match = re.match(r"^[^@/]+@[^:]+:(.+)$", url)
    if scp_match:
        return scp_match.group(1)
    return url or str(target)


def assess_config_root(root: Path) -> tuple[bool, list[dict[str, str]]]:
    if not root.exists() or not root.is_dir():
        return True, [
            {
                "code": "config-root-missing",
                "surface": str(root),
                "detail": (
                    f"resolved config root does not exist or is not a directory: {root}"
                ),
            }
        ]
    try:
        entries = list(root.iterdir())
    except OSError as exc:
        return True, [
            {
                "code": "config-root-unreadable",
                "surface": str(root),
                "detail": (
                    f"resolved config root is unreadable or sandbox-isolated ({exc}): {root}"
                ),
            }
        ]
    if not entries:
        return True, [
            {
                "code": "config-root-empty",
                "surface": str(root),
                "detail": (
                    f"resolved config root {root} contains zero files "
                    "(empty or sandbox-isolated config directory)"
                ),
            }
        ]
    return False, []


def _hook_shape_candidate(row: dict[str, Any], finding: str) -> dict[str, Any]:
    event = str(row.get("event") or "unknown")
    source = str(row.get("source") or "")
    matcher = str(row.get("matcher") or "")
    hook_identity = str(row.get("hook_id") or row.get("command") or "")
    key = "\x00".join((event, source, matcher, hook_identity, finding)).encode("utf-8")
    digest = hashlib.sha256(key).hexdigest()[:8]
    return {
        "id": f"hook-invocation-shape:{event.lower()}:{finding}:{digest}",
        "dimension": "hook-invocation-shape",
        "summary": f"{event} hook command flagged {finding}",
        "locations": [{"path": "."}],
        "evidence": f"{event} hook ({row.get('source', 'unknown')}): {finding}",
        "rung": 3,
        "confidence": "medium-low",
        "metrics": {
            "event": event,
            "source": row.get("source"),
            "finding": finding,
        },
        "size_hint": "S",
        "human_gated": False,
    }


def _append_fan_out_candidates(
    fan_out: dict[str, Any], candidates: list[dict[str, Any]]
) -> None:
    spawn_cost: dict[str, Any] = fan_out.get("spawn_cost") or {}
    spawn_findings: list[str] = list(spawn_cost.get("findings") or [])
    candidates.extend(
        {
            "id": f"spawn-cost:{finding}",
            "dimension": "spawn-cost",
            "summary": f"Process spawn baseline flagged {finding}",
            "locations": [{"path": "."}],
            "evidence": (
                f"spawn_cost finding={finding}, min_ms={spawn_cost.get('min_ms')}, "
                f"max_ms={spawn_cost.get('max_ms')}"
            ),
            "rung": 1,
            "confidence": "high",
            "metrics": spawn_cost,
            "size_hint": "M",
            "human_gated": True,
        }
        for finding in spawn_findings
    )
    hooks: dict[str, Any] = fan_out.get("hooks") or {}
    hook_rows: list[dict[str, Any]] = list(hooks.get("invocation_shape_findings") or [])
    candidates.extend(
        _hook_shape_candidate(row, str(finding))
        for row in hook_rows
        for finding in list(row.get("findings") or [])
    )
    statusline: dict[str, Any] = fan_out.get("statusline") or {}
    sl_findings: list[str] = list(statusline.get("invocation_shape_findings") or [])
    candidates.extend(
        {
            "id": f"statusline-invocation-shape:{finding}",
            "dimension": "statusline-invocation-shape",
            "summary": f"Statusline command flagged {finding}",
            "locations": [{"path": "."}],
            "evidence": f"statusline invocation shape: {finding}",
            "rung": 3,
            "confidence": "medium-low",
            "metrics": {"finding": finding},
            "size_hint": "S",
            "human_gated": False,
        }
        for finding in sl_findings
    )


def build_handoff_candidates(report: dict[str, Any]) -> list[dict[str, Any]]:
    candidates: list[dict[str, Any]] = []
    if not report.get("empty_root"):
        sweep: dict[str, Any] = report.get("sweep_health") or {}
        sweep_findings: list[str] = [
            f
            for f in list(sweep.get("findings") or [])
            if f in {"settings-unparsable-pauses-sweep", "last-cleanup-stale"}
        ]
        candidates.extend(
            {
                "id": f"sweep-health:{finding}",
                "dimension": "sweep-health",
                "summary": f"Retention sweep health flagged {finding}",
                "locations": [{"path": "."}],
                "evidence": (
                    f"sweep_health finding={finding}, "
                    f"last_cleanup_age_days={sweep.get('last_cleanup_age_days')}"
                ),
                "rung": 3,
                "confidence": "medium-low",
                "metrics": {
                    "finding": finding,
                    "settings_parse_ok": sweep.get("settings_parse_ok"),
                    "last_cleanup_age_days": sweep.get("last_cleanup_age_days"),
                },
                "size_hint": "S",
                "human_gated": True,
            }
            for finding in sweep_findings
        )
    cli: dict[str, Any] = report.get("cli") or {}
    if cli.get("slow_version_probe"):
        candidates.append(
            {
                "id": "slow-cli-probe:claude-version",
                "dimension": "slow-cli-probe",
                "summary": f"claude --version probe took {cli.get('seconds')}s",
                "locations": [{"path": "."}],
                "evidence": f"cli.seconds={cli.get('seconds')} (> 5.0s threshold)",
                "rung": 1,
                "confidence": "high",
                "metrics": {
                    "seconds": cli.get("seconds"),
                    "version": cli.get("version"),
                },
                "size_hint": "M",
                "human_gated": True,
            }
        )
    fan_out = report.get("fan_out")
    if isinstance(fan_out, dict):
        _append_fan_out_candidates(cast(dict[str, Any], fan_out), candidates)
    kernel: dict[str, Any] = report.get("kernel_objects") or {}
    k_label = kernel.get("state_label")
    if k_label in {"token-leak", "paged-pool-high"}:
        candidates.append(
            {
                "id": f"kernel-objects:{k_label}",
                "dimension": "kernel-objects",
                "summary": f"Windows kernel object census flagged {k_label}",
                "locations": [{"path": "."}],
                "evidence": f"kernel_objects.state_label={k_label}",
                "rung": 1,
                "confidence": "high",
                "metrics": {"state_label": k_label},
                "size_hint": "L",
                "human_gated": True,
            }
        )
    return candidates


def _collect_lookup_gaps(
    report: dict[str, Any],
    add_gap: Callable[[str, str, str], None],
) -> None:
    lookup_gaps: Any = report.get("lookup_gaps")
    if isinstance(lookup_gaps, list) and lookup_gaps:
        for raw in cast(list[Any], lookup_gaps):
            if isinstance(raw, dict):
                raw_dict = cast(dict[str, Any], raw)
                source = str(raw_dict.get("source") or "transcript-sources")
                kind = str(raw_dict.get("kind") or "unreadable")
                detail = str(raw_dict.get("detail") or f"{source}: {kind}")
                add_gap("sources-lookup-gap", f"transcript-sources:{source}", detail)
            else:
                add_gap("sources-lookup-gap", "transcript-sources", str(raw))
        return
    header: Any = report.get("header")
    if isinstance(header, list):
        for entry in cast(list[Any], header):
            text = str(entry)
            if text.startswith("Gap:"):
                add_gap("sources-lookup-gap", "transcript-sources", text)
    elif isinstance(header, dict):
        header_dict = cast(dict[str, Any], header)
        for item in list(header_dict.get("gaps") or []):
            detail = item if isinstance(item, str) else json.dumps(item, sort_keys=True)
            add_gap("sources-lookup-gap", "transcript-sources", detail)


def build_handoff_gaps(report: dict[str, Any]) -> list[dict[str, str]]:
    gaps: list[dict[str, str]] = list(report.get("gaps") or [])
    existing_codes: set[tuple[str | None, str | None]] = {
        (g.get("code"), g.get("surface")) for g in gaps
    }

    def add_gap(code: str, surface: str, detail: str) -> None:
        key: tuple[str | None, str | None] = (code, surface)
        if key not in existing_codes:
            existing_codes.add(key)
            gaps.append({"code": code, "surface": surface, "detail": detail})

    for err in list(report.get("errors") or []):
        err_text = str(err)
        if err_text.startswith("root-not-a-directory:"):
            continue
        phase = err_text.split(":", 1)[0].strip() or "audit-performance"
        add_gap("probe-error", phase, err_text)
    cli_err = (report.get("cli") or {}).get("error")
    if cli_err:
        add_gap("cli-probe-unavailable", "claude", str(cli_err))
    proc_err = (report.get("processes") or {}).get("error")
    if proc_err:
        add_gap("process-table-unavailable", "processes", str(proc_err))
    _collect_lookup_gaps(report, add_gap)
    return gaps


def build_handoff_envelope(
    report: dict[str, Any],
    repo_id: str,
    elapsed_ms: int,
    ran_root_checks: bool,
) -> dict[str, Any]:
    candidates = build_handoff_candidates(report)
    gaps = build_handoff_gaps(report)
    if not gaps:
        status = "ok"
    elif not candidates and not ran_root_checks:
        status = "gap"
    else:
        status = "partial"
    return {
        "schema_version": "candidate-handoff/v1",
        "producer": {
            "plugin": "harness-ops",
            "skill": "audit-performance",
            "script": "skills/audit-performance/scripts/audit_performance.py",
        },
        "repo": repo_id,
        "status": status,
        "elapsed_ms": max(0, int(elapsed_ms)),
        "candidates": candidates,
        "gaps": gaps,
    }


def _emit_result(
    report: dict[str, Any],
    args: argparse.Namespace,
    started_at: float,
    ran_root_checks: bool,
) -> None:
    if args.unattended and args.json:
        elapsed_ms = int((time.perf_counter() - started_at) * 1000)
        envelope = build_handoff_envelope(
            report,
            resolve_repo_identity(args.project_dir),
            elapsed_ms,
            ran_root_checks,
        )
        print(json.dumps(envelope, indent=2))
        return
    print(json.dumps(report, indent=2))


def _validate_project_dir(project_dir: Path | None) -> tuple[Path | None, str | None]:
    if project_dir is None:
        return None, None
    pdir = project_dir.expanduser()
    if not pdir.exists() or not pdir.is_dir() or not os.access(pdir, os.R_OK):
        return None, (
            f"audit_performance: --repo/--project-dir is not a readable directory: {project_dir}"
        )
    return pdir.resolve(), None


def _record_empty_census_gap(report: dict[str, Any], root: Path) -> None:
    census = report.get("tree_census")
    if (
        isinstance(census, dict)
        and cast(dict[str, Any], census).get("total_files") == 0
    ):
        report["empty_root"] = True
        gaps: list[dict[str, str]] = report["gaps"]
        if not any(g.get("code") == "config-root-empty" for g in gaps):
            gaps.append(
                {
                    "code": "config-root-empty",
                    "surface": str(root),
                    "detail": (
                        f"resolved config root {root} contains zero files "
                        "(empty or sandbox-isolated config directory)"
                    ),
                }
            )


def _run_probe(
    key: str,
    fn: Callable[..., Any],
    fnargs: tuple[Any, ...],
    report: dict[str, Any],
) -> None:
    timings: dict[str, Any] = report["timings_seconds"]
    errors: list[str] = report["errors"]
    try:
        report[key], timings[key] = timed(fn, *fnargs)
    except OSError as exc:
        errors.append(f"{key}: {exc}")


def _populate_report(
    report: dict[str, Any], root: Path, args: argparse.Namespace
) -> None:
    timings: dict[str, Any] = report["timings_seconds"]
    probes: tuple[tuple[str, Any, tuple[Any, ...]], ...] = (
        ("cli", cli_version, (args.project_dir,)),
        ("sweep_health", sweep_health, (root,)),
        ("tree_census", tree_census, (root,)),
        ("home_root_state", home_root_state, ()),
        ("history", history_state, (root,)),
        ("sessions", session_census, (root,)),
        ("plugin_fleet", plugin_fleet, (root,)),
        ("kernel_objects", kernel_objects, ()),
    )
    for key, fn, fnargs in probes:
        _run_probe(key, fn, fnargs, report)

    _record_empty_census_gap(report, root)

    records: list[dict[str, Any]] = []
    if not args.skip_processes:
        proc_result, timings["process_table"] = timed(process_table)
        records, table_error = proc_result
        report["processes"], timings["processes"] = timed(
            process_census, records, table_error
        )
        if records and args.population_gap > 0:

            def trend() -> dict[str, Any]:
                time.sleep(args.population_gap)
                second, _ = process_table()
                return cast(
                    dict[str, Any],
                    population_trend(records, second, args.population_gap),
                )

            report["processes"]["population"], timings["population"] = timed(trend)

    if not args.skip_fan_out:
        report["fan_out"], timings["fan_out"] = timed(
            fan_out_layer,
            root,
            records,
            args.project_dir,
            args.spawn_samples,
            args.subprocess_timeout,
        )


def _serialize_lookup_gaps(raw_gaps: Any) -> list[dict[str, str]]:
    if not isinstance(raw_gaps, (list, tuple)):
        return []
    return [
        {
            "source": str(getattr(item, "source", "") or "transcript-sources"),
            "kind": str(getattr(item, "kind", "") or "unreadable"),
            "detail": str(getattr(item, "detail", "") or ""),
        }
        for item in cast(list[Any], list(raw_gaps))
    ]


def main() -> int:
    started_at = time.perf_counter()
    args = build_parser().parse_args()
    resolved_project_dir, project_err = _validate_project_dir(args.project_dir)
    if project_err is not None:
        print(project_err, file=sys.stderr)
        return 2
    args.project_dir = resolved_project_dir
    diagnostics_dir = None if args.unattended else args.diagnostics_dir
    try:
        lookup = transcript_sources.lookup_report(
            args.sources_file,
            transcript_sources.retry_argv(__file__, sys.argv[1:]),
            diagnostics_dir,
        )
    except transcript_sources.SourcesError as exc:
        if args.unattended and args.json:
            elapsed_ms = int((time.perf_counter() - started_at) * 1000)
            envelope = build_handoff_envelope(
                {
                    "empty_root": True,
                    "gaps": [
                        {
                            "code": "sources-file-error",
                            "surface": args.sources_file or "sources-file",
                            "detail": str(exc),
                        }
                    ],
                },
                resolve_repo_identity(args.project_dir),
                elapsed_ms,
                ran_root_checks=False,
            )
            print(json.dumps(envelope, indent=2))
            return 0
        print(json.dumps({"errors": [f"sources-file: {exc}"]}, indent=2))
        return 2
    root: Path = (
        args.root.expanduser()
        if args.root
        else transcript_sources.first_local_config_dir(lookup.sources)
    ).resolve()
    empty_root, root_gaps = assess_config_root(root)
    lookup_any: Any = lookup
    report: dict[str, Any] = {
        "header": lookup_any.header,
        "lookup_gaps": _serialize_lookup_gaps(lookup_any.gaps),
        "generated_at": utc_now().isoformat(timespec="seconds"),
        "root": str(root),
        "empty_root": empty_root,
        "gaps": list(root_gaps),
        "platform": sys.platform,
        "session_id": args.session_id,
        "quiesced": False,
        "operator_context": operator_context(args.note, args.note_source),
        "timings_seconds": {},
        "errors": [],
    }
    if args.unattended:
        report["unattended"] = True
    if not root.is_dir() or any(
        g["code"] == "config-root-unreadable" for g in root_gaps
    ):
        report["errors"].append(f"root-not-a-directory: {root}")
        _emit_result(report, args, started_at, ran_root_checks=False)
        return 0 if args.unattended else 2

    _populate_report(report, root, args)
    report["advisories"] = [] if args.unattended else advisories(root)
    _emit_result(report, args, started_at, ran_root_checks=not report["empty_root"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
