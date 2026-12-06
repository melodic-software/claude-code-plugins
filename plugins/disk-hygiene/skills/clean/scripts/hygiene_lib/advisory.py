"""OS auto-clean advisories, temp-zone measurement, and large-scan gating."""

from __future__ import annotations

import importlib
import os
import stat
import sys
import tempfile
from pathlib import Path
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import BYTES_PER_GIB
from hygiene_lib.platform_fs import is_within
from hygiene_lib.policy_rules import baseline_policy

_LINUX_TMPFILES_DIRS = ("/etc/tmpfiles.d", "/run/tmpfiles.d", "/usr/lib/tmpfiles.d")


def windows_storage_sense_state() -> dict[str, Any]:
    winreg: Any = importlib.import_module("winreg")

    key_path = (
        r"Software\Microsoft\Windows\CurrentVersion"
        r"\StorageSense\Parameters\StoragePolicy"
    )
    state: dict[str, Any] = {
        "enabled": None,
        "temporary_files_cleanup": None,
        "cadence_days": None,
    }
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key_path) as key:
            for name, field, convert in (
                ("01", "enabled", bool),
                ("04", "temporary_files_cleanup", bool),
                ("2048", "cadence_days", int),
            ):
                try:
                    state[field] = convert(winreg.QueryValueEx(key, name)[0])
                except OSError:
                    pass
    except OSError:
        pass
    return state


def measure_temp_zone(temp_root: Path) -> dict[str, Any]:
    """Sum regular-file logical sizes under the OS temp directory, read-only."""
    total = 0
    entries = 0
    complete = True
    pending = [temp_root]
    cap = engine.TEMP_ZONE_ENTRY_CAP
    while pending:
        directory = pending.pop()
        try:
            with os.scandir(directory) as iterator:
                for entry in iterator:
                    if entries >= cap:
                        complete = False
                        pending.clear()
                        break
                    entries += 1
                    try:
                        info = entry.stat(follow_symlinks=False)
                    except OSError:
                        complete = False
                        continue
                    if engine.is_linkish_stat(info) or engine.is_cloud_placeholder_stat(
                        info
                    ):
                        continue
                    if stat.S_ISDIR(info.st_mode):
                        pending.append(Path(entry.path))
                    elif stat.S_ISREG(info.st_mode):
                        total += info.st_size
        except OSError:
            complete = False
    return {
        "path": str(temp_root),
        "logical_bytes": total,
        "entry_count": entries,
        "complete": complete,
    }


def format_gib(value: int) -> str:
    return f"{value / BYTES_PER_GIB:.1f} GiB"


def storage_sense_state_text(state: dict[str, Any]) -> str:
    on_off = {True: "on", False: "off"}
    enabled = on_off.get(state["enabled"], "not detected")
    cadence = state["cadence_days"]
    if cadence is None:
        schedule = "schedule not detected"
    elif cadence <= 0:
        schedule = "runs only during low free disk space"
    elif cadence == 1:
        schedule = "runs every day"
    else:
        schedule = f"runs every {cadence} days"
    scope = on_off.get(state["temporary_files_cleanup"], "not detected")
    return (
        f"Storage Sense detected: {enabled}, {schedule}, "
        f"temporary-files cleanup {scope}."
    )


def storage_sense_size_recommendation(
    state: dict[str, Any], zone: dict[str, Any], threshold: int
) -> str:
    size = format_gib(zone["logical_bytes"])
    if not zone["complete"]:
        size = f"at least {size}"
    lead = (
        f"The user temp directory ({zone['path']}) holds {size}, above the "
        f"{format_gib(threshold)} baseline-policy threshold. "
        f"{storage_sense_state_text(state)} "
    )
    run_now = "Settings > System > Storage > Storage Sense > Run Storage Sense now"
    if state["enabled"] is True and state["temporary_files_cleanup"] is True:
        if (state["cadence_days"] or 0) > 0:
            return lead + (
                "The schedule is not keeping up with this zone. Recommend "
                f"running Storage Sense now ({run_now}) instead of "
                "hand-cleaning it here."
            )
        return lead + (
            f"Recommend running Storage Sense now ({run_now}) and setting a "
            "scheduled cadence instead of hand-cleaning it here."
        )
    if state["enabled"] is True:
        return lead + (
            "Recommend turning on temporary-files cleanup in Storage Sense and "
            f"running it now ({run_now}) instead of hand-cleaning it here."
        )
    return lead + (
        "Recommend enabling Storage Sense with temporary-files cleanup on a "
        "scheduled cadence (Settings > System > Storage > Storage Sense). A "
        f"manual run is available either way ({run_now})."
    )


def os_autoclean_advisory(
    target: Path, policy: dict[str, Any] | None = None
) -> dict[str, Any] | None:
    """Report-only: name the OS auto-clean mechanism that should own this zone."""
    try:
        temp_root = Path(tempfile.gettempdir()).resolve()
    except OSError:
        return None
    resolved = target.resolve()
    covers_target = is_within(resolved, temp_root) or is_within(temp_root, resolved)
    if not covers_target:
        return None
    if sys.platform == "win32":
        threshold = (policy or baseline_policy())[
            "os_temp_recommendation_threshold_bytes"
        ]
        state = engine.windows_storage_sense_state()
        zone = measure_temp_zone(temp_root)
        effective = (
            state["enabled"] is True
            and state["temporary_files_cleanup"] is True
            and (state["cadence_days"] or 0) > 0
        )
        if zone["logical_bytes"] >= threshold:
            recommendation = storage_sense_size_recommendation(state, zone, threshold)
        elif zone["complete"] or effective:
            recommendation = None
        else:
            recommendation = (
                "This zone includes the user temp directory, which Windows "
                "Storage Sense can clean automatically. Recommend enabling "
                "temporary-file cleanup on a scheduled cadence (Settings > "
                "System > Storage) instead of hand-cleaning it here."
            )
        return {
            "mechanism": "windows-storage-sense",
            "state": state,
            "temp_zone": {**zone, "threshold_bytes": threshold},
            "recommendation": recommendation,
        }
    if sys.platform.startswith("linux"):
        configured = any(Path(root).is_dir() for root in _LINUX_TMPFILES_DIRS)
        return {
            "mechanism": "systemd-tmpfiles",
            "state": {"config_present": configured},
            "recommendation": None
            if configured
            else (
                "This zone includes the temp directory, which systemd-tmpfiles "
                "normally ages out. Recommend configuring tmpfiles.d instead of "
                "hand-cleaning it here."
            ),
        }
    return {
        "mechanism": "not-detected",
        "state": {},
        "recommendation": None,
    }


def large_scan_reasons(target: Path) -> list[str]:
    """Name deterministically why a target is a known-large scan root."""
    reasons: list[str] = []
    home = engine.user_home()
    if home is not None:
        try:
            same_home = os.path.samefile(target, home)
        except OSError:
            same_home = False
        if same_home:
            reasons.append("user-home")
    if engine.is_volume_root(target) and not engine.is_os_managed_target(target):
        reasons.append("non-os-volume-root")
    return sorted(set(reasons))


def top_level_entry_count(target: Path) -> tuple[int | None, str | None]:
    try:
        with os.scandir(target) as iterator:
            return sum(1 for _ in iterator), None
    except OSError as exc:
        return None, str(exc)


def directory_has_child(directory: Path) -> bool:
    """Whether a directory holds at least one entry; fails closed on read errors."""
    try:
        with os.scandir(directory) as iterator:
            return next(iter(iterator), None) is not None
    except OSError:
        return True
