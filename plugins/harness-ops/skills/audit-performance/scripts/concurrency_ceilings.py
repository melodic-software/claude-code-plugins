"""Host-aware concurrency ceiling inspection for audit-performance."""

from __future__ import annotations

import json
import os
import sys
from collections.abc import Mapping
from pathlib import Path
from typing import TypedDict

CONCURRENT_SUBAGENTS_DEFAULT_HIGH_RAM = 64
CONCURRENT_SUBAGENTS_DEFAULT_LOW_RAM = 32
CONCURRENT_SUBAGENTS_LOW_RAM_THRESHOLD_BYTES = 4 * 1024 * 1024 * 1024

CONCURRENCY_ENV_DEFAULTS: dict[str, int | None] = {
    "CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": CONCURRENT_SUBAGENTS_DEFAULT_HIGH_RAM,
    "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": 3,
    "CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS": None,
}
TRUTHINESS_GATED_ENV = frozenset({"CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS"})


class CeilingVariableRecord(TypedDict, total=False):
    value: str | None
    source: str | None
    documented_default: int | None
    documented: bool
    truthiness_gated: bool
    above_documented_default: bool | None
    zero_is_not_a_disable: bool


class EffectiveCeilings(TypedDict):
    max_concurrent_subagents_per_session: int | str | None
    max_subagent_spawn_depth: int | str | None
    note: str


class _RequiredConcurrencyCeilingsReport(TypedDict):
    variables: dict[str, CeilingVariableRecord]
    findings: list[str]
    effective: EffectiveCeilings
    trap: str


class ConcurrencyCeilingsReport(_RequiredConcurrencyCeilingsReport, total=False):
    error: str


def _read_settings_json(path: Path) -> tuple[dict[str, object] | None, str | None]:
    if not path.is_file():
        return None, None
    try:
        parsed: object = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError, UnicodeDecodeError) as exc:
        return None, f"{path.name}: {exc}"
    if not isinstance(parsed, dict):
        return None, None
    return {str(k): v for k, v in parsed.items()}, None


def _configured_env(
    name: str, settings_env: Mapping[str, object], env: Mapping[str, str]
) -> tuple[str | None, str | None]:
    if name in settings_env:
        return str(settings_env[name]), "settings.json env"
    if name in env:
        return str(env[name]), "engine process environment"
    return None, None


def _host_total_memory_bytes() -> int | None:
    if sys.platform == "win32":
        try:
            import ctypes

            class _MemoryStatusEx(ctypes.Structure):
                _fields_ = [
                    ("dwLength", ctypes.c_ulong),
                    ("dwMemoryLoad", ctypes.c_ulong),
                    ("ullTotalPhys", ctypes.c_ulonglong),
                    ("ullAvailPhys", ctypes.c_ulonglong),
                    ("ullTotalPageFile", ctypes.c_ulonglong),
                    ("ullAvailPageFile", ctypes.c_ulonglong),
                    ("ullTotalVirtual", ctypes.c_ulonglong),
                    ("ullAvailVirtual", ctypes.c_ulonglong),
                    ("ullAvailExtendedVirtual", ctypes.c_ulonglong),
                ]

            stat = _MemoryStatusEx(dwLength=ctypes.sizeof(_MemoryStatusEx))
            windll = getattr(ctypes, "windll", None)
            if windll is not None and windll.kernel32.GlobalMemoryStatusEx(
                ctypes.byref(stat)
            ):
                return int(stat.ullTotalPhys)
        except (AttributeError, OSError, ValueError):
            return None
        return None
    if hasattr(os, "sysconf"):
        try:
            page_size = os.sysconf("SC_PAGE_SIZE")
            phys_pages = os.sysconf("SC_PHYS_PAGES")
            if page_size > 0 and phys_pages > 0:
                return int(page_size * phys_pages)
        except (OSError, ValueError):
            pass
    try:
        for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
            if line.startswith("MemTotal:"):
                parts = line.split()
                if len(parts) >= 2:
                    return int(parts[1]) * 1024
    except (OSError, ValueError):
        pass
    return None


def default_max_concurrent_subagents(total_memory_bytes: int | None) -> int:
    if (
        total_memory_bytes is not None
        and total_memory_bytes <= CONCURRENT_SUBAGENTS_LOW_RAM_THRESHOLD_BYTES
    ):
        return CONCURRENT_SUBAGENTS_DEFAULT_LOW_RAM
    return CONCURRENT_SUBAGENTS_DEFAULT_HIGH_RAM


def concurrency_ceilings(
    root: Path,
    process_env: Mapping[str, str] | None = None,
    total_memory_bytes: int | None = None,
) -> ConcurrencyCeilingsReport:
    env: Mapping[str, str] = os.environ if process_env is None else process_env
    memory_bytes = (
        _host_total_memory_bytes() if total_memory_bytes is None else total_memory_bytes
    )
    settings, error = _read_settings_json(root / "settings.json")
    raw_env = (settings or {}).get("env")
    settings_env: dict[str, object] = (
        {str(k): v for k, v in raw_env.items()} if isinstance(raw_env, dict) else {}
    )
    variables: dict[str, CeilingVariableRecord] = {}
    findings: list[str] = []
    defaults = dict(CONCURRENCY_ENV_DEFAULTS)
    defaults["CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"] = default_max_concurrent_subagents(
        memory_bytes
    )
    for name, documented_default in defaults.items():
        value, source = _configured_env(name, settings_env, env)
        record: CeilingVariableRecord = {
            "value": value,
            "source": source,
            "documented_default": documented_default,
            "documented": documented_default is not None,
            "truthiness_gated": name in TRUTHINESS_GATED_ENV,
        }
        if value is not None and documented_default is None:
            findings.append(f"{name}: set but undocumented upstream")
        elif value is not None and documented_default is not None:
            try:
                above: bool | None = int(value) > documented_default
            except ValueError:
                above = None
            record["above_documented_default"] = above
            if above:
                findings.append(f"{name}: above the documented default")
        if value == "0" and name in TRUTHINESS_GATED_ENV:
            record["zero_is_not_a_disable"] = True
            findings.append(
                f'{name}: set to "0", which is TRUTHY in JavaScript and does not disable it'
            )
        variables[name] = record

    def effective(name: str) -> int | str | None:
        record = variables[name]
        value = record.get("value")
        if value is None:
            return record.get("documented_default")
        try:
            return int(value)
        except ValueError:
            return value

    ceilings: ConcurrencyCeilingsReport = {
        "variables": variables,
        "findings": findings,
        "effective": {
            "max_concurrent_subagents_per_session": effective(
                "CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS"
            ),
            "max_subagent_spawn_depth": effective(
                "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"
            ),
            "note": (
                "Depth multiplies against the per-session concurrency limit, and every subagent "
                "carries the same statusline and hook fan-out as its parent."
            ),
        },
        "trap": (
            "CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS is read through a JavaScript truthiness test on "
            'the raw string, and the string "0" is truthy. Setting it to 0 reads like a disable in a '
            "settings file and is a silent no-op; only removing the variable disables it. Never advise "
            "setting it to 0. The two numeric caps are compared as integers: never present any value "
            "or unsetting as disabling either cap."
        ),
    }
    if error:
        ceilings["error"] = error
    return ceilings
